-- striv: JTAG memory loader, the counterpart of miriv/bootloader/jtag_mem.vhd.
--
-- miriv used one Altera sld_virtual_jtag with three virtual instructions.
-- Here the three instructions arrive as three select lines, one per user data
-- register (on Xilinx: three BSCANE2 primitives, see fpga/basys3/top_basys3.vhd).
-- This entity is vendor neutral: the testbenches drive it directly.
--
--   sel_adr (miriv SET_ADR): a 32-bit scan of KEY & word address, LSB
--            first. In Update-DR the address is taken over and the loader is
--            armed if the key matches; otherwise the loader is disarmed.
--            Capture-DR loads KEY & current address, so the host can check
--            that the loader is present and where it points.
--   sel_wr  (miriv SET_DTA): shift in data words, LSB first. Every 32 bits
--            one word is written and the address incremented.
--   sel_rd  (miriv GET_DTA): Capture-DR loads the word at the address; every
--            32 bits shifted out the address is incremented and the next
--            word follows.
--
-- A scan of exactly one word behaves as in miriv. The difference is that
-- miriv wrote/incremented in Update-DR, while this version counts shifted
-- bits, so one long scan carries many words (far fewer host round trips).
--
-- The key is a striv addition. The data registers do nothing unless the
-- loader is armed. Without it the loader is not safe on a Xilinx TAP: Vivado's
-- hardware manager scans the USER registers itself around opening or closing
-- a target (presumably looking for a debug hub), and such a scan would move
-- the address and write words. Seen on the board: DMEM words 0..3 overwritten.
--
-- Everything runs on tck. Memory port: adr/wr/wrdata are registered; rddata
-- must follow adr within one tck cycle (block RAM) or combinationally.
-- There is no reset: the registers start from their initial values, and
-- every operation begins with an address scan.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity jtag_mem is
    generic (
        DTA_WIDTH : natural := 32;
        ADR_WIDTH : natural := 14;
        -- upper bits of the address scan word; DTA_WIDTH - ADR_WIDTH bits are used
        KEY       : std_logic_vector(17 downto 0) := "10" & x"A5C3"
    );
    port (
        tck     : in  std_logic;
        tdi     : in  std_logic;
        capture : in  std_logic;   -- TAP in Capture-DR
        shift   : in  std_logic;   -- TAP in Shift-DR
        update  : in  std_logic;   -- TAP in Update-DR
        sel_adr : in  std_logic;
        sel_wr  : in  std_logic;
        sel_rd  : in  std_logic;
        tdo_adr : out std_logic;   -- TDO of the address register
        tdo_dta : out std_logic;   -- TDO of both data registers

        adr    : out std_logic_vector(ADR_WIDTH-1 downto 0);
        wr     : out std_logic;
        wrdata : out std_logic_vector(DTA_WIDTH-1 downto 0);
        rddata : in  std_logic_vector(DTA_WIDTH-1 downto 0)
    );
end entity;

architecture impl of jtag_mem is
    constant KEY_WIDTH : natural := DTA_WIDTH - ADR_WIDTH;
    constant KEY_C : std_logic_vector(KEY_WIDTH-1 downto 0) := KEY(KEY_WIDTH-1 downto 0);

    signal sr_adr : std_logic_vector(DTA_WIDTH-1 downto 0) := (others => '0');  -- address scan register
    signal dr_adr : std_logic_vector(ADR_WIDTH-1 downto 0) := (others => '0');  -- current address
    signal armed  : std_logic := '0';
    signal dr_dta : std_logic_vector(DTA_WIDTH-1 downto 0) := (others => '0');
    signal cnt    : natural range 0 to DTA_WIDTH-1 := 0;
    signal wr_r   : std_logic := '0';
begin

    adr     <= dr_adr;
    wr      <= wr_r;
    wrdata  <= dr_dta;
    tdo_adr <= sr_adr(0);
    tdo_dta <= dr_dta(0);

    sync : process(tck)
    begin
        if rising_edge(tck) then
            -- a completed word is written in the cycle after its last bit
            -- arrived; the address moves on at the same edge as the write
            wr_r <= '0';
            if wr_r = '1' then
                dr_adr <= std_logic_vector(unsigned(dr_adr) + 1);
            end if;

            if sel_adr = '1' then
                if capture = '1' then
                    sr_adr <= KEY_C & dr_adr;
                elsif shift = '1' then
                    sr_adr <= tdi & sr_adr(DTA_WIDTH-1 downto 1);
                elsif update = '1' then
                    if sr_adr(DTA_WIDTH-1 downto ADR_WIDTH) = KEY_C then
                        dr_adr <= sr_adr(ADR_WIDTH-1 downto 0);
                        armed  <= '1';
                    else
                        armed  <= '0';
                    end if;
                end if;
            elsif armed = '0' then
                null;  -- foreign scans of the data registers have no effect
            elsif sel_wr = '1' then
                if capture = '1' then
                    cnt <= 0;
                elsif shift = '1' then
                    dr_dta <= tdi & dr_dta(DTA_WIDTH-1 downto 1);
                    if cnt = DTA_WIDTH-1 then
                        cnt  <= 0;
                        wr_r <= '1';
                    else
                        cnt <= cnt + 1;
                    end if;
                end if;
            elsif sel_rd = '1' then
                if capture = '1' then
                    dr_dta <= rddata;
                    cnt    <= 0;
                elsif shift = '1' then
                    -- first bit of a word: point at the next word, so its
                    -- data is ready when this one has been shifted out
                    if cnt = 0 then
                        dr_adr <= std_logic_vector(unsigned(dr_adr) + 1);
                    end if;
                    if cnt = DTA_WIDTH-1 then
                        dr_dta <= rddata;
                        cnt    <= 0;
                    else
                        dr_dta <= '0' & dr_dta(DTA_WIDTH-1 downto 1);
                        cnt    <= cnt + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

end architecture;
