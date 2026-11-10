#include "util.h"
#include "FreeRTOS.h"

#define UART_STATUS (*((volatile char*)(-8)))
#define UART_DATA (*((volatile char*)(-4)))

#define COUNTER (*((volatile unsigned int*)0xFFFF8000))

#define UNSIGNED_MAX ((unsigned int)0xFFFFFFFF)
#define MTIMELO (*((volatile unsigned int*)0xFFFF8000))
#define MTIMEHI (*((volatile unsigned int*)0xFFFF8004))
#define MTIMECMPLO (*((volatile unsigned int*)0xFFFF8008))
#define MTIMECMPHI (*((volatile unsigned int*)0xFFFF800C))

static __attribute__ ((aligned(16))) StackType_t xISRStack[ configISR_STACK_SIZE_WORDS ] = { 0 };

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

///*
void puthexnumber(unsigned int num) {
	char s[11] = { '0', '0', '0', '0', '0', '0', '0', '0', '0', '0', '\0' };
	s[10] = '\0';
	s[0] = '0';
	s[1] = 'x';
	unsigned int cnt = 10;
	do {
		unsigned int ld = (num % 16);
                s[--cnt] = (ld < 10) ? ('0' + ld) : ('a' + ld - 10);
	} while(num /= 16);
	putstring(&(s[0]));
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
    unsigned int mem;

    for (int i = base; i <= base + length; i += 4) {
        if (i % 8 == 0) putstring("   ");
        if (i % 32 == 0) {
            putstring("\r\n");
            puthexnumber(i);
            putstring(": ");
        }

        mem = *((unsigned int*) i);
        for (int j = 28; j >= 0; j -= 4) {
            unsigned char b = ((mem >> j) & 0xF);
            unsigned char ld = b % 16;
            char hex = (ld < 10) ? ('0' + ld) : ('a' + ld - 10);
            putchar(hex);
            if (j % 16 == 0) putchar(' ');
        }
    }

    putstring("\r\nmemory dump ");
    puthexnumber(base);
    putstring(" - ");
    puthexnumber(base + length);
    putstring("\r\n");

    return 0;
}
//*/

void *memcpy(void *dest, const void *src, unsigned n) {
	while (n-- > 0) {
		*(char*)dest++ = *(char*)src++;
	}
	return dest;
}

void *memset(void *s, int c, unsigned int n) {
    unsigned char *p = s;
    while (n > 0) {
        *p = (unsigned char) c;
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

