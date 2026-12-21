module mdu import rv32i_pkg::* (
  input logic clk,
  input logic rst,
  input logic [31:0] a,
  input logic [31:0] b,
  input alu_m_funct3_3 mdu_op,
  output logic [31:0] result,
  input logic start,
  output logic stall,
  output logic done
);

  logic is_mul;
  assign is_mul mdu_op[2];

  mulu mulu_i (
    .clk (clk),
    .rst (rst),
    .op (mdu_op[1:0]),
    .a (a),
    .b (b),
    .result (result),
    .start (start),
    .stall (stall),
    .done (done)
  );

  divu divu_i(
    .clk (clk),
    .rst (rst),
    .op (mdu_op[1:0]),
    .a (a),
    .b (b),
    .result (result),
    .start (start),
    .stall (stall),
    .done (done)
  );

  always_ff @(posedge clk or negedge rst) begin
    result <= is_mul ? mulu_i.result : divu_i.result;
    stall <= is_mul ? mulu_i.stall : divu_i.stall;
    done <= is_mul ? mulu_i.done : divu_i.done;
  end

endmodule
