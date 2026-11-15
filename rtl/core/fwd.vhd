library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;

entity fwd is
  port (
    -- from MEM
    reg_write_mem : in reg_write_type;

    -- from WB
    reg_write_wb  : in reg_write_type;

    -- from/to EXEC
    reg    : in  reg_adr_type;
    val    : out data_type;
    do_fwd : out std_logic
  );
end entity;

architecture rtl of fwd is
  signal fwd_mem, fwd_wb : std_logic := '0';
begin
  mem : process(all) is
  begin
    fwd_mem <= '0';
    if reg_write_mem.write = '1' and reg_write_mem.reg = reg then
      if reg_write_mem.reg /= ZERO_REG then
        fwd_mem <= '1';
      end if;
    end if;
  end process;

  wb : process(all) is
  begin
    fwd_wb <= '0';
    if reg_write_wb.write = '1' and reg_write_wb.reg = reg then
      if reg_write_wb.reg /= ZERO_REG then
        fwd_wb <= '1';
      end if;
    end if;
  end process;

  do_fwd <= fwd_mem or fwd_wb;

  val <= reg_write_mem.data when fwd_mem = '1' else
    reg_write_wb.data when fwd_wb = '1' else
    (others => '0');
end architecture;
