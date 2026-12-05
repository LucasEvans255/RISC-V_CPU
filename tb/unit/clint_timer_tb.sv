module clint_timer_tb;

  logic        clk;
  logic        rst_n;
  logic [15:0] addr_offset;
  logic [31:0] wdata;
  logic [3:0]  we;
  logic        re;
  logic [31:0] rdata;
  logic        timer_irq;

  // Standard CLINT register offsets
  localparam logic [15:0] MTIMECMP_LO = 16'h4000;
  localparam logic [15:0] MTIMECMP_HI = 16'h4004;
  localparam logic [15:0] MTIME_LO    = 16'hBFF8;
  localparam logic [15:0] MTIME_HI    = 16'hBFFC;

  clint_timer dut (
    .clk         (clk),
    .rst_n       (rst_n),
    .addr_offset (addr_offset),
    .wdata       (wdata),
    .we          (we),
    .re          (re),
    .rdata       (rdata),
    .timer_irq   (timer_irq)
  );

  // 10ns clock
  always #5 clk = ~clk;

  task automatic check_val(
    input string       name,
    input logic [31:0] got,
    input logic [31:0] exp
  );
    if (got !== exp) begin
      $error("FAIL [%s]: got 32'h%08h, expected 32'h%08h", name, got, exp);
      $fatal(1);
    end else begin
      $display("PASS: %s (0x%08h)", name, got);
    end
  endtask

  task automatic check_bit(
    input string name,
    input logic  got,
    input logic  exp
  );
    if (got !== exp) begin
      $error("FAIL [%s]: got %0b, expected %0b", name, got, exp);
      $fatal(1);
    end else begin
      $display("PASS: %s (%0b)", name, got);
    end
  endtask

  task automatic mmio_write(
    input logic [15:0] offset,
    input logic [31:0] data,
    input logic [3:0]  byte_we = 4'b1111
  );
    @(negedge clk);
    addr_offset = offset;
    wdata       = data;
    we          = byte_we;
    @(posedge clk);
    #1;
    we          = 4'b0000;
  endtask

  task automatic mmio_read(
    input  logic [15:0] offset,
    output logic [31:0] data
  );
    addr_offset = offset;
    re          = 1'b1;
    #1;
    data        = rdata;
    re          = 1'b0;
  endtask

  logic [31:0] rd_val;

  initial begin
    clk         = 1'b0;
    rst_n       = 1'b0;
    addr_offset = 16'd0;
    wdata       = 32'd0;
    we          = 4'b0000;
    re          = 1'b0;

    // 1. Reset state checks
    repeat (2) @(posedge clk);
    #1;
    rst_n = 1'b1;
    #1;

    check_bit("Reset timer_irq is 0", timer_irq, 1'b0);

    mmio_read(MTIMECMP_LO, rd_val);
    check_val("Reset mtimecmp_lo", rd_val, 32'hFFFF_FFFF);

    mmio_read(MTIMECMP_HI, rd_val);
    check_val("Reset mtimecmp_hi", rd_val, 32'hFFFF_FFFF);

    // Check read enable gating (rdata == 0 when re == 0)
    addr_offset = MTIMECMP_LO;
    re          = 1'b0;
    #1;
    check_val("rdata is 0 when re == 0", rdata, 32'd0);

    // 2. Verify mtime increments every cycle
    mmio_write(MTIME_LO, 32'd0);
    mmio_write(MTIME_HI, 32'd0);
    repeat (5) @(posedge clk);
    #1;
    mmio_read(MTIME_LO, rd_val);
    check_val("mtime increments after 5 cycles", rd_val, 32'd5);

    // 3. Configure mtimecmp = 15 (hi=0, lo=15) and wait for timer_irq
    mmio_write(MTIMECMP_HI, 32'd0);
    mmio_write(MTIMECMP_LO, 32'd15);

    // Right after writing mtimecmp_lo, mtime is 7 < 15 -> timer_irq should be 0
    check_bit("timer_irq=0 while mtime < mtimecmp", timer_irq, 1'b0);

    // Advance until mtime reaches 15
    while (!timer_irq) begin
      @(posedge clk);
      #1;
    end

    mmio_read(MTIME_LO, rd_val);
    check_val("timer_irq fired at mtime == 15", rd_val, 32'd15);
    check_bit("timer_irq is asserted", timer_irq, 1'b1);

    // 4. Acknowledge interrupt by pushing mtimecmp ahead to 50
    mmio_write(MTIMECMP_LO, 32'd50);
    check_bit("timer_irq clears when mtimecmp updated ahead", timer_irq, 1'b0);

    // 5. Verify byte-masked write on mtimecmp_lo (update only byte 1: 50 = 0x32 -> 0x0232 = 562)
    mmio_write(MTIMECMP_LO, 32'h0000_0200, 4'b0010);
    mmio_read(MTIMECMP_LO, rd_val);
    check_val("Byte-masked write on mtimecmp_lo", rd_val, 32'h0000_0232);

    // 6. Verify 64-bit upper half comparison (mtime_hi = 1, mtimecmp_hi = 1)
    mmio_write(MTIME_LO, 32'h0000_0232);
    mmio_write(MTIMECMP_HI, 32'd2);
    mmio_write(MTIME_HI, 32'd1);
    check_bit("timer_irq=0 when mtime_hi (1) < mtimecmp_hi (2)", timer_irq, 1'b0);

    mmio_write(MTIME_HI, 32'd2);
    check_bit("timer_irq=1 when mtime_hi (2) == mtimecmp_hi (2) and lo >= lo", timer_irq, 1'b1);
    $display("All clint_timer tests passed!");
    $finish;
  end

endmodule
