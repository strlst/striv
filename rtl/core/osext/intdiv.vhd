library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity intdiv is
    port (
        clk   : in std_logic;
        res_n : in std_logic;

        op       : in  muldiv_op_type;
        dividend : in  data_type;
        divisor  : in  data_type;

        start : in std_logic;

        result : out data_type := (others => '0');
        valid  : out std_logic
    );
end intdiv;

architecture rtl of intdiv is
    type fsm_state_t is (IDLE, STATE_START, INFLIGHT, HANDLE_SIGN, DONE);
    signal fsm_state      : fsm_state_t := IDLE;
    signal fsm_state_next : fsm_state_t;
    
    constant ZERO       : std_logic_vector(31 downto 0) := (others => '0');
    constant ZERO_31    : std_logic_vector(30 downto 0) := (others => '0');
    constant ONE        : std_logic_vector(31 downto 0) := (0 => '1', others => '0');
    constant INT_MIN    : std_logic_vector(31 downto 0) := (31 => '1', others => '0');
    constant NEG_ONE    : std_logic_vector(31 downto 0) := (others => '1');
    constant UZERO      : unsigned(31 downto 0) := unsigned(ZERO);
    constant XLEN       : integer := 32;

    signal result_reg      : data_type := ZERO;
    signal result_reg_next : data_type := ZERO;
    
    signal op_reg      : muldiv_op_type;
    signal op_reg_next : muldiv_op_type;
    
    signal quotient_reg       : unsigned(31 downto 0) := UZERO;
    signal quotient_reg_next  : unsigned(31 downto 0) := UZERO;
    signal remainder_reg      : unsigned(31 downto 0) := UZERO;
    signal remainder_reg_next : unsigned(31 downto 0) := UZERO;

    signal dividend_reg      : unsigned(31 downto 0) := UZERO;
    signal dividend_reg_next : unsigned(31 downto 0) := UZERO;
    signal divisor_reg       : unsigned(31 downto 0) := UZERO;
    signal divisor_reg_next  : unsigned(31 downto 0) := UZERO;

    signal sign_reg      : std_logic := '0';
    signal sign_reg_next : std_logic := '0';

    signal index_reg      : integer range 0 to 31 := 0;
    signal index_reg_next : integer range 0 to 31 := 0;
    
