.section .text
.global _start

_start:
  la t0, trap_handler
  csrw mtvec, t0
  csrr t1, mtvec
  bne t0, t1, fail_csr # read after write fails

  li s0, 0
  ecall # mcause = 11
  li t0, 1
  bne s0, t0, fail_ecall # verify trap handler ran once

  li t0, 0x0200BFF8
  li t1, 0x02004000
  lw t2, 0(t0)
  addi t2, t2, 150
  sw zero, 4(t1)
  sw t2, 0(t1)
  li t3, 0x80
  csrs mie, t3
  csrsi mstatus, 0x8

  li t4, 500
wait_irq:
  li t0, 3
  bge s0, t0, pass
  addi t4, t4, -1
  bnez t4, wait_irq
  j fail_timer
pass:
  csrci mstatus, 0x8
  li t0, 0x80000000
  li t1, 1
  sw t1, 0(t0)
  ebreak

fail_csr:
  li t1, 0xE1
  j write_fail
fail_ecall:
  li t1, 0xE2
  j write_fail
fail_timer:
  li t1, 0xE3
  j write_fail
fail_cause:
  li t1, 0xE4

write_fail:
  li t0, 0x80000000
  sw t1, 0(t0)
  ebreak

.align 2
trap_handler:
  csrr t0, mcause
  bltz t0, handle_irq

handle_ecall:
  li t1, 11
  bne t0, t1, fail_cause
  addi s0, s0, 1
  csrr t2, mepc
  addi t2, t2, 4
  csrw mepc, t2
  mret

handle_irq:
  li t1, 0x80000007
  bne t0, t1, fail_cause
  addi s0, s0, 1

  li t1, 0x0200BFF8
  li t2, 0x02004000
  lw t3, 0(t1)
  addi t3, t3, 150
  sw t3, 0(t2)
  mret
