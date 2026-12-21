module mulu import rv32i_pkg::* (
  input logic clk,
  input logic rst,
  input logic [1:0] op,
  input logic [31:0] a,
  input logic [31:0] b,
  output logic [31:0] result,
  input logic start,
  output logic stall,
  output logic done
);

  logic [63:0] acc;
  logic [63:0] x;
  logic [63:0] y;
  logic [5:0]  i;
  logic active;
  assign stall = active;

  wire [63:0] final_acc = (b[31] && !op[1] && op[0]) ? (acc - x) : acc;

  always_ff @(posedge clk or negedge rst) begin
    if (!rst) begin
      done   <= 1'b0;
      result <= '0;
      acc    <= '0;
      x      <= '0;
      y      <= '0;
      i      <= '0;
      active <= 0;
    end else begin
      if (done) begin
        done <= 0;
      end

      if (start) begin
        acc    <= '0;
        if (op[1] == op[0])
          begin
            x <= {32'b0, a};
            y <= {32'b0, b};
          end
        else if (op[1] == 0 && op[0] == 1)
          begin
            x <= {{32{a[31]}}, a};
            y <= {{32{b[31]}}, b};
          end
        else
          begin
            x <= {{32{a[31]}}, a};
            y <= {32'b0, b};
          end
        i      <= '0;
        active <= 1;
        done   <= 0;
      end else if (active) begin
        if (i == 32) begin
          done   <= 1;
          active <= 1'b0;
          if (op == 2'b00)
            begin
              result <= final_acc[31:0];
            end
          else
            begin
              result <= final_acc[63:32];
            end
        end else begin
          if (y[0]) begin
            acc <= acc + x;
          end
          x <= x << 1;
          y <= y >> 1;
          i <= i + 1;
        end
      end
    end
  end

endmodule
