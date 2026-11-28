module regfile (
  input logic clk,
  input logic rst_n,
  input logic [4:0] rs1_addr,
  input logic [4:0] rs2_addr,
  input logic [4:0] rd_addr,
  input logic [31:0] rd_data,
  input logic reg_write,
  output logic [31:0] rs1_data,
  output logic [31:0] rs2_data
);

  logic [31:0] regs [1:31] = '{default: '0};

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      regs <= '{default: '0}
    end
    else if (reg_write && (rd_addr != 5'd0)) begin
      regs[rd_addr] <= rd_data;
    end
  end

  always_ff begin
    if (rs1_addr == 5'd0) begin
      rs1_data = 32'd0;
    end
    else begin
      rs1_data = regs[rs1_addr];
    end

    if (rs2_addr == 5'd0) begin
      rs2_data = 32'd0;
    end
    else begin
      rs2_data = regs[rs2_addr];
    end
  end
endmodule
