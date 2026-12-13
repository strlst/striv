library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;

entity ctrl is
  port (
    clk            : in  std_logic;
    res_n          : in  std_logic;
    stall          : in  std_logic;

    stall_fetch    : out std_logic;
    stall_dec      : out std_logic;
    stall_exec     : out std_logic;
    stall_mem      : out std_logic;
    stall_wb       : out std_logic;

    flush_fetch    : out std_logic;
    flush_dec      : out std_logic;
    flush_exec     : out std_logic;
    flush_mem      : out std_logic;
    flush_osext_mem : out std_logic;
    flush_wb       : out std_logic;

    -- from forward
    wb_op_exec     : in  wb_op_type;
    exec_op_dec    : in  exec_op_type;

    -- from exec
    ex_alu_busy    : in  std_logic;

    pcsrc_in       : in  std_logic;
    pcsrc_out      : out std_logic
  );
end entity;

architecture rtl of ctrl is
  signal do_branch, do_read_stall, do_alu_busy_stall, do_mem_alu_busy_stall : std_logic;
  signal read_stall : boolean;
begin
  pcsrc_out <= pcsrc_in;

  do_branch <= pcsrc_in;
  read_stall <= (exec_op_dec.rs1 = wb_op_exec.rd or exec_op_dec.rs2 = wb_op_exec.rd) and
    (wb_op_exec.rd /= ZERO_REG) and
    (wb_op_exec.src = WBS_MEM) and
    do_branch /= '1';
  do_read_stall <='1' when read_stall else '0';
  do_alu_busy_stall <= '1' when ex_alu_busy else '0';
  -- while exec is busy, mem takes bubbles instead of copies of the busy instruction
  do_mem_alu_busy_stall <= (not stall) and do_alu_busy_stall;

  stall_fetch <= stall or do_alu_busy_stall or do_read_stall;
  stall_dec   <= stall or do_alu_busy_stall or do_read_stall;
  stall_exec  <= stall or do_alu_busy_stall;
  stall_mem   <= stall;
  stall_wb    <= stall;

  flush_fetch <= '0';
  flush_dec   <= do_branch;
  flush_exec  <= do_branch or ((not stall) and do_read_stall);
  flush_mem   <= do_branch or do_mem_alu_busy_stall;
  -- the bubbles must not restart the trap cooldown in osext_mem
  flush_osext_mem <= do_branch;
  flush_wb    <= '0';
end architecture;
