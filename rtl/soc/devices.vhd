-- striv: memory-mapped devices (IMEM, DMEM, UART, timer).
-- Merged from miriv/bootloader_sim/src/devices.vhd (sim) and
-- miriv/bootloader/devices.vhd (hw).
--
-- JTAG_LOADER = true adds the program loader (miriv/bootloader/memory.vhd):
-- jtag_mem gets a second port into IMEM and DMEM plus a control register,
-- all in the tck domain. Loader address map (word address bits 13:12):
--   00 -> DMEM, 01 -> IMEM, 11 -> control register (bit 0: 1 = run, 0 = hold in reset)
-- While control bit 0 is 0, sys_res_n is low: the core (connect it to
-- sys_res_n) and all devices are in reset, the memories keep their contents.
-- With JTAG_LOADER = false, sys_res_n is res_n and nothing else changes.
-- Data address map (word address bits 13:12):
--   00 -> DMEM, 01 -> interrupt controller (words 0 to 7) and OLED display (the rest),
--   10 -> counter/mtime, 11 -> UART
library ieee;
use ieee.std_logic_1164.all;

use work.mem_pkg.all;

entity devices is
  generic (
    IMEM_FILE  : string;
    DMEM_FILE  : string;
    IMEM_DELAY : natural := 0;
    DMEM_DELAY : natural := 0;
    BAUD       : natural := 115200;
    CLK_FREQ   : natural := 75000000;
    -- striv additions (defaults = hardware configuration)
    MEM_ADR_WIDTH : natural := 12;    -- words per memory = 2**MEM_ADR_WIDTH (miriv hw: 12)
    TICK_CYCLES   : natural := 0;     -- cycles per mtime tick; 0: CLK_FREQ/1e6 (1 us)
    UART_SIM      : boolean := false; -- true: UART TX bytes go to output.txt
    JTAG_LOADER   : boolean := false;
    OLED_MS_CYCLES       : natural := 0;   -- cycles per millisecond of the display's power sequence; 0: CLK_FREQ/1000
    OLED_SPI_HALF_PERIOD : positive := 6;  -- see oled_spi
    RUN_AT_POWERUP : std_logic := '1'  -- control bit 0 after configuration (JTAG_LOADER only)
  );
  port (
    clk     : in std_logic;
    res_n   : in std_logic;
    por_n   : in std_logic := '1';  -- power-on reset, only for the display's power sequence
    sys_res_n : out std_logic;  -- reset for the core: res_n and "run"

    tim_irq : out std_logic;
    ext_line : in  std_logic := '0';  -- external interrupt line (synchronous)
    ext_irq  : out std_logic;         -- pending external interrupt (mip.MEIP)
    inputs   : in  std_logic_vector(5 downto 0) := (others => '0');  -- buttons and switches (debounced), see irqctl

    rx      : in  std_logic := '1';
    tx      : out std_logic;

    -- PmodOLEDrgb (see oled)
    oled_cs_n   : out std_logic;
    oled_sdin   : out std_logic;
    oled_sclk   : out std_logic;
    oled_dc     : out std_logic;
    oled_res_n  : out std_logic;
    oled_vccen  : out std_logic;
    oled_pmoden : out std_logic;

    -- instruction interface
    mem_i_out  : in  mem_out_type;
    mem_i_in   : out mem_in_type;

    -- data interface
    mem_d_out  : in  mem_out_type;
    mem_d_in   : out mem_in_type;

    -- JTAG loader (see jtag_mem.vhd), tck domain
    jtag_tck     : in  std_logic := '0';
    jtag_tdi     : in  std_logic := '0';
    jtag_capture : in  std_logic := '0';
    jtag_shift   : in  std_logic := '0';
    jtag_update  : in  std_logic := '0';
    jtag_sel_adr : in  std_logic := '0';
    jtag_sel_wr  : in  std_logic := '0';
    jtag_sel_rd  : in  std_logic := '0';
    jtag_tdo_adr : out std_logic;
    jtag_tdo_dta : out std_logic
  );
end entity;

