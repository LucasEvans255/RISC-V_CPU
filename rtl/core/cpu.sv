module cpu import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

  output logic [XLEN-1:0] imem_addr,
  input logic [XLEN-1:0] imem_rdata,

  output logic [XLEN-1:0] dmem_addr,
  output logic [XLEN-1:0] dmem_wdata,
  output logic [3:0] dmem_we,
  output logic dmem_re,
  input logic [XLEN-1:0] dmem_rdata,

  output logic halt
);

  // Fetch
  logic [31:0] pc;
  logic [31:0] pc_next;
  logic [31:0] pc_plus_4;
  logic [31:0] instr;
  logic take_branch;

  // Decode
  logic [6:0] opcode;
  logic [4:0] rd;
  logic [2:0] funct3;
  logic [4:0] rs1;
  logic [4:0] rs2;
  logic [6:0] funct7;
  logic [31:0] imm;
  ctrl_t ctrl_sig;

  // Execute
  logic [31:0] rs1_data;
  logic [31:0] rs2_data;
  logic [31:0] alu_in_a;
  logic [31:0] alu_in_b;
  logic [31:0] alu_result;
  logic branch_taken;
  logic zero;

  // MEM / WB
  logic [31:0] lsu_rdata;
  logic [31:0] wb_data;
  
  // Fetch stage
  assign imem_addr = pc;
  assign instr = imem_rdata;
  assign pc_plus_4 = pc + 32'd4;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= 32'h0000_0000;
    else if (!ctrl_sig.halt) pc <= pc_next;
  end
  always_comb begin
    take_branch = ctrl_sig.branch && branch_taken;
    if (ctrl_sig.jalr) pc_next = {alu_result[31:1], 1'b0};
    else if (take_branch || ctrl_sig.jump) pc_next = alu_result;
    else pc_next = pc_plus_4;
  end

  // Decode stage
  assign opcode = instr[6:0];
  assign rd = instr[11:7];
  assign funct3 = instr[14:12];
  assign rs1 = instr[19:15];
  assign rs2 = instr[24:20];
  assign funct7 = instr[31:25];
  assign halt = ctrl_sig.halt;

  decoder decoder_i(
    .opcode (opcode),
    .funct3 (funct3),
    .funct7 (funct7),
    .ctrl_sig (ctrl_sig)
  );

  imm_gen imm_gen_i(
    .instr (instr),
    .imm_type (ctrl_sig.imm_type),
    .imm (imm)
  );

  regfile regfile_i (
    .clk (clk),
    .rst_n (rst_n),
    .rs1_addr (rs1),
    .rs2_addr (rs2),
    .rd_addr (rd),
    .rd_data (wb_data),
    .reg_write (ctrl_sig.reg_write),
    .rs1_data (rs1_data),
    .rs2_data (rs2_data)
  );

  // Execute stage
  always_comb begin
    case (ctrl_sig.alu_src_a)
      ALU_SRC_A_RS1: alu_in_a = rs1_data;
      ALU_SRC_A_PC: alu_in_a = pc;
      ALU_SRC_A_ZERO: alu_in_a = 32'd0;
      default: alu_in_a = 32'd0;
    endcase

    case (ctrl_sig.alu_src_b)
      ALU_SRC_B_RS2: alu_in_b = rs2_data;
      ALU_SRC_B_IMM: alu_in_b = imm;
      default: alu_in_b = 32'd0;
    endcase
  end
  
  alu alu_i (
    .a (alu_in_a),
    .b (alu_in_b),
    .alu_op (ctrl_sig.alu_op),
    .result (alu_result),
    .zero (zero)
  );

  branch_unit branch_unit_i (
    .rs1_data (rs1_data),
    .rs2_data (rs2_data),
    .funct3 (branch_funct3_e'(funct3)),
    .branch_taken (branch_taken)
  );

  // MEM / WB stage
  assign dmem_re = ctrl_sig.mem_read;
  assign dmem_addr = alu_result;

  lsu lsu_i (
    .addr (alu_result),
    .store_data (rs2_data),
    .funct3 (ctrl_sig.mem_type),
    .mem_write (ctrl_sig.mem_write),
    .mem_rdata (dmem_rdata),
    .mem_wdata (dmem_wdata),
    .mem_byte_mask (dmem_we),
    .load_data (lsu_rdata)
  );

  always_comb begin
    case (ctrl_sig.wb_sel)
      WB_ALU: wb_data = alu_result;
      WB_MEM: wb_data = lsu_rdata;
      WB_PC4: wb_data = pc_plus_4;
      default: wb_data = 32'd0;
    endcase
  end
endmodule
