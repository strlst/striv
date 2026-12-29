-- striv: framebuffer and controller for a Digilent PmodOLEDrgb (SSD1331, 96x64 pixels).
-- Pinout, timing and sources: docs/notes/game-demo.md.
--
-- CPU data address: word address bits [13:12] = 01. Registers (byte address):
--   0xFFFF4020  control. bit 0: display on (a level); bit 1: write 1 to send a frame.
--               Reads give bit 0.
--   0xFFFF4024  status, read-only. bit 0: the display is on; bit 1: busy
--   0xFFFF6000  framebuffer, write-only: 6144 bytes, one per pixel (RRRGGGBB) at offset y * 64 + x
--               (x = 0 to 63 from the left, y = 0 to 95 from the top, on the turned board)
--
-- Use: draw while busy is 0, then write 3 to the control register. Setting
-- bit 0 for the first time runs the power-on sequence, which sends the
-- framebuffer before the panel lights up (about 0.25 s). busy is 1 while a frame
-- waits or is being sent (7.9 ms) and during the power sequences.
--
-- The panel must be powered up and down in a fixed order. A step table
-- (STEPS) does this in hardware, and only por_n resets it. A program reset
-- (res_n) just clears "display on"; the table then powers the panel down in
-- order (about 0.4 s), and a new "display on" waits until that is done.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;

entity oled is
  generic (
    MS_CYCLES       : positive := 75000;  -- cycles per millisecond
    SPI_HALF_PERIOD : positive := 6       -- see oled_spi
  );
  port (
    clk   : in std_logic;
    por_n : in std_logic;  -- power-on reset: the power sequence
    res_n : in std_logic;  -- program reset: the CPU's registers

    oled_out : in  mem_out_type;
    oled_in  : out mem_in_type;

    -- Pmod pins
    cs_n   : out std_logic;
    sdin   : out std_logic;
    sclk   : out std_logic;
    dc     : out std_logic;
    disp_res_n : out std_logic;
    vccen  : out std_logic;  -- 14 V panel supply
    pmoden : out std_logic   -- logic supply
  );
end entity;

