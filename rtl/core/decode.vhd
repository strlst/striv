library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.core_pkg.all;
use work.op_pkg.all;
use work.osext_core_pkg.all;
use work.osext_op_pkg.all;

entity decode is
    port (
        clk        : in  std_logic;
        res_n      : in  std_logic;
        stall      : in  std_logic;
        flush      : in  std_logic;

        -- from fetch
        pc_in      : in pc_type;
        instr      : in instr_type;

        -- from writeback
        reg_write  : in reg_write_type;

        -- towards next stages
        pc_out     : out pc_type;
        exec_op    : out exec_op_type;
        mem_op     : out mem_op_type;
        wb_op      : out wb_op_type;

        exc_dec    : out std_logic;

        os_out : out osext_decode_out_type
    );
end entity;

architecture rtl of decode is

    signal pc_reg : pc_type;
    signal instr_reg : data_type;
    signal exc_illegal : std_logic;

    -- constants
    constant OPC_LOAD   : std_logic_vector(6 downto 0) := "0000011";
    constant OPC_STORE  : std_logic_vector(6 downto 0) := "0100011";
    constant OPC_BRANCH : std_logic_vector(6 downto 0) := "1100011";
    constant OPC_JALR   : std_logic_vector(6 downto 0) := "1100111";
    constant OPC_JAL    : std_logic_vector(6 downto 0) := "1101111";
    constant OPC_OP_IMM : std_logic_vector(6 downto 0) := "0010011";
    constant OPC_OP     : std_logic_vector(6 downto 0) := "0110011";
    constant OPC_AUIPC  : std_logic_vector(6 downto 0) := "0010111";
    constant OPC_LUI    : std_logic_vector(6 downto 0) := "0110111";
    constant OPC_FENCE  : std_logic_vector(6 downto 0) := "0001111";
    constant OPC_CSR    : std_logic_vector(6 downto 0) := "1110011";

    -- range types
    subtype rs1_range_t is natural range 19 downto 15;
    subtype rs2_range_t is natural range 24 downto 20;
    subtype rd_range_t is natural range 11 downto 7;
    subtype csr_range_t is natural range 31 downto 20;
    subtype syscall_range_t is natural range 31 downto 7;

    subtype funct7_range_t is natural range 31 downto 25;
    subtype funct3_range_t is natural range 14 downto 12;

    -- fields
    signal funct7 : std_logic_vector(6 downto 0) := (others => '0');
    signal funct3 : std_logic_vector(2 downto 0) := (others => '0');

    signal rs1 : reg_adr_type := (others => '0');
    signal rs2 : reg_adr_type := (others => '0');
    signal rd  : reg_adr_type := (others => '0');

    -- imm
    signal imm_i, imm_s, imm_b, imm_u, imm_j, imm_c : data_type;

    -- out exec
    signal imm : data_type;
    signal aluop : alu_op_type;
    signal alusrc1, alusrc2, alusrc3 : std_logic;
    signal rddata1, rddata2 : data_type;
    -- out mem
    signal branch : branch_type;
    signal mem : memu_op_type;
    -- out wb
    signal write : std_logic;
    signal src : wbsrc_type;

