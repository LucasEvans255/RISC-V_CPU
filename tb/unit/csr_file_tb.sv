module csr_file_tb;
  import rv32i_pkg::*;

  logic        clk;
  logic        rst_n;

  // Zicsr interface
  logic [11:0] csr_addr;
  logic [31:0] csr_wdata;
  csr_op_e     csr_op;
  logic        csr_we;
  logic [31:0] csr_rdata;

  // Interrupt lines
  logic        timer_irq;
  logic        ext_irq;

  // Trap & MRET control
  logic        trap_taken;
  logic [31:0] trap_pc;
  logic [31:0] trap_cause;
  logic        mret_taken;

  // Outputs
  logic        irq_pending;
  logic [31:0] mtvec_out;
  logic [31:0] mepc_out;

  csr_file dut (
    .clk         (clk),
    .rst_n       (rst_n),
    .csr_addr    (csr_addr),
    .csr_wdata   (csr_wdata),
    .csr_op      (csr_op),
    .csr_we      (csr_we),
    .csr_rdata   (csr_rdata),
    .timer_irq   (timer_irq),
    .ext_irq     (ext_irq),
    .trap_taken  (trap_taken),
    .trap_pc     (trap_pc),
    .trap_cause  (trap_cause),
    .mret_taken  (mret_taken),
    .irq_pending (irq_pending),
    .mtvec_out   (mtvec_out),
    .mepc_out    (mepc_out)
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

  initial begin
    // Init inputs
    clk        = 1'b0;
    rst_n      = 1'b0;
    csr_addr   = CSR_MSTATUS;
    csr_wdata  = 32'd0;
    csr_op     = CSR_NOP;
    csr_we     = 1'b0;
    timer_irq  = 1'b0;
    ext_irq    = 1'b0;
    trap_taken = 1'b0;
    trap_pc    = 32'd0;
    trap_cause = 32'd0;
    mret_taken = 1'b0;

    // 1. Reset state checks
    repeat (2) @(posedge clk);
    #1;
    rst_n = 1'b1;
    #1;

    csr_addr = CSR_MSTATUS; #1;
    check_val("Reset mstatus (MPP=3)", csr_rdata, 32'h0000_1800);

    csr_addr = CSR_MISA; #1;
    check_val("Reset misa (RV32I)", csr_rdata, 32'h4000_0100);
    check_bit("Reset irq_pending is 0", irq_pending, 1'b0);

    // 2. CSR_WRITE to mtvec & mscratch (check 4-byte alignment masking on mtvec)
    @(negedge clk);
    csr_addr  = CSR_MTVEC;
    csr_wdata = 32'h0000_1003; // Unaligned low 2 bits should be masked out
    csr_op    = CSR_WRITE;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("mtvec write + alignment mask", csr_rdata, 32'h0000_1000);
    check_val("mtvec_out matches mtvec", mtvec_out, 32'h0000_1000);

    @(negedge clk);
    csr_addr  = CSR_MSCRATCH;
    csr_wdata = 32'hDEAD_BEEF;
    csr_op    = CSR_WRITE;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("mscratch write", csr_rdata, 32'hDEAD_BEEF);

    // 3. Read-only CSR protection (MISA and MIP should ignore writes)
    @(negedge clk);
    csr_addr  = CSR_MISA;
    csr_wdata = 32'hFFFF_FFFF;
    csr_op    = CSR_WRITE;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("misa ignores write", csr_rdata, 32'h4000_0100);

    // 4. CSR_SET and CSR_CLEAR on mie (enable MTIE bit 7 and MEIE bit 11, then clear MEIE)
    @(negedge clk);
    csr_addr  = CSR_MIE;
    csr_wdata = 32'hFFFF_FFFF; // Only bits 7 and 11 should stick
    csr_op    = CSR_SET;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("mie CSR_SET masked to MTIE|MEIE", csr_rdata, 32'h0000_0880);

    @(negedge clk);
    csr_addr  = CSR_MIE;
    csr_wdata = 32'h0000_0800; // Clear MEIE (bit 11)
    csr_op    = CSR_CLEAR;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("mie CSR_CLEAR leaves MTIE", csr_rdata, 32'h0000_0080);

    // 5. Interrupt pending logic (requires both timer_irq & mie.MTIE & mstatus.MIE)
    timer_irq = 1'b1;
    #1;
    csr_addr = CSR_MIP; #1;
    check_val("mip reflects timer_irq (MTIP)", csr_rdata, 32'h0000_0080);
    check_bit("irq_pending=0 while mstatus.MIE=0", irq_pending, 1'b0);

    // Enable global interrupts: set mstatus.MIE (bit 3)
    @(negedge clk);
    csr_addr  = CSR_MSTATUS;
    csr_wdata = 32'h0000_0008;
    csr_op    = CSR_SET;
    csr_we    = 1'b1;
    @(posedge clk); #1;
    csr_we = 1'b0;
    check_val("mstatus with MIE=1", csr_rdata, 32'h0000_1808);
    check_bit("irq_pending=1 when MIE=1, MTIE=1, timer_irq=1", irq_pending, 1'b1);

    // 6. Trap entry (saves mepc/mcause, pushes MIE->MPIE, clears MIE)
    @(negedge clk);
    trap_taken = 1'b1;
    trap_pc    = 32'h0000_0420;
    trap_cause = 32'h8000_0007; // Machine timer interrupt
    @(posedge clk); #1;
    trap_taken = 1'b0;

    check_val("mepc_out latched trap_pc", mepc_out, 32'h0000_0420);
    check_bit("irq_pending masked after trap entry", irq_pending, 1'b0);

    csr_addr = CSR_MCAUSE; #1;
    check_val("mcause latched timer IRQ", csr_rdata, 32'h8000_0007);

    csr_addr = CSR_MSTATUS; #1;
    // MIE (bit 3) -> 0, MPIE (bit 7) -> 1, MPP -> 3 => 0x1880
    check_val("mstatus after trap (MIE=0, MPIE=1)", csr_rdata, 32'h0000_1880);

    // Clear timer_irq as handler would after updating mtimecmp
    timer_irq = 1'b0;

    // 7. MRET (restores MIE <- MPIE, sets MPIE <- 1)
    @(negedge clk);
    mret_taken = 1'b1;
    @(posedge clk); #1;
    mret_taken = 1'b0;

    csr_addr = CSR_MSTATUS; #1;
    // MIE (bit 3) -> 1, MPIE (bit 7) -> 1, MPP -> 3 => 0x1888
    check_val("mstatus after mret (MIE=1, MPIE=1)", csr_rdata, 32'h0000_1888);

    $display("All csr_file tests passed!");
    $finish;
  end

endmodule
