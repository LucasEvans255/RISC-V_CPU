module lsu import rv32i_pkg::*; (
  input logic [31:0] addr,
  input logic [31:0] store_data,
  input logic [2:0] funct3,
  input logic mem_write,
  input logic [31:0] mem_rdata,
  output logic [31:0] mem_wdata,
  output logic [3:0] mem_byte_mask,
  output logic [31:0] load_data
);
  logic [7:0] selected_byte;
  logic [15:0] selected_hlfwrd;
  /* When writing a size less than a byte,
  * the memory will use the byte mask to determine what bytes to write */
  always_comb begin
    mem_wdata       = 32'd0;
    mem_byte_mask   = 4'b0000;
    load_data       = 32'd0;
    selected_byte   = 8'd0;
    selected_hlfwrd = 16'd0;

    if (mem_write) begin
      unique case (funct3)
        MEM_BYTE: begin
          mem_wdata = {4{store_data[7:0]}};
          mem_byte_mask = 4'b0001 << addr[1:0];
        end
        MEM_HLFWRD: begin
          mem_wdata = {2{store_data[15:0]}};
          mem_byte_mask = addr[1] ? 4'b1100 : 4'b0011;
        end
        MEM_WORD: begin
          mem_wdata = store_data;
          mem_byte_mask = 4'b1111;
        end
        default:
          mem_byte_mask = 4'b0000;
      endcase
    end
    else begin
      unique case (addr[1:0])
        2'b00: begin
          selected_byte = mem_rdata[7:0];
        end
        2'b01: begin 
          selected_byte = mem_rdata[15:8];
        end
        2'b10: begin 
          selected_byte = mem_rdata[23:16];
        end
        2'b11: begin 
          selected_byte = mem_rdata[31:24];
        end
      endcase
      
      unique case (addr[1])
        1'b0: begin 
          selected_hlfwrd = mem_rdata[15:0];
        end
        1'b1: begin 
          selected_hlfwrd = mem_rdata[31:16];
        end
      endcase

      unique case (funct3)
        MEM_BYTE: load_data = {{24{selected_byte[7]}}, selected_byte};
        MEM_HLFWRD: load_data = {{16{selected_hlfwrd[15]}}, selected_hlfwrd};
        MEM_WORD: load_data = mem_rdata;
        MEM_UBYTE: load_data = {24'b0, selected_byte};
        MEM_UHLFWRD: load_data = {16'b0, selected_hlfwrd};
        default: load_data = 32'b0;
      endcase
    end
  end

endmodule
