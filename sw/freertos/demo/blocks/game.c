#include "game.h"

// Timing in frames of 20 ms
#define REPEAT_DELAY 9   // held left/right: first repeat after 180 ms, then every 40 ms
#define REPEAT_RATE  2
#define SOFT_FRAMES  2   // soft drop: one row every 40 ms
#define REST_FRAMES  25  // a piece locks after 0.5 s on the ground;
#define REST_MOVES   15  // so many moves start this time again
#define CLEAR_FRAMES 16  // full lines flash for 0.3 s
#define OVER_FRAMES  50  // no new game for 1 s after the end: the player may still be pressing buttons
#define LINES_PER_LEVEL 10

// frames per row
#define SPEEDS 12
static const uint8_t speed[SPEEDS] = { 40, 34, 28, 23, 19, 15, 12, 9, 7, 5, 4, 3 };

static const uint16_t line_score[5] = { 0, 100, 300, 500, 800 };

// The four rotations, clockwise, in a 4x4 box: bit = row * 4 + column. Order: I O T S Z J L
static const uint16_t shape[PIECES][4] = {
    { 0x00F0, 0x4444, 0x0F00, 0x2222 },
    { 0x0066, 0x0066, 0x0066, 0x0066 },
    { 0x0072, 0x0262, 0x0270, 0x0232 },
    { 0x0036, 0x0462, 0x0360, 0x0231 },
    { 0x0063, 0x0264, 0x0630, 0x0132 },
    { 0x0071, 0x0226, 0x0470, 0x0322 },
    { 0x0074, 0x0622, 0x0170, 0x0223 },
};

int piece_cell(unsigned piece, unsigned rot, int row, int col) {
    return (shape[piece][rot] >> (row * 4 + col)) & 1;
}

// xorshift32, never 0
static uint32_t random_next(game_t *g) {
    uint32_t r = g->rng;
    r ^= r << 13;
    r ^= r >> 17;
    r ^= r << 5;
    g->rng = r;
    return r;
}

static unsigned take_piece(game_t *g) {
    if (g->bag_pos == PIECES) {
        for (unsigned i = 0; i < PIECES; i++)
            g->bag[i] = i;
        for (unsigned i = PIECES - 1; i > 0; i--) {
            unsigned j = ((random_next(g) >> 16) * (i + 1)) >> 16;  // 0 to i
            uint8_t t = g->bag[i];
            g->bag[i] = g->bag[j];
            g->bag[j] = t;
        }
        g->bag_pos = 0;
    }
    return g->bag[g->bag_pos++];
}

// Rows above the field are free, the other borders are not.
static int fits(const game_t *g, unsigned rot, int x, int y) {
    unsigned mask = shape[g->piece][rot];
    for (int r = y; r < y + 4; r++)
        for (int c = x; c < x + 4; c++, mask >>= 1)
            if ((mask & 1) && (c < 0 || c >= FIELD_W || r >= FIELD_H || (r >= 0 && g->cell[r][c])))
                return 0;
    return 1;
}

static void add_score(game_t *g, uint32_t points) {
    g->score += points;
    if (g->score > SCORE_MAX)
        g->score = SCORE_MAX;
}

static unsigned game_over(game_t *g) {
    g->mode = GAME_OVER;
    g->wait = OVER_FRAMES;
    return EV_OVER;
}

static unsigned spawn(game_t *g) {
    g->piece = g->next;
    g->next = take_piece(g);
    g->rot = 0;
    g->x = 3;
    g->y = g->piece == 0 ? -1 : 0;  // the I lies in the second row of its box
    g->fall = 0;
    g->rest = 0;
    g->moves = 0;
    g->soft = 0;
    if (fits(g, 0, g->x, g->y)) {
        g->mode = GAME_PLAY;
        return 0;
    }
    return game_over(g);
}

static unsigned start(game_t *g, uint32_t seed) {
    game_init(g);
    g->rng = seed ? seed : 1;
    g->level = 1;
    g->next = take_piece(g);
    return EV_START | spawn(g);
}

static unsigned lock(game_t *g) {
    unsigned mask = shape[g->piece][g->rot];
    int outside = 0;
    for (int r = g->y; r < g->y + 4; r++)
        for (int c = g->x; c < g->x + 4; c++, mask >>= 1)
            if (mask & 1) {
                if (r < 0)
                    outside = 1;
                else
                    g->cell[r][c] = g->piece + 1;
            }
    if (outside)
        return EV_LOCK | game_over(g);

    g->full = 0;
    for (int r = 0; r < FIELD_H; r++) {
        int c = 0;
        while (c < FIELD_W && g->cell[r][c])
            c++;
        if (c == FIELD_W)
            g->full |= 1u << r;
    }
    if (!g->full)
        return EV_LOCK | spawn(g);
    g->mode = GAME_CLEAR;
    g->wait = CLEAR_FRAMES;
    return EV_LOCK | EV_LINES;
}

