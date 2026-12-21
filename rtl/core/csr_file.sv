module csr_file import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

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
  input logic mret_taken,

  output logic irq_pending,
  output logic [31:0] mtvec_out,
  output logic [31:0] mepc_out
);

  logic [31:0] mstatus;
  logic [31:0] mie;
  logic [31:0] mtvec;
  logic [31:0] mscratch;
  logic [31:0] mepc;
  logic [31:0] mcause;
  logic [31:0] mtval;
  logic [31:0] mip;

  localparam int MSTATUS_MIE_BIT = 3;
  localparam int MSTATUS_MPIE_BIT = 7;
  localparam int MIP_MTIP_BIT = 7;
  localparam int MIP_MEIP_BIT = 11;
  localparam int MIP_MSIP_BIT = 3;

  always_comb begin
    mip = 32'd0;
    mip[MIP_MTIP_BIT] = timer_irq;
    mip[MIP_MEIP_BIT] = ext_irq;
    mip[MIP_MSIP_BIT] = sw_irq;
  end

  assign irq_pending = mstatus[MSTATUS_MIE_BIT] && |(mie & mip);
  assign mtvec_out = {mtvec[31:2], 2'b00};
  assign mepc_out = mepc;

  always_comb begin
    unique case (csr_addr)
      CSR_MSTATUS: csr_rdata = mstatus;
      CSR_MISA: csr_rdata = 32'h4000_0100; // RV32I bit 30=01 for 32-bit, bit 8='I'
      CSR_MIE: csr_rdata = mie;
      CSR_MTVEC: csr_rdata = mtvec;
      CSR_MSCRATCH: csr_rdata = mscratch;
      CSR_MEPC: csr_rdata = mepc;
      CSR_MCAUSE: csr_rdata = mcause;
      CSR_MTVAL: csr_rdata = mtval;
      CSR_MIP: csr_rdata = mip;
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
      mstatus <= 32'h0000_1800; // [12:11] = 2'b11 (machine mode)
      mie <= 32'd0;
      mtvec <= 32'd0;
      mscratch <= 32'd0;
      mepc <= 32'd0;
      mcause <= 32'd0;
      mtval <= 32'd0;
    end
    else if (trap_taken) begin
      mepc <= {trap_pc[31:2], 2'b00};
      mcause <= trap_cause;
      mtval <= 32'd0;
      mstatus[MSTATUS_MPIE_BIT] <= mstatus[MSTATUS_MIE_BIT];
      mstatus[MSTATUS_MIE_BIT] <= 1'b0;
    end
    else if (mret_taken) begin
      mstatus[MSTATUS_MIE_BIT] <= mstatus[MSTATUS_MPIE_BIT];
      mstatus[MSTATUS_MPIE_BIT] <= 1'b1;
    end
    else if (csr_we) begin
      unique case (csr_addr)
        CSR_MSTATUS: begin
          mstatus[MSTATUS_MIE_BIT] <= csr_next_val[MSTATUS_MIE_BIT];
          mstatus[MSTATUS_MPIE_BIT] <= csr_next_val[MSTATUS_MPIE_BIT];
          mstatus[12:11] <= 2'b11;
        end
      CSR_MIE: mie <= csr_next_val & 32'h0000_0888;
      CSR_MTVEC: mtvec <= {csr_next_val[31:2], 2'b00};
      CSR_MSCRATCH: mscratch <= csr_next_val;
      CSR_MEPC: mepc <= {csr_next_val[31:2], 2'b00};
      CSR_MCAUSE: mcause <= csr_next_val;
      CSR_MTVAL: mtval <= csr_next_val;
      default: ;
      endcase
    end
  end

endmodule

