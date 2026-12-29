-- striv: simulation model of a PmodOLEDrgb (SSD1331 controller, 96x64 pixels, write-only SPI).
--
-- Written from the datasheet facts in docs/notes/game-demo.md, not from rtl/soc/oled.vhd. It checks
--   * the SPI timing (CHECK_TIMING), and that nothing happens on the bus without logic power
--   * the order and the delays of the power-on and power-off sequence; one "millisecond" is MS_TIME
--   * the commands: known, with D/C# low, all parameters sent, the settings striv needs
-- and reports a violation with severity failure (ERROR_LEVEL). Pixel data goes into ram(row, column).
-- With IMAGE_PREFIX set, every complete frame that is shown is written to <prefix><n>.ppm as the
-- player sees it on the turned board (64 wide, 96 high: x = row, y = 95 - column).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

package ssd1331_pkg is
  subtype pixel_type is std_logic_vector(7 downto 0);
  type panel_ram_type is array (0 to 63, 0 to 95) of pixel_type;  -- row, column
end package;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

use work.ssd1331_pkg.all;

entity ssd1331 is
  generic (
    MS_TIME      : time;
    CHECK_TIMING : boolean := true;
    IMAGE_PREFIX : string := "";
    ERROR_LEVEL  : severity_level := failure
  );
  port (
    cs_n, sdin, sclk, dc, res_n, vccen, pmoden : in std_logic;

    ram    : out panel_ram_type;
    frames : out natural := 0;     -- complete frames received since the start
    lit    : out boolean := false  -- the panel shows its memory
  );
end entity;

architecture model of ssd1331 is
  signal display_on : boolean := false;  -- command AF or AE
