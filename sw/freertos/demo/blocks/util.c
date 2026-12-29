#include "util.h"

#define UART_STATUS (*(volatile char *)0xFFFFFFF8)
#define UART_DATA   (*(volatile char *)0xFFFFFFFC)

void put_char(char c) {
    while (!(UART_STATUS & 1)) {}
    UART_DATA = c;
}

void *memcpy(void *restrict dest, const void *restrict src, size_t n) {
    char *d = dest;
    const char *s = src;
    while (n--)
        *d++ = *s++;
    return dest;
}

void *memset(void *dest, int c, size_t n) {
    char *d = dest;
    while (n--)
        *d++ = c;
    return dest;
}
