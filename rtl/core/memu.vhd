library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.mem_pkg.all;
use work.core_pkg.all;
use work.op_pkg.all;

entity memu is
  port (
    -- to mem
    op   : in  memu_op_type;
    A    : in  data_type;
    W    : in  data_type;
    R    : out data_type := (others => '0');

    B    : out std_logic := '0';
    XL   : out std_logic := '0';
    XS   : out std_logic := '0';

    -- to memory controller
    D    : in  mem_in_type;
    M    : out mem_out_type := MEM_OUT_NOP
  );
end entity;

architecture rtl of memu is
  --W
  alias wb0 : std_logic_vector(7 downto 0) is W(7 downto 0);
  alias wb1 : std_logic_vector(7 downto 0) is W(15 downto 8);
  alias wb2 : std_logic_vector(7 downto 0) is W(23 downto 16);
  alias wb3 : std_logic_vector(7 downto 0) is W(31 downto 24);
  --D
  alias db0 : std_logic_vector(7 downto 0) is D.rddata(7 downto 0);
  alias db1 : std_logic_vector(7 downto 0) is D.rddata(15 downto 8);
  alias db2 : std_logic_vector(7 downto 0) is D.rddata(23 downto 16);
  alias db3 : std_logic_vector(7 downto 0) is D.rddata(31 downto 24);
begin
  --wrdata & byteena
  process(all) is
  begin
    case op.memtype is
      when MEM_B | MEM_BU =>
        if A(1 downto 0)="00" then
          M.byteena<="1000";
          M.wrdata<=(others=>'-');
          M.wrdata(31 downto 24)<=wb0;
        elsif A(1 downto 0)="01" then
          M.byteena<="0100";
          M.wrdata<=(others=>'-');
          M.wrdata(23 downto 16)<=wb0;
        elsif A(1 downto 0)="10" then
          M.byteena<="0010";
          M.wrdata<=(others=>'-');
          M.wrdata(15 downto 8)<=wb0;
        else
          M.byteena<="0001";
          M.wrdata<=(others=>'-');
          M.wrdata(7 downto 0)<=wb0;
        end if;
      when MEM_H | MEM_HU =>
        if A(1 downto 0)="00" or A(1 downto 0)="01" then
          M.byteena<="1100";
          M.wrdata<=(others=>'-');
          M.wrdata(31 downto 16)<=wb0 & wb1;
        else
          M.byteena<="0011";
          M.wrdata<=(others=>'-');
          M.wrdata(15 downto 0)<=wb0 & wb1;
        end if;
      when MEM_W =>
        M.byteena<="1111";
        M.wrdata<=wb0 & wb1 & wb2 & wb3;
    end case;
  end process;

  --R
  process(all) is
  begin
    case op.memtype is
      when MEM_B =>
        case A(1 downto 0) is
          when "00" => R(31 downto 8)<=(others=>db3(7)); R(7 downto 0)<=db3;
          when "01" => R(31 downto 8)<=(others=>db2(7)); R(7 downto 0)<=db2;
          when "10" => R(31 downto 8)<=(others=>db1(7)); R(7 downto 0)<=db1;
          when others => R(31 downto 8)<=(others=>db0(7)); R(7 downto 0)<=db0;
        end case;
      when MEM_BU =>
        R(31 downto 8)<=(others=>'0');
        case A(1 downto 0) is
          when "00" => R(7 downto 0)<=db3;
          when "01" => R(7 downto 0)<=db2;
          when "10" => R(7 downto 0)<=db1;
          when others => R(7 downto 0)<=db0;
        end case;
      when MEM_H =>
        case A(1) is
          when '0' => R(31 downto 16)<=(others=>db2(7)); R(15 downto 0)<=db2 & db3;
          when others => R(31 downto 16)<=(others=>db0(7)); R(15 downto 0)<=db0 & db1;
        end case;
      when MEM_HU =>
        R(31 downto 16)<=(others=>'0');
        case A(1) is
          when '0' => R(15 downto 0)<=db2 & db3;
          when others => R(15 downto 0)<=db0 & db1;
        end case;
      when MEM_W =>
        R<=db0 & db1 & db2 & db3;
    end case;
  end process;

  --XL
  process(all) is
  begin
    XL<='0';
    if op.memread='1' then
      case op.memtype is
        when MEM_H =>
          if A(1 downto 0)="01" or A(1 downto 0)="11" then
            XL<='1';
          end if;
        when MEM_HU =>
          if A(1 downto 0)="01" or A(1 downto 0)="11" then
            XL<='1';
          end if;
        when MEM_W =>
          if A(1 downto 0)="01" or A(1 downto 0)="10" or A(1 downto 0)="11" then
            XL<='1';
          end if;
        when others =>
          null;
      end case;
    end if;
  end process;

  --XS
  process(all) is
  begin
    XS<='0';
    if op.memwrite='1' then
      case op.memtype is
        when MEM_H =>
          if A(1 downto 0)="01" or A(1 downto 0)="11" then
            XS<='1';
          end if;
        when MEM_HU =>
          if A(1 downto 0)="01" or A(1 downto 0)="11" then
            XS<='1';
          end if;
        when MEM_W =>
          if A(1 downto 0)="01" or A(1 downto 0)="10" or A(1 downto 0)="11" then
            XS<='1';
          end if;
        when others =>
          null;
      end case;
    end if;
  end process;

  --B
  B<=D.busy or M.rd; --original
  --B<=D.busy or M.rd or M.wr; --modified, raising busy also for (at least one cycle for writes to memory)

  --M
  M.rd<=op.memread and not XL; --op.memread and not(XL or XS);
  M.wr<=op.memwrite and not (XL or XS);
  M.address<=A(ADDR_WIDTH+1 downto 2);
end architecture;