begin

  lit <= display_on and vccen = '1' and pmoden = '1';

  ---- SPI timing ----
  timing : if CHECK_TIMING generate
    process(sclk, cs_n, sdin, dc)
      variable last_rise, last_fall, last_data, last_dc, last_cs : time := -1 us;
    begin
      if now > 0 ns then
        if rising_edge(sclk) then
          assert now - last_rise >= 150 ns report "ssd1331: SCLK period" severity ERROR_LEVEL;
          assert now - last_fall >= 75 ns report "ssd1331: SCLK low time" severity ERROR_LEVEL;
          assert now - last_data >= 40 ns report "ssd1331: data setup" severity ERROR_LEVEL;
          assert now - last_dc >= 40 ns report "ssd1331: D/C# setup" severity ERROR_LEVEL;
          assert now - last_cs >= 75 ns report "ssd1331: CS# setup" severity ERROR_LEVEL;
          last_rise := now;
        elsif falling_edge(sclk) then
          assert now - last_rise >= 75 ns report "ssd1331: SCLK high time" severity ERROR_LEVEL;
          last_fall := now;
        end if;
        if sdin'event then
          assert now - last_rise >= 40 ns report "ssd1331: data hold" severity ERROR_LEVEL;
          last_data := now;
        end if;
        if dc'event then
          assert now - last_rise >= 40 ns report "ssd1331: D/C# hold" severity ERROR_LEVEL;
          last_dc := now;
        end if;
        if cs_n'event then
          assert now - last_rise >= 60 ns report "ssd1331: CS# hold" severity ERROR_LEVEL;
          last_cs := now;
        end if;
      end if;
    end process;
  end generate;

  ---- power, commands, pixels ----
  main : process(sclk, cs_n, res_n, vccen, pmoden, dc, sdin)
    -- "long ago" for things that have not happened
    constant NEVER : time := -1 sec;
    variable t_power, t_vcc, t_vcc_off, t_res_low, t_res_high, t_on : time := NEVER;
    variable was_reset : boolean := false;       -- RES# pulse since logic power came
    variable frame_since_reset : boolean := false;

    variable bits : natural := 0;
    variable byte : std_logic_vector(7 downto 0);

    type byte_array is array (natural range <>) of std_logic_vector(7 downto 0);
    variable cmd : byte_array(0 to 7) := (others => x"00");
    variable cmd_len, cmd_need : natural := 0;
    variable remap, vcc_sel, mux : std_logic_vector(7 downto 0) := x"00";

    variable c0, c1, r0, r1, c, r : natural := 0;
    variable mem : panel_ram_type := (others => (others => x"00"));
    variable n_frames : natural := 0;

    procedure fail(msg : string) is
    begin
      report "ssd1331: " & msg severity ERROR_LEVEL;
    end procedure;

    procedure check(ok : boolean; msg : string) is
    begin
      if not ok then
        fail(msg);
      end if;
    end procedure;

    -- number of parameter bytes, 99: unknown
    pure function parameters(op : std_logic_vector(7 downto 0)) return natural is
    begin
      case op is
        when x"15" | x"75" => return 2;
        when x"A0" | x"A1" | x"A2" | x"A8" | x"AD" | x"B0" | x"B1" | x"B3" | x"BB" | x"BE" | x"FD"
          | x"81" | x"82" | x"83" | x"87" | x"8A" | x"8B" | x"8C" => return 1;
        when x"A4" | x"AE" | x"AF" | x"2E" => return 0;
        when others => return 99;
      end case;
    end function;

    procedure execute is
      variable a, b : natural;
    begin
      a := to_integer(unsigned(cmd(1)));
      b := to_integer(unsigned(cmd(2)));
      case cmd(0) is
        when x"15" =>
          check(a <= b and b <= 95, "column window");
          c0 := a; c1 := b; c := a;
        when x"75" =>
          check(a <= b and b <= 63, "row window");
          r0 := a; r1 := b; r := a;
        when x"A0" => remap := cmd(1);
        when x"A8" => mux := cmd(1);
        when x"AD" => vcc_sel := cmd(1);
        when x"FD" => check(cmd(1) = x"12", "the controller is locked");
        when x"AF" =>
          check(vccen = '1' and now - t_vcc >= 100 * MS_TIME, "display on less than 100 ms after VCCEN");
          check(vcc_sel = x"8E", "external VCC is not selected");
          check(mux = x"3F", "multiplex ratio");
          check(frame_since_reset, "display on without a picture");
          display_on <= true;
          t_on := now;
        when x"AE" => display_on <= false;
        when others => null;
      end case;
    end procedure;

    procedure write_image is
      file f : text;
      variable l : line;
      variable p : pixel_type;
    begin
      file_open(f, IMAGE_PREFIX & integer'image(n_frames) & ".ppm", write_mode);
      write(l, string'("P3 64 96 255"));
      writeline(f, l);
      for y in 0 to 95 loop
        for x in 0 to 63 loop
          p := mem(x, 95 - y);
          write(l, to_integer(unsigned(p(7 downto 5))) * 255 / 7);
          write(l, ' ');
          write(l, to_integer(unsigned(p(4 downto 2))) * 255 / 7);
          write(l, ' ');
          write(l, to_integer(unsigned(p(1 downto 0))) * 255 / 3);
          write(l, ' ');
        end loop;
        writeline(f, l);
      end loop;
      file_close(f);
    end procedure;

    procedure pixel is
    begin
      check(remap(7 downto 6) = "00" and remap(0) = '0', "pixel data: not in 256 colours, columns first");
      check(c0 = 0 and c1 = 95 and r0 = 0 and r1 = 63, "pixel data: the window is not the whole panel");
      mem(r, c) := byte;
      if c /= c1 then
        c := c + 1;
      else
        c := c0;
        if r /= r1 then
          r := r + 1;
        else
          r := r0;
          n_frames := n_frames + 1;
          frame_since_reset := true;
          frames <= n_frames;
          ram <= mem;
          if IMAGE_PREFIX /= "" then
            write_image;
          end if;
        end if;
      end if;
    end procedure;
  begin
    if now = 0 ns then
      null;
    else
      -- safe levels while there is no logic power
      if pmoden /= '1' and (sclk'event or sdin'event or dc'event) then
        fail("activity on the bus without logic power");
      end if;

      if pmoden'event then
        if pmoden = '1' then
          check(vccen = '0' and res_n = '1' and cs_n = '1', "pin levels when logic power comes");
          t_power := now;
        else
          check(vccen = '0', "logic power off before VCCEN");
          check(now - t_vcc_off >= 400 * MS_TIME, "logic power off less than 400 ms after VCCEN");
          was_reset := false;
          frame_since_reset := false;
        end if;
      end if;

      if vccen'event then
        if vccen = '1' then
          check(pmoden = '1' and was_reset, "VCCEN before logic power and reset");
          check(not display_on, "VCCEN while the display is switched on");
          t_vcc := now;
        else
          check(not display_on, "VCCEN off without the command AE");
          t_vcc_off := now;
        end if;
      end if;

      if res_n'event then
        if res_n = '0' then
          check(pmoden = '1' and now - t_power >= 20 * MS_TIME, "RES# less than 20 ms after logic power");
          check(vccen = '0', "RES# with VCCEN on");
          t_res_low := now;
        else
          check(now - t_res_low >= MS_TIME, "RES# pulse too short");
          t_res_high := now;
          was_reset := true;
          frame_since_reset := false;
          display_on <= false;
          bits := 0; cmd_len := 0; cmd_need := 0;
          remap := x"40"; vcc_sel := x"8F"; mux := x"3F";
          c0 := 0; c1 := 95; r0 := 0; r1 := 63; c := 0; r := 0;
        end if;
      end if;

      if cs_n'event and cs_n = '1' then
        check(bits = 0, "CS# high inside a byte");
      end if;

      if rising_edge(sclk) then
        check(cs_n = '0', "SCLK without CS#");
        byte := byte(6 downto 0) & sdin;
        bits := bits + 1;
        if bits = 8 then
          bits := 0;
          if not was_reset or res_n = '0' then
            -- power-off sequence during the power-on sequence: only AE makes sense
            check(byte = x"AE" and dc = '0', "byte to a controller that was not reset");
          elsif now - t_res_high < 2 * MS_TIME and byte /= x"AE" then
            fail("command less than 2 ms after RES#");
          elsif dc = '1' then
            check(cmd_len = 0, "pixel data inside a command");
            pixel;
          else
            if cmd_len = 0 then
              cmd_need := parameters(byte);
              check(cmd_need /= 99, "unknown command " & to_hstring(byte));
            end if;
            cmd(cmd_len) := byte;
            if cmd_len = cmd_need then
              execute;
              cmd_len := 0;
            else
              cmd_len := cmd_len + 1;
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;

end architecture;
