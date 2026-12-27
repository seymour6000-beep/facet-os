/* Vertex OS 6.3: the part of the on-screen keyboard that talks to Niri. The keys
 * themselves are drawn by the shell (OskWindow.qml), which starts this and writes to it:
 *   t TEXT        type TEXT where the cursor is
 *   k CODE        press a key (Linux's number for it)
 *   c MODS CODE   the same with keys held: 1 Shift, 4 Ctrl, 8 Alt, 64 Super (added up)
 * It answers with lines of its own:
 *   ready         text fields will be announced
 *   alone         another input method has them; keys still work
 *   on KIND       a text field is waiting for text (KIND: Wayland's content purpose)
 *   off           no text field any more
 * Text goes to the text field itself (input-method-v2), so any letter works whatever your
 * keyboard layout is. Where an app doesn't say it has a text field (older games and X11
 * apps), it's typed as key presses instead (virtual-keyboard-v1). */
#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>

#include "input-method.h"
#include "virtual-keyboard.h"

static struct wl_seat *seat;
static struct zwp_input_method_manager_v2 *im_manager;
static struct zwp_virtual_keyboard_manager_v1 *vk_manager;
static struct zwp_input_method_v2 *im;
static struct zwp_virtual_keyboard_v1 *vk;
static struct xkb_keymap *keymap;
static uint32_t serial, purpose, next_purpose;
static int active, next_active;

static void say(const char *s) { puts(s); fflush(stdout); }

static uint32_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint32_t)(t.tv_sec * 1000 + t.tv_nsec / 1000000);
}

static void im_activate(void *d, struct zwp_input_method_v2 *m) { (void)d; (void)m; next_active = 1; next_purpose = 0; }
static void im_deactivate(void *d, struct zwp_input_method_v2 *m) { (void)d; (void)m; next_active = 0; }
static void im_surrounding(void *d, struct zwp_input_method_v2 *m, const char *t, uint32_t c, uint32_t a) { (void)d; (void)m; (void)t; (void)c; (void)a; }
static void im_cause(void *d, struct zwp_input_method_v2 *m, uint32_t c) { (void)d; (void)m; (void)c; }
static void im_content(void *d, struct zwp_input_method_v2 *m, uint32_t hint, uint32_t p) { (void)d; (void)m; (void)hint; next_purpose = p; }
static void im_done(void *d, struct zwp_input_method_v2 *m) {
    (void)d; (void)m;
    serial++;
    if (next_active && (!active || purpose != next_purpose)) {
        char b[32];
        snprintf(b, sizeof b, "on %u", next_purpose);
        say(b);
    } else if (!next_active && active) {
        say("off");
    }
    active = next_active;
    purpose = next_purpose;
}
static void im_gone(void *d, struct zwp_input_method_v2 *m) {
    (void)d;
    zwp_input_method_v2_destroy(m);
    im = NULL;
    active = 0;
    say("alone");
}
static const struct zwp_input_method_v2_listener im_listener = {
    .activate = im_activate, .deactivate = im_deactivate, .surrounding_text = im_surrounding,
    .text_change_cause = im_cause, .content_type = im_content, .done = im_done, .unavailable = im_gone,
};