architecture rtl of oled is
  constant COLUMNS : natural := 96;  -- of the panel, sent first
  constant ROWS    : natural := 64;

  -- The board is turned by 90 degrees: the picture's x is the panel's row, its y the panel's column.
  -- '1' reverses the direction.
  constant REVERSE_X : std_logic := '0';
  constant REVERSE_Y : std_logic := '1';

  type op_type is (OP_CMD, OP_PINS, OP_WAIT, OP_FRAME, OP_IDLE_OFF, OP_IDLE_ON);
  type step_type is record
    op  : op_type;
    arg : std_logic_vector(7 downto 0);  -- command byte, pins (PMODEN, VCCEN, RES#), or milliseconds
  end record;
  type step_array is array (natural range <>) of step_type;

  constant STEPS : step_array := (
    (OP_IDLE_OFF, x"00"),
    -- power on
    (OP_PINS, "00000101"), (OP_WAIT, x"14"),
    (OP_PINS, "00000100"), (OP_WAIT, x"01"),
    (OP_PINS, "00000101"), (OP_WAIT, x"02"),
    (OP_CMD, x"FD"), (OP_CMD, x"12"),  -- unlock
    (OP_CMD, x"AE"),                   -- display off
    (OP_CMD, x"A0"), (OP_CMD, x"32"),  -- 256 colours, remapping as in Digilent's code
    (OP_CMD, x"A1"), (OP_CMD, x"00"),  -- start line
    (OP_CMD, x"A2"), (OP_CMD, x"00"),  -- offset
    (OP_CMD, x"A4"),                   -- normal display
    (OP_CMD, x"A8"), (OP_CMD, x"3F"),  -- multiplex 64
    (OP_CMD, x"AD"), (OP_CMD, x"8E"),  -- external VCC
    (OP_CMD, x"B0"), (OP_CMD, x"0B"),  -- no power save
    (OP_CMD, x"B1"), (OP_CMD, x"31"),  -- phase lengths
    (OP_CMD, x"B3"), (OP_CMD, x"F0"),  -- clock
    (OP_CMD, x"8A"), (OP_CMD, x"64"),  -- second precharge, colours A, B, C
    (OP_CMD, x"8B"), (OP_CMD, x"78"),
    (OP_CMD, x"8C"), (OP_CMD, x"64"),
    (OP_CMD, x"BB"), (OP_CMD, x"3A"),  -- precharge voltage
    (OP_CMD, x"BE"), (OP_CMD, x"3E"),  -- VCOMH
    (OP_CMD, x"87"), (OP_CMD, x"06"),  -- master current; do not raise this or the contrasts
    (OP_CMD, x"81"), (OP_CMD, x"91"),  -- contrast, colours A, B, C
    (OP_CMD, x"82"), (OP_CMD, x"50"),
    (OP_CMD, x"83"), (OP_CMD, x"7D"),
    (OP_CMD, x"2E"),                   -- no scrolling
    (OP_CMD, x"15"), (OP_CMD, x"00"), (OP_CMD, x"5F"),  -- all columns
    (OP_CMD, x"75"), (OP_CMD, x"00"), (OP_CMD, x"3F"),  -- all rows
    (OP_FRAME, x"00"),
    (OP_PINS, "00000111"), (OP_WAIT, x"64"),
    (OP_CMD, x"AF"), (OP_WAIT, x"64"),  -- display on
    (OP_IDLE_ON, x"00"),
    -- power off
    (OP_CMD, x"AE"),
    (OP_PINS, "00000101"), (OP_WAIT, x"C8"), (OP_WAIT, x"C8"),
    (OP_PINS, "00000001")
    );

  pure function find_step(op : op_type) return natural is
  begin
    for i in STEPS'range loop
      if STEPS(i).op = op then
        return i;
      end if;
    end loop;
    return 0;
  end function;
  constant STEP_ON  : natural := find_step(OP_IDLE_ON);
  constant STEP_OFF : natural := STEP_ON + 1;  -- start of the power-off sequence

  signal pc : natural range STEPS'range := 0;
  signal step : step_type;
  signal off_seq : std_logic;  -- in the power-off sequence
  signal off_req : std_logic := '0';  -- "display on" was cleared since the last power-on, however briefly
  signal pins : std_logic_vector(2 downto 0) := "001";

  -- register interface
  signal on_req, frame_req : std_logic := '0';
  signal busy, is_on : std_logic;
  signal fb_sel, reg_wr : std_logic;

  -- milliseconds
  signal ms_cnt : natural range 0 to MS_CYCLES - 1 := 0;
  signal wait_cnt : unsigned(7 downto 0) := (others => '0');
  signal wait_done : std_logic;

  -- frame
  signal frame_start, frame_active, frame_done : std_logic := '0';
  signal pixel_valid : std_logic_vector(1 downto 0) := "00";
  signal col : natural range 0 to COLUMNS - 1 := 0;
  signal row : natural range 0 to ROWS - 1 := 0;
  signal pix_x : std_logic_vector(5 downto 0);
  signal pix_y : std_logic_vector(6 downto 0);

  -- framebuffer, with a registered write port
  constant FB_ADR_WIDTH : natural := 11;
  type fb_type is array (0 to 2**FB_ADR_WIDTH - 1) of mem_data_type;
  signal fb_we : mem_byteena_type := (others => '0');
  signal fb_wadr : std_logic_vector(FB_ADR_WIDTH-1 downto 0) := (others => '0');
  signal fb_wdata : mem_data_type := (others => '0');
  signal fb_radr : std_logic_vector(FB_ADR_WIDTH-1 downto 0);
  signal fb_rdata : mem_data_type := (others => '0');
  signal pixel : std_logic_vector(7 downto 0);

  signal spi_valid, spi_ready, spi_idle, spi_is_data : std_logic;
  signal spi_data : std_logic_vector(7 downto 0);
begin

  ---- CPU side ----

  fb_sel <= oled_out.address(FB_ADR_WIDTH);
  reg_wr <= oled_out.wr and not fb_sel and oled_out.byteena(BYTEEN_WIDTH-1)
    when oled_out.address(2 downto 0) = "000" else '0';

  regs_p : process(clk, res_n)
  begin
    if res_n = '0' then
      on_req <= '0';
      frame_req <= '0';
    elsif rising_edge(clk) then
      if frame_start = '1' or on_req = '0' then
        frame_req <= '0';
      end if;
      -- byte 0 is in the bits 31 to 24 of the bus
      if reg_wr = '1' then
        on_req <= oled_out.wrdata(24);
        if oled_out.wrdata(25) = '1' and oled_out.wrdata(24) = '1' then
          frame_req <= '1';
        end if;
      end if;
    end if;
  end process;

  is_on <= '1' when step.op = OP_IDLE_ON else '0';
  busy  <= '0' when (step.op = OP_IDLE_OFF and on_req = '0')
    or (step.op = OP_IDLE_ON and on_req = '1' and off_req = '0' and frame_req = '0' and frame_active = '0') else '1';

  read_p : process(all)
  begin
    oled_in <= MEM_IN_NOP;
    if fb_sel = '0' then
      case oled_out.address(2 downto 0) is
        when "000" => oled_in.rddata(24) <= on_req;
        when "001" => oled_in.rddata(25 downto 24) <= busy & is_on;
        when others => null;
      end case;
    end if;
  end process;

  fb_write_p : process(clk)
  begin
    if rising_edge(clk) then
      fb_we <= (others => '0');
      if oled_out.wr = '1' and fb_sel = '1' then
        fb_we <= oled_out.byteena;
      end if;
      fb_wadr <= oled_out.address(FB_ADR_WIDTH-1 downto 0);
      fb_wdata <= oled_out.wrdata;
    end if;
  end process;

  -- block RAM. A variable, because GHDL is much slower with a signal of this size
  fb_p : process(clk)
    variable fb : fb_type := (others => (others => '0'));
  begin
    if rising_edge(clk) then
      fb_rdata <= fb(to_integer(unsigned(fb_radr)));
      for b in 0 to BYTEEN_WIDTH-1 loop
        if fb_we(b) = '1' then
          fb(to_integer(unsigned(fb_wadr)))((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH)
            := fb_wdata((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH);
        end if;
      end loop;
    end if;
  end process;

  ---- power and command sequence ----

  step <= STEPS(pc);
  off_seq <= '1' when pc >= STEP_OFF else '0';
  wait_done <= '1' when ms_cnt = MS_CYCLES - 1 and wait_cnt = unsigned(step.arg) - 1 else '0';

  frame_start <= '1' when frame_active = '0' and frame_done = '0' and spi_idle = '1'
    and (step.op = OP_FRAME or (step.op = OP_IDLE_ON and off_req = '0' and frame_req = '1')) else '0';

  sequence_p : process(clk, por_n)
    variable next_pc : natural range STEPS'range;
  begin
    if por_n = '0' then
      pc <= 0;
      pins <= "001";
      off_req <= '0';
      ms_cnt <= 0;
      wait_cnt <= (others => '0');
    elsif rising_edge(clk) then
      ms_cnt <= 0;
      wait_cnt <= (others => '0');
      next_pc := 0 when pc = STEPS'high else pc + 1;

      if off_seq = '1' or step.op = OP_IDLE_OFF then
        off_req <= '0';
      elsif on_req = '0' then
        off_req <= '1';
      end if;

      case step.op is
        when OP_CMD =>
          if spi_ready = '1' then
            pc <= next_pc;
          end if;

          -- pins and waits only after the last command is out completely
        when OP_PINS =>
          if spi_idle = '1' then
            pins <= step.arg(2 downto 0);
            pc <= next_pc;
          end if;

        when OP_WAIT =>
          if off_req = '1' and off_seq = '0' then
            pc <= STEP_OFF;
          elsif wait_done = '1' then
            pc <= next_pc;
          elsif spi_idle = '1' then
            if ms_cnt = MS_CYCLES - 1 then
              wait_cnt <= wait_cnt + 1;
            else
              ms_cnt <= ms_cnt + 1;
              wait_cnt <= wait_cnt;
            end if;
          end if;

        when OP_FRAME =>
          if frame_done = '1' then
            pc <= next_pc;
          end if;

        when OP_IDLE_ON =>
          if off_req = '1' and frame_active = '0' then
            pc <= STEP_OFF;
          end if;

        when OP_IDLE_OFF =>
          if on_req = '1' then
            pc <= next_pc;
          end if;
      end case;
    end if;
  end process;

  pmoden     <= pins(2);
  vccen      <= pins(1);
  disp_res_n <= pins(0);

  ---- frame: columns first, then rows ----

  pix_x <= std_logic_vector(to_unsigned(ROWS - 1 - row, 6)) when REVERSE_X = '1' else std_logic_vector(to_unsigned(row, 6));
  pix_y <= std_logic_vector(to_unsigned(COLUMNS - 1 - col, 7)) when REVERSE_Y = '1' else std_logic_vector(to_unsigned(col, 7));
  fb_radr <= pix_y & pix_x(5 downto 2);

  with pix_x(1 downto 0) select pixel <=
    fb_rdata(31 downto 24) when "00",
    fb_rdata(23 downto 16) when "01",
    fb_rdata(15 downto 8)  when "10",
    fb_rdata(7 downto 0)   when others;

  frame_p : process(clk, por_n)
  begin
    if por_n = '0' then
      frame_active <= '0';
      frame_done <= '0';
      pixel_valid <= "00";
      col <= 0;
      row <= 0;
    elsif rising_edge(clk) then
      frame_done <= '0';
      -- the pixel is there one cycle after col and row
      pixel_valid <= pixel_valid(0) & '1';
      if frame_active = '0' then
        pixel_valid <= "00";
        frame_active <= frame_start;
      elsif pixel_valid(1) = '1' and spi_ready = '1' then
        pixel_valid <= "00";
        if col /= COLUMNS - 1 then
          col <= col + 1;
        else
          col <= 0;
          if row /= ROWS - 1 then
            row <= row + 1;
          else
            row <= 0;
            frame_active <= '0';
            frame_done <= '1';
          end if;
        end if;
      end if;
    end if;
  end process;

  ---- SPI ----

  spi_valid   <= '1' when (frame_active = '1' and pixel_valid(1) = '1') or step.op = OP_CMD else '0';
  spi_is_data <= frame_active;
  spi_data    <= pixel when frame_active = '1' else step.arg;

  spi_inst : entity work.oled_spi
    generic map (
      HALF_PERIOD => SPI_HALF_PERIOD
      )
    port map (
      clk     => clk,
      res_n   => por_n,
      valid   => spi_valid,
      ready   => spi_ready,
      data    => spi_data,
      is_data => spi_is_data,
      idle    => spi_idle,
      cs_n    => cs_n,
      sclk    => sclk,
      sdin    => sdin,
      dc      => dc
      );

end architecture;
