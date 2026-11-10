library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity muldiv2 is
	port (
            clk   : in std_logic;
            res_n : in std_logic;

            op    : in  muldiv_op_type;
            A, B  : in  data_type;

            R     : out data_type := (others => '0');
            busy  : out std_logic;
            start : in std_logic
	);
end muldiv2;

architecture rtl of muldiv2 is
    signal div : std_logic_vector(31 downto 0);

    signal R_reg      : data_type;
    signal R_reg_next : data_type;
    
    signal A_reg      : data_type;
    signal A_reg_next : data_type;
    
    signal B_reg      : data_type;
    signal B_reg_next : data_type;
    
    signal intdiv_start : std_logic;
    signal intdiv_valid : std_logic;

    type fsm_state_t is (IDLE, STATE_START, STATE_MUL, STATE_START_DIV, STATE_DIV);
    signal fsm_state      : fsm_state_t := IDLE;
    signal fsm_state_next : fsm_state_t;

    constant ZERO    : std_logic_vector(31 downto 0) := (others => '0');
    constant ZERO_31 : std_logic_vector(30 downto 0) := (others => '0');
    constant NEG_ONE : std_logic_vector(31 downto 0) := (others => '1');
    constant XLEN    : integer := 32;
begin
    R <= R_reg;

    intdiv_inst : entity work.intdiv
    port map (
        clk   => clk,
        res_n => res_n,

        op       => op,
        dividend => A_reg,
        divisor  => B_reg,

        start => intdiv_start,

        result => div,
        valid  => intdiv_valid
    );

    sync : process(clk, res_n)
    begin
        if res_n = '0' then
            fsm_state <= IDLE;
            R_reg <= (others => '0');
            A_reg <= (others => '0');
            B_reg <= (others => '0');
        elsif rising_edge(clk) then
            fsm_state <= fsm_state_next;
            R_reg <= R_reg_next;
            A_reg <= A_reg_next;
            B_reg <= B_reg_next;
        end if;
    end process;

    async : process(all)
        variable mul : std_logic_vector(63 downto 0) := (others => '0');
        variable mul_extended : std_logic_vector(65 downto 0);
    begin
        fsm_state_next <= fsm_state;
        R_reg_next <= R_reg;
        A_reg_next <= A_reg;
        B_reg_next <= B_reg;
        intdiv_start <= '0';
        busy <= '1';

        case fsm_state is
            when IDLE =>
                busy <= '0';
            when STATE_START =>
                A_reg_next <= A;
                B_reg_next <= B;
                case op is
                    when MULDIV_NOP => fsm_state_next <= IDLE;
                    when MULDIV_MUL | MULDIV_MULH | MULDIV_MULHSU | MULDIV_MULHU =>
                        fsm_state_next <= STATE_MUL;
                    when MULDIV_DIV | MULDIV_DIVU | MULDIV_REM | MULDIV_REMU =>
                        fsm_state_next <= STATE_START_DIV;
                end case;
            when STATE_MUL =>
                fsm_state_next <= IDLE;
                -- only latch onto result once it is computed
                case op is
                    when MULDIV_MUL =>
                        mul := std_logic_vector(signed(A_reg) * signed(B_reg));
                        R_reg_next <= mul(31 downto 0);
                    when MULDIV_MULH =>
                        mul := std_logic_vector(signed(A_reg) * signed(B_reg));
                        R_reg_next <= mul(63 downto 32);
                    when MULDIV_MULHSU =>
                        -- solved using a variable to fix awkwardness occuring during
                        -- a multiplication of a signed and an unsigned
                        mul_extended := std_logic_vector(signed(A_reg(31) & A_reg) * signed('0' & B_reg(31 downto 0)));
                        -- realistically, (63 downto 0) is the real range here
                        mul := mul_extended(63 downto 0);
                        R_reg_next <= mul(63 downto 32);
                    when MULDIV_MULHU =>
                        mul := std_logic_vector(unsigned(A_reg) * unsigned(B_reg));
                        R_reg_next <= mul(63 downto 32);
                    when others => null;
                end case;
            when STATE_START_DIV =>
                fsm_state_next <= STATE_DIV;
                intdiv_start <= '1';
            when STATE_DIV =>
                if intdiv_valid = '1' then
                    R_reg_next <= div;
                    fsm_state_next <= IDLE;
                end if;
        end case;
        if start = '1' then
            fsm_state_next <= STATE_START;
        end if;
    end process;

end architecture;
