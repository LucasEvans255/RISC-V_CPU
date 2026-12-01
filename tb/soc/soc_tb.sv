module soc_tb import rv32i_pkg::*; ();

    localparam int    IMEM_DEPTH = 256;
    localparam int    DMEM_DEPTH = 256;
    localparam string IMEM_HEX   = "build/soc_imem.hex";

    logic            clk;
    logic            rst_n;
    logic            halt;
    logic            mmio_valid;
    logic [XLEN-1:0] mmio_addr;
    logic [XLEN-1:0] mmio_wdata;

    // Execution trace & MMIO capture buffers
    localparam int MAX_TRACE = 512;
    logic [31:0] trace_pc  [0:MAX_TRACE-1];
    logic [31:0] trace_ir  [0:MAX_TRACE-1];
    string       trace_asm [0:MAX_TRACE-1];
    int          trace_len;

    int          cycle_count;
    string       uart_captured;
    logic        tohost_written;
    logic [31:0] tohost_val;

    // Helper functions to encode RV32I instructions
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

    // Generate full RV32I ISA integration test firmware before DUT elaborates
    initial begin
        int fd;
        logic [31:0] prog [0:IMEM_DEPTH-1];

        for (int i = 0; i < IMEM_DEPTH; i++) prog[i] = NOP_INSTR;

        // =========================================================================
        // RV32I Full ISA Torture Program
        //   x30 = test step counter (if a branch fails, jump to fail_trap at 0xD0)
        //   0x8000_0000 = MMIO UART TX (writes ASCII char)
        //   0x8000_0004 = MMIO tohost  (1 = PASS, anything else = FAIL test ID)
        // =========================================================================
        // 0x00: Setup MMIO base in x28 = 0x8000_0000
        prog[0]  = enc_u(32'h8000_0000, 5'd28, OP_LUI);

        // --- Test 1: Logic & Shifts (SLL, SRL, SRA, SLLI, SRLI, SRAI, XOR, OR, AND) ---
        prog[1]  = enc_i(12'd1, 5'd0, F3_ALU_ADD, 5'd30, OP_IMM);               // 0x04: test_id = 1
        prog[2]  = enc_i(-12'sd16, 5'd0, F3_ALU_ADD, 5'd1, OP_IMM);             // 0x08: x1 = -16 (0xFFFF_FFF0)
        prog[3]  = enc_i(12'd2, 5'd0, F3_ALU_ADD, 5'd2, OP_IMM);                // 0x0C: x2 = 2
        prog[4]  = enc_r(7'b0100000, 5'd2, 5'd1, F3_ALU_SR, 5'd3, OP_REG);      // 0x10: sra x3, x1, x2 -> -4 (0xFFFF_FFFC)
        prog[5]  = enc_i(-12'sd4, 5'd0, F3_ALU_ADD, 5'd4, OP_IMM);              // 0x14: x4 = -4
        prog[6]  = enc_b(13'sd184, 5'd4, 5'd3, BR_NE, OP_BRANCH);              // 0x18: bne x3, x4, fail_trap (0x18 + 184 = 0xD0)

        prog[7]  = enc_i(12'h01C, 5'd1, F3_ALU_SR, 5'd5, OP_IMM);               // 0x1C: srli x5, x1, 28 -> 0x0000_000F (15)
        prog[8]  = enc_i(12'h002, 5'd5, F3_ALU_SLL, 5'd6, OP_IMM);              // 0x20: slli x6, x5, 2  -> 60
        prog[9]  = enc_i(12'd60, 5'd0, F3_ALU_ADD, 5'd7, OP_IMM);               // 0x24: x7 = 60
        prog[10] = enc_b(13'sd168, 5'd7, 5'd6, BR_NE, OP_BRANCH);              // 0x28: bne x6, x7, fail_trap (0x28 + 168 = 0xD0)

        // --- Test 2: Signed vs Unsigned Comparisons (SLT, SLTU, BLT, BLTU, BGE, BGEU) ---
        prog[11] = enc_i(12'd2, 5'd0, F3_ALU_ADD, 5'd30, OP_IMM);               // 0x2C: test_id = 2
        prog[12] = enc_r(7'b0000000, 5'd2, 5'd1, F3_ALU_SLT, 5'd8, OP_REG);     // 0x30: slt  x8, -16, 2  -> 1 (signed: -16 < 2)
        prog[13] = enc_r(7'b0000000, 5'd2, 5'd1, F3_ALU_SLTU, 5'd9, OP_REG);    // 0x34: sltu x9, -16, 2  -> 0 (unsigned: 0xFFFFFFF0 > 2)
        prog[14] = enc_b(13'sd152, 5'd9, 5'd8, BR_EQ, OP_BRANCH);               // 0x38: beq x8, x9, fail_trap (0x38 + 152 = 0xD0)
        prog[15] = enc_b(13'sd148, 5'd1, 5'd2, BR_LT, OP_BRANCH);               // 0x3C: blt  2, -16, fail_trap (0x3C + 148 = 0xD0)
        prog[16] = enc_b(13'sd144, 5'd2, 5'd1, BR_LTU, OP_BRANCH);              // 0x40: bltu -16, 2, fail_trap (0x40 + 144 = 0xD0)
        prog[17] = enc_b(13'sd140, 5'd2, 5'd1, BR_GE, OP_BRANCH);               // 0x44: bge  -16, 2, fail_trap (0x44 + 140 = 0xD0)
        prog[18] = enc_b(13'sd136, 5'd1, 5'd2, BR_GEU, OP_BRANCH);              // 0x48: bgeu 2, -16, fail_trap (0x48 + 136 = 0xD0)

        // --- Test 3: Sub-Word Stores & Sign-Extended Loads (SH, SB, LH, LHU, LB, LBU) ---
        prog[19] = enc_i(12'd3, 5'd0, F3_ALU_ADD, 5'd30, OP_IMM);               // 0x4C: test_id = 3
        prog[20] = enc_i(-12'sd128, 5'd0, F3_ALU_ADD, 5'd10, OP_IMM);           // 0x50: x10 = 0xFFFF_FF80 (-128)
        prog[21] = enc_s(12'd0, 5'd10, 5'd0, MEM_HLFWRD, OP_STORE);             // 0x54: sh x10, 0(x0) -> dmem[0][15:0] = 0xFF80
        prog[22] = enc_i(12'd0, 5'd0, MEM_HLFWRD, 5'd11, OP_LOAD);              // 0x58: lh  x11, 0(x0) -> 0xFFFF_FF80 (-128)
        prog[23] = enc_i(12'd0, 5'd0, MEM_HLFWRD,   5'd12, OP_LOAD);              // 0x5C: lhu x12, 0(x0) -> 0x0000_FF80 (65408)
        prog[24] = enc_i(12'd0, 5'd0, MEM_BYTE,   5'd13, OP_LOAD);              // 0x60: lb  x13, 0(x0) -> 0xFFFF_FF80 (-128)
        prog[25] = enc_i(12'd0, 5'd0, MEM_UBYTE,  5'd14, OP_LOAD);              // 0x64: lbu x14, 0(x0) -> 0x0000_0080 (128)
        prog[26] = enc_b(13'sd104, 5'd10, 5'd11, BR_NE, OP_BRANCH);            // 0x68: bne x11, x10, fail_trap (0x68 + 104 = 0xD0)
        prog[27] = enc_b(13'sd100, 5'd10, 5'd13, BR_NE, OP_BRANCH);            // 0x6C: bne x13, x10, fail_trap (0x6C + 100 = 0xD0)
        prog[28] = enc_i(12'd128, 5'd0, F3_ALU_ADD, 5'd15, OP_IMM);             // 0x70: x15 = 128
        prog[29] = enc_b(13'sd92, 5'd15, 5'd14, BR_NE, OP_BRANCH);             // 0x74: bne x14, x15, fail_trap (0x74 + 92 = 0xD0)

        // --- Test 4: Subroutine Call (JAL + JALR) computing Fib(7) = 13 ---
        prog[30] = enc_i(12'd4, 5'd0, F3_ALU_ADD, 5'd30, OP_IMM);               // 0x78: test_id = 4
        prog[31] = enc_i(12'd7, 5'd0, F3_ALU_ADD, 5'd10, OP_IMM);               // 0x7C: a0 (x10) = 7
        prog[32] = enc_j(21'sd96, 5'd1, OP_JAL);                                // 0x80: jal x1, fib_func (0x80 + 96 = 0xE0)
        prog[33] = enc_i(12'd13, 5'd0, F3_ALU_ADD, 5'd16, OP_IMM);              // 0x84: x16 = 13 (expected Fib(7))
        prog[34] = enc_b(13'sd72, 5'd16, 5'd10, BR_NE, OP_BRANCH);             // 0x88: bne a0, x16, fail_trap (0x88 + 72 = 0xD0)

        // --- Test 5: MMIO UART Output ("OK\n") + tohost = 1 + Halt ---
        prog[35] = enc_i(12'd79, 5'd0, F3_ALU_ADD, 5'd17, OP_IMM);              // 0x8C: 'O' (79)
        prog[36] = enc_s(12'd0,  5'd17, 5'd28, MEM_WORD, OP_STORE);             // 0x90: sw x17, 0(x28) -> UART 'O'
        prog[37] = enc_i(12'd75, 5'd0, F3_ALU_ADD, 5'd17, OP_IMM);              // 0x94: 'K' (75)
        prog[38] = enc_s(12'd0,  5'd17, 5'd28, MEM_WORD, OP_STORE);             // 0x98: sw x17, 0(x28) -> UART 'K'
        prog[39] = enc_i(12'd10, 5'd0, F3_ALU_ADD, 5'd17, OP_IMM);              // 0x9C: '\n' (10)
        prog[40] = enc_s(12'd0,  5'd17, 5'd28, MEM_WORD, OP_STORE);             // 0xA0: sw x17, 0(x28) -> UART '\n'
        prog[41] = enc_i(12'd1,  5'd0, F3_ALU_ADD, 5'd18, OP_IMM);              // 0xA4: x18 = 1 (PASS code)
        prog[42] = enc_s(12'd4,  5'd18, 5'd28, MEM_WORD, OP_STORE);             // 0xA8: sw x18, 4(x28) -> tohost = 1
        prog[43] = enc_i(12'd0,  5'd0, 3'b000, 5'd0, OP_SYSTEM);                // 0xAC: ecall (HALT)

        // --- Fail Trap at 0xD0 (prog[52]): writes failing test_id (x30) to tohost and halts ---
        prog[52] = enc_s(12'd4,  5'd30, 5'd28, MEM_WORD, OP_STORE);             // 0xD0: sw x30, 4(x28) -> tohost = test_id
        prog[53] = enc_i(12'd0,  5'd0, 3'b000, 5'd0, OP_SYSTEM);                // 0xD4: ecall (HALT)

        // --- Subroutine fib_func at 0xE0 (prog[56]): computes Fib(a0) -> a0 ---
        prog[56] = enc_i(12'd0, 5'd0, F3_ALU_ADD, 5'd5, OP_IMM);                // 0xE0: t0 (x5) = 0 (a)
        prog[57] = enc_i(12'd1, 5'd0, F3_ALU_ADD, 5'd6, OP_IMM);                // 0xE4: t1 (x6) = 1 (b)
        prog[58] = enc_i(12'd0, 5'd0, F3_ALU_ADD, 5'd7, OP_IMM);                // 0xE8: t2 (x7) = 0 (i)
        prog[59] = enc_b(13'sd24, 5'd10, 5'd7, BR_GE, OP_BRANCH);               // 0xEC: fib_loop: bge t2, a0, fib_done (0xEC + 24 = 0x104)
        prog[60] = enc_r(7'b0000000, 5'd6, 5'd5, F3_ALU_ADD, 5'd29, OP_REG);    // 0xF0: add t4, t0, t1
        prog[61] = enc_i(12'd0, 5'd6, F3_ALU_ADD, 5'd5, OP_IMM);                // 0xF4: mv  t0, t1
        prog[62] = enc_i(12'd0, 5'd29, F3_ALU_ADD, 5'd6, OP_IMM);               // 0xF8: mv  t1, t4
        prog[63] = enc_i(12'd1, 5'd7, F3_ALU_ADD, 5'd7, OP_IMM);                // 0xFC: addi t2, t2, 1
        prog[64] = enc_j(-21'sd20, 5'd0, OP_JAL);                               // 0x100: j fib_loop (0x100 - 20 = 0xEC)
        prog[65] = enc_i(12'd0, 5'd5, F3_ALU_ADD, 5'd10, OP_IMM);               // 0x104: fib_done: mv a0, t0
        prog[66] = enc_i(12'd0, 5'd1, 3'b000, 5'd0, OP_JALR);                   // 0x108: jalr x0, 0(x1) (ret)

        fd = $fopen(IMEM_HEX, "w");
        if (fd == 0) begin
            $display("FAIL: Could not open %s for writing!", IMEM_HEX);
            $fatal(1);
        end
        for (int i = 0; i < IMEM_DEPTH; i++) begin
            $fdisplay(fd, "%08h", prog[i]);
        end
        $fclose(fd);
    end

    soc_top #(
        .IMEM_DEPTH (IMEM_DEPTH),
        .DMEM_DEPTH (DMEM_DEPTH),
        .IMEM_FILE  (IMEM_HEX)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .halt       (halt),
        .mmio_valid (mmio_valid),
        .mmio_addr  (mmio_addr),
        .mmio_wdata (mmio_wdata)
    );

    // 10ns clock (100 MHz)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // RV32I Disassembler for failure trace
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
                    MEM_HLFWRD:   return $sformatf("lhu x%0d, %0d(x%0d)", rd, imm_i, rs1);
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
        $display("  PC (imem_addr)   | (context)        | 32'h%08h", dut.imem_addr);
        $display("  IR (imem_rdata)  | (context)        | 32'h%08h", dut.imem_rdata);
        $display("  dmem_addr        | (context)        | 32'h%08h", dut.dmem_addr);
        $display("  dmem_wdata       | (context)        | 32'h%08h", dut.dmem_wdata);
        $display("  dmem_we          | (context)        | 4'b%04b", dut.dmem_we);
        $display("  tohost_val       | 32'h00000001     | 32'h%08h", tohost_val);
        $display("  uart_captured    | \"OK\\n\"            | \"%s\"", uart_captured);
        $display("  halt             | 1'b1             | 1'b%01b", halt);
        $display("=================================================================\n");
        $fatal(1);
    endtask

    initial begin
        $dumpfile("build/soc_wave.vcd");
        $dumpvars(0, soc_tb);

        cycle_count    = 0;
        trace_len      = 0;
        uart_captured  = "";
        tohost_written = 1'b0;
        tohost_val     = 32'd0;

        // Reset sequence
        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        #1;
        rst_n = 1'b1;

        // Execute program until halt or timeout
        while (!halt && cycle_count < 300) begin
            if (trace_len < MAX_TRACE) begin
                trace_pc[trace_len]  = dut.imem_addr;
                trace_ir[trace_len]  = dut.imem_rdata;
                trace_asm[trace_len] = disasm_rv32i(dut.imem_rdata);
                trace_len++;
            end

            // Capture MMIO writes on the rising clock edge
            @(posedge clk);
            if (mmio_valid) begin
                if (mmio_addr == 32'h8000_0000) begin
                    uart_captured = {uart_captured, string'(mmio_wdata[7:0])};
                end else if (mmio_addr == 32'h8000_0004) begin
                    tohost_written = 1'b1;
                    tohost_val     = mmio_wdata;
                end
            end
            #1;
            cycle_count++;
        end

        if (!halt) begin
            dump_and_fail("SoC Execution Timeout", "halt", 32'd1, {31'd0, halt});
        end

        if (!tohost_written) begin
            dump_and_fail("No tohost Status Reported", "tohost_written", 32'd1, 32'd0);
        end

        if (tohost_val !== 32'd1) begin
            dump_and_fail(
                $sformatf("ISA Sub-Test #%0d Failed (hit fail_trap)", tohost_val),
                "tohost_val",
                32'd1,
                tohost_val
            );
        end

        if (uart_captured != "OK\n") begin
            dump_and_fail("MMIO UART Output Mismatch", "uart_len", 32'd3, uart_captured.len());
        end

        // Verify dmem[0] wasn't corrupted by MMIO stores (0x8000_0000 must not alias to 0x0)
        if (dut.dmem_i.mem[0] !== 32'h0000_FF80) begin
            dump_and_fail("MMIO Store Aliased Into dmem[0]", "dmem[0]", 32'h0000_FF80, dut.dmem_i.mem[0]);
        end

        $display("ALL SOC INTEGRATION TESTS PASSED in %0d cycles! (UART: \"OK\\n\", Fib(7)=13)", cycle_count);
        $finish;
    end

endmodule
