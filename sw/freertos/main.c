#include "FreeRTOS.h"
#include "task.h"

#include <stddef.h>

#define UART_TX_ADDR (*(volatile unsigned int *) 0x80000000UL)
#define TOHOST_ADDR (*(volatile unsigned int *) 0x80000004UL)

static void uart_puts(const char *s) {
  while (*s) {
    UART_TX_ADDR = (unsigned int)(*s++);
  }
}

static volatile int task_a_count = 0;
static volatile int task_b_count = 0;

static void vTaskA(void *pvParameters) {
  (void)pvParameters;
  for (int i = 1; i <= 3; i++) {
    uart_puts("[Task A] tick\n");
    task_a_count = i;
    vTaskDelay(pdMS_TO_TICKS(1));
  }
  vTaskDelete(NULL);
}

static void vTaskB(void *pvParameters) {
  (void)pvParameters;
  for (int i = 1; i <= 3; i++) {
    uart_puts("[Task B] tick\n");
    task_b_count = i;
    vTaskDelay(pdMS_TO_TICKS(1));
  }

  while (task_a_count != 3 || task_b_count != 3) vTaskDelay(pdMS_TO_TICKS(1));
  if (task_a_count == 3 && task_b_count == 3) {
    uart_puts("Pass\n");
    TOHOST_ADDR = 0;
  } else {
    TOHOST_ADDR = 1;
  }

  __asm volatile ("ebreak");
  vTaskDelete(NULL);
  for (;;);
}

void *memset(void *s, int c, size_t n) {
  unsigned char *p = (unsigned char *)s;
  while (n--) *p++ = (unsigned char)c;
  return s;
}

void *memcpy(void *dest, const void *src, size_t n) {
  unsigned char *d = (unsigned char*)dest;
  const unsigned char *s = (unsigned char*)src;
  while (n--) *d++ = *s++;
  return dest;
}

int main(void) {
  uart_puts("Starting FreeRTOS scheduler\n");
  xTaskCreate(vTaskA, "TaskA", configMINIMAL_STACK_SIZE, NULL, 2, NULL);
  xTaskCreate(vTaskB, "TaskB", configMINIMAL_STACK_SIZE, NULL, 2, NULL);
  vTaskStartScheduler();

  // we r fucked
  TOHOST_ADDR = 0xDEAD;
  __asm volatile("ebreak");
  for (;;);
}
