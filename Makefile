CC      ?= cc
CFLAGS  ?= -std=c99 -O2 -Wall -Wextra -Werror

SRC = src/smartbeacon.c src/nmea_rmc.c test/test_main.c

HEX_RE   = 0x[0-9A-Fa-f]{5,}
EMAIL_RE = [A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}

test: build/test
	./build/test

build/test: $(SRC) src/*.h
	@mkdir -p build
	$(CC) $(CFLAGS) $(SRC) -o $@

# Publication guard (see AGENTS.md section 2). Searches tracked and new files.
check-publish:
	@! git ls-files --cached --others --exclude-standard | grep -Ei '[.](fw|bin|hex|elf)$$' || { echo "FAIL: firmware-type file in the repository"; exit 1; }
	@! git grep -nIE --untracked '$(HEX_RE)' -- . ':!Makefile' || { echo "FAIL: long hex number (firmware address/offset?)"; exit 1; }
	@! git grep -nIE --untracked '$(EMAIL_RE)' -- . ':!Makefile' || { echo "FAIL: e-mail address"; exit 1; }
	@echo "publication guard OK"

check: test check-publish

clean:
	rm -rf build

.PHONY: test clean check check-publish
