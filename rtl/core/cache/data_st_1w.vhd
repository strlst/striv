library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.cache_pkg.all;
use work.single_clock_rw_ram_pkg.all;

entity data_st_1w is
  generic (
    SETS_LD  : natural := SETS_LD
  );
  port (
    clk       : in std_logic;

    we        : in std_logic;
    rd        : in std_logic;
    index     : in c_index_type;
    byteena   : in mem_byteena_type;

    data_in   : in mem_data_type;
    data_out  : out mem_data_type
  );
end entity;

architecture impl of data_st_1w is
  constant NUM_RAMS : natural := (DATA_WIDTH/8);
  constant DATA_WIDTH_RAM : natural := 8;
  type data_ram_arr is array(NUM_RAMS-1 downto 0) of std_logic_vector(DATA_WIDTH_RAM-1 downto 0);
  signal data_out_ram : data_ram_arr := (others => (others => '0'));
  signal data_in_ram : data_ram_arr;
  signal rd_ram, we_ram : std_logic_vector(SETS-1 downto 0);
begin
  single_clock_rw_ram_inst : for i in 0 to NUM_RAMS-1 generate
    single_clock_rw_ram_inst : entity work.single_clock_rw_ram
      generic map(
        ADDR_WIDTH => SETS_LD,
        DATA_WIDTH => DATA_WIDTH_RAM
        )
      port map(
        clk             => clk,
        data_in         => data_in_ram(i),
        write_address   => index,
        read_address    => index,
        we              => we_ram(i),
        data_out        => data_out_ram(i)
        );
  end generate;

  process(all) is
  begin
    for i in 0 to NUM_RAMS-1 loop
      --we
      if we='1' then
        we_ram(i)<=byteena(i);
      else
        we_ram(i)<='0';
      end if;
      --rd
      --if(rd='1') then
      --  rd_ram(i)<=byteena(i);
      --else
      --  rd_ram(i)<='0';
      --end if;
      --data_in_ram
      if byteena(i)='1' then
        data_in_ram(i)<=data_in(((i+1)*DATA_WIDTH_RAM)-1 downto i*DATA_WIDTH_RAM);
      else
        data_in_ram(i)<=(others=>'0'); --shouldn't be required
      end if;
      --data_out
      if byteena(i)='1' then
        data_out(((i+1)*DATA_WIDTH_RAM)-1 downto i*DATA_WIDTH_RAM)<=data_out_ram(i);
      else
        data_out(((i+1)*DATA_WIDTH_RAM)-1 downto i*DATA_WIDTH_RAM)<=(others=>'0');
      end if;
    end loop;
  end process;
end architecture;
