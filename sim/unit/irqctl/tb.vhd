-- striv: unit bench for the external interrupt controller (rtl/soc/irqctl.vhd). Not a miriv bench.
--
-- Directed checks of every register rule, then random writes, reads and input
-- changes against a model, compared in every cycle.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

use work.mem_pkg.all;

entity tb is
end entity;

architecture bench of tb is
  constant CLK_PERIOD : time := 100 ns;
  constant INPUTS : natural := 6;
  constant RANDOM_CYCLES : natural := 20000;

  signal clk   : std_logic := '0';
  signal done  : boolean := false;
  signal res_n : std_logic := '0';
  signal bus_o : mem_out_type := MEM_OUT_NOP;
  signal bus_i : mem_in_type;
  signal line, irq : std_logic := '0';
  signal inp : std_logic_vector(INPUTS-1 downto 0) := (others => '0');

  -- the bus carries words in memory byte order
  pure function swap(d : mem_data_type) return mem_data_type is
  begin
    return d(7 downto 0) & d(15 downto 8) & d(23 downto 16) & d(31 downto 24);
  end function;
begin

  clk <= not clk after CLK_PERIOD / 2 when not done else '0';

  dut : entity work.irqctl
    generic map (
      INPUTS => INPUTS
      )
    port map (
      clk        => clk,
      res_n      => res_n,
      irqctl_out => bus_o,
      irqctl_in  => bus_i,
      line       => line,
      inp        => inp,
      irq        => irq
      );

  stimulus : process
    -- everything is driven and checked while clk is low
    procedure tick is
    begin
      wait until falling_edge(clk);
      bus_o <= MEM_OUT_NOP;
    end procedure;

    -- word address inside the region; effective at the next rising edge
    procedure write(adr : natural; value : mem_data_type; be : mem_byteena_type := "1111") is
    begin
      bus_o.address <= std_logic_vector(to_unsigned(16#1000# + adr, ADDR_WIDTH));
      bus_o.wrdata <= swap(value);
      bus_o.byteena <= be;
      bus_o.wr <= '1';
    end procedure;

    procedure check(adr : natural; value : mem_data_type; msg : string) is
    begin
      bus_o <= MEM_OUT_NOP;
      bus_o.address <= std_logic_vector(to_unsigned(16#1000# + adr, ADDR_WIDTH));
      wait for 1 ns;
      assert swap(bus_i.rddata) = value
        report "FAILED: " & msg & ": register " & integer'image(adr) & " = "
        & to_hstring(swap(bus_i.rddata)) & ", expected " & to_hstring(value) severity error;
      assert bus_i.busy = '0' report "FAILED: " & msg & ": busy" severity error;
    end procedure;

    procedure check_irq(value : std_logic; msg : string) is
    begin
      wait for 1 ns;
      assert irq = value report "FAILED: " & msg & ": irq = " & std_logic'image(irq) severity error;
    end procedure;

    variable seed1, seed2 : positive := 1;
    impure function rnd(n : positive) return natural is
      variable r : real;
    begin
      uniform(seed1, seed2, r);
      return integer(floor(r * real(n)));
    end function;

    -- model
    variable m_line, m_pend : std_logic := '0';
    variable m_en : std_logic_vector(1 downto 0) := "01";
    variable m_inp, m_high, m_low : std_logic_vector(INPUTS-1 downto 0) := (others => '0');
    variable adr : natural;
    variable value, eff, exp : mem_data_type;
    variable be : mem_byteena_type;
    variable is_wr : boolean;
  begin
    -- an input that is already high when the reset ends is not an event
    inp <= "100000";
    tick; tick;
    res_n <= '1';
    tick;
    check(1, x"00000001", "after reset");
    check(2, x"00000020", "after reset");
    check(3, x"00000000", "after reset");
    check(0, x"00000000", "after reset");
    check_irq('0', "after reset");

    -- external line: edge sets, level does not set again, any write clears
    line <= '1';
    tick;
    check(0, x"00000001", "line edge");
    check_irq('1', "line edge");
    write(0, x"00000000", "0010");
    tick;
    check(0, x"00000000", "cleared, line still high");
    tick;
    check(0, x"00000000", "no second edge");
    line <= '0';
    tick;
    -- an edge in the cycle of the clearing write wins
    line <= '1';
    write(0, x"00000000");
    tick;
    check(0, x"00000001", "edge with clear");
    -- writes elsewhere do not clear, reads of unused addresses give 0
    write(4, x"ffffffff");
    tick;
    write(16#800#, x"ffffffff");
    tick;
    write(2, x"ffffffff");
    tick;
    check(0, x"00000001", "write elsewhere");
    check(4, x"00000000", "unused address");
    check(16#800#, x"00000000", "unused address");
    -- masked by its enable bit, but still pending
    write(1, x"00000000");
    tick;
    check_irq('0', "line disabled");
    check(0, x"00000001", "line disabled");
    write(1, x"ffffffff", "0111");
    tick;
    check(1, x"00000000", "enable, other bytes only");
    write(1, x"ffffffff");
    tick;
    check(1, x"00000003", "enable, all ones");
    write(0, x"00000000");
    tick;
    check_irq('0', "all quiet");

    -- input events
    inp <= "100010";
    tick;
    check(2, x"00000022", "input 1 high");
    check(3, x"00000002", "input 1 high");
    check_irq('1', "input 1 high");
    inp <= "000000";
    tick;
    check(3, x"00002202", "inputs 1 and 5 low");
    write(3, x"00000002");
    tick;
    check(3, x"00002200", "clear one");
    write(3, x"0000ffff", "1000");
    tick;
    check(3, x"00002200", "byte 0 only");
    write(3, x"00000200");
    inp <= "000001";
    tick;
    check(3, x"00002001", "clear with a new event elsewhere");
    inp <= "000000";
    tick;
    inp <= "000001";
    write(3, x"00000001");
    tick;
    check(3, x"00002101", "event with its own clear");
    write(1, x"00000001");
    tick;
    check_irq('0', "events disabled");
    write(3, x"ffffffff");
    tick;
    check(3, x"00000000", "all cleared");

    -- random part, from a fresh reset
    line <= '0';
    inp <= (others => '0');
    tick;
    res_n <= '0';
    tick;
    res_n <= '1';
    for i in 1 to RANDOM_CYCLES loop
      if rnd(4) = 0 then
        line <= not line;
      end if;
      for k in inp'range loop
        if rnd(8) = 0 then
          inp(k) <= not inp(k);
        end if;
      end loop;
      adr := rnd(5);
      value := std_logic_vector(to_unsigned(rnd(65536), 16)) & std_logic_vector(to_unsigned(rnd(65536), 16));
      case rnd(4) is
        when 0 => be := "1111";
        when 1 => be := "1100";
        when 2 => be := "1000";
        when others => be := "0100";
      end case;
      is_wr := rnd(3) = 0;
      if is_wr then
        write(adr, value, be);
      end if;
      wait for 1 ns;

      -- model of the coming clock edge
      eff := swap(value);
      for b in be'range loop
        if be(b) = '0' then
          eff(8*b + 7 downto 8*b) := x"00";
        end if;
      end loop;
      eff := swap(eff);
      if is_wr and adr = 0 then
        m_pend := '0';
      end if;
      if line = '1' and m_line = '0' then
        m_pend := '1';
      end if;
      if is_wr and adr = 1 and be(3) = '1' then
        m_en := eff(1 downto 0);
      end if;
      if is_wr and adr = 3 then
        m_high := m_high and not eff(INPUTS-1 downto 0);
        m_low := m_low and not eff(8 + INPUTS-1 downto 8);
      end if;
      m_high := m_high or (inp and not m_inp);
      m_low := m_low or (m_inp and not inp);
      m_line := line;
      m_inp := inp;

      tick;
      adr := rnd(5);
      exp := (others => '0');
      case adr is
        when 0 => exp(0) := m_pend;
        when 1 => exp(1 downto 0) := m_en;
        when 2 => exp(INPUTS-1 downto 0) := m_inp;
        when 3 => exp(INPUTS-1 downto 0) := m_high; exp(8 + INPUTS-1 downto 8) := m_low;
        when others => null;
      end case;
      check(adr, exp, "random cycle " & integer'image(i));
      check_irq((m_pend and m_en(0)) or ((or (m_high & m_low)) and m_en(1)), "random cycle " & integer'image(i));
      bus_o <= MEM_OUT_NOP;
    end loop;

    report "irqctl bench done";
    done <= true;
    wait;
  end process;

end architecture;
