library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;

entity counter is
    generic (
        CLK_FREQ    : natural;
        -- striv: 0 selects CLK_FREQ/1000000 (hardware), >0 overrides it
        -- (miriv's bootloader_sim hard-coded 2 to speed up simulation)
        TICK_CYCLES : natural := 0
    );
    port (
        clk      : in std_logic;
        res_n    : in std_logic;

        counter_out : in  mem_out_type;
        counter_in  : out mem_in_type;

        irq : out std_logic
    );
end entity;

architecture impl of counter is
    pure function cycles_per_tick return natural is
    begin
        if TICK_CYCLES = 0 then
            return CLK_FREQ / 1000000;
        end if;
        return TICK_CYCLES;
    end function;
    constant CYCLE_PER_TICK : natural := cycles_per_tick;
    signal val : unsigned(2*DATA_WIDTH - 1 downto 0);
    signal cmp : unsigned(2*DATA_WIDTH - 1 downto 0);
    signal cnt : natural range 0 to CYCLE_PER_TICK;
    signal val_vec : std_logic_vector(2*DATA_WIDTH - 1 downto 0);

    -- register of data type
    type mem_data_reg_t is record
        reg     : mem_data_type;
        regnext : mem_data_type;
    end record;
    constant ZERO_DATA : mem_data_type := (others => '0');
    constant ONES_DATA : mem_data_type := (others => '1');
    constant ZERO_REG : mem_data_reg_t := (ZERO_DATA, ZERO_DATA);
    constant ONES_REG : mem_data_reg_t := (ONES_DATA, ONES_DATA);

    signal mtime_lo, mtime_hi : mem_data_type;
    signal mtimecmp_lo, mtimecmp_hi : mem_data_reg_t;

    pure function swap_endianness(i : mem_data_type) return mem_data_type is
    begin
        return i(7 downto 0) & i(15 downto 8) & i(23 downto 16) & i(31 downto 24);
    end function;

    pure function write_reg(signal reg     : mem_data_reg_t;
                            signal data    : mem_data_type;
                            signal byteena : mem_byteena_type;
                            signal wr      : std_logic) return mem_data_type is
        variable result : mem_data_type;
    begin
        if wr = '1' then
            for b in mem_byteena_type'range loop
                if byteena(b) = '1' then
                    result((b+1)*BYTE_WIDTH - 1 downto b*BYTE_WIDTH) := data((b+1)*BYTE_WIDTH - 1 downto b*BYTE_WIDTH);
                else
                    result((b+1)*BYTE_WIDTH - 1 downto b*BYTE_WIDTH) := reg.reg((b+1)*BYTE_WIDTH - 1 downto b*BYTE_WIDTH);
                end if;
            end loop;
            return result;
            --return data;
        else
            return reg.reg;
        end if;
    end function;

begin

    val_vec <= std_logic_vector(val);
    cmp <= unsigned(swap_endianness(mtimecmp_hi.reg) & swap_endianness(mtimecmp_lo.reg));
    irq <= '1' when val > cmp else '0';

    sync : process(clk, res_n)
    begin
        if res_n = '0' then
            -- reset memory-mapped registers
            cnt <= 0;
            val <= (others => '0');

            -- test initialization value (1 minute before mtime_hi increment)
            --val <= X"00000000FC6C78FF";

            -- take care not to cause accidental timer interrupt
            mtimecmp_lo.reg <= ONES_DATA;
            mtimecmp_hi.reg <= ONES_DATA;
        elsif rising_edge(clk) then
            -- increment internal counter
            if cnt = CYCLE_PER_TICK then
                cnt <= 0;
                val <= val + 1;
            else
                cnt <= cnt + 1;
            end if;

            mtimecmp_lo.reg <= mtimecmp_lo.regnext;
            mtimecmp_hi.reg <= mtimecmp_hi.regnext;
        end if;
    end process;

    async : process(all)
    begin
        -- default assignments
        mtime_lo <= swap_endianness(val_vec(  DATA_WIDTH - 1 downto          0));
        mtime_hi <= swap_endianness(val_vec(2*DATA_WIDTH - 1 downto DATA_WIDTH));
        mtimecmp_lo.regnext <= mtimecmp_lo.reg;
        mtimecmp_hi.regnext <= mtimecmp_hi.reg;

        case counter_out.address(1 downto 0) is
            -- mtime_lo (read-only)
            when "00" =>
                counter_in.rddata <= mtime_lo;
            -- mtime_hi (read-only)
            when "01" =>
                counter_in.rddata <= mtime_hi;
            -- mtimecmp_lo
            when "10" =>
                counter_in.rddata <= mtimecmp_lo.reg;
                mtimecmp_lo.regnext <= write_reg(mtimecmp_lo, counter_out.wrdata, counter_out.byteena, counter_out.wr);
            -- mtimecmp_hi
            when "11" =>
                counter_in.rddata <= mtimecmp_hi.reg;
                mtimecmp_hi.regnext <= write_reg(mtimecmp_hi, counter_out.wrdata, counter_out.byteena, counter_out.wr);
            when others => null;
        end case;
        counter_in.busy <= '0';
    end process;
end architecture;
