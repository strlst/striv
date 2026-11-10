library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.op_pkg.all;
use work.core_pkg.all;
use work.osext_op_pkg.all;
use work.osext_core_pkg.all;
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
        stall : std_logic;
        op : csr_op_type;
        writedata : data_type;
        csraddr : csr_adr_type;
        csrread : std_logic;
        csrwrite : std_logic;
        wbtrapop : wb_trap_op_type;
        trapop_in : trap_op_type;
    end record;

    type OUTPUT is
    record
        trapop_out : trap_op_type;
        readdata : data_type;
    end record;

    signal inp : INPUT := (
        '0', -- stall
        CSR_NOP, -- op
        (others => '0'), -- writedata
        (others => '0'), -- csraddr
        '0', -- csrread
        '0', -- csrwrite
        WBTRAP_NOP, -- wbtrapop
        TRAP_NOP -- trapop_in
    );
    signal outp : OUTPUT;

    impure function read_next_input(file f : text) return INPUT is
        variable l : line;
        variable result : INPUT;
    begin
        -- stall
        l := get_next_valid_line_report_comments(f);
        result.stall := str_to_sl(l(1));

        -- op
        l := get_next_valid_line(f);
        result.op := str_to_csr_op(l.all);

        -- writedata
        l := get_next_valid_line(f);
        result.writedata := bin_to_slv(l.all, DATA_WIDTH);

        -- csraddr
        l := get_next_valid_line(f);
        result.csraddr := bin_to_slv(l.all, CSR_WIDTH);

        -- csrread
        l := get_next_valid_line(f);
        result.csrread := str_to_sl(l(1));

        -- csrwrite
        l := get_next_valid_line(f);
        result.csrwrite := str_to_sl(l(1));

        -- wbtrapop.mstatus.data
        l := get_next_valid_line(f);
        result.wbtrapop.mstatus.data := bin_to_slv(l.all, DATA_WIDTH);

        -- wbtrapop.mstatus.write
        l := get_next_valid_line(f);
        result.wbtrapop.mstatus.write := str_to_sl(l(1));

        -- wbtrapop.mcause.data
        l := get_next_valid_line(f);
        result.wbtrapop.mcause.data := bin_to_slv(l.all, DATA_WIDTH);

        -- wbtrapop.mcause.write
        l := get_next_valid_line(f);
        result.wbtrapop.mcause.write := str_to_sl(l(1));

        -- wbtrapop.mepc.data
        l := get_next_valid_line(f);
        result.wbtrapop.mepc.data := bin_to_slv(l.all, DATA_WIDTH);

        -- wbtrapop.mepc.write
        l := get_next_valid_line(f);
        result.wbtrapop.mepc.write := str_to_sl(l(1));

        -- wbtrapop.mip.data
        l := get_next_valid_line(f);
        result.wbtrapop.mip.data := bin_to_slv(l.all, DATA_WIDTH);

        -- wbtrapop.mip.write
        l := get_next_valid_line(f);
        result.wbtrapop.mip.write := str_to_sl(l(1));

        -- empty trapop_in (not processed by csr, only passed on)
        result.trapop_in := TRAP_NOP;

        return result;
    end function;

    impure function read_next_output(file f : text) return OUTPUT is
        variable l : line;
        variable result : OUTPUT;
    begin
        -- readdata
        l := get_next_valid_line(f);
        result.readdata := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop_out.mret
        l := get_next_valid_line(f);
        result.trapop_out.mret := str_to_sl(l(1));

        -- trapop_out.mstatus
        l := get_next_valid_line(f);
        result.trapop_out.mstatus := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop_out.mie
        l := get_next_valid_line(f);
        result.trapop_out.mie := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop_out.mip
        l := get_next_valid_line(f);
        result.trapop_out.mip := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop_out.mtvec
        l := get_next_valid_line(f);
        result.trapop_out.mtvec := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop_out.int_vec
        l := get_next_valid_line(f);
        result.trapop_out.int_vec := bin_to_slv(l.all, INT_VEC_WIDTH);

        -- trapop_out.exc_vec
        l := get_next_valid_line(f);
        result.trapop_out.exc_vec := bin_to_slv(l.all, EXC_VEC_WIDTH);

        return result;
    end function;

    procedure check_output(output_ref : OUTPUT) is
        variable passed : boolean;
    begin
        passed := (outp = output_ref);

        if passed then
            report " PASSED: "
            & "op=" & csr_op_type'image(inp.op)
            & " stall=" & to_string(inp.stall)
            & " writedata=" & to_string(inp.writedata)
            & " csraddr=0x" & to_hex_string(inp.csraddr)
            & " csrread=" & to_string(inp.csrread)
            & " csrwrite=" & to_string(inp.csrwrite)
            & " wbtrapop=(mstatus=0x" & to_hex_string(inp.wbtrapop.mstatus.data)
            & ", mstatus.write=" & to_string(inp.wbtrapop.mstatus.write)
            & ", mcause=0x" & to_hex_string(inp.wbtrapop.mcause.data)
            & ", mcause.write=" & to_string(inp.wbtrapop.mcause.write)
            & ", mepc=0x" & to_hex_string(inp.wbtrapop.mepc.data)
            & ", mepc.write=" & to_string(inp.wbtrapop.mepc.write)
            & ", mip=0x" & to_hex_string(inp.wbtrapop.mip.data)
            & ", mip.write=" & to_string(inp.wbtrapop.mip.write)
            & ")"
            severity note;
        else
            report "FAILED: "
            & "op=" & csr_op_type'image(inp.op)
            & " stall=" & to_string(inp.stall)
            & " writedata=" & to_string(inp.writedata)
            & " csraddr=0x" & to_hex_string(inp.csraddr)
            & " csrread=" & to_string(inp.csrread)
            & " csrwrite=" & to_string(inp.csrwrite)
            & " wbtrapop=(mstatus=0x" & to_hex_string(inp.wbtrapop.mstatus.data)
            & ", mstatus.write=" & to_string(inp.wbtrapop.mstatus.write)
            & ", mcause=0x" & to_hex_string(inp.wbtrapop.mcause.data)
            & ", mcause.write=" & to_string(inp.wbtrapop.mcause.write)
            & ", mepc=0x" & to_hex_string(inp.wbtrapop.mepc.data)
            & ", mepc.write=" & to_string(inp.wbtrapop.mepc.write)
            & ", mip=0x" & to_hex_string(inp.wbtrapop.mip.data)
            & ", mip.write=" & to_string(inp.wbtrapop.mip.write)
            & ")"
            & lf
            & "**      expected: readdata=" & to_string(output_ref.readdata)
            & " trapop_out=(mret=" & to_string(output_ref.trapop_out.mret)
            & ", mstatus=0x" & to_hex_string(output_ref.trapop_out.mstatus)
            & ", mie=0x" & to_hex_string(output_ref.trapop_out.mie)
            & ", mip=0x" & to_hex_string(output_ref.trapop_out.mip)
            & ", mtvec=0x" & to_hex_string(output_ref.trapop_out.mtvec)
            & ", int_vec=0x" & to_hex_string(output_ref.trapop_out.int_vec)
            & ", exc_vec=0x" & to_hex_string(output_ref.trapop_out.exc_vec)
            & ")"
            & lf
            & "**        actual: readdata=" & to_string(outp.readdata)
            & " trapop_out=(mret=" & to_string(outp.trapop_out.mret)
            & ", mstatus=0x" & to_hex_string(outp.trapop_out.mstatus)
            & ", mie=0x" & to_hex_string(outp.trapop_out.mie)
            & ", mip=0x" & to_hex_string(outp.trapop_out.mip)
            & ", mtvec=0x" & to_hex_string(outp.trapop_out.mtvec)
            & ", int_vec=0x" & to_hex_string(outp.trapop_out.int_vec)
            & ", exc_vec=0x" & to_hex_string(outp.trapop_out.exc_vec)
            & ")"
            severity error;
        end if;
    end procedure;

begin

    csr_inst : entity work.csr
    port map (
        -- aux
        clk   => clk,
        res_n => '1',
        stall => inp.stall,
        -- inputs
        op => inp.op,
        writedata => inp.writedata,
        csraddr => inp.csraddr,
        csrread => inp.csrread,
        csrwrite => inp.csrwrite,
        wbtrapop => inp.wbtrapop,
        trapop_in => inp.trapop_in,
        -- outputs
        trapop_out => outp.trapop_out,
        readdata => outp.readdata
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
