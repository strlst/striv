#include "draw.h"

// Layout: field of 40x80 pixels on the left with a line around it, texts and next piece to its right
#define CELL    4
#define FIELD_Y 8
#define PANEL_X 43

#define BLACK  0x00
#define GREY   0x49
#define SILVER 0xB6
#define WHITE  0xFF
#define AMBER  0xF8

#define SCREEN_NONE 0xFF
#define SCREEN_PAUSED 0x80
#define NEXT_NONE 0xFF
#define CELL_FLASH (PIECES + 1)

// by cell value: empty, I O T S Z J L, flash of a full row
static const uint8_t colour[PIECES + 2] = { BLACK, 0x1F, 0xFC, 0xA3, 0x1C, 0xE0, 0x2F, 0xF0, WHITE };

// 3x5 pixels: bit 14 is the top left one, rows from the top
static const uint16_t digits[10] = {
    0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF
};
static const uint16_t letters[26] = {
    0x2BED, 0x6BAE, 0x3923, 0x6B6E, 0x79A7, 0x79A4, 0x396B, 0x5BED, 0x7497, 0x126A, 0x5BAD, 0x4927, 0x5FED,
    0x6B6D, 0x2B6A, 0x6BA4, 0x2B73, 0x6BAD, 0x388E, 0x7492, 0x5B6F, 0x5B6A, 0x5BFD, 0x5AAD, 0x5A92, 0x72A7
};

static void rect(volatile uint8_t *fb, int x, int y, int w, int h, uint8_t c) {
    for (int j = y; j < y + h; j++)
        for (int i = x; i < x + w; i++)
            fb[j * SCREEN_W + i] = c;
}

static void glyph(volatile uint8_t *fb, int x, int y, unsigned bits, uint8_t c) {
    for (int j = 0; j < 5; j++)
        for (int i = 0; i < 3; i++, bits <<= 1)
            fb[(y + j) * SCREEN_W + x + i] = (bits & 0x4000) ? c : BLACK;
}

// capital letters and spaces
static void text(volatile uint8_t *fb, int x, int y, const char *s, uint8_t c) {
    for (; *s; s++, x += 4)
        glyph(fb, x, y, *s == ' ' ? 0 : letters[*s - 'A'], c);
}

// right-aligned in five places, without leading zeros
static void number(volatile uint8_t *fb, int y, unsigned n) {
    int x = PANEL_X + 4 * 4;
    for (int i = 0; i < 5; i++, x -= 4, n /= 10)
        glyph(fb, x, y, n || i == 0 ? digits[n % 10] : 0, WHITE);
}

// a block with a darker right and lower edge
static void block(volatile uint8_t *fb, int x, int y, unsigned value) {
    uint8_t c = colour[value];
    uint8_t edge = value == CELL_FLASH ? c : (c >> 1) & 0x6D;
    rect(fb, x, y, CELL, CELL, edge);
    rect(fb, x, y, CELL - 1, CELL - 1, c);
}

static void next_piece(volatile uint8_t *fb, unsigned piece) {
    for (int r = 0; r < 2; r++)
        for (int c = 0; c < 4; c++)
            block(fb, PANEL_X + 1 + c * CELL, 16 + r * CELL,
                  piece != NEXT_NONE && piece_cell(piece, 0, r, c) ? piece + 1 : 0);
}

// two lines of text in a black box over the field
static void message(volatile uint8_t *fb, int y, const char *a, const char *b, uint8_t c) {
    rect(fb, 6, y - 4, 28, 21, SILVER);
    rect(fb, 7, y - 3, 26, 19, BLACK);
    text(fb, 10, y, a, c);
    text(fb, 10, y + 8, b, WHITE);
}

typedef uint32_t __attribute__((may_alias)) word_t;

static void background(volatile uint8_t *fb) {
    // whole words: four times as fast
    for (int i = 0; i < SCREEN_W * SCREEN_H / 4; i++)
        ((volatile word_t *)fb)[i] = BLACK;
    rect(fb, 0, FIELD_Y - 1, FIELD_W * CELL + 1, 1, GREY);
    rect(fb, 0, FIELD_Y + FIELD_H * CELL, FIELD_W * CELL + 1, 1, GREY);
    rect(fb, FIELD_W * CELL, FIELD_Y, 1, FIELD_H * CELL, GREY);
    text(fb, PANEL_X, 8, "NEXT", SILVER);
    text(fb, PANEL_X, 32, "SCORE", SILVER);
    text(fb, PANEL_X, 50, "LINES", SILVER);
    text(fb, PANEL_X, 68, "LEVEL", SILVER);
}

void view_init(view_t *v) {
    v->screen = SCREEN_NONE;
}

int draw_game(view_t *v, volatile uint8_t *fb, const game_t *g) {
    int changed = 0;
    int empty = g->paused || g->mode == GAME_TITLE;  // no looking at the field during a pause
    uint8_t screen = g->mode | (g->paused ? SCREEN_PAUSED : 0);
    // the flash alone does not need a new background
    int new_screen = screen != v->screen && !(screen == GAME_CLEAR && v->screen == GAME_PLAY)
                     && !(screen == GAME_PLAY && v->screen == GAME_CLEAR);
    v->screen = screen;

    if (new_screen) {
        changed = 1;
        background(fb);
        for (int r = 0; r < FIELD_H; r++)
            for (int c = 0; c < FIELD_W; c++)
                v->cell[r][c] = 0;
        v->lines = v->level = 0xFFFF;
        v->score = ~0u;
    }

    int falling = g->mode == GAME_PLAY || g->mode == GAME_OVER;
    for (int r = 0; r < FIELD_H; r++)
        for (int c = 0; c < FIELD_W; c++) {
            unsigned value = 0;
            if (!empty) {
                value = g->cell[r][c];
                if (g->mode == GAME_CLEAR && (g->full & (1u << r)) && (g->wait & 4))
                    value = CELL_FLASH;
                if (falling && !value && r >= g->y && r < g->y + 4 && c >= g->x && c < g->x + 4
                    && piece_cell(g->piece, g->rot, r - g->y, c - g->x))
                    value = g->piece + 1;
            }
            if (value != v->cell[r][c]) {
                v->cell[r][c] = value;
                block(fb, c * CELL, FIELD_Y + r * CELL, value);
                changed = 1;
            }
        }

    unsigned next = empty ? NEXT_NONE : g->next;
    if (next != v->next || new_screen) {
        v->next = next;
        next_piece(fb, next);
        changed = 1;
    }
    if (g->score != v->score) {
        v->score = g->score;
        number(fb, 39, g->score);
        changed = 1;
    }
    if (g->lines != v->lines) {
        v->lines = g->lines;
        number(fb, 57, g->lines);
        changed = 1;
    }
    if (g->level != v->level) {
        v->level = g->level;
        number(fb, 75, g->level);
        changed = 1;
    }

    if (new_screen) {
        if (g->paused)
            message(fb, 40, "PAUSE", "SW DN", AMBER);
        else if (g->mode == GAME_TITLE)
            message(fb, 40, "STRIV", "PRESS", AMBER);
        else if (g->mode == GAME_OVER)
            message(fb, 40, "GAME", "OVER", AMBER);
    }
    return changed;
}
