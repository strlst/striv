library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity osext_exec is
  generic (
    USE_CUSTOM_MULDIV : boolean := true
  );
  port (
    clk           : in  std_logic;
    res_n         : in  std_logic;
    stall         : in  std_logic;
    flush         : in  std_logic;

    os_in  : out osext_exec_in_type;
    os_out : in  osext_exec_out_type;

    -- to control
    busy            : out std_logic;
    osext_op        : in  osext_exec_op_type;
    osext_memop_in  : in  osext_mem_op_type;
    osext_memop_out : out osext_mem_op_type;
    -- from writeback
    wbtrapop      : in  wb_trap_op_type;
    -- from mem (minstret)
    instret_mem    : in  std_logic;
    instret_retire : in  std_logic;
    -- interrupt lines (mip.MEIP, mip.MTIP)
    ext_irq       : in  std_logic;
    tim_irq       : in  std_logic
  );
end entity;

architecture rtl of osext_exec is

  signal osext_op_reg    : osext_exec_op_type;
  signal osext_memop_reg : osext_mem_op_type;

  signal muldivR          : data_type;
  signal muldivBusy       : std_logic;
  signal muldivStart      : std_logic;
  signal csrD             : data_type;
  signal csrR             : data_type;

begin

  -- only take muldiv/csr result when muldivop/csrop is set
  os_in.aluresult <= csrR when (osext_op_reg.csrop /= CSR_NOP) else
    muldivR when (osext_op_reg.muldivop /= MULDIV_NOP) else
    os_out.aluR;

  -- start muldiv when a multiplication instruction will enter the stage in the next cycle
  muldivStart <= '1' when ((osext_op.muldivop /= MULDIV_NOP) and stall = '0') else '0';

  -- only muldiv can raise busy
  busy <= muldivBusy when osext_op_reg.muldivop /= MULDIV_NOP and flush = '0' else '0';

  muldiv_gen : if USE_CUSTOM_MULDIV generate
    muldiv2_inst : entity work.muldiv2
      port map(
        clk   => clk,
        res_n => res_n,
        op    => osext_op_reg.muldivop,
        A     => os_out.aluA,
        B     => os_out.aluB,
        R     => muldivR,
        busy  => muldivBusy,
        start => muldivStart
        );
  else generate
    muldiv_inst : entity work.muldiv
      port map(
        clk   => clk,
        res_n => res_n,
        op    => osext_op_reg.muldivop,
        A     => os_out.aluA,
        B     => os_out.aluB,
        R     => muldivR,
        busy  => muldivBusy
        );
  end generate;

  csr_inst : entity work.csr
    port map(
      clk          => clk,
      res_n        => res_n,
      stall        => stall,
      flush        => flush,
      ext_irq      => ext_irq,
      tim_irq      => tim_irq,

      op           => osext_op_reg.csrop,
      writedata    => csrD,
      csraddr      => osext_op_reg.csraddr,

      csrread      => osext_op_reg.csrread,
      csrwrite     => osext_op_reg.csrwrite and not flush,

      trapop_in    => osext_memop_in.trapop,
      wbtrapop     => wbtrapop,

      instret_mem    => instret_mem,
      instret_retire => instret_retire,

      readdata     => csrR,
      trapop_out   => osext_memop_out.trapop
      );

  sync : process(all) is
  begin
    if res_n = '0' then
      osext_op_reg <= OSEXT_EXEC_NOP;
      osext_memop_reg <= OSEXT_MEM_NOP;
    elsif rising_edge(clk) then
      if stall = '0' then
        osext_op_reg <= osext_op;
        osext_memop_reg <= osext_memop_in;
      end if;
      if flush = '1' then
        osext_op_reg <= OSEXT_EXEC_NOP;
        osext_memop_reg <= OSEXT_MEM_NOP;
      end if;
    end if;
  end process;

  exec : process(all) is
  begin
    -- csr
    if osext_op_reg.csrsrc = '0' then
      csrD <= os_out.readdata1_act;
    else
      csrD <= os_out.imm;
    end if;
  end process;

  osext_memop_out.prediction <= osext_memop_reg.prediction;
  -- while exec is busy, mem takes bubbles
  osext_memop_out.instret <= osext_memop_reg.instret and not busy;
  -- memop_out.trapop set by csr_inst

end architecture;
