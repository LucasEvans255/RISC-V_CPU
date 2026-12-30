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
 
  input logic timer_irq,
  input logic sw_irq,
  input logic [63:0] mtime,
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
  logic stall_id_ex;
  logic flush_id_ex;
  logic stall_ex_mem;
  logic flush_ex_mem;
  logic flush_mem_wb;
  logic ex_pc_redirect;
  alu_forward_mux_e forward_a;
  alu_forward_mux_e forward_b;

  hazard_unit hazard_unit_i (
    .id_ex_mem_read (id_ex.ctrl_sig.mem_read),
    .id_ex_is_amo (id_ex.ctrl_sig.is_amo),
    .id_ex_rd (id_ex.rd),
    .if_id_rs1 (if_id.instr[19:15]),
    .if_id_rs2 (if_id.instr[24:20]),
    .ex_pc_redirect (ex_pc_redirect),
    .mdu_stall (id_ex.ctrl_sig.is_mtype && !mdu_done),
    .amo_stall (amo_stall),
    .mmu_stall (mmu_stall),
    .d_fault (d_fault),
    .stall_pc (stall_pc),
    .stall_if_id (stall_if_id),
    .flush_if_id (flush_if_id),
    .stall_id_ex (stall_id_ex),
    .flush_id_ex (flush_id_ex),
    .stall_ex_mem (stall_ex_mem),
    .flush_ex_mem (flush_ex_mem),
    .flush_mem_wb (flush_mem_wb)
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
  logic [11:0] funct12;
  logic [31:0] imm;
  ctrl_t ctrl_sig;

  // Execute
  logic [31:0] rs1_data;
  logic [31:0] rs2_data;
  logic [31:0] alu_in_a;
  logic [31:0] alu_in_b;
  logic [31:0] comb_alu_result;
  logic [31:0] mdu_alu_result;
  logic [31:0] alu_result;
  logic branch_taken;
  logic zero;

  logic mdu_start;
  logic mdu_stall;
  logic hazard_mdu_stall;
  logic mdu_done;

  logic [31:0] fwd_rs1;
  logic [31:0] fwd_rs2;
  logic [31:0] ex_mem_fwd_data;

  logic id_ex_valid;
  logic branch_or_jump_ex;
  logic trap_taken_ex;
  logic mret_taken_ex;
  logic sret_taken_ex;
  logic [31:0] trap_pc;
  logic [31:0] trap_cause_ex;
  logic [31:0] trap_val_ex;
  logic [31:0] csr_wdata_ex;
  logic [31:0] csr_rdata_ex;
  logic irq_pending;
  logic [31:0] mtvec_out;
  logic [31:0] stvec_out;
  logic [31:0] mepc_out;
  logic [31:0] sepc_out;
  logic [31:0] satp_out;
  logic [31:0] trap_target;
  priv_e priv_mode_out;
  logic mstatus_sum_out;
  logic mstatus_mxr_out;
  ctrl_t ex_ctrl_gated;
  logic [31:0] ecall_cause;
  logic page_fault;

  // MEM / WB
  logic [31:0] lsu_rdata;
  logic [31:0] wb_data;
  logic [31:0] lsu_wdata;
  logic [3:0] lsu_we;

  logic res_valid;
  logic [31:0] res_addr;
  logic sc_hit;

  amo_state_e amo_state;
  logic [31:0] amo_old_val;
  logic [31:0] amo_new_val;
  logic is_amo_mem;
  logic is_lr_mem;
  logic is_sc_mem;
  logic is_amo_rmw;
  logic amo_stall;
  logic [31:0] mem_wb_rdata;

  logic if_ready;
  logic if_fault;
  logic [31:0] if_pa;
  logic d_req;
  logic d_is_store;
  logic [31:0] d_pa;
  logic d_ready;
  logic d_fault;
  logic ptw_req;
  logic [31:0] ptw_addr;
  logic mmu_stall;

  logic cpu_dmem_re;
  logic [3:0] cpu_dmem_we;

  // debugging bs
  logic [31:0] cycle_cnt;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) cycle_cnt <= 0;
    else cycle_cnt <= cycle_cnt + 1;
  end

  // Fetch stage
  assign imem_addr = if_pa;
  assign instr = imem_rdata;
  assign pc_plus_4 = pc + 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= 32'h8000_0000;
    else if (!stall_pc && !halt) pc <= pc_next;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush_if_id) begin
      if_id <= '{pc: 32'd0, pc_plus_4: 32'd0, instr: 32'd0};
    end
    else if (!stall_if_id && !halt) begin
      if_id <= '{pc: pc, pc_plus_4: pc_plus_4, instr: instr};
    end
  end
 
  always_comb begin
    take_branch = id_ex.ctrl_sig.branch && branch_taken;
    if (trap_taken_ex) pc_next = trap_target;
    else if (mret_taken_ex) pc_next = mepc_out;
    else if (sret_taken_ex) pc_next = sepc_out;
    else if (id_ex.ctrl_sig.is_fence_i || id_ex.ctrl_sig.is_sfence_vma) pc_next = id_ex.pc_plus_4;
    else if (id_ex.ctrl_sig.jalr) pc_next = {alu_result[31:1], 1'b0};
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
  assign funct12 = if_id.instr[31:20];

  decoder decoder_i(
    .opcode (opcode),
    .funct3 (funct3),
    .funct7 (funct7),
    .funct12 (funct12),
    .rs1 (rs1),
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
    else if (!halt && !stall_id_ex) begin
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
  always_comb begin
    unique case (ex_mem.ctrl_sig.wb_sel)
      WB_PC4: ex_mem_fwd_data = ex_mem.pc_plus_4;
      WB_CSR: ex_mem_fwd_data = ex_mem.csr_rdata;
      default: ex_mem_fwd_data = ex_mem.alu_result;
    endcase
  end

  always_comb begin
    case (forward_a)
      ALU_FORWARD_MUX_ID_EX: fwd_rs1 = id_ex.rs1_data;
      ALU_FORWARD_MUX_MEM_WB: fwd_rs1 = wb_data;
      ALU_FORWARD_MUX_EX_MEM: fwd_rs1 = ex_mem_fwd_data;
      default: fwd_rs1 = id_ex.rs1_data;
    endcase

    case (forward_b)
      ALU_FORWARD_MUX_ID_EX: fwd_rs2 = id_ex.rs2_data;
      ALU_FORWARD_MUX_MEM_WB: fwd_rs2 = wb_data;
      ALU_FORWARD_MUX_EX_MEM: fwd_rs2 = ex_mem_fwd_data;
      default: fwd_rs2 = id_ex.rs2_data;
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
 
  assign id_ex_valid = (id_ex.opcode != 7'd0);
  assign branch_or_jump_ex = take_branch || id_ex.ctrl_sig.jump || id_ex.ctrl_sig.jalr;
  assign trap_taken_ex = !halt && (page_fault || id_ex.ctrl_sig.is_ecall || id_ex.ctrl_sig.is_ebreak ||
    (irq_pending && id_ex_valid && !branch_or_jump_ex && !id_ex.ctrl_sig.is_mret && !id_ex.ctrl_sig.is_sret));
  assign mret_taken_ex = !halt && id_ex.ctrl_sig.is_mret && !id_ex.ctrl_sig.is_ecall && !id_ex.ctrl_sig.is_ebreak;
  assign sret_taken_ex = !halt && id_ex.ctrl_sig.is_sret && !id_ex.ctrl_sig.is_ecall && !id_ex.ctrl_sig.is_ebreak;
  assign ex_pc_redirect = branch_or_jump_ex || trap_taken_ex || mret_taken_ex || sret_taken_ex || id_ex.ctrl_sig.is_fence_i || id_ex.ctrl_sig.is_sfence_vma;
  assign csr_wdata_ex = id_ex.ctrl_sig.csr_imm ? {27'd0, id_ex.rs1} : fwd_rs1;
  assign page_fault = d_fault || if_fault;
 
  always_comb begin
    unique case (priv_mode_out)
      PRIV_U: ecall_cause = 32'h0000_0008;
      PRIV_S: ecall_cause = 32'h0000_0009;
      default: ecall_cause = 32'h0000_000B;
    endcase
  end

  assign trap_pc =
    d_fault ? ex_mem.pc :
    if_fault ? pc :
    id_ex.pc;

  assign trap_cause_ex =
    d_fault ? (d_is_store ? 32'd15 : 32'd13) :
    if_fault ? 32'd12 :
    id_ex.ctrl_sig.is_ecall ? ecall_cause :
    id_ex.ctrl_sig.is_ebreak ? 32'd3 :
    (timer_irq ? 32'h8000_0007 : 32'h8000_0003);

  assign trap_val_ex =
    d_fault ? ex_mem.alu_result :
    if_fault ? pc :
    id_ex.ctrl_sig.is_ebreak ? id_ex.pc :
    32'd0;

  csr_file csr_file_i (
    .clk (clk),
    .rst_n (rst_n),
    .mtime_in (mtime),
    .csr_addr (id_ex.imm[11:0]),
    .csr_wdata (csr_wdata_ex),
    .csr_op (id_ex.ctrl_sig.csr_op),
    .csr_we (id_ex.ctrl_sig.csr_we && !trap_taken_ex && !halt && !stall_id_ex),
    .csr_rdata (csr_rdata_ex),
    .timer_irq (timer_irq),
    .sw_irq (sw_irq),
    .ext_irq (1'b0),
    .trap_taken (trap_taken_ex),
    .trap_pc (trap_pc),
    .trap_cause (trap_cause_ex),
    .trap_val (trap_val_ex),
    .mret_taken (mret_taken_ex && !stall_id_ex),
    .sret_taken (sret_taken_ex && !stall_id_ex),
    .irq_pending (irq_pending),
    .trap_target (trap_target),
    .mtvec_out (mtvec_out),
    .stvec_out (stvec_out),
    .mepc_out (mepc_out),
    .sepc_out (sepc_out),
    .satp_out (satp_out),
    .priv_mode_out (priv_mode_out),
    .mstatus_sum_out (mstatus_sum_out),
    .mstatus_mxr_out (mstatus_mxr_out)
  );
 
  assign alu_result = id_ex.ctrl_sig.is_mtype ? mdu_alu_result :
                      id_ex.ctrl_sig.is_amo ? fwd_rs1 : comb_alu_result;

  alu alu_i (
    .a (alu_in_a),
    .b (alu_in_b),
    .alu_op (id_ex.ctrl_sig.alu_op),
    .result (comb_alu_result),
    .zero (zero)
  );
 
  assign mdu_start = id_ex.ctrl_sig.is_mtype && !mdu_stall && !mdu_done;

  mdu mdu_i (
    .clk (clk),
    .rst (rst_n),
    .a (alu_in_a),
    .b (alu_in_b),
    .mdu_op (alu_m_funct3_e'(id_ex.ctrl_sig.mdu_op)),
    .result (mdu_alu_result),
    .start (mdu_start),
    .stall (mdu_stall),
    .done (mdu_done)
  );

  branch_unit branch_unit_i (
    .rs1_data (fwd_rs1),
    .rs2_data (fwd_rs2),
    .funct3 (branch_funct3_e'(id_ex.funct3)),
    .branch_taken (branch_taken)
  );

  always_comb begin
    ex_ctrl_gated = id_ex.ctrl_sig;
    if (trap_taken_ex) begin
      ex_ctrl_gated.reg_write = 1'b0;
      ex_ctrl_gated.mem_read = 1'b0;
      ex_ctrl_gated.mem_write = 1'b0;
      ex_ctrl_gated.csr_we = 1'b0;
      ex_ctrl_gated.halt = 1'b0;
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush_ex_mem) ex_mem <= '0;
    else if (!halt && !stall_ex_mem) begin
      ex_mem <= '{
        alu_result: alu_result,
        rs2_data: fwd_rs2,
        pc_plus_4: id_ex.pc_plus_4,
        rd: id_ex.rd,
        csr_rdata: csr_rdata_ex,
        pc: id_ex.pc,
        ctrl_sig: ex_ctrl_gated
      };
    end
  end

  // MEM stage
  assign cpu_dmem_re = ex_mem.ctrl_sig.mem_read || is_lr_mem || (is_amo_rmw && amo_state == AMO_IDLE);
  assign cpu_dmem_we = ((is_sc_mem && sc_hit) || (is_amo_rmw && amo_state == AMO_WRITE)) ? 4'b1111 : lsu_we;

  assign d_req = cpu_dmem_re || (|cpu_dmem_we) || is_amo_mem;
  assign d_is_store = (|cpu_dmem_we) || is_amo_rmw;

  assign dmem_addr = ptw_req ? ptw_addr : d_pa;
  assign dmem_re = ptw_req ? 1'b1 : (d_fault ? 1'b0 : cpu_dmem_re);
  assign dmem_we = ptw_req ? 4'b0000 : (d_fault ? 4'b0000 : cpu_dmem_we);

  assign dmem_wdata = is_sc_mem ? ex_mem.rs2_data : (is_amo_rmw && (amo_state == AMO_WRITE) ? amo_new_val : lsu_wdata);
  assign mem_wb_rdata =
    is_lr_mem ? dmem_rdata :
    is_sc_mem ? (sc_hit ? 32'd0 : 32'd1) :
    (is_amo_rmw && (amo_state == AMO_WRITE)) ? amo_old_val : lsu_rdata;

  mmu mmu_i (
    .clk (clk),
    .rst_n (rst_n),
    .satp (satp_out),
    .priv_mode (priv_mode_out),
    .mstatus_sum (mstatus_sum_out),
    .mstatus_mxr (mstatus_mxr_out),
    .tlb_flush (id_ex.ctrl_sig.is_sfence_vma && !mmu_stall),
    .if_req (!halt),
    .if_va (pc),
    .if_pa (if_pa),
    .if_ready (if_ready),
    .if_fault (if_fault),
    .d_req (d_req),
    .d_is_store (d_is_store),
    .d_va (ex_mem.alu_result),
    .d_pa (d_pa),
    .d_ready (d_ready),
    .d_fault (d_fault),
    .ptw_req (ptw_req),
    .ptw_addr (ptw_addr),
    .ptw_rdata (dmem_rdata),
    .mmu_stall (mmu_stall)
  );

  lsu lsu_i (
    .addr (ex_mem.alu_result),
    .store_data (ex_mem.rs2_data),
    .funct3 (ex_mem.ctrl_sig.mem_type),
    .mem_write (ex_mem.ctrl_sig.mem_write),
    .mem_rdata (dmem_rdata),
    .mem_wdata (lsu_wdata),
    .mem_byte_mask (lsu_we),
    .load_data (lsu_rdata)
  );

  assign sc_hit = res_valid && (res_addr == ex_mem.alu_result);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      res_valid <= 1'b0;
      res_addr <= 32'd0;
    end
    else if ((ex_mem.ctrl_sig.is_amo && (ex_mem.ctrl_sig.amo_op != AMO_LR)) ||
        ex_mem.ctrl_sig.mem_write && (ex_mem.alu_result[31:2] == res_addr[31:2]) ||
        trap_taken_ex ||
        mret_taken_ex ||
        sret_taken_ex) begin
      res_valid <= 1'b0;
    end
    else if (ex_mem.ctrl_sig.is_amo && (ex_mem.ctrl_sig.amo_op == AMO_LR) && !mmu_stall) begin
      res_valid <= 1'b1;
      res_addr <= ex_mem.alu_result;
    end
  end
 
  assign is_amo_mem = ex_mem.ctrl_sig.is_amo;
  assign is_lr_mem = is_amo_mem && (ex_mem.ctrl_sig.amo_op == AMO_LR);
  assign is_sc_mem = is_amo_mem && (ex_mem.ctrl_sig.amo_op == AMO_SC);
  assign is_amo_rmw = is_amo_mem && !is_lr_mem && !is_sc_mem;
  assign amo_stall = is_amo_rmw && (amo_state == AMO_IDLE);

  always_comb begin
    unique case (ex_mem.ctrl_sig.amo_op)
      AMO_SWAP: amo_new_val = ex_mem.rs2_data;
      AMO_ADD: amo_new_val = amo_old_val + ex_mem.rs2_data;
      AMO_XOR: amo_new_val = amo_old_val ^ ex_mem.rs2_data;
      AMO_AND: amo_new_val = amo_old_val & ex_mem.rs2_data;
      AMO_OR: amo_new_val = amo_old_val | ex_mem.rs2_data;
      AMO_MIN: amo_new_val = ($signed(amo_old_val) < $signed(ex_mem.rs2_data)) ? amo_old_val : ex_mem.rs2_data;
      AMO_MAX: amo_new_val = ($signed(amo_old_val) > $signed(ex_mem.rs2_data)) ? amo_old_val : ex_mem.rs2_data;
      AMO_MINU: amo_new_val = (amo_old_val < ex_mem.rs2_data) ? amo_old_val : ex_mem.rs2_data;
      AMO_MAXU: amo_new_val = (amo_old_val > ex_mem.rs2_data) ? amo_old_val : ex_mem.rs2_data;
      default: amo_new_val = ex_mem.rs2_data;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      amo_state <= AMO_IDLE;
      amo_old_val <= 32'd0;
    end else if (!halt && !mmu_stall) begin
      if (is_amo_rmw && (amo_state == AMO_IDLE)) begin
        amo_old_val <= dmem_rdata;
        amo_state <= AMO_WRITE;
      end
      else if (amo_state == AMO_WRITE) begin
        amo_state <= AMO_IDLE;
      end
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush_mem_wb) begin
      mem_wb <= '0;
    end
    else if (!halt && !stall_ex_mem) begin
      mem_wb <= '{
        pc_plus_4: ex_mem.pc_plus_4,
        alu_result: ex_mem.alu_result,
        lsu_rdata: mem_wb_rdata,
        rd: ex_mem.rd,
        csr_rdata: ex_mem.csr_rdata,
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
      WB_CSR: wb_data = mem_wb.csr_rdata;
      default: wb_data = 32'd0;
    endcase
  end

  assign halt = mem_wb.ctrl_sig.halt;
endmodule
