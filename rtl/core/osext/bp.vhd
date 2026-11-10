library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;

entity bp is
    generic (
        USE_BP : boolean := true
    );
    port (
        clk   : in std_logic;
        res_n : in std_logic;

        pc_fetch           : in pc_type;
        instr_packet       : in instr_type;
        mispredicted       : in std_logic;
        mispredicted_valid : in std_logic;
            
        pc_predicted : out pc_type;
        prediction   : out std_logic
    );
end bp;

architecture rtl of bp is
    constant OPC_BRANCH : std_logic_vector(6 downto 0) := "1100011";
    constant OPC_JAL : std_logic_vector(6 downto 0) := "1101111";

    type fsm_state_t is (TAKEN_STRONG, TAKEN_WEAK, NOT_TAKEN_WEAK, NOT_TAKEN_STRONG);
    constant INITIAL_STATE : fsm_state_t := TAKEN_WEAK;
    signal fsm_state       : fsm_state_t := INITIAL_STATE;
    signal fsm_state_next  : fsm_state_t;

    signal imm_b, imm_j : data_type := (others => '0');
begin
    -- decode instr imm (B type)
    imm_b <= (12 to 31 => instr_packet(31)) & instr_packet(7) & instr_packet(30 downto 25) & instr_packet(11 downto 8) & '0';
    imm_j <= (20 to 31 => instr_packet(31)) & instr_packet(19 downto 12) & instr_packet(20) & instr_packet(30 downto 25) & instr_packet(24 downto 21) & '0';

    -- make similar calculation for branch target compared to exec
    pccomp : process(all)
        variable predict_jump : boolean;
        variable predict_branch : boolean;
    begin
        prediction <= '0';
        pc_predicted <= std_logic_vector(unsigned(pc_fetch) + 4);
        predict_jump   :=  (instr_packet(6 downto 0) = OPC_JAL);
        predict_branch := ((instr_packet(6 downto 0) = OPC_BRANCH) and ((fsm_state = TAKEN_STRONG) or (fsm_state = TAKEN_WEAK)));
        if (predict_jump) then
            prediction <= '1';
            -- use j format for immediate value
            pc_predicted <= to_pc_type(std_logic_vector(signed(pc_fetch) + signed(imm_j)));
        elsif (predict_branch) then
            prediction <= '1';
            -- use b format for immediate value
            pc_predicted <= to_pc_type(std_logic_vector(signed(pc_fetch) + signed(imm_b)));
        end if;
    end process;

    sync : process(clk, res_n)
    begin
        if res_n = '0' then
            if (USE_BP) then
                fsm_state <= INITIAL_STATE;
            else
                fsm_state <= NOT_TAKEN_STRONG;
            end if;
        elsif rising_edge(clk) then
            if (USE_BP) then
                fsm_state <= fsm_state_next;
            else
                fsm_state <= NOT_TAKEN_STRONG;
            end if;
        end if;
    end process;

    fsmcomp : process(all) 
    begin
        -- default assignments
        fsm_state_next <= fsm_state;

        -- 2-bit predictor FSM
        -- output static prediction according to state
        -- take pred results and change state (state update)
        case fsm_state is
            when TAKEN_STRONG =>
                if (mispredicted_valid = '1' and mispredicted = '1') then
                    fsm_state_next <= TAKEN_WEAK;
                end if;
            when TAKEN_WEAK =>
                if (mispredicted_valid = '1' and mispredicted = '0') then
                    fsm_state_next <= TAKEN_STRONG;
                elsif (mispredicted_valid = '1' and mispredicted = '1') then
                    fsm_state_next <= NOT_TAKEN_WEAK;
                end if;
            when NOT_TAKEN_WEAK =>
                if (mispredicted_valid = '1' and mispredicted = '1') then
                    fsm_state_next <= TAKEN_WEAK;
                elsif (mispredicted_valid = '1' and mispredicted = '0') then
                    fsm_state_next <= NOT_TAKEN_STRONG;
                end if;
            when NOT_TAKEN_STRONG =>
                if (mispredicted_valid = '1' and mispredicted = '1') then
                    fsm_state_next <= NOT_TAKEN_WEAK;
                end if;
            when others => null;
        end case;
    end process;
end architecture;
