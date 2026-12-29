-- striv: exhaustive bench for the CSR address check in osext_decode (miriv-bugs B22) and for the
-- bit that says whether an instruction counts in minstret (B23).
--
-- Every CSR address with every CSR instruction, rs1 (or the immediate) zero and nonzero, rd zero
-- and nonzero: an access to a CSR that does not exist and a write to a read-only CSR must raise an
-- illegal-instruction exception and must not reach the CSR unit. Every other access must pass
-- unchanged. ECALL, EBREAK, MRET and WFI carry no CSR address and must not be affected.
-- Every instruction counts, except one that writes minstret or minstreth, and a flushed one.
-- The list of existing CSRs is kept here on purpose, independent of the one in the RTL.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity tb is
end entity;

architecture bench of tb is
  signal clk : std_logic := '0';
  signal flush : std_logic := '0';
  signal instr : data_type := (others => '0');
  signal os_out : osext_decode_out_type;
  signal exec_op : osext_exec_op_type;
  signal mem_op : osext_mem_op_type;

  type range_t is record
    first, last : natural;
  end record;
  type ranges_t is array (natural range <>) of range_t;
  constant EXISTING : ranges_t := (
    (16#300#, 16#301#), -- mstatus, misa
    (16#304#, 16#305#), -- mie, mtvec
    (16#310#, 16#310#), -- mstatush
    (16#320#, 16#320#), -- mcountinhibit
    (16#323#, 16#33F#), -- mhpmevent3-31
    (16#340#, 16#344#), -- mscratch, mepc, mcause, mtval, mip
    (16#7A0#, 16#7A2#), -- tselect, tdata1, tdata2
    (16#B00#, 16#B00#), -- mcycle
    (16#B02#, 16#B1F#), -- minstret, mhpmcounter3-31
    (16#B80#, 16#B80#), -- mcycleh
    (16#B82#, 16#B9F#), -- minstreth, mhpmcounter3h-31h
    (16#C00#, 16#C00#), -- cycle
    (16#C02#, 16#C02#), -- instret
    (16#C80#, 16#C80#), -- cycleh
    (16#C82#, 16#C82#), -- instreth
    (16#F11#, 16#F15#)  -- mvendorid, marchid, mimpid, mhartid, mconfigptr
    );

  type f3_t is record
    funct3 : natural;
    op : csr_op_type;
  end record;
  type f3s_t is array (natural range <>) of f3_t;
  constant CSR_INSTR : f3s_t := (
    (1, CSR_CSRRW), (2, CSR_CSRRS), (3, CSR_CSRRC),
    (5, CSR_CSRRWI), (6, CSR_CSRRSI), (7, CSR_CSRRCI)
    );
begin
  os_out.instr_reg <= instr;
  os_out.funct7 <= instr(31 downto 25);
  os_out.funct3 <= instr(14 downto 12);
  os_out.exc_illegal <= '0';

  dut : entity work.osext_decode
    port map (
      clk           => clk,
      res_n         => '1',
      stall         => '0',
      flush         => flush,
      os_out        => os_out,
      prediction    => '0',
      int_vec       => (others => '0'),
      osext_exec_op => exec_op,
      osext_mem_op  => mem_op
      );

  stimulus : process
    variable cases, traps, existing_count, errors : natural := 0;
    variable exists, writes, illegal : boolean;
    variable want_op : csr_op_type;
    variable want_exc : exc_vec_type;
    variable want_instret : std_logic := '1';

    procedure check(what : string; op : csr_op_type; csrw : std_logic; exc : exc_vec_type) is
    begin
      cases := cases + 1;
      if exec_op.csrop /= op or mem_op.trapop.csrw /= csrw or mem_op.trapop.exc_vec /= exc
        or mem_op.instret /= want_instret then
        errors := errors + 1;
        if errors <= 10 then
          report "FAILED: " & what & " instr=" & to_hstring(instr) & " csrop=" & csr_op_type'image(exec_op.csrop)
            & " csrw=" & to_string(mem_op.trapop.csrw) & " exc_vec=" & to_hstring(mem_op.trapop.exc_vec)
            & " instret=" & to_string(mem_op.instret)
            severity error;
        end if;
      end if;
    end procedure;
  begin
    -- one instruction enters the stage
    wait for 1 ns;
    clk <= '1';
    wait for 1 ns;
    for adr in 0 to 4095 loop
      exists := false;
      for i in EXISTING'range loop
        exists := exists or (adr >= EXISTING(i).first and adr <= EXISTING(i).last);
      end loop;
      if exists then
        existing_count := existing_count + 1;
      end if;
      for f in CSR_INSTR'range loop
        for rs1 in 0 to 1 loop
          for rd in 0 to 1 loop
            instr <= std_logic_vector(to_unsigned(adr, 12)) & std_logic_vector(to_unsigned(rs1 * 11, 5))
              & std_logic_vector(to_unsigned(CSR_INSTR(f).funct3, 3)) & std_logic_vector(to_unsigned(rd * 10, 5)) & "1110011";
            wait for 1 ns;
            -- csrrw and csrrwi always write, the others only with a nonzero rs1 field
            writes := CSR_INSTR(f).op = CSR_CSRRW or CSR_INSTR(f).op = CSR_CSRRWI or rs1 = 1;
            illegal := not exists or (writes and adr >= 16#C00#);
            if writes and (adr = 16#B02# or adr = 16#B82#) then
              want_instret := '0';
            else
              want_instret := '1';
            end if;
            want_exc := (others => '0');
            if illegal then
              traps := traps + 1;
              want_exc(EXC_CODE_ILLEGAL_INSTR) := '1';
              check("must trap", CSR_NOP, '0', want_exc);
            elsif writes then
              check("legal write", CSR_INSTR(f).op, '1', want_exc);
            else
              check("legal read", CSR_INSTR(f).op, '0', want_exc);
            end if;
          end loop;
        end loop;
      end loop;
    end loop;
    assert existing_count = 114 report "FAILED: expected 114 existing CSRs" severity error;

    want_instret := '1';
    instr <= X"00000073";
    wait for 1 ns;
    want_exc := (EXC_CODE_M_ENV_CALL => '1', others => '0');
    check("ecall", CSR_NOP, '0', want_exc);
    instr <= X"00100073";
    wait for 1 ns;
    want_exc := (EXC_CODE_BREAKPOINT => '1', others => '0');
    check("ebreak", CSR_NOP, '0', want_exc);
    instr <= X"30200073";
    wait for 1 ns;
    want_exc := (others => '0');
    check("mret", CSR_CSRRW, '0', want_exc);
    assert mem_op.trapop.mret = '1' and exec_op.csraddr = X"341" report "FAILED: mret does not read mepc" severity error;
    instr <= X"10500073";
    wait for 1 ns;
    check("wfi", CSR_NOP, '0', want_exc);

    -- a flush leaves a bubble, which does not count
    clk <= '0';
    flush <= '1';
    wait for 1 ns;
    clk <= '1';
    wait for 1 ns;
    want_instret := '0';
    check("flushed", CSR_NOP, '0', want_exc);

    report "osext_decode: " & integer'image(cases) & " cases, " & integer'image(traps) & " CSR accesses trap, "
      & integer'image(errors) & " errors";
    wait;
  end process;
end architecture;
