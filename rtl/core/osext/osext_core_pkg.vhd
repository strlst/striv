library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;

package osext_core_pkg is

  -- csrfile properties
  constant CSR_WIDTH     : integer := 12;
  constant EXC_VEC_WIDTH : integer := 16;
  constant INT_VEC_WIDTH : integer := 16;

  -- csr bit alias positions
  constant MS_MIE : integer := 3;
  constant MS_MPIE : integer := 7;

  -- types for the interfaces
  subtype csr_adr_type    is std_logic_vector(CSR_WIDTH - 1 downto 0);
  subtype exc_vec_type    is std_logic_vector(EXC_VEC_WIDTH - 1 downto 0);
  subtype int_vec_type    is std_logic_vector(INT_VEC_WIDTH - 1 downto 0);

  -- csr addresses
  constant MSTATUS_ADR        : csr_adr_type := X"300";
  constant MISA_ADR           : csr_adr_type := X"301";
  constant MEDELEG_ADR        : csr_adr_type := X"302";
  constant MIDELEG_ADR        : csr_adr_type := X"303";
  constant MIE_ADR            : csr_adr_type := X"304";
  constant MTVEC_ADR          : csr_adr_type := X"305";
  constant MCOUNTEREN_ADR     : csr_adr_type := X"306";
  constant MENVCFG_ADR        : csr_adr_type := X"30A";
  constant MSTATUSH_ADR       : csr_adr_type := X"310";
  constant MENVCFGH_ADR       : csr_adr_type := X"31A";
  constant MCOUNTINHIBIT_ADR  : csr_adr_type := X"320";
  constant MHPMEVENT3_ADR     : csr_adr_type := X"323";
  constant MHPMEVENT31_ADR    : csr_adr_type := X"33F";
  constant MSCRATCH_ADR       : csr_adr_type := X"340";
  constant MEPC_ADR           : csr_adr_type := X"341";
  constant MCAUSE_ADR         : csr_adr_type := X"342";
  constant MTVAL_ADR          : csr_adr_type := X"343";
  constant MIP_ADR            : csr_adr_type := X"344";
  constant MTINST_ADR         : csr_adr_type := X"34A";
  constant MTVAL2_ADR         : csr_adr_type := X"34B";
  constant MSECCFG_ADR        : csr_adr_type := X"747";
  constant MSECCFGH_ADR       : csr_adr_type := X"757";
  constant TSELECT_ADR        : csr_adr_type := X"7A0";
  constant TDATA1_ADR         : csr_adr_type := X"7A1";
  constant TDATA2_ADR         : csr_adr_type := X"7A2";
  constant MCYCLE_ADR         : csr_adr_type := X"B00";
  constant MINSTRET_ADR       : csr_adr_type := X"B02";
  constant MHPMCOUNTER3_ADR   : csr_adr_type := X"B03";
  constant MHPMCOUNTER31_ADR  : csr_adr_type := X"B1F";
  constant MCYCLEH_ADR        : csr_adr_type := X"B80";
  constant MINSTRETH_ADR      : csr_adr_type := X"B82";
  constant MHPMCOUNTER3H_ADR  : csr_adr_type := X"B83";
  constant MHPMCOUNTER31H_ADR : csr_adr_type := X"B9F";
  constant CYCLE_ADR          : csr_adr_type := X"C00";
  constant INSTRET_ADR        : csr_adr_type := X"C02";
  constant CYCLEH_ADR         : csr_adr_type := X"C80";
  constant INSTRETH_ADR       : csr_adr_type := X"C82";
  constant MVENDORID_ADR      : csr_adr_type := X"F11";
  constant MARCHID_ADR        : csr_adr_type := X"F12";
  constant MIMPID_ADR         : csr_adr_type := X"F13";
  constant MHARTID_ADR        : csr_adr_type := X"F14";
  constant MCONFIGPTR_ADR     : csr_adr_type := X"F15";

  -- exc/int constants
  constant INT_CODE_M_SOFTWARE       : integer := 3;
  constant INT_CODE_M_TIMER          : integer := 7;
  constant INT_CODE_M_EXTERNAL       : integer := 11;
  constant EXC_CODE_INSTR_MISALIGNED : integer := 0;
  constant EXC_CODE_ILLEGAL_INSTR    : integer := 2;
  constant EXC_CODE_BREAKPOINT       : integer := 3;
  constant EXC_CODE_LOAD_MISALIGNED  : integer := 4;
  constant EXC_CODE_STORE_MISALIGNED : integer := 6;
  constant EXC_CODE_M_ENV_CALL       : integer := 11;

end package;

package body osext_core_pkg is
end package body;
