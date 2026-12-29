-- striv: external interrupt controller (one line, and the buttons and switches).
--
-- Drives the core's ext_irq, which the core shows as mip.MEIP (a level).
--
-- CPU data address: word address bits [13:12] = 01. Registers (byte address):
--   0xFFFF4000  bit 0: pending bit of the external line, set by a rising edge;
--               any write clears it
--   0xFFFF4004  interrupt enable; bit 0: the pending bit above (1 after reset),
--               bit 1: input events (0 after reset)
--   0xFFFF4008  current level of the inputs, read-only
--   0xFFFF400C  input events, write 1 to clear; bits 0 to 7: input went high,
--               bits 8 to 15: input went low
-- The other addresses of this region read as 0 and ignore writes.
-- An edge in the same cycle as the write that clears its bit wins, so no edge is lost.
library ieee;
use ieee.std_logic_1164.all;

use work.mem_pkg.all;

entity irqctl is
  generic (
    INPUTS : natural range 1 to 8 := 6
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    irqctl_out : in  mem_out_type;
    irqctl_in  : out mem_in_type;

    line : in  std_logic;  -- external interrupt line, synchronous to clk
    inp  : in  std_logic_vector(INPUTS-1 downto 0);  -- debounced inputs, synchronous to clk
    irq  : out std_logic   -- to the core (mip.MEIP)
  );
end entity;

architecture impl of irqctl is
  subtype inputs_type is std_logic_vector(INPUTS-1 downto 0);

  signal line_reg : std_logic;
  signal pending : std_logic;
  signal enable : std_logic_vector(1 downto 0);
  signal inp_reg : inputs_type := (others => '0');
  signal ev_high, ev_low : inputs_type;

  signal reg_sel : std_logic_vector(1 downto 0);
  signal wr : std_logic;
  signal rdval, wrval : mem_data_type;

  -- the bus carries words in memory byte order (the core swaps bytes)
  pure function swap_endianness(i : mem_data_type) return mem_data_type is
  begin
    return i(7 downto 0) & i(15 downto 8) & i(23 downto 16) & i(31 downto 24);
  end function;
begin
  irq <= (pending and enable(0)) or ((or ev_high or or ev_low) and enable(1));

  reg_sel <= irqctl_out.address(1 downto 0);
  wr <= irqctl_out.wr when irqctl_out.address(ADDR_WIDTH-3 downto 2) = (ADDR_WIDTH-3 downto 2 => '0') else '0';

  -- bytes that are not written count as 0 (they clear no event)
  wrval_p : process(all)
    variable d : mem_data_type;
  begin
    d := irqctl_out.wrdata;
    for b in mem_byteena_type'range loop
      if irqctl_out.byteena(b) = '0' then
        d((b+1)*BYTE_WIDTH - 1 downto b*BYTE_WIDTH) := (others => '0');
      end if;
    end loop;
    wrval <= swap_endianness(d);
  end process;

  sync : process(clk, res_n)
    variable clr_high, clr_low : inputs_type;
  begin
    if res_n = '0' then
      line_reg <= '0';
      pending <= '0';
      enable <= "01";
      ev_high <= (others => '0');
      ev_low <= (others => '0');
    elsif rising_edge(clk) then
      line_reg <= line;
      if line = '1' and line_reg = '0' then
        pending <= '1';
      elsif wr = '1' and reg_sel = "00" then
        pending <= '0';
      end if;

      if wr = '1' and reg_sel = "01" and irqctl_out.byteena(BYTEEN_WIDTH-1) = '1' then
        enable <= wrval(1 downto 0);
      end if;

      clr_high := (others => '0');
      clr_low := (others => '0');
      if wr = '1' and reg_sel = "11" then
        clr_high := wrval(INPUTS-1 downto 0);
        clr_low := wrval(8 + INPUTS-1 downto 8);
      end if;
      ev_high <= (ev_high and not clr_high) or (inp and not inp_reg);
      ev_low <= (ev_low and not clr_low) or (inp_reg and not inp);
    end if;
  end process;

  -- without reset: a level that is already there when the reset ends is not an event
  inp_p : process(clk)
  begin
    if rising_edge(clk) then
      inp_reg <= inp;
    end if;
  end process;

  read_p : process(all)
  begin
    rdval <= (others => '0');
    if irqctl_out.address(ADDR_WIDTH-3 downto 2) = (ADDR_WIDTH-3 downto 2 => '0') then
      case reg_sel is
        when "00" => rdval(0) <= pending;
        when "01" => rdval(1 downto 0) <= enable;
        when "10" => rdval(INPUTS-1 downto 0) <= inp_reg;
        when "11" =>
          rdval(INPUTS-1 downto 0) <= ev_high;
          rdval(8 + INPUTS-1 downto 8) <= ev_low;
        when others => null;
      end case;
    end if;
  end process;

  irqctl_in.rddata <= swap_endianness(rdval);
  irqctl_in.busy <= '0';
end architecture;
