-- striv: unit bench for debounce.vhd and toggle_reset.vhd. Not a miriv bench.
--
-- debounce: bounces shorter than the stable time never reach the output, a stable
-- level does, after the stable time and a few cycles of delay.
-- toggle_reset: one pulse per change of the switch, up or down, however it
-- bounces, and none for the position it has when the reset ends.
library ieee;
use ieee.std_logic_1164.all;

entity tb is
end entity;

architecture bench of tb is
  constant CLK_PERIOD : time := 10 ns;
  constant STABLE : positive := 16;
  constant DELAY : positive := 6;  -- upper bound: synchronizer and output registers

  signal clk  : std_logic := '0';
  signal done : std_logic_vector(0 to 1) := "00";
begin

  clk <= not clk after CLK_PERIOD / 2 when (and done) = '0' else '0';

  gen : for start in 0 to 1 generate
    constant LEVEL0 : std_logic := std_logic'val(start + std_logic'pos('0'));  -- position during reset
    constant NAME : string := "start level " & integer'image(start);
    signal res_n : std_logic := '0';
    signal raw   : std_logic := LEVEL0;
    signal q, valid, req : std_logic;
    signal pulses : natural := 0;
    signal q_changes : natural := 0;
  begin

    debounce_inst : entity work.debounce
      generic map (STABLE_CYCLES => STABLE)
      port map (
        clk => clk, res_n => res_n,
        data_in => raw, data_out => q, valid => valid
        );

    toggle_reset_inst : entity work.toggle_reset
      generic map (STABLE_CYCLES => STABLE)
      port map (
        clk => clk, res_n => res_n,
        switch => raw, req => req
        );

    count_p : process(clk)
      variable q_last : std_logic := '0';
    begin
      if rising_edge(clk) and res_n = '1' then
        if req = '1' then
          pulses <= pulses + 1;
        end if;
        if q /= q_last then
          q_changes <= q_changes + 1;
        end if;
        q_last := q;
      end if;
    end process;

    stimulus : process
      variable n, changes : natural := 0;

      procedure cycles(n : natural) is
      begin
        for i in 1 to n loop
          wait until falling_edge(clk);
        end loop;
      end procedure;

      procedure check(ok : boolean; msg : string) is
      begin
        assert ok report "FAILED: " & NAME & ": " & msg severity error;
      end procedure;
    begin
      cycles(3);
      res_n <= '1';
      cycles(STABLE - 4);
      check(valid = '0' and q = '0', "output before the first stable time");
      cycles(4 + DELAY);
      check(valid = '1' and q = LEVEL0, "first level taken over");
      cycles(3 * STABLE);
      check(pulses = 0, "pulse without a change of the switch");
      changes := start;
      check(q_changes = changes, "output changes at the start");

      for i in 1 to 6 loop
        -- bounce: every level lasts less than the stable time
        for k in 1 to 5 loop
          raw <= not raw;
          cycles(k * 3 - 2);
          raw <= not raw;
          cycles(STABLE - 1);
          check(q_changes = changes and pulses = n, "reaction to a bounce");
        end loop;
        raw <= not raw;
        cycles(STABLE - 1);
        check(q_changes = changes, "reaction before the stable time");
        cycles(1 + DELAY);
        n := n + 1;
        changes := changes + 1;
        check(q = raw and q_changes = changes, "level taken over");
        check(pulses = n, "one pulse per change");
        cycles(3 * STABLE);
        check(pulses = n and q_changes = changes, "quiet afterwards");
      end loop;

      report "inputs bench done, " & NAME;
      done(start) <= '1';
      wait;
    end process;
  end generate;

end architecture;
