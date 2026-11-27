module imm_gen import rv32i_pkg::*; (
  input logic [31:0] instr,
  input imm_type_e imm_type,
  output logic [31:0] imm
);

  always_comb begin
    unique case (imm_type)
      IMM_TYPE_I: imm = {{20{instr[31]}}, instr[31:20]};
      IMM_TYPE_S: imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      IMM_TYPE_B: imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
      IMM_TYPE_U: imm = {instr[31:12], 12'd0};
      IMM_TYPE_J: imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
      default: imm = 32'd0;
    endcase
  end
endmodule
