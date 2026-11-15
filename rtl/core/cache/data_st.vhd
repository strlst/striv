library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.cache_pkg.all;
use work.single_clock_rw_ram_pkg.all;

entity data_st is
  generic (
    SETS_LD  : natural := SETS_LD;
    WAYS_LD  : natural := WAYS_LD
  );
  port (
    clk        : in std_logic;

    we         : in std_logic;
    rd         : in std_logic;
    way        : in c_way_type;
    index      : in c_index_type;
    byteena    : in mem_byteena_type;

    data_in    : in mem_data_type;
    data_out   : out mem_data_type
  );
end entity;

architecture impl of data_st is
  type data_out_arr is array(WAYS-1 downto 0) of std_logic_vector(DATA_WIDTH-1 downto 0);
  signal data_out_ds1w : data_out_arr;
  signal rd_ds1w, we_ds1w : std_logic_vector(WAYS-1 downto 0);
begin
  data_st_1w_inst : for i in 0 to WAYS-1 generate
    data_st_1w_inst : entity work.data_st_1w
      generic map(
        SETS_LD  => SETS_LD
        )
      port map(
        clk      => clk,
        we       => we_ds1w(i),
        rd       => rd_ds1w(i),
        index    => index,
        byteena  => byteena,
        data_in  => data_in,
        data_out => data_out_ds1w(i)
        );
  end generate;

  DM : if WAYS_LD=0 generate
    process(all) is
    begin
      --we
      we_ds1w(0)<=we;
      --rd
      rd_ds1w(0)<=rd;
      --data_out
      data_out<=data_out_ds1w(0);
    end process;
  end generate;

  SA : if WAYS_LD>0 generate
    process(all) is
    begin
      --we
      we_ds1w<=(others=>'0');
      we_ds1w(to_integer(unsigned(way)))<=we;
      --rd
      rd_ds1w<=(others=>'0');
      rd_ds1w(to_integer(unsigned(way)))<=rd;
      --data_out
      data_out<=data_out_ds1w(to_integer(unsigned(way)));
    end process;
  end generate;

end architecture;
