library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_misc.all;

use work.mem_pkg.all;
use work.cache_pkg.all;

entity cache is
  generic (
    SETS_LD   : natural          := SETS_LD;
    WAYS_LD   : natural          := WAYS_LD;
    ADDR_MASK : mem_address_type := (others => '1')
  );
  port (
    clk   : in std_logic;
    res_n : in std_logic;

    mem_out_cpu : in  mem_out_type;
    mem_in_cpu  : out mem_in_type;
    mem_out_mem : out mem_out_type;
    mem_in_mem  : in  mem_in_type
  );
end entity;

architecture bypass of cache is --bypass cache for exIII and testing
  alias cpu_to_cache : mem_out_type is mem_out_cpu; --PRESERVE_IN_TEMPLATE
  alias cache_to_cpu : mem_in_type is mem_in_cpu;   --PRESERVE_IN_TEMPLATE
  alias cache_to_mem : mem_out_type is mem_out_mem; --PRESERVE_IN_TEMPLATE
  alias mem_to_cache : mem_in_type is mem_in_mem;   --PRESERVE_IN_TEMPLATE
begin
  cache_to_mem <= cpu_to_cache; --PRESERVE_IN_TEMPLATE
  cache_to_cpu <= mem_to_cache; --PRESERVE_IN_TEMPLATE
end architecture;

