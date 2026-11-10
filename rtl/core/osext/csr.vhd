library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity csr is
    port (
        clk   : in std_logic;
        res_n : in std_logic;

        -- from ctrl
        stall : in std_logic;

        -- op and associated data
        op        : in csr_op_type;
        writedata : in data_type;
        csraddr   : in csr_adr_type;

        -- read/write assertions
        csrread  : in std_logic;
        csrwrite : in std_logic;

        -- from WB
        wbtrapop : in wb_trap_op_type;

        trapop_in  : in trap_op_type;
        trapop_out : out trap_op_type;

        -- data from csr unit
        readdata : out data_type
    );
end csr;

architecture rtl of csr is
    signal trapop_reg : trap_op_type;

    -- leading 2 bits = 1 => rv32, 12th bit => m ext, 8th bit => i base isa
    constant RV32IM : data_type := (30 => '1', 12 => '1', 8 => '1', others => '0');

    -- register of data type
    type data_type_reg_t is record
        reg     : data_type; -- reg value
        regnext : data_type; -- next reg value
    end record;
    constant ZERO_REG : data_type_reg_t := (ZERO_DATA, ZERO_DATA);
    constant ZERO_DATA : data_type := (others => '0');
    constant IMPLEMENTED_INTERRUPTS_MASK : data_type := (INT_CODE_M_EXTERNAL|INT_CODE_M_TIMER|INT_CODE_M_SOFTWARE => '1', others => '0');
    constant MSTATUS_MASK : data_type := (MS_MIE => '1', others => '0');
    constant MEPC_MASK : data_type := (PC_WIDTH - 1 downto 2 => '1', others => '0');

    -- array of registers for counters and such
    type csrs_array_t is array (integer range <>) of data_type_reg_t;

    -- function to read only if a read should occur
    pure function read_csr(signal csrdata : data_type;
                           signal csrread : std_logic) return data_type is
    begin
        if csrread = '1' then
            return csrdata;
        else
            return (others => '0');
        end if;
    end function;

    -- function to read only if a read should occur
    pure function read_csr_with_wb(signal csrdata, wbdata : data_type;
                                   signal csrread, wb : std_logic) return data_type is
    begin
        -- use register value only if not doing any "forwarding"
        if wb = '1' then
            return wbdata;
        elsif csrread = '1' then
            return csrdata;
        else
            return (others => '0');
        end if;
    end function;

    -- function to choose what to write based on op
    pure function write_csr(signal op : csr_op_type; 
                            signal csrdata, writedata : data_type;
                            signal csrwrite : std_logic) return data_type is
    begin
        -- only write on csrwrite signal
        if csrwrite = '1' then
            -- csr op case block
            case op is
                -- write bits by disregarding csrdata
                when CSR_CSRRW | CSR_CSRRWI =>
                    return writedata;
                -- set bits by using or mask
                when CSR_CSRRS | CSR_CSRRSI =>
                    return (csrdata or writedata);
                -- clear bits of csrdata by using inverted and mask
                when CSR_CSRRC | CSR_CSRRCI =>
                    return (csrdata and (not writedata));
                -- should never happen
                when others => return (others => '0');
            end case;
        else
            return csrdata;
        end if;
    end function;

    -- machine information registers
    signal mvendorid  : data_type := ZERO_DATA;
    signal marchid    : data_type := ZERO_DATA;
    signal mimpid     : data_type := ZERO_DATA;
    signal mhartid    : data_type := ZERO_DATA;
    signal mconfigptr : data_type := ZERO_DATA;

    -- machine trap setup
    signal mstatus    : data_type_reg_t := ZERO_REG;
    signal misa       : data_type := RV32IM;
    signal medeleg    : data_type_reg_t := ZERO_REG;
    signal mideleg    : data_type_reg_t := ZERO_REG;
    signal mie        : data_type_reg_t := ZERO_REG;
    signal mtvec      : data_type_reg_t := ZERO_REG;
    signal mcounteren : data_type_reg_t := ZERO_REG;
    signal mstatush   : data_type := ZERO_DATA;

    alias mstatus_mie      : std_logic is mstatus.reg(MS_MIE);
    alias mstatus_mie_next : std_logic is mstatus.regnext(MS_MIE);

    -- machine trap handling
    signal mscratch : data_type_reg_t := ZERO_REG;
    signal mepc     : data_type_reg_t := ZERO_REG;
    signal mcause   : data_type_reg_t := ZERO_REG;
    signal mtval    : data_type_reg_t := ZERO_REG;
    signal mip      : data_type_reg_t := ZERO_REG;
    signal mtinst   : data_type_reg_t := ZERO_REG;
    signal mtval2   : data_type_reg_t := ZERO_REG;

    -- machine configuration
    signal menvcfg  : data_type_reg_t := ZERO_REG;
    signal menvcfgh : data_type_reg_t := ZERO_REG;
    signal mseccfg  : data_type_reg_t := ZERO_REG;
    signal mseccfgh : data_type_reg_t := ZERO_REG;

    -- machine memory protection
    subtype pmpcfg_range_t is natural range 0 to 63;
    signal pmpcfg : csrs_array_t(pmpcfg_range_t) := (others => ZERO_REG);

    -- machine counters/timers
    -- low
    signal mcycle      : data_type_reg_t := ZERO_REG;
    signal minstret    : data_type_reg_t := ZERO_REG;
    signal mhpmcounter : csrs_array_t(3 to 31) := (others => ZERO_REG);
    -- high
    signal mcycleh      : data_type_reg_t := ZERO_REG;
    signal minstreth    : data_type_reg_t := ZERO_REG;
    signal mhpmcounterh : csrs_array_t(3 to 31) := (others => ZERO_REG);

    -- machine counter setup
    signal mcountinhibit : data_type_reg_t := ZERO_REG;
    signal mhpmevent     : csrs_array_t(3 to 31) := (others => ZERO_REG);

    -- debug/trace registers (not implemented)
    -- debug mode registers (not implemented)

    constant MVENDORID_ADR  : csr_adr_type := X"F11";
    constant MARCHID_ADR    : csr_adr_type := X"F12";
    constant MIMPID_ADR     : csr_adr_type := X"F13";
    constant MHARTID_ADR    : csr_adr_type := X"F14";
    constant MCONFIGPTR_ADR : csr_adr_type := X"F15";
    constant MSTATUS_ADR    : csr_adr_type := X"300";
    constant MISA_ADR       : csr_adr_type := X"301";
    constant MIE_ADR        : csr_adr_type := X"304";
    constant MTVEC_ADR      : csr_adr_type := X"305";
    constant MSTATUSH_ADR   : csr_adr_type := X"310";
    constant MEPC_ADR       : csr_adr_type := X"341";
    constant MCAUSE_ADR     : csr_adr_type := X"342";

    constant MEDELEG_ADR        : csr_adr_type := X"302";
    constant MIDELEG_ADR        : csr_adr_type := X"303";
    constant MCOUNTEREN_ADR     : csr_adr_type := X"306";
    constant MSCRATCH_ADR       : csr_adr_type := X"340";
    constant MTVAL_ADR          : csr_adr_type := X"343";
    constant MIP_ADR            : csr_adr_type := X"344";
    constant MTINST_ADR         : csr_adr_type := X"34A";
    constant MTVAL2_ADR         : csr_adr_type := X"34B";
    constant MENVCFG_ADR        : csr_adr_type := X"30A";
    constant MENVCFGH_ADR       : csr_adr_type := X"31A";
    constant MSECCFG_ADR        : csr_adr_type := X"747";
    constant MSECCFGH_ADR       : csr_adr_type := X"757";
    constant MCYCLE_ADR         : csr_adr_type := X"B00";
    constant MINSTRET_ADR       : csr_adr_type := X"B02";
    constant MCYCLEH_ADR        : csr_adr_type := X"B80";
    constant MINSTRETH_ADR      : csr_adr_type := X"B82";
    constant MCOUNTINHIBIT_ADR  : csr_adr_type := X"320";
    constant UNALLOWED_ADR_1    : csr_adr_type := X"B01";
    constant UNALLOWED_ADR_2    : csr_adr_type := X"B81";
    constant UNALLOWED_ADR_3    : csr_adr_type := X"321";
    constant UNALLOWED_ADR_4    : csr_adr_type := X"322";
