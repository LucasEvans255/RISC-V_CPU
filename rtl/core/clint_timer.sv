module clint_timer import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

  input logic [15:0] addr_offset,
  input logic [31:0] wdata,
  input logic [3:0] we,
  input logic re,
  output logic [31:0] rdata,

  output logic timer_irq,
  output logic sw_irq,
  output logic [63:0] mtime_out
);

  logic [63:0] mtime;
  logic [6:0] cur_tick_progress;
  logic [63:0] mtimecmp;
  logic msip;

  localparam logic [15:0] MTIMECMP_LO = 16'h4000;
  localparam logic [15:0] MTIMECMP_HI = 16'h4004;
  localparam logic [15:0] MTIME_LO = 16'hBFF8;
  localparam logic [15:0] MTIME_HI = 16'hBFFC;
  localparam logic [15:0] MSIP = 16'h0000;

  assign timer_irq = (mtime >= mtimecmp);
  assign sw_irq = msip;
  assign mtime_out = mtime;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mtime <= 64'd0;
      cur_tick_progress <= 7'd0;
      mtimecmp <= 64'hFFFF_FFFF_FFFF_FFFF;
      msip <= 1'b0;
    end
    else begin
      if (!(|we && (addr_offset == MTIME_LO || addr_offset == MTIME_HI))) begin
        if (cur_tick_progress == 7'd99) begin
          cur_tick_progress <= 7'd0;
          mtime <= mtime + 1;
        end
        else begin
          cur_tick_progress <= cur_tick_progress + 1;
        end
      end

      if (|we) begin
        unique case (addr_offset)
          MTIMECMP_LO: begin
            if (we[0]) mtimecmp[7:0] <= wdata[7:0];
            if (we[1]) mtimecmp[15:8] <= wdata[15:8];
            if (we[2]) mtimecmp[23:16] <= wdata[23:16];
            if (we[3]) mtimecmp[31:24] <= wdata[31:24];
          end
          MTIMECMP_HI:
          begin
            if (we[0]) mtimecmp[39:32] <= wdata[7:0];
            if (we[1]) mtimecmp[47:40] <= wdata[15:8];
            if (we[2]) mtimecmp[55:48] <= wdata[23:16];
            if (we[3]) mtimecmp[63:56] <= wdata[31:24];
          end
          MTIME_LO: begin
            if (we[0]) mtime[7:0] <= wdata[7:0];
            if (we[1]) mtime[15:8] <= wdata[15:8];
            if (we[2]) mtime[23:16] <= wdata[23:16];
            if (we[3]) mtime[31:24] <= wdata[31:24];
          end
          MTIME_HI:
          begin
            if (we[0]) mtime[39:32] <= wdata[7:0];
            if (we[1]) mtime[47:40] <= wdata[15:8];
            if (we[2]) mtime[55:48] <= wdata[23:16];
            if (we[3]) mtime[63:56] <= wdata[31:24];
          end
          MSIP: msip <= wdata[0];
        endcase
      end
    end
  end

  always_comb begin
    rdata = 32'd0;
    if (re) begin
      unique case (addr_offset)
        MTIMECMP_LO: rdata = mtimecmp[31:0];
        MTIMECMP_HI: rdata = mtimecmp[63:32];
        MTIME_LO: rdata = mtime[31:0];
        MTIME_HI: rdata = mtime[63:32];
        MSIP: rdata = {31'd0, msip};
        default: rdata = 32'd0;
      endcase
    end
  end

endmodule
