-- striv: unit bench for the display controller (rtl/soc/oled.vhd, oled_spi.vhd). Not a miriv bench.
--
-- Everything on the Pmod pins is checked by the model sim/tb/ssd1331.vhd, which ends the run on a
-- violation. PART selects what is run (sim/unit/run.sh runs them in parallel):
--   0  SPI clock as on the board, with all timing checks: power on, one picture, power off
--   1  the others have a fast SPI clock. Framebuffer writes of every size, frame requests
--   2  program resets inside a frame, before and after the first frame of the power-on sequence
--   3  program resets at many points of the power-on sequence before the first frame
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.ssd1331_pkg.all;

entity tb is
  generic (
    PART : natural range 0 to 3 := 0
  );
end entity;

architecture bench of tb is
  constant CLK_PERIOD : time := 13.334 ns;  -- 75 MHz
  constant MS_CYCLES : positive := 20;

  signal clk  : std_logic := '0';
  signal done : boolean := false;

  pure function half_period return positive is
  begin
    if PART = 0 then
      return 6;
    end if;
    return 1;
  end function;

  signal por_n, res_n : std_logic := '0';
  signal bus_o : mem_out_type := MEM_OUT_NOP;
  signal bus_i : mem_in_type;
  signal cs_n, sdin, sclk, dc, disp_res_n, vccen, pmoden : std_logic;
  signal ram    : panel_ram_type;
  signal frames : natural;
  signal lit    : boolean;
