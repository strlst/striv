library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity osext_mem is
  port (
    clk           : in  std_logic;
    res_n         : in  std_logic;
    stall         : in  std_logic;
    flush         : in  std_logic;

    os_in  : out osext_mem_in_type;
    os_out : in  osext_mem_out_type;

    osext_mem_op       : in  osext_mem_op_type;
    mispredicted       : out std_logic;
    mispredicted_valid : out std_logic;
    wbtrapop_out       : out wb_trap_op_type;

    -- to csr: the instruction in MEM counts in minstret; it retires in this cycle
    instret_mem    : out std_logic;
    instret_retire : out std_logic
  );
end entity;

architecture rtl of osext_mem is
  signal osext_memop_reg : osext_mem_op_type;

  -- trap
  signal cooldown_reg, cooldown_next : integer range 0 to 3;
  signal cooldown : std_logic;
  signal trapop : trap_op_type;
  signal raise_trap : std_logic;
  signal trap_pc : pc_type;
  signal pc_new_intermediate : pc_type;
  signal exc_instr_misaligned : std_logic;

begin

  trap_inst : entity work.trap
    port map (
      -- no trap on an mret (it changes pc and mstatus itself)
      enable   => not (cooldown or osext_memop_reg.trapop.mret or osext_memop_reg.trapop.csrw),
      trapop   => trapop,
      pc_in    => os_out.pc_old_reg,

      trap     => raise_trap,
      pc_out   => trap_pc,

      wbtrapop => wbtrapop_out
      );

  sync : process(all) is
  begin
    if res_n = '0' then
      osext_memop_reg <= OSEXT_MEM_NOP;
      cooldown_reg <= 0;
    elsif rising_edge(clk) then
      if stall = '0' then
        osext_memop_reg <= osext_mem_op;
        cooldown_reg <= cooldown_next;
      end if;
      if flush = '1' then
        osext_memop_reg <= OSEXT_MEM_NOP;
      end if;
    end if;
  end process;

  cooldown <= '1' when cooldown_reg > 0 else '0';
  cooldown_next <= 3 when flush = '1' else
    cooldown_reg - 1 when cooldown_reg > 0 else
    cooldown_reg;

  trapop.mret <= osext_memop_reg.trapop.mret;
  trapop.csrw <= osext_memop_reg.trapop.csrw;
  trapop.mstatus <= osext_memop_reg.trapop.mstatus;
  trapop.mie <= osext_memop_reg.trapop.mie;
  trapop.mip <= osext_memop_reg.trapop.mip;
  trapop.mtvec <= osext_memop_reg.trapop.mtvec;
  trapop.int_vec <= osext_memop_reg.trapop.int_vec;
  trapop.exc_vec <= (EXC_CODE_INSTR_MISALIGNED => exc_instr_misaligned,
    EXC_CODE_ILLEGAL_INSTR => osext_memop_reg.trapop.exc_vec(EXC_CODE_ILLEGAL_INSTR),
    EXC_CODE_BREAKPOINT => osext_memop_reg.trapop.exc_vec(EXC_CODE_BREAKPOINT),
    EXC_CODE_LOAD_MISALIGNED => os_out.exc_load,
    EXC_CODE_STORE_MISALIGNED => os_out.exc_store,
    EXC_CODE_M_ENV_CALL => osext_memop_reg.trapop.exc_vec(EXC_CODE_M_ENV_CALL),
    others => '0');

  -- a taken jump or branch to a target that is not four-byte aligned raises
  -- instruction-address-misaligned on the jump itself (no C extension)
  exc_instr_misaligned <= os_out.pc_new_reg(1) when os_out.branch_reg = BR_BR else
    os_out.pc_new_reg(1) and os_out.zero_reg when os_out.branch_reg = BR_CND else
    os_out.pc_new_reg(1) and not os_out.zero_reg when os_out.branch_reg = BR_CNDI else
    '0';

  -- an instruction that traps does not retire
  instret_mem <= osext_memop_reg.instret;
  instret_retire <= osext_memop_reg.instret and not (stall or raise_trap);

  -- a trap cancels the instruction in MEM: no write-back, no memory access, no stall
  os_in.cancel <= raise_trap;

  -- a misprediction occurs when the prediction does not correspond to the
  -- branch target calculation result
  mispredicted <= (os_out.zero_reg xor osext_memop_reg.prediction)       when os_out.branch_reg = BR_CND else
    ((not os_out.zero_reg) xor osext_memop_reg.prediction) when os_out.branch_reg = BR_CNDI else
    '0';

  -- branch predictor needs to know when the mispredicted signal is valid, which is only the case
  -- if there was a prediction to make
  mispredicted_valid <= '1' when (os_out.branch_reg = BR_CND or os_out.branch_reg = BR_CNDI) else '0';

  -- pc new intermediate is the calculated branch target, disregarding traps and mret's
  pc_new_intermediate <= std_logic_vector(unsigned(os_out.pc_old_reg) + 4) when (mispredicted = '1' and osext_memop_reg.prediction = '1') else
    os_out.pc_new_reg;

  -- if a trap was generated, jump to it
  -- if there was a misprediction and the prediction was to branch, what we should have taken was pc + 4
  -- in all the other cases (mispredicted = '1' and prediction = '0') as well as (mispredicted = '0' and prediction = '-')
  -- we should have either taken the branch target os_out.pc_new_reg (former other case), or it didn't matter (latter other case)
  os_in.pc_new_out <= to_pc_type(os_out.aluresult_reg) when osext_memop_reg.trapop.mret = '1' else
    trap_pc when raise_trap = '1' else
    pc_new_intermediate;

  -- when pcsrc goes up, mem forces fetch to load pc_new_out
  os_in.pcsrc <= '1' when osext_memop_reg.trapop.mret = '1' else
    '1' when raise_trap = '1' else
    '0' when os_out.branch_reg = BR_NOP else
    -- and predicted != 1 means that the BR_BR was due to a jump instruction instead of a jump register instruction
    '1' when (os_out.branch_reg = BR_BR and osext_memop_reg.prediction /= '1') else
    mispredicted;
  --(os_out.zero_reg xor osext_memop_reg.prediction) when os_out.branch_reg = BR_CND else
  -- BR_CNDI (inverted)
  --((not os_out.zero_reg) xor osext_memop_reg.prediction);

end architecture;