architecture impl of devices is
  signal ocram_out : mem_out_type;
  signal ocram_in  : mem_in_type;
  signal ocram_out_del : mem_out_type;
  signal ocram_in_del  : mem_in_type;

  signal uart_out : mem_out_type;
  signal uart_in  : mem_in_type;

  signal counter_out : mem_out_type;
  signal counter_in  : mem_in_type;
  signal irqctl_out : mem_out_type;
  signal irqctl_in  : mem_in_type;
  signal oled_out : mem_out_type;
  signal oled_in  : mem_in_type;

  signal mem_i_in_del : mem_in_type;
  signal mem_i_out_del : mem_out_type;

  type mux_type is (MUX_OCRAM, MUX_UART, MUX_COUNT, MUX_IRQCTL, MUX_OLED);
  signal mux : mux_type;

  pure function oled_ms_cycles_f return positive is
  begin
    if OLED_MS_CYCLES = 0 then
      return CLK_FREQ / 1000;
    end if;
    return OLED_MS_CYCLES;
  end function;

  -- reset of everything in here except the loader
  signal rst_n : std_logic;

  -- loader, tck domain
  constant JTAG_ADR_WIDTH : natural := 14;
  signal j_adr    : std_logic_vector(JTAG_ADR_WIDTH-1 downto 0) := (others => '0');
  signal j_wr     : std_logic := '0';
  signal j_wr_i, j_wr_d : std_logic;
  signal j_wrdata : mem_data_type := (others => '0');
  signal j_rddata, j_q_i, j_q_d : mem_data_type;
  signal ctrl     : mem_data_type := (0 => RUN_AT_POWERUP, others => '0');

