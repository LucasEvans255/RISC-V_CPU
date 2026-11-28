module regfile_tb;

    logic        clk;
    logic        rst_n;
    logic [4:0]  rs1_addr;
    logic [4:0]  rs2_addr;
    logic [4:0]  rd_addr;
    logic [31:0] rd_data;
    logic        reg_write;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;

    // Instantiate register file
    regfile dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .rs1_addr  (rs1_addr),
        .rs2_addr  (rs2_addr),
        .rd_addr   (rd_addr),
        .rd_data   (rd_data),
        .reg_write (reg_write),
        .rs1_data  (rs1_data),
        .rs2_data  (rs2_data)
    );

    // 10ns clock period (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Helper task to verify both read ports simultaneously
    task automatic check_reads(
        input logic [4:0]  r1,
        input logic [4:0]  r2,
        input logic [31:0] exp1,
        input logic [31:0] exp2,
        input string       test_name
    );
        rs1_addr = r1;
        rs2_addr = r2;
        #1; // Let combinational read paths settle

        if (rs1_data !== exp1 || rs2_data !== exp2) begin
            $error("FAIL [%s]: rs1(x%0d)=0x%08h (exp 0x%08h), rs2(x%0d)=0x%08h (exp 0x%08h)",
                   test_name, r1, rs1_data, exp1, r2, rs2_data, exp2);
            $fatal(1);
        end
    endtask

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, regfile_tb);

        // Initialize inputs and assert active-low reset
        rst_n     = 1'b0;
        reg_write = 1'b0;
        rd_addr   = 5'd0;
        rd_data   = 32'd0;
        rs1_addr  = 5'd0;
        rs2_addr  = 5'd0;

        @(posedge clk);
        #1;
        rst_n = 1'b1;

        // 1. Verify registers are cleared to 0 after reset
        check_reads(5'd0, 5'd1, 32'd0, 32'd0, "Post-reset zero check (x0, x1)");
        check_reads(5'd15, 5'd31, 32'd0, 32'd0, "Post-reset zero check (x15, x31)");

        // 2. Write to x1 and x2 on consecutive clock edges, then read both simultaneously
        @(negedge clk);
        reg_write = 1'b1;
        rd_addr   = 5'd1;
        rd_data   = 32'hDEAD_BEEF;

        @(posedge clk); // x1 latched here
        @(negedge clk);
        rd_addr   = 5'd2;
        rd_data   = 32'hCAFE_BABE;

        @(posedge clk); // x2 latched here
        @(negedge clk);
        reg_write = 1'b0;

        check_reads(5'd1, 5'd2, 32'hDEAD_BEEF, 32'hCAFE_BABE, "Dual-port read x1 and x2");

        // 3. Verify writes to x0 are ignored and x0 always reads 0
        @(negedge clk);
        reg_write = 1'b1;
        rd_addr   = 5'd0;
        rd_data   = 32'hFFFF_FFFF;

        @(posedge clk);
        @(negedge clk);
        reg_write = 1'b0;

        check_reads(5'd0, 5'd1, 32'd0, 32'hDEAD_BEEF, "x0 hardwired zero protection");

        // 4. Verify reg_write=0 prevents overwriting existing registers
        @(negedge clk);
        reg_write = 1'b0;
        rd_addr   = 5'd1;
        rd_data   = 32'h1234_5678;

        @(posedge clk);
        #1;
        check_reads(5'd1, 5'd2, 32'hDEAD_BEEF, 32'hCAFE_BABE, "reg_write=0 blocks write");

        // 5. Verify same-cycle write-before-read forwarding (bypass)
        @(negedge clk);
        reg_write = 1'b1;
        rd_addr   = 5'd5;
        rd_data   = 32'h5555_AAAA;
        check_reads(5'd5, 5'd0, 32'h5555_AAAA, 32'd0, "Same-cycle write-before-read bypass");

        @(posedge clk); // Commit x5 cleanly
        @(negedge clk);
        reg_write = 1'b0;
        check_reads(5'd5, 5'd2, 32'h5555_AAAA, 32'hCAFE_BABE, "Post-commit read of x5");

        $display("ALL REGFILE UNIT TESTS PASSED!");
        $finish;
    end

endmodule
