.section .text
.globl _start

.equ UART_BASE,   0x10000000
.equ UART_THR,    0x0
.equ UART_IER,    0x1
.equ UART_IIR,    0x2
.equ UART_LCR,    0x3
.equ UART_LSR,    0x5
.equ UART_SCR,    0x7
.equ TOHOST_ADDR, 0x00001000

_start:
    li   s0, UART_BASE

    # 1. Check LSR == 0x60 (TX empty)
    lbu  t0, UART_LSR(s0)
    li   t1, 0x60
    li   a0, 1
    bne  t0, t1, fail

    # 2. Check IIR == 0x01 (no IRQ pending)
    lbu  t0, UART_IIR(s0)
    li   t1, 0x01
    li   a0, 2
    bne  t0, t1, fail

    # 3. Check SCR scratchpad read/write
    li   t1, 0xA5
    sb   t1, UART_SCR(s0)
    lbu  t0, UART_SCR(s0)
    li   a0, 3
    bne  t0, t1, fail

    # 4. Check DLAB gating (LCR[7] = 1 should NOT print 'X')
    li   t1, 0x80
    sb   t1, UART_LCR(s0)
    li   t1, 'X'
    sb   t1, UART_THR(s0)    # should be silently ignored
    sb   zero, UART_LCR(s0)  # clear DLAB

    # 5. Print "Hi!\n" via polled THR writes
    li   t1, 'H'
    sb   t1, UART_THR(s0)
    li   t1, 'i'
    sb   t1, UART_THR(s0)
    li   t1, '!'
    sb   t1, UART_THR(s0)
    li   t1, '\n'
    sb   t1, UART_THR(s0)

pass:
    li   t0, TOHOST_ADDR
    sw   zero, 0(t0)
    j    done

fail:
    li   t0, TOHOST_ADDR
    sw   a0, 0(t0)

done:
    ebreak
    j    done
