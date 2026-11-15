-- striv: bus-functional model of the host side of the JTAG loader, for the
-- testbenches. It produces what a Xilinx BSCANE2 gives the design
-- (tck, tdi, capture, shift, update and one select line per user instruction) for
-- the scans that fpga/basys3/load.tcl issues.
--
-- The lines change on the falling edge of tck, as the TAP controller's do.
-- TCK_PERIOD is deliberately unrelated to the CPU clock. It is faster than a
-- real cable (15 MHz) to keep simulations short; the loader logic has no
-- timing relation to the CPU clock apart from the synchronized run bit.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package jtag_bfm_pkg is
    constant TCK_PERIOD : time := 3.1 ns;

    type jtag_bfm_type is record
        tck, tdi, capture, shift, update, sel_adr, sel_wr, sel_rd : std_logic;
    end record;
    constant JTAG_BFM_IDLE : jtag_bfm_type := (others => '0');

    type jtag_word_array is array (natural range <>) of std_logic_vector(31 downto 0);

    -- loader address map (rtl/soc/devices.vhd)
    constant JTAG_ADR_DMEM : std_logic_vector(13 downto 0) := "00" & x"000";
    constant JTAG_ADR_IMEM : std_logic_vector(13 downto 0) := "01" & x"000";
    constant JTAG_ADR_CTRL : std_logic_vector(13 downto 0) := "11" & x"FFF";
    -- the key that arms the loader (generic KEY of rtl/soc/jtag_mem.vhd)
    constant JTAG_KEY : std_logic_vector(17 downto 0) := "10" & x"A5C3";

    type jtag_ir_type is (IR_ADR, IR_WR, IR_RD);

    -- an IR scan: selects one of the three data registers
    procedure jtag_ir(signal j : out jtag_bfm_type; ir : jtag_ir_type);
    -- a DR scan of din'length bits, lowest index first; dout gets what came out
    procedure jtag_dr(signal j : out jtag_bfm_type; signal tdo : in std_logic;
                      din : std_logic_vector; dout : out std_logic_vector);

    -- set the address (with the key: arms the loader); old gets the 32-bit
    -- word the register captured, KEY & previous address
    procedure jtag_set_adr(signal j : out jtag_bfm_type; signal tdo_adr : in std_logic;
                           adr : std_logic_vector(13 downto 0));
    procedure jtag_set_adr(signal j : out jtag_bfm_type; signal tdo_adr : in std_logic;
                           adr : std_logic_vector(13 downto 0);
                           old : out std_logic_vector(31 downto 0);
                           key : std_logic_vector(17 downto 0) := JTAG_KEY);
    -- one scan carrying all the words, starting at the current address
    procedure jtag_write(signal j : out jtag_bfm_type; signal tdo_dta : in std_logic;
                         words : jtag_word_array);
    procedure jtag_read(signal j : out jtag_bfm_type; signal tdo_dta : in std_logic;
                        words : out jtag_word_array);
    procedure jtag_write_ctrl(signal j : out jtag_bfm_type; signal tdo_adr, tdo_dta : in std_logic;
                              val : std_logic_vector(31 downto 0));
end package;

package body jtag_bfm_pkg is

    procedure tick(signal j : out jtag_bfm_type; n : positive := 1) is
    begin
        for i in 1 to n loop
            wait for TCK_PERIOD / 2;
            j.tck <= '1';
            wait for TCK_PERIOD - TCK_PERIOD / 2;
            j.tck <= '0';
        end loop;
    end procedure;

    procedure jtag_ir(signal j : out jtag_bfm_type; ir : jtag_ir_type) is
    begin
        j.sel_adr <= '0'; j.sel_wr <= '0'; j.sel_rd <= '0';
        tick(j, 4);
        case ir is
            when IR_ADR => j.sel_adr <= '1';
            when IR_WR  => j.sel_wr  <= '1';
            when IR_RD  => j.sel_rd  <= '1';
        end case;
        tick(j, 2);
    end procedure;

    procedure jtag_dr(signal j : out jtag_bfm_type; signal tdo : in std_logic;
                      din : std_logic_vector; dout : out std_logic_vector) is
        alias d : std_logic_vector(0 to din'length-1) is din;
        variable q : std_logic_vector(0 to din'length-1);
    begin
        tick(j);                 -- Select-DR-Scan
        j.capture <= '1';
        tick(j);                 -- Capture-DR
        j.capture <= '0';
        j.shift <= '1';
        for i in d'range loop    -- Shift-DR
            j.tdi <= d(i);
            wait for TCK_PERIOD / 2;
            q(i) := tdo;
            j.tck <= '1';
            wait for TCK_PERIOD - TCK_PERIOD / 2;
            j.tck <= '0';
        end loop;
        j.shift <= '0';
        tick(j);                 -- Exit1-DR
        j.update <= '1';
        tick(j);                 -- Update-DR
        j.update <= '0';
        tick(j);                 -- Run-Test/Idle
        dout := q;
    end procedure;

    procedure jtag_set_adr(signal j : out jtag_bfm_type; signal tdo_adr : in std_logic;
                           adr : std_logic_vector(13 downto 0);
                           old : out std_logic_vector(31 downto 0);
                           key : std_logic_vector(17 downto 0) := JTAG_KEY) is
        constant word : std_logic_vector(31 downto 0) := key & adr;
        variable din, dout : std_logic_vector(0 to 31);
    begin
        for i in 0 to 31 loop din(i) := word(i); end loop;
        jtag_ir(j, IR_ADR);
        jtag_dr(j, tdo_adr, din, dout);
        for i in 0 to 31 loop old(i) := dout(i); end loop;
    end procedure;

    procedure jtag_set_adr(signal j : out jtag_bfm_type; signal tdo_adr : in std_logic;
                           adr : std_logic_vector(13 downto 0)) is
        variable old : std_logic_vector(31 downto 0);
    begin
        jtag_set_adr(j, tdo_adr, adr, old);
    end procedure;

    procedure jtag_write(signal j : out jtag_bfm_type; signal tdo_dta : in std_logic;
                         words : jtag_word_array) is
        alias w : jtag_word_array(0 to words'length-1) is words;
        variable din, dout : std_logic_vector(0 to 32*words'length-1);
    begin
        for k in w'range loop
            for i in 0 to 31 loop din(32*k + i) := w(k)(i); end loop;
        end loop;
        jtag_ir(j, IR_WR);
        jtag_dr(j, tdo_dta, din, dout);
    end procedure;

    procedure jtag_read(signal j : out jtag_bfm_type; signal tdo_dta : in std_logic;
                        words : out jtag_word_array) is
        variable r : jtag_word_array(0 to words'length-1);
        variable din, dout : std_logic_vector(0 to 32*words'length-1) := (others => '0');
    begin
        jtag_ir(j, IR_RD);
        jtag_dr(j, tdo_dta, din, dout);
        for k in r'range loop
            for i in 0 to 31 loop r(k)(i) := dout(32*k + i); end loop;
        end loop;
        words := r;
    end procedure;

    procedure jtag_write_ctrl(signal j : out jtag_bfm_type; signal tdo_adr, tdo_dta : in std_logic;
                              val : std_logic_vector(31 downto 0)) is
        variable w : jtag_word_array(0 to 0) := (0 => val);
    begin
        jtag_set_adr(j, tdo_adr, JTAG_ADR_CTRL);
        jtag_write(j, tdo_dta, w);
    end procedure;

end package body;
