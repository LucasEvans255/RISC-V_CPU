module fw_tb import rv32i_pkg::*; ();

    localparam int    IMEM_DEPTH = 16384;
    localparam int    DMEM_DEPTH = 16384;
    localparam string IMEM_HEX   = "build/imem.hex";
    localparam string DMEM_HEX   = "build/dmem.hex";

    logic            clk;
    logic            rst_n;
    logic            halt;
    logic            mmio_valid;
    logic [XLEN-1:0] mmio_addr;
    logic [XLEN-1:0] mmio_wdata;

    int          cycle_count;
    int          max_cycles;
    logic        tohost_written;
    logic [31:0] tohost_val;

    soc_top #(
        .IMEM_DEPTH (IMEM_DEPTH),
        .DMEM_DEPTH (DMEM_DEPTH),
        .IMEM_FILE  (IMEM_HEX),
        .DMEM_FILE  (DMEM_HEX)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .halt       (halt),
        .mmio_valid (mmio_valid),
        .mmio_addr  (mmio_addr),
        .mmio_wdata (mmio_wdata)
    );

    // 10ns clock (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, fw_tb);

        // Allow overriding timeout via +MAX_CYCLES=50000 on the command line
        if (!$value$plusargs("MAX_CYCLES=%d", max_cycles)) begin
            max_cycles = 10000;
        end

        cycle_count    = 0;
        tohost_written = 1'b0;
        tohost_val     = 32'd0;

        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        #1;
        rst_n = 1'b1;

        $display("--- [RV32I SoC Booted] ---");

        while (!halt && cycle_count < max_cycles) begin
            @(posedge clk);
            if (mmio_valid) begin
                if (mmio_addr == 32'h8000_0000) begin
                    // Stream UART character live to terminal
                    $write("%c", mmio_wdata[7:0]);
                    $fflush();
                end else if (mmio_addr == 32'h8000_0004) begin
                    tohost_written = 1'b1;
                    tohost_val     = mmio_wdata;
                end
            end
            #1;
            cycle_count++;
        end

        $display("\n--- [SoC Halted after %0d cycles] ---", cycle_count);

        if (!halt) begin
            $display("TIMEOUT: Program did not halt within %0d cycles (PC = 0x%08h).", max_cycles, dut.imem_addr);
            $fatal(1);
        end

        if (tohost_written) begin
            if (tohost_val == 32'd0) begin
                $display("EXIT STATUS: PASS (tohost = 0)");
                $finish;
            end else begin
                $display("EXIT STATUS: FAIL (tohost = %0d / 0x%08h)", tohost_val, tohost_val);
                $fatal(1);
            end
        end else begin
            $display("EXIT STATUS: Halted cleanly (no tohost status written)");
        end

        $finish;
    end

endmodule
