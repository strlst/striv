library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use std.textio.all;

use work.mem_pkg.all;

entity ram is
    generic (
        MEM_ADR_WIDTH : natural := 13;
        MEM_FILE      : string  := ""
    );
    port (
        clk      : in std_logic;
        res_n    : in std_logic;

        -- data interface
        mem_in   : out mem_in_type;
        mem_out  : in  mem_out_type
    );
end entity;

architecture tb of ram is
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

    pure function en_to_mask(byteena : mem_out.byteena'subtype) return mem_data_type is
        variable rslt : mem_data_type := (others => '0');
    begin
        for I in byteena'range loop
            if byteena(I) = '1' then
                rslt((I+1)*8-1 downto I*8) := (others => '1');
            end if;
        end loop;
        return rslt;
    end function;

    signal mem : ram_type := init_ram(MEM_FILE);
    signal latch : mem_data_type;
    signal mask : mem_data_type;
    signal addr : unsigned(MEM_ADR_WIDTH-1 downto 0);

begin

    addr <= unsigned(mem_out.address(addr'high downto 0)) when res_n = '1' else (others => '0');
    mask <= en_to_mask(mem_out.byteena)                   when res_n = '1' else (others => '0');

    mem_in.rddata <= latch;
    mem_in.busy <= '0'; -- this ram supplies data in the next cycle

    read : process(clk, res_n)
    begin
        if res_n = '0' then
            latch <= (others => 'X');
        elsif rising_edge(clk) then
            latch <= mem(to_integer(addr));
        end if;
    end process;

    write : process(clk)
        variable tmp : mem_data_type;
    begin
        if rising_edge(clk) then
            if mem_out.wr = '1' then
                tmp := mem(to_integer(addr));
                tmp := (tmp and (not mask)) or (mem_out.wrdata and mask);
                mem(to_integer(addr)) <= tmp;
            end if;
        end if;
    end process;

end architecture;

