.section .text
.global _start

.equ SIM_EXIT, 0x80000004

_start:
    # Base address for atomic scratch word in DMEM (0x8000)
    li   a0, 0x8000
    li   t0, 10
    sw   t0, 0(a0)

    # 1. lr.w + sc.w (should SUCCEED: rd = 0, mem = 20)
    lr.w t1, (a0)           # t1 = 10, res_valid = 1
    li   t2, 10
    bne  t1, t2, fail
    li   t3, 20
    sc.w t4, t3, (a0)       # t4 = 0 (success), mem = 20, res_valid = 0
    bne  t4, zero, fail
    lw   t5, 0(a0)
    bne  t5, t3, fail

    # 2. sc.w without preceding lr.w (should FAIL: rd = 1, mem = 20)
    li   t3, 99
    sc.w t4, t3, (a0)       # t4 = 1 (fail), mem still 20
    li   t2, 1
    bne  t4, t2, fail
    lw   t5, 0(a0)
    li   t2, 20
    bne  t5, t2, fail

    # 3. lr.w + intervening sw (same addr) + sc.w (should FAIL: rd = 1, mem = 55)
    lr.w t1, (a0)           # t1 = 20, res_valid = 1
    li   t2, 55
    sw   t2, 0(a0)          # clears res_valid
    li   t3, 77
    sc.w t4, t3, (a0)       # t4 = 1 (fail), mem still 55
    li   t2, 1
    bne  t4, t2, fail
    lw   t5, 0(a0)
    li   t2, 55
    bne  t5, t2, fail

    # 4. amoswap.w (old = 55, new = 100)
    li   t3, 100
    amoswap.w t1, t3, (a0)
    li   t2, 55
    bne  t1, t2, fail
    lw   t5, 0(a0)
    bne  t5, t3, fail

    # 5. amoadd.w (old = 100, + 23 -> 123)
    li   t3, 23
    amoadd.w t1, t3, (a0)
    li   t2, 100
    bne  t1, t2, fail
    lw   t5, 0(a0)
    li   t2, 123
    bne  t5, t2, fail

    # 6. amoxor.w (0x0F ^ 0xFF -> 0xF0)
    li   t0, 0x0F
    sw   t0, 0(a0)
    li   t3, 0xFF
    amoxor.w t1, t3, (a0)
    li   t2, 0x0F
    bne  t1, t2, fail
    lw   t5, 0(a0)
    li   t2, 0xF0
    bne  t5, t2, fail

    # 7. amoand.w (0xF0 & 0x3C -> 0x30)
    li   t3, 0x3C
    amoand.w t1, t3, (a0)
    li   t2, 0xF0
    bne  t1, t2, fail
    lw   t5, 0(a0)
    li   t2, 0x30
    bne  t5, t2, fail

    # 8. amoor.w (0x30 | 0x05 -> 0x35)
    li   t3, 0x05
    amoor.w t1, t3, (a0)
    li   t2, 0x30
    bne  t1, t2, fail
    lw   t5, 0(a0)
    li   t2, 0x35
    bne  t5, t2, fail

    # 9. amomin.w signed (-5 vs 3 -> -5)
    li   t0, -5
    sw   t0, 0(a0)
    li   t3, 3
    amomin.w t1, t3, (a0)
    bne  t1, t0, fail
    lw   t5, 0(a0)
    bne  t5, t0, fail

    # 10. amomax.w signed (-5 vs 3 -> 3)
    li   t3, 3
    amomax.w t1, t3, (a0)
    bne  t1, t0, fail
    lw   t5, 0(a0)
    bne  t5, t3, fail

    # 11. amominu.w unsigned (0xFFFFFFFB vs 3 -> 3)
    li   t0, -5
    sw   t0, 0(a0)
    li   t3, 3
    amominu.w t1, t3, (a0)
    bne  t1, t0, fail
    lw   t5, 0(a0)
    bne  t5, t3, fail

    # 12. amomaxu.w unsigned (3 vs 0xFFFFFFFB -> 0xFFFFFFFB)
    li   t3, -5
    amomaxu.w t1, t3, (a0)
    li   t2, 3
    bne  t1, t2, fail
    lw   t5, 0(a0)
    bne  t5, t3, fail

    # 13. fence & fence.i smoke test
    fence
    fence.i

pass:
    li   t0, SIM_EXIT
    li   t1, 0
    sw   t1, 0(t0)
    ebreak

fail:
    li   t0, SIM_EXIT
    li   t1, 1
    sw   t1, 0(t0)
    ebreak
