module lsu_tb import rv32i_pkg::*; ();

    logic [31:0] addr;
    logic [31:0] store_data;
    logic [2:0]  funct3;
    logic        mem_write;
    logic [31:0] mem_rdata;
    logic [31:0] mem_wdata;
    logic [3:0]  mem_byte_mask;
    logic [31:0] load_data;

    lsu dut (
        .addr        (addr),
        .store_data  (store_data),
        .funct3      (funct3),
        .mem_write   (mem_write),
        .mem_rdata   (mem_rdata),
        .mem_wdata   (mem_wdata),
        .mem_byte_mask (mem_byte_mask),
        .load_data   (load_data)
    );

    task automatic check_store(
        input logic [31:0] t_addr,
        input logic [31:0] t_sdata,
        input logic [2:0]  t_f3,
        input logic        t_mwrite,
        input logic [31:0] exp_wdata,
        input logic [3:0]  exp_ben,
        input string       test_name
    );
        addr       = t_addr;
        store_data = t_sdata;
        funct3     = t_f3;
        mem_write  = t_mwrite;
        mem_rdata  = 32'h0;
        #1;

        if (mem_byte_mask !== exp_ben || (t_mwrite && (mem_wdata !== exp_wdata))) begin
            $error("FAIL [%s]: addr=0x%08h f3=3'b%03b mw=%0b -> got wdata=0x%08h ben=4'b%04b, expected wdata=0x%08h ben=4'b%04b",
                   test_name, t_addr, t_f3, t_mwrite, mem_wdata, mem_byte_mask, exp_wdata, exp_ben);
            $fatal(1);
        end
    endtask

    task automatic check_load(
        input logic [31:0] t_addr,
        input logic [2:0]  t_f3,
        input logic [31:0] t_rdata,
        input logic [31:0] exp_ldata,
        input string       test_name
    );
        addr       = t_addr;
        store_data = 32'h0;
        funct3     = t_f3;
        mem_write  = 1'b0;
        mem_rdata  = t_rdata;
        #1;

        if (load_data !== exp_ldata || mem_byte_mask !== 4'b0000) begin
            $error("FAIL [%s]: addr=0x%08h f3=3'b%03b rdata=0x%08h -> got ldata=0x%08h ben=4'b%04b, expected ldata=0x%08h ben=4'b0000",
                   test_name, t_addr, t_f3, t_rdata, load_data, mem_byte_mask, exp_ldata);
            $fatal(1);
        end
    endtask

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, lsu_tb);

        // ============================================================
        // 1. STORE PATH TESTS (Replicated wdata + byte-enable masks)
        // ============================================================

        // mem_write = 0 must always keep mem_byte_mask = 4'b0000
        check_store(32'h0000_0000, 32'hDEAD_BEEF, 3'b010, 1'b0, 32'h0, 4'b0000, "No write when mem_write=0");

        // SB (3'b000) across all 4 byte offsets
        check_store(32'h0000_0100, 32'h1234_56AB, 3'b000, 1'b1, 32'hABAB_ABAB, 4'b0001, "SB offset 0");
        check_store(32'h0000_0101, 32'h1234_56AB, 3'b000, 1'b1, 32'hABAB_ABAB, 4'b0010, "SB offset 1");
        check_store(32'h0000_0102, 32'h1234_56AB, 3'b000, 1'b1, 32'hABAB_ABAB, 4'b0100, "SB offset 2");
        check_store(32'h0000_0103, 32'h1234_56AB, 3'b000, 1'b1, 32'hABAB_ABAB, 4'b1000, "SB offset 3");

        // SH (3'b001) across lower and upper halfwords
        check_store(32'h0000_0200, 32'hDEAD_CAFE, 3'b001, 1'b1, 32'hCAFE_CAFE, 4'b0011, "SH lower half (offset 0)");
        check_store(32'h0000_0202, 32'hDEAD_CAFE, 3'b001, 1'b1, 32'hCAFE_CAFE, 4'b1100, "SH upper half (offset 2)");

        // SW (3'b010) full word
        check_store(32'h0000_0300, 32'h1357_9BDF, 3'b010, 1'b1, 32'h1357_9BDF, 4'b1111, "SW full word");

        // ============================================================
        // 2. LOAD PATH TESTS (Extraction + Sign/Zero Extension)
        // ============================================================
        // Test word: 32'h81_7F_F0_05
        //   Byte 0 (offset 0) = 8'h05 (positive: MSB=0)
        //   Byte 1 (offset 1) = 8'hF0 (negative: MSB=1)
        //   Byte 2 (offset 2) = 8'h7F (positive: MSB=0)
        //   Byte 3 (offset 3) = 8'h81 (negative: MSB=1)
        //   Half 0 (offset 0) = 16'hF005 (negative: MSB=1)
        //   Half 1 (offset 2) = 16'h817F (negative: MSB=1)

        // LB (3'b000) - signed byte
        check_load(32'h0000_0400, 3'b000, 32'h817F_F005, 32'h0000_0005, "LB offset 0 (positive)");
        check_load(32'h0000_0401, 3'b000, 32'h817F_F005, 32'hFFFF_FFF0, "LB offset 1 (negative)");
        check_load(32'h0000_0402, 3'b000, 32'h817F_F005, 32'h0000_007F, "LB offset 2 (positive)");
        check_load(32'h0000_0403, 3'b000, 32'h817F_F005, 32'hFFFF_FF81, "LB offset 3 (negative)");

        // LBU (3'b100) - unsigned byte
        check_load(32'h0000_0401, 3'b100, 32'h817F_F005, 32'h0000_00F0, "LBU offset 1 (zero-extend)");
        check_load(32'h0000_0403, 3'b100, 32'h817F_F005, 32'h0000_0081, "LBU offset 3 (zero-extend)");

        // LH (3'b001) - signed halfword
        check_load(32'h0000_0400, 3'b001, 32'h817F_F005, 32'hFFFF_F005, "LH lower half (negative)");
        check_load(32'h0000_0402, 3'b001, 32'h817F_F005, 32'hFFFF_817F, "LH upper half (negative)");
        check_load(32'h0000_0400, 3'b001, 32'h7123_4567, 32'h0000_4567, "LH lower half (positive)");
        check_load(32'h0000_0402, 3'b001, 32'h7123_4567, 32'h0000_7123, "LH upper half (positive)");

        // LHU (3'b101) - unsigned halfword
        check_load(32'h0000_0400, 3'b101, 32'h817F_F005, 32'h0000_F005, "LHU lower half (zero-extend)");
        check_load(32'h0000_0402, 3'b101, 32'h817F_F005, 32'h0000_817F, "LHU upper half (zero-extend)");

        // LW (3'b010) - full 32-bit word
        check_load(32'h0000_0400, 3'b010, 32'h817F_F005, 32'h817F_F005, "LW full word");

        $display("ALL LSU TESTS PASSED!");
        $finish;
    end

endmodule
