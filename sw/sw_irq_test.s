.section .text
.global _start

_start:
  la t0, trap_handler
  csrw mtvec, t0

  # enable interrupts
  li t0, 0x8
  csrs mie, t0
  csrsi mstatus, 0x8

  # msip should initially be 0
  li t1, 0x02000000
  lw t2, 0(t1)
  bnez t2, fail_init

  # trigger sw interrupt
  li s0, 0
  li t2, 1
  sw t2, 0(t1)

  li t4, 100
wait_sw_irq:
  li t0, 1
  beq s0, t0, pass
  addi t4, t4, -1
  bnez t4, wait_sw_irq
  j fail_timeout

pass:
  lw t2, 0(t1)
  bnez t2, fail_clear
  csrci mstatus, 0x8
  li t0, 0x80000000
  li t1, 1
  sw t1, 0(t0)
  ebreak

fail_init:
  li t1, 0xE1
  j write_fail
fail_timeout:
  li t1, 0xE2
  j write_fail
fail_cause:
  li t1, 0xE3
  j write_fail
fail_clear:
  li t1, 0xE4

write_fail:
  li t0, 0x80000000
  sw t1, 0(t0)
  ebreak

.align 2
trap_handler:
  csrr t0, mcause
  li t1, 0x80000003
  bne t0, t1, fail_cause

  li t1, 0x02000000
  sw zero, 0(t1)

  addi s0, s0, 1
  mret
