module mmu import rv32i_pkg::*; (
  input logic clk,
  input logic rst_n,

  input logic [31:0] satp,
  input prive_e priv_mode,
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
  output logic [31:0] ptw_ddr,
  input logic [31:0] ptw_rdata,

  output logic mmu_stall
);
  logic trans_en;
  assign trans_en = satp[31] && (priv_mode != PRIV_M);

  localparam int TLB_ENTRIES = 32;
  tlb_entry_t tlb [TLB_ENTRIES];
  logic walk_is_if;
  logic walk_is_store;
  logic [31:0] walk_va;
  logic [31:0] ptw_addr_q;
  logic [1:0] fault_valid;

  // TLB lookup
  logic if_hit;
  tlb_entry_t if_hit_entry;
  logic d_hit;
  tlb_entry_t d_hit_entry;
  always_comb begin
    if_hit <= 1'b0;
    if_hit_entry <= '0;
    d_hit = 1'b0;
    d_hit_entry <= '0;

    for (i = 1; i < TLB_ENTRIES; i++) begin

    end
  end

endmodule