begin

    -- concurrent
    -- unimplemented read-only csrs
    mvendorid  <= ZERO_DATA;
    marchid    <= ZERO_DATA;
    mimpid     <= ZERO_DATA;
    mhartid    <= ZERO_DATA;
    mconfigptr <= ZERO_DATA;
    -- implemented read-only csr
    misa <= RV32IM;
    mstatush <= ZERO_DATA;

    -- do "forwarding" when wbtrapop is set
    trapop_out.mret <= trapop_reg.mret;
    trapop_out.mstatus <= mstatus.reg when wbtrapop.mstatus.write = '0' else wbtrapop.mstatus.data and MSTATUS_MASK;
    trapop_out.mie <= mie.reg;
    trapop_out.mip <= mip.reg when wbtrapop.mip.write = '0' else wbtrapop.mip.data and IMPLEMENTED_INTERRUPTS_MASK;
    trapop_out.mtvec <= mtvec.reg;
    trapop_out.int_vec <= trapop_reg.int_vec;
    trapop_out.exc_vec <= trapop_reg.exc_vec;

    -- synchronous
    sync : process(clk, res_n)
    begin
        if (res_n = '0') then
            trapop_reg <= TRAP_NOP;

            -- machine trap setup
            mstatus.reg <= ZERO_DATA;
            medeleg.reg <= ZERO_DATA;
            mideleg.reg <= ZERO_DATA;
            mie.reg <= ZERO_DATA;
            mtvec.reg <= ZERO_DATA;
            mcounteren.reg <= ZERO_DATA;

            -- machine trap handling
            mscratch.reg <= ZERO_DATA;
            mepc.reg <= ZERO_DATA;
            mcause.reg <= ZERO_DATA;
            mtval.reg <= ZERO_DATA;
            mip.reg <= ZERO_DATA;
            mtinst.reg <= ZERO_DATA;
            mtval2.reg <= ZERO_DATA;

            -- machine configuration
            menvcfg.reg <= ZERO_DATA;
            menvcfgh.reg <= ZERO_DATA;
            mseccfg.reg <= ZERO_DATA;
            mseccfgh.reg <= ZERO_DATA;

            -- machine memory protection
            for i in pmpcfg_range_t loop
                pmpcfg(i).reg <= ZERO_DATA;
            end loop;

            -- machine counters/timers
            mcycle.reg <= ZERO_DATA;
            mcycleh.reg <= ZERO_DATA;
            minstret.reg <= ZERO_DATA;
            minstreth.reg <= ZERO_DATA;
            for i in 3 to 31 loop
                mhpmcounter(i).reg <= ZERO_DATA;
                mhpmcounterh(i).reg <= ZERO_DATA;
            end loop;

            -- machine counter setup
            mcountinhibit.reg <= ZERO_DATA;
            for i in 3 to 31 loop
                mhpmevent(i).reg <= ZERO_DATA;
            end loop;
        elsif (rising_edge(clk)) then
            if (stall = '0') then
                trapop_reg <= trapop_in;

                -- machine trap setup
                mstatus.reg <= mstatus.regnext;
                medeleg.reg <= medeleg.regnext;
                mideleg.reg <= mideleg.regnext;
                mie.reg <= mie.regnext;
                mtvec.reg <= mtvec.regnext;
                mcounteren.reg <= mcounteren.regnext;

                -- machine trap handling
                mscratch.reg <= mscratch.regnext;
                mepc.reg <= mepc.regnext;
                mcause.reg <= mcause.regnext;
                mtval.reg <= mtval.regnext;
                mip.reg <= mip.regnext;
                mtinst.reg <= mtinst.regnext;
                mtval2.reg <= mtval2.regnext;

                -- machine configuration
                menvcfg.reg <= menvcfg.regnext;
                menvcfgh.reg <= menvcfgh.regnext;
                mseccfg.reg <= mseccfg.regnext;
                mseccfgh.reg <= mseccfgh.regnext;

                -- machine memory protection
                for i in pmpcfg_range_t loop
                    pmpcfg(i).reg <= pmpcfg(i).regnext;
                end loop;

                -- machine counters/timers
                mcycle.reg <= mcycle.regnext;
                mcycleh.reg <= mcycleh.regnext;
                minstret.reg <= minstret.regnext;
                minstreth.reg <= minstreth.regnext;
                for i in 3 to 31 loop
                    mhpmcounter(i).reg <= mhpmcounter(i).regnext;
                    mhpmcounterh(i).reg <= mhpmcounterh(i).regnext;
                end loop;

                -- machine counter setup
                mcountinhibit.reg <= mcountinhibit.regnext;
                for i in 3 to 31 loop
                    mhpmevent(i).reg <= mhpmevent(i).regnext;
                end loop;
            end if;
        end if;
    end process;

    async : process(all)
    begin
        -- machine trap setup
        mstatus.regnext <= mstatus.reg;
        medeleg.regnext <= medeleg.reg;
        mideleg.regnext <= mideleg.reg;
        mie.regnext <= mie.reg;
        mtvec.regnext <= mtvec.reg;
        mcounteren.regnext <= mcounteren.reg;

        -- machine trap handling
        mscratch.regnext <= mscratch.reg;
        mepc.regnext <= mepc.reg;
        mcause.regnext <= mcause.reg;
        mtval.regnext <= mtval.reg;
        mip.regnext <= mip.reg;
        mtinst.regnext <= mtinst.reg;
        mtval2.regnext <= mtval2.reg;

        -- machine configuration
        menvcfg.regnext <= menvcfg.reg;
        menvcfgh.regnext <= menvcfgh.reg;
        mseccfg.regnext <= mseccfg.reg;
        mseccfgh.regnext <= mseccfgh.reg;

        -- machine memory protection
        for i in pmpcfg_range_t loop
            pmpcfg(i).regnext <= pmpcfg(i).reg;
        end loop;

        -- machine counters/timers
        mcycle.regnext <= mcycle.reg;
        mcycleh.regnext <= mcycleh.reg;
        minstret.regnext <= minstret.reg;
        minstreth.regnext <= minstreth.reg;
        for i in 3 to 31 loop
            mhpmcounter(i).regnext <= mhpmcounter(i).reg;
            mhpmcounterh(i).regnext <= mhpmcounterh(i).reg;
        end loop;

        -- machine counter setup
        mcountinhibit.regnext <= mcountinhibit.reg;
        for i in 3 to 31 loop
            mhpmevent(i).regnext <= mhpmevent(i).reg;
        end loop;

        -- default assignment
        readdata <= (others => '0');
        -- only read/write on csr op
        if op /= CSR_NOP then
            -- emulating a memory for CSRs
            case csraddr is
                -- read-only (for this implementation)
                when MISA_ADR => readdata <= read_csr(misa, csrread);
                -- read-only
                when MHARTID_ADR => readdata <= read_csr(mhartid, csrread);
                -- read-only
                when MVENDORID_ADR => readdata <= read_csr(mvendorid, csrread);
                -- read-only
                when MARCHID_ADR => readdata <= read_csr(marchid, csrread);
                -- read-only
                when MIMPID_ADR => readdata <= read_csr(mimpid, csrread);
                -- read-only
                when MCONFIGPTR_ADR => readdata <= read_csr(mconfigptr, csrread);
                -- read-only
                when MSTATUSH_ADR => readdata <= read_csr(mstatush, csrread);
                when MSTATUS_ADR =>
                    readdata <= read_csr_with_wb(mstatus.reg, wbtrapop.mstatus.data, csrread, wbtrapop.mstatus.write) and MSTATUS_MASK;
                    mstatus.regnext <= write_csr(op, mstatus.reg, writedata, csrwrite) and MSTATUS_MASK;
                when MIE_ADR =>
                    -- only mie.MEIE, mie.MTIE and mie.MSIE non read-only zero
                    readdata <= read_csr(mie.reg, csrread) and IMPLEMENTED_INTERRUPTS_MASK;
                    mie.regnext <= write_csr(op, mie.reg, writedata, csrwrite) and IMPLEMENTED_INTERRUPTS_MASK;
                when MIP_ADR =>
                    -- only mip.MEIP, mip.MTIP and mip.MSIP non read-only zero
                    readdata <= read_csr_with_wb(mip.reg, wbtrapop.mip.data, csrread, wbtrapop.mip.write) and IMPLEMENTED_INTERRUPTS_MASK;
                    mip.regnext <= write_csr(op, mip.reg, writedata, csrwrite) and IMPLEMENTED_INTERRUPTS_MASK;
                when MTVEC_ADR =>
                    readdata <= read_csr(mtvec.reg, csrread);
                    mtvec.regnext <= write_csr(op, mtvec.reg, writedata, csrwrite);
                when MEPC_ADR =>
                    -- lower two bits are masked on read
                    readdata <= read_csr_with_wb(mepc.reg, wbtrapop.mepc.data, csrread, wbtrapop.mepc.write) and MEPC_MASK;
                    mepc.regnext <= write_csr(op, mepc.reg, writedata, csrwrite) and MEPC_MASK;
                when MCAUSE_ADR =>
                    readdata <= read_csr_with_wb(mcause.reg, wbtrapop.mcause.data, csrread, wbtrapop.mcause.write);
                    mcause.regnext <= write_csr(op, mcause.reg, writedata, csrwrite);
                -- unimplemented CSRs
                when MEDELEG_ADR => null;
                when MIDELEG_ADR => null;
                when MCOUNTEREN_ADR => null;
                when MSCRATCH_ADR => null;
                when MTVAL_ADR => null;
                when MTINST_ADR => null;
                when MTVAL2_ADR => null;
                when MENVCFG_ADR => null;
                when MENVCFGH_ADR => null;
                when MSECCFG_ADR => null;
                when MSECCFGH_ADR => null;
                when MCYCLE_ADR => null;
                when MINSTRET_ADR => null;
                when MCYCLEH_ADR => null;
                when MINSTRETH_ADR => null;
                when MCOUNTINHIBIT_ADR => null;
                -- unallowed addresses (TODO: exception?)
                when UNALLOWED_ADR_1 | UNALLOWED_ADR_2 | UNALLOWED_ADR_3 | UNALLOWED_ADR_4 => null;
                -- array types
                when others =>
                    -- don't care about last 4 bits
                    case csraddr(csraddr'left downto 4) is
                        -- pmpcfg[0-15]
                        when X"3A" => null;
                        -- pmpaddr[0-63]
                        when X"3B" | X"3C" | X"3D" | X"3E" => null;
                        -- mhpmcounter[3-31]
                        when X"B0" | X"B1" => null;
                        -- mhpmcounter[3-31]h
                        when X"B8" | X"B9" => null;
                        -- mhpmevent[3-31]
                        when X"32" | X"33" => null;
                        -- all the rest
                        when others => null;
                    end case;
            end case;
        end if;

        -- in case writeback signals an override of CSR values
        if wbtrapop.mstatus.write = '1' then
            mstatus_mie_next <= wbtrapop.mstatus.data(MS_MIE);
        end if;
        if wbtrapop.mcause.write = '1' then
            mcause.regnext <= wbtrapop.mcause.data;
        end if;
        if wbtrapop.mepc.write = '1' then
            mepc.regnext(31 downto PC_WIDTH) <= (others => '0');
            mepc.regnext(PC_WIDTH - 1 downto 0) <= wbtrapop.mepc.data(PC_WIDTH - 1 downto 0);
        end if;
        if wbtrapop.mip.write = '1' then
            mip.regnext <= wbtrapop.mip.data and IMPLEMENTED_INTERRUPTS_MASK;
        end if;
    end process;

end architecture;
