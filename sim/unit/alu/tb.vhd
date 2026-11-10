library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.op_pkg.all;
use work.core_pkg.all;
use work.mem_pkg.all;
use work.tb_util_pkg.all;

entity tb is
end entity;

architecture bench of tb is

    constant CLK_PERIOD : time := 10 ns;

    signal clk : std_logic;

    file input_file : text;
    file output_ref_file : text;

    type INPUT is
        record
            op : alu_op_type;
            A : std_logic_vector(DATA_WIDTH-1 downto 0);
            B : std_logic_vector(DATA_WIDTH-1 downto 0);
        end record;

    type OUTPUT is
        record
            R : std_logic_vector(DATA_WIDTH-1 downto 0);
            Z : std_logic;
        end record;

    signal inp : INPUT := (
        ALU_NOP,
        (others => '0'),
        (others => '0')
    );
    signal outp : OUTPUT;

    impure function read_next_input(file f : text) return INPUT is
        variable l : line;
        variable result : INPUT;

        variable op_code_str : string(1 to 8);
        variable operand_a_int, operand_b_int : integer;
    begin
        l := get_next_valid_line(f);
        result.op := str_to_alu_op(l.all);

        l := get_next_valid_line(f);
        read(l, operand_a_int);
        result.A := std_logic_vector(to_signed(operand_a_int, result.A'length));

        l := get_next_valid_line(f);
        read(l, operand_b_int);
        result.B := std_logic_vector(to_signed(operand_b_int, result.B'length));

        return result;
    end function;

    impure function read_next_output(file f : text) return OUTPUT is
        variable l : line;
        variable result : OUTPUT;

        variable R_int : integer;
    begin
        l := get_next_valid_line(f);
        read(l, R_int);
        result.R := std_logic_vector(to_signed(R_int, result.R'length));

        l := get_next_valid_line(f);
        result.Z := str_to_sl(l(1));

        return result;
    end function;

    procedure check_output(output_ref : OUTPUT) is
        variable passed : boolean;
    begin
        passed := (outp = output_ref);

        if passed then
            report " PASSED: "
            & "op=" & alu_op_type'image(inp.op) & " A=" & integer'image(to_integer(signed(inp.A))) & " B=" & integer'image(to_integer(signed(inp.B)))
            severity note;
        else
            report "FAILED: "
            & "op=" & alu_op_type'image(inp.op) & " A=" & integer'image(to_integer(signed(inp.A))) & " B=" & integer'image(to_integer(signed(inp.B))) & lf
            & "**      expected: R=" & integer'image(to_integer(signed(output_ref.R))) & " Z=" & std_logic'image(output_ref.Z) & lf
            & "**        actual: R=" & integer'image(to_integer(signed(outp.R))) & " Z=" & std_logic'image(outp.Z)
            severity error;
        end if;
    end procedure;

begin

    alu_inst : entity work.alu
        port map
        (
            op => inp.op,
            A => inp.A,
            B => inp.B,
            R => outp.R,
            Z => outp.Z
        );

    stimulus : process
        variable fstatus: file_open_status;
    begin
        file_open(fstatus, input_file, "testdata/input.txt", READ_MODE);

        timeout(1, CLK_PERIOD);

        while not endfile(input_file) loop
            timeout(1, CLK_PERIOD);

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

        timeout(1, CLK_PERIOD);

        while not endfile(output_ref_file) loop
            timeout(2, CLK_PERIOD);

            output_ref := read_next_output(output_ref_file);

            check_output(output_ref);
        end loop;

        wait;
    end process;

    generate_clk : process
    begin
        clk_generate(clk, CLK_PERIOD);
        wait;
    end process;

end architecture;
