module hazard_unit_tb;

  logic       id_ex_mem_read;
  logic [4:0] id_ex_rd;
  logic [4:0] if_id_rs1;
  logic [4:0] if_id_rs2;
  logic       ex_pc_redirect;

  logic       stall_pc;
  logic       stall_if_id;
  logic       flush_if_id;
  logic       flush_id_ex;

  hazard_unit dut (
    .id_ex_mem_read (id_ex_mem_read),
    .id_ex_rd       (id_ex_rd),
    .if_id_rs1      (if_id_rs1),
    .if_id_rs2      (if_id_rs2),
    .ex_pc_redirect (ex_pc_redirect),
    .stall_pc       (stall_pc),
    .stall_if_id    (stall_if_id),
    .flush_if_id    (flush_if_id),
    .flush_id_ex    (flush_id_ex)
  );

  task automatic check(
    input string name,
    input logic  exp_stall_pc,
    input logic  exp_stall_if_id,
    input logic  exp_flush_if_id,
    input logic  exp_flush_id_ex
  );
    #1;
    if ({stall_pc, stall_if_id, flush_if_id, flush_id_ex} !==
        {exp_stall_pc, exp_stall_if_id, exp_flush_if_id, exp_flush_id_ex}) begin
      $error("FAIL [%s]: got {stall_pc=%b, stall_if_id=%b, flush_if_id=%b, flush_id_ex=%b}, expected {%b, %b, %b, %b}",
             name, stall_pc, stall_if_id, flush_if_id, flush_id_ex,
             exp_stall_pc, exp_stall_if_id, exp_flush_if_id, exp_flush_id_ex);
      $fatal(1);
    end else begin
      $display("PASS: %s", name);
    end
  endtask

  initial begin
    // 1. Normal execution (no hazard)
    id_ex_mem_read = 1'b0;
    id_ex_rd       = 5'd5;
    if_id_rs1      = 5'd1;
    if_id_rs2      = 5'd2;
    ex_pc_redirect = 1'b0;
    check("Normal flow (no hazard)", 0, 0, 0, 0);

    // 2. ALU-to-ALU RAW match (handled by forwarding, must NOT stall)
    id_ex_mem_read = 1'b0;
    id_ex_rd       = 5'd5;
    if_id_rs1      = 5'd5;
    if_id_rs2      = 5'd2;
    ex_pc_redirect = 1'b0;
    check("Non-load RAW match (no stall)", 0, 0, 0, 0);

    // 3. Load-use hazard on rs1
    id_ex_mem_read = 1'b1;
    id_ex_rd       = 5'd5;
    if_id_rs1      = 5'd5;
    if_id_rs2      = 5'd2;
    ex_pc_redirect = 1'b0;
    check("Load-use hazard on rs1", 1, 1, 0, 1);

    // 4. Load-use hazard on rs2
    id_ex_mem_read = 1'b1;
    id_ex_rd       = 5'd10;
    if_id_rs1      = 5'd1;
    if_id_rs2      = 5'd10;
    ex_pc_redirect = 1'b0;
    check("Load-use hazard on rs2", 1, 1, 0, 1);

    // 5. Load targeting x0 (hardwired zero, must NOT stall)
    id_ex_mem_read = 1'b1;
    id_ex_rd       = 5'd0;
    if_id_rs1      = 5'd0;
    if_id_rs2      = 5'd0;
    ex_pc_redirect = 1'b0;
    check("Load to x0 ignored", 0, 0, 0, 0);

    // 6. Control hazard (branch/jump taken in EX)
    id_ex_mem_read = 1'b0;
    id_ex_rd       = 5'd0;
    if_id_rs1      = 5'd1;
    if_id_rs2      = 5'd2;
    ex_pc_redirect = 1'b1;
    check("Taken branch/jump flush", 0, 0, 1, 1);

    // 7. Redirect priority over spurious load-use match
    id_ex_mem_read = 1'b1;
    id_ex_rd       = 5'd5;
    if_id_rs1      = 5'd5;
    if_id_rs2      = 5'd5;
    ex_pc_redirect = 1'b1;
    check("Redirect priority over stall", 0, 0, 1, 1);

    $display("All hazard_unit tests passed!");
    $finish;
  end

endmodule
