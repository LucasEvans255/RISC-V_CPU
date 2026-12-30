module fw_tb import rv32i_pkg::*; ();

    // 32 MiB of 32-bit words (change to 33554432 only if RAM is byte-addressed)
    localparam int MEM_DEPTH = 64 * 1024 * 1024 / 4; // 8,388,608 words = 32 MiB
    localparam string MEM_HEX = "build/prog.hex";
    localparam logic [31:0] TOHOST_ADDR = 32'h0000_1000;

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
      .MEM_DEPTH (MEM_DEPTH),
      .MEM_FILE  (MEM_HEX)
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
            if (mmio_valid && mmio_addr == TOHOST_ADDR) begin
                tohost_written = 1'b1;
                tohost_val     = mmio_wdata;
            end
            #1;
            cycle_count++;
        end

        $display("\n--- [SoC Halted after %0d cycles] (PC = 0x%08h)---", cycle_count, dut.imem_addr);

        if (!halt) begin
            $display("TIMEOUT: Program did not halt within %0d cycles (PC = 0x%08h).", max_cycles, dut.imem_addr);
            $display("[END] cpu.pc=%h if_pa=%h id_ex.pc=%h ex_mem.pc=%h satp=%h mmu_stall=%b if_fault=%b d_fault=%b",
            dut.cpu_i.pc,
            dut.cpu_i.if_pa,
            dut.cpu_i.id_ex.pc,
            dut.cpu_i.ex_mem.pc,
            dut.cpu_i.satp_out,
            dut.cpu_i.mmu_stall,
            dut.cpu_i.if_fault,
            dut.cpu_i.d_fault);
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