// Remove the full rows, count them, bring the next piece.
static unsigned clear_rows(game_t *g) {
    unsigned events = 0, n = 0;
    int to = FIELD_H - 1;
    for (int r = FIELD_H - 1; r >= 0; r--) {
        if (g->full & (1u << r)) {
            n++;
            continue;
        }
        if (to != r)
            for (int c = 0; c < FIELD_W; c++)
                g->cell[to][c] = g->cell[r][c];
        to--;
    }
    for (; to >= 0; to--)
        for (int c = 0; c < FIELD_W; c++)
            g->cell[to][c] = 0;
    g->full = 0;

    add_score(g, line_score[n] * g->level);
    g->lines += n;
    if (g->lines > COUNT_MAX)
        g->lines = COUNT_MAX;
    g->level_lines += n;
    if (g->level_lines >= LINES_PER_LEVEL) {
        g->level_lines -= LINES_PER_LEVEL;
        if (g->level < COUNT_MAX)
            g->level++;
        events |= EV_LEVEL;
    }
    return events | spawn(g);
}

// Move or turn if there is room; a piece on the ground gets new time to rest, REST_MOVES times.
static int try_move(game_t *g, unsigned rot, int x) {
    if (!fits(g, rot, x, g->y))
        return 0;
    g->rot = rot;
    g->x = x;
    if (g->rest && g->moves < REST_MOVES) {
        g->rest = 0;
        g->moves++;
    }
    return 1;
}

static void step_sideways(game_t *g, unsigned dir) {
    try_move(g, g->rot, dir == IN_LEFT ? g->x - 1 : g->x + 1);
}

// The button pressed last counts. If it is released while the other one is held, or if a button is
// already held when the piece appears, the held one counts as pressed.
static void sideways(game_t *g, unsigned pressed, unsigned held) {
    unsigned both = IN_LEFT | IN_RIGHT;
    pressed &= both;
    held &= both;
    if (!pressed && !(held & g->dir))
        pressed = held;
    if (pressed == IN_LEFT || pressed == IN_RIGHT) {
        g->dir = pressed;
        g->repeat = REPEAT_DELAY;
        step_sideways(g, pressed);
    } else if (!pressed && (held & g->dir)) {
        if (--g->repeat == 0) {
            g->repeat = REPEAT_RATE;
            step_sideways(g, g->dir);
        }
    } else {
        g->dir = 0;
    }
}

static unsigned play(game_t *g, unsigned pressed, unsigned held) {
    sideways(g, pressed, held);

    if (pressed & IN_ROTATE) {
        unsigned rot = (g->rot + 1) & 3;
        // against a wall or a block: one cell to the right or to the left
        if (!try_move(g, rot, g->x) && !try_move(g, rot, g->x + 1))
            try_move(g, rot, g->x - 1);
    }

    if (pressed & IN_DROP) {
        while (fits(g, g->rot, g->x, g->y + 1)) {
            g->y++;
            add_score(g, 2);
        }
        return lock(g);
    }

    if (pressed & IN_DOWN)
        g->soft = 1;
    else if (!(held & IN_DOWN))
        g->soft = 0;

    if (!fits(g, g->rot, g->x, g->y + 1)) {
        g->fall = 0;
        if ((pressed & IN_DOWN) || ++g->rest >= REST_FRAMES)
            return lock(g);
        return 0;
    }
    g->rest = 0;

    unsigned level = g->level > SPEEDS ? SPEEDS : g->level;
    unsigned frames = speed[level - 1];
    if (g->soft && frames > SOFT_FRAMES)
        frames = SOFT_FRAMES;
    if (++g->fall >= frames) {
        g->fall = 0;
        g->y++;
        if (g->soft)
            add_score(g, 1);
    }
    return 0;
}

void game_init(game_t *g) {
    uint8_t *p = (uint8_t *)g;
    for (unsigned i = 0; i < sizeof *g; i++)
        p[i] = 0;
    g->mode = GAME_TITLE;
    g->bag_pos = PIECES;
    g->rng = 1;
}

unsigned game_step(game_t *g, unsigned pressed, unsigned held, int paused, uint32_t seed) {
    unsigned running = g->mode == GAME_PLAY || g->mode == GAME_CLEAR;
    unsigned events = 0;

    // the switch has an effect only while a game is running
    paused = paused && running;
    if (paused != g->paused) {
        g->paused = paused;
        events = paused ? EV_PAUSE : EV_RESUME;
    }
    if (paused)
        return events;

    if (g->mode == GAME_OVER && g->wait) {
        g->wait--;
        return events;
    }
    if (!running)
        return (pressed & IN_BUTTONS) ? events | start(g, seed) : events;
    if (g->mode == GAME_CLEAR)
        return --g->wait ? events : events | clear_rows(g);
    return events | play(g, pressed, held);
}