begin

    os_out.instr_reg <= instr_reg;
    os_out.funct7 <= funct7;
    os_out.funct3 <= funct3;
    os_out.exc_illegal <= exc_illegal;

    exc_dec <= exc_illegal;

    regfile_inst : entity work.regfile
    port map (
        clk        => clk,
        res_n      => res_n,
        stall      => stall,
        rdaddr1    => instr(rs1_range_t),
        rdaddr2    => instr(rs2_range_t),
        rddata1    => rddata1,
        rddata2    => rddata2,
        wraddr     => reg_write.reg,
        wrdata     => reg_write.data,
        regwrite   => reg_write.write
    );

    sync : process(clk,res_n) is
    begin
        if res_n = '0' then
            pc_reg <= (others => '0');
            instr_reg <= NOP_INST;
        elsif rising_edge(clk) then
            if (stall = '0') then
                pc_reg <= pc_in;
                instr_reg <= instr;
            end if;
            if (flush = '1') then
                instr_reg <= NOP_INST;
            end if;
        end if;
    end process;

    imm_i <= (11 to 31 => instr_reg(31)) & instr_reg(30 downto 25) & instr_reg(24 downto 21) & instr_reg(20);
    imm_s <= (11 to 31 => instr_reg(31)) & instr_reg(30 downto 25) & instr_reg(11 downto 8) & instr_reg(7);
    imm_b <= (12 to 31 => instr_reg(31)) & instr_reg(7) & instr_reg(30 downto 25) & instr_reg(11 downto 8) & '0';
    imm_u <= instr_reg(31) & instr_reg(30 downto 20) & instr_reg(19 downto 12) & (0 to 11 => '0');
    imm_j <= (20 to 31 => instr_reg(31)) & instr_reg(19 downto 12) & instr_reg(20) & instr_reg(30 downto 25) & instr_reg(24 downto 21) & '0';
    imm_c <= (5 to 31 => '0') & instr_reg(rs1_range_t);

    funct7 <= instr_reg(funct7_range_t);
    funct3 <= instr_reg(funct3_range_t);

    dec : process(all) is
    begin
        -- ex
        aluop <= ALU_NOP;
        imm <= (others => '0');
        --rd <= instr_reg(rd_range_t);
        rd <= (others => '0');
        --rs1 <= instr_reg(rs1_range_t);
        rs1 <= (others => '0');
        --rs2 <= instr_reg(rs2_range_t);
        rs2 <= (others => '0');
        alusrc1 <= '0';
        alusrc2 <= '0';
        alusrc3 <= '0';
        exec_op.readdata1 <= rddata1;
        exec_op.readdata2 <= rddata2;
        -- mem
        branch <= BR_NOP;
        mem <= MEMU_NOP;
        -- wb
        write <= '0';
        src <= WBS_ALU;
        exc_illegal <= '0';

        case instr_reg(6 downto 0) is
            when OPC_LOAD =>
                imm <= imm_i;
                rd <= instr_reg(rd_range_t);
                rs1 <= instr_reg(rs1_range_t);
                alusrc1 <= '1';
                alusrc2 <= '0';
                case funct3 is
                    when "000" => aluop <= ALU_ADD; mem <= ('1','0',MEM_B); --LB
                    when "001" => aluop <= ALU_ADD; mem <= ('1','0',MEM_H); --LH
                    when "010" => aluop <= ALU_ADD; mem <= ('1','0',MEM_W); --LW
                    when "100" => aluop <= ALU_ADD; mem <= ('1','0',MEM_BU); --LBU
                    when "101" => aluop <= ALU_ADD; mem <= ('1','0',MEM_HU); --LHU
                    when others =>
                        --assert false report "Decode error (OPC_LOAD) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                        exc_illegal <= '1';
                end case;
                -- wb
                write <= '1';
                src <= WBS_MEM;
            when OPC_STORE =>
                imm <= imm_s;
                --rd <= instr_reg(rd_range_t);
                rs1 <= instr_reg(rs1_range_t);
                rs2 <= instr_reg(rs2_range_t);
                alusrc1 <= '1';
                alusrc2 <= '0';
                case funct3 is
                    when "000" => aluop <= ALU_ADD; mem <= ('0','1',MEM_B); --SB
                    when "001" => aluop <= ALU_ADD; mem <= ('0','1',MEM_H); --SH
                    when "010" => aluop <= ALU_ADD; mem <= ('0','1',MEM_W); --SW
                    when others =>
                        --assert false report "Decode error (OPC_STORE) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                        exc_illegal <= '1';
                end case;
            when OPC_BRANCH =>
                imm <= imm_b;
                rs1 <= instr_reg(rs1_range_t);
                rs2 <= instr_reg(rs2_range_t);
                alusrc1 <= '1';
                alusrc2 <= '1';
                case funct3 is
                    when "000" => aluop <= ALU_SUB; branch <= BR_CND; --BEQ
                    when "001" => aluop <= ALU_SUB; branch <= BR_CNDI; --BNE
                    when "100" => aluop <= ALU_SLT; branch <= BR_CNDI; --BLT
                    when "101" => aluop <= ALU_SLT; branch <= BR_CND; --BGE
                    when "110" => aluop <= ALU_SLTU; branch <= BR_CNDI; --BLTU
                    when "111" => aluop <= ALU_SLTU; branch <= BR_CND; --BGEU
                    when others =>
                        --assert false report "Decode error (OPC_BRANCH) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                        exc_illegal <= '1';
                end case;
            when OPC_JALR =>
                if (funct3 = "000") then --JALR
                    aluop <= ALU_ADD;
                    imm <= imm_i;
                    rd <= instr_reg(rd_range_t);
                    rs1 <= instr_reg(rs1_range_t);
                    alusrc1 <= '0';
                    alusrc2 <= '1';
                    exec_op.readdata2 <= (3 to 31 => '0') & "100";
                    alusrc3 <= '1';
                    -- mem
                    branch <= BR_BR;
                    -- wb
                    write <= '1';
                    src <= WBS_ALU;
                else
                    --assert false report "Decode error (OPC_JALR) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                        exc_illegal <= '1';
                end if;
            when OPC_JAL =>
                aluop <= ALU_ADD;
                imm <= imm_j;
                rd <= instr_reg(rd_range_t);
                alusrc1 <= '0';
                alusrc2 <= '1';
                exec_op.readdata2 <= (3 to 31 => '0') & "100";
                alusrc3 <= '0';
                -- mem
                branch <= BR_BR;
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when OPC_OP_IMM =>
                imm <= imm_i;
                alusrc1 <= '1';
                alusrc2 <= '0';
                rd <= instr_reg(rd_range_t);
                rs1 <= instr_reg(rs1_range_t);
                case funct3 is
                    when "000" =>
                        aluop <= ALU_ADD; --ADDI
                    when "010" =>
                        aluop <= ALU_SLT; --SLTI
                    when "011" =>
                        aluop <= ALU_SLTU; --SLTIU
                    when "100" =>
                        aluop <= ALU_XOR; --XOR
                    when "110" =>
                        aluop <= ALU_OR; --OR
                    when "111" =>
                        aluop <= ALU_AND; --AND
                    when "001" =>
                        aluop <= ALU_SLL; --SLLI
                        imm <= (5 to 31 => '0')&instr_reg(rs2_range_t);
                    when "101" =>
                        if(instr_reg(30)='0') then
                            aluop <= ALU_SRL; --SRLI
                            imm <= (5 to 31 => '0')&instr_reg(rs2_range_t);
                        else
                            aluop <= ALU_SRA; --SRAI
                            imm <= (5 to 31 => '0')&instr_reg(rs2_range_t);
                        end if;
                    when others =>
                        --assert false report "Decode error (OPC_OP_IMM) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                        exc_illegal <= '1';
                end case;
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when OPC_OP =>
                alusrc1 <= '1';
                alusrc2 <= '1';
                rd <= instr_reg(rd_range_t);
                rs1 <= instr_reg(rs1_range_t);
                rs2 <= instr_reg(rs2_range_t);
                if (funct7 /= "0000001") then
                    case funct3 is
                        when "000" =>
                            if (funct7 = "0000000") then --ADD
                                aluop <= ALU_ADD;
                            else --SUB
                                aluop <= ALU_SUB;
                            end if;
                        when "001" =>
                            aluop <= ALU_SLL; --SLL
                        when "010" =>
                            aluop <= ALU_SLT; --SLT
                        when "011" =>
                            aluop <= ALU_SLTU; --SLTU
                        when "100" =>
                            aluop <= ALU_XOR; --XOR
                        when "101" =>
                            if (funct7 = "0000000") then --SRL
                                aluop <= ALU_SRL;
                            else --SRA
                                aluop <= ALU_SRA;
                            end if;
                        when "110" =>
                            aluop <= ALU_OR; --OR
                        when "111" =>
                            aluop <= ALU_AND; --AND
                        when others =>
                            --assert false report "Decode error (OPC_OP) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                            exc_illegal <= '1';
                    end case;
                end if;
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when OPC_AUIPC =>
                -- AUIPC
                aluop <= ALU_ADD;
                imm <= imm_u;
                rd <= instr_reg(rd_range_t);
                alusrc1 <= '0';
                alusrc2 <= '0';
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when OPC_LUI =>
                -- LUI
                imm <= imm_u;
                rd <= instr_reg(rd_range_t);
                alusrc1 <= '1';
                alusrc2 <= '0';
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when OPC_FENCE =>
                aluop <= ALU_NOP;
                alusrc1 <= '0';
                alusrc2 <= '0';
                alusrc3 <= '0';
                rs1 <=(others => '0');
                rs2 <=(others => '0');
                imm <=(others => '0');
            when OPC_CSR =>
                rs1 <= instr_reg(rs1_range_t);
                rd <= instr_reg(rd_range_t);
                imm <= imm_c;
                -- wb
                write <= '1';
                src <= WBS_ALU;
            when others =>
                --assert false report "Decode error (END) => INSTR: " & to_hstring(unsigned(instr_reg)) & " FUNCT3: " & to_hstring(unsigned(funct3)) severity error;
                exc_illegal <= '1';
        end case;
    end process;

    pc_out <= pc_reg;

    -- exec_op
    exec_op.aluop <= aluop;
    exec_op.alusrc1 <= alusrc1;
    exec_op.alusrc2 <= alusrc2;
    exec_op.alusrc3 <= alusrc3;
    exec_op.rs1 <= rs1;
    exec_op.rs2 <= rs2;
    exec_op.imm <= imm;
    -- mem_op
    mem_op.branch <= branch;
    mem_op.mem <= mem;
    -- wb.op
    wb_op.rd <= rd;
    wb_op.write <= write;
    wb_op.src <= src;

end architecture;
