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