begin

    result <= result_reg;
    
    sync : process(clk, res_n)
    begin
        if res_n = '0' then
            fsm_state <= IDLE;

            result_reg <= ZERO;

            quotient_reg <= UZERO;
            remainder_reg <= UZERO;

            dividend_reg <= UZERO;
            divisor_reg <= UZERO;

            sign_reg <= '0';

            index_reg <= 0;
        elsif rising_edge(clk) then
            fsm_state <= fsm_state_next;

            result_reg <= result_reg_next;

            quotient_reg <= quotient_reg_next;
            remainder_reg <= remainder_reg_next;

            dividend_reg <= dividend_reg_next;
            divisor_reg <= divisor_reg_next;

            sign_reg <= sign_reg_next;

            index_reg <= index_reg_next;
            
            op_reg <= op_reg_next;
        end if;
    end process;

    async : process(all)
        variable shifted_remainder : data_type := (others => '0');
    begin
        -- default assignments
        fsm_state_next <= fsm_state;

        result_reg_next <= result_reg;

        quotient_reg_next <= quotient_reg;
        remainder_reg_next <= remainder_reg;

        dividend_reg_next <= dividend_reg;
        divisor_reg_next <= divisor_reg;

        sign_reg_next <= sign_reg;

        index_reg_next <= index_reg;
        
        op_reg_next <= op_reg;

        valid <= '0';

        case fsm_state is
            when IDLE =>
                null;
            when STATE_START =>
                -- fsm next state logic
                op_reg_next <= op;
                case op is
                    when MULDIV_DIV | MULDIV_DIVU =>
                        fsm_state_next <= DONE;
                        -- handle O(1) cases in IDLE state
                        case divisor is
                            -- return -1 as 2's complement number
                            when ZERO =>
                                result_reg_next <= NEG_ONE;
                            -- short-circuit computation
                            when ONE =>
                                result_reg_next <= dividend;
                            -- short-circuit computation
                            when NEG_ONE =>
                                if (op = MULDIV_DIV) then
                                    if (dividend = INT_MIN) then
                                        result_reg_next <= INT_MIN;
                                    else
                                        result_reg_next <= std_logic_vector(-signed(dividend));
                                    end if;
                                else
                                    if (dividend = NEG_ONE) then
                                        result_reg_next <= ONE;
                                    else
                                        result_reg_next <= ZERO;
                                    end if;
                                end if;
                            when others =>
                                fsm_state_next <= INFLIGHT;
                                -- reset result collectors
                                quotient_reg_next <= UZERO;
                                remainder_reg_next <= UZERO;
                        end case;
                    when MULDIV_REM | MULDIV_REMU =>
                        fsm_state_next <= DONE;
                        -- same as above
                        case divisor is
                            when ZERO =>
                                -- just take dividend
                                result_reg_next <= dividend;
                            when NEG_ONE =>
                                if (op = MULDIV_REM and dividend(30 downto 0) = ZERO_31 and dividend(31) = '1') then
                                    result_reg_next <= ZERO;
                                else
                                    result_reg_next <= dividend;
                                end if;
                            when others =>
                                fsm_state_next <= INFLIGHT;
                                -- reset result collectors
                                quotient_reg_next <= UZERO;
                                remainder_reg_next <= UZERO;
                        end case;
                    -- does not concern intdiv unit
                    when MULDIV_NOP | MULDIV_MUL | MULDIV_MULH | MULDIV_MULHSU | MULDIV_MULHU => null;
                    -- should not happen!
                    when others => null;
                end case;

                -- sign bit assignment
                if (op = MULDIV_DIV) then
                    sign_reg_next <= dividend(31) xor divisor(31);
                elsif (op = MULDIV_REM) then
                    sign_reg_next <= dividend(31);
                end if;

                -- operand assignment logic in preparation for next state
                case op is
                    when MULDIV_DIVU | MULDIV_REMU =>
                        dividend_reg_next <= unsigned(dividend);
                        divisor_reg_next <= unsigned(divisor);
                        index_reg_next <= 31;
                    when MULDIV_DIV | MULDIV_REM =>
                        dividend_reg_next <= unsigned(abs(signed(dividend(31 downto 0))));
                        divisor_reg_next <= unsigned(abs(signed(divisor(31 downto 0))));
                        index_reg_next <= 30;
                    when others => null;
                end case;
            when INFLIGHT =>
                -- binary integer long division loop
                shifted_remainder := std_logic_vector(remainder_reg(30 downto 0)) & std_logic(dividend_reg(index_reg));
                if (unsigned(shifted_remainder) >= divisor_reg) then
                    remainder_reg_next <= unsigned(shifted_remainder) - divisor_reg;
                    quotient_reg_next(index_reg) <= '1';
                else
                    remainder_reg_next <= unsigned(shifted_remainder);
                end if;

                if index_reg = 0 then
                    fsm_state_next <= HANDLE_SIGN;
                else
                    index_reg_next <= index_reg - 1;
                end if;
            when HANDLE_SIGN =>
                fsm_state_next <= DONE;
                case op_reg is
                    when MULDIV_DIV =>
                        if (quotient_reg /= 0) then
                            if sign_reg = '1' then
                                result_reg_next <= std_logic_vector(-signed(std_logic_vector(quotient_reg(31 downto 0))));
                            else
                                result_reg_next <= sign_reg & std_logic_vector(quotient_reg(30 downto 0));
                            end if;
                        else
                            result_reg_next <= std_logic_vector(quotient_reg);
                        end if;
                    when MULDIV_DIVU =>
                        result_reg_next <= std_logic_vector(quotient_reg);
                    when MULDIV_REM =>
                        if (remainder_reg /= 0) then
                            if sign_reg = '1' then
                                result_reg_next <= std_logic_vector(-signed(std_logic_vector(remainder_reg(31 downto 0))));
                            else
                                result_reg_next <= sign_reg & std_logic_vector(remainder_reg(30 downto 0));
                            end if;
                        else
                            result_reg_next <= std_logic_vector(remainder_reg);
                        end if;
                    when MULDIV_REMU =>
                        result_reg_next <= std_logic_vector(remainder_reg);
                    -- should be impossible
                    when others => null;
                end case;
            when DONE =>
                fsm_state_next <= IDLE;
                valid <= '1';
        end case;
        if start = '1' then
            fsm_state_next <= STATE_START;
        end if;
    end process;
end architecture;
