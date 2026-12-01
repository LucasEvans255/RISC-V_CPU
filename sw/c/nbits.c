#include <stdint.h>

#define UART_TX_ADDR ((volatile uint32_t *)0x80000000)

static void putchar_mmio(char c) {
  *UART_TX_ADDR = (uint32_t)c;
}

static void puts_mmio(const char *s) {
  while (*s) {
    putchar_mmio(*s++);
  }
}

uint8_t nbits(uint64_t x) {
  uint8_t n = 0;
  while (x != 0) {
    if ((x & 1) == 1) n++;
    x >>= 1;
  }
  return n;
}

void atoi_uint8(uint8_t x, char* c) {
  uint8_t q = 0;
  while (x >= 10) {
    q++;
    x -= 10;
  }
  c[0] = (char)(q + '0');
  c[1] = (char)(x + '0');
  c[2] = '\0';
}

int main() {
  char c[3];
  uint8_t n = nbits(1ULL << 63);
  atoi_uint8(n, c);
  puts_mmio(c);
  return 0;
}
