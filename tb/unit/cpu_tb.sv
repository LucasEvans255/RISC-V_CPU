module cpu_tb import rv32i_pkg::*; ();

    logic            clk;
    logic            rst_n;

    logic [XLEN-1:0] imem_addr;
    logic [XLEN-1:0] imem_rdata;

    logic [XLEN-1:0] dmem_addr;
    logic [XLEN-1:0] dmem_wdata;
    logic [3:0]      dmem_we;
    logic            dmem_re;
    logic [XLEN-1:0] dmem_rdata;

    logic            halt;

    // Behavioral memories for standalone CPU testing
    logic [31:0] imem [0:63];
    logic [31:0] dmem [0:63];

    // Execution trace history buffer
    localparam int MAX_TRACE = 256;
    logic [31:0] trace_pc  [0:MAX_TRACE-1];
    logic [31:0] trace_ir  [0:MAX_TRACE-1];
    string       trace_asm [0:MAX_TRACE-1];
    int          trace_len;

    int          cycle_count;
    logic [31:0] halted_pc;

    cpu dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .imem_addr  (imem_addr),
        .imem_rdata (imem_rdata),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_we    (dmem_we),
        .dmem_re    (dmem_re),
        .dmem_rdata (dmem_rdata),
        .halt       (halt)
    );

    // 10ns clock (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Combinational instruction fetch (word-aligned)
    assign imem_rdata = imem[imem_addr[7:2]];

    // Combinational data read + synchronous byte-masked write
    assign dmem_rdata = dmem[dmem_addr[7:2]];

    always_ff @(posedge clk) begin
        if (dmem_we[0]) dmem[dmem_addr[7:2]][7:0]   <= dmem_wdata[7:0];
        if (dmem_we[1]) dmem[dmem_addr[7:2]][15:8]  <= dmem_wdata[15:8];
        if (dmem_we[2]) dmem[dmem_addr[7:2]][23:16] <= dmem_wdata[23:16];
        if (dmem_we[3]) dmem[dmem_addr[7:2]][31:24] <= dmem_wdata[31:24];
    end

    // Helper functions to encode RV32I instructions cleanly
    function automatic logic [31:0] enc_r(logic [6:0] f7, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3, logic [4:0] rd, opcode_e op);
        return {f7, rs2, rs1, f3, rd, op};
    endfunction

    function automatic logic [31:0] enc_i(logic [11:0] imm, logic [4:0] rs1, logic [2:0] f3, logic [4:0] rd, opcode_e op);
        return {imm, rs1, f3, rd, op};
    endfunction

    function automatic logic [31:0] enc_s(logic [11:0] imm, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3, opcode_e op);
        return {imm[11:5], rs2, rs1, f3, imm[4:0], op};
    endfunction

    function automatic logic [31:0] enc_b(logic signed [12:0] imm, logic [4:0] rs2, logic [4:0] rs1, logic [2:0] f3, opcode_e op);
        return {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], op};
    endfunction

    function automatic logic [31:0] enc_u(logic [31:0] imm, logic [4:0] rd, opcode_e op);
        return {imm[31:12], rd, op};
    endfunction

    function automatic logic [31:0] enc_j(logic signed [20:0] imm, logic [4:0] rd, opcode_e op);
        return {imm[20], imm[10:1], imm[11], imm[19:12], rd, op};
    endfunction

    // RV32I Disassembler for readable execution trace
    function automatic string disasm_rv32i(input logic [31:0] ir);
        logic [6:0] op;
        logic [4:0] rd, rs1, rs2;
        logic [2:0] f3;
        logic [6:0] f7;
        logic signed [31:0] imm_i, imm_s, imm_b, imm_j;
        logic [31:0] imm_u;

        op  = ir[6:0];
        rd  = ir[11:7];
        f3  = ir[14:12];
        rs1 = ir[19:15];
        rs2 = ir[24:20];
        f7  = ir[31:25];

        imm_i = {{20{ir[31]}}, ir[31:20]};
        imm_s = {{20{ir[31]}}, ir[31:25], ir[11:7]};
        imm_b = {{19{ir[31]}}, ir[31], ir[7], ir[30:25], ir[11:8], 1'b0};
        imm_u = {ir[31:12], 12'd0};
        imm_j = {{11{ir[31]}}, ir[31], ir[19:12], ir[20], ir[30:21], 1'b0};

        if (ir == NOP_INSTR) return "NOP (addi x0, x0, 0)";

        case (opcode_e'(op))
            OP_REG: begin
                case (f3)
                    F3_ALU_ADD:  return $sformatf("%s x%0d, x%0d, x%0d", f7[5] ? "sub" : "add", rd, rs1, rs2);
                    F3_ALU_SLL:  return $sformatf("sll x%0d, x%0d, x%0d", rd, rs1, rs2);
                    F3_ALU_SLT:  return $sformatf("slt x%0d, x%0d, x%0d", rd, rs1, rs2);
                    F3_ALU_SLTU: return $sformatf("sltu x%0d, x%0d, x%0d", rd, rs1, rs2);
                    F3_ALU_XOR:  return $sformatf("xor x%0d, x%0d, x%0d", rd, rs1, rs2);
                    F3_ALU_SR:   return $sformatf("%s x%0d, x%0d, x%0d", f7[5] ? "sra" : "srl", rd, rs1, rs2);
                    F3_ALU_OR:   return $sformatf("or x%0d, x%0d, x%0d", rd, rs1, rs2);
                    F3_ALU_AND:  return $sformatf("and x%0d, x%0d, x%0d", rd, rs1, rs2);
                    default:     return "unknown R-type";
                endcase
            end
            OP_IMM: begin
                case (f3)
                    F3_ALU_ADD:  return $sformatf("addi x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_SLT:  return $sformatf("slti x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_SLTU: return $sformatf("sltiu x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_XOR:  return $sformatf("xori x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_OR:   return $sformatf("ori x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_AND:  return $sformatf("andi x%0d, x%0d, %0d", rd, rs1, imm_i);
                    F3_ALU_SLL:  return $sformatf("slli x%0d, x%0d, %0d", rd, rs1, rs2);
                    F3_ALU_SR:   return $sformatf("%s x%0d, x%0d, %0d", f7[5] ? "srai" : "srli", rd, rs1, rs2);
                    default:     return "unknown I-type";
                endcase
            end
            OP_LOAD: begin
                case (mem_funct3_e'(f3))
                    MEM_BYTE:   return $sformatf("lb x%0d, %0d(x%0d)", rd, imm_i, rs1);
                    MEM_HLFWRD: return $sformatf("lh x%0d, %0d(x%0d)", rd, imm_i, rs1);
                    MEM_WORD:   return $sformatf("lw x%0d, %0d(x%0d)", rd, imm_i, rs1);
                    MEM_UBYTE:  return $sformatf("lbu x%0d, %0d(x%0d)", rd, imm_i, rs1);
                    MEM_UHLFWRD:   return $sformatf("lhu x%0d, %0d(x%0d)", rd, imm_i, rs1);
                    default:    return "unknown LOAD";
                endcase
            end
            OP_STORE: begin
                case (mem_funct3_e'(f3))
                    MEM_BYTE:   return $sformatf("sb x%0d, %0d(x%0d)", rs2, imm_s, rs1);
                    MEM_HLFWRD: return $sformatf("sh x%0d, %0d(x%0d)", rs2, imm_s, rs1);
                    MEM_WORD:   return $sformatf("sw x%0d, %0d(x%0d)", rs2, imm_s, rs1);
                    default:    return "unknown STORE";
                endcase
            end
            OP_BRANCH: begin
                case (branch_funct3_e'(f3))
                    BR_EQ:   return $sformatf("beq x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    BR_NE:  return $sformatf("bne x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    BR_LT:   return $sformatf("blt x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    BR_GE:   return $sformatf("bge x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    BR_LTU:  return $sformatf("bltu x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    BR_GEU:  return $sformatf("bgeu x%0d, x%0d, %0d", rs1, rs2, imm_b);
                    default: return "unknown BRANCH";
                endcase
            end
            OP_JAL:    return $sformatf("jal x%0d, %0d", rd, imm_j);
            OP_JALR:   return $sformatf("jalr x%0d, %0d(x%0d)", rd, imm_i, rs1);
            OP_LUI:    return $sformatf("lui x%0d, 0x%05h", rd, imm_u[31:12]);
            OP_AUIPC:  return $sformatf("auipc x%0d, 0x%05h", rd, imm_u[31:12]);
            OP_SYSTEM: return "ecall / halt";
            default:   return $sformatf("unknown (0x%08h)", ir);
        endcase
    endfunction

    // Full diagnostic dump on any failure (includes executed instruction trace)
    task automatic dump_and_fail(
        input string       fail_title,
        input string       target_field,
        input logic [31:0] exp_val,
        input logic [31:0] got_val
    );
        $display("\n=================================================================");
        $display("FAIL [%s] at Cycle %0d", fail_title, cycle_count);
        $display("=================================================================");
        $display("EXECUTED INSTRUCTION TRACE (%0d instructions):", trace_len);
        $display("  Cyc | PC         | Machine Code | Assembly");
        $display("  ----+------------+--------------+------------------------------");
        for (int i = 0; i < trace_len; i++) begin
            $display("  %3d | 0x%08h | 0x%08h   | %s", i, trace_pc[i], trace_ir[i], trace_asm[i]);
        end
        $display("-----------------------------------------------------------------");
        $display("  Field            | Expected         | Got");
        $display("  -----------------+------------------+------------------");
        $display("  %-16s | 32'h%08h     | 32'h%08h     <-- MISMATCH", target_field, exp_val, got_val);
        $display("  -----------------+------------------+------------------");
        $display("  imem_addr (PC)   | (context)        | 32'h%08h", imem_addr);
        $display("  imem_rdata (IR)  | (context)        | 32'h%08h", imem_rdata);
        $display("  dmem_addr        | (context)        | 32'h%08h", dmem_addr);
        $display("  dmem_wdata       | (context)        | 32'h%08h", dmem_wdata);
        $display("  dmem_we          | (context)        | 4'b%04b", dmem_we);
        $display("  dmem_re          | (context)        | 1'b%01b", dmem_re);
        $display("  dmem_rdata       | (context)        | 32'h%08h", dmem_rdata);
        $display("  halt             | (context)        | 1'b%01b", halt);
        $display("  -----------------+------------------+------------------");
        $display("  dmem[0] (SW+SB)  | 32'h00000f23     | 32'h%08h %s", dmem[0], (dmem[0] !== 32'h0000_0F23) ? "<-- DIFF" : "");
        $display("  dmem[1] (LW+LBU) | 32'h00000f23     | 32'h%08h %s", dmem[1], (dmem[1] !== 32'h0000_0F23) ? "<-- DIFF" : "");
        $display("  dmem[2] (Skips)  | 32'h00000000     | 32'h%08h %s", dmem[2], (dmem[2] !== 32'h0000_0000) ? "<-- DIFF" : "");
        $display("  dmem[3] (JAL rd) | 32'h00000038     | 32'h%08h %s", dmem[3], (dmem[3] !== 32'h0000_0038) ? "<-- DIFF" : "");
        $display("  dmem[4] (JALR rd)| 32'h00000044     | 32'h%08h %s", dmem[4], (dmem[4] !== 32'h0000_0044) ? "<-- DIFF" : "");
        $display("  dmem[5] (AUIPC)  | 32'h00001014     | 32'h%08h %s", dmem[5], (dmem[5] !== 32'h0000_1014) ? "<-- DIFF" : "");
        $display("  dmem[6] (LUI)    | 32'h12345000     | 32'h%08h %s", dmem[6], (dmem[6] !== 32'h1234_5000) ? "<-- DIFF" : "");
        $display("=================================================================\n");
        $fatal(1);
    endtask

    task automatic check_val(
        input string       fail_title,
        input string       target_field,
        input logic [31:0] got,
        input logic [31:0] exp
    );
        if (got !== exp) begin
            dump_and_fail(fail_title, target_field, exp, got);
        end
    endtask

    initial begin
        $dumpfile("build/wave.vcd");
        $dumpvars(0, cpu_tb);

        cycle_count = 0;
        trace_len   = 0;

        // Initialize memories to NOPs / zeros
        for (int i = 0; i < 64; i++) begin
            imem[i] = NOP_INSTR;
            dmem[i] = 32'd0;
        end

        // ============================================================
        // Test Program:
        //   0x00: ADDI x1, x0, 10        -> x1 = 10
        //   0x04: ADDI x2, x0, 25        -> x2 = 25
        //   0x08: ADD  x3, x1, x2        -> x3 = 35
        //   0x0C: SUB  x4, x2, x1        -> x4 = 15
        //   0x10: LUI  x5, 0x12345000    -> x5 = 0x12345000
        //   0x14: AUIPC x6, 0x00001000   -> x6 = 0x00001014
        //   0x18: SW   x3, 0(x0)         -> dmem[0] = 35 (0x00000023)
        //   0x1C: SB   x4, 1(x0)         -> dmem[0] = 0x00000F23 (3875)
        //   0x20: LW   x7, 0(x0)         -> x7 = 0x00000F23
        //   0x24: LBU  x8, 1(x0)         -> x8 = 15 (0x0F)
        //   0x28: BEQ  x1, x2, +8        -> NOT taken (10 != 25)
        //   0x2C: BEQ  x4, x8, +8        -> TAKEN (15 == 15 -> jumps to 0x34)
        //   0x30: ADDI x9, x0, 99        -> SKIPPED! (x9 stays 0)
        //   0x34: JAL  x10, +8           -> x10 = 0x38, jumps to 0x3C
        //   0x38: ADDI x9, x0, 88        -> SKIPPED! (x9 stays 0)
        //   0x3C: ADDI x11, x0, 0x48     -> x11 = 0x48
        //   0x40: JALR x12, 0(x11)       -> x12 = 0x44, jumps to 0x48
        //   0x44: ADDI x9, x0, 77        -> SKIPPED! (x9 stays 0)
        //   0x48: SW   x7, 4(x0)         -> dmem[1] = 0x00000F23
        //   0x4C: SW   x9, 8(x0)         -> dmem[2] = 0 (proves branches/jumps skipped poison instrs)
        //   0x50: SW   x10, 12(x0)       -> dmem[3] = 0x00000038 (JAL link)
        //   0x54: SW   x12, 16(x0)       -> dmem[4] = 0x00000044 (JALR link)
        //   0x58: SW   x6, 20(x0)        -> dmem[5] = 0x00001014 (AUIPC result)
        //   0x5C: SW   x5, 24(x0)        -> dmem[6] = 0x12345000 (LUI result)
        //   0x60: ECALL (OP_SYSTEM)      -> halt = 1
        // ============================================================
        imem[0]  = enc_i(12'd10, 5'd0, F3_ALU_ADD, 5'd1, OP_IMM);
        imem[1]  = enc_i(12'd25, 5'd0, F3_ALU_ADD, 5'd2, OP_IMM);
        imem[2]  = enc_r(7'b0000000, 5'd2, 5'd1, F3_ALU_ADD, 5'd3, OP_REG);
        imem[3]  = enc_r(7'b0100000, 5'd1, 5'd2, F3_ALU_ADD, 5'd4, OP_REG);
        imem[4]  = enc_u(32'h1234_5000, 5'd5, OP_LUI);
        imem[5]  = enc_u(32'h0000_1000, 5'd6, OP_AUIPC);
        imem[6]  = enc_s(12'd0, 5'd3, 5'd0, MEM_WORD, OP_STORE);
        imem[7]  = enc_s(12'd1, 5'd4, 5'd0, MEM_BYTE, OP_STORE);
        imem[8]  = enc_i(12'd0, 5'd0, MEM_WORD, 5'd7, OP_LOAD);
        imem[9]  = enc_i(12'd1, 5'd0, MEM_UBYTE, 5'd8, OP_LOAD);
        imem[10] = enc_b(13'sd8, 5'd2, 5'd1, BR_EQ, OP_BRANCH);
        imem[11] = enc_b(13'sd8, 5'd8, 5'd4, BR_EQ, OP_BRANCH);
        imem[12] = enc_i(12'd99, 5'd0, F3_ALU_ADD, 5'd9, OP_IMM);
        imem[13] = enc_j(21'sd8, 5'd10, OP_JAL);
        imem[14] = enc_i(12'd88, 5'd0, F3_ALU_ADD, 5'd9, OP_IMM);
        imem[15] = enc_i(12'h048, 5'd0, F3_ALU_ADD, 5'd11, OP_IMM);
        imem[16] = enc_i(12'd0, 5'd11, 3'b000, 5'd12, OP_JALR);
        imem[17] = enc_i(12'd77, 5'd0, F3_ALU_ADD, 5'd9, OP_IMM);
        imem[18] = enc_s(12'd4,  5'd7,  5'd0, MEM_WORD, OP_STORE);
        imem[19] = enc_s(12'd8,  5'd9,  5'd0, MEM_WORD, OP_STORE);
        imem[20] = enc_s(12'd12, 5'd10, 5'd0, MEM_WORD, OP_STORE);
        imem[21] = enc_s(12'd16, 5'd12, 5'd0, MEM_WORD, OP_STORE);
        imem[22] = enc_s(12'd20, 5'd6,  5'd0, MEM_WORD, OP_STORE);
        imem[23] = enc_s(12'd24, 5'd5,  5'd0, MEM_WORD, OP_STORE);
        imem[24] = enc_i(12'd0,  5'd0,  3'b000, 5'd0, OP_SYSTEM);

        // Apply Reset
        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        #1;
        check_val("Reset Behavior", "imem_addr (PC)", imem_addr, 32'h0000_0000);
        rst_n = 1'b1;

        // Run until halt or timeout, recording every executed instruction
        while (!halt && cycle_count < 100) begin
            if (trace_len < MAX_TRACE) begin
                trace_pc[trace_len]  = imem_addr;
                trace_ir[trace_len]  = imem_rdata;
                trace_asm[trace_len] = disasm_rv32i(imem_rdata);
                trace_len++;
            end
            @(posedge clk);
            #1;
            cycle_count++;
        end

        // Also record the final halting instruction if halted
        if (halt && trace_len < MAX_TRACE) begin
            trace_pc[trace_len]  = imem_addr;
            trace_ir[trace_len]  = imem_rdata;
            trace_asm[trace_len] = disasm_rv32i(imem_rdata);
            trace_len++;
        end

        if (!halt) begin
            dump_and_fail("Execution Timeout (never halted)", "halt", 32'd1, {31'd0, halt});
        end

        // Verify PC freezes when halted
        halted_pc = imem_addr;
        check_val("Halt PC Address", "imem_addr (PC)", halted_pc, 32'h0000_0060);
        repeat (3) @(posedge clk);
        #1;
        check_val("PC Frozen While Halted", "imem_addr (PC)", imem_addr, halted_pc);

        // Verify all memory side-effects written by the CPU
        check_val("SW + SB Byte Masking", "dmem[0]", dmem[0], 32'h0000_0F23);
        check_val("LW + LBU Load Data",   "dmem[1]", dmem[1], 32'h0000_0F23);
        check_val("Branch/Jump Skips",    "dmem[2]", dmem[2], 32'h0000_0000);
        check_val("JAL Link Address",     "dmem[3]", dmem[3], 32'h0000_0038);
        check_val("JALR Link Address",    "dmem[4]", dmem[4], 32'h0000_0044);
        check_val("AUIPC Computation",    "dmem[5]", dmem[5], 32'h0000_1014);
        check_val("LUI Computation",      "dmem[6]", dmem[6], 32'h1234_5000);

        $display("ALL CPU CORE TESTS PASSED in %0d cycles!", cycle_count);
        $finish;
    end

endmodule
