library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;

entity regfile is
  port (
    clk              : in  std_logic;
    res_n            : in  std_logic;
    stall            : in  std_logic;
    rdaddr1, rdaddr2 : in  reg_adr_type;
    rddata1, rddata2 : out data_type;
    wraddr           : in  reg_adr_type;
    wrdata           : in  data_type;
    regwrite         : in  std_logic
  );
end entity;

architecture rtl of regfile is
  type regfile_type is array(0 to REG_COUNT-1) of data_type;
  signal regfile : regfile_type := (others => (others => '0'));
  signal rdaddr1_reg, rdaddr2_reg : reg_adr_type;
begin
  process(clk, res_n)
  begin
    if res_n = '0' then
      rdaddr1_reg<=(others=>'0');
      rdaddr2_reg<=(others=>'0');
    elsif rising_edge(clk) then
      if stall='0' then
        rdaddr1_reg<=rdaddr1;
        rdaddr2_reg<=rdaddr2;
      end if;
    end if;
  end process;

  process(regfile, rdaddr1_reg, rdaddr2_reg, stall, regwrite, wraddr, wrdata)
  begin
    rddata1<=regfile(to_integer(unsigned(rdaddr1_reg)));
    if stall='0' and rdaddr1_reg=wraddr and regwrite='1' and unsigned(wraddr)/=0 then
      --if(rdaddr1_reg=wraddr and regwrite='1' and unsigned(wraddr)/=0) then
      rddata1<=wrdata;
    end if;
    rddata2<=regfile(to_integer(unsigned(rdaddr2_reg)));
    if stall='0' and rdaddr2_reg=wraddr and regwrite='1' and unsigned(wraddr)/=0 then
      --if(rdaddr2_reg=wraddr and regwrite='1' and unsigned(wraddr)/=0) then
      rddata2<=wrdata;
    end if;
  end process;

  process (clk)
  begin
    if rising_edge(clk) then
      --if(stall='0' and regwrite='1' and unsigned(wraddr)/= 0) then
      if regwrite='1' and unsigned(wraddr)/= 0 then
        regfile(to_integer(unsigned(wraddr)))<=wrdata;
      end if;
    end if;
  end process;
end architecture;
