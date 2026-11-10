library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity osext_fetch is
    port (
        clk        : in std_logic;
        res_n      : in std_logic;

        os_in  : out osext_fetch_in_type;
        os_out : in  osext_fetch_out_type;

        mispredicted       : in std_logic;
        mispredicted_valid : in std_logic;
        prediction         : out std_logic
    );
end entity;

architecture rtl of osext_fetch is
begin

    bp_inst : entity work.bp
    generic map (USE_BP => true)
    port map (
        clk   => clk,
        res_n => res_n,

        pc_fetch           => os_out.pc_reg,
        instr_packet       => os_out.instr_le_reversed,
        mispredicted       => mispredicted,
        mispredicted_valid => mispredicted_valid,
            
        pc_predicted => os_in.pc_bp,
        prediction   => prediction
    );

end architecture;
