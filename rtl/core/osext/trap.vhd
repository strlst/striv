library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity trap is
    port (
        -- from MEM
        enable   : in  std_logic;
        trapop   : in  trap_op_type;
        pc_in    : in  pc_type;

        -- to FETCH/CTRL
        trap     : out std_logic;
        pc_out   : out pc_type;

        -- to WB
        wbtrapop : out wb_trap_op_type
    );
end trap;

architecture rtl of trap is
    signal raise_trap : std_logic := '0';

    signal raise_exc_illegal_instr : std_logic := '0';
    signal raise_exc_breakpoint : std_logic := '0';
    signal raise_exc_load_misaligned : std_logic := '0';
    signal raise_exc_store_misaligned : std_logic := '0';
    signal raise_exc_m_env_call : std_logic := '0';
    signal raise_int_m_software : std_logic := '0';
    signal raise_int_m_timer : std_logic := '0';
    signal raise_int_m_external : std_logic := '0';

    -- trapop.mstatus
    alias mstatus_mie : std_logic is trapop.mstatus(MS_MIE);

    -- trapop.mie (msie, mtie, meie)
    alias mie_m_software : std_logic is trapop.mie(INT_CODE_M_SOFTWARE);
    alias mie_m_timer : std_logic is trapop.mie(INT_CODE_M_TIMER);
    alias mie_m_external : std_logic is trapop.mie(INT_CODE_M_EXTERNAL);

    -- trapop.mip (msip, mtip, meip)
    alias mip_m_external : std_logic is trapop.mip(INT_CODE_M_EXTERNAL);
    alias mip_m_timer : std_logic is trapop.mip(INT_CODE_M_TIMER);
    alias mip_m_software : std_logic is trapop.mip(INT_CODE_M_SOFTWARE);

    -- trapop.mtvec
    alias mtvec_mode : std_logic_vector(1 downto 0) is trapop.mtvec(1 downto 0);

    -- trapop.exc_vec
    alias exc_illegal_instr : std_logic is trapop.exc_vec(EXC_CODE_ILLEGAL_INSTR);
    alias exc_breakpoint : std_logic is trapop.exc_vec(EXC_CODE_BREAKPOINT);
    alias exc_load_misaligned : std_logic is trapop.exc_vec(EXC_CODE_LOAD_MISALIGNED);
    alias exc_store_misaligned : std_logic is trapop.exc_vec(EXC_CODE_STORE_MISALIGNED);
    alias exc_m_env_call : std_logic is trapop.exc_vec(EXC_CODE_M_ENV_CALL);

    -- trapop.int_vec
    alias int_m_external : std_logic is trapop.int_vec(INT_CODE_M_EXTERNAL);
    alias int_m_timer : std_logic is trapop.int_vec(INT_CODE_M_TIMER);
    alias int_m_software : std_logic is trapop.int_vec(INT_CODE_M_SOFTWARE);

