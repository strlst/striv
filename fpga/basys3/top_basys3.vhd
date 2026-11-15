-- striv: Basys 3 (XC7A35T-1CPG236C) top level.
--
-- Takes the place of miriv/quartus/top.vhd plus the Altera PLL.
--
-- Programs are loaded over JTAG (fpga/basys3/load.tcl) through three user
-- data registers on the FPGA's own TAP, the counterpart of miriv's
-- sld_virtual_jtag instructions (rtl/soc/jtag_mem.vhd):
--   USER2 (IR 0x03) address, USER3 (IR 0x22) write data, USER4 (IR 0x23) read data
-- USER1 is left free for a Vivado debug hub.
-- (Vivado probes these registers itself, hence the key in the address scan.)
-- A program can also be baked in as BRAM init (IMEM_FILE/DMEM_FILE, absolute
-- paths, set at synthesis time); with RUN_AT_POWERUP = '1' it starts right
-- after configuration. The loader works on such a bitstream as well.
--
--   clk100  W5   100 MHz oscillator -> MMCM -> 75 MHz (miriv's frequency)
--   btnC    U18  reset (active high)
--   btnU    T18  external interrupt (ext_irq), synchronized
--   RsRx    B18  UART RX (from the FT2232)
--   RsTx    A18  UART TX (to the FT2232), 115200 8N1
--   led(0)       MMCM locked
--   led(1)       heartbeat (~1 Hz while the clock runs)
--   led(2)       UART TX activity (stretched)
--   led(3)       timer interrupt pending
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library unisim;
use unisim.vcomponents.all;

use work.mem_pkg.all;

entity top_basys3 is
    generic (
        IMEM_FILE : string  := "";
        DMEM_FILE : string  := "";
        CLK_FREQ  : natural := 75000000;
        BAUD      : natural := 115200;
        RUN_AT_POWERUP : std_logic := '1'  -- '0': hold the CPU in reset until a program is loaded
    );
    port (
        clk100 : in  std_logic;
        btnC   : in  std_logic;
        btnU   : in  std_logic;
        RsRx   : in  std_logic;
        RsTx   : out std_logic;
        led    : out std_logic_vector(3 downto 0)
    );
end entity;

architecture rtl of top_basys3 is
    signal clkfb, clkfb_buf, clk_mmcm, clk : std_logic;
    signal locked : std_logic;

    signal rst_sync : std_logic_vector(3 downto 0) := (others => '0');
    signal res_n    : std_logic;   -- board reset (button, MMCM lock)
    signal sys_res_n : std_logic;  -- res_n and the loader's run bit

    signal j_tck_raw, j_tck, j_tdi, j_capture, j_shift, j_update : std_logic;
    signal j_sel_adr, j_sel_wr, j_sel_rd : std_logic;
    signal j_tdo_adr, j_tdo_dta : std_logic;

    signal ext_irq, tim_irq, tx : std_logic;

    signal mem_i_in,  mem_d_in  : mem_in_type;
    signal mem_i_out, mem_d_out : mem_out_type;

    signal heartbeat : unsigned(25 downto 0) := (others => '0');
    signal tx_act    : unsigned(19 downto 0) := (others => '0');

    -- MMCM: VCO = 100 MHz * CLKFBOUT_MULT_F / DIVCLK_DIVIDE, out = VCO / CLKOUT0_DIVIDE_F
    -- 75 MHz: 900 MHz / 12
    constant MMCM_MULT : real := 9.0;
    constant MMCM_DIV  : real := 900.0e6 / real(CLK_FREQ);
begin

    mmcm_inst : MMCME2_BASE
    generic map (
        CLKIN1_PERIOD    => 10.0,
        CLKFBOUT_MULT_F  => MMCM_MULT,
        DIVCLK_DIVIDE    => 1,
        CLKOUT0_DIVIDE_F => MMCM_DIV
    )
    port map (
        CLKIN1   => clk100,
        CLKFBIN  => clkfb_buf,
        CLKFBOUT => clkfb,
        CLKOUT0  => clk_mmcm,
        LOCKED   => locked,
        PWRDWN   => '0',
        RST      => '0'
    );

    fb_bufg  : BUFG port map (I => clkfb,    O => clkfb_buf);
    clk_bufg : BUFG port map (I => clk_mmcm, O => clk);

    -- reset: asserted asynchronously (button or MMCM not locked),
    -- released synchronously to clk
    reset_p : process(clk, btnC, locked)
    begin
        if btnC = '1' or locked = '0' then
            rst_sync <= (others => '0');
        elsif rising_edge(clk) then
            rst_sync <= rst_sync(rst_sync'high-1 downto 0) & '1';
        end if;
    end process;
    res_n <= rst_sync(rst_sync'high);

    -- JTAG loader access. The three primitives see the same TAP; TCK, TDI,
    -- CAPTURE, SHIFT and UPDATE are taken from the first one.
    bscan_adr : BSCANE2
    generic map (JTAG_CHAIN => 2)
    port map (
        TCK => j_tck_raw, TDI => j_tdi, CAPTURE => j_capture, SHIFT => j_shift,
        UPDATE => j_update, SEL => j_sel_adr, TDO => j_tdo_adr,
        DRCK => open, RESET => open, RUNTEST => open, TMS => open
    );

    bscan_wr : BSCANE2
    generic map (JTAG_CHAIN => 3)
    port map (
        SEL => j_sel_wr, TDO => j_tdo_dta,
        TCK => open, TDI => open, CAPTURE => open, SHIFT => open,
        DRCK => open, RESET => open, RUNTEST => open, TMS => open, UPDATE => open
    );

    bscan_rd : BSCANE2
    generic map (JTAG_CHAIN => 4)
    port map (
        SEL => j_sel_rd, TDO => j_tdo_dta,
        TCK => open, TDI => open, CAPTURE => open, SHIFT => open,
        DRCK => open, RESET => open, RUNTEST => open, TMS => open, UPDATE => open
    );

    tck_bufg : BUFG port map (I => j_tck_raw, O => j_tck);

    ext_irq_sync : entity work.sync
    generic map (
        SYNC_STAGES => 2,
        RESET_VALUE => '0'
    )
    port map (
        clk      => clk,
        res_n    => res_n,
        data_in  => btnU,
        data_out => ext_irq
    );

    core_inst : entity work.core
    port map (
        clk     => clk,
        res_n   => sys_res_n,
        ext_irq => ext_irq,
        tim_irq => tim_irq,

        mem_i_out => mem_i_out,
        mem_i_in  => mem_i_in,

        mem_d_out => mem_d_out,
        mem_d_in  => mem_d_in
    );

    devices_inst : entity work.devices
    generic map (
        IMEM_FILE => IMEM_FILE,
        DMEM_FILE => DMEM_FILE,
        BAUD      => BAUD,
        CLK_FREQ  => CLK_FREQ,
        JTAG_LOADER    => true,
        RUN_AT_POWERUP => RUN_AT_POWERUP
    )
    port map (
        clk     => clk,
        res_n   => res_n,
        sys_res_n => sys_res_n,

        jtag_tck     => j_tck,
        jtag_tdi     => j_tdi,
        jtag_capture => j_capture,
        jtag_shift   => j_shift,
        jtag_update  => j_update,
        jtag_sel_adr => j_sel_adr,
        jtag_sel_wr  => j_sel_wr,
        jtag_sel_rd  => j_sel_rd,
        jtag_tdo_adr => j_tdo_adr,
        jtag_tdo_dta => j_tdo_dta,

        tim_irq => tim_irq,
        rx      => RsRx,
        tx      => tx,

        mem_i_out => mem_i_out,
        mem_i_in  => mem_i_in,

        mem_d_out => mem_d_out,
        mem_d_in  => mem_d_in
    );
    RsTx <= tx;

    leds_p : process(clk)
    begin
        if rising_edge(clk) then
            heartbeat <= heartbeat + 1;
            if tx = '0' then
                tx_act <= (others => '1');
            elsif tx_act /= 0 then
                tx_act <= tx_act - 1;
            end if;
        end if;
    end process;

    led(0) <= locked;
    led(1) <= heartbeat(heartbeat'high);
    led(2) <= '1' when tx_act /= 0 else '0';
    led(3) <= tim_irq;

end architecture;
