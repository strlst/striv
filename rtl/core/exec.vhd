library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity exec is
    port (
        clk           : in  std_logic;
        res_n         : in  std_logic;
        stall         : in  std_logic;
        flush         : in  std_logic;

        -- from decode
        op            : in  exec_op_type;
        pc_in         : in  pc_type;

        -- to mem
        pc_old_out    : out pc_type;
        pc_new_out    : out pc_type;
        aluresult     : out data_type;
        wrdata        : out data_type;
        zero          : out std_logic;

        -- towards next pipeline stages
        memop_in      : in  mem_op_type;
        memop_out     : out mem_op_type;
        wbop_in       : in  wb_op_type;
        wbop_out      : out wb_op_type;

        -- forward
        exec_op       : out exec_op_type;
        reg_write_mem : in  reg_write_type;
        reg_write_wr  : in  reg_write_type;

        os_in  : in  osext_exec_in_type;
        os_out : out osext_exec_out_type
    );
end entity;

architecture rtl of exec is

    signal pc_reg       : pc_type;
    signal op_reg       : exec_op_type;
    signal memop_reg    : mem_op_type;
    signal wbop_reg     : wb_op_type;

    signal aluA, aluB, aluR : data_type;

    signal val_fwd_rs1, val_fwd_rs2 : data_type;
    signal do_fwd_rs1, do_fwd_rs2   : std_logic;

    signal readdata1_act, readdata2_act : data_type;

begin

    os_out.aluA <= aluA;
    os_out.aluB <= aluB;
    os_out.aluR <= aluR;
    os_out.imm <= op_reg.imm;
    os_out.readdata1_act <= readdata1_act;

    -- only take muldiv/csr result when muldivop/csrop is set
    aluresult <= os_in.aluresult;

    alu_inst : entity work.alu
    port map(
        op   => op_reg.aluop,
        A    => aluA,
        B    => aluB,
        R    => aluR,
        Z    => zero
    );

    fwd_inst1 : entity work.fwd
    port map(
        reg_write_mem => reg_write_mem,
        reg_write_wb  => reg_write_wr,
        reg           => op_reg.rs1,
        val           => val_fwd_rs1,
        do_fwd        => do_fwd_rs1
    );

    fwd_inst2 : entity work.fwd
    port map(
        reg_write_mem => reg_write_mem,
        reg_write_wb  => reg_write_wr,
        reg           => op_reg.rs2,
        val           => val_fwd_rs2,
        do_fwd        => do_fwd_rs2
    );

    sync : process(all) is
    begin
        if (res_n = '0') then
            pc_reg <= (others => '0');
            op_reg <= EXEC_NOP;
            memop_reg <= MEM_NOP;
            wbop_reg <= WB_NOP;
        elsif rising_edge(clk) then
            if (stall = '0') then
                pc_reg <= pc_in;
                op_reg <= op;
                memop_reg <= memop_in;
                wbop_reg <= wbop_in;
            /*elsif (stall = '1') then  --added_fwd_fix
                if do_fwd_rs1 = '1' then --added_fwd_fix
                    op_reg.readdata1 <= val_fwd_rs1; --added_fwd_fix
                end if;
                if do_fwd_rs2 = '1' then
                    op_reg.readdata2 <= val_fwd_rs2; --added_fwd_fix
                end if; --added_fwd_fix
            */
            end if;
            if (flush = '1') then
                --pc_reg <= (others=>'0');
                op_reg <= EXEC_NOP;
                memop_reg <= MEM_NOP;
                wbop_reg <= WB_NOP;
            end if;
        end if;
    end process;

    readdata1_act <= val_fwd_rs1 when do_fwd_rs1 = '1' else op_reg.readdata1;
    readdata2_act <= val_fwd_rs2 when do_fwd_rs2 = '1' else op_reg.readdata2;

    exec : process(all) is
    begin
        -- aluA
        if (op_reg.alusrc1 = '0') then
            aluA <= std_logic_vector(resize(signed(pc_reg), 32));
        else
            aluA <= readdata1_act;
        end if;
        -- aluB
        if (op_reg.alusrc2 = '0') then
            aluB <= op_reg.imm;
        else
            aluB <= readdata2_act;
        end if;
    end process;

    pc_new_out <= to_pc_type(std_logic_vector(signed(pc_reg) + signed(op_reg.imm))) when op_reg.alusrc3 = '0' else to_pc_type(std_logic_vector(signed(op_reg.imm) + signed(readdata1_act)));
    
    pc_old_out <= pc_reg;
    wrdata <= readdata2_act;

    memop_out.branch <= memop_reg.branch;
    memop_out.mem <= memop_reg.mem;

    wbop_out <= wbop_reg;

    exec_op <= op_reg;

end architecture;
