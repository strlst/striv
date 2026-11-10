library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity clint is
    port (
        clk     : in std_logic;
        res_n   : in std_logic;
        ext_irq : in std_logic;
        tim_irq : in std_logic;
        int_vec : out int_vec_type
    );
end clint;

architecture rtl of clint is
    type fsm_state_t is (IDLE, PULSE, ACTIVE);
    constant INITIAL_STATE : fsm_state_t := IDLE;

    signal ext_irq_state, ext_irq_state_next : fsm_state_t;
    signal tim_irq_state, tim_irq_state_next : fsm_state_t;

    signal ext_irq_reg : std_logic;
    signal tim_irq_reg : std_logic;
begin
    -- synchronous
    sync : process(clk, res_n)
    begin
        if (res_n = '0') then
            ext_irq_state <= INITIAL_STATE;
            ext_irq_reg <= '0';
            tim_irq_state <= INITIAL_STATE;
            tim_irq_reg <= '0';
        elsif (rising_edge(clk)) then
            ext_irq_state <= ext_irq_state_next;
            ext_irq_reg <= ext_irq;
            tim_irq_state <= tim_irq_state_next;
            tim_irq_reg <= tim_irq;
        end if;
    end process;

    async : process(all)
    begin
        -- default assignments
        ext_irq_state_next <= ext_irq_state;
        tim_irq_state_next <= tim_irq_state;
        int_vec <= (others => '0');

        -- external interrupt generation
        case ext_irq_state is
            when IDLE =>
                if ext_irq = '1' and ext_irq_reg = '0' then
                    ext_irq_state_next <= PULSE;
                end if;
            when PULSE =>
                ext_irq_state_next <= ACTIVE;
                int_vec(INT_CODE_M_EXTERNAL) <= '1';
            when ACTIVE =>
                if ext_irq = '0' and ext_irq_reg = '1' then
                    ext_irq_state_next <= IDLE;
                end if;
        end case;

        -- timer interrupt generation
        case tim_irq_state is
            when IDLE =>
                if tim_irq = '1' and tim_irq_reg = '0' then
                    tim_irq_state_next <= PULSE;
                end if;
            when PULSE =>
                tim_irq_state_next <= ACTIVE;
                int_vec(INT_CODE_M_TIMER) <= '1';
            when ACTIVE =>
                if tim_irq = '0' and tim_irq_reg = '1' then
                    tim_irq_state_next <= IDLE;
                end if;
        end case;

        -- possibly software interrupt generation via peripheral memory-mapped register?
    end process;

end architecture;
