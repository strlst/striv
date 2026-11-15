library ieee;
use ieee.std_logic_1164.all;

use work.core_pkg.all;
use work.mem_pkg.all;
use work.op_pkg.all;

entity core is
  port (
    clk   : in  std_logic;
    res_n : in  std_logic;

    -- interrupt requests
    ext_irq : in  std_logic;
    tim_irq : in  std_logic;

    -- instruction interface
    mem_i_out : out mem_out_type;
    mem_i_in  : in  mem_in_type;

    -- data interface
    mem_d_out : out mem_out_type;
    mem_d_in  : in  mem_in_type
  );
end entity;

architecture impl of core is

  signal mem_d_out_s : mem_out_type;
  signal mem_d_in_s : mem_in_type;

begin

  pipeline_inst : entity work.pipeline
    port map (
      clk => clk,
      res_n => res_n,
      ext_irq => ext_irq,
      tim_irq => tim_irq,
      mem_i_out => mem_i_out,
      mem_i_in  => mem_i_in,
      mem_d_out => mem_d_out_s,
      mem_d_in  => mem_d_in_s
      );

    --cache_inst : entity work.cache(impl) --including the cache implementation
  cache_inst : entity work.cache(bypass) --bypassing the cache
    generic map (
      -- right hand side is a more generic form of 14x"0FFF" with ADDR_WIDTH=14
      ADDR_MASK => (ADDR_WIDTH-1 downto ADDR_WIDTH-2 => '0', ADDR_WIDTH-3 downto 0 => '1')
      )
    port map (
      clk    => clk,
      res_n  => res_n,

      mem_out_cpu  => mem_d_out_s,
      mem_in_cpu   => mem_d_in_s,
      mem_out_mem  => mem_d_out,
      mem_in_mem   => mem_d_in
      );

end architecture;
