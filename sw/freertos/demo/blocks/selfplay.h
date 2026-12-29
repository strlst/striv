// Input of the self-playing build (make selfplay): a game with a fixed seed, one character per frame.
//   L R O S D  left, right, rotate, soft drop, hard drop: pressed in this frame
//   l r s      the same button, still held
//   P          moves the pause switch
//   .          nothing
// The game has a soft drop, a pause, full lines and an end. What it must print and show comes from the
// native run (host/selfplay.c).
#ifndef SELFPLAY_H
#define SELFPLAY_H

#include "game.h"

#define SELFPLAY_SEED 2527

static const char selfplay_script[] =
    "DLLLDSsssss.P..PDRRRDllllllllllllllllDDDDDDDDDD";

// The registers of rtl/soc/irqctl.vhd for one character; level keeps the switch (bit 5) between the calls.
static inline void selfplay_input(char c, uint32_t *events, uint32_t *level) {
    static const char pressed[] = "LSORD", held[] = "ls.r.";  // by bit number
    *events = 0;
    *level &= 0x20;
    if (c == 'P')
        *level ^= 0x20;
    for (int bit = 0; bit < 5; bit++) {
        if (c == pressed[bit])
            *events = 1u << bit;
        if (c == pressed[bit] || (c == held[bit] && c != '.'))
            *level |= 1u << bit;
    }
}

#endif
