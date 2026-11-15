library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.env.all;
use std.textio.all;

-- striv: miriv used library bootloader (dev_pkg); now uses work.devices directly

use work.mem_pkg.all;
use work.op_pkg.all;
use work.core_pkg.all;
use work.tb_util_pkg.all;
use work.cache_pkg.all;

entity tb is
  generic (
    IMEM : string := "testdata/imem.mif";
    DMEM : string := "testdata/dmem.mif";
    -- striv: miriv symlinked one of input/output_{basic,2w,4w}.txt; 2w matches cache_pkg WAYS_LD=1
    REF_IN_FILE  : string := "testdata/input_2w.txt";
    REF_OUT_FILE : string := "testdata/output_2w.txt"
  );
end entity;

architecture bench of tb is

  constant TB_SETS_LD : natural := SETS_LD;
  constant TB_WAYS_LD : natural := WAYS_LD;

  constant CLK_PERIOD : time := 10 ns;
  signal cnt : integer := 0;

  signal clk : std_logic;
  signal res_n : std_logic := '0';

  file input_file : text;
  file output_ref_file : text;

  --subtype addr is std_logic_vector(REG_BITS-1 downto 0);
  --subtype data is std_logic_vector(DATA_WIDTH-1 downto 0);

  signal mem_i_in   : mem_in_type := MEM_IN_NOP; --imem
  signal mem_i_out  : mem_out_type := MEM_OUT_NOP; --imem

  signal mem_in_mem  : mem_in_type; --from mem to cache
  signal mem_out_mem : mem_out_type; --from cache to mem

  alias INPUT is mem_out_type;
  --  type INPUT is
  --      record
  --          mem_out_cpu : mem_out_type; --from cpu to cache
  --      end record;

  alias OUTPUT is mem_in_type;
  --  type OUTPUT is
  --      record
  --          mem_in_cpu  : mem_in_type; --from cache to cpu
  --      end record;

  signal inp  : INPUT := MEM_OUT_NOP;
  signal outp : OUTPUT;

  impure function read_next_input(file f : text) return INPUT is
    variable l : line;
    variable result : INPUT;
  begin
    l := get_next_valid_line(f);
    result.address := bin_to_slv(l.all, ADDR_WIDTH);

    l := get_next_valid_line(f);
    result.rd := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.wr := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.byteena := bin_to_slv(l.all, BYTEEN_WIDTH);

    l := get_next_valid_line(f);
    result.wrdata := bin_to_slv(l.all, DATA_WIDTH);

    return result;
  end function;

  impure function read_next_output(file f : text) return OUTPUT is
    variable l : line;
    variable result : OUTPUT;
  begin
    l := get_next_valid_line(f);
    result.busy := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.rddata := bin_to_slv(l.all, DATA_WIDTH);

    return result;
  end function;

  function check_output(
    input : in INPUT;
    output_act : in OUTPUT;
    output_ref : in OUTPUT)
    return boolean is
    variable passed_all, passed_busy, passed_rddata : boolean;
    variable rddata_dc : std_logic_vector(DATA_WIDTH-1 downto 0) := (others=>'-');
  begin
    if output_ref.busy='-' then passed_busy:=true; elsif output_ref.busy=output_act.busy then passed_busy:=true; else passed_busy:=false; end if;
    if output_ref.rddata=rddata_dc then passed_rddata:=true; elsif output_ref.rddata=output_act.rddata then passed_rddata:=true; else passed_rddata:=false; end if;
    passed_all := passed_busy and passed_rddata;

    if passed_all then
      report " PASSED: "
        & "mem_out_cpu.address=" & to_string(input.address)
        & " mem_out_cpu.rd=" & to_string(input.rd)
        & " mem_out_cpu.wr=" & to_string(input.wr)
        & " mem_out_cpu.byteena=" & to_string(input.byteena)
        & " mem_out_cpu.wrdata=" & to_string(input.wrdata)
        & lf
        severity note;
    else
      report "FAILED: "
        & "mem_out_cpu.address=" & to_string(input.address)
        & " mem_out_cpu.rd=" & to_string(input.rd)
        & " mem_out_cpu.wr=" & to_string(input.wr)
        & " mem_out_cpu.byteena=" & to_string(input.byteena)
        & " mem_out_cpu.wrdata=" & to_string(input.wrdata) & lf
        & "**    expected: mem_in_cpu.busy=" & to_string(output_ref.busy)
        & " mem_in_cpu.rddata=" & to_string(output_ref.rddata)
        & lf
        & "**    actual: mem_in_cpu.busy=" & to_string(output_act.busy)
        & " mem_in_cpu.rddata=" & to_string(output_act.rddata)
        & lf
        severity error;
    end if;

    return passed_all;
  end function;

begin

  cache_inst : entity work.cache
    generic map(
      SETS_LD => TB_SETS_LD,
      WAYS_LD => TB_WAYS_LD,
      ADDR_MASK => 14x"0FFF"
      )
    port map
      (
      clk          => clk,
      res_n        => res_n,
      mem_out_cpu  => inp,
      mem_in_cpu   => outp,
      mem_out_mem  => mem_out_mem,
      mem_in_mem   => mem_in_mem
      );

  dev_inst : entity work.devices
    generic map (
      IMEM_FILE => IMEM,
      DMEM_FILE => DMEM,
      IMEM_DELAY => 0,
      DMEM_DELAY => 2, --0
      MEM_ADR_WIDTH => 13, -- miriv bootloader_sim ram default
      TICK_CYCLES => 2,
      UART_SIM => true
      )
    port map (
      clk => clk,
      res_n => res_n,
      tim_irq => open,
      tx => open,

      mem_i_out => mem_i_out,
      mem_i_in  => mem_i_in,

      mem_d_out => mem_out_mem,
      mem_d_in  => mem_in_mem
      );

  stimulus : process
    variable fstatus: file_open_status;
  begin
    file_open(fstatus, input_file, REF_IN_FILE, READ_MODE);

    wait until res_n = '1';
    timeout(1, CLK_PERIOD);

    while not endfile(input_file) loop
      inp <= read_next_input(input_file);
      timeout(1, CLK_PERIOD);
    end loop;

    wait;
  end process;

  output_checker : process
    variable fstatus: file_open_status;
    variable output_ref : OUTPUT;
    variable fcnt : integer := 0;
    variable s : boolean;
  begin
    file_open(fstatus, output_ref_file, REF_OUT_FILE, READ_MODE);

    wait until res_n = '1';
    timeout(1, CLK_PERIOD);

    while not endfile(output_ref_file) loop
      output_ref := read_next_output(output_ref_file);

      wait until falling_edge(clk);
      s:=check_output(inp, outp, output_ref);
      cnt <= cnt + 1;
      if not s then fcnt := fcnt + 1; end if;
      wait until rising_edge(clk);
    end loop;

    report "------------ Done ------------";
    report to_string(fcnt) & "/" & to_string(cnt) & " tests failed.";
    wait;
  end process;

  generate_clk : process
  begin
    clk_generate(clk, CLK_PERIOD);
    wait;
  end process;

  generate_reset : process
  begin
    res_n <= '0';
    wait until rising_edge(clk);
    res_n <= '1';
    wait;
  end process;

end architecture;
