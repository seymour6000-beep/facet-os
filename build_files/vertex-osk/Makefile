# the on-screen keyboard's helper: make OUT=folder
OUT ?= .
PKG = $(shell pkg-config --cflags --libs wayland-client xkbcommon)
$(OUT)/vertex-osk: vertex-osk.c
	mkdir -p $(OUT)
	wayland-scanner client-header input-method-unstable-v2.xml $(OUT)/input-method.h
	wayland-scanner private-code input-method-unstable-v2.xml $(OUT)/input-method.c
	wayland-scanner client-header virtual-keyboard-unstable-v1.xml $(OUT)/virtual-keyboard.h
	wayland-scanner private-code virtual-keyboard-unstable-v1.xml $(OUT)/virtual-keyboard.c
	$(CC) -O2 -Wall -Wextra -I$(OUT) -o $@ vertex-osk.c $(OUT)/input-method.c $(OUT)/virtual-keyboard.c $(PKG)
