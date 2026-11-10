-- striv: core + devices testbench (port of miriv/sim/tb/tb.vhd).
--
-- Same configuration as the miriv ModelSim flow: 10 ns clock, sim UART
-- (writes output.txt), timer ticks every TICK_CYCLES+1 cycles, no memory delay.
-- Additions:
--   * stops after MAX_CYCLES, or once no UART write has happened for
--     IDLE_CYCLES cycles after the first one (0 disables this)
--   * reports the cycle of the last UART data write, as a timing baseline
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use std.textio.all;

use work.mem_pkg.all;

entity tb_cpu is
    generic (
        IMEM        : string  := "imem.mif";
        DMEM        : string  := "dmem.mif";
        MAX_CYCLES  : natural := 100000;
        IDLE_CYCLES : natural := 0;
        TICK_CYCLES : natural := 2;
        EXT_IRQ_AT  : natural := 0;    -- >0: pulse ext_irq for one cycle at this cycle
        -- true: synthesizable UART (as on hardware) + bit-level RX decoder writing output.txt;
        -- false: miriv's sim UART (file writer, never busy). Cycle counts differ between the two.
        REAL_UART   : boolean := false
    );
end entity;

architecture bench of tb_cpu is

    constant CLK_PERIOD : time := 10 ns;

    signal clk   : std_logic := '0';
    signal res_n : std_logic := '0';
    signal done  : boolean := false;

    signal tim_irq, ext_irq : std_logic := '0';

    signal mem_i_in,  mem_d_in  : mem_in_type;
    signal mem_i_out, mem_d_out : mem_out_type;

    signal cycle : natural := 0;
    signal tx    : std_logic;

    constant CLK_FREQ : natural := 75000000;  -- devices view (sets UART divisor)
    constant BAUD     : natural := 115200;
    constant BIT_TIME : time    := (CLK_FREQ / BAUD) * CLK_PERIOD;

begin

    dut : entity work.core
    port map (
        clk     => clk,
        res_n   => res_n,
        ext_irq => ext_irq,
        tim_irq => tim_irq,

        mem_i_out => mem_i_out,
        mem_i_in  => mem_i_in,

        mem_d_out => mem_d_out,
        mem_d_in  => mem_d_in
    );

    devices_inst : entity work.devices
    generic map (
        IMEM_FILE   => IMEM,
        DMEM_FILE   => DMEM,
        IMEM_DELAY  => 0,
        DMEM_DELAY  => 0,
        BAUD        => BAUD,
        CLK_FREQ    => CLK_FREQ,
        TICK_CYCLES => TICK_CYCLES,
        UART_SIM    => not REAL_UART
    )
    port map (
        clk     => clk,
        res_n   => res_n,
        tim_irq => tim_irq,
        rx      => '1',
        tx      => tx,

        mem_i_out => mem_i_out,
        mem_i_in  => mem_i_in,

        mem_d_out => mem_d_out,
        mem_d_in  => mem_d_in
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

    -- bit-level 8N1 receiver for the synthesizable UART (same file format as serial_port_sim)
    gen_rx : if REAL_UART generate
        uart_rx : process
            file file_out : text open write_mode is "output.txt";
            variable l : line;
            variable b : std_logic_vector(7 downto 0);
        begin
            wait until res_n = '1';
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

    ext_irq <= '1' when EXT_IRQ_AT > 0 and cycle = EXT_IRQ_AT else '0';

    monitor : process(clk)
        variable last_uart : natural := 0;
        variable n_uart    : natural := 0;
    begin
        if rising_edge(clk) then
            cycle <= cycle + 1;
            -- UART data register: word address 0x3FFF (byte address -4)
            if res_n = '1' and mem_d_out.wr = '1'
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
