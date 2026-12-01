module forwarding_unit_tb;

  logic [4:0] id_ex_rs1;
  logic [4:0] id_ex_rs2;
  logic       ex_mem_reg_write;
  logic [4:0] ex_mem_rd;
  logic       mem_wb_reg_write;
  logic [4:0] mem_wb_rd;

  logic [1:0] forward_a;
  logic [1:0] forward_b;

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
    input string      name,
    input logic [1:0] exp_fwd_a,
    input logic [1:0] exp_fwd_b
  );
    #1;
    if ({forward_a, forward_b} !== {exp_fwd_a, exp_fwd_b}) begin
      $error("FAIL [%s]: got {forward_a=%b, forward_b=%b}, expected {%b, %b}",
             name, forward_a, forward_b, exp_fwd_a, exp_fwd_b);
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
    check("No hazard", 2'b00, 2'b00);

    // 2. EX/MEM hazard on rs1 and MEM/WB hazard on rs2 simultaneously
    id_ex_rs1 = 5'd3; id_ex_rs2 = 5'd4;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd3;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd4;
    check("EX/MEM on rs1 + MEM/WB on rs2", 2'b10, 2'b01);

    // 3. Double hazard on same register (EX/MEM must beat MEM/WB)
    id_ex_rs1 = 5'd7; id_ex_rs2 = 5'd7;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd7;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd7;
    check("Double hazard priority (EX/MEM > MEM/WB)", 2'b10, 2'b10);

    // 4. reg_write disabled (e.g., store or branch in EX/MEM and MEM/WB)
    id_ex_rs1 = 5'd5; id_ex_rs2 = 5'd6;
    ex_mem_reg_write = 1'b0; ex_mem_rd = 5'd5;
    mem_wb_reg_write = 1'b0; mem_wb_rd = 5'd6;
    check("No forwarding when reg_write=0", 2'b00, 2'b00);

    // 5. Destination is x0 (hardwired zero, must NOT forward)
    id_ex_rs1 = 5'd0; id_ex_rs2 = 5'd0;
    ex_mem_reg_write = 1'b1; ex_mem_rd = 5'd0;
    mem_wb_reg_write = 1'b1; mem_wb_rd = 5'd0;
    check("Ignore x0 destination", 2'b00, 2'b00);

    $display("All forwarding_unit tests passed!");
    $finish;
  end

endmodule
