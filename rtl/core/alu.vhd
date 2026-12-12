library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;

-- ATTENTION: zero flag is only valid on SUB and SLT(U)

entity alu is
  port (
    op   : in  alu_op_type;
    A, B : in  data_type;
    R    : out data_type := (others => '0');
    Z    : out std_logic := '0'
  );
end alu;

architecture rtl of alu is
begin
  process(all) is
  begin
    -- no 'others' on purpose: every alu_op_type value has a branch, and a new
    -- value without one must fail to compile here instead of inferring a latch
    case op is
      when ALU_NOP =>
        R <= B;
      when ALU_SLT =>
        R <= (others => '0');
        if signed(A) < signed(B) then
          R(0) <= '1';
        else
          R(0) <= '0';
        end if;
      when ALU_SLTU =>
        R <= (others => '0');
        if unsigned(A) < unsigned(B) then
          R(0) <= '1';
        else
          R(0) <= '0';
        end if;
      when ALU_SLL =>
        R <= std_logic_vector(shift_left(unsigned(A), to_integer(unsigned(B(4 downto 0)))));
      when ALU_SRL =>
        R <= std_logic_vector(shift_right(unsigned(A), to_integer(unsigned(B(4 downto 0)))));
      when ALU_SRA =>
        R <= std_logic_vector(shift_right(signed(A), to_integer(unsigned(B(4 downto 0)))));
      when ALU_ADD =>
        R <= std_logic_vector(signed(A)+signed(B));
      when ALU_SUB =>
        R <= std_logic_vector(signed(A)-signed(B));
      when ALU_AND =>
        R <= A and B;
      when ALU_OR =>
        R <= A or B;
      when ALU_XOR =>
        R <= A xor B;
    end case;
  end process;

  process(all) is
  begin
    case op is
      when ALU_SUB =>
        if signed(A)=signed(B) then
          Z<='1';
        else
          Z<='0';
        end if;
      when ALU_SLT =>
        Z <= not R(0);
      when ALU_SLTU =>
        Z <= not R(0);
      when others =>
        Z<='-';
    end case;

  end process;
end architecture;
