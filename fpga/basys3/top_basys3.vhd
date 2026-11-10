-- striv: Basys 3 (XC7A35T-1CPG236C) top level.
--
-- Takes the place of miriv/quartus/top.vhd plus the Altera PLL and the
-- JTAG bootloader. The program comes from BRAM init (IMEM_FILE/DMEM_FILE,
-- absolute paths, set at synthesis time).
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
        BAUD      : natural := 115200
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
    signal res_n    : std_logic;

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
        res_n   => res_n,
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
        CLK_FREQ  => CLK_FREQ
    )
    port map (
        clk     => clk,
        res_n   => res_n,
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
