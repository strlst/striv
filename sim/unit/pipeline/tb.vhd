library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.mem_pkg.all;
use work.op_pkg.all;
use work.core_pkg.all;
use work.tb_util_pkg.all;

entity tb is
  generic (
    TEST_FILE : string := "testdata/data/minimal.txt";
    MEM_FILE  : string := "testdata/bin/minimal.mif"
  );
end entity;

architecture bench of tb is

  constant CLK_PERIOD : time := 10 ns;

  signal clk : std_logic;
  signal cnt : integer := 0;

  signal i_res_n : std_logic := '0';
  signal i_en_dram : std_logic := '0';
  signal i_mem_in : mem_in_type := MEM_IN_NOP;
  signal r_mem_out : mem_out_type := MEM_OUT_NOP;

  signal mem_in     : mem_in_type  := MEM_IN_NOP;
  signal mem_in_ram : mem_in_type  := MEM_IN_NOP;
  signal mem_out    : mem_out_type := MEM_OUT_NOP;

  signal instr_in  : mem_in_type  := MEM_IN_NOP;
  signal instr_out : mem_out_type := MEM_OUT_NOP;

  function check(
    test_nr     : in integer;
    signal_name : in string;
    result      : in std_logic_vector;
    expected    : in std_logic_vector)
    return boolean is
    variable passed : boolean := true;
  begin
    passed := std_match(result, expected);

    if not passed then
      report "FAILED: "
        & integer'image(test_nr)
        & ": " & signal_name
        & " result: " & to_string(result)
        & " expected: " & to_string(expected)
        severity error;
    end if;

    return passed;
  end function;

  function check(
    test_nr     : in integer;
    signal_name : in string;
    result      : in std_logic;
    expected    : in std_logic)
    return boolean is
    variable a, b : std_logic_vector(0 downto 0);
  begin
    a(0) := result;
    b(0) := expected;
    return check(test_nr, signal_name, a, b);
  end function;

begin

  core_inst : entity work.core
    port map (
      clk => clk,
      res_n => i_res_n,

      -- striv: core gained interrupt inputs after this tb was written
      ext_irq => '0',
      tim_irq => '0',

      mem_i_in => instr_in,
      mem_i_out => instr_out,

      mem_d_in => mem_in,
      mem_d_out => mem_out
      );

  imem_inst : entity work.ram
    generic map (
      MEM_FILE => MEM_FILE
      )
    port map (
      clk   => clk,
      res_n => i_res_n,

      mem_in => instr_in,
      mem_out => instr_out
      );

  dmem_inst : entity work.ram
    port map (
      clk   => clk,
      res_n => i_res_n,

      mem_in => mem_in_ram,
      mem_out => mem_out
      );

  mux_mem : process(all)
  begin
    if i_en_dram = '1' then
      mem_in <= mem_in_ram;
    else
      mem_in <= i_mem_in;
    end if;
  end process;

  generate_clk : process
  begin
    clk_generate(clk, CLK_PERIOD);
    wait;
  end process;

  test : process
    file f : text open read_mode is TEST_FILE;
    constant LN_BIT_CNT : integer := 87;
    variable v : std_logic_vector(LN_BIT_CNT-1 downto 0);
    variable s : boolean;

    variable fcnt : integer := 0;
    variable current_line : line;

    function extract_comment(str : string) return string is
    begin
      for i in str'range loop
        if str(i) = '#' then
          return trim(str(i+1 to str'right));
        end if;
      end loop;
      return "";
    end function;
  begin
    while not endfile(f) loop
      wait until rising_edge(clk);

      current_line := get_next_valid_line(f);
      v := bin_to_slv(rm_comment(current_line.all), LN_BIT_CNT);

      i_en_dram         <= v(86);
      i_res_n           <= v(85);
      i_mem_in.rddata   <= v(84 downto 53);
      i_mem_in.busy     <= v(52);
      r_mem_out.address <= v(51 downto 38);
      r_mem_out.rd      <= v(37);
      r_mem_out.wr      <= v(36);
      r_mem_out.byteena <= v(35 downto 32);
      r_mem_out.wrdata  <= v(31 downto 0);

      wait until falling_edge(clk);

      s := true;
      s := check(cnt, "mem_out.rd", mem_out.rd, r_mem_out.rd) and s;
      s := check(cnt, "mem_out.wr", mem_out.wr, r_mem_out.wr) and s;
      s := check(cnt, "mem_out.address", mem_out.address, r_mem_out.address) and s;
      s := check(cnt, "mem_out.byteena", mem_out.byteena, r_mem_out.byteena) and s;
      s := check(cnt, "mem_out.wrdata", mem_out.wrdata, r_mem_out.wrdata) and s;

      if not s then
        report "INFO: "
          & integer'image(cnt) & ": reference file comments: " & extract_comment(current_line.all);
      end if;

      cnt <= cnt + 1;
      if not s then fcnt := fcnt + 1; end if;
    end loop;

    report "------------ Done ------------";
    report (to_string(fcnt) & "/" & to_string(cnt) & " tests failed.");
    wait;
  end process;

end architecture;
