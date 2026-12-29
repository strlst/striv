-- striv: synchronizer and debouncer for one mechanical input (button, switch).
--
-- data_out takes over the level of data_in once it has been the same for
-- STABLE_CYCLES cycles. valid goes high together with the first level taken
-- over after reset; until then data_out is '0' whatever the input is.
library ieee;
use ieee.std_logic_1164.all;

entity debounce is
  generic (
    STABLE_CYCLES : positive
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    data_in  : in  std_logic;  -- asynchronous
    data_out : out std_logic;
    valid    : out std_logic
  );
end entity;

architecture rtl of debounce is
  signal level, last : std_logic;
  signal cnt : natural range 0 to STABLE_CYCLES - 1;
begin

  sync_inst : entity work.sync
    generic map (
      SYNC_STAGES => 2,
      RESET_VALUE => '0'
      )
    port map (
      clk      => clk,
      res_n    => res_n,
      data_in  => data_in,
      data_out => level
      );

  stable_p : process(clk, res_n)
  begin
    if res_n = '0' then
      last <= '0';
      cnt <= 0;
      data_out <= '0';
      valid <= '0';
    elsif rising_edge(clk) then
      last <= level;
      if level /= last then
        cnt <= 0;
      elsif cnt /= STABLE_CYCLES - 1 then
        cnt <= cnt + 1;
      else
        data_out <= last;
        valid <= '1';
      end if;
    end if;
  end process;

end architecture;
