-- striv: on-chip memory, used for both simulation and synthesis.
--
-- Derived from miriv/bootloader_sim/src/ram.vhd (the simulation model) and
-- replaces the altsyncram in miriv/bootloader/ram.vhd. The CPU-visible timing
-- is the same as both: the address is registered, rddata arrives the
-- following cycle, busy is always '0'.
--
-- Differences from the miriv sim model, needed so it infers block RAM:
--   * The read register has no asynchronous reset. miriv drove 'X' during
--     reset; this version returns real memory contents. The core ignores
--     memory data while it is held in reset.
--   * Writes and reads share one clocked process (Vivado byte-write template).
--     It is read-first; the CPU never reads and writes one port in the same cycle.
--
-- EXT_PORT (striv, JTAG loader): adds a second, independent port on ext_clk,
-- making this a true dual-port block RAM as miriv's altsyncram was
-- (miriv/bootloader/memory.vhd). The CPU port behaves exactly as without it.
-- The second port needs the shared-variable template; EXT_PORT = false keeps
-- the original single-port description.
--
-- MEM_FILE: one 32-bit hex word per line, in memory byte order (the output
-- of sw/*/hex2mif.pl). It is read with textio at elaboration time. Vivado
-- synthesis supports this as well; pass an absolute path.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use std.textio.all;

use work.mem_pkg.all;

entity ram is
    generic (
        MEM_ADR_WIDTH : natural := 12;
        MEM_FILE      : string  := "";
        EXT_PORT      : boolean := false
    );
    port (
        clk      : in std_logic;
        res_n    : in std_logic;

        -- data interface
        mem_in   : out mem_in_type;
        mem_out  : in  mem_out_type;

        -- second port (EXT_PORT only): whole-word writes, registered read
        ext_clk    : in  std_logic := '0';
        ext_adr    : in  std_logic_vector(MEM_ADR_WIDTH-1 downto 0) := (others => '0');
        ext_wr     : in  std_logic := '0';
        ext_wrdata : in  mem_data_type := (others => '0');
        ext_rddata : out mem_data_type
    );
end entity;

architecture rtl of ram is
    constant MEMORY_WORDS : natural := 2**MEM_ADR_WIDTH;

    type ram_type is array (0 to MEMORY_WORDS-1) of mem_data_type;

    impure function init_ram_file(filename : string) return ram_type is
        file text_file : text open read_mode is filename;
        variable text_line : line;
        variable ram_content : ram_type;
    begin
        ram_content := (others => (others => '0'));
        for i in 0 to MEMORY_WORDS-1 loop
            exit when endfile(text_file);
            readline(text_file, text_line);
            hread(text_line, ram_content(i));
        end loop;
        return ram_content;
    end function;

    impure function init_ram(filename : string) return ram_type is
    begin
        if filename = "" then
            return (others => (others => '0'));
        else
            return init_ram_file(filename);
        end if;
    end function;

    signal latch : mem_data_type;
    signal addr  : unsigned(MEM_ADR_WIDTH-1 downto 0);
    signal we    : mem_byteena_type;

begin

    addr <= unsigned(mem_out.address(addr'high downto 0)) when res_n = '1' else (others => '0');
    we   <= mem_out.byteena when res_n = '1' and mem_out.wr = '1' else (others => '0');

    mem_in.rddata <= latch;
    mem_in.busy   <= '0'; -- this ram supplies data in the next cycle

    single_port : if not EXT_PORT generate
        signal mem : ram_type := init_ram(MEM_FILE);
    begin
        ext_rddata <= (others => '0');

        access_p : process(clk)
        begin
            if rising_edge(clk) then
                for b in 0 to BYTEEN_WIDTH-1 loop
                    if we(b) = '1' then
                        mem(to_integer(addr))((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH)
                            <= mem_out.wrdata((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH);
                    end if;
                end loop;
                latch <= mem(to_integer(addr));
            end if;
        end process;
    end generate;

    dual_port : if EXT_PORT generate
        shared variable mem : ram_type := init_ram(MEM_FILE);
    begin
        -- CPU port: read-first, as above (read before the variable is written)
        access_p : process(clk)
        begin
            if rising_edge(clk) then
                latch <= mem(to_integer(addr));
                for b in 0 to BYTEEN_WIDTH-1 loop
                    if we(b) = '1' then
                        mem(to_integer(addr))((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH)
                            := mem_out.wrdata((b+1)*BYTE_WIDTH-1 downto b*BYTE_WIDTH);
                    end if;
                end loop;
            end if;
        end process;

        ext_p : process(ext_clk)
        begin
            if rising_edge(ext_clk) then
                ext_rddata <= mem(to_integer(unsigned(ext_adr)));
                if ext_wr = '1' then
                    mem(to_integer(unsigned(ext_adr))) := ext_wrdata;
                end if;
            end if;
        end process;
    end generate;

end architecture;
