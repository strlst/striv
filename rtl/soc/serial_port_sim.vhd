library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use std.textio.all;

entity serial_port_sim is
 generic (
     CLK_FREQ : integer;
     BAUD_RATE : integer;
     SYNC_STAGES : integer;
     TX_FIFO_DEPTH : integer;
     RX_FIFO_DEPTH : integer
 );
 port (
     clk : in std_logic;
     res_n : in std_logic;

     tx_data : in std_logic_vector(7 downto 0);
     tx_wr : in std_logic;
     tx_full : out std_logic;
     tx_free : out std_logic;

     rx_data : out std_logic_vector(7 downto 0);
     rx_rd : in std_logic;
     rx_data_full : out std_logic;
     rx_data_empty : out std_logic;

     rx : in std_logic;
     tx : out std_logic
 );
end entity;

architecture ser_tb of serial_port_sim is
    file file_out : text open write_mode is "output.txt";
begin
    tx <= '-';
    tx_full <= '0';
    tx_free <= '1';
    rx_data_full <= '0';
    rx_data_empty <= '1';

    proc_read : process
    begin
        rx_data <= (others => '0');
        wait;
    end process;

    proc_write : process
        variable char : character;
        variable wrline : line;
    begin
        wait until rising_edge(clk);
        if res_n = '0' then
            flush(file_out);
        else
            if tx_wr = '1' then
                char := character'val(to_integer(unsigned(tx_data)));
                if to_integer(unsigned(tx_data)) = 10 then
                    writeline(file_out, wrline);
                    flush(file_out);
                    deallocate(wrline);
                else
                    write(wrline, char);
                end if;
            end if;
        end if;
    end process;
end architecture;
