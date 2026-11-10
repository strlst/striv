#include "util.h"

#define UNSIGNED_MAX (4294967295)

#define MTIMELO (*((volatile unsigned int*)0xFFFF8000))
#define MTIMEHI (*((volatile unsigned int*)0xFFFF8004))
#define MTIMECMPLO (*((volatile unsigned int*)0xFFFF8008))
#define MTIMECMPHI (*((volatile unsigned int*)0xFFFF800C))

void set_next_time(unsigned int diff)
{
    MTIMECMPHI = MTIMEHI;
    unsigned int t = MTIMELO;
    if (t > UNSIGNED_MAX - diff)
        MTIMECMPHI += 1;
    MTIMECMPLO = t + diff;
}

void print_times()
{
    unsigned int mtimelo = MTIMELO;
    unsigned int mtimehi = MTIMEHI;
    unsigned int mtimecmplo = MTIMECMPLO;
    unsigned int mtimecmphi = MTIMECMPHI;

    unsigned long long timestamp = ((mtimehi * UNSIGNED_MAX) + mtimelo) / ((unsigned int)1e6);

    unsigned int seconds = timestamp % 60;
    unsigned int minutes = (timestamp / 60) % 60;
    unsigned int hours = ((timestamp / 60) / 60) % 60;
    putstring("wall time ");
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

    putstring(" (hh:mm:ss)");
    putstring(" (MTIMELO=");
    putnumber(mtimelo);
    putstring("; MTIMEHI=");
    putnumber(mtimehi);
    putstring("; MTIMECMPLO=");
    putnumber(mtimecmplo);
    putstring("; MTIMECMPHI ");
    putnumber(mtimecmphi);
    putstring(")\r\n");
}

int main(int argc, char* argv[])
{
    unsigned int diff = ((unsigned int)2e6);
    for (;;) {
        print_times();

        // wait approx 2 seconds
        set_next_time(diff);

        // (busy) wait until time has elapsed
        while (MTIMEHI < MTIMECMPHI || MTIMELO < MTIMECMPLO) {}
    }

    return 0;
}
