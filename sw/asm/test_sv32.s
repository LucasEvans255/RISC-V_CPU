.section .text
.global _start

.equ TOHOST_ADDR, 0x80000004

# Page table locations (4 KiB aligned, well above .text)
.equ L1_PT,        0x00002000
.equ L0_PT,        0x00003000
.equ PHYS_SCRATCH, 0x00004000

# Virtual addresses to test
.equ VA_MAPPED,    0x10000000   # mapped -> PHYS_SCRATCH via L1->L0 (4 KiB)
.equ VA_UNMAPPED,  0x20000000   # unmapped -> must trigger Load Page Fault (13)

# PTE flag bits: D(7) A(6) G(5) U(4) X(3) W(2) R(1) V(0)
.equ PTE_V, (1 << 0)
.equ PTE_R, (1 << 1)
.equ PTE_W, (1 << 2)
.equ PTE_X, (1 << 3)
.equ PTE_A, (1 << 6)
.equ PTE_D, (1 << 7)

_start:
    # ------------------------------------------------------------
    # 1. Zero out L1 and L0 page tables (1024 words each)
    # ------------------------------------------------------------
    li   t0, L1_PT
    li   t1, 2048              # L1 + L0 = 8 KiB = 2048 words
zero_pt:
    sw   zero, 0(t0)
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, zero_pt

    # ------------------------------------------------------------
    # 2. L1[0]: 4 MiB identity superpage for 0x00000000..0x003FFFFF
    #    PPN = 0, flags = V|R|W|X|A|D
    # ------------------------------------------------------------
    li   t0, L1_PT
    li   t1, (PTE_V | PTE_R | PTE_W | PTE_X | PTE_A | PTE_D)
    sw   t1, 0(t0)

    # ------------------------------------------------------------
    # 3. L1[0x40] (VA 0x10000000 >> 22 = 64): pointer to L0_PT
    #    PPN = L0_PT >> 12, flags = V (R=W=X=0)
    # ------------------------------------------------------------
    li   t1, (L0_PT >> 12)
    slli t1, t1, 10
    ori  t1, t1, PTE_V
    sw   t1, (64 * 4)(t0)

    # ------------------------------------------------------------
    # 4. L0[0] (VA 0x10000000[21:12] = 0): 4 KiB leaf -> PHYS_SCRATCH
    #    PPN = PHYS_SCRATCH >> 12, flags = V|R|W|A|D
    # ------------------------------------------------------------
    li   t0, L0_PT
    li   t1, (PHYS_SCRATCH >> 12)
    slli t1, t1, 10
    ori  t1, t1, (PTE_V | PTE_R | PTE_W | PTE_A | PTE_D)
    sw   t1, 0(t0)

    # ------------------------------------------------------------
    # 5. Delegate page faults (12, 13, 15) to S-mode
    # ------------------------------------------------------------
    li   t0, (1 << 12) | (1 << 13) | (1 << 15)
    csrw medeleg, t0

    la   t0, s_trap_handler
    csrw stvec, t0
    la   t0, fail_mtvec
    csrw mtvec, t0

    # ------------------------------------------------------------
    # 6. Enable Sv32: satp = (1 << 31) | (L1_PT >> 12)
    # ------------------------------------------------------------
    li   t0, (L1_PT >> 12)
    li   t1, 0x80000000
    or   t0, t0, t1
    csrw satp, t0
    sfence.vma

    # ------------------------------------------------------------
    # 7. Drop M-mode -> S-mode via mret (translation turns ON here)
    # ------------------------------------------------------------
    li   t0, (3 << 11)
    csrc mstatus, t0
    li   t0, (1 << 11)
    csrs mstatus, t0           # MPP = S (01)
    la   t0, s_mode_entry
    csrw mepc, t0
    mret

s_mode_entry:
    # A. Write through 4 KiB mapped VA_MAPPED, verify via identity PA
    li   t0, VA_MAPPED
    li   t1, 0xCAFEBABE
    sw   t1, 0(t0)

    li   t2, PHYS_SCRATCH
    lw   t3, 0(t2)
    bne  t1, t3, fail_va_pa

    # B. Read back through VA_MAPPED (TLB hit path)
    lw   t4, 0(t0)
    bne  t1, t4, fail_tlb_hit

    # C. Trigger Load Page Fault (cause 13) on VA_UNMAPPED
    li   t0, VA_UNMAPPED
    lw   t1, 0(t0)             # must trap to s_trap_handler
    j    fail_no_trap

.align 2
s_trap_handler:
    # Expect scause == 13 (Load Page Fault)
    csrr t0, scause
    li   t1, 13
    bne  t0, t1, fail_scause

    # Expect stval == VA_UNMAPPED (0x20000000)
    csrr t0, stval
    li   t1, VA_UNMAPPED
    bne  t0, t1, fail_stval

    # Turn off translation so we can hit TOHOST_ADDR directly
    csrw satp, zero
    sfence.vma
    j    pass

pass:
    li   t0, TOHOST_ADDR
    li   t1, 0
    sw   t1, 0(t0)
    ebreak

fail_va_pa:
    li   t1, 2
    j    write_fail

fail_tlb_hit:
    li   t1, 3
    j    write_fail

fail_scause:
    li   t1, 4
    j    write_fail

fail_stval:
    li   t1, 5
    j    write_fail

fail_no_trap:
    li   t1, 6
    j    write_fail

fail_mtvec:
    li   t1, 7
    j    write_fail

write_fail:
    csrw satp, zero
    sfence.vma
    li   t0, TOHOST_ADDR
    sw   t1, 0(t0)
    ebreak