static void on_global(void *d, struct wl_registry *r, uint32_t name, const char *i, uint32_t v) {
    (void)d; (void)v;
    if (!strcmp(i, wl_seat_interface.name) && !seat) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
    else if (!strcmp(i, zwp_input_method_manager_v2_interface.name)) im_manager = wl_registry_bind(r, name, &zwp_input_method_manager_v2_interface, 1);
    else if (!strcmp(i, zwp_virtual_keyboard_manager_v1_interface.name)) vk_manager = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static void on_global_gone(void *d, struct wl_registry *r, uint32_t name) { (void)d; (void)r; (void)name; }
static const struct wl_registry_listener reg_listener = { .global = on_global, .global_remove = on_global_gone };

static int start_vk(void) {
    struct xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    struct xkb_rule_names n = { .layout = "us" };
    keymap = ctx ? xkb_keymap_new_from_names(ctx, &n, XKB_KEYMAP_COMPILE_NO_FLAGS) : NULL;
    if (!keymap) return -1;
    char *s = xkb_keymap_get_as_string(keymap, XKB_KEYMAP_FORMAT_TEXT_V1);
    size_t len = strlen(s) + 1;
    int fd = memfd_create("vertex-osk", MFD_CLOEXEC);
    if (fd < 0 || ftruncate(fd, (off_t)len) < 0 || write(fd, s, len) != (ssize_t)len) return -1;
    free(s);
    zwp_virtual_keyboard_v1_keymap(vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, (uint32_t)len);
    close(fd);
    return 0;
}

static void key(uint32_t mods, uint32_t code) {
    if (!vk || code < 1 || code > 247) return;
    if (mods) zwp_virtual_keyboard_v1_modifiers(vk, mods, 0, 0, 0);
    zwp_virtual_keyboard_v1_key(vk, now_ms(), code, WL_KEYBOARD_KEY_STATE_PRESSED);
    zwp_virtual_keyboard_v1_key(vk, now_ms(), code, WL_KEYBOARD_KEY_STATE_RELEASED);
    if (mods) zwp_virtual_keyboard_v1_modifiers(vk, 0, 0, 0, 0);
}

/* one character as a key press; quietly nothing when a US keyboard doesn't have it */
static void letter(uint32_t cp) {
    xkb_keysym_t want = xkb_utf32_to_keysym(cp);
    for (xkb_keycode_t k = xkb_keymap_min_keycode(keymap); k <= xkb_keymap_max_keycode(keymap) && k < 136; k++)
        for (xkb_level_index_t l = 0; l < 2 && l < xkb_keymap_num_levels_for_key(keymap, k, 0); l++) {
            const xkb_keysym_t *syms;
            if (xkb_keymap_key_get_syms_by_level(keymap, k, 0, l, &syms) == 1 && syms[0] == want) {
                key(l ? 1 : 0, k - 8);
                return;
            }
        }
}

static void text(const char *s) {
    if (im && active) {
        zwp_input_method_v2_commit_string(im, s);
        zwp_input_method_v2_commit(im, serial);
        return;
    }
    for (const unsigned char *p = (const unsigned char *)s; *p;) {
        uint32_t cp = *p;
        int more = cp < 0x80 ? 0 : cp < 0xe0 ? 1 : cp < 0xf0 ? 2 : 3;
        if (more) cp &= 0x3f >> more;
        for (p++; more > 0 && (*p & 0xc0) == 0x80; more--, p++) cp = cp << 6 | (*p & 0x3f);
        letter(cp);
    }
}

static void line(char *l) {
    unsigned a, b;
    if (l[0] == 't' && l[1] == ' ' && l[2]) text(l + 2);
    else if (sscanf(l, "k %u", &a) == 1) key(0, a);
    else if (sscanf(l, "c %u %u", &a, &b) == 2 && !(a & ~(1u | 4u | 8u | 64u))) key(a, b);
}

int main(void) {
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) { fputs("no Wayland\n", stderr); return 1; }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);
    if (!seat || (!im_manager && !vk_manager)) { fputs("this desktop doesn't allow it\n", stderr); return 1; }
    if (vk_manager) {
        vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(vk_manager, seat);
        if (start_vk() < 0) return 1;
    }
    if (im_manager) {
        im = zwp_input_method_manager_v2_get_input_method(im_manager, seat);
        zwp_input_method_v2_add_listener(im, &im_listener, NULL);
    }
    wl_display_roundtrip(dpy);
    say(im ? "ready" : "alone");

    char buf[4096];
    size_t n = 0;
    struct pollfd fds[2] = { { .fd = wl_display_get_fd(dpy), .events = POLLIN }, { .fd = 0, .events = POLLIN } };
    for (;;) {
        while (wl_display_prepare_read(dpy) != 0) wl_display_dispatch_pending(dpy);
        wl_display_flush(dpy);
        if (poll(fds, 2, -1) < 0 && errno != EINTR) { wl_display_cancel_read(dpy); return 1; }
        if (fds[0].revents & POLLIN) { if (wl_display_read_events(dpy) < 0) return 1; }
        else wl_display_cancel_read(dpy);
        if (fds[0].revents & (POLLERR | POLLHUP)) return 1;
        if (wl_display_dispatch_pending(dpy) < 0) return 1;
        if (fds[1].revents & (POLLIN | POLLHUP)) {
            ssize_t r = read(0, buf + n, sizeof buf - 1 - n);
            if (r <= 0) { wl_display_roundtrip(dpy); return 0; }
            n += (size_t)r;
            char *e, *s = buf;
            while ((e = memchr(s, '\n', n - (size_t)(s - buf)))) { *e = 0; line(s); s = e + 1; }
            n -= (size_t)(s - buf);
            memmove(buf, s, n);
            if (n == sizeof buf - 1) n = 0;
        }
    }
}
