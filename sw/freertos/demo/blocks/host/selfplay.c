// Native run of the self-playing build: prints what striv has to print on the UART, and writes the last
// picture to the file given as argument, in the format of the display model (sim/tb/ssd1331.vhd).
#include <stdio.h>

#include "../draw.h"
#include "../log.h"
#include "../selfplay.h"
#include "../util.h"

void put_char(char c) {
    putchar(c);
}

int main(int argc, char **argv) {
    static game_t game;
    static view_t view;
    static _Alignas(4) uint8_t fb[SCREEN_W * SCREEN_H];
    log_t entry;
    uint32_t level = 0;

    put_string(LOG_BANNER);
    game_init(&game);
    view_init(&view);
    for (const char *c = selfplay_script; *c; c++) {
        uint32_t events;
        selfplay_input(*c, &events, &level);
        unsigned piece = game.piece;
        unsigned happened = game_step(&game, events & IN_BUTTONS, level & IN_BUTTONS, (level & 0x20) != 0, SELFPLAY_SEED);
        if (happened) {
            log_fill(&entry, &game, happened, piece, SELFPLAY_SEED);
            log_print(&entry);
        }
        draw_game(&view, fb, &game);
    }
    entry.events = LOG_DONE;
    log_print(&entry);

    if (argc > 1) {
        FILE *f = fopen(argv[1], "w");
        if (!f) {
            perror(argv[1]);
            return 1;
        }
        fprintf(f, "P3 %d %d 255\n", SCREEN_W, SCREEN_H);
        for (int y = 0; y < SCREEN_H; y++) {
            for (int x = 0; x < SCREEN_W; x++) {
                uint8_t p = fb[y * SCREEN_W + x];
                fprintf(f, "%d %d %d ", (p >> 5) * 255 / 7, ((p >> 2) & 7) * 255 / 7, (p & 3) * 255 / 3);
            }
            fprintf(f, "\n");
        }
        fclose(f);
    }
    return 0;
}
