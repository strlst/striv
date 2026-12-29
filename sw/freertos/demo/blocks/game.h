// Falling-blocks game: rules and state. Plain C without hardware or OS calls, so it also runs on
// the host (host/test_game.c). The caller owns the state and calls game_step() once per frame.
#ifndef GAME_H
#define GAME_H

#include <stdint.h>

#define FIELD_W 10
#define FIELD_H 20

#define FRAME_MS 20

// Inputs, one bit each. The numbering is that of the input registers in rtl/soc/irqctl.vhd, named
// for the board turned counter-clockwise (display on top).
#define IN_LEFT   0x01  // btnU
#define IN_DOWN   0x02  // btnL
#define IN_ROTATE 0x04  // btnR
#define IN_RIGHT  0x08  // btnD
#define IN_DROP   0x10  // btnC
#define IN_BUTTONS 0x1F

// What happened in a frame (return value of game_step)
#define EV_START  0x01
#define EV_LOCK   0x02  // a piece came to rest
#define EV_LINES  0x04  // full lines, game.full tells which rows
#define EV_LEVEL  0x08
#define EV_OVER   0x10
#define EV_PAUSE  0x20
#define EV_RESUME 0x40

typedef enum { GAME_TITLE, GAME_PLAY, GAME_CLEAR, GAME_OVER } game_mode_t;

#define PIECES 7
#define SCORE_MAX 99999
#define COUNT_MAX 999

typedef struct {
    uint8_t cell[FIELD_H][FIELD_W];  // 0: empty, else piece number + 1
    uint8_t mode;                    // game_mode_t
    uint8_t paused;

    // falling piece: position of its 4x4 box, may be partly outside the field
    uint8_t piece, rot;
    int8_t x, y;

    uint8_t next;
    uint8_t bag[PIECES], bag_pos;    // shuffled set of all pieces
    uint32_t rng;

    uint8_t fall;                    // frames since the last row
    uint8_t rest;                    // frames on the ground
    uint8_t moves;                   // moves that restarted "rest"
    uint8_t soft;                    // soft drop, from a press until the release or the next piece
    uint8_t dir, repeat;             // auto-repeat: IN_LEFT, IN_RIGHT or 0, frames to the next step

    uint32_t full;                   // rows being cleared, bit = row
    uint8_t wait;                    // frames left: clearing effect, or no new game yet after the end

    uint32_t score;
    uint16_t lines, level;
    uint8_t level_lines;             // lines within the level
} game_t;

// Everything from scratch, title screen. The program must not rely on initialised memory.
void game_init(game_t *g);

// One frame. pressed: inputs that went down since the last call, held: inputs that are down now,
// paused: the pause switch, seed: random seed, used in the frame that starts a game.
unsigned game_step(game_t *g, unsigned pressed, unsigned held, int paused, uint32_t seed);

// Is the cell (row, column) of the 4x4 box part of the piece?
int piece_cell(unsigned piece, unsigned rot, int row, int col);

#endif
