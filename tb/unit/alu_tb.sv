import rv32i_pkg::*;

module alu_tb;
  logic [31:0] a;
  logic [31:0] b;
  alu_op_e alu_op;
  logic [31:0] result;
  logic zero;

  alu dut (
    .a (a),
    .b (b),
    .alu_op (alu_op),
    .result (result),
    .zero (zero)
  );

  task automatic check (
    input alu_op_e op,
    input logic [31:0] in_a,
    input logic [31:0] in_b,
    input logic [31:0] expected_res,
    input logic expected_zero,
    input string test_name
  );
    alu_op = op;
    a = in_a;
    b = in_b;
    #1;
    if (result !== expected_res || zero !== expected_zero) begin
      $error("FAIL [%s]: op=%s a=0x%08h b=0x%08g -> got res=0x%0h (zero=%b), expected res=0x%08h (zero=%b",
        test_name, op.name(), in_a, in_b, result, zero, expected_res, expected_zero);
      $fatal(1);
    end
  endtask

  initial begin
    $dumpfile("build/wave.vcd");
    $dumpvars(0, alu_tb);

    // 1. Addition & Subtraction (including wrap-around / negative results)
    check(ALU_ADD,  32'd15,        32'd27,        32'd42,        1'b0, "ADD basic");
    check(ALU_ADD,  32'hFFFF_FFFF, 32'd1,         32'd0,         1'b1, "ADD overflow to zero");
    check(ALU_SUB,  32'd50,        32'd50,        32'd0,         1'b1, "SUB equal -> zero");
    check(ALU_SUB,  32'd10,        32'd15,        32'hFFFF_FFFB, 1'b0, "SUB negative (-5)");

    // 2. Bitwise Logic
    check(ALU_XOR,  32'hAAAA_5555, 32'hFFFF_0000, 32'h5555_5555, 1'b0, "XOR");
    check(ALU_OR,   32'h00F0_0000, 32'h0000_0F00, 32'h00F0_0F00, 1'b0, "OR");
    check(ALU_AND,  32'hFFFF_0000, 32'h0F0F_0F0F, 32'h0F0F_0000, 1'b0, "AND");

    // 3. Shifts (verifying 5-bit shamt masking and logical vs. arithmetic right shift)
    check(ALU_SLL,  32'h0000_0001, 32'd4,         32'h0000_0010, 1'b0, "SLL basic");
    check(ALU_SLL,  32'h0000_0001, 32'd36,        32'h0000_0010, 1'b0, "SLL shamt[4:0] mask (36 -> 4)");
    check(ALU_SRL,  32'h8000_0000, 32'd4,         32'h0800_0000, 1'b0, "SRL logical (zero-fill)");
    check(ALU_SRA,  32'h8000_0000, 32'd4,         32'hF800_0000, 1'b0, "SRA arithmetic (sign-extend 1s)");
    check(ALU_SRA,  32'h4000_0000, 32'd4,         32'h0400_0000, 1'b0, "SRA positive (sign-extend 0s)");

    // 4. Signed vs. Unsigned Set Less Than
    check(ALU_SLT,  32'hFFFF_FFFF, 32'd1,         32'd1,         1'b0, "SLT signed (-1 < 1 == 1)");
    check(ALU_SLTU, 32'hFFFF_FFFF, 32'd1,         32'd0,         1'b1, "SLTU unsigned (0xFFFFFFFF < 1 == 0)");
    check(ALU_SLT,  32'd5,         32'd5,         32'd0,         1'b1, "SLT equal -> 0");

    $display("ALL ALU UNIT TESTS PASSED!");
    $finish;
  end
  endmodule;

