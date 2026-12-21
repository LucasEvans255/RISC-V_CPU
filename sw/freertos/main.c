#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"
#include "semphr.h"

#include <stddef.h>
#include <stdint.h>

#define UART_TX_ADDR (*(volatile uint32_t *) 0x80000000UL)
#define TOHOST_ADDR  (*(volatile uint32_t *) 0x80000004UL)

static void uart_puts(const char *s) {
  while (*s) {
    UART_TX_ADDR = (uint32_t)(*s++);
  }
}

static void fail(uint32_t code, const char *msg) {
  uart_puts("FAIL: ");
  uart_puts(msg);
  uart_puts("\n");
  TOHOST_ADDR = code;
  __asm volatile ("ebreak");
  for (;;);
}

/* ---------- Test helpers ---------- */
static QueueHandle_t xQueue = NULL;
static SemaphoreHandle_t xMutex = NULL;

static volatile uint32_t shared_counter = 0;
static volatile int producer_done = 0;
static volatile int consumer_done = 0;
static volatile int mem_done = 0;

/* 1. Producer: sends sequence 0..15 over queue + increments shared counter under mutex */
static void vProducerTask(void *pvParameters) {
  (void)pvParameters;
  for (uint32_t i = 0; i < 16; i++) {
    uint32_t val = 0xA5000000UL | i;
    if (xQueueSend(xQueue, &val, 10) != pdPASS) {
      fail(1, "queue send timeout");
    }

    if (xSemaphoreTake(xMutex, 10) != pdPASS) {
      fail(2, "producer mutex timeout");
    }
    shared_counter++;
    xSemaphoreGive(xMutex);

    vTaskDelay(1);
  }
  producer_done = 1;
  vTaskDelete(NULL);
}

/* 2. Consumer (higher priority): preempts producer as soon as queue item arrives */
static void vConsumerTask(void *pvParameters) {
  (void)pvParameters;
  for (uint32_t i = 0; i < 16; i++) {
    uint32_t rx = 0;
    if (xQueueReceive(xQueue, &rx, 10) != pdPASS) {
      fail(3, "queue recv timeout");
    }
    if (rx != (0xA5000000UL | i)) {
      fail(4, "queue data mismatch");
    }

    if (xSemaphoreTake(xMutex, 10) != pdPASS) {
      fail(5, "consumer mutex timeout");
    }
    shared_counter++;
    xSemaphoreGive(xMutex);
  }
  consumer_done = 1;
  vTaskDelete(NULL);
}

/* 3. Memory + Heap torture: exercises SB/SH/LB/LBU/LH/LHU and heap_4 malloc/free */
static void vMemStressTask(void *pvParameters) {
  (void)pvParameters;

  for (int iter = 0; iter < 4; iter++) {
    uint8_t *buf = (uint8_t *)pvPortMalloc(64);
    if (!buf) {
      fail(6, "malloc failed");
    }

    /* Byte writes (SB) and signed/unsigned reads (LB/LBU) */
    for (int i = 0; i < 64; i++) {
      buf[i] = (uint8_t)(0x80 + i + iter);
    }
    for (int i = 0; i < 64; i++) {
      uint8_t expected_u = (uint8_t)(0x80 + i + iter);
      int8_t  expected_s = (int8_t)expected_u;
      if (buf[i] != expected_u) {
        fail(7, "LBU/SB mismatch");
      }
      if ((int8_t)buf[i] != expected_s) {
        fail(8, "LB sign-ext mismatch");
      }
    }

    /* Halfword writes (SH) and signed/unsigned reads (LH/LHU) */
    uint16_t *hbuf = (uint16_t *)buf;
    for (int i = 0; i < 32; i++) {
      hbuf[i] = (uint16_t)(0x8000 + (i << 8) + iter);
    }
    for (int i = 0; i < 32; i++) {
      uint16_t expected_u = (uint16_t)(0x8000 + (i << 8) + iter);
      int16_t  expected_s = (int16_t)expected_u;
      if (hbuf[i] != expected_u) {
        fail(9, "LHU/SH mismatch");
      }
      if ((int16_t)hbuf[i] != expected_s) {
        fail(10, "LH sign-ext mismatch");
      }
    }

    vPortFree(buf);
    vTaskDelay(1);
  }

  mem_done = 1;
  vTaskDelete(NULL);
}

/* 4. Supervisor: waits for all tasks to finish and verifies final invariants */
static void vSupervisorTask(void *pvParameters) {
  (void)pvParameters;
  while (!producer_done || !consumer_done || !mem_done) {
    vTaskDelay(1);
  }

  if (shared_counter != 32) {
    fail(11, "mutex counter race");
  }

  uart_puts("Pass\n");
  TOHOST_ADDR = 0;
  __asm volatile ("ebreak");
  for (;;);
}

void *memset(void *s, int c, size_t n) {
  unsigned char *p = (unsigned char *)s;
  while (n--) *p++ = (unsigned char)c;
  return s;
}

void *memcpy(void *dest, const void *src, size_t n) {
  unsigned char *d = (unsigned char *)dest;
  const unsigned char *s = (unsigned char *)src;
  while (n--) *d++ = *s++;
  return dest;
}

int main(void) {
  uart_puts("Starting FreeRTOS torture test\n");

  xQueue = xQueueCreate(4, sizeof(uint32_t));
  xMutex = xSemaphoreCreateMutex();
  if (!xQueue || !xMutex) {
    fail(99, "alloc queue/mutex failed");
  }

  xTaskCreate(vProducerTask,   "Prod", configMINIMAL_STACK_SIZE, NULL, 2, NULL);
  xTaskCreate(vConsumerTask,   "Cons", configMINIMAL_STACK_SIZE, NULL, 3, NULL);
  xTaskCreate(vMemStressTask,  "Mem",  configMINIMAL_STACK_SIZE, NULL, 2, NULL);
  xTaskCreate(vSupervisorTask, "Sup",  configMINIMAL_STACK_SIZE, NULL, 1, NULL);

  vTaskStartScheduler();

  fail(0xDEAD, "scheduler returned");
}
