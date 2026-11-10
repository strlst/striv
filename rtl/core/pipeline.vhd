library ieee;
use ieee.std_logic_1164.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity pipeline is
    port (
        clk   : in  std_logic;
        res_n : in  std_logic;

        -- interrupt requests
        ext_irq : in  std_logic;
        tim_irq : in  std_logic;

        -- instruction interface
        mem_i_out : out mem_out_type;
        mem_i_in  : in  mem_in_type;

        -- data interface
        mem_d_out : out mem_out_type;
        mem_d_in  : in  mem_in_type
    );
end entity;

architecture impl of pipeline is
    signal stall_fe : std_logic;
    signal stall_de : std_logic;
    signal stall_ex : std_logic;
    signal stall_mem : std_logic;
    signal stall_wb : std_logic;

    signal flush_fe : std_logic;
    signal flush_de : std_logic;
    signal flush_ex : std_logic;
    signal flush_mem : std_logic;
    signal flush_wb : std_logic;

    signal ctrl_fe_pcsrc : std_logic;
    signal fe_ctrl_mem_busy : std_logic;

    signal mem_ctrl_pcsrc : std_logic;
    signal mem_fe_pc_in : pc_type;

    signal fe_de_pc_out : pc_type;
    signal fe_de_instr : data_type;
    signal wb_de_reg_write : reg_write_type;
    signal de_ex_pc_out : pc_type;
    signal de_ex_exec_op : exec_op_type;
    signal de_ex_mem_op : mem_op_type;
    signal de_ex_wb_op : wb_op_type;

    signal ex_mem_pc_old_out : pc_type;
    signal ex_mem_pc_new_out : pc_type;
    signal ex_mem_aluresult : data_type;
    signal ex_mem_wrdata : data_type;
    signal ex_mem_zero : std_logic;
    signal ex_mem_memop_out : mem_op_type;
    signal ex_mem_wbop_out : wb_op_type;
    signal ex_fwd_exec_op : exec_op_type;
    signal ex_fwd_reg_write_mem : reg_write_type;
    signal ex_fwd_reg_write_wr : reg_write_type;

    signal mem_ctrl_mem_busy : std_logic;
    signal mem_ex_reg_write : reg_write_type;
    signal mem_wb_wbop_out : wb_op_type;
    signal mem_wb_pc_old_out : pc_type;
    signal mem_wb_aluresult_out : data_type;
    signal mem_wb_memresult : data_type;

    -- OSEXT signals

    signal fe_de_prediction : std_logic;
    signal fe_de_int_vec : int_vec_type;
    signal de_ex_osext_exec_op : osext_exec_op_type;
    signal de_ex_osext_mem_op : osext_mem_op_type;
    signal ex_ctrl_exec_busy : std_logic;
    signal mem_ex_wbtrapop : wb_trap_op_type;
    signal ex_mem_osext_memop_out : osext_mem_op_type;
    signal mem_fe_mispredicted : std_logic;
    signal mem_fe_mispredicted_valid : std_logic;
    signal clint_de_int_vec : int_vec_type;

    signal fetch_os_in  : osext_fetch_in_type;
    signal fetch_os_out : osext_fetch_out_type;
    signal decode_os_out : osext_decode_out_type;
    signal exec_os_in  : osext_exec_in_type;
    signal exec_os_out : osext_exec_out_type;
    signal mem_os_in  : osext_mem_in_type;
    signal mem_os_out : osext_mem_out_type;

