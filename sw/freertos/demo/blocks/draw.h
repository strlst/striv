// Drawing of the game into the framebuffer (rtl/soc/oled.vhd): 64x96 pixels, one byte each, RRRGGGBB.
#ifndef DRAW_H
#define DRAW_H

#include "game.h"

#define SCREEN_W 64
#define SCREEN_H 96

// What is on the screen, so that only changes are drawn
typedef struct {
    uint8_t cell[FIELD_H][FIELD_W];
    uint8_t screen;      // game mode and pause, SCREEN_NONE: nothing drawn yet
    uint8_t next;
    uint32_t score;
    uint16_t lines, level;
} view_t;

void view_init(view_t *v);

// Bring the framebuffer (word-aligned) up to date. Returns 0 if nothing has changed.
int draw_game(view_t *v, volatile uint8_t *fb, const game_t *g);

#endif
