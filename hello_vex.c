#include <stdint.h>

#define REG_LED       (*(volatile uint32_t *)0x02000000)
#define REG_UART_DIV  (*(volatile uint32_t *)0x02000004)
#define REG_UART_DATA (*(volatile uint32_t *)0x02000008)

static void uart_putc(char c) {
    while (REG_UART_DATA & 0x100) {}
    REG_UART_DATA = c;
}

static void uart_puts(const char *s) {
    while (*s) uart_putc(*s++);
}

int main(void) {
    /* Set LED immediately so we know CPU started */
    REG_LED = 0xAA;   /* 1010 1010 pattern */

    REG_UART_DIV = 217;
    uart_puts("Hello VexRiscv!\r\n");

    uint32_t n = 0;
    while (1) {
        REG_LED = n & 0xFF;
        for (volatile int i = 0; i < 500000; i++) {}
        n++;
    }
    return 0;
}