architecture impl of cache is
  --fsm
  type fsm_state_type is (IDLE, READ_CACHE, WRITE_CACHE, READ_MEM_START, READ_MEM, WRITE_BACK_START, WRITE_BACK);
  signal fsm_state, fsm_state_next : fsm_state_type;
  --ms
  signal ms_way : c_way_type;
  signal ms_index : c_index_type := (others=>'0');
  signal ms_wr, ms_rd : std_logic;
  signal ms_valid_in : std_logic;
  signal ms_dirty_in : std_logic;
  signal ms_tag_in : c_tag_type;
  signal ms_replace_in : std_logic_vector(WAYS-1 downto 0);
  signal ms_way_out : c_way_type;
  signal ms_valid_out : std_logic;
  signal ms_dirty_out : std_logic;
  signal ms_tag_out : c_tag_type;
  signal ms_hit_out : std_logic;
  signal ms_replace_out : std_logic_vector(WAYS-1 downto 0);
  --ds
  signal ds_we, ds_rd : std_logic;
  signal ds_way : c_way_type;
  signal ds_way_reg : c_way_type;
  signal ds_index : c_index_type := (others=>'0');
  signal ds_byteena : mem_byteena_type;
  signal ds_data_in : mem_data_type;
  signal ds_data_out : mem_data_type;
  --aliases
  alias address : mem_address_type is mem_out_cpu.address;
  alias address_tag : c_tag_type is address(ADDR_WIDTH-1 downto SETS_LD);
  alias address_index : c_index_type is address(SETS_LD-1 downto 0);
  alias cpu_to_cache : mem_out_type is mem_out_cpu;
  alias cache_to_cpu : mem_in_type is mem_in_cpu;
  alias cache_to_mem : mem_out_type is mem_out_mem;
  alias mem_to_cache : mem_in_type is mem_in_mem;

  signal cache_address : std_logic;
  signal access_rd_hit, access_rd_miss : std_logic;
  signal access_wr_hit, access_wr_miss : std_logic;
  signal access_bypass : boolean;
  signal wait_access : std_logic;

  --returns the position of the highest bit set, if all zeros returns 0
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
  mgmt_st_inst : entity work.mgmt_st
    generic map(
      SETS_LD  => SETS_LD,
      WAYS_LD  => WAYS_LD
      )
    port map(
      clk        => clk,
      res_n      => res_n,

      index      => ms_index,
      wr         => ms_wr,
      rd         => ms_rd,

      valid_in   => ms_valid_in,
      dirty_in   => ms_dirty_in,
      tag_in     => ms_tag_in,
      way_out    => ms_way_out,
      valid_out  => ms_valid_out,
      dirty_out  => ms_dirty_out,
      tag_out    => ms_tag_out,
      hit_out    => ms_hit_out
      );

  data_st_inst : entity work.data_st
    generic map(
      SETS_LD  => SETS_LD,
      WAYS_LD  => WAYS_LD
      )
    port map(
      clk      => clk,

      we       => ds_we,
      rd       => ds_rd,
      way      => ds_way,
      index    => ds_index,
      byteena  => ds_byteena,

      data_in  => ds_data_in,
      data_out => ds_data_out
      );

    --
  cache_address<=not or_reduce(mem_out_cpu.address and not ADDR_MASK);
  access_rd_hit<=((mem_out_cpu.rd and cache_address)) and ms_hit_out;
  access_wr_hit<=((mem_out_cpu.wr and cache_address)) and ms_hit_out;
  access_rd_miss<=((mem_out_cpu.rd and cache_address)) and not ms_hit_out;
  access_wr_miss<=((mem_out_cpu.wr and cache_address)) and not ms_hit_out;
  access_bypass<=(?? (not cache_address)) and fsm_state=IDLE;

  wait_access<='0' when fsm_state=IDLE else '1';

  --fsm
  fsm_sync : process(res_n, clk) is
  begin
    if res_n = '0' then
      fsm_state<=IDLE;
      ds_way_reg<=(others=>'0');
    elsif rising_edge(clk) then
      fsm_state<=fsm_state_next;
      ds_way_reg<=ds_way;
    end if;
  end process;

  fsm_nxtst : process(all) is
  begin
    case fsm_state is
      when IDLE =>
        fsm_state_next<=IDLE;
        if access_rd_hit then
          fsm_state_next<=READ_CACHE;
        elsif access_rd_miss then
          if ms_valid_out='1' and ms_dirty_out='1' then
            fsm_state_next<=WRITE_BACK_START;
          else
            fsm_state_next<=READ_MEM_START;
          end if;
        elsif access_wr_hit then
          fsm_state_next<=IDLE;
        end if;
      when READ_CACHE =>
        fsm_state_next<=IDLE;
      when WRITE_CACHE =>
        fsm_state_next<=IDLE;
      when READ_MEM_START =>
        fsm_state_next<=READ_MEM;
      when READ_MEM =>
        if mem_to_cache.busy='0' then
          fsm_state_next<=IDLE;
        else
          fsm_state_next<=READ_MEM;
        end if;
      when WRITE_BACK_START =>
        fsm_state_next<=WRITE_BACK;
      when WRITE_BACK =>
        if mem_to_cache.busy='0' then
          fsm_state_next<=READ_MEM_START;
        else
          fsm_state_next<=WRITE_BACK;
        end if;
      when others =>
        fsm_state_next<=fsm_state;
    end case;
  end process;

  fsm_out : process(all) is
  begin
    --default
    --management
    ms_index<=address_index;
    ms_wr<='0';
    ms_rd<='0';
    ms_valid_in<='-';
    ms_dirty_in<='-';
    ms_tag_in<=address_tag;
    --data
    ds_we<='0';
    ds_rd<='0';
    ds_way<=ds_way_reg;
    ds_index<=address_index;
    ds_byteena<=(others=>'-');
    ds_data_in<=(others=>'-');
    --cache to mem
    cache_to_mem<=MEM_OUT_NOP;
    --cache to cpu
    cache_to_cpu<=MEM_IN_NOP;
    --fsm
    case fsm_state is
      when IDLE =>
        if access_bypass or access_wr_miss='1' then
          cache_to_mem<=cpu_to_cache;
          cache_to_cpu<=mem_to_cache;
        else
          cache_to_cpu.rddata<=ds_data_out;
        end if;
        --ms
        ms_rd<='1';
        if access_wr_hit='1' then
          --ms
          ms_wr<='1';
          ms_valid_in<='1';
          ms_dirty_in<='1';
          --ds
          ds_we<='1';
          --ds_way
          ds_byteena<=cpu_to_cache.byteena;
          ds_way<=ms_way_out;
          ds_data_in<=cpu_to_cache.wrdata;
        else
          ds_rd<='1';
          --ds_way
          ds_byteena<=(others=>'1');
          ds_way<=ms_way_out;
        end if;
      when READ_CACHE =>
        cache_to_cpu.busy<='1';
        cache_to_cpu.rddata<=ds_data_out;
      when WRITE_CACHE =>
        cache_to_cpu.busy<='0';
        --ms
        ms_wr<='1';
        ms_valid_in<='1';
        ms_dirty_in<='1';
        --ds
        ds_we<='1';
        --ds_way via reg (default)
        ds_byteena<=cpu_to_cache.byteena;
        ds_data_in<=cpu_to_cache.wrdata;
      when READ_MEM_START =>
        --Cache -> Mem
        cache_to_mem.address<=cpu_to_cache.address;
        cache_to_mem.rd<='1';
        cache_to_mem.byteena<=(others=>'1');
        --Cache -> CPU
        cache_to_cpu.busy<='1';
        cache_to_cpu.rddata<=(others=>'0');
      when READ_MEM =>
        --Cache -> Mem
        cache_to_mem.address<=cpu_to_cache.address;
        cache_to_mem.rd<='0';
        cache_to_mem.byteena<=(others=>'1');
        --Cache -> CPU
        cache_to_cpu.busy<='1';
        cache_to_cpu.rddata<=ds_data_out; --(others=>'-');
        --ms
        ms_wr<='1';
        ms_valid_in<='1';
        ms_dirty_in<='0';
        --ds
        ds_we<='1';
        --ds_way via reg (default)
        ds_byteena<=(others=>'1');
        ds_data_in<=mem_to_cache.rddata;
      when WRITE_BACK_START =>
        --Cache -> Mem
        cache_to_mem.address<=ms_tag_out & cpu_to_cache.address(SETS_LD-1 downto 0);
        cache_to_mem.wr<='1';
        cache_to_mem.byteena<=(others=>'1');
        cache_to_mem.wrdata<=ds_data_out;
        --Cache -> CPU
        cache_to_cpu.busy<='1';
        cache_to_cpu.rddata<=(others=>'-');
        --ms
        ms_rd<='1';
        --ds
        ds_rd<='1';
        --ds_way via reg (default)
        ds_byteena<=(others=>'1');
      when WRITE_BACK =>
        --Cache -> Mem
        cache_to_mem.address<=ms_tag_out & cpu_to_cache.address(SETS_LD-1 downto 0);
        cache_to_mem.wr<='1';
        cache_to_mem.byteena<=(others=>'1');
        cache_to_mem.wrdata<=ds_data_out;
        --Cache -> CPU
        cache_to_cpu.busy<='1';
        cache_to_cpu.rddata<=(others=>'-');
        --ms
        ms_wr<='1';
        ms_valid_in<='0';
        ms_dirty_in<='0';
        --ds
        ds_rd<='1';
        --ds_way via reg (default)
        ds_byteena<=(others=>'1');
      when others =>
        null;
    end case;
  end process;

end architecture;
