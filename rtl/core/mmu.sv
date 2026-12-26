module mmu import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

  input logic [31:0] satp,
  input priv_e priv_mode,
  input logic mstatus_sum,
  input logic mstatus_mxr,
  input logic tlb_flush,

  input logic if_req,
  input logic [31:0] if_va,
  output logic [31:0] if_pa,
  output logic if_ready,
  output logic if_fault,

  input logic d_req,
  input logic d_is_store,
  input logic [31:0] d_va,
  output logic [31:0] d_pa,
  output logic d_ready,
  output logic d_fault,

  output logic ptw_req,
  output logic [31:0] ptw_addr,
  input logic [31:0] ptw_rdata,

  output logic mmu_stall
);
  logic trans_en;
  assign trans_en = satp[31] && (priv_mode != PRIV_M);

  localparam int TLB_ENTRIES = 32;
  localparam int TLB_IDX_WIDTH = $clog2(TLB_ENTRIES);
  tlb_entry_t tlb [TLB_ENTRIES];
  mmu_state_e state;
  logic walk_is_if;
  logic walk_is_store;
  logic [31:0] walk_va;
  logic [31:0] ptw_addr_q;
  logic [1:0] fault_valid;
  logic if_fault_q;
  logic d_fault_q;
  logic [TLB_IDX_WIDTH-1:0] tlb_replacement_idx;

  always_ff @(posedge clk) begin
    tlb_replacement_idx <= $urandom_range(0, TLB_ENTRIES-1);
  end

  // TLB lookup
  logic if_hit;
  tlb_entry_t if_hit_entry;
  logic d_hit;
  tlb_entry_t d_hit_entry;
  always_comb begin
    if_hit = 1'b0;
    if_hit_entry = '0;
    d_hit = 1'b0;
    d_hit_entry = '0;

    for (int i = 0; i < TLB_ENTRIES; i++) begin
      if (tlb[i].valid) begin
        if (tlb[i].is_superpage ? (tlb[i].vpn[19:10] == if_va[31:22])
                            : (tlb[i].vpn == if_va[31:12])) begin
          if_hit = 1'b1;
          if_hit_entry = tlb[i];
        end

        if (tlb[i].is_superpage ? (tlb[i].vpn[19:10] == d_va[31:22])
                            : (tlb[i].vpn == d_va[31:12])) begin
          d_hit = 1'b1;
          d_hit_entry = tlb[i];
        end
      end
    end
  end

  function automatic check_perms (
    input logic [7:0] flags,
    input priv_e pmode,
    input logic sum,
    input logic mxr,
    input logic is_fetch,
    input logic is_store
  );
    logic v, r, w, x, u, g, a, d;
    v = flags[0];
    r = flags[1];
    w = flags[2];
    x = flags[3];
    u = flags[4];
    a = flags[6];
    d = flags[7];

    if (!v || (!r && w)) return 1'b1; // Invalid
    if (pmode == PRIV_U && !u) return 1'b1; // U-mode, S-page
    if (pmode == PRIV_S && u && is_fetch) return 1'b1; // S-mode exceuting U-mode (bad because hackers)
    if (pmode == PRIV_S && u && !sum) return 1'b1; // S-mode does not have SUM
    if (is_fetch && !x) return 1'b1; // No exec perms
    if (!is_fetch && !is_store && !(r || (x && mxr))) return 1'b1; // Load without read or mxr perms
    if (is_store && !w) return 1'b1; // No store perms
    if (!a) return 1'b1; // a-bit fault (let OS do its thing)
    if (is_store && !d) return 1'b1; // d-bit fault, let linus do his thing
    return 1'b0;
  endfunction

  logic pte_v, pte_r, pte_w, pte_x;
  logic [21:0] pte_ppn;
  assign pte_v = ptw_rdata[0];
  assign pte_r = ptw_rdata[1];
  assign pte_w = ptw_rdata[2];
  assign pte_x = ptw_rdata[3];
  assign pte_ppn = ptw_rdata[31:10];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= MMU_IDLE;
      walk_is_if <= 1'b0;
      walk_is_store <= 1'b0;
      walk_va <= 32'd0;
      ptw_addr_q <= 32'd0;
      if_fault_q <= 1'b0;
      d_fault_q <= 1'b0;
      for (int i = 0; i < TLB_ENTRIES; i++) begin
        tlb[i].valid <= 1'b0;
      end
    end
    else if (tlb_flush) begin
      state <= MMU_IDLE;
      if_fault_q <= 1'b0;
      d_fault_q <= 1'b0;
      for (int i = 0; i < TLB_ENTRIES; i++) begin
        tlb[i].valid <= 1'b0;
      end
    end
    else begin
      unique case (state)
        MMU_IDLE: begin
          if_fault_q <= 1'b0;
          d_fault_q <= 1'b0;
          if (trans_en && !if_fault_q && !d_fault_q) begin
            if (d_req && !d_hit) begin
              walk_is_if <= 1'b0;
              walk_is_store <= d_is_store;
              walk_va <= d_va;
              // satp [19:0] is the page number of the root table
              ptw_addr_q <= {satp[19:0], d_va[31:22], 2'b00};
              state <= MMU_L1;
            end
            else if (if_req && !if_hit) begin
              walk_is_if <= 1'b1;
              walk_is_store <= 1'b0;
              walk_va <= if_va;
              ptw_addr_q <= {satp[19:0], if_va[31:22], 2'b00};
              state <= MMU_L1;
            end
          end
        end
      MMU_L1: begin
        if (!pte_v || (!pte_r && pte_w)) begin
          if (walk_is_if) if_fault_q <= 1'b1;
          else d_fault_q <= 1'b1;
          state <= MMU_IDLE;
        end
        // is megapage
        else if (pte_r || pte_x) begin
          // misaligned :(
          if (pte_ppn[9:0] != 10'd0) begin
            if (walk_is_if) if_fault_q <= 1'b1;
            else d_fault_q <= 1'b1;
          end
          else begin
            tlb[tlb_replacement_idx] <= '{
              valid: 1'b1,
              is_superpage: 1'b1,
              vpn: walk_va[31:12],
              ppn: pte_ppn,
              flags: ptw_rdata[7:0]
            };
          end
          state <= MMU_IDLE;
        end
        else begin
          ptw_addr_q <= {pte_ppn[19:0], walk_va[21:12], 2'd00};
          state <= MMU_L0;
        end
      end
      MMU_L0: begin
        // invalid or not leaf
        if (!pte_v || (!pte_r && pte_w) || (!pte_r && !pte_x)) begin
          if (walk_is_if) if_fault_q <= 1'b1;
          else d_fault_q <= 1'b1;
          state <= MMU_IDLE;
        end
        else begin
          tlb[tlb_replacement_idx] <= '{
            valid: 1'b1,
            is_superpage: 1'b0,
            vpn: walk_va[31:12],
            ppn: pte_ppn,
            flags: ptw_rdata[7:0]
          };
        end
        state <= MMU_IDLE;
      end
      default: state <= MMU_IDLE;
      endcase
    end
  end

  assign ptw_req = (state != MMU_IDLE);
  assign ptw_addr = ptw_addr_q;

  always_comb begin
    if (!trans_en) begin
      if_pa = if_va;
      d_pa = d_va;
      if_ready = 1'b1;
      d_ready = 1'b1;
      if_fault = 1'b0;
      d_fault = 1'b0;
      mmu_stall = 1'b0;
    end
    else begin
      if_pa = if_hit_entry.is_superpage
              ? {if_hit_entry.ppn[19:10], if_va[21:0]}
              : {if_hit_entry.ppn[19:0], if_va[11:0]};
      d_pa = d_hit_entry.is_superpage
              ? {d_hit_entry.ppn[19:10], d_va[21:0]}
              : {d_hit_entry.ppn[19:0], d_va[11:0]};
      // ik this looks confusing but remember that check_perms goes high for
      // no perms
      if_fault = (if_req && if_hit && check_perms(if_hit_entry.flags, priv_mode, mstatus_sum, mstatus_mxr, 1'b1, 1'b0))
                 || if_fault_q;
      d_fault = (d_req && d_hit && check_perms(d_hit_entry.flags, priv_mode, mstatus_sum, mstatus_mxr, 1'b0, d_is_store))
                || d_fault_q;

      if_ready = !if_req || if_hit || if_fault;
      d_ready = !d_req || d_hit || d_fault;
      mmu_stall = (state != MMU_IDLE) || (if_req && !if_ready) || (d_req && !d_ready);
    end
  end
endmodule
