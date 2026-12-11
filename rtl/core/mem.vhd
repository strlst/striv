library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity mem is
  port (
    clk           : in  std_logic;
    res_n         : in  std_logic;
    stall         : in  std_logic;
    flush         : in  std_logic;

    -- to CTRL
    mem_busy      : out std_logic;

    -- from EXEC
    mem_op        : in  mem_op_type;
    wbop_in       : in  wb_op_type;
    pc_new_in     : in  pc_type;
    pc_old_in     : in  pc_type;
    aluresult_in  : in  data_type;
    wrdata        : in  data_type;
    zero          : in  std_logic;

    -- to EXEC (forwarding)
    reg_write : out reg_write_type;

    -- to FETCH
    pc_new_out         : out pc_type;
    pcsrc              : out std_logic;

    -- to WB
    wbop_out      : out wb_op_type;
    pc_old_out    : out pc_type;
    aluresult_out : out data_type;
    memresult     : out data_type;

    -- memory controller interface
    mem_out       : out mem_out_type;
    mem_in        : in  mem_in_type;

    -- exceptions
    exc_load  : out std_logic;
    exc_store : out std_logic;

    os_in  : in  osext_mem_in_type;
    os_out : out osext_mem_out_type
  );
end entity;

architecture rtl of mem is
  signal pc_new_reg, pc_old_reg : pc_type;

  -- memu
  signal memop_reg : mem_op_type;
  signal wrdata_reg : data_type;
  signal busy : std_logic;
  signal memu_exc_load : std_logic;
  signal memu_exc_store : std_logic;
  signal memu_out : mem_out_type;

  -- wb
  signal wbop_reg : wb_op_type;
  signal aluresult_reg : data_type;
  signal zero_reg : std_logic;
  signal op_memu : memu_op_type;

begin

  os_out.pc_old_reg <= pc_old_reg;
  os_out.pc_new_reg <= pc_new_reg;
  os_out.aluresult_reg <= aluresult_reg;
  os_out.branch_reg <= memop_reg.branch;
  os_out.zero_reg <= zero_reg;
  os_out.exc_load <= memu_exc_load;
  os_out.exc_store <= memu_exc_store;

  exc_load <= memu_exc_load;
  exc_store <= memu_exc_store;

  memu_inst : entity work.memu
    port map (
      -- to mem
      op   => memop_reg.mem,
      A    => aluresult_reg,
      W    => wrdata_reg,
      R    => memresult,

      B    => busy,
      XL   => memu_exc_load,
      XS   => memu_exc_store,

      -- to memory controller
      D    => mem_in,
      M    => memu_out
      );

  sync : process(all) is
  begin
    if res_n = '0' then
      pc_new_reg <= (others => '0');
      pc_old_reg <= (others => '0');
      wrdata_reg <= (others => '0');
      memop_reg <= MEM_NOP;
      wbop_reg <= WB_NOP;
      aluresult_reg <= (others => '0');
      zero_reg <= '0';
    elsif rising_edge(clk) then
      if stall = '0' then
        pc_new_reg <= pc_new_in;
        pc_old_reg <= pc_old_in;
        wrdata_reg <= wrdata;
        memop_reg <= mem_op;
        wbop_reg <= wbop_in;
        aluresult_reg <= aluresult_in;
        zero_reg <= zero;
      else
        memop_reg.mem.memread <= '0';
        memop_reg.mem.memwrite <= '0';
      end if;
      if flush = '1' then
        memop_reg <= MEM_NOP;
        wbop_reg <= WB_NOP;
      end if;
    end if;
  end process;

  -- mem_busy stalls the pipeline when memu is busy
  mem_busy <= busy and not os_in.cancel;

  -- a trap cancels the memory access of the instruction in MEM
  mem_out.address <= memu_out.address;
  mem_out.rd <= memu_out.rd and not os_in.cancel;
  mem_out.wr <= memu_out.wr and not os_in.cancel;
  mem_out.byteena <= memu_out.byteena;
  mem_out.wrdata <= memu_out.wrdata;

  reg_write.write <= wbop_reg.write;
  reg_write.reg <= wbop_reg.rd;
  reg_write.data <= aluresult_reg;

  pc_new_out <= os_in.pc_new_out;
  -- when pcsrc goes up, mem forces fetch to load pc_new_out
  pcsrc <= os_in.pcsrc;

  -- Meaning of memop_reg.branch
  -- BR_NOP: Don't branch (next instruction will be executed)
  -- BR_BR: Branch regardless of the value of the zero flag
  -- BR_CND: Branch if zero flag is set
  -- BR_CNDI: Branch if zero flag is NOT set

  wbop_out.rd <= wbop_reg.rd;
  wbop_out.write <= wbop_reg.write and not os_in.cancel;
  wbop_out.src <= wbop_reg.src;
  pc_old_out <= pc_old_reg;
  aluresult_out <= aluresult_reg;

end architecture;
