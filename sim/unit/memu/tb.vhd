library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;

library std; -- for Printing
use std.textio.all;

use work.op_pkg.all;
use work.core_pkg.all;
use work.mem_pkg.all;
use work.tb_util_pkg.all;

entity tb is
end entity;

architecture bench of tb is

  constant CLK_PERIOD : time := 10 ns;

  signal clk : std_logic;
  signal stop : boolean := false;

  file input_file : text;
  file output_ref_file : text;

  type input_t is
    record
    op : memu_op_type;
    A : std_logic_vector(DATA_WIDTH-1 downto 0);
    W : std_logic_vector(DATA_WIDTH-1 downto 0);
    D : mem_in_type;
  end record;

  type output_t is
    record
    M : mem_out_type;
    R : std_logic_vector(DATA_WIDTH-1 downto 0);
    B, XL, XS : std_logic;
  end record;

  signal inp : input_t := (
    ('0', '0', MEM_W),
    (others => '0'),
    (others => '0'),
    MEM_IN_NOP
    );
  signal outp : output_t;

  impure function read_next_input(file f : text) return input_t is
    variable l : line;
    variable result : input_t;
  begin
    l := get_next_valid_line(f);
    result.op.memread := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.op.memwrite := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.op.memtype := str_to_mem_op(l.all);

    l := get_next_valid_line(f);
    result.A := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.W := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.D.rddata := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.D.busy := str_to_sl(l(1));

    return result;
  end function;

  impure function read_next_output(file f : text) return output_t is
    variable l : line;
    variable result : output_t;
  begin
    l := get_next_valid_line(f);
    result.M.address := bin_to_slv(l.all, ADDR_WIDTH)(ADDR_WIDTH-1 downto 0);

    l := get_next_valid_line(f);
    result.M.rd := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.M.wr := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.M.byteena := bin_to_slv(l.all, 4);

    l := get_next_valid_line(f);
    result.M.wrdata := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.R := bin_to_slv(l.all, DATA_WIDTH);

    l := get_next_valid_line(f);
    result.B := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.XL := str_to_sl(l(1));

    l := get_next_valid_line(f);
    result.XS := str_to_sl(l(1));

    return result;
  end function;

  procedure check_output(output_ref : output_t) is
    variable passed : boolean;
  begin
    passed := (outp = output_ref);

    if passed then
      report " PASSED: "
        & "op.memread="   & to_string(inp.op.memread)
        & " op.memwrite=" & to_string(inp.op.memwrite)
        & " op.memtype="  & memtype_type'image(inp.op.memtype)
        & " A="           & to_string(inp.A)
        & " W="           & to_string(inp.W)
        & " D.rddata="    & to_string(inp.D.rddata)
        & " D.busy="      & to_string(inp.D.busy) & lf
        severity note;
    else
      report "FAILED: "
        & "op.memread=" & to_string(inp.op.memread)
        & " op.memwrite=" & to_string(inp.op.memwrite)
        & " op.memtype=" & memtype_type'image(inp.op.memtype)
        & " A=" & to_string(inp.A) & " W=" & to_string(inp.W)
        & " D.rddata=" & to_string(inp.D.rddata)
        & " D.busy=" & to_string(inp.D.busy) & lf
        & "**    expected: M.address=" & to_string(output_ref.M.address)
        & " M.rd=" & to_string(output_ref.M.rd)
        & " M.wr=" & to_string(output_ref.M.wr)
        & " M.byteena=" & to_string(output_ref.M.byteena)
        & " M.wrdata=" & to_string(output_ref.M.wrdata)
        & " R=" & to_string(output_ref.R) & " B=" & to_string(output_ref.B)
        & " XL=" & to_string(output_ref.XL) & " XS=" & to_string(output_ref.XS) & lf
        & "**    actual:   M.address=" & to_string(outp.M.address)
        & " M.rd=" & to_string(outp.M.rd)
        & " M.wr=" & to_string(outp.M.wr)
        & " M.byteena=" & to_string(outp.M.byteena)
        & " M.wrdata=" & to_string(outp.M.wrdata)
        & " R=" & to_string(outp.R)
        & " B=" & to_string(outp.B)
        & " XL=" & to_string(outp.XL)
        & " XS=" & to_string(outp.XS) & lf
        severity error;
    end if;
  end procedure;

begin

  memu_inst : entity work.memu
    port map (
      op => inp.op,
      A => inp.A,
      W => inp.W,
      D => inp.D,
      M => outp.M,
      R => outp.R,
      B => outp.B,
      XL => outp.XL,
      XS => outp.XS
      );

  stimulus : process
    variable fstatus: file_open_status;
  begin
    file_open(fstatus, input_file, "testdata/input.txt", READ_MODE);

    timeout(1, CLK_PERIOD);

    while not endfile(input_file) loop
      timeout(1, CLK_PERIOD);

      inp <= read_next_input(input_file);

      timeout(1, CLK_PERIOD);
    end loop;

    wait;
  end process;

  output_checker : process
    variable fstatus: file_open_status;
    variable output_ref : output_t;
  begin
    file_open(fstatus, output_ref_file, "testdata/output.txt", READ_MODE);

    timeout(1, CLK_PERIOD);

    while not endfile(output_ref_file) loop
      timeout(2, CLK_PERIOD);

      output_ref := read_next_output(output_ref_file);

      check_output(output_ref);
    end loop;

    stop <= true;
    wait;
  end process;

  generate_clk : process
  begin
    clk_generate(clk, CLK_PERIOD, stop);
    wait;
  end process;

end architecture;
