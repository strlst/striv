library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity muldiv is
	port (
            clk   : in std_logic;
            res_n : in std_logic;

            op    : in  muldiv_op_type;
            A, B  : in  data_type;

            R     : out data_type := (others => '0');
            busy  : out std_logic
	);
end muldiv;

architecture rtl of muldiv is
    signal mul : std_logic_vector(63 downto 0);
    signal div : std_logic_vector(31 downto 0);
    signal remainder : std_logic_vector(31 downto 0);

    signal R_reg      : data_type;
    signal R_reg_next : data_type;
    
    signal cycle_cnt      : integer range 0 to 32 := 0;
    signal cycle_cnt_next : integer range 0 to 32 := 0;

    type fsm_state_t is (IDLE, STATE_MUL, STATE_DIV, STATE_DONE);
    signal fsm_state      : fsm_state_t := IDLE;
    signal fsm_state_next : fsm_state_t;

    constant ZERO    : std_logic_vector(31 downto 0) := (others => '0');
    constant ZERO_31 : std_logic_vector(30 downto 0) := (others => '0');
    constant NEG_ONE : std_logic_vector(31 downto 0) := (others => '1');
    constant XLEN    : integer := 32;
begin
    R <= R_reg;

    sync : process(clk, res_n)
    begin
        if res_n = '0' then
            R_reg <= (others => '0');
            cycle_cnt <= 0;
            fsm_state <= IDLE;
        elsif rising_edge(clk) then
            R_reg <= R_reg_next;
            cycle_cnt <= cycle_cnt_next;
            fsm_state <= fsm_state_next;
        end if;
    end process;

    async : process(all)
        variable limit : integer := 32;
    begin
        fsm_state_next <= fsm_state;
        cycle_cnt_next <= cycle_cnt;
        busy <= '0';
        R_reg_next <= R_reg;

        case fsm_state is
            when IDLE =>
                case op is
                    when MULDIV_NOP => null;
                    when MULDIV_MUL | MULDIV_MULH | MULDIV_MULHSU | MULDIV_MULHU =>
                        fsm_state_next <= STATE_MUL;
                        cycle_cnt_next <= 0;
                        busy <= '1';
                    when MULDIV_DIV | MULDIV_DIVU | MULDIV_REM | MULDIV_REMU =>
                        fsm_state_next <= STATE_DIV;
                        cycle_cnt_next <= 0;
                        busy <= '1';
                end case;
            when STATE_MUL =>
                busy <= '1';
                limit := 32;
                if cycle_cnt >= limit then
                    fsm_state_next <= STATE_DONE;
                    -- only latch onto result once it is computed
                    case op is
                        when MULDIV_MUL =>
                            R_reg_next <= mul(31 downto 0);
                        when MULDIV_MULH =>
                            R_reg_next <= mul(63 downto 32);
                        when MULDIV_MULHSU =>
                            R_reg_next <= mul(63 downto 32);
                        when MULDIV_MULHU =>
                            R_reg_next <= mul(63 downto 32);
                        when others => null;
                    end case;
                else
                    cycle_cnt_next <= cycle_cnt + 1;
                end if;
            when STATE_DIV =>
                busy <= '1';
                limit := 32;
                if cycle_cnt >= limit then
                    fsm_state_next <= STATE_DONE;
                    case op is
                        when MULDIV_DIV =>
                            R_reg_next <= div;
                        when MULDIV_DIVU =>
                            R_reg_next <= div;
                        when MULDIV_REM =>
                            R_reg_next <= remainder;
                        when MULDIV_REMU =>
                            R_reg_next <= remainder;
                        when others => null;
                    end case;
                else
                    cycle_cnt_next <= cycle_cnt + 1;
                end if;
            when STATE_DONE =>
                busy <= '0';
                fsm_state_next <= IDLE;
        end case;
    end process;

    opcomp : process(all)
        variable mul_extended : std_logic_vector(65 downto 0);
    begin
        mul <= (others => '0');
        div <= (others => '0');
        remainder <= (others => '0');

        case op is
            when MULDIV_NOP => null;
            when MULDIV_MUL =>
                mul <= std_logic_vector(signed(A) * signed(B));
            when MULDIV_MULH =>
                mul <= std_logic_vector(signed(A) * signed(B));
            when MULDIV_MULHSU =>
                -- solved using a variable to fix awkwardness occuring during
                -- a multiplication of a signed and an unsigned
                mul_extended := std_logic_vector(signed(A(31) & A) * signed('0' & B(31 downto 0)));
                -- realistically, (63 downto 0) is the real range here
                mul <= mul_extended(63 downto 0);
            when MULDIV_MULHU =>
                mul <= std_logic_vector(unsigned(A) * unsigned(B));
            when MULDIV_DIV =>
                case B is
                    -- all zero case (division by 0!)
                    when ZERO =>
                        -- all 1's equals -1 in 2's complement
                        div <= NEG_ONE;
                    when others =>
                        -- -2**(XLEN - 1) divided by -1 (special case!)
                        if A(30 downto 0) = ZERO_31 and A(31) = '1' and B = NEG_ONE then
                            -- result is -2**(XLEN - 1), which is A
                            div <= A;
                        else
                            -- no special cases
                            div <= std_logic_vector(signed(A) / signed(B));
                        end if;
                end case;
            when MULDIV_DIVU =>
                case B is
                    -- all zero case (division by 0!)
                    when ZERO =>
                        -- 2**XLEN - 1 equals all 1's for unsigned numbers
                        div <= NEG_ONE;
                    when others =>
                        div <= std_logic_vector(unsigned(A) / unsigned(B));
                end case;
            when MULDIV_REM =>
                case B is
                    -- all zero case (division by 0!)
                    when ZERO =>
                        remainder <= A;
                    when others =>
                        -- -2**(XLEN - 1) divided by -1 (special case!)
                        if (A(30 downto 0) = ZERO_31 and A(31) = '1' and B = NEG_ONE) then
                            remainder <= ZERO;
                        else
                            -- dividend = divisor * quotient + remainder
                            -- quotient = (dividend - remainder) / divisor
                            -- rem takes the sign of A instead of B (mod is the other way around)
                            remainder <= std_logic_vector(signed(A) rem signed(B));
                        end if;
                end case;
            when MULDIV_REMU =>
                case B is
                    -- all zero case (division by 0!)
                    when ZERO =>
                        remainder <= A;
                    when others =>
                        remainder <= std_logic_vector(unsigned(A) rem unsigned(B));
                end case;
        end case;
    end process;
end architecture;
