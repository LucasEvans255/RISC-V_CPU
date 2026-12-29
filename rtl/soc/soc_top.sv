module soc_top import rv32i_pkg::*; #(
  /* parameter int IMEM_DEPTH = 16384,
  parameter int DMEM_DEPTH = 16384,
  parameter string IMEM_FILE = "",
  parameter string DMEM_FILE = "" */
  parameter int MEM_DEPTH = 32768,
  parameter string MEM_FILE = ""
) (
  input logic clk,
  input logic rst_n,
  output logic halt,
  output logic mmio_valid,
  output logic [31:0] mmio_addr,
  output logic [31:0] mmio_wdata
);

  logic [31:0] imem_addr;
  logic [31:0] imem_rdata;

  logic [31:0] dmem_addr;
  logic [31:0] dmem_wdata;
  logic [3:0] dmem_we;
  logic dmem_re;
  logic [31:0] dmem_rdata;
  
  logic sel_tohost;
  logic [3:0] ram_we;
  logic ram_re;

  logic clint_sel;
  logic [31:0] clint_rdata;
  logic timer_irq;
  logic sw_irq;
  logic [63:0] mtime;

  logic uart_sel;
  logic [31:0] uart_rdata;

  logic ram_sel;
  logic [31:0] ram_rdata;

  assign clint_sel = (dmem_addr[31:16] == 16'h0200);
  assign uart_sel = (dmem_addr[31:8] == 24'h1000_00);
  assign ram_sel = (dmem_addr >= 32'h8000_0000);
 
  assign tohost_sel = (dmem_addr == 32'h0000_1000);
  assign mmio_valid = (|dmem_we) && tohost_sel;
  assign ram_we = tohost_sel ? 4'b0000 : dmem_we;
  assign ram_re = tohost_sel ? 1'b0 : dmem_re;

  assign mmio_valid = tohost_sel & (|dmem_we);
  assign mmio_addr = dmem_addr;
  assign mmio_wdata = dmem_wdata;

  always_comb begin
    if (clint_sel) dmem_rdata = clint_rdata;
    else if (uart_sel) dmem_rdata = uart_rdata;
    else if (ram_sel) dmem_rdata = ram_rdata;
    else dmem_rdata = 32'd0;
  end

  cpu cpu_i(
    .clk (clk),
    .rst_n (rst_n),
    .imem_addr (imem_addr),
    .imem_rdata (imem_rdata),
    .dmem_addr (dmem_addr),
    .dmem_wdata (dmem_wdata),
    .dmem_we (dmem_we),
    .dmem_re (dmem_re),
    .dmem_rdata (clint_sel ? clint_rdata : dmem_rdata),
    .timer_irq (timer_irq),
    .sw_irq (sw_irq),
    .mtime (mtime),
    .halt (halt)
  );

  /* imem #(
    .DEPTH (IMEM_DEPTH),
    .MEM_FILE (IMEM_FILE)
  ) imem_i (
    .addr (imem_addr),
    .rdata (imem_rdata)
  );

  dmem #(
    .DEPTH (DMEM_DEPTH),
    .MEM_FILE (DMEM_FILE)
  ) dmem_i (
    .clk (clk),
    .addr (dmem_addr),
    .wdata (dmem_wdata),
    .we (clint_sel ? 4'b0000 : ram_we),
    .re (!clint_sel && ram_re),
    .rdata (dmem_rdata)
  ); */

  umem #(
    .DEPTH (MEM_DEPTH),
    .INIT_FILE (MEM_FILE)
  ) umem_i (
    .clk (clk),
    .i_addr (imem_addr),
    .i_rdata (imem_rdata),
    .d_addr (dmem_addr),
    .d_wdata (dmem_wdata),
    .d_we (ram_sel ? dmem_we : 4'b0000),
    .d_re (ram_sel & dmem_re),
    .d_rdata (ram_rdata)
  );

  clint_timer clint_timer_i (
    .clk (clk),
    .rst_n (rst_n),
    .addr_offset (dmem_addr[15:0]),
    .wdata (dmem_wdata),
    .we (clint_sel ? dmem_we : 4'b0000),
    .re (clint_sel && dmem_re),
    .rdata (clint_rdata),
    .timer_irq (timer_irq),
    .sw_irq (sw_irq),
    .mtime_out (mtime)
  );

  uart_16550 uart_i (
    .clk (clk),
    .rst_n (rst_n),
    .addr_offset (dmem_addr[2:0]),
    .wdata (dmem_wdata),
    .we (uart_sel ? dmem_we : 4'b0000),
    .re (uart_sel & dmem_re),
    .rdata (uart_rdata)
  );

endmodule
