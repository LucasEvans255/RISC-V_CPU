#include <stdint.h>

#define TOHOST_ADDR (*(volatile unsigned int*) 0x80000004UL)

static inline uint32_t rv_mul(uint32_t a, uint32_t b) {
    uint32_t r; __asm__ volatile("mul %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline int32_t rv_mulh(int32_t a, int32_t b) {
    int32_t r; __asm__ volatile("mulh %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline int32_t rv_mulhsu(int32_t a, uint32_t b) {
    int32_t r; __asm__ volatile("mulhsu %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline uint32_t rv_mulhu(uint32_t a, uint32_t b) {
    uint32_t r; __asm__ volatile("mulhu %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline int32_t rv_div(int32_t a, int32_t b) {
    int32_t r; __asm__ volatile("div %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline uint32_t rv_divu(uint32_t a, uint32_t b) {
    uint32_t r; __asm__ volatile("divu %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline int32_t rv_rem(int32_t a, int32_t b) {
    int32_t r; __asm__ volatile("rem %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline uint32_t rv_remu(uint32_t a, uint32_t b) {
    uint32_t r; __asm__ volatile("remu %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}

static void fail(uint32_t code) {
    TOHOST_ADDR = code;
    __asm__ volatile("ebreak");
    for (;;);
}

void test_rv32m(void) {
    /* MUL */
    if (rv_mul(7, 6) != 42) fail(1);
    if (rv_mul((uint32_t)-7, 6) != (uint32_t)-42) fail(2);
    if (rv_mul(0xFFFFFFFFu, 0xFFFFFFFFu) != 1u) fail(3);

    /* MULH (signed x signed) */
    if (rv_mulh(-1, -1) != 0) fail(4);
    if (rv_mulh(-2, 0x40000000) != -1) fail(5);
    if (rv_mulh(0x7FFFFFFF, 0x7FFFFFFF) != 0x3FFFFFFF) fail(6);

    /* MULHSU (signed x unsigned) */
    if (rv_mulhsu(-1, 0xFFFFFFFFu) != -1) fail(7);
    if (rv_mulhsu(-2, 0x80000000u) != -1) fail(8);
    if (rv_mulhsu(2, 0x80000000u) != 1) fail(9);

    /* MULHU (unsigned x unsigned) */
    if (rv_mulhu(0xFFFFFFFFu, 0xFFFFFFFFu) != 0xFFFFFFFEu) fail(10);
    if (rv_mulhu(0x80000000u, 2u) != 1u) fail(11);

    /* DIV / DIVU */
    if (rv_div(20, 6) != 3) fail(12);
    if (rv_div(-20, 6) != -3) fail(13);
    if (rv_div(20, -6) != -3) fail(14);
    if (rv_div(-20, -6) != 3) fail(15);
    if (rv_divu(0xFFFFFFFEu, 2u) != 0x7FFFFFFFu) fail(16);

    /* REM / REMU */
    if (rv_rem(20, 6) != 2) fail(17);
    if (rv_rem(-20, 6) != -2) fail(18);
    if (rv_rem(20, -6) != 2) fail(19);
    if (rv_rem(-20, -6) != -2) fail(20);
    if (rv_remu(0xFFFFFFFFu, 10u) != 5u) fail(21);

    /* Divide-by-zero spec rules */
    if (rv_div(123, 0) != -1) fail(22);
    if (rv_divu(123u, 0u) != 0xFFFFFFFFu) fail(23);
    if (rv_rem(123, 0) != 123) fail(24);
    if (rv_remu(123u, 0u) != 123u) fail(25);

    /* Signed overflow spec rules (INT32_MIN / -1) */
    if (rv_div((int32_t)0x80000000u, -1) != (int32_t)0x80000000u) fail(26);
    if (rv_rem((int32_t)0x80000000u, -1) != 0) fail(27);

    /* Back-to-back hazard check (tests pipeline unstall + forwarding) */
    uint32_t x = rv_mul(6, 7);
    uint32_t y = rv_mul(x, 2);
    if (y != 84) fail(28);

    TOHOST_ADDR = 0; /* PASS */
    __asm__ volatile("ebreak");
}

int main(void) {
  test_rv32m();
  return 0;
}
