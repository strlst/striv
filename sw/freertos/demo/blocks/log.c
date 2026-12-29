#include "log.h"
#include "util.h"

void put_string(const char *s) {
    while (*s)
        put_char(*s++);
}

void put_number(unsigned n) {
    char s[11];
    int i = sizeof s - 1;
    s[i] = '\0';
    do
        s[--i] = '0' + n % 10;
    while (n /= 10);
    put_string(s + i);
}

void put_hex(unsigned n) {
    for (int shift = 28; shift >= 0; shift -= 4)
        put_char("0123456789abcdef"[(n >> shift) & 15]);
}

void log_fill(log_t *entry, const game_t *g, unsigned events, unsigned piece, uint32_t seed) {
    uint32_t sum = 0;
    for (int r = 0; r < FIELD_H; r++)
        for (int c = 0; c < FIELD_W; c++)
            sum = sum * 31 + g->cell[r][c];
    entry->events = events;
    entry->piece = piece;
    entry->lines = g->lines;
    entry->level = g->level;
    entry->score = g->score;
    entry->field = sum;
    entry->seed = seed;
}

static void item(const char *name, unsigned n) {
    put_string(name);
    put_number(n);
}

void log_print(const log_t *entry) {
    unsigned e = entry->events;
    if (e & EV_START) {
        put_string("start, seed ");
        put_hex(entry->seed);
        put_string("\r\n");
    }
    if (e & EV_PAUSE)
        put_string("pause\r\n");
    if (e & EV_RESUME)
        put_string("resume\r\n");
    if (e & EV_LOCK) {
        put_char("IOTSZJL"[entry->piece]);
        item(" score ", entry->score);
        put_string(" field ");
        put_hex(entry->field);
        put_string(e & EV_LINES ? " full\r\n" : "\r\n");
    }
    if (e & EV_LEVEL) {
        item("level ", entry->level);
        put_string("\r\n");
    }
    if (e & EV_OVER) {
        item("game over, score ", entry->score);
        item(" lines ", entry->lines);
        item(" level ", entry->level);
        put_string("\r\n");
    }
    if (e & LOG_DONE)
        put_string("done\r\n");
}
