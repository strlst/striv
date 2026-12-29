// Host test of the game logic and the drawing (make host-test). With an argument it also writes
// pictures of the screens to <argument><name>.ppm.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../draw.h"

static int failures;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; \
    printf("FAIL %s:%d: ", __func__, __LINE__); printf(__VA_ARGS__); printf("\n"); \
    if (failures > 20) exit(1); } } while (0)

enum { I, O, T, S, Z, J, L };

static game_t g;

static unsigned step(unsigned pressed, unsigned held) { return game_step(&g, pressed, held, 0, 1234); }
static unsigned idle(int n) {
    unsigned e = 0;
    while (n--) e |= step(0, 0);
    return e;
}

static void new_game(uint32_t seed) {
    memset(&g, 0xA5, sizeof g);  // memory is not clean after a reset
    game_init(&g);
    CHECK(g.mode == GAME_TITLE, "title after init");
    unsigned e = game_step(&g, IN_DROP, IN_DROP, 0, seed);
    CHECK(e == EV_START, "start events %x", e);
    CHECK(g.mode == GAME_PLAY && g.level == 1 && !g.score && !g.lines, "state after start");
}

// put a certain piece at the top of the present field
static void place(int piece) {
    g.piece = piece; g.rot = 0; g.x = 3; g.y = piece == I ? -1 : 0;
    g.fall = g.rest = g.moves = g.soft = g.dir = 0;
}

static int cells(void) {
    int n = 0;
    for (int r = 0; r < FIELD_H; r++)
        for (int c = 0; c < FIELD_W; c++) n += g.cell[r][c] != 0;
    return n;
}

static void test_shapes(void) {
    static const int size[PIECES] = { 4, 2, 3, 3, 3, 3, 3 };
    for (int p = 0; p < PIECES; p++)
        for (int rot = 0; rot < 4; rot++) {
            int n = 0;
            for (int r = 0; r < 4; r++)
                for (int c = 0; c < 4; c++) {
                    int on = piece_cell(p, rot, r, c);
                    n += on;
                    if (p != O && on)  // clockwise: (r, c) -> (c, size - 1 - r)
                        CHECK(piece_cell(p, (rot + 1) & 3, c, size[p] - 1 - r), "piece %d rotation %d", p, rot);
                }
            CHECK(n == 4, "piece %d rotation %d has %d cells", p, rot, n);
        }
}

static void test_bag(void) {
    for (uint32_t seed = 0; seed < 200; seed++) {
        new_game(seed);
        int seq[21];
        for (int i = 0; i < 21; i++) {
            seq[i] = g.piece;
            CHECK(g.next < PIECES, "next piece %d", g.next);
            memset(g.cell, 0, sizeof g.cell);
            int next = g.next;
            step(IN_DROP, 0);
            CHECK(g.piece == next, "the next piece comes next");
        }
        for (int b = 0; b < 21; b += 7) {
            int mask = 0;
            for (int i = 0; i < 7; i++) mask |= 1 << seq[b + i];
            CHECK(mask == 0x7F, "seed %u set %d is not complete", seed, b / 7);
        }
    }
    // every piece can come first, in fair shares
    int first[PIECES] = { 0 };
    for (uint32_t seed = 1; seed <= 7000; seed++) { new_game(seed * 2654435761u); first[g.piece]++; }
    for (int p = 0; p < PIECES; p++) CHECK(first[p] > 850 && first[p] < 1150, "piece %d first %d times", p, first[p]);
}

