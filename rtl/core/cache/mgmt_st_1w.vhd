library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.cache_pkg.all;

entity mgmt_st_1w is
  generic (
    SETS_LD  : natural := SETS_LD
  );
  port (
    clk     : in std_logic;
    res_n   : in std_logic;

    index   : in c_index_type;
    we      : in std_logic;
    we_repl : in std_logic;

    mgmt_info_in  : in c_mgmt_info;
    mgmt_info_out : out c_mgmt_info
  );
end entity;

architecture impl of mgmt_st_1w is
  --storage for the management information (tag,valid,dirty)
  type mgmt_data_type is array(SETS-1 downto 0) of c_mgmt_info;
  signal mgmt_data : mgmt_data_type := (others => ('0', '0', '0', (others => '0')));
begin
  process(clk, res_n) is
  begin
    if res_n = '0' then
      for i in mgmt_data'range loop
        mgmt_data(i).valid<='0';
        mgmt_data(i).dirty<='0';
        mgmt_data(i).replace<='0';
        mgmt_data(i).tag<=(others=>'0');
      end loop;
    elsif rising_edge(clk) then
      if we='1' then
        mgmt_data(to_integer(unsigned(index)))<=mgmt_info_in;
      elsif we_repl='1' then
        mgmt_data(to_integer(unsigned(index))).replace<=mgmt_info_in.replace;
      end if;
    end if;
  end process;

  mgmt_info_out<=mgmt_data(to_integer(unsigned(index)));

end architecture;
