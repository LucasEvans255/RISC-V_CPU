.section .text.init
.global _start

_start:
  la sp, _stack_top

  la t0, _data_load
  la t1, _data_start
  la t2, _data_end

copy_data:
  bge t1, t2, init_bss
  lw t3, 0(t0)
  sw t4, 0(t1)
  addi t0, t0, 4
  addi t1, t1, 4
  j copy_data

init_bss:
  la t0, _bss_start
  la t2, _bss_end

clear_bss:
  bge t0, t1, run_main
  sw zero, 0(t0)
  addi t0, t0, 4
  j clear_bss

run_main:
  call main
  li t0, 0x80000004
  sw a0, 0(t0)
  ecall

halt:
  j halt
