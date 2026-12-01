module dmem_tb import rv32i_pkg::*; ();

    localparam int    DEPTH    = 64;
    localparam string HEX_PATH = "build/test_dmem.hex";

    logic            clk;
    logic [XLEN-1:0] addr;
    logic [XLEN-1:0] wdata;
    logic [3:0]      we;
    logic            re;
    logic [XLEN-1:0] rdata;

    // Generate a deterministic .hex file with pre-initialized words
    initial begin
        int fd;
        fd = $fopen(HEX_PATH, "w");
        if (fd == 0) begin
            $display("FAIL: Could not open %s for writing!", HEX_PATH);
            $fatal(1);
        end
        $fdisplay(fd, "deadbeef"); // word 0 (0x00)
        $fdisplay(fd, "cafebabe"); // word 1 (0x04)
        $fdisplay(fd, "12345678"); // word 2 (0x08)
        $fdisplay(fd, "00000000"); // word 3 (0x0C)
        $fclose(fd);
    end

    dmem #(
        .DEPTH    (DEPTH),
        .MEM_FILE (HEX_PATH)
    ) dut (
        .clk   (clk),
        .addr  (addr),
        .wdata (wdata),
        .we    (we),
        .re    (re),
        .rdata (rdata)
    );

    // 10ns clock (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic dump_and_fail(
        input string       test_name,
        input logic [31:0] exp_val,
        input logic [31:0] got_val
    );
        $display("\n=================================================================");
        $display("FAIL [%s]", test_name);
        $display("-----------------------------------------------------------------");
        $display("  Field   | Expected         | Got");
        $display("  --------+------------------+------------------");
        $display("  rdata   | 32'h%08h     | 32'h%08h     <-- MISMATCH", exp_val, got_val);
        $display("  --------+------------------+------------------");
        $display("  addr    | (context)        | 32'h%08h", addr);
        $display("  wdata   | (context)        | 32'h%08h", wdata);
        $display("  we      | (context)        | 4'b%04b", we);
        $display("  re      | (context)        | 1'b%01b", re);
        $display("=================================================================\n");
        $fatal(1);
    endtask

    task automatic check_read(
        input string       test_name,
        input logic [31:0] test_addr,
        input logic        test_re,
        input logic [31:0] exp_val
    );
        addr = test_addr;
        re   = test_re;
        #1; // Allow combinational read propagation
        if (rdata !== exp_val) begin
            dump_and_fail(test_name, exp_val, rdata);
        end
    endtask

    task automatic write_word(
        input logic [31:0] test_addr,
        input logic [31:0] test_wdata,
        input logic [3:0]  test_we
    );
        addr  = test_addr;
        wdata = test_wdata;
        we    = test_we;
        @(posedge clk);
        #1;
        we    = 4'b0000;
    endtask

    initial begin
        $dumpfile("build/dmem_wave.vcd");
        $dumpvars(0, dmem_tb);

        addr  = 32'd0;
        wdata = 32'd0;
        we    = 4'b0000;
        re    = 1'b0;
        #2; // Wait for initial $readmemh block in DUT

        // 1. Verify initial .hex preload & read-enable gating
        check_read("Read Gated Off (re=0)",   32'h0000_0000, 1'b0, 32'h0000_0000);
        check_read("Preloaded Word 0 (0x00)", 32'h0000_0000, 1'b1, 32'hDEAD_BEEF);
        check_read("Preloaded Word 1 (0x04)", 32'h0000_0004, 1'b1, 32'hCAFE_BABE);
        check_read("Preloaded Word 2 (0x08)", 32'h0000_0008, 1'b1, 32'h1234_5678);

        // 2. Full 32-bit word write (we = 4'b1111)
        write_word(32'h0000_0010, 32'hAABB_CCDD, 4'b1111);
        check_read("Full Word Write (0x10)", 32'h0000_0010, 1'b1, 32'hAABB_CCDD);

        // 3. Individual byte-lane writes (preserving adjacent bytes)
        write_word(32'h0000_0010, 32'h0000_0011, 4'b0001); // Byte 0 -> 0xAABBCC11
        check_read("Byte 0 Write (we=0001)", 32'h0000_0010, 1'b1, 32'hAABB_CC11);

        write_word(32'h0000_0010, 32'h0000_2200, 4'b0010); // Byte 1 -> 0xAABB2211
        check_read("Byte 1 Write (we=0010)", 32'h0000_0010, 1'b1, 32'hAABB_2211);

        write_word(32'h0000_0010, 32'h0033_0000, 4'b0100); // Byte 2 -> 0xAA332211
        check_read("Byte 2 Write (we=0100)", 32'h0000_0010, 1'b1, 32'hAA33_2211);

        write_word(32'h0000_0010, 32'h4400_0000, 4'b1000); // Byte 3 -> 0x44332211
        check_read("Byte 3 Write (we=1000)", 32'h0000_0010, 1'b1, 32'h4433_2211);

        // 4. Half-word writes (we = 4'b0011 and 4'b1100)
        write_word(32'h0000_0014, 32'h0000_0000, 4'b1111);
        write_word(32'h0000_0014, 32'h0000_BEEF, 4'b0011);
        check_read("Lower Half-Word Write",  32'h0000_0014, 1'b1, 32'h0000_BEEF);

        write_word(32'h0000_0014, 32'hDEAD_0000, 4'b1100);
        check_read("Upper Half-Word Write",  32'h0000_0014, 1'b1, 32'hDEAD_BEEF);

        // 5. Write-enable 4'b0000 protection
        write_word(32'h0000_0014, 32'hFFFF_FFFF, 4'b0000);
        check_read("Write Disabled (we=0)",  32'h0000_0014, 1'b1, 32'hDEAD_BEEF);

        // 6. Sub-word byte offsets & upper address bits
        check_read("Byte Offset +2 Read",    32'h0000_0016, 1'b1, 32'hDEAD_BEEF);
        check_read("Upper Address Masked",   32'h8000_0014, 1'b1, 32'hDEAD_BEEF);

        $display("ALL DMEM TESTS PASSED!");
        $finish;
    end

endmodule
