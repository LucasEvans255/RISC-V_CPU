module alu import rv32i_pkg::*; (
  input logic [31:0] a,
  input logic [31:0] b,
  input alu_op_e alu_op,
  output logic [31:0] result,
  output logic zero
);
  
  always_comb begin
    unique case (alu_op)
        ALU_ADD: result = a + b;
        ALU_SUB: result = a - b;
        ALU_XOR: result = a ^ b;
        ALU_OR: result = a | b;
        ALU_AND: result = a & b;
        ALU_SLL: result = a << b[4:0];
        ALU_SRL: result = a >> b[4:0];
        ALU_SRA: result = $unsigned($signed(a) >>> b[4:0]);
        ALU_SLT: result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
        ALU_SLTU: result = (a < b) ? 32'd1 : 32'd0;
        ALU_PASS: result = b;
        default: result = 32'd0;
      endcase
    zero = (result == 0);
  end

endmodule;
