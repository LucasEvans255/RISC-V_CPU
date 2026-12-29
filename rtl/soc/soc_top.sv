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

  logic is_mmio;
  logic [3:0] ram_we;
  logic ram_re;

  logic clint_sel;
  logic [31:0] clint_rdata;
  logic timer_irq;
  logic sw_irq;
  logic [63:0] mtime;

  assign clint_sel = (dmem_addr[31:16] == 16'h0200);
 
  // h8000_0000 for mmio
  assign is_mmio = dmem_addr[31:28] == 4'h8;
  assign ram_we = is_mmio ? 4'b0000 : dmem_we;
  assign ram_re = is_mmio ? 1'b0 : dmem_re;

  assign mmio_valid = is_mmio & (|dmem_we);
  assign mmio_addr = dmem_addr;
  assign mmio_wdata = dmem_wdata;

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
    .d_we (dmem_we),
    .d_re (dmem_re),
    .d_rdata (dmem_rdata)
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

endmodule
