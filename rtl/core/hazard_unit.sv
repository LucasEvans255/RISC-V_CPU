module hazard_unit (
  input logic id_ex_mem_read,
  input logic id_ex_is_amo,
  input logic [4:0] id_ex_rd,
  input logic [4:0] if_id_rs1,
  input logic [4:0] if_id_rs2,
  input logic ex_pc_redirect,
  input logic mdu_stall,
  input logic amo_stall,
  input logic mmu_stall,
  input logic d_fault,

  output logic stall_pc,
  output logic stall_if_id,
  output logic flush_if_id,
  output logic stall_id_ex,
  output logic flush_id_ex,
  output logic stall_ex_mem,
  output logic flush_ex_mem,
  output logic flush_mem_wb
);

  logic load_use_hazard;

  always_comb begin
    stall_pc = 1'b0;
    stall_if_id = 1'b0;
    flush_if_id = 1'b0;
    stall_id_ex = 1'b0;
    flush_id_ex = 1'b0;
    stall_ex_mem = 1'b0;
    flush_ex_mem = 1'b0;
    flush_mem_wb = 1'b0;

    load_use_hazard = (id_ex_mem_read || id_ex_is_amo) &&
                      (id_ex_rd != 5'd0) &&
                      ((id_ex_rd == if_id_rs1) || (id_ex_rd == if_id_rs2));
    if (d_fault) begin
      flush_if_id = 1'b1;
      flush_id_ex = 1'b1;
      flush_ex_mem = 1'b1;
    end
    else if (mmu_stall) begin
      stall_pc = 1'b1;
      stall_if_id = 1'b1;
      stall_id_ex = 1'b1;
      stall_ex_mem = 1'b1;
    end
    else if (mdu_stall) begin
      stall_pc = 1'b1;
      stall_if_id = 1'b1;
      stall_id_ex = 1'b1;
      flush_ex_mem = 1'b1;
    end
    else if (amo_stall) begin
      stall_pc = 1'b1;
      stall_if_id = 1'b1;
      stall_id_ex = 1'b1;
      stall_ex_mem = 1'b1;
      flush_mem_wb = 1'b1;
    end
    else if (ex_pc_redirect) begin
      stall_pc = 1'b0;
      stall_if_id = 1'b0;
      flush_if_id = 1'b1;
      flush_id_ex = 1'b1;
    end
    else if (load_use_hazard) begin
      stall_pc = 1'b1;
      stall_if_id = 1'b1;
      flush_if_id = 1'b0;
      flush_id_ex = 1'b1;
    end
  end

endmodule
