library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity wb is
    port (
        clk          : in  std_logic;
        res_n        : in  std_logic;
        stall        : in  std_logic;
        flush        : in  std_logic;

        -- from memory
        op           : in  wb_op_type;
        aluresult    : in  data_type;
        memresult    : in  data_type;
        pc_old_in    : in  pc_type;

        -- to forward and decode
        reg_write    : out reg_write_type
    );
end entity;

architecture rtl of wb is
    signal op_reg : wb_op_type;
    signal aluresult_reg, memresult_reg : data_type;
    signal pc_old_reg : pc_type;
begin
    sync : process(all) is
    begin
        if res_n = '0' then
            op_reg <= WB_NOP;
            aluresult_reg <= (others => '0');
            memresult_reg <= (others => '0');
            pc_old_reg <= (others => '0');
        elsif rising_edge(clk) then
            if (stall = '0') then
                op_reg <= op;
                aluresult_reg <= aluresult;
                memresult_reg <= memresult;
                pc_old_reg <= pc_old_in;
            end if;
            if (flush = '1') then
                op_reg <= WB_NOP;
            end if;
        end if;
    end process;

    reg_write.write <= op_reg.write;
    reg_write.reg <= op_reg.rd;
    reg_write.data <= aluresult_reg when op_reg.src = WBS_ALU else memresult_reg;
end architecture;
