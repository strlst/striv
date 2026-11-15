library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_misc.all;

use work.mem_pkg.all;
use work.cache_pkg.all;

entity mgmt_st is
  generic (
    SETS_LD  : natural := SETS_LD;
    WAYS_LD  : natural := WAYS_LD
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    index : in c_index_type;
    wr    : in std_logic;
    rd    : in std_logic;

    valid_in    : in std_logic;
    dirty_in    : in std_logic;
    tag_in      : in c_tag_type;
    way_out     : out c_way_type;
    valid_out   : out std_logic;
    dirty_out   : out std_logic;
    tag_out     : out c_tag_type;
    hit_out     : out std_logic
  );
end entity;

architecture impl of mgmt_st is
  signal we, we_repl : std_logic_vector(WAYS-1 downto 0);
  type mgmt_info_arr is array(WAYS-1 downto 0) of c_mgmt_info;
  signal mgmt_info_in : mgmt_info_arr := (others => ('0', '0', '0', (others => '0')));
  signal mgmt_info_out : mgmt_info_arr := (others => ('0', '0', '0', (others => '0')));
  signal hit_out_tmp : std_logic_vector(WAYS-1 downto 0);
  signal way_out_tmp : c_way_type := (others=>'0');
  signal repl_valid_in, repl_dirty_in, repl_replace_in, repl_replace_out : std_logic_vector(WAYS-1 downto 0);

  signal mgmt_index : c_index_type;

  --returns the position of the highest bit set; if all are zeros returns 0
  pure function highest_bit_asserted(slv : std_logic_vector) return integer is
    variable i : integer;
  begin
    i:=slv'length-1;
    while (slv(i)='0' and i>0) loop
      i:=i-1;
    end loop;
    return i;
  end function;


begin
  mgmt_st_1w_inst : for i in 0 to WAYS-1 generate
    mgmt_st_1w_inst : entity work.mgmt_st_1w
      generic map(
        SETS_LD => SETS_LD
        )
      port map(
        clk           => clk,
        res_n         => res_n,

        index         => mgmt_index,
        we            => we(i),
        we_repl       => we_repl(i),

        mgmt_info_in  => mgmt_info_in(i),
        mgmt_info_out => mgmt_info_out(i)
        );
  end generate;

  repl_inst : entity work.repl
    generic map(
      WAYS  => WAYS
      )
    port map(
      valid_in      => repl_valid_in,
      dirty_in      => repl_dirty_in,
      replace_in    => repl_replace_in,
      replace_out   => repl_replace_out
      );

  process(all) is
  begin
    --enable writes to mgmt storage and collect required data to be written
    we<=(others=>'0');
    we_repl<=(others=>'0');
    mgmt_info_in<=(others => ('0', '0', '0', (others => '0')));
    mgmt_index<=index;
    for i in ways_range loop
      --valid, dirty, tag
      mgmt_info_in(i).valid<=valid_in;
      mgmt_info_in(i).dirty<=dirty_in;
      mgmt_info_in(i).tag<=tag_in;
      if wr='1' then
        if or_reduce(hit_out_tmp)='1' then
          if hit_out_tmp(i)='1' then
            we(i)<='1';
          end if;
        else
          if repl_replace_out(i)='1' then
            we(i)<='1';
          end if;
        end if;
      end if;
      --replace
      if rd='1' then
        if or_reduce(hit_out_tmp)='1' then
          we_repl(i)<='1';
          mgmt_info_in(i).replace<=hit_out_tmp(i);
        end if;
      elsif wr='1' then
        if or_reduce(hit_out_tmp)='1' then
          we_repl(i)<='1';
          mgmt_info_in(i).replace<=hit_out_tmp(i);
        else
          we_repl(i)<='1';
          mgmt_info_in(i).replace<=repl_replace_out(i);
        end if;
      end if;
    end loop;
  end process;

  process(all) is
  begin
    for i in ways_range loop
      repl_valid_in(i)<=mgmt_info_out(i).valid;
      repl_dirty_in(i)<=mgmt_info_out(i).dirty;
      repl_replace_in(i)<=mgmt_info_out(i).replace;
    end loop;
  end process;

  process(all) is
  begin
    --out
    way_out_tmp<=std_logic_vector(to_unsigned(highest_bit_asserted(repl_replace_out), way_out_tmp'length));
    hit_out_tmp<=(others=>'0');

    for i in ways_range loop
      if rd='1' or wr='1' then
        --tag comparison
        if mgmt_info_out(i).valid='1' and mgmt_info_out(i).tag=tag_in then
          way_out_tmp<=std_logic_vector(to_unsigned(i, way_out_tmp'length));
          hit_out_tmp(i)<='1';
        end if;
      end if;
    end loop;
  end process;

  way_out<=way_out_tmp;
  hit_out<=or_reduce(hit_out_tmp) when rd='1' else '0';
  DM : if WAYS_LD=0 generate
    valid_out<=mgmt_info_out(0).valid when rd='1' else '-';
    dirty_out<=mgmt_info_out(0).dirty when rd='1' else '-';
  end generate;
  SA : if WAYS_LD>0 generate
    valid_out<=mgmt_info_out(to_integer(unsigned(way_out_tmp))).valid when rd='1' else '-';
    dirty_out<=mgmt_info_out(to_integer(unsigned(way_out_tmp))).dirty when rd='1' else '-';
  end generate;
  tag_out<=mgmt_info_out(highest_bit_asserted(repl_replace_out)).tag;
end architecture;
