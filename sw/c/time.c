#include "util.h"

#define STRINGS 5

char *strings[STRINGS] = {
    "hello\r\n",
    "my name is time\r\n",
    "I'm a humble program\r\n",
    "all I do is count\r\n",
    "and count...\r\n",
};

int main(int argc, char* argv[])
{
    unsigned int i = 0;
    unsigned int tick = 0;
    unsigned int power = 8;
    unsigned int t = time();
    unsigned int t_next = t + ((unsigned int)2e6);

    for (;;) {
        // (busy) wait until time has elapsed
        while (t < t_next)
            t = time();

        // wait approx 2 seconds
        t_next = t + ((unsigned int)2e6);

        // communicate with the outer world
        putstring(strings[i]);

        // increment tick
        ++tick;
        // cycle strings
        i = i < (STRINGS - 1) ? (i + 1) : (STRINGS - 1);

        // tick notification
        if (tick % power == 0) {
            putnumbersigned(power);
            putstring(" ticks elapsed!\r\n");
            power *= 2;
        }
    }

    return 0;
}
