-- striv: unit bench for the timer (rtl/soc/counter.vhd). Not a miriv bench.
--
-- Checks in every clock cycle, for several tick lengths N:
--   * mtime = (cycles since reset) / N, so every tick, the first one included,
--     lasts exactly N cycles (miriv-bugs B2: it lasted N + 1)
--   * irq is high exactly while mtime >= mtimecmp (B20), also after mtimecmp moves
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;

entity tb is
end entity;

architecture bench of tb is
  constant CLK_PERIOD : time := 10 ns;

  type config_t is record
    clk_freq    : natural;
    tick_cycles : natural;
    n           : positive;  -- expected cycles per tick
  end record;
  type config_array is array (natural range <>) of config_t;
  constant CONFIGS : config_array := (
    (75000000, 1, 1),
    (75000000, 2, 2),
    (75000000, 3, 3),        -- tb_cpu
    (75000000, 0, 75)        -- the board: 1 us per tick
    );

  signal clk  : std_logic := '0';
  signal done : std_logic_vector(CONFIGS'range) := (others => '0');
begin

  clk <= not clk after CLK_PERIOD / 2 when (and done) = '0' else '0';

  gen : for i in CONFIGS'range generate
    constant N : positive := CONFIGS(i).n;

    signal res_n : std_logic := '0';
    signal irq   : std_logic;
    signal bus_o : mem_out_type := MEM_OUT_NOP;
    signal bus_i : mem_in_type;

    -- the bus carries words in memory byte order
    pure function swap(d : mem_data_type) return mem_data_type is
    begin
      return d(7 downto 0) & d(15 downto 8) & d(23 downto 16) & d(31 downto 24);
    end function;
  begin

    dut : entity work.counter
      generic map (
        CLK_FREQ    => CONFIGS(i).clk_freq,
        TICK_CYCLES => CONFIGS(i).tick_cycles
        )
      port map (
        clk         => clk,
        res_n       => res_n,
        counter_out => bus_o,
        counter_in  => bus_i,
        irq         => irq
        );

    stimulus : process
      constant NAME : string := "N=" & integer'image(N);
      constant NEVER : natural := natural'high;
      variable mtime, cmp : natural;
      variable exp_irq : std_logic;
      variable moved : boolean := false;

      -- takes effect at the next rising edge
      procedure write(adr : std_logic_vector(1 downto 0); value : natural) is
      begin
        bus_o.address(1 downto 0) <= adr;
        bus_o.wrdata <= swap(std_logic_vector(to_unsigned(value, DATA_WIDTH)));
        bus_o.wr <= '1';
      end procedure;
    begin
      cmp := NEVER;            -- mtimecmp resets to all ones
      wait until falling_edge(clk);
      res_n <= '1';

      -- cycle = rising edges since reset; everything is driven and checked while clk is low
      for cycle in 0 to 15 * N loop
        mtime := cycle / N;
        bus_o <= MEM_OUT_NOP;  -- read mtime_lo
        wait for 1 ns;
        assert unsigned(swap(bus_i.rddata)) = mtime
          report "FAILED: " & NAME & ", cycle " & integer'image(cycle) & ": mtime "
          & to_hstring(swap(bus_i.rddata)) & ", expected " & integer'image(mtime)
          severity error;
        exp_irq := '1' when mtime >= cmp else '0';
        assert irq = exp_irq
          report "FAILED: " & NAME & ", cycle " & integer'image(cycle) & ": irq "
          & std_logic'image(irq) & ", expected " & std_logic'image(exp_irq)
          severity error;

        -- mtimecmp = 5 (low word first: the high word still holds the interrupt off),
        -- then 12 while the interrupt is pending
        if cycle = 0 then
          write("10", 5);
        elsif cycle = 1 then
          write("11", 0);
          cmp := 5;
        elsif mtime = 8 and not moved then
          write("10", 12);
          cmp := 12;
          moved := true;
        end if;
        wait until falling_edge(clk);
      end loop;

      report "counter bench done, " & NAME;
      done(i) <= '1';
      wait;
    end process;
  end generate;

end architecture;
