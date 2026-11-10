library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity fetch is
    port (
        clk        : in std_logic;
        res_n      : in std_logic;
        stall      : in std_logic;
        flush      : in std_logic;

        -- to control
        mem_busy : out std_logic;

        -- from control
        pcsrc : in std_logic;

        -- from mem
        pc_in              : in pc_type;

        -- to decode
        pc_out      : out pc_type := (others => '0');
        instr       : out instr_type;

        -- memory controller interface
        mem_out : out mem_out_type;
        mem_in  : in  mem_in_type;

        -- osext signals
        os_in  : in  osext_fetch_in_type;
        os_out : out osext_fetch_out_type
    );
end entity;

architecture rtl of fetch is
    signal pc_reg, pc_next : pc_type;
    signal instr_le, instr_le_reversed : data_type;
    signal rst_reg : std_logic;
begin

    os_out.pc_reg <= pc_reg;
    os_out.instr_le_reversed <= instr_le_reversed;

    pc_out <= pc_reg;

    sync : process(clk, res_n) is
    begin
        if res_n = '0' then
            pc_reg <= (others => '1');
            --pc_reg <= (others => '0');
            pc_reg(1 downto 0) <= "00";
            rst_reg <= '1';
        elsif rising_edge(clk) then
            rst_reg <= '0';
            if (stall = '0') then
                pc_reg <= pc_next;
            end if;
        end if;
    end process;

    process(all) is
    begin
        --if res_n = '0' then
        --pc_next <= (others => '0');
        --pc_next(1 downto 0) <= "00";
        --else
        if (stall = '1') then
            pc_next <= pc_reg;
        else
            if (pcsrc = '0') then
                --pc_next <= std_logic_vector(unsigned(pc_reg) + 4);
                pc_next <= os_in.pc_bp;
            else
                pc_next <= pc_in;
            end if;
        end if;
        --end if;
    end process;

    instr_le <= mem_in.rddata when (flush = '0' and res_n = '1' and rst_reg = '0') else X"13000000";
    instr_le_reversed <= instr_le(7 downto 0) & instr_le(15 downto 8) & instr_le(23 downto 16) & instr_le(31 downto 24);
    instr <= instr_le_reversed;

    mem_out.address <= pc_next(PC_WIDTH - 1 downto 2);
    mem_out.rd <= '1';
    mem_out.wr <= '0';
    mem_out.byteena <= (others => '1');
    mem_out.wrdata <= (others => '0');

    mem_busy <= '0';

end architecture;