static void test_moves(void) {
    new_game(1);
    place(T);
    step(IN_LEFT, IN_LEFT);
    CHECK(g.x == 2, "one step left at once");
    int n = 0;
    while (g.x == 2) { step(0, IN_LEFT); n++; }
    CHECK(n == 9, "first repeat after %d frames", n);
    n = 0;
    while (g.x == 1) { step(0, IN_LEFT); n++; }
    CHECK(n == 2, "next repeat after %d frames", n);
    for (int i = 0; i < 20; i++) step(0, IN_LEFT);
    CHECK(g.x == 0, "left wall: x %d", g.x);
    step(0, 0);
    int x = g.x;
    step(IN_LEFT | IN_RIGHT, IN_LEFT | IN_RIGHT);
    CHECK(g.x == x, "both at once do nothing");
    step(IN_RIGHT, 0);  // pressed and released within one frame
    CHECK(g.x == x + 1, "a short press counts");

    // rolling from one button to the other: the later one counts, and keeps repeating alone
    place(T);
    step(IN_LEFT, IN_LEFT);
    step(IN_RIGHT, IN_LEFT | IN_RIGHT);
    CHECK(g.x == 3, "the later button moves");
    for (int i = 0; i < 9; i++) step(0, i < 4 ? IN_LEFT | IN_RIGHT : IN_RIGHT);
    CHECK(g.x == 4, "and repeats: x %d", g.x);
    // going back to a button that is still held
    step(IN_LEFT, IN_LEFT | IN_RIGHT);
    step(0, IN_RIGHT);
    CHECK(g.x == 4, "the button still held moves again: x %d", g.x);
    step(0, 0);

    // nudge away from the walls: T pointing right at the left wall, turned to need three columns
    place(T);
    step(IN_ROTATE, 0);
    CHECK(g.rot == 1, "turned");
    for (int i = 0; i < 6; i++) step(IN_LEFT, 0);
    CHECK(g.x == -1, "at the left wall, x %d", g.x);
    step(IN_ROTATE, 0);
    CHECK(g.rot == 2 && g.x == 0, "nudged to the right: rot %d x %d", g.rot, g.x);
    place(T);
    for (int i = 0; i < 3; i++) step(IN_ROTATE, 0);
    for (int i = 0; i < 9; i++) step(IN_RIGHT, 0);
    CHECK(g.x == 8, "at the right wall, x %d", g.x);
    step(IN_ROTATE, 0);
    CHECK(g.rot == 0 && g.x == 7, "nudged to the left: rot %d x %d", g.rot, g.x);
    // no room even with a nudge: no turn. The I stands in the leftmost column
    place(I);
    step(IN_ROTATE, 0);
    for (int i = 0; i < 9; i++) step(IN_LEFT, 0);
    CHECK(g.x == -2, "upright I at the wall, x %d", g.x);
    step(IN_ROTATE, 0);
    CHECK(g.rot == 1 && g.x == -2, "I does not turn there");
}

static void test_fall(void) {
    new_game(1);
    place(O);
    int n = 0;
    while (g.y == 0) { step(0, 0); n++; }
    CHECK(n == 40, "level 1: %d frames per row", n);
    step(IN_DOWN, IN_DOWN);
    int y = g.y;
    for (int i = 0; i < 10; i++) step(0, IN_DOWN);
    CHECK(g.y == y + 5 && g.score >= 5, "soft drop: %d rows, score %u", g.y - y, g.score);

    // rest: half a second on the ground, restarted by moves, but not for ever
    place(O);
    g.y = 18;
    n = 0;
    while (!(step(0, 0) & EV_LOCK)) n++;
    CHECK(n == 24, "locked after %d frames", n + 1);
    place(O);
    g.y = 16;
    n = 0;
    while (!(step(n % 10 == 0 ? (n % 20 ? IN_LEFT : IN_RIGHT) : 0, 0) & EV_LOCK) && n < 5000) n++;
    CHECK(n > 100 && n < 300, "moving on the ground ends after %d frames", n);
    // a fresh press of "down" locks at once, holding it does not, and it does not carry over to the next piece
    memset(g.cell, 0, sizeof g.cell);
    place(O);
    g.y = 17;
    step(IN_DOWN, IN_DOWN);
    unsigned e = 0;
    for (int i = 0; i < 10; i++) e |= step(0, IN_DOWN);
    CHECK(!(e & EV_LOCK) && g.y == 18, "holding does not lock");
    CHECK(step(IN_DOWN, IN_DOWN) & EV_LOCK, "pressing locks");
    y = g.y;
    for (int i = 0; i < 10; i++) step(0, IN_DOWN);
    CHECK(g.y == y, "soft drop carried over");
}

