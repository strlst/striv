-- striv: core + devices testbench (port of miriv/sim/tb/tb.vhd).
--
-- Same configuration as the miriv ModelSim flow: 10 ns clock, sim UART
-- (writes output.txt), timer ticks every TICK_CYCLES cycles, no memory delay.
-- Additions:
--   * stops after MAX_CYCLES, or once no UART write has happened for
--     IDLE_CYCLES cycles after the first one (0 disables this)
--   * reports the cycle of the last UART data write, as a timing baseline
--   * LOAD_VIA_JTAG: the memories start empty and the program is loaded through
--     the JTAG loader, with the sequence of fpga/basys3/load.tcl (hold, [zero
--     DMEM], DMEM, IMEM, read back, run). Cycles are counted from the release
--     of the core's reset, so the statistics equal those of the preloaded run.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use std.textio.all;

use work.mem_pkg.all;
use work.jtag_bfm_pkg.all;

entity tb_cpu is
  generic (
    IMEM        : string  := "imem.mif";
    DMEM        : string  := "dmem.mif";
    MAX_CYCLES  : natural := 100000;
    IDLE_CYCLES : natural := 0;
    TICK_CYCLES : natural := 3;
    EXT_IRQ_AT  : natural := 0;    -- >0: pulse the external interrupt line for one cycle at this cycle
    INPUT_SCRIPT : string := "";   -- levels of the buttons and switches (irqctl): "cycle:hex,cycle:hex,...", in order
    -- true: synthesizable UART (as on hardware) + bit-level RX decoder writing output.txt;
    -- false: miriv's sim UART (file writer, never busy). Cycle counts differ between the two.
    REAL_UART   : boolean := false;
    -- display: PmodOLEDrgb model with a short "millisecond" and a fast SPI clock (its timing is checked in sim/unit/oled)
    OLED_MS_CYCLES : positive := 20;
    OLED_IMAGES    : string := "";     -- write every frame to <this><n>.ppm
    LOAD_VIA_JTAG : boolean := false;
    JTAG_ZERO     : boolean := false   -- also clear all of DMEM first (it starts cleared in sim)
  );
end entity;

architecture bench of tb_cpu is

  constant CLK_PERIOD : time := 10 ns;

  signal clk   : std_logic := '0';
  signal res_n : std_logic := '0';
  signal core_res_n : std_logic;
  signal done  : boolean := false;

  signal tim_irq, ext_irq : std_logic := '0';
  signal ext_line : std_logic := '0';
  signal oled_cs_n, oled_sdin, oled_sclk, oled_dc, oled_res_n, oled_vccen, oled_pmoden : std_logic;
  signal inputs : std_logic_vector(5 downto 0) := (others => '0');

  signal mem_i_in,  mem_d_in  : mem_in_type;
  signal mem_i_out, mem_d_out : mem_out_type;

  signal cycle : natural := 0;
  signal load_cycles : natural := 0;
  signal tx    : std_logic;

  constant CLK_FREQ : natural := 75000000;  -- devices view (sets UART divisor)
  constant BAUD     : natural := 115200;
  constant BIT_TIME : time    := (CLK_FREQ / BAUD) * CLK_PERIOD;

  function sel_file(preload : boolean; name : string) return string is
  begin
    if preload then return name; else return ""; end if;
  end function;

  signal jtag : jtag_bfm_type := JTAG_BFM_IDLE;
  signal jtag_tdo_adr, jtag_tdo_dta : std_logic;

