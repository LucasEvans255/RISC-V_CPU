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
  // Latches
  if_id_latch if_id;
  id_ex_latch id_ex;
  ex_mem_latch ex_mem;
  mem_wb_latch mem_wb;

  // Pipeline controls
  logic stall_pc;
  logic stall_if_id;
  logic flush_if_id;
  logic flush_id_ex;
  logic ex_pc_redirect;
  alu_forward_mux_e forward_a;
  alu_forward_mux_e forward_b;

  hazard_unit hazard_unit_i (
    .id_ex_mem_read (id_ex.ctrl_sig.mem_read),
    .id_ex_rd (id_ex.rd),
    .if_id_rs1 (if_id.instr[19:15]),
    .if_id_rs2 (if_id.instr[24:20]),
    .ex_pc_redirect (ex_pc_redirect),
    .stall_pc (stall_pc),
    .stall_if_id (stall_if_id),
    .flush_if_id (flush_if_id),
    .flush_id_ex (flush_id_ex)
  );

  forwarding_unit forwarding_unit_i (
    .id_ex_rs1 (id_ex.rs1),
    .id_ex_rs2 (id_ex.rs2),
    .ex_mem_reg_write (ex_mem.ctrl_sig.reg_write),
    .ex_mem_rd (ex_mem.rd),
    .mem_wb_reg_write (mem_wb.ctrl_sig.reg_write),
    .mem_wb_rd (mem_wb.rd),
    .forward_a (forward_a),
    .forward_b (forward_b)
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

  logic [31:0] fwd_rs1;
  logic [31:0] fwd_rs2;
  logic [31:0] ex_mem_fwd_data;

  // MEM / WB
  logic [31:0] lsu_rdata;
  logic [31:0] wb_data;
  
  // Fetch stage
  assign imem_addr = pc;
  assign instr = imem_rdata;
  assign pc_plus_4 = pc + 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= 32'h0000_0000;
    else if (!stall_pc && !halt) pc <= pc_next;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush_if_id) begin
      if_id <= '{pc: 32'd0, pc_plus_4: 32'd0, instr: NOP_INSTR};
    end
    else if (!stall_if_id && !halt) begin
      if_id <= '{pc: pc, pc_plus_4: pc_plus_4, instr: instr};
    end
  end
  
  always_comb begin
    take_branch = id_ex.ctrl_sig.branch && branch_taken;
    if (id_ex.ctrl_sig.jalr) pc_next = {alu_result[31:1], 1'b0};
    else if (take_branch || id_ex.ctrl_sig.jump) pc_next = alu_result;
    else pc_next = pc_plus_4;
  end

  // Decode stage
  assign opcode = if_id.instr[6:0];
  assign rd = if_id.instr[11:7];
  assign funct3 = if_id.instr[14:12];
  assign rs1 = if_id.instr[19:15];
  assign rs2 = if_id.instr[24:20];
  assign funct7 = if_id.instr[31:25];

  decoder decoder_i(
    .opcode (opcode),
    .funct3 (funct3),
    .funct7 (funct7),
    .ctrl_sig (ctrl_sig)
  );

  imm_gen imm_gen_i(
    .instr (if_id.instr),
    .imm_type (ctrl_sig.imm_type),
    .imm (imm)
  );

  regfile regfile_i (
    .clk (clk),
    .rst_n (rst_n),
    .rs1_addr (rs1),
    .rs2_addr (rs2),
    .rd_addr (mem_wb.rd),
    .rd_data (wb_data),
    .reg_write (mem_wb.ctrl_sig.reg_write),
    .rs1_data (rs1_data),
    .rs2_data (rs2_data)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush_id_ex) begin
      id_ex <= '0;
    end
    else if (!halt) begin
      id_ex <= '{
        opcode: opcode,
        rd: rd,
        funct3: funct3,
        rs1: rs1,
        rs2: rs2,
        imm: imm,
        rs1_data: rs1_data,
        rs2_data: rs2_data,
        pc: if_id.pc,
        pc_plus_4: if_id.pc_plus_4,
        ctrl_sig: ctrl_sig
      };
    end
  end

  // Execute stage
  assign ex_mem_fwd_data = (ex_mem.ctrl_sig.wb_sel == WB_PC4) ? ex_mem.pc_plus_4 : ex_mem.alu_result;

  always_comb begin
    case (forward_a)
      ALU_FORWARD_MUX_ID_EX: fwd_rs1 = id_ex.rs1_data;
      ALU_FORWARD_MUX_MEM_WB: fwd_rs1 = wb_data;
      ALU_FORWARD_MUX_EX_MEM: fwd_rs1 = ex_mem_fwd_data;
      default: fwd_rs1 = id_ex.rs1;
    endcase

    case (forward_b)
      ALU_FORWARD_MUX_ID_EX: fwd_rs2 = id_ex.rs2_data;
      ALU_FORWARD_MUX_MEM_WB: fwd_rs2 = wb_data;
      ALU_FORWARD_MUX_EX_MEM: fwd_rs2 = ex_mem_fwd_data;
      default: fwd_rs2 = id_ex.rs2;
    endcase
  end

  always_comb begin
    case (id_ex.ctrl_sig.alu_src_a)
      ALU_SRC_A_RS1: alu_in_a = fwd_rs1;
      ALU_SRC_A_PC: alu_in_a = id_ex.pc;
      ALU_SRC_A_ZERO: alu_in_a = 32'd0;
      default: alu_in_a = 32'd0;
    endcase

    case (id_ex.ctrl_sig.alu_src_b)
      ALU_SRC_B_RS2: alu_in_b = fwd_rs2;
      ALU_SRC_B_IMM: alu_in_b = id_ex.imm;
      default: alu_in_b = 32'd0;
    endcase
  end

  always_comb begin
    ex_pc_redirect = take_branch || id_ex.ctrl_sig.jump || id_ex.ctrl_sig.jalr;
  end
  
  alu alu_i (
    .a (alu_in_a),
    .b (alu_in_b),
    .alu_op (id_ex.ctrl_sig.alu_op),
    .result (alu_result),
    .zero (zero)
  );

  branch_unit branch_unit_i (
    .rs1_data (fwd_rs1),
    .rs2_data (fwd_rs2),
    .funct3 (branch_funct3_e'(id_ex.funct3)),
    .branch_taken (branch_taken)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) ex_mem <= '0;
    else if (!halt) begin
      ex_mem <= '{
        alu_result: alu_result,
        rs2_data: fwd_rs2,
        pc_plus_4: id_ex.pc_plus_4,
        rd: id_ex.rd,
        ctrl_sig: id_ex.ctrl_sig
      };
    end
  end

  // MEM stage
  assign dmem_re = ex_mem.ctrl_sig.mem_read;
  assign dmem_addr = ex_mem.alu_result;

  lsu lsu_i (
    .addr (ex_mem.alu_result),
    .store_data (ex_mem.rs2_data),
    .funct3 (ex_mem.ctrl_sig.mem_type),
    .mem_write (ex_mem.ctrl_sig.mem_write),
    .mem_rdata (dmem_rdata),
    .mem_wdata (dmem_wdata),
    .mem_byte_mask (dmem_we),
    .load_data (lsu_rdata)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) mem_wb <= '0;
    else if (!halt) begin
      mem_wb <= '{
        pc_plus_4: ex_mem.pc_plus_4,
        alu_result: ex_mem.alu_result,
        lsu_rdata: lsu_rdata,
        rd: ex_mem.rd,
        ctrl_sig: ex_mem.ctrl_sig
      };
    end
  end
  
  // WB stage
  always_comb begin
    case (mem_wb.ctrl_sig.wb_sel)
      WB_ALU: wb_data = mem_wb.alu_result;
      WB_MEM: wb_data = mem_wb.lsu_rdata;
      WB_PC4: wb_data = mem_wb.pc_plus_4;
      default: wb_data = 32'd0;
    endcase
  end

  assign halt = mem_wb.ctrl_sig.halt;
endmodule
