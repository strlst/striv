library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity osext_decode is
  port (
    clk        : in  std_logic;
    res_n      : in  std_logic;
    stall      : in  std_logic;
    flush      : in  std_logic;

    os_out : in  osext_decode_out_type;

    prediction    : in std_logic;
    int_vec       : in int_vec_type;
    osext_exec_op : out osext_exec_op_type;
    osext_mem_op  : out osext_mem_op_type
  );
end entity;

architecture rtl of osext_decode is

  signal prediction_reg : std_logic;
  signal valid_reg : std_logic;  -- 0: bubble
  signal instret : std_logic;
  signal int_vec_reg : int_vec_type;
  signal exc_illegal_instr : std_logic;
  signal exc_ecall : std_logic;
  signal exc_ebreak : std_logic;
  signal sys_mret : std_logic;
  signal sys_wfi : std_logic;

  -- constants
  constant OPC_OP     : std_logic_vector(6 downto 0) := "0110011";
  constant OPC_CSR    : std_logic_vector(6 downto 0) := "1110011";

  constant SYSCALL_ECALL  : std_logic_vector(24 downto 0) := "0000000000000000000000000";
  constant SYSCALL_EBREAK : std_logic_vector(24 downto 0) := "0000000000010000000000000";
  constant SYSCALL_MRET   : std_logic_vector(24 downto 0) := "0011000000100000000000000";
  constant SYSCALL_WFI    : std_logic_vector(24 downto 0) := "0001000001010000000000000";

  -- range types
  subtype rs1_range_t is natural range 19 downto 15;
  subtype rd_range_t is natural range 11 downto 7;
  subtype csr_range_t is natural range 31 downto 20;
  subtype syscall_range_t is natural range 31 downto 7;

  -- csraddr
  signal csraddr : std_logic_vector(11 downto 0) := (others => '0');

  -- out exec
  signal muldivop : muldiv_op_type;
  signal csrop : csr_op_type;
  signal csrsrc, csrread, csrwrite : std_logic;
  -- out mem
  signal trapop : trap_op_type;

  -- CSRs that exist on striv (machine mode only, no PMP), those that always read 0 included
  pure function csr_exists(adr : csr_adr_type) return boolean is
  begin
    case adr is
      when MVENDORID_ADR | MARCHID_ADR | MIMPID_ADR | MHARTID_ADR | MCONFIGPTR_ADR |
        MSTATUS_ADR | MISA_ADR | MIE_ADR | MTVEC_ADR | MSTATUSH_ADR |
        MSCRATCH_ADR | MEPC_ADR | MCAUSE_ADR | MTVAL_ADR | MIP_ADR |
        MCYCLE_ADR | MINSTRET_ADR | MCYCLEH_ADR | MINSTRETH_ADR |
        CYCLE_ADR | INSTRET_ADR | CYCLEH_ADR | INSTRETH_ADR |
        MCOUNTINHIBIT_ADR |
        TSELECT_ADR | TDATA1_ADR | TDATA2_ADR =>
        return true;
      when others =>
        return (unsigned(adr) >= unsigned(MHPMCOUNTER3_ADR) and unsigned(adr) <= unsigned(MHPMCOUNTER31_ADR))
          or (unsigned(adr) >= unsigned(MHPMCOUNTER3H_ADR) and unsigned(adr) <= unsigned(MHPMCOUNTER31H_ADR))
          or (unsigned(adr) >= unsigned(MHPMEVENT3_ADR) and unsigned(adr) <= unsigned(MHPMEVENT31_ADR));
    end case;
  end function;

