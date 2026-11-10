library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity serial_port is 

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

architecture beh of serial_port is
    signal rx_int, tx_int, new_data, tx_fsm_empty, tx_rd: std_logic;
    signal tx_fsm_data, data : std_logic_vector(7 downto 0);
    
    constant CLK_DIVISOR : integer := CLK_FREQ / BAUD_RATE;
    
    component serial_port_rx_fsm is 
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
    end component;
    
    component serial_port_tx_fsm is 
        generic (
            CLK_DIVISOR : integer
        );
        port (
            clk : in std_logic;                       --clock
            res_n : in std_logic;                     --low-active reset
            
            tx : out std_logic;                       --serial output of the parallel input
            
            data : in std_logic_vector(7 downto 0);   --parallel input byte
            empty : in std_logic;                     --empty signal from the fifo is connected here
            rd : out std_logic                        --connected to the rd input of the fifo
        );
    end component;
begin   
    tx_free <= not tx_full;

    sync_rx : entity work.sync 
    generic map (
        SYNC_STAGES => SYNC_STAGES, 
        RESET_VALUE => '1'
    )
    port map (
        clk => clk,
        res_n => res_n,
        data_in => rx,
        data_out => rx_int
    );
    
    rx_fsm_inst : entity work.serial_port_rx_fsm
    generic map (
        CLK_DIVISOR => CLK_DIVISOR
    )
    port map (
        clk => clk,
        res_n => res_n,
        rx => rx_int,
        new_data => new_data,
        data => data
    );
    
    rx_fifo_inst : entity work.fifo
    generic map (
        DEPTH_LD => 2,
        WIDTH_LD => 3
    )
    port map (
        clk => clk,
        res_n => res_n,
        rd => rx_rd,
        wr => new_data,
        wr_data => data,
        empty => rx_data_empty,
        rd_data => rx_data,
        full => rx_data_full
    );
    
    tx_fifo_inst : entity work.fifo
    generic map (
        DEPTH_LD => 2,
        WIDTH_LD => 3
    )
    port map (
        clk => clk,
        res_n => res_n,
        rd => tx_rd,
        wr => tx_wr,
        wr_data => tx_data,
        empty => tx_fsm_empty,
        rd_data => tx_fsm_data,
        full => tx_full
    );
    
    tx_fsm_inst : entity work.serial_port_tx_fsm
    generic map (
        CLK_DIVISOR => CLK_DIVISOR
    )
    port map (
        clk => clk,
        res_n => res_n,
        empty => tx_fsm_empty,
        data => tx_fsm_data,
        tx => tx,
        rd => tx_rd
    );
end architecture;
