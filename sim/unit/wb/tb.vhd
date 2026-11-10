library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.mem_pkg.all;
use work.op_pkg.all;
use work.core_pkg.all;
use work.tb_util_pkg.all;

entity tb is
end entity;

architecture bench of tb is

    constant CLK_PERIOD : time := 10 ns;

    signal clk, res_n : std_logic;

    file input_file : text;
    file output_ref_file : text;

    type INPUT is
        record
            stall : std_logic;
            flush : std_logic;
            op : wb_op_type;
            aluresult : std_logic_vector(DATA_WIDTH-1 downto 0);
            memresult : std_logic_vector(DATA_WIDTH-1 downto 0);
            old_pc    : pc_type;
        end record;

    type OUTPUT is
        record
            reg_write : reg_write_type;
        end record;

    signal inp : INPUT := (
        '0',
        '0',
        WB_NOP,
        (others => '0'),
        (others => '0'),
        (others => '0')
    );

    signal outp : OUTPUT;

    impure function read_next_input(file f : text) return INPUT is
        variable l : line;
        variable result : INPUT;
    begin
        l := get_next_valid_line(f);
        result.stall := str_to_sl(l(1));

        l := get_next_valid_line(f);
        result.flush := str_to_sl(l(1));

        l := get_next_valid_line(f);
        result.op.rd := bin_to_slv(l.all, result.op.rd'length);

        l := get_next_valid_line(f);
        result.op.write := str_to_sl(l(1));

        l := get_next_valid_line(f);
        result.op.src := str_to_wbs_op(l.all);

        l := get_next_valid_line(f);
        result.aluresult := bin_to_slv(l.all, result.aluresult'length);

        l := get_next_valid_line(f);
        result.memresult := bin_to_slv(l.all, result.memresult'length);

        l := get_next_valid_line(f);
        result.old_pc := bin_to_slv(l.all, result.old_pc'length);

        return result;
    end function;

    impure function read_next_output(file f : text) return OUTPUT is
        variable l : line;
        variable result : OUTPUT;
    begin
        l := get_next_valid_line(f);
        result.reg_write.reg := bin_to_slv(l.all, result.reg_write.reg'length);

        l := get_next_valid_line(f);
        result.reg_write.data := bin_to_slv(l.all, result.reg_write.data'length);

        l := get_next_valid_line(f);
        result.reg_write.write := str_to_sl(l(1));

        return result;
    end function;

    procedure check_output(output_ref : OUTPUT) is
        variable passed : boolean;
    begin
        passed := (outp = output_ref);

        if passed then
            report " PASSED" severity note;
        else
            report "FAILED" severity error;
        end if;
    end procedure;

begin

    wb_inst : entity work.wb
        port map
        (
            clk => clk,
            res_n => res_n,
            stall => inp.stall,
            flush => inp.flush,
            op => inp.op,
            aluresult => inp.aluresult,
            memresult => inp.memresult,
            pc_old_in => inp.old_pc,
            reg_write => outp.reg_write
        );

    stimulus : process
        variable fstatus: file_open_status;
    begin
        file_open(fstatus, input_file, "testdata/input.txt", READ_MODE);

        res_n <= '0';
        wait for CLK_PERIOD/2;
        res_n <= '1';
        --reset(res_n, CLK_PERIOD/2);

        timeout(1, CLK_PERIOD/4);

        while not endfile(input_file) loop
            inp <= read_next_input(input_file);

            timeout(1, CLK_PERIOD);
        end loop;

        wait;
    end process;

    output_checker : process
        variable fstatus: file_open_status;
        variable output_ref : OUTPUT;
    begin
        file_open(fstatus, output_ref_file, "testdata/output.txt", READ_MODE);

        timeout(1, CLK_PERIOD/2);

        timeout(1, CLK_PERIOD/4);

        while not endfile(output_ref_file) loop
            timeout(1, CLK_PERIOD/2);

            output_ref := read_next_output(output_ref_file);

            check_output(output_ref);

            timeout(1, CLK_PERIOD/2);
        end loop;

        wait;
    end process;

    generate_clk : process
    begin
        clk_generate(clk, CLK_PERIOD);
        wait;
    end process;

end architecture;
