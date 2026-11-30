#include "util.h"

#define UART_STATUS (*((volatile char*)(-8)))
#define UART_DATA (*((volatile char*)(-4)))

#define COUNTER (*((volatile unsigned int*)0xFFFF8000))

#define UNSIGNED_MAX ((unsigned int)0xFFFFFFFF)
#define MTIMELO (*((volatile unsigned int*)0xFFFF8000))
#define MTIMEHI (*((volatile unsigned int*)0xFFFF8004))
#define MTIMECMPLO (*((volatile unsigned int*)0xFFFF8008))
#define MTIMECMPHI (*((volatile unsigned int*)0xFFFF800C))

int getchar() {
	while ((UART_STATUS & 0x02) == 0) {
		/* wait for UART */
	}
	/* read from UART */
	return UART_DATA;
}

int putchar(int c) {
	while ((UART_STATUS & 0x01) == 0) {
		/* wait for UART */
	}
	/* write to UART */
    UART_DATA = c;
	return c;
}

int putstring(const char *s) {
	while (*s != '\0') {
		putchar(*s++);
	}
	return 0;
}

int puts(const char *s) {
	putstring(s);
	putchar('\r');
	putchar('\n');
	return 0;
}

void putnumber(unsigned int num) {
	char s[12];
	int cnt = 11;
	s[cnt] = '\0';
	do {
		s[--cnt] = '0' + (num % 10);
	} while(num /= 10);
	putstring(&(s[cnt]));
}

void putnumbersigned(int num) {
    if (num < 0) {
        num = -num;
        putchar('-');
    }

    putnumber(num);
}

void putnumberhex(unsigned int num) {
        char hexmap[17] = "0123456789ABCDEF";
	char s[9];
	int cnt = 8;
	s[cnt] = '\0';
	do {
		s[--cnt] = hexmap[num % 16];
	} while(num /= 16);
	putstring(&(s[cnt]));
}

int puttime(unsigned long long ts) {
    unsigned int seconds = ts % 60;
    unsigned int minutes = (ts / 60) % 60;
    unsigned int hours = ((ts / 60) / 60) % 60;
    if (hours < 10)
        putnumber(0);
    putnumber(hours);
    putstring(":");
    if (minutes < 10)
        putnumber(0);
    putnumber(minutes);
    putstring(":");
    if (seconds < 10)
        putnumber(0);
    putnumber(seconds);

    return 0;
}

int putmemdump(unsigned int base, unsigned int length) {
    char hexmap[17] = "0123456789ABCDEF";
    unsigned int mem;

    for (int i = base; i < base + length; i += 4) {
        if (i % 8 == 0) putstring("   ");
        if (i % 32 == 0) putstring("\r\n");

        mem = *((unsigned int*)i);
        putchar(hexmap[((mem >> 28) & 0xF)]);
        putchar(hexmap[((mem >> 24) & 0xF)]);
        putchar(hexmap[((mem >> 20) & 0xF)]);
        putchar(hexmap[((mem >> 16) & 0xF)]);
        putchar(' ');
        putchar(hexmap[((mem >> 12) & 0xF)]);
        putchar(hexmap[((mem >> 8) & 0xF)]);
        putchar(hexmap[((mem >> 4) & 0xF)]);
        putchar(hexmap[(mem & 0xF)]);
        putchar(' ');
    }

    putstring("\r\nmemory dump ");
    putnumber(base);
    putstring(" - ");
    putnumber(base + length - 1);
    putstring("\r\n");

    return 0;
}

void *memcpy(void *dest, const void *src, unsigned n) {
	while (n-- > 0) {
		*(char*)dest++ = *(char*)src++;
	}
	return dest;
}

void *memset(void *s, int c, unsigned int n) {
    int *p = s;
    while (n > 0) {
        *p = c;
        p++;
        n--;
    }
    return s;
}

unsigned strlen(const char *s) {
	unsigned i = 0;
	while (*s++ != '\0') {
		i++;
	}
	return i;
}

int strcmp(const char *s1, const char *s2) {
	for (;;) {
		char a = *s1++;
		char b = *s2++;
		if (a == '\0' && b == '\0') {
			return 0;
		}
		int d = a - b;
		if (d != 0) {
			return d;
		}
	}
}

unsigned int time() {
	return COUNTER;
}

unsigned long long timestamp() {
	unsigned int mtimelo = MTIMELO;
	unsigned int mtimehi = MTIMEHI;
	return ((mtimehi * UNSIGNED_MAX) + mtimelo) / ((unsigned int)1e6);
}

void setnexttime(unsigned int diff) {
    MTIMECMPHI = MTIMEHI;
    unsigned int t = MTIMELO;
    if (t > UNSIGNED_MAX - diff)
        MTIMECMPHI += 1;
    MTIMECMPLO = t + diff;
}