static void test_lines(void) {
    static const unsigned points[5] = { 0, 100, 300, 500, 800 };
    for (int n = 1; n <= 4; n++) {
        new_game(5);
        // n rows with a gap in column 0, a mark above them
        for (int r = 20 - n; r < 20; r++)
            for (int c = 1; c < FIELD_W; c++) g.cell[r][c] = 1 + r % 7;
        g.cell[19 - n][9] = 3;
        g.level = 3; g.level_lines = 8;
        place(I);
        step(IN_ROTATE, 0);
        for (int i = 0; i < 9; i++) step(IN_LEFT, 0);
        unsigned e = step(IN_DROP, 0);
        CHECK(e == (EV_LOCK | EV_LINES) && g.mode == GAME_CLEAR, "%d lines: events %x", n, e);
        CHECK(__builtin_popcount(g.full) == n, "%d lines: full %x", n, g.full);
        unsigned before = g.score;
        int frames = 0;
        do { e = step(0, 0); frames++; } while (g.mode == GAME_CLEAR);
        CHECK(frames == 16, "cleared after %d frames", frames);
        CHECK(g.score == before + points[n] * 3, "%d lines: %u points", n, g.score - before);
        CHECK(g.lines == n && cells() == 1 + 4 - n, "%d lines: count %d, %d cells left", n, g.lines, cells());
        CHECK(g.cell[19][9] == 3, "%d lines: rows above moved down", n);
        CHECK(!(e & EV_LEVEL) == (n < 2) && g.level == (n < 2 ? 3 : 4) && g.level_lines == (n < 2 ? 9 : n - 2), "%d lines: level", n);
    }
    // two full rows with one between them that stays
    new_game(5);
    for (int r = 17; r < 20; r++)
        for (int c = 1; c < FIELD_W; c++) g.cell[r][c] = r == 18 && c == 5 ? 0 : 2;
    place(I);
    step(IN_ROTATE, 0);
    for (int i = 0; i < 9; i++) step(IN_LEFT, 0);
    step(IN_DROP, 0);
    CHECK(g.full == ((1u << 17) | (1u << 19)), "full rows %x", g.full);
    idle(16);
    CHECK(g.lines == 2 && !g.cell[19][5] && g.cell[19][4] && g.cell[18][0] && !g.cell[18][1], "the row between them stays");
}

// a button pressed while full lines flash moves the next piece, if it is still held then
static void test_held_over_clear(void) {
    new_game(5);
    for (int c = 0; c < FIELD_W; c++) g.cell[19][c] = 1;
    step(IN_DROP, 0);
    CHECK(g.mode == GAME_CLEAR, "clearing");
    step(IN_LEFT, IN_LEFT);
    while (g.mode == GAME_CLEAR) step(0, IN_LEFT);
    for (int i = 0; i < 10; i++) step(0, IN_LEFT);
    CHECK(g.x == 1, "one step and one repeat: x %d", g.x);
}

static void test_limits(void) {
    new_game(5);
    g.score = SCORE_MAX - 3; g.lines = COUNT_MAX; g.level = COUNT_MAX; g.level_lines = 9;
    for (int c = 1; c < FIELD_W; c++) g.cell[19][c] = 1;
    place(I);
    step(IN_ROTATE, 0);
    for (int i = 0; i < 9; i++) step(IN_LEFT, 0);
    step(IN_DROP, 0);
    idle(16);
    CHECK(g.score == SCORE_MAX && g.lines == COUNT_MAX && g.level == COUNT_MAX, "limits: %u %u %u", g.score, g.lines, g.level);
}

static void test_over_and_pause(void) {
    new_game(9);
    int n = 0;
    unsigned e;
    while (!((e = step(IN_DROP, 0)) & EV_OVER)) n++;
    CHECK(g.mode == GAME_OVER && n >= 8 && n < 25, "over after %d drops", n);
    n = 1;
    while (!((e = step(IN_BUTTONS, IN_BUTTONS)) & EV_START) && n < 1000) n++;
    CHECK(n == 51, "a new game can start after %d frames", n);
    while (!(step(IN_DROP, 0) & EV_OVER)) {}
    idle(50);
    game_t old = g;
    CHECK(idle(100) == 0 && !memcmp(&old, &g, sizeof g), "nothing moves after the end");
    CHECK(game_step(&g, 0, 0, 1, 0) == 0 && !g.paused, "no pause after the end");
    CHECK(step(0x3F20, 0) == 0, "only buttons start a game");
    CHECK(step(IN_LEFT, 0) == EV_START && cells() == 0 && g.score == 0, "restart");

    idle(10);
    e = game_step(&g, IN_LEFT, IN_LEFT, 1, 0);
    CHECK(e == EV_PAUSE, "pause: events %x", e);
    old = g;
    for (int i = 0; i < 200; i++) e = game_step(&g, i % 2 ? IN_BUTTONS : 0, IN_BUTTONS, 1, 0);
    CHECK(e == 0 && !memcmp(&old, &g, sizeof g), "nothing moves during a pause");
    CHECK(step(0, 0) == EV_RESUME && g.fall == old.fall + 1, "goes on where it was");

    new_game(9);
    CHECK(game_step(&g, 0, 0, 1, 0) == EV_PAUSE, "pause in the first frame");
    game_init(&g);
    CHECK(game_step(&g, 0, 0, 1, 0) == 0 && g.mode == GAME_TITLE, "no pause on the title");
    CHECK(game_step(&g, IN_DROP, 0, 1, 3) == EV_START, "start with the switch up");
    CHECK(game_step(&g, 0, 0, 1, 3) == EV_PAUSE, "and pause right after");
}