begin

  sys_res_n <= rst_n;

  no_loader : if not JTAG_LOADER generate
    rst_n <= res_n;
    jtag_tdo_adr <= '0';
    jtag_tdo_dta <= '0';
  end generate;

  loader : if JTAG_LOADER generate
    signal run_s : std_logic;
  begin
    assert MEM_ADR_WIDTH <= JTAG_ADR_WIDTH-2
      report "devices: JTAG loader regions hold at most 2**12 words" severity failure;

    jtag_mem_inst : entity work.jtag_mem
      generic map (
        DTA_WIDTH => DATA_WIDTH,
        ADR_WIDTH => JTAG_ADR_WIDTH
        )
      port map (
        tck     => jtag_tck,
        tdi     => jtag_tdi,
        capture => jtag_capture,
        shift   => jtag_shift,
        update  => jtag_update,
        sel_adr => jtag_sel_adr,
        sel_wr  => jtag_sel_wr,
        sel_rd  => jtag_sel_rd,
        tdo_adr => jtag_tdo_adr,
        tdo_dta => jtag_tdo_dta,
        adr     => j_adr,
        wr      => j_wr,
        wrdata  => j_wrdata,
        rddata  => j_rddata
        );

    with j_adr(JTAG_ADR_WIDTH-1 downto JTAG_ADR_WIDTH-2) select j_rddata <=
      j_q_d           when "00",
      j_q_i           when "01",
      ctrl            when "11",
      (others => '0') when others;

    j_wr_d <= j_wr when j_adr(JTAG_ADR_WIDTH-1 downto JTAG_ADR_WIDTH-2) = "00" else '0';
    j_wr_i <= j_wr when j_adr(JTAG_ADR_WIDTH-1 downto JTAG_ADR_WIDTH-2) = "01" else '0';

    ctrl_p : process(jtag_tck)
    begin
      if rising_edge(jtag_tck) then
        if j_wr = '1' and j_adr(JTAG_ADR_WIDTH-1 downto JTAG_ADR_WIDTH-2) = "11" then
          ctrl <= j_wrdata;
        end if;
      end if;
    end process;

    -- control bit 0 -> clk domain; the reset is asserted and released
    -- synchronously to clk
    run_sync : entity work.sync
      generic map (
        SYNC_STAGES => 2,
        RESET_VALUE => '0'
        )
      port map (
        clk      => clk,
        res_n    => res_n,
        data_in  => ctrl(0),
        data_out => run_s
        );

    rst_p : process(clk, res_n)
    begin
      if res_n = '0' then
        rst_n <= '0';
      elsif rising_edge(clk) then
        rst_n <= run_s;
      end if;
    end process;
  end generate;

  delay_d_inst : entity work.delay
    generic map (
      CYCLES => DMEM_DELAY
      )
    port map (
      clk      => clk,
      res_n    => rst_n,

      -- master interface
      mem_out_m  => ocram_out,
      mem_in_m   => ocram_in,

      -- slave interface
      mem_out_s  => ocram_out_del,
      mem_in_s   => ocram_in_del
      );

  delay_i_inst : entity work.delay
    generic map (
      CYCLES => IMEM_DELAY
      )
    port map (
      clk      => clk,
      res_n    => rst_n,

      -- master interface
      mem_out_m  => mem_i_out,
      mem_in_m   => mem_i_in,

      -- slave interface
      mem_out_s  => mem_i_out_del,
      mem_in_s   => mem_i_in_del
      );

  uart_inst : entity work.serial_port_wrapper
    generic map (
      clk_freq  => CLK_FREQ,
      baud_rate => BAUD,
      sync_stages => 2,
      tx_fifo_depth => 4,
      rx_fifo_depth => 4,
      SIM => UART_SIM
      )
    port map (
      clk     => clk,
      res_n   => rst_n,

      address => uart_out.address(0 downto 0),
      wr      => uart_out.wr,
      wr_data => uart_out.wrdata,
      rd      => uart_out.rd,
      rd_data => uart_in.rddata,

      tx      => tx,
      rx      => rx
      );
  uart_in.busy <= '0';

  imem_inst : entity work.ram
    generic map (
      MEM_ADR_WIDTH => MEM_ADR_WIDTH,
      MEM_FILE => IMEM_FILE,
      EXT_PORT => JTAG_LOADER
      )
    port map (
      clk   => clk,
      res_n => rst_n,

      ext_clk    => jtag_tck,
      ext_adr    => j_adr(MEM_ADR_WIDTH-1 downto 0),
      ext_wr     => j_wr_i,
      ext_wrdata => j_wrdata,
      ext_rddata => j_q_i,

      mem_out => mem_i_out_del,
      mem_in => mem_i_in_del
      );

  dmem_inst : entity work.ram
    generic map (
      MEM_ADR_WIDTH => MEM_ADR_WIDTH,
      MEM_FILE => DMEM_FILE,
      EXT_PORT => JTAG_LOADER
      )
    port map (
      clk   => clk,
      res_n => rst_n,

      ext_clk    => jtag_tck,
      ext_adr    => j_adr(MEM_ADR_WIDTH-1 downto 0),
      ext_wr     => j_wr_d,
      ext_wrdata => j_wrdata,
      ext_rddata => j_q_d,

      mem_out => ocram_out_del,
      mem_in => ocram_in_del
      );

  counter_inst : entity work.counter
    generic map (
      CLK_FREQ => CLK_FREQ,
      TICK_CYCLES => TICK_CYCLES
      )
    port map (
      clk => clk,
      res_n => rst_n,
      counter_out => counter_out,
      counter_in => counter_in,
      irq => tim_irq
      );

  irqctl_inst : entity work.irqctl
    port map (
      clk        => clk,
      res_n      => rst_n,
      irqctl_out => irqctl_out,
      irqctl_in  => irqctl_in,
      line       => ext_line,
      inp        => inputs,
      irq        => ext_irq
      );

  oled_inst : entity work.oled
    generic map (
      MS_CYCLES       => oled_ms_cycles_f,
      SPI_HALF_PERIOD => OLED_SPI_HALF_PERIOD
      )
    port map (
      clk        => clk,
      por_n      => por_n,
      res_n      => rst_n,
      oled_out   => oled_out,
      oled_in    => oled_in,
      cs_n       => oled_cs_n,
      sdin       => oled_sdin,
      sclk       => oled_sclk,
      dc         => oled_dc,
      disp_res_n => oled_res_n,
      vccen      => oled_vccen,
      pmoden     => oled_pmoden
      );

  iomux : process (all)
  begin  -- process mux

    mux <= MUX_OCRAM;

    case mem_d_out.address(ADDR_WIDTH-1 downto ADDR_WIDTH-2) is
      when "00" => mux <= MUX_OCRAM;
      when "01" =>
        if mem_d_out.address(ADDR_WIDTH-3 downto 3) = (ADDR_WIDTH-3 downto 3 => '0') then
          mux <= MUX_IRQCTL;
        else
          mux <= MUX_OLED;
        end if;
      when "10" => mux <= MUX_COUNT;
      when "11" => mux <= MUX_UART;
      when others => null;
    end case;

    case mux is
      when MUX_OCRAM => mem_d_in <= ocram_in;
      when MUX_UART  => mem_d_in <= uart_in;
      when MUX_COUNT => mem_d_in <= counter_in;
      when MUX_IRQCTL => mem_d_in <= irqctl_in;
      when MUX_OLED  => mem_d_in <= oled_in;
      when others    => mem_d_in <= MEM_IN_NOP;
    end case;

    ocram_out <= mem_d_out;
    if mux /= MUX_OCRAM then
      ocram_out.rd <= '0';
      ocram_out.wr <= '0';
    end if;

    uart_out <= mem_d_out;
    if mux /= MUX_UART then
      uart_out.rd <= '0';
      uart_out.wr <= '0';
    end if;

    counter_out <= mem_d_out;
    if mux /= MUX_COUNT then
      counter_out.rd <= '0';
      counter_out.wr <= '0';
    end if;

    irqctl_out <= mem_d_out;
    if mux /= MUX_IRQCTL then
      irqctl_out.rd <= '0';
      irqctl_out.wr <= '0';
    end if;

    oled_out <= mem_d_out;
    if mux /= MUX_OLED then
      oled_out.rd <= '0';
      oled_out.wr <= '0';
    end if;

  end process;

end architecture;