begin

    -- fwd signals
    ex_fwd_reg_write_mem <= mem_ex_reg_write;
    ex_fwd_reg_write_wr <= wb_de_reg_write;

    -- interrupts
    --clint_de_int_vec <= (others => '0');
    clint_inst : entity work.clint
    port map (
        clk   => clk,
        res_n => res_n,
        ext_irq => ext_irq,
        tim_irq => tim_irq,
        int_vec => clint_de_int_vec
    );

    fetch_inst : entity work.fetch
    port map (
        clk   => clk,
        res_n => res_n,
        stall => stall_fe,
        flush => flush_fe,

        mem_busy => fe_ctrl_mem_busy,

        pcsrc => ctrl_fe_pcsrc,

        pc_in => mem_fe_pc_in,

        pc_out => fe_de_pc_out,
        instr  => fe_de_instr,

        mem_out => mem_i_out,
        mem_in  => mem_i_in,

        os_in  => fetch_os_in,
        os_out => fetch_os_out
    );

    osext_fetch_inst : entity work.osext_fetch
    port map (
        clk   => clk,
        res_n => res_n,

        os_in  => fetch_os_in,
        os_out => fetch_os_out,

        mispredicted       => mem_fe_mispredicted,
        mispredicted_valid => mem_fe_mispredicted_valid,
        prediction         => fe_de_prediction
    );

    decode_inst : entity work.decode
    port map (
        clk        => clk,
        res_n      => res_n,
        stall      => stall_de,
        flush      => flush_de,

        -- from fetch
        pc_in      => fe_de_pc_out,
        instr      => fe_de_instr,

        -- from writeback
        reg_write  => wb_de_reg_write,

        -- towards next stages
        pc_out     => de_ex_pc_out,
        exec_op    => de_ex_exec_op,
        mem_op     => de_ex_mem_op,
        wb_op      => de_ex_wb_op,

        os_out => decode_os_out
    );

    osext_decode_inst : entity work.osext_decode
    port map (
        clk        => clk,
        res_n      => res_n,
        stall      => stall_de,
        flush      => flush_de,

        os_out => decode_os_out,

        prediction    => fe_de_prediction,
        --prediction  => '0',
        int_vec       => clint_de_int_vec,
        osext_exec_op => de_ex_osext_exec_op,
        osext_mem_op  => de_ex_osext_mem_op
    );

    execute_inst : entity work.exec
    port map (
        clk           => clk,
        res_n         => res_n,
        stall         => stall_ex,
        flush         => flush_ex,

        -- from decode
        op            => de_ex_exec_op,
        pc_in         => de_ex_pc_out,

        -- to mem
        pc_old_out    => ex_mem_pc_old_out,
        pc_new_out    => ex_mem_pc_new_out,
        aluresult     => ex_mem_aluresult,
        wrdata        => ex_mem_wrdata,
        zero          => ex_mem_zero,

        memop_in      => de_ex_mem_op,
        memop_out     => ex_mem_memop_out,
        wbop_in       => de_ex_wb_op,
        wbop_out      => ex_mem_wbop_out,

        -- forward
        exec_op       => ex_fwd_exec_op,
        reg_write_mem => ex_fwd_reg_write_mem,
        reg_write_wr  => ex_fwd_reg_write_wr,

        os_in  => exec_os_in,
        os_out => exec_os_out
    );

    osext_execute_inst : entity work.osext_exec
    generic map (
        USE_CUSTOM_MULDIV => true
    )
    port map (
        clk           => clk,
        res_n         => res_n,
        stall         => stall_ex,
        flush         => flush_ex,

        os_in  => exec_os_in,
        os_out => exec_os_out,

        -- to control
        busy            => ex_ctrl_exec_busy,
        osext_op        => de_ex_osext_exec_op,
        osext_memop_in  => de_ex_osext_mem_op,
        osext_memop_out => ex_mem_osext_memop_out,
        -- from mem
        wbtrapop        => mem_ex_wbtrapop
    );

    memory_inst : entity work.mem
    port map (
        clk           => clk,
        res_n         => res_n,
        stall         => stall_mem,
        flush         => flush_mem,

        -- to CTRL
        mem_busy      => mem_ctrl_mem_busy,

        -- from EXEC
        mem_op        => ex_mem_memop_out,
        wbop_in       => ex_mem_wbop_out,
        pc_new_in     => ex_mem_pc_new_out,
        pc_old_in     => ex_mem_pc_old_out,
        aluresult_in  => ex_mem_aluresult,
        wrdata        => ex_mem_wrdata,
        zero          => ex_mem_zero,

        -- to EXEC (forwarding)
        reg_write     => mem_ex_reg_write,

        -- to FETCH
        pc_new_out         => mem_fe_pc_in,
        pcsrc              => mem_ctrl_pcsrc,

        -- to WB
        wbop_out      => mem_wb_wbop_out,
        pc_old_out    => mem_wb_pc_old_out,
        aluresult_out => mem_wb_aluresult_out,
        memresult     => mem_wb_memresult,

        -- memory controller interface
        mem_out       => mem_d_out,
        mem_in        => mem_d_in,

        os_in  => mem_os_in,
        os_out => mem_os_out
    );

    osext_memory_inst : entity work.osext_mem
    port map (
        clk           => clk,
        res_n         => res_n,
        stall         => stall_mem,
        flush         => flush_mem,

        os_in  => mem_os_in,
        os_out => mem_os_out,

        osext_mem_op       => ex_mem_osext_memop_out,
        mispredicted       => mem_fe_mispredicted,
        mispredicted_valid => mem_fe_mispredicted_valid,
        wbtrapop_out       => mem_ex_wbtrapop
    );

    writeback_inst : entity work.wb
    port map (
        clk          => clk,
        res_n        => res_n,
        stall        => stall_wb,
        flush        => flush_wb,

        -- from mem
        op           => mem_wb_wbop_out,
        aluresult    => mem_wb_aluresult_out,
        memresult    => mem_wb_memresult,
        pc_old_in    => mem_wb_pc_old_out,

        -- to forward and decode
        reg_write    => wb_de_reg_write
    );

    ctrl_inst : entity work.ctrl
    port map (
        clk         => clk,
        res_n       => res_n,
        stall       => mem_ctrl_mem_busy or fe_ctrl_mem_busy,
        stall_fetch => stall_fe,
        stall_dec   => stall_de,
        stall_exec  => stall_ex,
        stall_mem   => stall_mem,
        stall_wb    => stall_wb,
        flush_fetch => flush_fe,
        flush_dec   => flush_de,
        flush_exec  => flush_ex,
        flush_mem   => flush_mem,
        flush_wb    => flush_wb,

        -- from FWD
        wb_op_exec   => ex_mem_wbop_out,
        exec_op_dec  => de_ex_exec_op,

        -- from EXEC
        ex_alu_busy  => ex_ctrl_exec_busy,

        pcsrc_in     => mem_ctrl_pcsrc,
        pcsrc_out    => ctrl_fe_pcsrc
    );

end architecture;
