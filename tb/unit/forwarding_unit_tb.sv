module forwarding_unit_tb import rv32i_pkg::*; ();

  logic [4:0]      id_ex_rs1;
  logic [4:0]      id_ex_rs2;
  logic            ex_mem_reg_write;
  logic [4:0]      ex_mem_rd;
  logic            mem_wb_reg_write;
  logic [4:0]      mem_wb_rd;

  alu_forward_mux_e forward_a;
  alu_forward_mux_e forward_b;

  forwarding_unit dut (
    .id_ex_rs1        (id_ex_rs1),
    .id_ex_rs2        (id_ex_rs2),
    .ex_mem_reg_write (ex_mem_reg_write),
    .ex_mem_rd        (ex_mem_rd),
    .mem_wb_reg_write (mem_wb_reg_write),
    .mem_wb_rd        (mem_wb_rd),
    .forward_a        (forward_a),
    .forward_b        (forward_b)
  );

  task automatic check(
    input string name,
    input alu_forward_mux_e exp_fwd_a,
    input alu_forward_mux_e exp_fwd_b
  );
    #1;
    if ((forward_a !== exp_fwd_a) || (forward_b !== exp_fwd_b)) begin
      $error("FAIL [%s]: got {forward_a=%s, forward_b=%s}, expected {%s, %s}",
             name, forward_a.name(), forward_b.name(),
             exp_fwd_a.name(), exp_fwd_b.name());
      $fatal(1);
    end else begin
      $display("PASS: %s", name);
    end
  endtask

  initial begin
    // 1. No hazards
    id_ex_rs1 = 5'd1; id_ex_rs2 = 5'd2;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd3;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd4;
    check("No hazard", ALU_FORWARD_MUX_ID_EX, ALU_FORWARD_MUX_ID_EX);

    // 2. EX/MEM hazard on rs1 and MEM/WB hazard on rs2 simultaneously
    id_ex_rs1 = 5'd3; id_ex_rs2 = 5'd4;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd3;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd4;
    check("EX/MEM on rs1 + MEM/WB on rs2", ALU_FORWARD_MUX_EX_MEM, ALU_FORWARD_MUX_MEM_WB);

    // 3. Double hazard on same register (EX/MEM must beat MEM/WB)
    id_ex_rs1 = 5'd7; id_ex_rs2 = 5'd7;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd7;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd7;
    check("Double hazard priority (EX/MEM > MEM/WB)", ALU_FORWARD_MUX_EX_MEM, ALU_FORWARD_MUX_EX_MEM);

    // 4. reg_write disabled (e.g., store or branch in EX/MEM and MEM/WB)
    id_ex_rs1 = 5'd5; id_ex_rs2 = 5'd6;
    ex_mem_reg_write = 1'b0; ex_mem_rd = 5'd5;
    mem_wb_reg_write = 1'b0; mem_wb_rd = 5'd6;
    check("No forwarding when reg_write=0", ALU_FORWARD_MUX_ID_EX, ALU_FORWARD_MUX_ID_EX);

    // 5. Destination is x0 (hardwired zero, must NOT forward)
    id_ex_rs1 = 5'd0; id_ex_rs2 = 5'd0;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd0;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd0;
    check("Ignore x0 destination", ALU_FORWARD_MUX_ID_EX, ALU_FORWARD_MUX_ID_EX);

    $display("All forwarding_unit tests passed!");
    $finish;
  end

endmodule
