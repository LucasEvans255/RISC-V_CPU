module soc_top import rv32i_pkg::*; #(
  parameter int IMEM_DEPTH = 1024,
  parameter int DMEM_DEPTH = 1024,
  parameter string IMEM_FILE = "",
  parameter string DMEM_FILE = ""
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
    .dmem_rdata (dmem_rdata),
    .halt (halt)
  );

  imem #(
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
    .we (ram_we),
    .re (ram_re),
    .rdata (dmem_rdata)
  );

endmodule
