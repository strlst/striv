// Test pattern for the PmodOLEDrgb on Pmod JB (rtl/soc/oled.vhd), seen with the board turned
// counter-clockwise: display on top, buttons below. The buttons move a yellow dot.
// The display goes off after a minute without input; any button switches it on again.
#include "util.h"

#define MTIME       (*((volatile unsigned int*)0xFFFF8000))
#define IN_EVENT    (*((volatile unsigned int*)0xFFFF400C))
#define OLED_CTRL   (*((volatile unsigned int*)0xFFFF4020))
#define OLED_STATUS (*((volatile unsigned int*)0xFFFF4024))
#define FB          ((volatile unsigned char*)0xFFFF6000)
#define FB_WORDS    ((volatile unsigned int*)0xFFFF6000)

#define CTRL_ON    0x1
#define CTRL_FRAME 0x2
#define STATUS_BUSY 0x2

#define WIDTH  64
#define HEIGHT 96

// RRRGGGBB
#define BLACK  0x00
#define RED    0xE0
#define GREEN  0x1C
#define BLUE   0x03
#define YELLOW 0xFC
#define WHITE  0xFF

#define BTN_U 0x01
#define BTN_L 0x02
#define BTN_R 0x04
#define BTN_D 0x08
#define BTN_C 0x10

#define OFF_AFTER 60000000u  // us

static void rect(int x, int y, int w, int h, unsigned char colour) {
    for (int j = y; j < y + h; j++)
        for (int i = x; i < x + w; i++)
            FB[(j << 6) + i] = colour;
}

static void pattern() {
    for (int i = 0; i < WIDTH * HEIGHT / 4; i++)
        FB_WORDS[i] = 0;
    // corners: a different colour each
    rect(0, 0, 8, 8, RED);
    rect(WIDTH - 8, 0, 8, 8, GREEN);
    rect(0, HEIGHT - 8, 8, 8, BLUE);
    rect(WIDTH - 8, HEIGHT - 8, 8, 8, WHITE);
    // arrow, points up
    for (int i = 0; i < 12; i++)
        rect(32 - i, 12 + i, 2 * i + 1, 1, WHITE);
    rect(29, 24, 7, 14, WHITE);
    // brightness steps, dark on the left: red, green, blue
    for (int i = 0; i < 8; i++) {
        rect(i * 8, 68, 8, 5, i << 5);
        rect(i * 8, 73, 8, 5, i << 2);
        rect(i * 8, 78, 8, 5, i >> 1);
    }
}

static void wait_ready() {
    while (OLED_STATUS & STATUS_BUSY);
}

int main() {
    int x = 31, y = 52;
    int on = 1;

    wait_ready();
    pattern();
    rect(x, y, 3, 3, YELLOW);
    IN_EVENT = 0xFFFFFFFF;
    OLED_CTRL = CTRL_ON | CTRL_FRAME;
    wait_ready();
    putstring(OLED_STATUS == 1 ? "oledtest: display on\r\n" : "oledtest: FAIL\r\n");
    putstring("top left red, top right green, bottom left blue, bottom right white, arrow points up\r\n");
    putstring("move the dot: btnR up, btnL down, btnU left, btnD right, btnC back to the middle\r\n");

    unsigned int last_input = MTIME;
    for (;;) {
        unsigned int e = IN_EVENT;
        IN_EVENT = e;
        e &= 0x1F;
        if (e) {
            last_input = MTIME;
            if (!on) {
                on = 1;
                OLED_CTRL = CTRL_ON | CTRL_FRAME;
                putstring("display on\r\n");
                continue;
            }
            wait_ready();
            rect(x, y, 3, 3, BLACK);
            if ((e & BTN_U) && x >= 3) x -= 3;
            if ((e & BTN_D) && x < WIDTH - 5) x += 3;
            if ((e & BTN_R) && y > 40) y -= 3;
            if ((e & BTN_L) && y < 62) y += 3;
            if (e & BTN_C) { x = 31; y = 52; }
            rect(x, y, 3, 3, YELLOW);
            OLED_CTRL = CTRL_ON | CTRL_FRAME;
        } else if (on && MTIME - last_input > OFF_AFTER) {
            on = 0;
            OLED_CTRL = 0;
            putstring("display off, press a button\r\n");
        }
    }
}
