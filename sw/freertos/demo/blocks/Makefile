# striv: falling-blocks game for the PmodOLEDrgb (docs/notes/game-demo.md)
#
#   make host-test              test the game logic and the drawing on the host
#   make host-test PICTURES=d/  the same, and write pictures of the screens to d/*.ppm

HOST_CC     ?= cc
HOST_CFLAGS := -std=gnu17 -O1 -g -Wall -Wextra -Wno-sign-compare -fsanitize=undefined,bounds-strict -fsanitize-trap=all
HOST_DIR    := host/build

all: host-test

$(HOST_DIR)/test_game: host/test_game.c game.c draw.c game.h draw.h
	@mkdir -p $(HOST_DIR)
	$(HOST_CC) $(HOST_CFLAGS) -o $@ host/test_game.c game.c draw.c

host-test: $(HOST_DIR)/test_game
	$(HOST_DIR)/test_game $(PICTURES)

clean:
	rm -rf $(HOST_DIR)

.PHONY: all host-test clean
