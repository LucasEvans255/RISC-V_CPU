.section .text
.global _start

.equ TOHOST_ADDR, 0x80000004

_start:
    # ------------------------------------------------------------
    # 1. Basic S-mode CSR read/write smoke test (in M-mode)
    # ------------------------------------------------------------
    li   t0, 0x12345678
    csrw sscratch, t0
    csrr t1, sscratch
    bne  t0, t1, fail

    li   t0, 0x00001000
    csrw stvec, t0
    csrr t1, stvec
    bne  t0, t1, fail

    # satp write/read (MODE=0 Bare, PPN=0x12345)
    li   t0, 0x00012345
    csrw satp, t0
    csrr t1, satp
    bne  t0, t1, fail

    # ------------------------------------------------------------
    # 2. sstatus view of mstatus (SIE=1, SPIE=5, SPP=8, SUM=18, MXR=19)
    # ------------------------------------------------------------
    li   t0, (1 << 1) | (1 << 5) | (1 << 8) | (1 << 18) | (1 << 19)
    csrw sstatus, t0
    csrr t1, sstatus
    bne  t0, t1, fail

    # Clear sstatus back to 0
    csrw sstatus, zero

    # ------------------------------------------------------------
    # 3. Delegate U-mode (8) and S-mode (9) ecalls to S-mode
    # ------------------------------------------------------------
    li   t0, (1 << 8) | (1 << 9)
    csrw medeleg, t0
    csrr t1, medeleg
    bne  t0, t1, fail

    # Set S-mode trap vector to s_trap_handler
    la   t0, s_trap_handler
    csrw stvec, t0

    # Set M-mode trap vector to fail (should NOT be entered for delegated ecalls)
    la   t0, fail
    csrw mtvec, t0

    # Track which ecall we are expecting in sscratch (1 = S-mode, 2 = U-mode)
    li   t0, 1
    csrw sscratch, t0

    # ------------------------------------------------------------
    # 4. Drop from M-mode -> S-mode using mret (MPP = 01)
    # ------------------------------------------------------------
    li   t0, (3 << 11)
    csrc mstatus, t0          # clear MPP
    li   t0, (1 << 11)
    csrs mstatus, t0          # set MPP = S (01)
    la   t0, s_mode_entry
    csrw mepc, t0
    mret

s_mode_entry:
    # Now executing in S-mode!
    # 5. Trigger S-mode ecall (cause 9) -> should trap to s_trap_handler
    ecall
    # s_trap_handler will bump sepc by +4 and sret back here!

    # 6. Drop from S-mode -> U-mode using sret (SPP = 0)
    li   t0, 2
    csrw sscratch, t0
    li   t0, (1 << 8)
    csrc sstatus, t0          # clear SPP = U (0)
    la   t0, u_mode_entry
    csrw sepc, t0
    sret

u_mode_entry:
    # Now executing in U-mode!
    # 7. Trigger U-mode ecall (cause 8) -> should trap to s_trap_handler
    ecall
    # Should never return here; s_trap_handler jumps to pass on test #2
    j    fail

.align 2
s_trap_handler:
    csrr t0, sscratch
    li   t1, 1
    beq  t0, t1, check_s_ecall
    li   t1, 2
    beq  t0, t1, check_u_ecall
    j    fail

check_s_ecall:
    # Expect scause == 9 (S-mode ecall)
    csrr t2, scause
    li   t3, 9
    bne  t2, t3, fail

    # Expect sstatus.SPP == 1 (came from S-mode)
    csrr t2, sstatus
    andi t2, t2, (1 << 8)
    beqz t2, fail

    # Advance sepc past ecall and sret back to s_mode_entry + 4
    csrr t2, sepc
    addi t2, t2, 4
    csrw sepc, t2
    sret

check_u_ecall:
    # Expect scause == 8 (U-mode ecall)
    csrr t2, scause
    li   t3, 8
    bne  t2, t3, fail

    # Expect sstatus.SPP == 0 (came from U-mode)
    csrr t2, sstatus
    andi t2, t2, (1 << 8)
    bnez t2, fail

    j    pass

pass:
    li   t0, TOHOST_ADDR
    li   t1, 0
    sw   t1, 0(t0)
    ebreak

fail:
    li   t0, TOHOST_ADDR
    li   t1, 1
    sw   t1, 0(t0)
    ebreak