begin

  sync : process(clk, res_n) is
  begin
    if res_n = '0' then
      prediction_reg <= '0';
      valid_reg <= '0';
      int_vec_reg <= (others => '0');
    elsif rising_edge(clk) then
      if stall = '0' then
        prediction_reg <= prediction;
        valid_reg <= '1';
        int_vec_reg <= int_vec;
      end if;
      if flush = '1' then
        valid_reg <= '0';
        int_vec_reg <= (others => '0');
      end if;
    end if;
  end process;

  dec : process(all) is
  begin
    exc_illegal_instr <= '0';
    exc_ecall <= '0';
    exc_ebreak <= '0';
    sys_mret <= '0';
    sys_wfi <= '0';
    -- ex
    muldivop <= MULDIV_NOP;
    csrop <= CSR_NOP;
    csraddr <= (others => '0');
    csrsrc <= '0';
    csrread <= '0';
    csrwrite <= '0';
    -- mem
    instret <= valid_reg;
    trapop <= TRAP_NOP;
    trapop.mret <= sys_mret;
    trapop.csrw <= csrwrite when csrop /= CSR_NOP else '0';
    trapop.int_vec <= int_vec_reg;
    trapop.exc_vec(EXC_CODE_M_ENV_CALL) <= exc_ecall;
    trapop.exc_vec(EXC_CODE_BREAKPOINT) <= exc_ebreak;
    trapop.exc_vec(EXC_CODE_ILLEGAL_INSTR) <= os_out.exc_illegal or exc_illegal_instr;

    case os_out.instr_reg(6 downto 0) is
      when OPC_OP =>
        if os_out.funct7 = "0000001" then
          case os_out.funct3 is
            when "000" =>
              muldivop <= MULDIV_MUL; --MUL
            when "001" =>
              muldivop <= MULDIV_MULH; --MULH
            when "010" =>
              muldivop <= MULDIV_MULHSU; --MULHSU
            when "011" =>
              muldivop <= MULDIV_MULHU; --MULHU
            when "100" =>
              muldivop <= MULDIV_DIV; --DIV
            when "101" =>
              muldivop <= MULDIV_DIVU; --DIVU
            when "110" =>
              muldivop <= MULDIV_REM; --REM
            when "111" =>
              muldivop <= MULDIV_REMU; --REMU
            when others =>
              exc_illegal_instr <= '1';
          end case;
        end if;
      when OPC_CSR =>
        csraddr <= os_out.instr_reg(csr_range_t);

        -- set utility signals csrsrc, csrread, csrwrite
        -- taken from table in risc-v unprivileged isa spec
        -- by default read and write target csr
        csrread  <= '1';
        csrwrite <= '1';
        case os_out.funct3 is
          -- for MRET
          when "000" =>
            csrread <= '1';
            csrwrite <= '0';
            -- for CSRRW | CSRRWI
          when "001" | "101" =>
            if unsigned(os_out.instr_reg(rd_range_t)) = 0 then
              csrread  <= '0';
            end if;
            -- for CSRRS | CSRRC | CSRRSI | CSRRCI
          when "010" | "011" | "110" | "111" =>
            if unsigned(os_out.instr_reg(rs1_range_t)) = 0 then
              csrwrite <= '0';
            end if;
          when others => null;
        end case;
        -- upper funct3 bit = 1 => immediate value
        csrsrc <= os_out.funct3(2);

        -- set csrop
        case os_out.funct3 is
          when "000" =>
            case os_out.instr_reg(syscall_range_t) is
              when SYSCALL_ECALL =>
                -- ECALL and EBREAK are considered CSR_NOPs for
                -- m-mode-only implementation
                csrop <= CSR_NOP;
                -- but cause exception
                exc_ecall <= '1';
              when SYSCALL_EBREAK =>
                -- ECALL and EBREAK are considered CSR_NOPs for
                -- m-mode-only implementation
                csrop <= CSR_NOP;
                -- but cause exception
                exc_ebreak <= '1';
              when SYSCALL_MRET =>
                -- cause read of MEPC on MRET
                csrop <= CSR_CSRRW;
                csraddr <= MEPC_ADR;
                sys_mret <= '1';
              when SYSCALL_WFI =>
                -- WFI implemented as a NOP (legal according to the spec)
                csrop <= CSR_NOP;
                sys_wfi <= '1';
              when others =>
                exc_illegal_instr <= '1';
            end case;
          when "001" => csrop <= CSR_CSRRW;
          when "010" => csrop <= CSR_CSRRS;
          when "011" => csrop <= CSR_CSRRC;
          when "101" => csrop <= CSR_CSRRWI;
          when "110" => csrop <= CSR_CSRRSI;
          when "111" => csrop <= CSR_CSRRCI;
            -- should not happen
          when others =>
            exc_illegal_instr <= '1';
        end case;

        -- a CSR that does not exist, or a write to a read-only one (address bits 11:10 = 11)
        if os_out.funct3 /= "000" and (not csr_exists(os_out.instr_reg(csr_range_t))
          or (csrwrite = '1' and os_out.instr_reg(31 downto 30) = "11")) then
          -- no CSR operation: a CSR write in MEM would hold off its own trap
          csrop <= CSR_NOP;
          exc_illegal_instr <= '1';
        end if;

        -- an instruction that writes minstret does not count itself: the next one reads the value written
        if csrwrite = '1' and (csraddr = MINSTRET_ADR or csraddr = MINSTRETH_ADR) then
          instret <= '0';
        end if;
      when others => null;
    end case;
  end process;

  -- osext_exec_op
  osext_exec_op.muldivop <= muldivop;
  osext_exec_op.csrop <= csrop;
  osext_exec_op.csrsrc <= csrsrc;
  osext_exec_op.csrread <= csrread;
  osext_exec_op.csrwrite <= csrwrite;
  osext_exec_op.csraddr <= csraddr;
  -- mem_op
  osext_mem_op.prediction <= prediction_reg;
  osext_mem_op.instret <= instret;
  osext_mem_op.trapop <= trapop;

end architecture;
