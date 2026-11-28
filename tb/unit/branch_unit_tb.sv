module branch_unit_tb import rv32i_pkg::*; ();

    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [2:0]  funct3;
    logic        branch_taken;

    branch_unit dut (
        .rs1_data     (rs1_data),
        .rs2_data     (rs2_data),
        .funct3       (funct3),
        .branch_taken (branch_taken)
    );

    task automatic check(
        input logic [2:0]  f3,
        input logic [31:0] a,
        input logic [31:0] b,
        input logic        expected_taken,
        input string       test_name
    );
        funct3   = f3;
        rs1_data = a;
        rs2_data = b;
        #1;

        if (branch_taken !== expected_taken) begin
            $error("FAIL [%s]: funct3=3'b%03b rs1=0x%08h rs2=0x%08h -> got %0b, expected %0b",
                   test_name, f3, a, b, branch_taken, expected_taken);
            $fatal(1);
        end
    endtask

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, branch_unit_tb);

        // 1. BEQ (3'b000)
        check(BR_EQ,  32'd42,          32'd42,         1'b1, "BEQ equal positive");
        check(BR_EQ, -32'sd15,        -32'sd15,        1'b1, "BEQ equal negative");
        check(BR_EQ,  32'd42,          32'd43,         1'b0, "BEQ not equal");

        // 2. BNE (3'b001)
        check(BR_NE,  32'd10,          32'd20,         1'b1, "BNE different");
        check(BR_NE,  32'hDEAD_BEEF,   32'hDEAD_BEEF,  1'b0, "BNE equal");

        // 3. BLT (3'b100 - signed)
        check(BR_LT, -32'sd5,          32'sd1,         1'b1, "BLT signed (-5 < 1)");
        check(BR_LT, -32'sd10,        -32'sd2,         1'b1, "BLT signed (-10 < -2)");
        check(BR_LT,  32'sd5,          32'sd5,         1'b0, "BLT equal (5 < 5 == 0)");
        check(BR_LT,  32'sd1,         -32'sd5,         1'b0, "BLT signed (1 < -5 == 0)");

        // 4. BGE (3'b101 - signed)
        check(BR_GE,  32'sd1,         -32'sd5,         1'b1, "BGE signed (1 >= -5)");
        check(BR_GE, -32'sd5,         -32'sd5,         1'b1, "BGE signed equal (-5 >= -5)");
        check(BR_GE, -32'sd5,          32'sd1,         1'b0, "BGE signed (-5 >= 1 == 0)");

        // 5. BLTU (3'b110 - unsigned)
        check(BR_LTU, 32'd1,           32'hFFFF_FFFF,  1'b1, "BLTU unsigned (1 < 0xFFFFFFFF)");
        check(BR_LTU, 32'hFFFF_FFFF,   32'd1,          1'b0, "BLTU unsigned (0xFFFFFFFF < 1 == 0)");
        check(BR_LTU, 32'd7,           32'd7,          1'b0, "BLTU equal");

        // 6. BGEU (3'b111 - unsigned)
        check(BR_GEU, 32'hFFFF_FFFF,   32'd1,          1'b1, "BGEU unsigned (0xFFFFFFFF >= 1)");
        check(BR_GEU, 32'd7,           32'd7,          1'b1, "BGEU equal");
        check(BR_GEU, 32'd1,           32'hFFFF_FFFF,  1'b0, "BGEU unsigned (1 >= 0xFFFFFFFF == 0)");

        // 7. Invalid / unused funct3 encodings must default to 0
        check(3'b010,      32'd5,           32'd5,          1'b0, "Unused funct3 3'b010");
        check(3'b011,      32'd5,           32'd5,          1'b0, "Unused funct3 3'b011");

        $display("ALL BRANCH_UNIT TESTS PASSED!");
        $finish;
    end

endmodule
