/* striv: host replacement for the UART primitives in ../util.c (reference outputs only) */
#include <unistd.h>
int putchar(int c) { char ch = (char)c; write(1, &ch, 1); return c; }
int getchar(void) { return -1; }
