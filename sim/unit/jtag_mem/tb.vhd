-- striv: unit bench for the JTAG loader (rtl/soc/jtag_mem.vhd inside
-- rtl/soc/devices.vhd with JTAG_LOADER = true). Not a miriv bench.
--
-- Checks: address register and its read-back, word writes with
-- auto-increment (one word per scan, as miriv; many words per scan),
-- read-back the same two ways, the region decode (DMEM / IMEM / unmapped /
-- control), the run bit, the CPU's view of loaded data, and that scans
-- without the key (Vivado probing the USER registers) change nothing.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.jtag_bfm_pkg.all;

entity tb is
end entity;

architecture bench of tb is
    constant CLK_PERIOD : time := 10 ns;

    signal clk   : std_logic := '0';
    signal res_n : std_logic := '0';
    signal stop  : boolean := false;

    signal sys_res_n : std_logic;
    signal mem_i_out, mem_d_out : mem_out_type := MEM_OUT_NOP;
    signal mem_i_in,  mem_d_in  : mem_in_type;

    signal jtag : jtag_bfm_type := JTAG_BFM_IDLE;
    signal tdo_adr, tdo_dta : std_logic;
begin

    dut : entity work.devices
    generic map (
        IMEM_FILE   => "",
        DMEM_FILE   => "",
        UART_SIM    => false,
        JTAG_LOADER => true
    )
    port map (
        clk       => clk,
        res_n     => res_n,
        sys_res_n => sys_res_n,
        tim_irq   => open,
        tx        => open,

        mem_i_out => mem_i_out,
        mem_i_in  => mem_i_in,
        mem_d_out => mem_d_out,
        mem_d_in  => mem_d_in,

        jtag_tck     => jtag.tck,
        jtag_tdi     => jtag.tdi,
        jtag_capture => jtag.capture,
        jtag_shift   => jtag.shift,
        jtag_update  => jtag.update,
        jtag_sel_adr => jtag.sel_adr,
        jtag_sel_wr  => jtag.sel_wr,
        jtag_sel_rd  => jtag.sel_rd,
        jtag_tdo_adr => tdo_adr,
        jtag_tdo_dta => tdo_dta
    );

    clk <= not clk after CLK_PERIOD / 2 when not stop else '0';

    stimulus : process
        variable old : std_logic_vector(31 downto 0);
        constant BAD_KEY : std_logic_vector(17 downto 0) := not JTAG_KEY;
        variable w1  : jtag_word_array(0 to 0);
        variable w3  : jtag_word_array(0 to 2);
        variable r6  : jtag_word_array(0 to 5);

        procedure check(cond : boolean; msg : string) is
        begin
            assert cond report "FAILED: " & msg severity error;
        end procedure;

        procedure check_word(got, exp : std_logic_vector(31 downto 0); msg : string) is
        begin
            assert got = exp
                report "FAILED: " & msg & ": got " & to_hstring(got) & ", expected " & to_hstring(exp)
                severity error;
        end procedure;

        procedure cpu_read(signal m : out mem_out_type; adr : natural) is
        begin
            wait until rising_edge(clk);
            m.address <= std_logic_vector(to_unsigned(adr, ADDR_WIDTH));
            m.rd <= '1';
            wait until rising_edge(clk);
            m.rd <= '0';
            wait until rising_edge(clk);   -- data of the registered address is out now
        end procedure;
    begin
        wait for 2 * CLK_PERIOD;
        res_n <= '1';

        -- run bit: '1' after configuration (RUN_AT_POWERUP)
        wait for 5 * CLK_PERIOD;
        check(sys_res_n = '1', "sys_res_n high after power-up");

        -- address register reads back what was written before
        jtag_set_adr(jtag, tdo_adr, "10" & x"A5C");
        jtag_set_adr(jtag, tdo_adr, JTAG_ADR_CTRL, old);
        check(old = JTAG_KEY & "10" & x"A5C", "address read-back");

        -- hold: control bit 0 = 0
        jtag_write_ctrl(jtag, tdo_adr, tdo_dta, x"00000000");
        wait for 5 * CLK_PERIOD;
        check(sys_res_n = '0', "sys_res_n low after ctrl = 0");
        jtag_set_adr(jtag, tdo_adr, JTAG_ADR_CTRL);
        jtag_read(jtag, tdo_dta, w1);
        check_word(w1(0), x"00000000", "ctrl read-back 0");

        -- DMEM: three words in one scan, then two single-word scans (auto-increment)
        jtag_set_adr(jtag, tdo_adr, "00" & x"005");
        w3 := (x"11111111", x"22222222", x"80000001");
        jtag_write(jtag, tdo_dta, w3);
        w1(0) := x"DEADBEEF"; jtag_write(jtag, tdo_dta, w1);
        w1(0) := x"0BADF00D"; jtag_write(jtag, tdo_dta, w1);

        -- the address after 5 words is 0x00A
        jtag_set_adr(jtag, tdo_adr, "01" & x"005", old);
        check(old = JTAG_KEY & "00" & x"00A", "address after five written words");

        -- IMEM: same offset, different data
        w3 := (x"AAAAAAAA", x"55555555", x"12345678");
        jtag_write(jtag, tdo_dta, w3);

        -- unmapped region 10: writes go nowhere, reads give 0
        jtag_set_adr(jtag, tdo_adr, "10" & x"005");
        w1(0) := x"FFFFFFFF"; jtag_write(jtag, tdo_dta, w1);
        jtag_set_adr(jtag, tdo_adr, "10" & x"005");
        jtag_read(jtag, tdo_dta, w1);
        check_word(w1(0), x"00000000", "unmapped region reads 0");

        -- DMEM read-back: six words in one scan (word 4 is untouched, word 10 too)
        jtag_set_adr(jtag, tdo_adr, "00" & x"004");
        jtag_read(jtag, tdo_dta, r6);
        check_word(r6(0), x"00000000", "dmem[4]");
        check_word(r6(1), x"11111111", "dmem[5]");
        check_word(r6(2), x"22222222", "dmem[6]");
        check_word(r6(3), x"80000001", "dmem[7]");
        check_word(r6(4), x"DEADBEEF", "dmem[8]");
        check_word(r6(5), x"0BADF00D", "dmem[9]");
        jtag_set_adr(jtag, tdo_adr, "01" & x"005", old);
        check(old = JTAG_KEY & "00" & x"00A", "address after six read words");

        -- IMEM read-back: single-word scans (auto-increment), as miriv's read_data
        jtag_read(jtag, tdo_dta, w1); check_word(w1(0), x"AAAAAAAA", "imem[5]");
        jtag_read(jtag, tdo_dta, w1); check_word(w1(0), x"55555555", "imem[6]");
        jtag_read(jtag, tdo_dta, w1); check_word(w1(0), x"12345678", "imem[7]");
        jtag_read(jtag, tdo_dta, w1); check_word(w1(0), x"00000000", "imem[8]");

        -- last word of a region; the next address is the following region
        jtag_set_adr(jtag, tdo_adr, "00" & x"FFF");
        w1(0) := x"C0FFEE00"; jtag_write(jtag, tdo_dta, w1);
        jtag_set_adr(jtag, tdo_adr, "00" & x"FFF", old);
        check(old = JTAG_KEY & "01" & x"000", "address wraps into the next region");
        jtag_read(jtag, tdo_dta, w1); check_word(w1(0), x"C0FFEE00", "dmem[4095]");

        -- run: control bit 0 = 1
        jtag_write_ctrl(jtag, tdo_adr, tdo_dta, x"00000001");
        wait for 5 * CLK_PERIOD;
        check(sys_res_n = '1', "sys_res_n high after ctrl = 1");
        jtag_set_adr(jtag, tdo_adr, JTAG_ADR_CTRL);
        jtag_read(jtag, tdo_dta, w1);
        check_word(w1(0), x"00000001", "ctrl read-back 1");

        -- the CPU ports see the loaded words
        cpu_read(mem_d_out, 8);
        check_word(mem_d_in.rddata, x"DEADBEEF", "cpu view of dmem[8]");
        cpu_read(mem_i_out, 7);
        check_word(mem_i_in.rddata, x"12345678", "cpu view of imem[7]");

        -- foreign scans: an address scan without the key disarms the loader;
        -- data scans then neither write, nor move the address, nor touch ctrl
        jtag_set_adr(jtag, tdo_adr, "00" & x"005");
        jtag_set_adr(jtag, tdo_adr, "11" & x"FFF", old, BAD_KEY);
        check(old = JTAG_KEY & "00" & x"005", "address before the foreign scan");
        w3 := (x"FFFFFFFF", x"FFFFFFFE", x"FFFFFFFC");
        jtag_write(jtag, tdo_dta, w3);
        jtag_read(jtag, tdo_dta, r6);
        jtag_set_adr(jtag, tdo_adr, "00" & x"005", old);
        check(old = JTAG_KEY & "00" & x"005", "a foreign scan leaves the address alone");
        jtag_read(jtag, tdo_dta, w3);
        check_word(w3(0), x"11111111", "dmem[5] after foreign scans");
        check_word(w3(1), x"22222222", "dmem[6] after foreign scans");
        check_word(w3(2), x"80000001", "dmem[7] after foreign scans");
        wait for 5 * CLK_PERIOD;
        check(sys_res_n = '1', "ctrl unchanged by foreign scans");

        report "jtag_mem bench done";
        stop <= true;
        wait;
    end process;

end architecture;
