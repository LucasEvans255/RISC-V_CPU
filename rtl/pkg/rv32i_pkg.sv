package rv32i_pkg;
  localparam int XLEN = 32;
  localparam logic [31:0] NOP_INSTR = 32'h0000_0013;

  localparam logic [31:0] ADDR_DMEM_BASE = 32'h0000_8000;
  // IO ADDR
  localparam logic [31:0] ADDR_UART_TX = 32'h1000_0000;
  // Main exit value addr
  localparam logic [31:0] ADDR_SIM_EXIT = 32'h2000_0000;
  localparam logic [31:0] ADDR_MCYCLE = 32'h3000_0000;

  typedef enum logic [6:0] {
    OP_REG = 7'b0110011,
    OP_IMM = 7'b0010011,
    OP_LOAD = 7'b0000011,
    OP_STORE = 7'b0100011,
    OP_BRANCH = 7'b1100011,
    OP_JAL = 7'b1101111,
    OP_JALR = 7'b1100111,
    OP_LUI = 7'b0110111,
    OP_AUIPC = 7'b0010111,
    OP_SYSTEM = 7'b1110011,
    OP_AMO = 7'b0101111,
    OP_MISC_MEM = 7'b0001111
  } opcode_e;

  typedef enum logic [2:0] {
    BR_EQ = 3'b000,
    BR_NE = 3'b001,
    BR_LT = 3'b100,
    BR_GE = 3'b101,
    BR_LTU = 3'b110,
    BR_GEU = 3'b111
  } branch_funct3_e;

  typedef enum logic [2:0] {
    MEM_BYTE = 3'b000,
    MEM_HLFWRD = 3'b001,
    MEM_WORD = 3'b010,
    MEM_UBYTE = 3'b100,
    MEM_UHLFWRD = 3'b101
  } mem_funct3_e;

  typedef enum logic [2:0] {
    F3_ALU_ADD = 3'b000,
    F3_ALU_XOR = 3'b100,
    F3_ALU_OR = 3'b110,
    F3_ALU_AND = 3'b111,
    F3_ALU_SLL = 3'b001,
    F3_ALU_SR = 3'b101,
    F3_ALU_SLT = 3'b010,
    F3_ALU_SLTU = 3'b011
  } alu_funct3_e;

  typedef enum logic [2:0] {
    F3_ALU_M_MUL = 3'b000,
    F3_ALU_M_MULH = 3'b001,
    F3_ALU_M_MULHSU = 3'b010,
    F3_ALU_M_MULHU = 3'b011,
    F3_ALU_M_DIV = 3'b100,
    F3_ALU_M_DIVU = 3'b101,
    F3_ALU_M_REM = 3'b110,
    F3_ALU_M_REMU = 3'b111
  } alu_m_funct3_e;

  typedef enum logic [3:0] {
    ALU_ADD = 4'b0000,
    ALU_SUB = 4'b0001,
    ALU_XOR = 4'b0010,
    ALU_OR = 4'b0011,
    ALU_AND = 4'b0100,
    ALU_SLL = 4'b0101,
    ALU_SRL = 4'b0110,
    ALU_SRA = 4'b0111,
    ALU_SLT = 4'b1000,
    ALU_SLTU = 4'b1001,
    ALU_PASS = 4'b1010
  } alu_op_e;

  typedef enum logic [2:0] {
    IMM_TYPE_I = 3'b000,
    IMM_TYPE_S = 3'b001,
    IMM_TYPE_B = 3'b010,
    IMM_TYPE_U = 3'b011,
    IMM_TYPE_J = 3'b100
  } imm_type_e;

  typedef enum logic [1:0] {
    ALU_SRC_A_RS1 = 2'd0,
    ALU_SRC_A_PC = 2'd1,
    ALU_SRC_A_ZERO = 2'd2
  } alu_src_a_e;

  typedef enum logic [1:0] {
    ALU_SRC_B_RS2 = 2'd0,
    ALU_SRC_B_IMM = 2'd1
  } alu_src_b_e;

  typedef enum logic [1:0] {
    WB_ALU = 2'd0,
    WB_MEM = 2'd1,
    WB_PC4 = 2'd2,
    WB_CSR = 2'd3
  } wb_sel_e;

  typedef enum logic [11:0] {
    CSR_MSTATUS = 12'h300, // global state e.g. privilege
    CSR_MISA = 12'h301,
    CSR_MIE = 12'h304, // interrupt enable
    CSR_MTVEC = 12'h305, // trap vector base
    CSR_MSCRATCH = 12'h340, // scratch space register
    CSR_MEPC = 12'h341, // address of instr that caused trap
    CSR_MCAUSE = 12'h342, // why a trap occured
    CSR_MTVAL = 12'h343, // hold exception-specific info
    CSR_MIP = 12'h344, // machine interrupt pending
    CSR_MEDELEG = 12'h302, // Machine Exception DELEGation bitmask
    CSR_MIDELEG = 12'h303, // Machine Interrupt DELEGation bitmask
    CSR_SSTATUS = 12'h100, // supervisor view of mstatus
    CSR_SIE = 12'h104, // supervisor view of mie masked by mdegleg
    CSR_STVEC = 12'h105, // supervisor trap vector base addr
    CSR_SSCRATCH = 12'h140, // s-mode trap handler scratch register
    CSR_SEPC = 12'h141, // supervisor exception PC
    CSR_SCAUSE = 12'h142,
    CSR_STVAL = 12'h143,
    CSR_SIP = 12'h144, // supervisor view of mip masked by mideleg
    CSR_SATP = 12'h180,
    CSR_TIME = 12'hC01,
    CSR_TIMEH = 12'hC81,
    CSR_MHARTID = 12'hF14, // Machine Hardware Thread ID - what thread is currently executing code
    CSR_MVENDORID = 12'hF11, // vendor id, required for linux
    CSR_MARCHID = 12'hF12,
    CSR_MIMPID = 12'hF13, // implementation ID, also required for linux
    CSR_MCOUNTEREN = 12'h306, // controls whether S-mode and U-mode programs can see S-mode perf numbers
    CSR_SCOUNTEREN = 12'h106 // Same as above but only for S-mode affecting U-mode
  } csr_addr_e;

  typedef enum logic [1:0] {
    CSR_NOP = 2'b00,
    CSR_WRITE = 2'b01, // CSRRW / CSRRWI
    CSR_SET = 2'b10, // CSRRS / CSRRSI
    CSR_CLEAR = 2'b11 // CSRRC / CSRRCI
  } csr_op_e;

  typedef enum logic [2:0] {
    CSRRW = 3'b001,
    CSRRS = 3'b010,
    CSRRC = 3'b011,
    CSRRWI = 3'b101,
    CSRRSI = 3'b110,
    CSRRCI = 3'b111
  } csr_funct3_e;

  typedef enum logic [4:0] {
    AMO_LR = 5'b00010,
    AMO_SC = 5'b00011,
    AMO_SWAP = 5'b00001,
    AMO_ADD = 5'b00000,
    AMO_XOR = 5'b00100,
    AMO_AND = 5'b01100,
    AMO_OR = 5'b01000,
    AMO_MIN = 5'b10000,
    AMO_MAX = 5'b10100,
    AMO_MINU = 5'b11000,
    AMO_MAXU = 5'b11100
  } amo_funct5_e;

  typedef enum logic { AMO_IDLE, AMO_WRITE } amo_state_e;

  typedef enum logic [2:0] {
    MISC_MEM_FENCE = 3'b000,
    MISC_MEM_FENCE_I = 3'b001
  } misc_mem_funct3_e;

  typedef enum logic [1:0] {
    PRIV_U = 2'b00,
    PRIV_S = 2'b01,
    PRIV_M = 2'b11
  } priv_e;

  typedef enum logic [1:0] {
    MMU_IDLE = 2'b00,
    MMU_L0 = 2'b01,
    MMU_L1 = 2'b10
  } mmu_state_e;

  typedef struct packed {
    logic valid;
    logic is_superpage;
    logic [19:0] vpn;
    logic [21:0] ppn;
    logic [7:0] flags; // D A G U X W R V
  } tlb_entry_t;

  typedef struct packed {
    alu_op_e alu_op;
    alu_src_a_e alu_src_a;
    alu_src_b_e alu_src_b;
    wb_sel_e wb_sel;
    mem_funct3_e mem_type;
    alu_m_funct3_e mdu_op;
    imm_type_e imm_type;
    logic reg_write;
    logic mem_read;
    logic mem_write;
    logic branch;
    logic jump;
    logic jalr;
    logic halt;
    logic csr_we;
    csr_op_e csr_op;
    logic csr_imm;
    logic is_ecall;
    logic is_ebreak;
    logic is_mret;
    logic is_sret;
    logic is_sfence_vma;
    logic is_fence_i;
    logic is_mtype;
    logic is_amo;
    amo_funct5_e amo_op;
  } ctrl_t;

  typedef struct packed {
    logic [31:0] pc;
    logic [31:0] pc_plus_4;
    logic [31:0] instr;
  } if_id_latch;

  typedef struct packed {
    logic [6:0] opcode;
    logic [4:0] rd;
    logic [2:0] funct3;
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic [31:0] imm;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] pc;
    logic [31:0] pc_plus_4;
    ctrl_t ctrl_sig;
  } id_ex_latch;

  typedef struct packed {
    logic [31:0] alu_result;
    logic [31:0] rs2_data;
    logic [31:0] pc_plus_4;
    logic [4:0] rd;
    logic [31:0] csr_rdata;
    logic [31:0] pc;
    ctrl_t ctrl_sig;
  } ex_mem_latch;

  typedef struct packed {
    logic [31:0] pc_plus_4;
    logic [31:0] alu_result;
    logic [31:0] lsu_rdata;
    logic [4:0] rd;
    logic [31:0] csr_rdata;
    ctrl_t ctrl_sig;
  } mem_wb_latch;

  typedef enum logic [1:0] {
    ALU_FORWARD_MUX_ID_EX = 2'b00,
    ALU_FORWARD_MUX_MEM_WB = 2'b10,
    ALU_FORWARD_MUX_EX_MEM  = 2'b01
  } alu_forward_mux_e;

  typedef enum logic [3:0] {
    UART_16550_THR_RBR = 4'h0,
    UART_16550_IER = 4'h1,
    UART_16550_IIR_FIFO = 4'h2,
    UART_16550_LCR = 4'h3,
    UART_16550_MCR = 4'h4,
    UART_16550_LSR = 4'h5,
    UART_16550_MSR = 4'h6,
    UART_16550_SCR = 4'h7
  } uart_16550_register_e;

endpackage
