// The few library functions the game needs: output on the UART, and what the compiler and the kernel call
#ifndef UTIL_H
#define UTIL_H

#include <stddef.h>

void put_char(char c);
void put_string(const char *s);
void put_number(unsigned n);
void put_hex(unsigned n);  // 8 digits

// this copy of the kernel includes util.h instead of string.h
void *memcpy(void *restrict dest, const void *restrict src, size_t n);
void *memset(void *dest, int c, size_t n);

#endif
