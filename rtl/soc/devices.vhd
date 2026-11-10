-- striv: memory-mapped devices (IMEM, DMEM, UART, timer).
-- Merged from miriv/bootloader_sim/src/devices.vhd (sim) and
-- miriv/bootloader/devices.vhd (hw), without the JTAG loader.
-- Data address map (word address bits 13:12):
--   00 -> DMEM, 10 -> counter/mtime, 11 -> UART, 01 -> unmapped (OCRAM mux default)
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
        TICK_CYCLES   : natural := 0;     -- 0: CLK_FREQ/1e6, miriv sim used 2
        UART_SIM      : boolean := false  -- true: UART TX bytes go to output.txt
    );
    port (
        clk     : in std_logic;
        res_n   : in std_logic;

        tim_irq : out std_logic;

        rx      : in  std_logic := '1';
        tx      : out std_logic;

        -- instruction interface
        mem_i_out  : in  mem_out_type;
        mem_i_in   : out mem_in_type;

        -- data interface
        mem_d_out  : in  mem_out_type;
        mem_d_in   : out mem_in_type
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

    signal mem_i_in_del : mem_in_type;
    signal mem_i_out_del : mem_out_type;

    type mux_type is (MUX_OCRAM, MUX_UART, MUX_COUNT);
    signal mux : mux_type;

begin

    delay_d_inst : entity work.delay
    generic map (
        CYCLES => DMEM_DELAY
    )
    port map (
        clk      => clk,
        res_n    => res_n,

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
        res_n    => res_n,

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
        res_n   => res_n,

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
        MEM_FILE => IMEM_FILE
    )
    port map (
        clk   => clk,
        res_n => res_n,

        mem_out => mem_i_out_del,
        mem_in => mem_i_in_del
    );

    dmem_inst : entity work.ram
    generic map (
        MEM_ADR_WIDTH => MEM_ADR_WIDTH,
        MEM_FILE => DMEM_FILE
    )
    port map (
        clk   => clk,
        res_n => res_n,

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
        res_n => res_n,
        counter_out => counter_out,
        counter_in => counter_in,
        irq => tim_irq
    );

    iomux : process (all)
    begin  -- process mux

        mux <= MUX_OCRAM;

        case mem_d_out.address(ADDR_WIDTH-1 downto ADDR_WIDTH-2) is
            when "00" => mux <= MUX_OCRAM;
            when "10" => mux <= MUX_COUNT;
            when "11" => mux <= MUX_UART;
            when others => null;
        end case;

        case mux is
            when MUX_OCRAM => mem_d_in <= ocram_in;
            when MUX_UART  => mem_d_in <= uart_in;
            when MUX_COUNT => mem_d_in <= counter_in;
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

    end process;

end architecture;
