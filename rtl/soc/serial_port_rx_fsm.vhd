
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity serial_port_rx_fsm is 
	generic (
		CLK_DIVISOR : integer
	);
	port (
		clk : in std_logic;
		res_n : in std_logic;

		rx : in std_logic;

		data : out std_logic_vector(7 downto 0);
		new_data : out std_logic
	);
end entity;

architecture beh of serial_port_rx_fsm is
	type STATE_TYPE is (IDLE, WAIT_START_BIT, GOTO_MIDDLE_OF_START_BIT, MIDDLE_OF_START_BIT, WAIT_DATA_BIT, MIDDLE_OF_DATA_BIT, WAIT_STOP_BIT, MIDDLE_OF_STOP_BIT);
	signal state, next_state: STATE_TYPE;
	signal next_new_data: std_logic;
	signal next_data, data_int, next_data_int: std_logic_vector(7 downto 0);

	--clock cycle counter
	signal clk_cnt : integer range 0 to CLK_DIVISOR := 0;
	signal next_clk_cnt : integer range 0 to CLK_DIVISOR := 0;

	--bit counter
	signal bit_cnt : integer range 0 to 8 := 0;
	signal next_bit_cnt : integer range 0 to 8 := 0;
begin
	sync: process(res_n, clk)
	begin
		if res_n = '0' then
			state <= IDLE;
			clk_cnt <= 0;
		elsif rising_edge(clk) then
			state <= next_state;

			new_data <= next_new_data;
			data <= next_data;

			clk_cnt <= next_clk_cnt;
			bit_cnt <= next_bit_cnt;
			data_int <= next_data_int;
		end if;
	end process;

    next_state_logic: process(all)
    begin
        next_state <= state;
        case state is
            when IDLE => 
                if (rx = '1') then
                    next_state <= WAIT_START_BIT;
                end if;
            when WAIT_START_BIT => 
                if (rx = '0') then
                    next_state <= GOTO_MIDDLE_OF_START_BIT;
                end if;
            when GOTO_MIDDLE_OF_START_BIT => 
                if (clk_cnt = CLK_DIVISOR/2-2) then
                    next_state <= MIDDLE_OF_START_BIT;
                end if;
            when MIDDLE_OF_START_BIT => 
                next_state <= WAIT_DATA_BIT;
            when WAIT_DATA_BIT => 
                if (clk_cnt = CLK_DIVISOR-2) then
                    next_state <= MIDDLE_OF_DATA_BIT;
                end if;
            when MIDDLE_OF_DATA_BIT => 
                if (bit_cnt < 7) then
                    next_state <= WAIT_DATA_BIT;
                elsif (bit_cnt = 7) then
                    next_state <= WAIT_STOP_BIT;
                end if;
            when WAIT_STOP_BIT => 
                if (clk_cnt = CLK_DIVISOR-2) then
                    next_state <= MIDDLE_OF_STOP_BIT;
                end if;
            when MIDDLE_OF_STOP_BIT => 
                if (rx = '0') then
                    next_state <= IDLE;
                elsif (rx = '1') then
                    next_state <= WAIT_START_BIT;
                end if;
            when others =>
                next_state <= IDLE;
        end case;
    end process;
    
    output: process(all)
    begin
        next_new_data <= new_data;
        next_bit_cnt <= bit_cnt;
        next_clk_cnt <= clk_cnt;
        next_data_int <= data_int;
        next_data <= data;
        
        case state is
            when IDLE => 
                next_new_data <= '0';
            when WAIT_START_BIT => 
                next_bit_cnt <= 0;
                next_clk_cnt <= 0;
                next_new_data <= '0';
                next_data_int <= "00000000";
            when GOTO_MIDDLE_OF_START_BIT => 
                next_clk_cnt <= clk_cnt + 1;
            when MIDDLE_OF_START_BIT => 
                next_clk_cnt <= 0;
            when WAIT_DATA_BIT => 
                next_clk_cnt <= clk_cnt + 1;
            when MIDDLE_OF_DATA_BIT => 
                next_clk_cnt <= 0;
                next_bit_cnt <= bit_cnt + 1;
                next_data_int <= rx & data_int(7 downto 1);
            when WAIT_STOP_BIT => 
                next_clk_cnt <= clk_cnt + 1;
            when MIDDLE_OF_STOP_BIT => 
                next_new_data <= '1';
                next_data <= data_int;
            when others =>
                -- do nothing
        end case;
    end process;
end architecture;
