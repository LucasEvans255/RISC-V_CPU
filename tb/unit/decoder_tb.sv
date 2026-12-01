module decoder_tb import rv32i_pkg::*; ();

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;
    ctrl_t      ctrl;

    decoder dut (
        .opcode   (opcode),
        .funct3   (funct3),
        .funct7   (funct7),
        .ctrl_sig (ctrl)
    );

    task automatic check_decode(
        input opcode_e     t_op,
        input logic [2:0]  t_f3,
        input logic [6:0]  t_f7,
        input alu_op_e     exp_alu_op,
        input alu_src_a_e  exp_src_a,
        input alu_src_b_e  exp_src_b,
        input wb_sel_e     exp_wb_sel,
        input mem_funct3_e exp_mem_type,
        input imm_type_e   exp_imm_type,
        input logic        exp_reg_write,
        input logic        exp_mem_read,
        input logic        exp_mem_write,
        input logic        exp_branch,
        input logic        exp_jump,
        input logic        exp_jalr,
        input logic        exp_halt,
        input string       name
    );
        // Determine which multi-bit fields actually matter for this instruction
        logic chk_alu_op;
        logic chk_src_a;
        logic chk_src_b;
        logic chk_wb_sel;
        logic chk_mem_type;
        logic chk_imm_type;

        logic err_alu_op;
        logic err_src_a;
        logic err_src_b;
        logic err_wb_sel;
        logic err_mem_type;
        logic err_imm_type;
        logic err_flags;

        opcode = t_op;
        funct3 = t_f3;
        funct7 = t_f7;
        #1;

        chk_mem_type = (exp_mem_read || exp_mem_write);
        chk_wb_sel   = exp_reg_write;
        chk_imm_type = (exp_src_b == ALU_SRC_B_IMM) || exp_branch || exp_jump;
        chk_alu_op   = (t_op != OP_JAL) && (t_op != OP_SYSTEM);
        chk_src_a    = chk_alu_op && (exp_alu_op != ALU_PASS);
        chk_src_b    = chk_alu_op;

        err_alu_op   = chk_alu_op   && (ctrl.alu_op    !== exp_alu_op);
        err_src_a    = chk_src_a    && (ctrl.alu_src_a !== exp_src_a);
        err_src_b    = chk_src_b    && (ctrl.alu_src_b !== exp_src_b);
        err_wb_sel   = chk_wb_sel   && (ctrl.wb_sel    !== exp_wb_sel);
        err_mem_type = chk_mem_type && (ctrl.mem_type  !== exp_mem_type);
        err_imm_type = chk_imm_type && (ctrl.imm_type  !== exp_imm_type);

        err_flags = (ctrl.reg_write !== exp_reg_write) ||
                    (ctrl.mem_read  !== exp_mem_read)  ||
                    (ctrl.mem_write !== exp_mem_write) ||
                    (ctrl.branch    !== exp_branch)    ||
                    (ctrl.jump      !== exp_jump)      ||
                    (ctrl.jalr      !== exp_jalr)      ||
                    (ctrl.halt      !== exp_halt);

        if (err_alu_op || err_src_a || err_src_b || err_wb_sel || err_mem_type || err_imm_type || err_flags) begin
            $display("\n=======================================================");
            $display("FAIL [%s] (op=%s, f3=3'b%03b, f7=7'b%07b)", name, t_op.name(), t_f3, t_f7);
            $display("-------------------------------------------------------");
            $display("  Field      | Expected         | Got");
            $display("  -----------+------------------+------------------");
            $display("  alu_op     | %-16s | %-16s %s", chk_alu_op   ? exp_alu_op.name()   : "(don't care)", ctrl.alu_op.name(),    err_alu_op   ? "<-- MISMATCH" : "");
            $display("  alu_src_a  | %-16s | %-16s %s", chk_src_a    ? exp_src_a.name()    : "(don't care)", ctrl.alu_src_a.name(), err_src_a    ? "<-- MISMATCH" : "");
            $display("  alu_src_b  | %-16s | %-16s %s", chk_src_b    ? exp_src_b.name()    : "(don't care)", ctrl.alu_src_b.name(), err_src_b    ? "<-- MISMATCH" : "");
            $display("  wb_sel     | %-16s | %-16s %s", chk_wb_sel   ? exp_wb_sel.name()   : "(don't care)", ctrl.wb_sel.name(),    err_wb_sel   ? "<-- MISMATCH" : "");
            $display("  mem_type   | %-16s | %-16s %s", chk_mem_type ? exp_mem_type.name() : "(don't care)", ctrl.mem_type.name(),  err_mem_type ? "<-- MISMATCH" : "");
            $display("  imm_type   | %-16s | %-16s %s", chk_imm_type ? exp_imm_type.name() : "(don't care)", ctrl.imm_type.name(),  err_imm_type ? "<-- MISMATCH" : "");
            $display("  reg_write  | %-16b | %-16b %s", exp_reg_write, ctrl.reg_write, (ctrl.reg_write !== exp_reg_write) ? "<-- MISMATCH" : "");
            $display("  mem_read   | %-16b | %-16b %s", exp_mem_read,  ctrl.mem_read,  (ctrl.mem_read  !== exp_mem_read)  ? "<-- MISMATCH" : "");
            $display("  mem_write  | %-16b | %-16b %s", exp_mem_write, ctrl.mem_write, (ctrl.mem_write !== exp_mem_write) ? "<-- MISMATCH" : "");
            $display("  branch     | %-16b | %-16b %s", exp_branch,    ctrl.branch,    (ctrl.branch    !== exp_branch)    ? "<-- MISMATCH" : "");
            $display("  jump       | %-16b | %-16b %s", exp_jump,      ctrl.jump,      (ctrl.jump      !== exp_jump)      ? "<-- MISMATCH" : "");
            $display("  jalr       | %-16b | %-16b %s", exp_jalr,      ctrl.jalr,      (ctrl.jalr      !== exp_jalr)      ? "<-- MISMATCH" : "");
            $display("  halt       | %-16b | %-16b %s", exp_halt,      ctrl.halt,      (ctrl.halt      !== exp_halt)      ? "<-- MISMATCH" : "");
            $display("=======================================================\n");
            $fatal(1);
        end
    endtask

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, decoder_tb);

        // ============================================================
        // 1. R-TYPE ALU INSTRUCTIONS (OP_REG = 7'b0110011)
        // ============================================================
        check_decode(OP_REG, F3_ALU_ADD,  7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "ADD");
        check_decode(OP_REG, F3_ALU_ADD,  7'b0100000, ALU_SUB,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SUB");
        check_decode(OP_REG, F3_ALU_SLL,  7'b0000000, ALU_SLL,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLL");
        check_decode(OP_REG, F3_ALU_SLT,  7'b0000000, ALU_SLT,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLT");
        check_decode(OP_REG, F3_ALU_SLTU, 7'b0000000, ALU_SLTU, ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLTU");
        check_decode(OP_REG, F3_ALU_XOR,  7'b0000000, ALU_XOR,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "XOR");
        check_decode(OP_REG, F3_ALU_SR,   7'b0000000, ALU_SRL,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SRL");
        check_decode(OP_REG, F3_ALU_SR,   7'b0100000, ALU_SRA,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SRA");
        check_decode(OP_REG, F3_ALU_OR,   7'b0000000, ALU_OR,   ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "OR");
        check_decode(OP_REG, F3_ALU_AND,  7'b0000000, ALU_AND,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "AND");

        // ============================================================
        // 2. I-TYPE ALU INSTRUCTIONS (OP_IMM = 7'b0010011)
        // ============================================================
        check_decode(OP_IMM, F3_ALU_ADD,  7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "ADDI (pos imm)");
        check_decode(OP_IMM, F3_ALU_ADD,  7'b1111111, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "ADDI (neg imm, bit30=1)");
        check_decode(OP_IMM, F3_ALU_SLT,  7'b1010101, ALU_SLT,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLTI");
        check_decode(OP_IMM, F3_ALU_SLTU, 7'b0101010, ALU_SLTU, ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLTIU");
        check_decode(OP_IMM, F3_ALU_XOR,  7'b1111111, ALU_XOR,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "XORI");
        check_decode(OP_IMM, F3_ALU_OR,   7'b1111111, ALU_OR,   ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "ORI");
        check_decode(OP_IMM, F3_ALU_AND,  7'b1111111, ALU_AND,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "ANDI");
        check_decode(OP_IMM, F3_ALU_SLL,  7'b0000000, ALU_SLL,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SLLI");
        check_decode(OP_IMM, F3_ALU_SR,   7'b0000000, ALU_SRL,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SRLI");
        check_decode(OP_IMM, F3_ALU_SR,   7'b0100000, ALU_SRA,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE, IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "SRAI");

        // ============================================================
        // 3. LOADS, STORES, BRANCHES, JUMPS, UPPER IMMS & SYSTEM
        // ============================================================
        check_decode(OP_LOAD,   MEM_BYTE,  7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_MEM, MEM_BYTE,  IMM_TYPE_I, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "LB");
        check_decode(OP_LOAD,   MEM_WORD,  7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_MEM, MEM_WORD,  IMM_TYPE_I, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "LW");
        check_decode(OP_LOAD,   MEM_UBYTE, 7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_MEM, MEM_UBYTE, IMM_TYPE_I, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "LBU");
        check_decode(OP_STORE,  MEM_WORD,  7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_WORD,  IMM_TYPE_S, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, "SW");
        check_decode(OP_BRANCH, BR_EQ,     7'b0000000, ALU_ADD,  ALU_SRC_A_PC,  ALU_SRC_B_IMM, WB_ALU, MEM_BYTE,  IMM_TYPE_B, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, "BEQ");
        check_decode(OP_JAL,    3'b000,    7'b0000000, ALU_ADD,  ALU_SRC_A_PC,  ALU_SRC_B_IMM, WB_PC4, MEM_BYTE,  IMM_TYPE_J, 1'b1, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, "JAL");
        check_decode(OP_JALR,   3'b000,    7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_PC4, MEM_BYTE,  IMM_TYPE_I, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, "JALR");
        check_decode(OP_LUI,    3'b000,    7'b0000000, ALU_PASS, ALU_SRC_A_RS1, ALU_SRC_B_IMM, WB_ALU, MEM_BYTE,  IMM_TYPE_U, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "LUI");
        check_decode(OP_AUIPC,  3'b000,    7'b0000000, ALU_ADD,  ALU_SRC_A_PC,  ALU_SRC_B_IMM, WB_ALU, MEM_BYTE,  IMM_TYPE_U, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, "AUIPC");
        check_decode(OP_SYSTEM, 3'b000,    7'b0000000, ALU_ADD,  ALU_SRC_A_RS1, ALU_SRC_B_RS2, WB_ALU, MEM_BYTE,  IMM_TYPE_I, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, "OP_SYSTEM (halt)");

        $display("ALL DECODER TESTS PASSED!");
        $finish;
    end

endmodule
