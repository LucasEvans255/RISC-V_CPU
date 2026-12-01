module hazard_unit (
  input logic id_ex_mem_read,
  input logic [4:0] id_ex_rd,
  input logic [4:0] if_id_rs1,
  input logic [4:0] if_id_rs2,
  input logic ex_pc_redirect,

  output logic stall_pc, // stall loading next instr
  output logic stall_if_id, // stall instr currently in if
  output logic flush_if_id, // flush instr currently in if
  output logic flush_id_ex // flush instr currently in id
);
  
  logic load_use_hazard;

  always_comb begin
    load_use_hazard = (id_ex_mem_read) && 
                      (id_ex_rd != 5'd0) &&
                      ((id_ex_rd == if_id_rs1) || (id_ex_rd == if_id_rs2));

    if (ex_pc_redirect) begin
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
    else begin
      stall_pc = 1'b0;
      stall_if_id = 1'b0;
      flush_if_id = 1'b0;
      flush_id_ex = 1'b0;
    end
  end

endmodule
