library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;
use work.tb_util_pkg.all;

entity tb is
end entity;

architecture bench of tb is

    constant USE_CUSTOM_MULDIV : boolean := true;
    constant CLK_PERIOD : time := 10 ns;

    signal clk : std_logic;
    signal res_n : std_logic;

    file input_file : text;
    file output_ref_file : text;

    type INPUT is
        record
            op : muldiv_op_type;
            A : std_logic_vector(DATA_WIDTH-1 downto 0);
            B : std_logic_vector(DATA_WIDTH-1 downto 0);
            start : std_logic;
        end record;

    type OUTPUT is
        record
            R : std_logic_vector(DATA_WIDTH-1 downto 0);
            busy : std_logic;
        end record;

    signal inp : INPUT := (
        MULDIV_NOP,
        (others => '0'),
        (others => '0'),
        '1'
    );
    signal outp : OUTPUT;

    impure function read_next_input(file f : text) return INPUT is
        variable l : line;
        variable result : INPUT;

        variable op_code_str : string(1 to 8);
        variable operand_a_int, operand_b_int : integer;
    begin
        l := get_next_valid_line(f);
        result.op := str_to_muldiv_op(l.all);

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
        result.busy := str_to_sl(l(1));

        return result;
    end function;

    procedure check_output(output_ref : OUTPUT) is
        variable passed : boolean;
    begin
        passed := (outp.R = output_ref.R);

        if passed then
            report " PASSED: "
            & "op=" & muldiv_op_type'image(inp.op) & " A=" & integer'image(to_integer(signed(inp.A))) & " B=" & integer'image(to_integer(signed(inp.B)))
            severity note;
        else
            report "FAILED: "
            & "op=" & muldiv_op_type'image(inp.op) & " A=" & integer'image(to_integer(signed(inp.A))) & " B=" & integer'image(to_integer(signed(inp.B))) & lf
            & "**      expected: R=" & integer'image(to_integer(signed(output_ref.R))) & lf
            & "**        actual: R=" & integer'image(to_integer(signed(outp.R))) 
            severity error;
        end if;
    end procedure;

begin

    muldiv_gen : if (USE_CUSTOM_MULDIV) generate
        muldiv2_inst : entity work.muldiv2
        port map(
            clk   => clk,
            res_n => res_n,
            op => inp.op,
            A => inp.A,
            B => inp.B,
            R => outp.R,
            busy => outp.busy,
            start => inp.start
        );
    else generate
        muldiv_inst : entity work.muldiv
        port map(
            clk   => clk,
            res_n => res_n,
            op => inp.op,
            A => inp.A,
            B => inp.B,
            R => outp.R,
            busy => outp.busy
        );
    end generate;

    stimulus : process
        variable fstatus: file_open_status;
    begin
        file_open(fstatus, input_file, "testdata/input.txt", READ_MODE);
	res_n <= '0';
        timeout(1, CLK_PERIOD);
	res_n <= '1';

        while not endfile(input_file) loop       
            if outp.busy /= '0' then
	        wait until outp.busy = '0';
                inp.start <= '1';
		timeout(1, CLK_PERIOD);
	    end if;
	    
            inp <= read_next_input(input_file);
            inp.start <= '0';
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
            if outp.busy /= '0' or not falling_edge(clk) then
	        wait until outp.busy = '0' and falling_edge(clk);
	    end if;
	    
            output_ref := read_next_output(output_ref_file);

            check_output(output_ref);
	    timeout(1, CLK_PERIOD);
        end loop;

        wait;
    end process;

    generate_clk : process
    begin
        clk_generate(clk, CLK_PERIOD);
        wait;
    end process;

end architecture;
