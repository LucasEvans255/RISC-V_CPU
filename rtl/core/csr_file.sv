module csr_file import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,
  input logic [63:0] mtime_in,

  input logic [11:0] csr_addr,
  input logic [31:0] csr_wdata,
  input csr_op_e csr_op,
  input logic csr_we,
  output logic [31:0] csr_rdata,

  input logic timer_irq,
  input logic sw_irq,
  input logic ext_irq,

  input logic trap_taken,
  input logic [31:0] trap_pc,
  input logic [31:0] trap_cause,
  input logic [31:0] trap_val,
  input logic mret_taken,
  input logic sret_taken,

  output logic irq_pending,
  output logic [31:0] trap_target,
  output logic [31:0] mtvec_out,
  output logic [31:0] stvec_out,
  output logic [31:0] mepc_out,
  output logic [31:0] sepc_out, // Supervisor exception program counter

  output logic [31:0] satp_out, // supervisor address translation protection
  output priv_e priv_mode_out,
  output logic mstatus_sum_out,
  output logic mstatus_mxr_out
);
  priv_e priv_mode;
  logic [31:0] mstatus;
  logic [31:0] mie;
  logic [31:0] mtvec;
  logic [31:0] mscratch;
  logic [31:0] mepc;
  logic [31:0] mcause;
  logic [31:0] mtval;
  logic [31:0] mip;
  logic [31:0] medeleg;
  logic [31:0] mideleg;
  logic [31:0] stvec;
  logic [31:0] sscratch;
  logic [31:0] sepc;
  logic [31:0] scause;
  logic [31:0] stval;
  logic [31:0] satp;
  logic [63:0] mtime;
  logic [31:0] mhartid;
  logic [31:0] mvendorid;
  logic [31:0] marchid;
  logic [31:0] mimpid;
  logic [31:0] mcounteren;
  logic [31:0] scounteren;

  logic [31:0] pending_irqs;
  logic [31:0] m_irqs;
  logic [31:0] s_irqs;
  logic m_irq_en;
  logic s_irq_en;
  logic delegate_to_s;

  localparam int MSTATUS_SIE_BIT = 1;
  localparam int MSTATUS_MIE_BIT = 3;
  localparam int MSTATUS_SPIE_BIT = 5;
  localparam int MSTATUS_MPIE_BIT = 7;
  localparam int MSTATUS_SPP_BIT = 8;
  localparam int MSTATUS_MPP_LO_BIT = 11;
  localparam int MSTATUS_MPP_HI_BIT = 12;
  localparam int MSTATUS_SUM_BIT = 18; // Supervisor User Memory
  localparam int MSTATUS_MXR_BIT = 19; // Make eXecutable Readable

  localparam int MIP_MTIP_BIT = 7;
  localparam int MIP_MEIP_BIT = 11;
  localparam int MIP_MSIP_BIT = 3;

  localparam logic [31:0] SSTATUS_MASK =
    (32'd1 << MSTATUS_SIE_BIT) |
    (32'd1 << MSTATUS_SPIE_BIT) |
    (32'd1 << MSTATUS_SPP_BIT) |
    (32'd1 << MSTATUS_SUM_BIT) |
    (32'd1 << MSTATUS_MXR_BIT);
 
  // S + M IP (interrupt pending : 1, 3),
  // TIP (timer interrupt pending: 5, 7),
  // EIP (external interrupt pending: 9, 11)
  localparam logic [31:0] MIE_MASK = 32'h0000_0AAA;
 

  assign pending_irqs = mie & mip;
  assign m_irqs = pending_irqs & ~mideleg;
  assign s_irqs = pending_irqs & mideleg;

  assign m_irq_en = (priv_mode != PRIV_M) || mstatus[MSTATUS_MIE_BIT];
  assign s_irq_en = (priv_mode == PRIV_U) || (priv_mode == PRIV_S && mstatus[MSTATUS_SIE_BIT]);

  assign irq_pending = (m_irq_en && |m_irqs) || (s_irq_en && |s_irqs);

  assign delegate_to_s = (priv_mode != PRIV_M) &&
    (trap_cause[31] ? mideleg[trap_cause[4:0]] : medeleg[trap_cause[4:0]]);

  assign mtvec_out = {mtvec[31:2], 2'b00};
  assign stvec_out = {stvec[31:2], 2'b00};
  assign trap_target = delegate_to_s ? stvec_out : mtvec_out;
  assign mepc_out = mepc;
  assign sepc_out = sepc;
  assign satp_out = satp;
  assign priv_mode_out = priv_mode;
  assign mstatus_sum_out = mstatus[MSTATUS_SUM_BIT];
  assign mstatus_mxr_out = mstatus[MSTATUS_MXR_BIT];

  always_comb begin
    mip = 32'd0;
    mip[MIP_MTIP_BIT] = timer_irq;
    mip[MIP_MEIP_BIT] = ext_irq;
    mip[MIP_MSIP_BIT] = sw_irq;
  end

  assign mtime = mtime_in;

  assign mhartid = 32'd0;
  assign mvendorid = 32'd0;
  assign marchid = 32'd0;
  assign mimpid = 32'd0;

  always_comb begin
    unique case (csr_addr)
      CSR_MSTATUS: csr_rdata = mstatus;
      CSR_MISA: csr_rdata = 32'h4014_1101;
      CSR_MIE: csr_rdata = mie;
      CSR_MTVEC: csr_rdata = mtvec;
      CSR_MSCRATCH: csr_rdata = mscratch;
      CSR_MEPC: csr_rdata = mepc;
      CSR_MCAUSE: csr_rdata = mcause;
      CSR_MTVAL: csr_rdata = mtval;
      CSR_MIP: csr_rdata = mip;
      CSR_MEDELEG: csr_rdata = medeleg;
      CSR_MIDELEG: csr_rdata = mideleg;
      CSR_SSTATUS: csr_rdata = mstatus & SSTATUS_MASK;
      CSR_SIE: csr_rdata = mie & mideleg;
      CSR_STVEC: csr_rdata = stvec;
      CSR_SSCRATCH: csr_rdata = sscratch;
      CSR_SEPC: csr_rdata = sepc;
      CSR_SCAUSE: csr_rdata = scause;
      CSR_STVAL: csr_rdata = stval;
      CSR_SIP: csr_rdata = mip & mideleg;
      CSR_SATP: csr_rdata = satp;
      CSR_TIME: csr_rdata = mtime[31:0];
      CSR_TIMEH: csr_rdata = mtime[63:32];
      CSR_MHARTID: csr_rdata = mhartid;
      CSR_MVENDORID: csr_rdata = mvendorid;
      CSR_MARCHID: csr_rdata = marchid;
      CSR_MIMPID: csr_rdata = mimpid;
      CSR_MCOUNTEREN: csr_rdata = mcounteren;
      CSR_SCOUNTEREN: csr_rdata = scounteren;
      default: csr_rdata = 32'd0;
    endcase
  end

  logic [31:0] csr_next_val;
  always_comb begin
    unique case (csr_op)
      CSR_WRITE: csr_next_val = csr_wdata;
      CSR_SET: csr_next_val = csr_rdata | csr_wdata;
      CSR_CLEAR: csr_next_val = csr_rdata & ~csr_wdata;
      default: csr_next_val = csr_rdata;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      priv_mode <= PRIV_M;
      mstatus <= 32'h0000_1800; // [12:11] = 2'b11 (machine mode)
      mie <= 32'd0;
      mtvec <= 32'd0;
      mscratch <= 32'd0;
      mepc <= 32'd0;
      mcause <= 32'd0;
      mtval <= 32'd0;
      medeleg <= 32'd0;
      mideleg <= 32'd0;
      stvec <= 32'd0;
      sscratch <= 32'd0;
      sepc <= 32'd0;
      scause <= 32'd0;
      stval <= 32'd0;
      satp <= 32'd0;
    end
    else if (trap_taken) begin
      if (delegate_to_s) begin
        sepc <= {trap_pc[31:2], 2'b00};
        scause <= trap_cause;
        stval <= trap_val;
        mstatus[MSTATUS_SPIE_BIT] <= mstatus[MSTATUS_SIE_BIT];
        mstatus[MSTATUS_SIE_BIT] <= 1'b0;
        mstatus[MSTATUS_SPP_BIT] <= (priv_mode == PRIV_S);
        priv_mode <= PRIV_S;
      end else begin
        mepc <= {trap_pc[31:2], 2'b00};
        mcause <= trap_cause;
        mtval <= trap_val;
        mstatus[MSTATUS_MPIE_BIT] <= mstatus[MSTATUS_MIE_BIT];
        mstatus[MSTATUS_MIE_BIT] <= 1'b0;
        mstatus[MSTATUS_MPP_HI_BIT:MSTATUS_MPP_LO_BIT] <= priv_mode;
        priv_mode <= PRIV_M;
      end
    end
    else if (mret_taken) begin
      priv_mode <= priv_e'(mstatus[MSTATUS_MPP_HI_BIT:MSTATUS_MPP_LO_BIT]);
      mstatus[MSTATUS_MIE_BIT] <= mstatus[MSTATUS_MPIE_BIT];
      mstatus[MSTATUS_MPIE_BIT] <= 1'b1;
      mstatus[MSTATUS_MPP_HI_BIT:MSTATUS_MPP_LO_BIT] <= PRIV_U;
    end
    else if (sret_taken) begin
      priv_mode <= mstatus[MSTATUS_SPP_BIT] ? PRIV_S : PRIV_U;
      mstatus[MSTATUS_SIE_BIT] <= mstatus[MSTATUS_SPIE_BIT];
      mstatus[MSTATUS_SPIE_BIT] <= 1'b1;
      mstatus[MSTATUS_SPP_BIT] <= 1'b0;
    end
    else if (csr_we) begin
      unique case (csr_addr)
        CSR_MSTATUS: begin
          mstatus[MSTATUS_SIE_BIT] <= csr_next_val[MSTATUS_SIE_BIT];
          mstatus[MSTATUS_MIE_BIT] <= csr_next_val[MSTATUS_MIE_BIT];
          mstatus[MSTATUS_SPIE_BIT] <= csr_next_val[MSTATUS_SPIE_BIT];
          mstatus[MSTATUS_MPIE_BIT] <= csr_next_val[MSTATUS_MPIE_BIT];
          mstatus[MSTATUS_SPP_BIT] <= csr_next_val[MSTATUS_SPP_BIT];
          mstatus[MSTATUS_MPP_HI_BIT:MSTATUS_MPP_LO_BIT] <= csr_next_val[MSTATUS_MPP_HI_BIT:MSTATUS_MPP_LO_BIT];
          mstatus[MSTATUS_SUM_BIT] <= csr_next_val[MSTATUS_SUM_BIT];
          mstatus[MSTATUS_MXR_BIT] <= csr_next_val[MSTATUS_MXR_BIT];
        end
        CSR_SSTATUS: begin
          mstatus[MSTATUS_SIE_BIT] <= csr_next_val[MSTATUS_SIE_BIT];
          mstatus[MSTATUS_SPIE_BIT] <= csr_next_val[MSTATUS_SPIE_BIT];
          mstatus[MSTATUS_SPP_BIT] <= csr_next_val[MSTATUS_SPP_BIT];
          mstatus[MSTATUS_SUM_BIT] <= csr_next_val[MSTATUS_SUM_BIT];
          mstatus[MSTATUS_MXR_BIT] <= csr_next_val[MSTATUS_MXR_BIT];
        end
        CSR_MIE: mie <= csr_next_val & MIE_MASK;
        CSR_SIE: mie <= (mie & ~mideleg) | (csr_next_val & mideleg);
        CSR_MTVEC: mtvec <= {csr_next_val[31:2], 2'b00};
        CSR_STVEC: stvec <= {csr_next_val[31:2], 2'b00};
        CSR_MSCRATCH: mscratch <= csr_next_val;
        CSR_SSCRATCH: sscratch <= csr_next_val;
        CSR_MEPC: mepc <= {csr_next_val[31:2], 2'b00};
        CSR_SEPC: sepc <= {csr_next_val[31:2], 2'b00};
        CSR_MCAUSE: mcause <= csr_next_val;
        CSR_SCAUSE: scause <= csr_next_val;
        CSR_MTVAL: mtval <= csr_next_val;
        CSR_STVAL: stval <= csr_next_val;
        CSR_MEDELEG: medeleg <= csr_next_val;
        CSR_MIDELEG: mideleg <= csr_next_val;
        CSR_SATP: satp <= csr_next_val;
        CSR_MCOUNTEREN: mcounteren <= csr_next_val;
        CSR_SCOUNTEREN: scounteren <= csr_next_val;
        default: ;
      endcase
    end
  end

endmodule

