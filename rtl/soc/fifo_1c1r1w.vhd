-- striv: vendor-neutral replacement for miriv's altera_mf scfifo wrapper
-- (miriv/bootloader/serial_port/fifo_1c1r1w.vhd).
--
-- Mirrors the scfifo configuration used there:
--   lpm_showahead      = OFF  -> rd_data updates the cycle after rd (legacy mode)
--   overflow_checking  = ON   -> wr is ignored while full
--   underflow_checking = ON   -> rd is ignored while empty
--   aclr               = not res_n
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fifo is
    generic (
        DEPTH_LD : integer := 2;
        WIDTH_LD : integer := 3
    );
    port (
        clk       : in  std_logic;
        res_n     : in  std_logic;

        rd_data   : out std_logic_vector(2**WIDTH_LD - 1 downto 0);
        rd        : in  std_logic;

        wr_data   : in  std_logic_vector(2**WIDTH_LD - 1 downto 0);
        wr        : in  std_logic;

        empty     : out std_logic;
        full      : out std_logic
    );
end entity;

architecture rtl of fifo is
    constant DEPTH : natural := 2**DEPTH_LD;
    type mem_type is array (0 to DEPTH - 1) of std_logic_vector(2**WIDTH_LD - 1 downto 0);
    signal mem : mem_type;

    signal rd_ptr, wr_ptr : unsigned(DEPTH_LD - 1 downto 0);
    signal count          : natural range 0 to DEPTH;
    signal q              : std_logic_vector(2**WIDTH_LD - 1 downto 0);

    signal do_rd, do_wr : std_logic;
begin
    do_rd <= '1' when rd = '1' and count /= 0 else '0';
    do_wr <= '1' when wr = '1' and count /= DEPTH else '0';

    empty   <= '1' when count = 0 else '0';
    full    <= '1' when count = DEPTH else '0';
    rd_data <= q;

    -- storage without reset (lets synthesis use distributed RAM)
    store : process(clk)
    begin
        if rising_edge(clk) then
            if do_wr = '1' then
                mem(to_integer(wr_ptr)) <= wr_data;
            end if;
        end if;
    end process;

    ctrl : process(clk, res_n)
    begin
        if res_n = '0' then
            rd_ptr <= (others => '0');
            wr_ptr <= (others => '0');
            count  <= 0;
            q      <= (others => '0');
        elsif rising_edge(clk) then
            if do_rd = '1' then
                q      <= mem(to_integer(rd_ptr));
                rd_ptr <= rd_ptr + 1;
            end if;
            if do_wr = '1' then
                wr_ptr <= wr_ptr + 1;
            end if;
            if do_wr = '1' and do_rd = '0' then
                count <= count + 1;
            elsif do_wr = '0' and do_rd = '1' then
                count <= count - 1;
            end if;
        end if;
    end process;
end architecture;
