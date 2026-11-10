library ieee;
use ieee.std_logic_1164.all;

use work.core_pkg.all;
use work.osext_core_pkg.all;
use work.op_pkg.all;

package osext_op_pkg is

    type muldiv_op_type is (
        MULDIV_NOP,
        MULDIV_MUL,
        MULDIV_MULH,
        MULDIV_MULHSU,
        MULDIV_MULHU,
        MULDIV_DIV,
        MULDIV_DIVU,
        MULDIV_REM,
        MULDIV_REMU
    );

    type csr_op_type is (
        CSR_NOP,
        CSR_CSRRW,
        CSR_CSRRS,
        CSR_CSRRC,
        CSR_CSRRWI,
        CSR_CSRRSI,
        CSR_CSRRCI
    );

    type osext_exec_op_type is
    record
        muldivop   : muldiv_op_type;
        csrop      : csr_op_type;
        csrsrc     : std_logic;
        csrread    : std_logic;
        csrwrite   : std_logic;
        csraddr    : csr_adr_type;
    end record;

    constant OSEXT_EXEC_NOP : osext_exec_op_type := (
        MULDIV_NOP,      -- muldiv_op_type
        CSR_NOP,         -- csr_op_type
        '0',             -- csrsrc
        '0',             -- csrread
        '0',             -- csrwrite
        (others => '0')  -- csraddr
    );

    type trap_op_type is
    record
        mret       : std_logic;
        mstatus    : data_type;
        mie        : data_type;
        mip        : data_type;
        mtvec      : data_type;
        int_vec    : int_vec_type;
        exc_vec    : exc_vec_type;
    end record;

    constant TRAP_NOP : trap_op_type := (
        '0',             -- mret
        (others => '0'), -- mstatus
        (others => '0'), -- mie
        (others => '0'), -- mip
        (others => '0'), -- mtvec
        (others => '0'), -- int_vec
        (others => '0')  -- exc_vec
    );

    type osext_mem_op_type is
    record
        prediction : std_logic;
        trapop     : trap_op_type;
    end record;

    constant OSEXT_MEM_NOP : osext_mem_op_type := (
        '0',      -- prediction
        TRAP_NOP  -- trapop
    );

    type wb_trap_write_type is
    record
        write : std_logic;
        data : data_type;
    end record;

    type wb_trap_op_type is
    record
        mstatus : wb_trap_write_type;
        mcause  : wb_trap_write_type;
        mepc    : wb_trap_write_type;
        mip     : wb_trap_write_type;
    end record;

    constant WBTRAP_NOP : wb_trap_op_type := (
        (data => (others => '0'), write => '0'), -- mstatus
        (data => (others => '0'), write => '0'), -- mcause
        (data => (others => '0'), write => '0'), -- mepc
        (data => (others => '0'), write => '0')  -- mip
    );

    -- OSEXT interface types

    type osext_fetch_out_type is
    record
        pc_reg : pc_type;
        instr_le_reversed : data_type;
    end record;

    type osext_fetch_in_type is
    record
        pc_bp : pc_type;
    end record;

    type osext_decode_out_type is
    record
        instr_reg : data_type;
        funct7 : std_logic_vector(6 downto 0);
        funct3 : std_logic_vector(2 downto 0);
        exc_illegal : std_logic;
    end record;

    type osext_exec_out_type is
    record
        aluA : data_type;
        aluB : data_type;
        aluR : data_type;
        imm : data_type;
        readdata1_act : data_type;
    end record;

    type osext_exec_in_type is
    record
        aluresult : data_type;
    end record;

    type osext_mem_out_type is
    record
        pc_old_reg : pc_type;
        pc_new_reg : pc_type;
        aluresult_reg : data_type;
        branch_reg : branch_type;
        zero_reg : std_logic;
        exc_load : std_logic;
        exc_store : std_logic;
    end record;

    type osext_mem_in_type is
    record
        pc_new_out : pc_type;
        pcsrc : std_logic;
    end record;

end package;
