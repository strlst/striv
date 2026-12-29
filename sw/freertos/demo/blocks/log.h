// Protocol of the game on the UART. Shared with the host test, so that both print the same text.
#ifndef LOG_H
#define LOG_H

#include "game.h"

#define LOG_DONE 0x80  // end of the self-playing build, in addition to the EV_ bits
#define LOG_BANNER "blocks: falling-blocks game on FreeRTOS\r\n"

typedef struct {
    uint8_t events;     // EV_ bits, LOG_DONE
    uint8_t piece;      // the one that came to rest
    uint16_t lines, level;
    uint32_t score;
    uint32_t field;     // checksum
    uint32_t seed;
} log_t;

// After a frame with events; piece: the falling piece before that frame
void log_fill(log_t *entry, const game_t *g, unsigned events, unsigned piece, uint32_t seed);
void log_print(const log_t *entry);

#endif
