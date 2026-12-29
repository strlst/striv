-- striv: SPI byte transmitter for the SSD1331 display controller (mode 3, MSB first, write only).
--
-- A byte is taken over in every cycle with valid and ready high. While bytes
-- keep coming they are sent without a gap and CS# stays low; otherwise CS# goes
-- high after the last one. SCLK has a period of 2 * HALF_PERIOD cycles; every
-- setup and hold time is HALF_PERIOD cycles. The SSD1331 needs a period of
-- 150 ns and at most 75 ns for the others: HALF_PERIOD = 6 at 75 MHz (80 ns).
library ieee;
use ieee.std_logic_1164.all;

entity oled_spi is
  generic (
    HALF_PERIOD : positive := 6
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    valid : in  std_logic;
    ready : out std_logic;
    data  : in  std_logic_vector(7 downto 0);
    is_data : in std_logic;  -- '1': pixel data, '0': command or parameter (D/C#)
    idle  : out std_logic;   -- everything is sent, CS# is high

    cs_n : out std_logic;
    sclk : out std_logic;
    sdin : out std_logic;
    dc   : out std_logic
  );
end entity;

architecture rtl of oled_spi is
  type state_type is (S_IDLE, S_SETUP, S_LOW, S_HIGH);
  signal state : state_type := S_IDLE;
  signal cnt : natural range 0 to HALF_PERIOD - 1 := 0;
  signal bits_left : natural range 0 to 7 := 0;
  signal shift : std_logic_vector(7 downto 0) := (others => '0');
  signal shift_dc : std_logic := '0';
  signal phase_end : std_logic;

  -- outputs straight from registers
  signal cs_n_reg, sclk_reg, sdin_reg : std_logic := '1';
  signal dc_reg : std_logic := '0';
begin
  cs_n <= cs_n_reg;
  sclk <= sclk_reg;
  sdin <= sdin_reg;
  dc   <= dc_reg;

  phase_end <= '1' when cnt = HALF_PERIOD - 1 else '0';
  ready <= '1' when state = S_IDLE or (state = S_HIGH and phase_end = '1' and bits_left = 0) else '0';
  idle  <= '1' when state = S_IDLE else '0';

  send_p : process(clk, res_n)
  begin
    if res_n = '0' then
      state <= S_IDLE;
      cnt <= 0;
      bits_left <= 0;
      shift <= (others => '0');
      shift_dc <= '0';
      cs_n_reg <= '1';
      sclk_reg <= '1';
      sdin_reg <= '1';
      dc_reg <= '0';
    elsif rising_edge(clk) then
      if state = S_IDLE or phase_end = '1' then
        cnt <= 0;
      else
        cnt <= cnt + 1;
      end if;

      case state is
        when S_IDLE =>
          if valid = '1' then
            shift <= data;
            shift_dc <= is_data;
            cs_n_reg <= '0';
            state <= S_SETUP;
          end if;

          -- CS# low, SCLK still high
        when S_SETUP =>
          if phase_end = '1' then
            sclk_reg <= '0';
            sdin_reg <= shift(7);
            dc_reg <= shift_dc;
            shift <= shift(6 downto 0) & '0';
            bits_left <= 7;
            state <= S_LOW;
          end if;

        when S_LOW =>
          if phase_end = '1' then
            sclk_reg <= '1';
            state <= S_HIGH;
          end if;

        when S_HIGH =>
          if phase_end = '1' then
            if bits_left /= 0 then
              sclk_reg <= '0';
              sdin_reg <= shift(7);
              shift <= shift(6 downto 0) & '0';
              bits_left <= bits_left - 1;
              state <= S_LOW;
            elsif valid = '1' then
              sclk_reg <= '0';
              sdin_reg <= data(7);
              dc_reg <= is_data;
              shift <= data(6 downto 0) & '0';
              bits_left <= 7;
              state <= S_LOW;
            else
              cs_n_reg <= '1';
              state <= S_IDLE;
            end if;
          end if;
      end case;
    end if;
  end process;

end architecture;