begin

  dut : entity work.core
    port map (
      clk     => clk,
      res_n   => core_res_n,
      ext_irq => ext_irq,
      tim_irq => tim_irq,

      mem_i_out => mem_i_out,
      mem_i_in  => mem_i_in,

      mem_d_out => mem_d_out,
      mem_d_in  => mem_d_in
      );

  devices_inst : entity work.devices
    generic map (
      IMEM_FILE   => sel_file(not LOAD_VIA_JTAG, IMEM),
      DMEM_FILE   => sel_file(not LOAD_VIA_JTAG, DMEM),
      IMEM_DELAY  => 0,
      DMEM_DELAY  => 0,
      BAUD        => BAUD,
      CLK_FREQ    => CLK_FREQ,
      TICK_CYCLES => TICK_CYCLES,
      OLED_MS_CYCLES       => OLED_MS_CYCLES,
      OLED_SPI_HALF_PERIOD => 1,
      UART_SIM    => not REAL_UART,
      JTAG_LOADER => LOAD_VIA_JTAG
      )
    port map (
      clk     => clk,
      res_n   => res_n,
      sys_res_n => core_res_n,

      jtag_tck     => jtag.tck,
      jtag_tdi     => jtag.tdi,
      jtag_capture => jtag.capture,
      jtag_shift   => jtag.shift,
      jtag_update  => jtag.update,
      jtag_sel_adr => jtag.sel_adr,
      jtag_sel_wr  => jtag.sel_wr,
      jtag_sel_rd  => jtag.sel_rd,
      jtag_tdo_adr => jtag_tdo_adr,
      jtag_tdo_dta => jtag_tdo_dta,

      tim_irq => tim_irq,
      ext_line => ext_line,
      ext_irq  => ext_irq,
      inputs   => inputs,
      oled_cs_n   => oled_cs_n,
      oled_sdin   => oled_sdin,
      oled_sclk   => oled_sclk,
      oled_dc     => oled_dc,
      oled_res_n  => oled_res_n,
      oled_vccen  => oled_vccen,
      oled_pmoden => oled_pmoden,
      rx      => '1',
      tx      => tx,

      mem_i_out => mem_i_out,
      mem_i_in  => mem_i_in,

      mem_d_out => mem_d_out,
      mem_d_in  => mem_d_in
      );

  oled_model : entity work.ssd1331
    generic map (
      MS_TIME      => OLED_MS_CYCLES * CLK_PERIOD,
      CHECK_TIMING => false,
      IMAGE_PREFIX => OLED_IMAGES
      )
    port map (
      cs_n   => oled_cs_n,
      sdin   => oled_sdin,
      sclk   => oled_sclk,
      dc     => oled_dc,
      res_n  => oled_res_n,
      vccen  => oled_vccen,
      pmoden => oled_pmoden,
      ram    => open,
      frames => open,
      lit    => open
      );

  generate_clk : process
  begin
    while not done loop
      clk <= '0';
      wait for CLK_PERIOD/2;
      clk <= '1';
      wait for CLK_PERIOD/2;
    end loop;
    wait;
  end process;

  generate_reset : process
  begin
    res_n <= '0';
    wait for CLK_PERIOD;
    res_n <= '1';
    wait;
  end process;

  gen_load : if LOAD_VIA_JTAG generate
    load : process
      constant CHUNK : natural := 256;
      variable img, rb : jtag_word_array(0 to 4095);
      variable n : natural;

      procedure download(base : std_logic_vector(13 downto 0); count : natural) is
        variable i, c : natural := 0;
      begin
        jtag_set_adr(jtag, jtag_tdo_adr, base);
        while i < count loop
          c := minimum(CHUNK, count - i);
          jtag_write(jtag, jtag_tdo_dta, img(i to i + c - 1));
          i := i + c;
        end loop;
      end procedure;

      procedure verify(base : std_logic_vector(13 downto 0); count : natural; what : string) is
        variable i, c : natural := 0;
      begin
        jtag_set_adr(jtag, jtag_tdo_adr, base);
        while i < count loop
          c := minimum(CHUNK, count - i);
          jtag_read(jtag, jtag_tdo_dta, rb(i to i + c - 1));
          i := i + c;
        end loop;
        for k in 0 to count - 1 loop
          assert rb(k) = img(k)
            report "jtag load: " & what & " read-back mismatch at word " & integer'image(k)
            severity failure;
        end loop;
      end procedure;

      procedure load_file(name : string; base : std_logic_vector(13 downto 0); what : string) is
        file f : text open read_mode is name;
        variable l : line;
      begin
        n := 0;
        while not endfile(f) loop
          assert n < 4096 report "jtag load: " & what & " is larger than 4096 words" severity failure;
          readline(f, l);
          hread(l, img(n));
          n := n + 1;
        end loop;
        download(base, n);
        verify(base, n, what);
      end procedure;
    begin
      wait until res_n = '1';
      wait for 3 * CLK_PERIOD;
      jtag_write_ctrl(jtag, jtag_tdo_adr, jtag_tdo_dta, x"00000000");
      if JTAG_ZERO then
        img := (others => (others => '0'));
        download(JTAG_ADR_DMEM, 4096);
      end if;
      load_file(DMEM, JTAG_ADR_DMEM, "dmem");
      load_file(IMEM, JTAG_ADR_IMEM, "imem");
      jtag_write_ctrl(jtag, jtag_tdo_adr, jtag_tdo_dta, x"00000001");
      report "striv-sim: program loaded over JTAG at cycle " & integer'image(load_cycles);
      wait;
    end process;
  end generate;

  -- bit-level 8N1 receiver for the synthesizable UART (same file format as serial_port_sim)
  gen_rx : if REAL_UART generate
    uart_rx : process
      file file_out : text open write_mode is "output.txt";
      variable l : line;
      variable b : std_logic_vector(7 downto 0);
    begin
      wait until core_res_n = '1';
      loop
        wait until tx = '0';            -- start bit
        wait for BIT_TIME / 2;
        assert tx = '0' report "uart_rx: glitch on start bit" severity warning;
        for i in 0 to 7 loop
          wait for BIT_TIME;
          b(i) := tx;
        end loop;
        wait for BIT_TIME;
        assert tx = '1' report "uart_rx: framing error" severity error;
        if to_integer(unsigned(b)) = 10 then
          writeline(file_out, l);
          flush(file_out);
        else
          write(l, character'val(to_integer(unsigned(b))));
        end if;
      end loop;
    end process;
  end generate;

  ext_line <= '1' when EXT_IRQ_AT > 0 and cycle = EXT_IRQ_AT else '0';

  gen_inputs : if INPUT_SCRIPT /= "" generate
    input_script_p : process
      variable l : line;
      variable at : natural;
      variable c : character;
      variable v : std_logic_vector(7 downto 0);
    begin
      write(l, INPUT_SCRIPT);
      while l'length > 0 loop
        read(l, at);
        read(l, c);
        assert c = ':' report "INPUT_SCRIPT: expected ':'" severity failure;
        hread(l, v);
        if l'length > 0 then
          read(l, c);
          assert c = ',' report "INPUT_SCRIPT: expected ','" severity failure;
        end if;
        while cycle < at loop
          wait until rising_edge(clk);
        end loop;
        inputs <= v(inputs'range);
      end loop;
      wait;
    end process;
  end generate;

  monitor : process(clk)
    variable last_uart : natural := 0;
    variable n_uart    : natural := 0;
  begin
    if rising_edge(clk) then
      if LOAD_VIA_JTAG and core_res_n = '0' then
        -- as in the preloaded run, where the first edge out of reset sees cycle = 1
        load_cycles <= load_cycles + 1;
        cycle <= 1;
      else
        cycle <= cycle + 1;
      end if;
      -- UART data register: word address 0x3FFF (byte address -4)
      if core_res_n = '1' and mem_d_out.wr = '1'
        and mem_d_out.address(ADDR_WIDTH-1 downto ADDR_WIDTH-2) = "11"
        and mem_d_out.address(0) = '1' then
        last_uart := cycle;
        n_uart := n_uart + 1;
      end if;
      if cycle >= MAX_CYCLES
        or (IDLE_CYCLES > 0 and n_uart > 0 and cycle - last_uart >= IDLE_CYCLES) then
        report "striv-sim: cycles=" & integer'image(cycle)
          & " uart_bytes=" & integer'image(n_uart)
          & " last_uart_cycle=" & integer'image(last_uart);
        done <= true;
        finish;
      end if;
    end if;
  end process;

end architecture;
