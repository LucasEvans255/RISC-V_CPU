module umem #(
  parameter int DEPTH = 32768,
  parameter string INIT_FILE = ""
) (
  input logic clk,

  input logic [31:0] i_addr,
  output logic [31:0] i_rdata,

  input logic [31:0] d_addr,
  input logic [31:0] d_wdata,
  input logic [3:0] d_we,
  input logic d_re,
  output logic [31:0] d_rdata
);
  localparam int bitdepth = $clog2(DEPTH);

  logic [31:0] mem [DEPTH-1:0];

  initial begin
    if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
  end

  logic [bitdepth-1:0] i_idx;
  logic [bitdepth-1:0] d_idx;
  assign i_idx = i_addr[bitdepth+1:2];
  assign d_idx = d_addr[bitdepth+1:2];

  assign i_rdata = mem[i_idx];
  assign d_rdata = d_re ? mem[d_idx] : 32'd0;

  always_ff @(posedge clk) begin
    if (|d_we) begin
      if (d_we[0]) mem[d_idx][7:0] = d_wdata[7:0];
      if (d_we[1]) mem[d_idx][15:8] = d_wdata[15:8];
      if (d_we[2]) mem[d_idx][23:16] = d_wdata[23:16];
      if (d_we[3]) mem[d_idx][31:24] = d_wdata[31:24];
    end
  end

endmodule
