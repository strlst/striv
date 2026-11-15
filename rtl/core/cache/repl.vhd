library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.cache_pkg.all;

entity repl is
  generic (
    WAYS  : natural := WAYS
  );
  port (
    valid_in    : in std_logic_vector(WAYS-1 downto 0);
    dirty_in    : in std_logic_vector(WAYS-1 downto 0);
    replace_in  : in std_logic_vector(WAYS-1 downto 0);
    replace_out : out std_logic_vector(WAYS-1 downto 0)
  );
end entity;

architecture impl of repl is
begin
  repl_policy : if WAYS=1 generate
    replace_out(0)<='1';
  elsif WAYS=2 generate
    process(all)
    begin
      replace_out<=(others=>'0');
      if valid_in(0)='0' then
        replace_out(0)<='1';
      elsif valid_in(1)='0' then
        replace_out(1)<='1';
      else
        --there are only valid entries in the cache => select candidate for replacement/eviction
        if replace_in="01" then
          replace_out<="10";
        elsif replace_in="10" then
          replace_out<="01";
          --else
          --assert false report "WAYS=2: replace_in having a value other than 01 or 10 when no invalid entry exists should not happen.";
        end if;
      end if;
    end process;
  elsif WAYS=4 generate
    process(all) is
    begin
      replace_out<=(others=>'0');
      if valid_in(0)='0' then
        replace_out(0)<='1';
      elsif valid_in(1)='0' then
        replace_out(1)<='1';
      elsif valid_in(2)='0' then
        replace_out(2)<='1';
      elsif valid_in(3)='0' then
        replace_out(3)<='1';
      else
        --there are only valid entries in the cache => select candidate for replacement/eviction
        if replace_in(0)='1' or replace_in(1)='1' then
          if dirty_in(2)='0' then
            replace_out(2)<='1';
          elsif dirty_in(3)='0' then
            replace_out(3)<='1';
          else
            replace_out(2)<='1';
          end if;
        elsif replace_in(2)='1' or replace_in(3)='1' then
          if dirty_in(0)='0' then
            replace_out(0)<='1';
          elsif dirty_in(1)='0' then
            replace_out(1)<='1';
          else
            replace_out(0)<='1';
          end if;
          --else
          --assert false report "WAYS=4: replace_in having a value other than 0001, 0010, 0100 or 1000 when no invalid entry exists should not happen.";
        end if;
      end if;
    end process;
  else generate
    assert false report "No appropriate replacement strategy for the given number of ways.";
  end generate;
end architecture;
