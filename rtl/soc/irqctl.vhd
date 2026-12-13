-- striv: external interrupt controller (one line).
--
-- A rising edge of the external line sets a pending bit; the pending bit drives
-- the core's ext_irq, which the core shows as mip.MEIP (a level). Software reads
-- the pending bit at bit 0 and clears it with any write. A new edge in the same
-- cycle as a write wins, so no edge is lost.
--
-- CPU data address: word address bits [13:12] = 01, byte address 0xFFFF4000.
library ieee;
use ieee.std_logic_1164.all;

use work.mem_pkg.all;

entity irqctl is
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    irqctl_out : in  mem_out_type;
    irqctl_in  : out mem_in_type;

    line : in  std_logic;  -- external interrupt line, synchronous to clk
    irq  : out std_logic   -- to the core (mip.MEIP)
  );
end entity;

architecture impl of irqctl is
  signal line_reg : std_logic;
  signal pending : std_logic;
begin
  irq <= pending;

  sync : process(clk, res_n)
  begin
    if res_n = '0' then
      line_reg <= '0';
      pending <= '0';
    elsif rising_edge(clk) then
      line_reg <= line;
      if line = '1' and line_reg = '0' then
        pending <= '1';
      elsif irqctl_out.wr = '1' then
        pending <= '0';
      end if;
    end if;
  end process;

  -- read data in memory byte order (the core swaps bytes): bit 0 is in the byte at offset 0
  irqctl_in.rddata <= (24 => pending, others => '0');
  irqctl_in.busy <= '0';
end architecture;
