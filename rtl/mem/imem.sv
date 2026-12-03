module imem import rv32i_pkg::*; #(
  parameter int DEPTH = 16384,
  parameter string MEM_FILE = ""
) (
  input logic [31:0] addr,
  output logic [31:0] rdata
);

  localparam int bitdepth = $clog2(DEPTH);
  logic [31:0] mem [0:DEPTH - 1];
  
  initial begin
    if (MEM_FILE != "") $readmemh(MEM_FILE, mem);
  end

  assign rdata = mem[addr[bitdepth + 1:2]];

endmodule
