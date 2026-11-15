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
end entity;

architecture bench of tb is
  constant CLK_PERIOD : time := 10 ns;

  signal clk : std_logic;
  signal res_n : std_logic := '0';
  signal stop : boolean := false;

  file input_file : text;
  file output_ref_file : text;

  subtype addr is std_logic_vector(REG_BITS-1 downto 0);
  subtype data is std_logic_vector(DATA_WIDTH-1 downto 0);

  type input_t is
    record
    stall     : std_logic;
    rdaddr1   : addr;
    rdaddr2   : addr;
    wraddr    : addr;
    wrdata    : data;
    regwrite  : std_logic;
  end record;

  type output_t is
    record
    rddata1 : data;
    rddata2 : data;
  end record;

  signal inp  : input_t := (
    '0',
    (others => '0'),
    (others => '0'),
    (others => '0'),
    (others => '0'),
    '0'
    );
  signal outp : output_t;

  impure function read_next_input(file f : text) return input_t is
    variable l : line;
    variable result : input_t;
  begin
    l := get_next_valid_line(f);
    result.stall := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.rdaddr1 := bin_to_slv(l.all, REG_BITS);

    l := get_next_valid_line(f);
    result.rdaddr2 := bin_to_slv(l.all, REG_BITS);

    l := get_next_valid_line(f);
    result.wraddr := bin_to_slv(l.all, REG_BITS);

    l := get_next_valid_line(f);
    result.wrdata := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.regwrite := str_to_sl(l(1));

    return result;
  end function;

  impure function read_next_output(file f : text) return output_t is
    variable l : line;
    variable result : output_t;
  begin
    l := get_next_valid_line(f);
    result.rddata1 := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.rddata2 := bin_to_slv(l.all, DATA_WIDTH);
    return result;
  end function;

  procedure check_output(output_ref : output_t) is
    variable passed : boolean;
  begin
    passed := (outp = output_ref);

    if passed then
      report " PASSED: "
        & "stall="     & to_string(inp.stall)
        & " rdaddr1="  & to_string(inp.rdaddr1)
        & " rdaddr2="  & to_string(inp.rdaddr2)
        & " wraddr="   & to_string(inp.wraddr)
        & " wrdata="   & to_string(inp.wrdata)
        & " regwrite=" & to_string(inp.regwrite) & lf
        severity note;
    else
      report "FAILED: "
        & "stall="     & to_string(inp.stall)
        & " rdaddr1="  & to_string(inp.rdaddr1)
        & " rdaddr2="  & to_string(inp.rdaddr2)
        & " wraddr="   & to_string(inp.wraddr)
        & " wrdata="   & to_string(inp.wrdata)
        & " regwrite=" & to_string(inp.regwrite) & lf
        & "**     expected: rddata1=" & to_string(output_ref.rddata1) & " rddata2=" & to_string(output_ref.rddata2) & lf
        & "**     actual:   rddata1=" & to_string(outp.rddata1)       & " rddata2=" & to_string(outp.rddata2) & lf
        severity error;
    end if;
  end procedure;


  constant X0 : std_logic_vector(4 downto 0) := "00000";
  constant X1 : std_logic_vector(4 downto 0) := "00001";
  constant X2 : std_logic_vector(4 downto 0) := "00010";
  constant X3 : std_logic_vector(4 downto 0) := "00011";

begin

  regfile_inst : entity work.regfile
    port map (
      clk       => clk,
      res_n     => res_n,
      stall     => inp.stall,
      rdaddr1   => inp.rdaddr1,
      rdaddr2   => inp.rdaddr2,
      rddata1   => outp.rddata1,
      rddata2   => outp.rddata2,
      wraddr    => inp.wraddr,
      wrdata    => inp.wrdata,
      regwrite  => inp.regwrite
      );

  stimulus : process
    variable expected_output : output_t;
    procedure wait_active_edge is
    begin
      wait until rising_edge(clk);
      --force a few delta cycles, since we want to check to output of the regfile immediately after the clock edge
      wait for 0 ns;
      wait for 0 ns;
      wait for 0 ns;
      wait for 0 ns;
    end procedure;

    procedure simple_write(data, addr: std_logic_vector) is
    begin
      wait until rising_edge(clk);
      inp.wraddr <= addr;
      inp.wrdata <= data;
      inp.regwrite <= '1';
    end procedure;
  begin
    res_n <= '0';

    wait until rising_edge(clk);
    res_n <= '1';

    timeout(1, CLK_PERIOD);

    -- write 0x55555555 to X1
    simple_write(data => x"55555555", addr => X1);
    wait_active_edge;
    inp.regwrite <= '0';


    -- read X1 and check if results is 0x55555555, then read X0
    wait_active_edge;
    inp.rdaddr1 <= X1;
    wait_active_edge;
    inp.rdaddr1 <= X0;
    expected_output := ( x"55555555", (others=>'0'));
    check_output(expected_output);
    wait_active_edge;
    expected_output := ( (others=>'0'), (others=>'0'));
    check_output(expected_output);


    --write 0xffffffff to X2 and then check X2 if the value is correct (both read ports)
    simple_write(data => x"ffffffff", addr => X2);
    wait_active_edge;
    inp.regwrite <= '0';
    inp.rdaddr1 <= X2;
    inp.rdaddr2 <= X2;
    wait_active_edge;
    expected_output := ( x"ffffffff", x"ffffffff");
    check_output(expected_output);


    -- read X2 and then change wraddr to X2 and check whether the output data changes asynchronously
    inp.wraddr <= X2;
    inp.wrdata <= x"aaaaaaaa";
    inp.regwrite <= '1';
    wait for 0.1*CLK_PERIOD;
    expected_output := ( x"aaaaaaaa", x"aaaaaaaa");
    check_output(expected_output);
    inp.wrdata <= x"55555555";
    wait for 0.1*CLK_PERIOD;
    expected_output := ( x"55555555", x"55555555");
    check_output(expected_output);
    inp.regwrite <= '0';
    wait for 0.1*CLK_PERIOD;
    expected_output := ( x"ffffffff", x"ffffffff");
    check_output(expected_output);

    --read X0 and write to X0, pass through should not kick in
    wait_active_edge;
    inp.rdaddr1 <= X0;
    inp.rdaddr2 <= X0;
    wait_active_edge;
    expected_output := ( (others=>'0'), (others=>'0'));
    check_output(expected_output);
    inp.wraddr <= X0;
    inp.wrdata <= x"aaaaaaaa";
    inp.regwrite <= '1';
    wait for 0.1*CLK_PERIOD;
    expected_output := ( (others=>'0'), (others=>'0'));
    check_output(expected_output);

    stop <= true;
    wait;
  end process;

  generate_clk : process
  begin
    clk_generate(clk, CLK_PERIOD, stop);
    wait;
  end process;

end architecture;
