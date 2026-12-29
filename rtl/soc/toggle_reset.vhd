-- striv: reset request from a slide switch.
--
-- Every change of the switch, up or down, gives one pulse of one cycle on req.
-- The position itself has no meaning: the one found after res_n is not a change.
library ieee;
use ieee.std_logic_1164.all;

entity toggle_reset is
  generic (
    STABLE_CYCLES : positive  -- debounce time
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;     -- must not depend on req

    switch : in  std_logic;   -- asynchronous
    req    : out std_logic
  );
end entity;

architecture rtl of toggle_reset is
  signal level, valid : std_logic;
  signal last, last_valid : std_logic;
begin

  debounce_inst : entity work.debounce
    generic map (
      STABLE_CYCLES => STABLE_CYCLES
      )
    port map (
      clk      => clk,
      res_n    => res_n,
      data_in  => switch,
      data_out => level,
      valid    => valid
      );

  edge_p : process(clk, res_n)
  begin
    if res_n = '0' then
      last <= '0';
      last_valid <= '0';
      req <= '0';
    elsif rising_edge(clk) then
      last <= level;
      last_valid <= valid;
      req <= last_valid and (level xor last);
    end if;
  end process;

end architecture;
