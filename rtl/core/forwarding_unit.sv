module forwarding_unit import rv32i_pkg::*; (
  input logic [4:0] id_ex_rs1,
  input logic [4:0] id_ex_rs2,

  input logic ex_mem_reg_write,
  input logic [4:0] ex_mem_rd,

  input logic mem_wb_reg_write,
  input logic [4:0] mem_wb_rd,

  output alu_forward_mux_e forward_a,
  output alu_forward_mux_e forward_b
);

  always_comb begin
    forward_a = ALU_FORWARD_MUX_ID_EX;
    forward_b = ALU_FORWARD_MUX_ID_EX;

    if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs1)) begin
      forward_a = ALU_FORWARD_MUX_EX_MEM;
    end
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs1)) begin
      forward_a = ALU_FORWARD_MUX_MEM_WB;
    end

    if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs2)) begin
      forward_b = ALU_FORWARD_MUX_EX_MEM;
    end
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs2)) begin
      forward_b = ALU_FORWARD_MUX_MEM_WB;
    end
  end

endmodule