// ---- drawing ----
static _Alignas(4) uint8_t fb_area[SCREEN_W * SCREEN_H + 128];  // with guard bytes
static uint8_t *const fb = fb_area + 64;

static void guards(void) {
    for (int i = 0; i < 64; i++)
        CHECK(fb_area[i] == 0x5A && fb_area[sizeof fb_area - 1 - i] == 0x5A, "drawn outside the framebuffer");
}

static void full_draw(const game_t *state, uint8_t *out) {
    view_t v;
    memset(&v, 0xA5, sizeof v);
    view_init(&v);
    memset(out, 0x77, SCREEN_W * SCREEN_H);
    draw_game(&v, out, state);
}

static const char *pictures;
static void picture(const char *name) {
    if (!pictures) return;
    static _Alignas(4) uint8_t img[SCREEN_W * SCREEN_H];
    char path[500];
    snprintf(path, sizeof path, "%s%s.ppm", pictures, name);
    FILE *f = fopen(path, "w");
    if (!f) { perror(path); exit(1); }
    full_draw(&g, img);
    fprintf(f, "P3 %d %d 255\n", SCREEN_W, SCREEN_H);
    for (int i = 0; i < SCREEN_W * SCREEN_H; i++)
        fprintf(f, "%d %d %d\n", (img[i] >> 5) * 255 / 7, ((img[i] >> 2) & 7) * 255 / 7, (img[i] & 3) * 255 / 3);
    fclose(f);
}

// A simple player that goes for full lines: tries every place for the piece and takes the lowest one
// with the fewest holes below it. Returns the button for this frame.
static int covers(int rot, int x, int y) {
    for (int r = 0; r < 4; r++)
        for (int c = 0; c < 4; c++)
            if (piece_cell(g.piece, rot, r, c)
                && (x + c < 0 || x + c >= FIELD_W || y + r >= FIELD_H || (y + r >= 0 && g.cell[y + r][x + c])))
                return 1;
    return 0;
}

static unsigned player(void) {
    if (g.mode != GAME_PLAY) return IN_DROP;
    int best = 1 << 30, best_rot = 0, best_x = g.x;
    for (int rot = 0; rot < 4; rot++)
        for (int x = -2; x < FIELD_W; x++) {
            int y = g.y, cost = 0;
            if (covers(rot, x, y)) continue;
            while (!covers(rot, x, y + 1)) y++;
            for (int r = 0; r < 4; r++)
                for (int c = 0; c < 4; c++)
                    if (piece_cell(g.piece, rot, r, c)) {
                        cost -= 4 * (y + r);
                        for (int below = r + 1; y + below < FIELD_H; below++) {
                            if ((below < 4 && piece_cell(g.piece, rot, below, c)) || (y + below >= 0 && g.cell[y + below][x + c])) break;
                            cost += 20;
                        }
                    }
            if (cost < best) { best = cost; best_rot = rot; best_x = x; }
        }
    if (g.rot != best_rot) return IN_ROTATE;
    return g.x < best_x ? IN_RIGHT : g.x > best_x ? IN_LEFT : IN_DROP;
}

