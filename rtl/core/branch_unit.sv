module branch_unit import rv32i_pkg::*; (
  input logic [31:0] rs1_data,
  input logic [31:0] rs2_data,
  input logic [2:0] funct3,
  output logic branch_taken
);
  always_comb begin
    unique case (funct3)
      BR_EQ: branch_taken = (rs1_data == rs2_data);
      BR_NE: branch_taken = (rs1_data != rs2_data);
      BR_LT: branch_taken = ($signed(rs1_data) < $signed(rs2_data));
      BR_GE: branch_taken = ($signed(rs1_data) >= $signed(rs2_data));
      BR_LTU: branch_taken = rs1_data < rs2_data;
      BR_GEU: branch_taken = rs1_data >= rs2_data;
      default: branch_taken = 1'b0;
    endcase
  end

endmodule
