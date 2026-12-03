module dmem import rv32i_pkg::*; #(
  parameter int DEPTH = 16384,
  parameter string MEM_FILE = ""
) (
  input logic clk,
  input logic [XLEN-1:0] addr,
  input logic [XLEN-1:0] wdata,
  input logic [3:0] we,
  input logic re,
  output logic [XLEN-1:0] rdata
);

  localparam bitdepth = $clog2(DEPTH);
  logic [31:0] mem [0:DEPTH - 1];
  logic [bitdepth - 1:0] word_addr;
  logic [31:0] memval;

  initial begin
    if (MEM_FILE != "") $readmemh(MEM_FILE, mem);
    else begin
      for (int i = 0; i < DEPTH; i++) mem[i] = 32'd0;
    end
  end
  
  assign word_addr = addr[bitdepth + 1:2];
  assign memval = mem[word_addr];
  assign rdata = re ? memval : 32'd0;

  always_ff @(posedge clk) begin
    if (we[0]) mem[word_addr][7:0] <= wdata[7:0];
    if (we[1]) mem[word_addr][15:8] <= wdata[15:8];
    if (we[2]) mem[word_addr][23:16] <= wdata[23:16];
    if (we[3]) mem[word_addr][31:24] <= wdata[31:24];
  end

endmodule
