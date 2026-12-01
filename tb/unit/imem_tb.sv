module imem_tb import rv32i_pkg::*; ();

    localparam int    DEPTH    = 64;
    localparam string HEX_PATH = "build/test_imem.hex";

    logic [XLEN-1:0] addr;
    logic [XLEN-1:0] rdata;
    logic [31:0]     expected_mem [0:DEPTH-1];

    // Generate a deterministic .hex file before elaboration/simulation starts
    initial begin
        int fd;
        fd = $fopen(HEX_PATH, "w");
        if (fd == 0) begin
            $display("FAIL: Could not open %s for writing!", HEX_PATH);
            $fatal(1);
        end
        for (int i = 0; i < DEPTH; i++) begin
            // Distinct recognizable pattern per word (e.g., 0x1000_0013 + index*4)
            expected_mem[i] = 32'hA500_0000 | (i << 8) | 8'h13;
            $fdisplay(fd, "%08h", expected_mem[i]);
        end
        $fclose(fd);
    end

    imem #(
        .DEPTH    (DEPTH),
        .MEM_FILE (HEX_PATH)
    ) dut (
        .addr  (addr),
        .rdata (rdata)
    );

    task automatic dump_and_fail(
        input string       test_name,
        input logic [31:0] test_addr,
        input logic [31:0] exp_val,
        input logic [31:0] got_val
    );
        $display("\n=================================================================");
        $display("FAIL [%s]", test_name);
        $display("-----------------------------------------------------------------");
        $display("  Field   | Expected         | Got");
        $display("  --------+------------------+------------------");
        $display("  addr    | 32'h%08h     | 32'h%08h", test_addr, addr);
        $display("  rdata   | 32'h%08h     | 32'h%08h     <-- MISMATCH", exp_val, got_val);
        $display("=================================================================\n");
        $fatal(1);
    endtask

    task automatic check_fetch(
        input string       test_name,
        input logic [31:0] test_addr,
        input logic [31:0] exp_val
    );
        addr = test_addr;
        #1; // Allow combinational read propagation
        if (rdata !== exp_val) begin
            dump_and_fail(test_name, test_addr, exp_val, rdata);
        end
    endtask

    initial begin
        $dumpfile("build/imem_wave.vcd");
        $dumpvars(0, imem_tb);

        addr = 32'd0;
        #2; // Wait for initial $readmemh block in DUT to finish

        // 1. Sequential word-aligned PC sweep (0x00, 0x04, 0x08, ...)
        for (int i = 0; i < DEPTH; i++) begin
            check_fetch($sformatf("Word Fetch [%0d]", i), i * 4, expected_mem[i]);
        end

        // 2. Sub-word byte offsets (addr[1:0]) should map to the same 32-bit word
        for (int i = 0; i < 8; i++) begin
            for (int byte_off = 0; byte_off < 4; byte_off++) begin
                check_fetch(
                    $sformatf("Byte Offset +%0d on Word %0d", byte_off, i),
                    (i * 4) + byte_off,
                    expected_mem[i]
                );
            end
        end

        // 3. Upper address bits beyond $clog2(DEPTH)+2 should not produce X
        check_fetch("Upper Address Bits Ignored", 32'h8000_000C, expected_mem[3]);

        $display("ALL IMEM TESTS PASSED (%0d words verified)!", DEPTH);
        $finish;
    end

endmodule