begin
    -- outwards signal, high when trap is caused
    trap <= raise_trap;

    -- signal for checks whether any trap was caused at all
    raise_trap <=
        raise_exc_illegal_instr or
        raise_exc_breakpoint or
        raise_exc_load_misaligned or
        raise_exc_store_misaligned or
        raise_exc_m_env_call or
        raise_int_m_external or
        raise_int_m_timer or
        raise_int_m_software;

    -- exception signals
    -- NOTE: we ignore exceptions and interrupts while enabled
    raise_exc_illegal_instr    <= exc_illegal_instr and enable;
    raise_exc_breakpoint       <= exc_breakpoint and enable;
    raise_exc_load_misaligned  <= exc_load_misaligned and enable;
    raise_exc_store_misaligned <= exc_store_misaligned and enable;
    raise_exc_m_env_call       <= exc_m_env_call and enable;

    -- interrupt signals
    -- either an interrupt is caused or it is pending (no arbitration)
    -- NOTE: we ignore disabled interrupts while they are disabled or if interrupts are globally disabled
    raise_int_m_external <= mstatus_mie and mie_m_external and (int_m_external or mip_m_external) and enable;
    raise_int_m_timer <= mstatus_mie and mie_m_timer and (int_m_timer or mip_m_timer) and enable;
    raise_int_m_software <= mstatus_mie and mie_m_software and (int_m_software or mip_m_software) and enable;

    async : process(all)
        variable base : pc_type := (others => '0');
        variable cause : unsigned(3 downto 0) := "0000";
        variable choose_exception : boolean := false;
        variable choose_int_m_software : boolean := false;
        variable choose_int_m_external : boolean := false;
        variable choose_int_m_timer : boolean := false;
    begin
        -- trap_pc takes the address stored in mtvec (disregarding high bits) with two masked lower bits
        base := trapop.mtvec(pc_type'high downto 2) & "00";

        -- pc_out is set either to mtvec base or mtvec base + cause offset, depending on mode
        -- default assignment to only base
        pc_out <= base;

        -- machine status global interrupt enable register bit
        -- represents whether or not pipeline is currently trapped for this implementation
        -- default assignment to all original mstatus bits
        wbtrapop.mstatus.data <= trapop.mstatus;
        wbtrapop.mstatus.write <= '0';
        -- when enabled: raise_trap needs to go high for mie bit to go low
        -- when disabled: mret needs to go high for mie bit to go high again
        if mstatus_mie = '1' then
            wbtrapop.mstatus.data(MS_MIE) <= not raise_trap;
            wbtrapop.mstatus.write <= raise_trap;
        else
            wbtrapop.mstatus.data(MS_MIE) <= trapop.mret;
            wbtrapop.mstatus.write <= trapop.mret;
        end if;

        -- default assignment
        -- machine interrupt pending register
        wbtrapop.mip.data <= trapop.mip;
        -- mip needs to be handled separately, because a mip write-back can happen even without a trap
        -- a mip write-back occurs when one of the bits is toggled
        wbtrapop.mip.write <= '0';

        -- machine cause register
        -- arbitrate vectors and decide what course of action to take based on arbitration
        -- when we don't choose an exception but choose an interrupt, the highest bit should be set
        -- the rest of the bits encode the numeric value of the specific cause
        wbtrapop.mcause.data <= (others => '0');
        wbtrapop.mcause.write <= '0';

        -- machine exception program counter register
        -- set new value by taking the current instruction
        -- NOTE: this overrides any writes by CSR instructions, which is correct,
        --       because those writes happen in the execute stage, while exceptions
        --       are passed on to the memory stage, so when a part of the exception
        --       vector goes high, there has already been an exception previously
        wbtrapop.mepc.data <= (others => '0');
        wbtrapop.mepc.write <= '0';

        choose_exception := false;
        choose_int_m_software := false;
        choose_int_m_external := false;
        choose_int_m_timer := false;
        -- ifs encode interrupt priorities
        if raise_exc_illegal_instr = '1' then
            cause := to_unsigned(EXC_CODE_ILLEGAL_INSTR, 4);
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(EXC_CODE_ILLEGAL_INSTR, 31));
            wbtrapop.mcause.write <= '1';
            -- avoid trashing valid mepc value when traps are fired in rapid succession
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_exception := true;
        elsif raise_exc_breakpoint = '1' then
            cause := to_unsigned(EXC_CODE_BREAKPOINT, 4);
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(EXC_CODE_BREAKPOINT, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_exception := true;
        elsif raise_exc_load_misaligned = '1' then
            cause := to_unsigned(EXC_CODE_LOAD_MISALIGNED, 4);
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(EXC_CODE_LOAD_MISALIGNED, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_exception := true;
        elsif raise_exc_store_misaligned = '1' then
            cause := to_unsigned(EXC_CODE_STORE_MISALIGNED, 4);
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(EXC_CODE_STORE_MISALIGNED, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_exception := true;
        elsif raise_exc_m_env_call = '1' then
            cause := to_unsigned(EXC_CODE_M_ENV_CALL, 4);
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(EXC_CODE_M_ENV_CALL, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_exception := true;
        elsif raise_int_m_software = '1' then
            cause := to_unsigned(INT_CODE_M_SOFTWARE, 4);
            -- choosing an interrupt that is pending causes the pending bit to be cleared
            wbtrapop.mip.data(INT_CODE_M_SOFTWARE) <= '0';
            wbtrapop.mip.write <= trapop.mip(INT_CODE_M_SOFTWARE);
            wbtrapop.mcause.data(data_type'high) <= '1';
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(INT_CODE_M_SOFTWARE, 31));
            wbtrapop.mcause.write <= '1';
            -- override mepc with next instruction in case of software interrupt (prevent endless looping)
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_int_m_software := true;
        elsif raise_int_m_external = '1' then
            cause := to_unsigned(INT_CODE_M_EXTERNAL, 4);
            wbtrapop.mip.data(INT_CODE_M_EXTERNAL) <= '0';
            wbtrapop.mip.write <= trapop.mip(INT_CODE_M_EXTERNAL);
            wbtrapop.mcause.data(data_type'high) <= '1';
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(INT_CODE_M_EXTERNAL, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_int_m_external := true;
        elsif raise_int_m_timer = '1' then
            cause := to_unsigned(INT_CODE_M_TIMER, 4);
            wbtrapop.mip.data(INT_CODE_M_TIMER) <= '0';
            wbtrapop.mip.write <= trapop.mip(INT_CODE_M_TIMER);
            wbtrapop.mcause.data(data_type'high) <= '1';
            wbtrapop.mcause.data(data_type'high - 1 downto 0) <= std_logic_vector(to_unsigned(INT_CODE_M_TIMER, 31));
            wbtrapop.mcause.write <= '1';
            wbtrapop.mepc.data(pc_type'high downto pc_type'low) <= pc_in;
            wbtrapop.mepc.write <= '1';
            choose_int_m_timer := true;
        else
            -- should not happen
            cause := to_unsigned(0, 4);
        end if;

        -- in case of vectored mode
        -- NOTE: mtvec_mode should be either 00 or 01, but the remaining cases are not checked
        -- NOTE: vector table is only used for interrupts! exceptions trap to base address
        if mtvec_mode = "01" and choose_exception = false then
            pc_out <= std_logic_vector(unsigned(base) + (cause * 4));
        end if;

        -- an interrupt that is not chosen but triggered, it becomes pending
        -- but only overwrite mip if there is a state change
        if choose_int_m_software = false and int_m_software = '1' then
            wbtrapop.mip.data(INT_CODE_M_SOFTWARE) <= '1';
            wbtrapop.mip.write <= not trapop.mip(INT_CODE_M_SOFTWARE);
        end if;
        if choose_int_m_external = false and int_m_external = '1' then
            wbtrapop.mip.data(INT_CODE_M_EXTERNAL) <= '1';
            wbtrapop.mip.write <= not trapop.mip(INT_CODE_M_EXTERNAL);
        end if;
        if choose_int_m_timer = false and int_m_timer = '1' then
            wbtrapop.mip.data(INT_CODE_M_TIMER) <= '1';
            wbtrapop.mip.write <= not trapop.mip(INT_CODE_M_TIMER);
        end if;
    end process;
end architecture;
