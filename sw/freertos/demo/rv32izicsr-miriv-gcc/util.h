#ifndef __UTIL_H__
#define __UTIL_H__

int getchar();
int putchar(int c);
int putstring(const char *s);
int puts(const char *s);
void putnumber(unsigned int num);
void putnumbersigned(int num);
///*
void puthexnumber(unsigned int num);
int puttime(unsigned long long ts);
int putmemdump();
//*/
void *memcpy(void *dest, const void *src, unsigned n);
void *memset(void *s, int c, unsigned int n);
unsigned strlen(const char *s);
int strcmp(const char *s1, const char *s2);
unsigned int time();
unsigned long long timestamp();
void setnexttime(unsigned int diff);

#endif

