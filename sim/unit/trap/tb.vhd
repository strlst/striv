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

    constant CLK_PERIOD : time := 10 ns;

    signal clk : std_logic;

    file input_file : text;
    file output_ref_file : text;

    type INPUT is
    record
        trapop : trap_op_type;
        pc_in  : pc_type;
    end record;

    type OUTPUT is
    record
        trap     : std_logic;
        pc_out   : pc_type;
        wbtrapop : wb_trap_op_type;
    end record;

    signal inp : INPUT := (
        TRAP_NOP, -- trapop
        (others => '0') -- pc_in
    );
    signal outp : OUTPUT;

    impure function read_next_input(file f : text) return INPUT is
        variable l : line;
        variable result : INPUT;
    begin
        -- trapop.mret
        l := get_next_valid_line(f);
        result.trapop.mret := str_to_sl(l(1));

        -- trapop.mstatus
        l := get_next_valid_line(f);
        result.trapop.mstatus := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop.mie
        l := get_next_valid_line(f);
        result.trapop.mie := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop.mip
        l := get_next_valid_line(f);
        result.trapop.mip := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop.mtvec
        l := get_next_valid_line(f);
        result.trapop.mtvec := bin_to_slv(l.all, DATA_WIDTH);

        -- trapop.exc_vec
        l := get_next_valid_line(f);
        result.trapop.exc_vec := bin_to_slv(l.all, EXC_VEC_WIDTH);

        -- trapop.int_vec
        l := get_next_valid_line(f);
        result.trapop.int_vec := bin_to_slv(l.all, INT_VEC_WIDTH);

        -- pc_in
        l := get_next_valid_line(f);
        result.pc_in := bin_to_slv(l.all, PC_WIDTH);

        return result;
    end function;

    impure function read_next_output(file f : text) return OUTPUT is
        variable l : line;
        variable result : OUTPUT;
    begin
        -- trap
        l := get_next_valid_line(f);
        result.trap := str_to_sl(l(1));

        -- pc_out
        l := get_next_valid_line(f);
        result.pc_out := bin_to_slv(l.all, PC_WIDTH);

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

        return result;
    end function;

    function cause_to_string(cause : std_logic_vector(DATA_WIDTH - 1 downto 0)) return string is
    begin
        case cause is
            when "0" & std_logic_vector(to_unsigned(EXC_CODE_ILLEGAL_INSTR, DATA_WIDTH - 1)) => return "EXC_ILLEGAL_INSTR";
            when "0" & std_logic_vector(to_unsigned(EXC_CODE_BREAKPOINT, DATA_WIDTH - 1)) => return "EXC_BREAKPOINT";
            when "0" & std_logic_vector(to_unsigned(EXC_CODE_LOAD_MISALIGNED, DATA_WIDTH - 1)) => return "EXC_LOAD_MISALIGNED";
            when "0" & std_logic_vector(to_unsigned(EXC_CODE_STORE_MISALIGNED, DATA_WIDTH - 1)) => return "EXC_STORE_MISALIGNED";
            when "0" & std_logic_vector(to_unsigned(EXC_CODE_M_ENV_CALL, DATA_WIDTH - 1)) => return "EXC_M_ENV_CALL";
            when "1" & std_logic_vector(to_unsigned(INT_CODE_M_SOFTWARE, DATA_WIDTH - 1)) => return "INT_M_SOFT";
            when "1" & std_logic_vector(to_unsigned(INT_CODE_M_EXTERNAL, DATA_WIDTH - 1)) => return "INT_M_EXT";
            when "1" & std_logic_vector(to_unsigned(INT_CODE_M_TIMER, DATA_WIDTH - 1)) => return "INT_M_TIM";
            when std_logic_vector(to_unsigned(0, DATA_WIDTH)) => return "NONE";
            when others => return "UNIMPLEMENTED!";
        end case;
    end function;

    procedure check_output(output_ref : OUTPUT) is
        variable passed : boolean;
    begin
        passed := (outp = output_ref);

        if passed then
            report " PASSED: "
            & "trapop.mret=" & to_string(inp.trapop.mret)
            & " trapop.exc_vec=" & to_string(inp.trapop.exc_vec)
            & " trapop.int_vec=" & to_string(inp.trapop.int_vec)
            & " trapop.mstatus=" & to_string(inp.trapop.mstatus)
            & " trapop.mie=" & to_string(inp.trapop.mie)
            & " trapop.mip=" & to_string(inp.trapop.mip)
            & " trapop.mtvec=" & to_string(inp.trapop.mtvec)
            & " pc_in=" & to_string(inp.pc_in) & lf
            severity note;
        else
            report "FAILED: "
            & "trapop.mret=" & to_string(inp.trapop.mret) & lf
            & "**                trapop.mstatus=" & to_string(inp.trapop.mstatus)
            & " (mstatus_mie=" & to_string(inp.trapop.mstatus(MS_MIE)) & ")" & lf
            & "**                trapop.mie=" & to_string(inp.trapop.mie)
            & " (mie_m_soft=" & to_string(inp.trapop.mie(INT_CODE_M_SOFTWARE)) & ", mie_m_ext=" & to_string(inp.trapop.mie(INT_CODE_M_EXTERNAL)) & ", mie_m_tim=" & to_string(inp.trapop.mie(INT_CODE_M_TIMER)) & ")" & lf
            & "**                trapop.mip=" & to_string(inp.trapop.mip)
            & " (mip_m_soft=" & to_string(inp.trapop.mip(INT_CODE_M_SOFTWARE)) & ", mip_m_ext=" & to_string(inp.trapop.mip(INT_CODE_M_EXTERNAL)) & ", mip_m_tim=" & to_string(inp.trapop.mip(INT_CODE_M_TIMER)) & ")" & lf
            & "**                trapop.mtvec=" & to_string(inp.trapop.mtvec)
            & " (mtvec_mode=" & to_string(inp.trapop.mtvec(1 downto 0)) & ")" & lf
            & "**                trapop.exc_vec=" & to_string(inp.trapop.exc_vec)
            & " (exc_illegal_instr=" & to_string(inp.trapop.exc_vec(EXC_CODE_ILLEGAL_INSTR))
            & ", exc_breakpoint=" & to_string(inp.trapop.exc_vec(EXC_CODE_BREAKPOINT))
            & ", exc_load_misaligned=" & to_string(inp.trapop.exc_vec(EXC_CODE_LOAD_MISALIGNED))
            & ", exc_store_misaligned=" & to_string(inp.trapop.exc_vec(EXC_CODE_STORE_MISALIGNED))
            & ", exc_m_env_call=" & to_string(inp.trapop.exc_vec(EXC_CODE_M_ENV_CALL))
            & ")" & lf
            & "**                trapop.int_vec=" & to_string(inp.trapop.int_vec) & " (int_m_soft=" & to_string(inp.trapop.int_vec(INT_CODE_M_SOFTWARE)) & ", int_m_ext=" & to_string(inp.trapop.int_vec(INT_CODE_M_EXTERNAL)) & ", int_m_tim=" & to_string(inp.trapop.int_vec(INT_CODE_M_TIMER)) & ")" & lf
            & "**                pc_in=" & to_string(inp.pc_in) & lf
            & lf
            & "**      expected: trap=" & to_string(output_ref.trap) & lf
            & "**                pc_out=" & to_string(output_ref.pc_out) & lf
            & "**                wbtrapop.mstatus=" & to_string(output_ref.wbtrapop.mstatus.data)
            & " (mstatus_mie=" & to_string(output_ref.wbtrapop.mstatus.data(MS_MIE))
            & ", write=" & to_string(output_ref.wbtrapop.mstatus.write)
            & ")" & lf
            & "**                wbtrapop.mcause=" & to_string(output_ref.wbtrapop.mcause.data)
            & " (mcause=" & cause_to_string(output_ref.wbtrapop.mcause.data)
            & ", write=" & to_string(output_ref.wbtrapop.mcause.write)
            & ")" & lf
            & "**                wbtrapop.mepc=" & to_string(output_ref.wbtrapop.mepc.data)
            & " (write=" & to_string(output_ref.wbtrapop.mepc.write)
            & ")" & lf
            & "**                wbtrapop.mip=" & to_string(output_ref.wbtrapop.mip.data)
            & " (mip_m_soft=" & to_string(output_ref.wbtrapop.mip.data(INT_CODE_M_SOFTWARE))
            & ", mip_m_ext=" & to_string(output_ref.wbtrapop.mip.data(INT_CODE_M_EXTERNAL))
            & ", mip_m_tim=" & to_string(output_ref.wbtrapop.mip.data(INT_CODE_M_TIMER))
            & ", write=" & to_string(output_ref.wbtrapop.mip.write)
            & ")" & lf
            & lf
            & "**        actual: trap=" & to_string(outp.trap) & lf
            & "**                pc_out=" & to_string(outp.pc_out) & lf
            & "**                wbtrapop.mstatus=" & to_string(outp.wbtrapop.mstatus.data)
            & " (mstatus_mie=" & to_string(outp.wbtrapop.mstatus.data(MS_MIE))
            & ", write=" & to_string(outp.wbtrapop.mstatus.write)
            & ")" & lf
            & "**                wbtrapop.mcause=" & to_string(outp.wbtrapop.mcause.data)
            & " (mcause=" & cause_to_string(outp.wbtrapop.mcause.data)
            & ", write=" & to_string(outp.wbtrapop.mcause.write)
            & ")" & lf
            & "**                wbtrapop.mepc=" & to_string(outp.wbtrapop.mepc.data)
            & " (write=" & to_string(outp.wbtrapop.mepc.write)
            & ")" & lf
            & "**                wbtrapop.mip=" & to_string(outp.wbtrapop.mip.data)
            & " (mip_m_soft=" & to_string(outp.wbtrapop.mip.data(INT_CODE_M_SOFTWARE))
            & ", mip_m_ext=" & to_string(outp.wbtrapop.mip.data(INT_CODE_M_EXTERNAL))
            & ", mip_m_tim=" & to_string(outp.wbtrapop.mip.data(INT_CODE_M_TIMER))
            & ", write=" & to_string(outp.wbtrapop.mip.write)
            & ")" & lf
            & lf
            severity error;
        end if;
    end procedure;

begin

    trap_inst : entity work.trap
    port map (
        enable => '1',
        trapop => inp.trapop,
        pc_in => inp.pc_in,
        trap => outp.trap,
        pc_out => outp.pc_out,
        wbtrapop => outp.wbtrapop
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
