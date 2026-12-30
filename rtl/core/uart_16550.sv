module uart_16550 import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

  input logic [2:0] addr_offset,
  input logic [31:0] wdata,
  input logic [3:0] we,
  input logic re,
  output logic [31:0] rdata
);
  logic [7:0] rbr;
  logic [7:0] ier;
  logic [7:0] iir;
  logic [7:0] lcr;
  logic [7:0] mcr;
  logic [7:0] lsr;
  logic [7:0] msr;
  logic [7:0] scr;
  uart_16550_register_e offset;

  assign rbr = 8'h00;
  assign iir = 8'h01;
  assign lsr = 8'h60;
  assign msr = 8'h00;
  assign offset = uart_16550_register_e'(addr_offset);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ier <= 8'h00;
      lcr <= 8'h00;
      mcr <= 8'h00;
      scr <= 8'h00;
    end
    else begin
      // assume they tried to write the last byte
      // because fuck them if they didn't
      // actually we cant do that because it fucks it
      if (|we) begin
        unique case (offset)
          UART_16550_THR_RBR: begin
            // if lcr[7] is set then offsets 0 and 1 are being used as baud
            // rate registers
            if (!lcr[7]) begin
              unique case (we)
                4'b0001: $write("%c", wdata[7:0]);
                4'b0010: $write("%c", wdata[15:8]);
                4'b0100: $write("%c", wdata[23:16]);
                4'b1000: $write("%c", wdata[31:24]);
                default: $write("%c", wdata[7:0]);
              endcase
              $fflush();
            end
          end
          UART_16550_IER: ier <= wdata[7:0];
          UART_16550_IIR_FIFO: ; // we dont do anything yet
          UART_16550_LCR: lcr <= wdata[7:0];
          UART_16550_MCR: mcr <= wdata[7:0];
          UART_16550_LSR: ; // read-only
          UART_16550_MSR: ; // read-only
          UART_16550_SCR: scr <= wdata[7:0];
          default: ;
        endcase
      end
    end
  end

  always_comb begin
    if (!re) rdata = 32'd0;
    else begin
      unique case (offset)
        UART_16550_THR_RBR: rdata = {4{rbr}};
        UART_16550_IER: rdata = {4{ier}};
        UART_16550_IIR_FIFO: rdata = {4{iir}};
        UART_16550_LCR: rdata = {4{lcr}};
        UART_16550_MCR: rdata = {4{mcr}};
        UART_16550_LSR: rdata = {4{lsr}};
        UART_16550_MSR: rdata = {4{msr}};
        UART_16550_SCR: rdata = {4{scr}};
        default: rdata = 32'd0;
      endcase
    end
  end

endmodule