// A long random game (with aim: the player above most of the time): the state stays consistent, and
// drawing only the changes gives the same picture as drawing everything.
static unsigned test_random(uint32_t seed, int frames, int aim) {
    static _Alignas(4) uint8_t ref[SCREEN_W * SCREEN_H];
    view_t v;
    memset(fb_area, 0x5A, sizeof fb_area);
    memset(&v, 0xA5, sizeof v);
    view_init(&v);
    memset(&g, 0xA5, sizeof g);
    game_init(&g);
    srand(seed);
    int locked = 0, games = 0, lines = 0, max_lines = 0, paused = 0;
    unsigned held = 0, seen = 0;
    for (int i = 0; i < frames; i++) {
        unsigned pressed = 0;
        if (rand() % 4 == 0) {
            unsigned bit = 1u << (rand() % 32);   // also bits that mean nothing
            if (bit == IN_DROP && rand() % 3) bit = IN_DOWN;
            pressed = bit & ~held;
            held ^= bit;
        }
        if (aim && rand() % 50) { pressed = player(); held = 0; }
        if (rand() % 400 == 0) paused = !paused;
        game_t old = g;
        unsigned e = game_step(&g, pressed, held, paused, rand());
        seen |= e;
        if (e & EV_START) { games++; locked = lines = 0; }
        if (e & EV_LOCK) locked++;
        if (g.mode == GAME_PLAY && old.mode == GAME_CLEAR) lines += __builtin_popcount(old.full);
        if (lines > max_lines) max_lines = lines;
        CHECK(g.lines == (lines > COUNT_MAX ? COUNT_MAX : lines), "seed %u frame %d: lines %d, counted %d", seed, i, g.lines, lines);
        if (g.mode != GAME_OVER)
            CHECK(cells() == 4 * locked - 10 * lines, "seed %u frame %d: %d cells", seed, i, cells());
        if (g.mode == GAME_PLAY)
            for (int r = 0; r < 4; r++)
                for (int c = 0; c < 4; c++)
                    if (piece_cell(g.piece, g.rot, r, c)) {
                        int y = g.y + r, x = g.x + c;
                        CHECK(x >= 0 && x < FIELD_W && y < FIELD_H && (y < 0 || !g.cell[y][x]), "seed %u frame %d: piece in a wall or block", seed, i);
                    }
        int changed = draw_game(&v, fb, &g);
        CHECK(!draw_game(&v, fb, &g), "seed %u frame %d: drawn twice", seed, i);
        if (changed || i % 64 == 0) {
            full_draw(&g, ref);
            CHECK(!memcmp(ref, fb, sizeof ref), "seed %u frame %d: picture differs, mode %d", seed, i, g.mode);
        }
    }
    guards();
    CHECK(aim ? max_lines >= 20 : games > 1, "seed %u: %d games, %d lines", seed, games, max_lines);
    return seen;
}

static void test_repeatable(void) {
    game_t first;
    for (int run = 0; run < 2; run++) {
        new_game(77);
        srand(5);
        for (int i = 0; i < 20000; i++) step(rand() % 9 ? 0 : 1u << (rand() % 5), 0);
        if (run == 0) first = g;
        else CHECK(!memcmp(&first, &g, sizeof g), "same seed and input, different game");
    }
}

static void screens(void) {
    game_init(&g);
    picture("title");
    new_game(3);
    for (int i = 0; i < 9; i++) {
        for (int k = 0; k < (i * 3) % 5; k++) step(i % 2 ? IN_LEFT : IN_RIGHT, 0);
        if (i % 3 == 0) step(IN_ROTATE, 0);
        step(IN_DROP, 0);
        idle(17);
    }
    idle(130);
    g.score = 12345; g.lines = 27; g.level = 3;
    picture("play");
    game_step(&g, 0, 0, 1, 0);
    picture("pause");
    step(0, 0);
    while (g.mode != GAME_OVER) step(IN_DROP, 0);
    picture("over");
}

int main(int argc, char **argv) {
    pictures = argc > 1 ? argv[1] : NULL;
    test_shapes();
    test_bag();
    test_moves();
    test_fall();
    test_lines();
    test_held_over_clear();
    test_limits();
    test_over_and_pause();
    test_repeatable();
    unsigned seen = 0;
    for (uint32_t seed = 1; seed <= 8; seed++) seen |= test_random(seed, 60000, seed % 2);
    CHECK(seen == 0x7F, "events seen in the random games: %x", seen);
    screens();
    printf(failures ? "game: %d checks failed\n" : "game: ok\n", failures);
    return failures != 0;
}