begin

  clk <= not clk after CLK_PERIOD / 2 when not done else '0';

  dut : entity work.oled
    generic map (
      MS_CYCLES       => MS_CYCLES,
      SPI_HALF_PERIOD => half_period
      )
    port map (
      clk => clk, por_n => por_n, res_n => res_n,
      oled_out => bus_o, oled_in => bus_i,
      cs_n => cs_n, sdin => sdin, sclk => sclk, dc => dc,
      disp_res_n => disp_res_n, vccen => vccen, pmoden => pmoden
      );

  model : entity work.ssd1331
    generic map (
      MS_TIME      => MS_CYCLES * CLK_PERIOD,
      CHECK_TIMING => PART = 0
      )
    port map (
      cs_n => cs_n, sdin => sdin, sclk => sclk, dc => dc,
      res_n => disp_res_n, vccen => vccen, pmoden => pmoden,
      ram => ram, frames => frames, lit => lit
      );

  stimulus : process
    type picture_type is array (0 to 6143) of pixel_type;
    variable pic : picture_type := (others => x"00");
    variable n, t : natural;
    variable d : mem_data_type;

    procedure cycles(n : natural) is
    begin
      for i in 1 to n loop
        wait until falling_edge(clk);
      end loop;
    end procedure;

    procedure check(ok : boolean; msg : string) is
    begin
      assert ok report "FAILED: part " & integer'image(PART) & ": " & msg severity error;
    end procedure;

    -- byte address inside the region 0xFFFF4000; data with the byte of the lowest address on the left
    procedure write(adr : natural; data : mem_data_type; be : mem_byteena_type := "1111") is
    begin
      bus_o.address <= std_logic_vector(to_unsigned(16#1000# + adr / 4, ADDR_WIDTH));
      bus_o.wrdata <= data;
      bus_o.byteena <= be;
      bus_o.wr <= '1';
      cycles(1);
      bus_o <= MEM_OUT_NOP;
    end procedure;

    procedure control(value : natural) is
    begin
      write(16#20#, std_logic_vector(to_unsigned(value, 8)) & x"000000");
    end procedure;

    procedure read(adr : natural; data : out mem_data_type) is
    begin
      bus_o <= MEM_OUT_NOP;
      bus_o.address <= std_logic_vector(to_unsigned(16#1000# + adr / 4, ADDR_WIDTH));
      wait for 1 ns;
      data := bus_i.rddata;
      bus_o <= MEM_OUT_NOP;
    end procedure;

    procedure status(expected : std_logic_vector(1 downto 0); msg : string) is
      variable d : mem_data_type;
    begin
      read(16#24#, d);
      check(d = "000000" & expected & x"000000", msg & ": status " & to_hstring(d));
    end procedure;

    procedure wait_ready(msg : string) is
      variable d : mem_data_type;
      variable n : natural := 0;
    begin
      loop
        read(16#24#, d);
        exit when d(25) = '0';
        cycles(1);
        n := n + 1;
        if n = 1000000 then
          check(false, msg & ": busy for ever");
          exit;
        end if;
      end loop;
    end procedure;

    -- pseudo-random picture, different for every seed, written in words, half words or bytes
    procedure draw(seed : natural) is
      variable v : unsigned(15 downto 0) := to_unsigned(16#ACE1# + seed, 16);
      variable w : mem_data_type;
      variable a : natural := 0;
      variable size : natural;
    begin
      for i in pic'range loop
        v := v(14 downto 0) & (v(15) xor v(13) xor v(12) xor v(10));
        pic(i) := std_logic_vector(v(9 downto 2));
      end loop;
      while a < 6144 loop
        for b in 0 to 3 loop
          w(31 - 8*b downto 24 - 8*b) := pic((a / 4) * 4 + b);
        end loop;
        size := (a / 4 + seed) mod 3;
        if size = 0 then
          write(16#2000# + a, w);
          a := a + 4;
        elsif size = 1 then
          -- the bytes that are not enabled carry garbage
          write(16#2000# + a, w(31 downto 16) & x"5AA5", "1100");
          write(16#2000# + a, x"A55A" & w(15 downto 0), "0011");
          a := a + 4;
        else
          for b in 0 to 3 loop
            write(16#2000# + a, w(31 - 8*b downto 24 - 8*b) & w(31 - 8*b downto 24 - 8*b)
              & w(31 - 8*b downto 24 - 8*b) & w(31 - 8*b downto 24 - 8*b),
              std_logic_vector(shift_right(unsigned'("1000"), b)));
          end loop;
          a := a + 4;
        end if;
      end loop;
    end procedure;

    -- x to the right, y down on the turned board: x = panel row, y = 95 - panel column
    procedure compare(msg : string) is
      variable bad : natural := 0;
    begin
      for y in 0 to 95 loop
        for x in 0 to 63 loop
          if ram(x, 95 - y) /= pic(y * 64 + x) then
            bad := bad + 1;
          end if;
        end loop;
      end loop;
      check(bad = 0, msg & ": " & integer'image(bad) & " wrong pixels");
    end procedure;

    procedure program_reset is
    begin
      res_n <= '0';
      cycles(3);
      res_n <= '1';
      cycles(1);
    end procedure;

    procedure check_off(msg : string) is
    begin
      check(pmoden = '0' and vccen = '0' and disp_res_n = '1' and cs_n = '1' and sclk = '1' and not lit, msg & ": pins when off");
    end procedure;
  begin
    cycles(1);
    check_off("during reset");
    por_n <= '1';
    res_n <= '1';
    cycles(100);
    check_off("after reset");
    status("00", "after reset");

    -- a frame request without "display on" does nothing
    control(2);
    cycles(20);
    status("00", "frame request while off");
    check_off("frame request while off");

    -- power on with a picture
    draw(1);
    control(1);
    status("10", "powering up");
    wait_ready("power on");
    status("01", "on");
    check(lit and frames = 1, "on after one frame");
    compare("first picture");
    read(16#20#, d);
    check(d = x"01000000", "control reads back");
    read(16#2000#, d);
    check(d = x"00000000", "framebuffer reads 0");

    if PART = 1 then
      -- a new picture appears only on request; the other registers do not matter
      draw(2);
      write(16#24#, x"FFFFFFFF");
      write(16#28#, x"00000000");
      write(16#20#, x"00000000", "0111");
      cycles(500);
      check(frames = 1 and lit, "nothing sent without a request");
      control(3);
      status("11", "frame requested");
      wait_ready("second frame");
      cycles(40);
      check(frames = 2, "one frame per request");
      compare("second picture");

      -- requests during a frame are served after it, by one more frame
      control(3);
      cycles(1000);
      control(3);
      cycles(1000);
      control(3);
      wait_ready("two frames");
      cycles(40);
      check(frames = 4, "requests during a frame give one more frame, frames " & integer'image(frames));

    elsif PART = 2 then
      -- inside a frame: the panel goes off in order, and the next program can start at once
      control(3);
      cycles(5000);
      program_reset;
      status("11", "the frame is finished first");
      draw(3);
      control(1);
      wait until pmoden = '0';
      n := frames;
      -- reset between VCCEN and the command AF
      wait until vccen = '1';
      check(frames = n + 1, "frame before VCCEN");
      cycles(50 * MS_CYCLES);
      program_reset;
      wait_ready("reset after VCCEN");
      check_off("reset after VCCEN");
      -- reset just after AF
      control(1);
      wait until lit;
      cycles(50 * MS_CYCLES);
      program_reset;
      wait_ready("reset after AF");
      check_off("reset after AF");
      compare("picture after restart");

    elsif PART = 3 then
      control(0);                             -- switched off by the program
      wait_ready("off");
      check_off("off");
      status("00", "off");
      -- power, reset pulse, commands: 23 ms, 45 bytes of 16 cycles
      for i in 0 to 60 loop
        t := i * 20;
        control(1);
        cycles(t);
        program_reset;
        exit when frames /= 1;
        -- the frame has started if the reset came after the commands: wait for it only once
        wait_ready("reset at " & integer'image(t));
        check_off("reset at " & integer'image(t));
        cycles(20);
        check_off("reset at " & integer'image(t));
        exit when frames /= 1;
      end loop;
      check(frames = 2, "resets reach the first frame");
    end if;

    -- clean power-off
    program_reset;
    wait_ready("off at the end");
    check_off("off at the end");
    report "oled bench done, part " & integer'image(PART);
    done <= true;
    wait;
  end process;

end architecture;
