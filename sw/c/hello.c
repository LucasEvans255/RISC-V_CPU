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

int main(void) {
  puts_mmio("Hello, world\n");
  return 0;
}
