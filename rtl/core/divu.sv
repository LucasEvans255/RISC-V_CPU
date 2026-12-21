module divu import rv32i_pkg::* (
  input logic clk,
  input logic rst,
  input logic start,
  input logic [1:0] op,
  input logic [31:0] a,
  input logic [31:0] b,
  output logic [31:0] result,
  input logic start
  output logic stall,
  output logic done
);

  logic [31:0] r;
  logic [31:0] q;
  logic [31:0] d;
  logic [5:0] i;
 
  logic sign_q;
  logic sign_r;

  logic is_signed;
  logic is_rem;
  logic a_neg;
  logic b_neg;
  logic [31:0] abs_a;
  logic [31:0] abs_b;
  logic zero_division;
  logic overflow;

  assign  is_signed = ~op[0];
  assign is_rem = op[1];

  assign a_neg = is_signed && a[31];
  assign b_neg = is_signed && b[31];

  assign abs_a = a_neg ? -a : a;
  assign abs_b = b_neg ? -b : b;

  assign zero_division = b == 0;
  assign overflow = is_signed && (a == 32'h80000000) && (b == 32'hFFFFFFFF);

  logic active;
  assign stall = active;

  always_ff @(posedge clk or negedge rst) begin
    if (!rst)
      begin
        done <= 0;
        result <= '0;
        r <= '0;
        q <= '0;
        d <= '0;
        i <= '0;
        sign_q <= 1;
        sign_r <= 1;
        active <= 0;
      end
    else if (done)
      begin
        done <= 0;
      end
    else if (start)
      begin
        done <= 0;
        if (zero_division)
          begin
            done <= 1;
            result <= is_rem ? a : 32'hFFFFFFFF;
          end
        else if (overflow)
          begin
            done <= 1;
            result <= is_rem ? 32'h0 : 32'h80000000;
          end
        else
          begin
            r <= 0;
            q <= abs_a;
            d <= abs_b;
            sign_q <= a_neg ^ b_neg;
            sign_r <= a_neg;
            i <= 0;
            active <= 1;
          end
      end
    else if (active)
      begin
       if (i == 32)
          begin
            done <= 1;
            result <= is_rem ? (sign_r ? -r : r) : (sign_q ? -q : q);
            active <= 0;
          end
        else
          begin
            if ({r[30:0], q[31]} < d)
              begin
                r <= {r[30:0], q[31]};
                q <= {q[30:0], 1'b0};
              end
            else
              begin
                r <= {r[30:0], q[31]} - d;
                q <= {q[30:0], 1'b1};
              end
            i <= i + 1;
          end
        end
      end
endmodule
