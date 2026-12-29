module decoder import rv32i_pkg::*; (
  input logic [6:0] opcode,
  input logic [2:0] funct3,
  input logic [6:0] funct7,
  input logic [11:0] funct12,
  input logic [4:0] rs1,
  output ctrl_t ctrl_sig
);

  alu_op_e alu_op;
  alu_src_a_e alu_src_a;
  alu_src_b_e alu_src_b;
  wb_sel_e wb_sel;
  mem_funct3_e mem_type;
  imm_type_e imm_type;
  logic reg_write;
  logic mem_read;
  logic mem_write;
  logic branch;
  logic jump;
  logic jalr;
  logic halt;
  logic is_ecall;
  logic is_ebreak;
  logic is_mret;
  logic is_sret;
  logic is_sfence_vma;
  logic is_fence_i;
  logic csr_we;
  csr_op_e csr_op;
  logic csr_imm;
  logic is_mtype;
  logic is_amo;
  amo_funct5_e amo_op;
 
  always_comb begin : alu_op_decode
    alu_op = ALU_ADD;
    is_ecall = 1'b0;
    is_ebreak = 1'b0;
    halt = 1'b0;
    is_mret = 1'b0;
    csr_we = 1'b0;
    csr_imm = 1'b0;
    csr_op = CSR_NOP;
    is_mtype = (funct7 == 7'b0000001) && (opcode == OP_REG);
    is_sret = 1'b0;
    is_sfence_vma = 1'b0;
    is_fence_i = 1'b0;
    is_amo = (opcode == OP_AMO) && (funct3 == 3'b010);
    amo_op = amo_funct5_e'(funct7[6:2]);
    case (opcode)
      OP_REG: begin
        unique case (funct3)
          F3_ALU_ADD: alu_op = funct7[5] ? ALU_SUB : ALU_ADD;
          F3_ALU_XOR: alu_op = ALU_XOR;
          F3_ALU_OR: alu_op = ALU_OR;
          F3_ALU_AND: alu_op = ALU_AND;
          F3_ALU_SLL: alu_op = ALU_SLL;
          F3_ALU_SR: alu_op = funct7[5] ? ALU_SRA : ALU_SRL;
          F3_ALU_SLT: alu_op = ALU_SLT;
          F3_ALU_SLTU: alu_op = ALU_SLTU;
          default: alu_op = ALU_PASS;
        endcase
      end
      OP_IMM: begin
        unique case (funct3)
          F3_ALU_ADD: alu_op = ALU_ADD;
          F3_ALU_XOR: alu_op = ALU_XOR;
          F3_ALU_OR: alu_op = ALU_OR;
          F3_ALU_AND: alu_op = ALU_AND;
          F3_ALU_SLL: alu_op = ALU_SLL;
          F3_ALU_SR: alu_op = funct7[5] ? ALU_SRA : ALU_SRL;
          F3_ALU_SLT: alu_op = ALU_SLT;
          F3_ALU_SLTU: alu_op = ALU_SLTU;
          default: alu_op = ALU_PASS;
        endcase
      end
      OP_SYSTEM: begin
        csr_op = csr_op_e'(funct3[1:0]);
        if (funct3 == 3'b000) begin
          if (funct7 == 7'b0001001) is_sfence_vma = 1'b1;
          else begin
            unique case (funct12)
              12'h000: begin
                is_ecall = 1'b1;
                halt = 1'b0;
                is_mret = 1'b0;
              end
              12'h001: begin
                is_ecall = 1'b0;
                is_ebreak = 1'b1;
                halt = 1'b0;
                is_mret = 1'b0;
              end
              12'h302: begin
                is_ecall = 1'b0;
                halt = 1'b0;
                is_mret = 1'b1;
              end
              12'h102: begin
                is_sret = 1'b1;
              end
              default: ;
            endcase
          end
        end else begin
        csr_imm = funct3[2];
        csr_we = ((funct3[1:0] == 2'b01) || (rs1 != 5'd0));
        end
      end
      OP_MISC_MEM: begin
        if (funct3 == 3'b001) is_fence_i = 1'b1;
      end
      OP_STORE, OP_LOAD, OP_BRANCH, OP_JAL, OP_JALR, OP_AUIPC, OP_AMO: alu_op = ALU_ADD;
      OP_LUI: alu_op = ALU_PASS;
    endcase
  end
  
  always_comb begin : alu_src_a_decode
    case (opcode)
      OP_REG, OP_IMM, OP_LOAD, OP_STORE, OP_JALR, OP_AMO: alu_src_a = ALU_SRC_A_RS1;
      OP_BRANCH, OP_JAL, OP_AUIPC: alu_src_a = ALU_SRC_A_PC;
      OP_LUI, OP_SYSTEM: alu_src_a = ALU_SRC_A_ZERO;
      default: alu_src_a = ALU_SRC_A_ZERO;
    endcase
  end

  always_comb begin : alu_src_b_decode
    case (opcode)
      OP_REG: alu_src_b = ALU_SRC_B_RS2;
      default: alu_src_b = ALU_SRC_B_IMM;
    endcase
  end

  always_comb begin : wb_sel_decode
    case (opcode)
      OP_REG, OP_IMM, OP_LUI, OP_AUIPC: wb_sel = WB_ALU;
      OP_LOAD, OP_AMO: wb_sel = WB_MEM;
      OP_JAL, OP_JALR: wb_sel = WB_PC4;
      OP_SYSTEM: wb_sel = WB_CSR;
      default: wb_sel = WB_ALU;
    endcase
  end

  always_comb begin : mem_type_decode
    mem_type = mem_funct3_e'(funct3);
  end

  always_comb begin : imm_type_decode 
    case (opcode)
      OP_REG, OP_IMM, OP_LOAD, OP_JALR, OP_SYSTEM: imm_type = IMM_TYPE_I;
      OP_STORE: imm_type = IMM_TYPE_S;
      OP_BRANCH: imm_type = IMM_TYPE_B;
      OP_LUI, OP_AUIPC: imm_type = IMM_TYPE_U;
      OP_JAL: imm_type = IMM_TYPE_J;
      default: imm_type = IMM_TYPE_J;
    endcase
  end

  always_comb begin : decode_ctrl_sigs
    reg_write = (opcode == OP_REG) ||
      (opcode == OP_IMM) ||
      (opcode == OP_LOAD) ||
      (opcode == OP_JAL) ||
      (opcode == OP_JALR) ||
      (opcode == OP_LUI) ||
      (opcode == OP_AUIPC) ||
      ((opcode == OP_SYSTEM) && (funct3 != 3'b000)) ||
      (opcode == OP_AMO);
    mem_read = (opcode == OP_LOAD);
    mem_write = (opcode == OP_STORE);
    branch = (opcode == OP_BRANCH);
    jump = (opcode == OP_JAL);
    jalr = (opcode == OP_JALR);
  end

  always_comb begin : set_ctrl_sigs
    ctrl_sig.alu_op = alu_op;
    ctrl_sig.alu_src_a = alu_src_a;
    ctrl_sig.alu_src_b = alu_src_b;
    ctrl_sig.wb_sel = wb_sel;
    ctrl_sig.mem_type = mem_type;
    ctrl_sig.mdu_op = alu_m_funct3_e'(funct3);
    ctrl_sig.imm_type = imm_type;
    ctrl_sig.reg_write = reg_write;
    ctrl_sig.mem_read = mem_read;
    ctrl_sig.mem_write = mem_write;
    ctrl_sig.branch = branch;
    ctrl_sig.jump = jump;
    ctrl_sig.jalr = jalr;
    ctrl_sig.halt = halt;
    ctrl_sig.is_ecall = is_ecall;
    ctrl_sig.is_ebreak = is_ebreak;
    ctrl_sig.is_mret = is_mret;
    ctrl_sig.csr_we = csr_we;
    ctrl_sig.csr_imm = csr_imm;
    ctrl_sig.csr_op = csr_op;
    ctrl_sig.is_mtype = is_mtype;
    ctrl_sig.is_sret = is_sret;
    ctrl_sig.is_sfence_vma = is_sfence_vma;
    ctrl_sig.is_fence_i = is_fence_i;
    ctrl_sig.is_amo = is_amo;
    ctrl_sig.amo_op = amo_op;
  end
endmodule

