module imm_gen_tb import rv32i_pkg::*; ();
  logic [31:0] instr;
  imm_type_e imm_type;
  logic [31:0] imm;

  imm_gen dut (
    .instr (instr),
    .imm_type (imm_type),
    .imm (imm)
  );

  task automatic check(
    input imm_type_e itype,
    input logic [31:0] raw_instr,
    input logic [31:0] expected_imm,
    input string test_name
  );
    imm_type = itype;
    instr = raw_instr;
    #1;

    if (imm != expected_imm) begin
      $error("FAIL [%s]: type=%s instr=0x%08h -> got 0x%08h, expected 0x%08h",
        test_name, itype.name(), raw_instr, imm, expected_imm);
      $fatal(1);
    end
  endtask

  initial begin
    $dumpfile("build/wave.vcd");
    $dumpvars(0, imm_gen_tb);

    // 1. I-Type: addi x1, x2, 42 (0x02a10093) & addi x1, x2, -16 (0xff010093)
    check(IMM_TYPE_I, 32'h02a1_0093, 32'd42,        "I-type positive (+42)");
    check(IMM_TYPE_I, 32'hff01_0093, -32'sd16,      "I-type negative (-16)");

    // 2. S-Type: sw x3, 20(x2) (0x00312a23) & sw x3, -8(x2) (0xfe312c23)
    check(IMM_TYPE_S, 32'h0031_2a23, 32'd20,        "S-type positive (+20)");
    check(IMM_TYPE_S, 32'hfe31_2c23, -32'sd8,       "S-type negative (-8)");

    // 3. B-Type: beq x1, x2, +12 (0x00208663) & bne x1, x2, -8 (0xfe209ce3)
    check(IMM_TYPE_B, 32'h0020_8663, 32'd12,        "B-type forward (+12)");
    check(IMM_TYPE_B, 32'hfe20_9ce3, -32'sd8,       "B-type backward (-8)");

    // 4. U-Type: lui x5, 0x12345 (0x123452b7) & auipc x5, 0xABCDE (0xabcde297)
    check(IMM_TYPE_U, 32'h1234_52b7, 32'h1234_5000, "U-type upper positive");
    check(IMM_TYPE_U, 32'habcd_e297, 32'habcd_e000, "U-type upper MSB=1");

    // 5. J-Type: jal x1, +32 (0x020000ef) & jal x0, -12 (0xff5ff06f)
    check(IMM_TYPE_J, 32'h0200_00ef, 32'd32,        "J-type forward (+32)");
    check(IMM_TYPE_J, 32'hff5f_f06f, -32'sd12,      "J-type backward (-12)");

    $display("ALL IMM_GEN UNIT TESTS PASSED!");
    $finish;
  end
endmodule
