module mdu import rv32i_pkg::*; (
  input logic clk,
  input logic rst,
  input logic [31:0] a,
  input logic [31:0] b,
  input alu_m_funct3_e mdu_op,
  output logic [31:0] result,
  input logic start,
  output logic stall,
  output logic done
);

  logic is_mul;
  assign is_mul = ~mdu_op[2];

  logic [31:0] mul_result, div_result;
  logic        mul_stall,  div_stall;
  logic        mul_done,   div_done;

  mulu mulu_i (
    .clk (clk),
    .rst (rst),
    .op (mdu_op[1:0]),
    .a (a),
    .b (b),
    .result (mul_result),
    .start (start && is_mul),
    .stall (mul_stall),
    .done (mul_done)
  );

  divu divu_i(
    .clk (clk),
    .rst (rst),
    .op (mdu_op[1:0]),
    .a (a),
    .b (b),
    .result (div_result),
    .start (start && !is_mul),
    .stall (div_stall),
    .done (div_done)
  );
 
  always_comb begin
    result = is_mul ? mul_result : div_result;
    stall = is_mul ? mul_stall : div_stall;
    done = is_mul ? mul_done : div_done;
  end

endmodule
