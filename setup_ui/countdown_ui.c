/*
 * Countdown UI Overlay for R36H (playOS)
 * Direct KMSDRM / SDL2 Graphical Overlay
 * Displays styled dark-mode card with large countdown, progress bar,
 * and handles any-button cancellation.
 */

#include <SDL2/SDL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <glob.h>
#include <sys/ioctl.h>
#include <linux/input.h>

#define SCREEN_W 640
#define SCREEN_H 480

/* Minimal embedded 8x8 font for ASCII 32..126 */
static const unsigned char font8x8_basic[96][8] = {
    {0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00}, /*   */
    {0x18,0x3c,0x3c,0x18,0x18,0x00,0x18,0x00}, /* ! */
    {0x66,0x66,0x24,0x00,0x00,0x00,0x00,0x00}, /* " */
    {0x6c,0x6c,0xfe,0x6c,0xfe,0x6c,0x6c,0x00}, /* # */
    {0x18,0x3e,0x60,0x3c,0x06,0x7c,0x18,0x00}, /* $ */
    {0x00,0x66,0xa6,0xdc,0x3b,0x65,0x66,0x00}, /* % */
    {0x38,0x6c,0x38,0x76,0xdc,0xcc,0x76,0x00}, /* & */
    {0x18,0x18,0x30,0x00,0x00,0x00,0x00,0x00}, /* ' */
    {0x0c,0x18,0x30,0x30,0x30,0x18,0x0c,0x00}, /* ( */
    {0x30,0x18,0x0c,0x0c,0x0c,0x18,0x30,0x00}, /* ) */
    {0x00,0x66,0x3c,0xff,0x3c,0x66,0x00,0x00}, /* * */
    {0x00,0x18,0x18,0x7e,0x18,0x18,0x00,0x00}, /* + */
    {0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x30}, /* , */
    {0x00,0x00,0x00,0x7e,0x00,0x00,0x00,0x00}, /* - */
    {0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x00}, /* . */
    {0x06,0x0c,0x18,0x30,0x60,0xc0,0x80,0x00}, /* / */
    {0x3c,0x66,0xc3,0xc3,0xc3,0x66,0x3c,0x00}, /* 0 */
    {0x18,0x38,0x18,0x18,0x18,0x18,0x7e,0x00}, /* 1 */
    {0x3c,0x66,0x06,0x1c,0x30,0x60,0x7e,0x00}, /* 2 */
    {0x3c,0x66,0x06,0x1c,0x06,0x66,0x3c,0x00}, /* 3 */
    {0x0c,0x1c,0x3c,0x6c,0xfe,0x0c,0x0c,0x00}, /* 4 */
    {0x7e,0x60,0x7c,0x06,0x06,0x66,0x3c,0x00}, /* 5 */
    {0x3c,0x66,0x60,0x7c,0x66,0x66,0x3c,0x00}, /* 6 */
    {0x7e,0x06,0x0c,0x18,0x30,0x30,0x30,0x00}, /* 7 */
    {0x3c,0x66,0x66,0x3c,0x66,0x66,0x3c,0x00}, /* 8 */
    {0x3c,0x66,0x66,0x3e,0x06,0x66,0x3c,0x00}, /* 9 */
    {0x00,0x18,0x18,0x00,0x00,0x18,0x18,0x00}, /* : */
    {0x00,0x18,0x18,0x00,0x00,0x18,0x18,0x30}, /* ; */
    {0x0c,0x18,0x30,0x60,0x30,0x18,0x0c,0x00}, /* < */
    {0x00,0x00,0x7e,0x00,0x7e,0x00,0x00,0x00}, /* = */
    {0x30,0x18,0x0c,0x06,0x0c,0x18,0x30,0x00}, /* > */
    {0x3c,0x66,0x06,0x0c,0x18,0x00,0x18,0x00}, /* ? */
    {0x3c,0x66,0xdf,0xdd,0xd1,0x60,0x3e,0x00}, /* @ */
    {0x38,0x6c,0xc6,0xc6,0xfe,0xc6,0xc6,0x00}, /* A */
    {0xfc,0x66,0x66,0x7c,0x66,0x66,0xfc,0x00}, /* B */
    {0x3c,0x66,0xc0,0xc0,0xc0,0x66,0x3c,0x00}, /* C */
    {0xf8,0x6c,0x66,0x66,0x66,0x6c,0xf8,0x00}, /* D */
    {0xfe,0x62,0x68,0x78,0x68,0x62,0xfe,0x00}, /* E */
    {0xfe,0x62,0x68,0x78,0x68,0x60,0xf0,0x00}, /* F */
    {0x3c,0x66,0xc0,0xc0,0xce,0x66,0x3e,0x00}, /* G */
    {0xc6,0xc6,0xc6,0xfe,0xc6,0xc6,0xc6,0x00}, /* H */
    {0x3c,0x18,0x18,0x18,0x18,0x18,0x3c,0x00}, /* I */
    {0x1e,0x0c,0x0c,0x0c,0xcc,0xcc,0x78,0x00}, /* J */
    {0xe6,0x66,0x6c,0x78,0x6c,0x66,0xe6,0x00}, /* K */
    {0xf0,0x60,0x60,0x60,0x62,0x66,0xfe,0x00}, /* L */
    {0xc6,0xee,0xfe,0xd6,0xc6,0xc6,0xc6,0x00}, /* M */
    {0xc6,0xe6,0xf6,0xde,0xce,0xc6,0xc6,0x00}, /* N */
    {0x38,0x6c,0xc6,0xc6,0xc6,0x6c,0x38,0x00}, /* O */
    {0xfc,0x66,0x66,0x7c,0x60,0x60,0xf0,0x00}, /* P */
    {0x38,0x6c,0xc6,0xc6,0xda,0x6c,0x3e,0x00}, /* Q */
    {0xfc,0x66,0x66,0x7c,0x6c,0x66,0xe6,0x00}, /* R */
    {0x3c,0x66,0x60,0x3c,0x06,0x66,0x3c,0x00}, /* S */
    {0x7e,0x5a,0x18,0x18,0x18,0x18,0x3c,0x00}, /* T */
    {0xc6,0xc6,0xc6,0xc6,0xc6,0xc6,0x7c,0x00}, /* U */
    {0xc6,0xc6,0xc6,0xc6,0xc6,0x6c,0x38,0x00}, /* V */
    {0xc6,0xc6,0xc6,0xd6,0xfe,0xee,0xc6,0x00}, /* W */
    {0xc6,0xc6,0x6c,0x38,0x6c,0xc6,0xc6,0x00}, /* X */
    {0x66,0x66,0x66,0x3c,0x18,0x18,0x3c,0x00}, /* Y */
    {0xfe,0xc6,0x8c,0x18,0x32,0x66,0xfe,0x00}, /* Z */
    {0x3c,0x30,0x30,0x30,0x30,0x30,0x3c,0x00}, /* [ */
    {0xc0,0x60,0x30,0x18,0x0c,0x06,0x02,0x00}, /* \ */
    {0x3c,0x0c,0x0c,0x0c,0x0c,0x0c,0x3c,0x00}, /* ] */
    {0x10,0x38,0x6c,0xc6,0x00,0x00,0x00,0x00}, /* ^ */
    {0x00,0x00,0x00,0x00,0x00,0x00,0x00,0xff}, /* _ */
    {0x30,0x18,0x0c,0x00,0x00,0x00,0x00,0x00}, /* ` */
    {0x00,0x00,0x78,0x0c,0x7c,0xcc,0x76,0x00}, /* a */
    {0xe0,0x60,0x7c,0x66,0x66,0x66,0xdc,0x00}, /* b */
    {0x00,0x00,0x3c,0x66,0x60,0x66,0x3c,0x00}, /* c */
    {0x1c,0x0c,0x7c,0xcc,0xcc,0xcc,0x76,0x00}, /* d */
    {0x00,0x00,0x3c,0x66,0xfe,0x60,0x3c,0x00}, /* e */
    {0x1c,0x36,0x30,0x78,0x30,0x30,0x78,0x00}, /* f */
    {0x00,0x00,0x3e,0x66,0x66,0x3e,0x06,0x7c}, /* g */
    {0xe0,0x60,0x6c,0x76,0x66,0x66,0xe6,0x00}, /* h */
    {0x18,0x00,0x38,0x18,0x18,0x18,0x3c,0x00}, /* i */
    {0x06,0x00,0x06,0x06,0x06,0x66,0x3c,0x00}, /* j */
    {0xe0,0x60,0x66,0x6c,0x78,0x6c,0xe6,0x00}, /* k */
    {0x38,0x18,0x18,0x18,0x18,0x18,0x3c,0x00}, /* l */
    {0x00,0x00,0xec,0xfe,0xd6,0xc6,0xc6,0x00}, /* m */
    {0x00,0x00,0xdc,0x66,0x66,0x66,0x66,0x00}, /* n */
    {0x00,0x00,0x3c,0x66,0x66,0x66,0x3c,0x00}, /* o */
    {0x00,0x00,0xdc,0x66,0x66,0x7c,0x60,0xf0}, /* p */
    {0x00,0x00,0x76,0xcc,0xcc,0x7c,0x0c,0x1e}, /* q */
    {0x00,0x00,0xdc,0x76,0x60,0x60,0xf0,0x00}, /* r */
    {0x00,0x00,0x3c,0x60,0x3c,0x06,0x7c,0x00}, /* s */
    {0x30,0x30,0x7c,0x30,0x30,0x34,0x18,0x00}, /* t */
    {0x00,0x00,0xcc,0xcc,0xcc,0xcc,0x76,0x00}, /* u */
    {0x00,0x00,0xc6,0xc6,0xc6,0x6c,0x38,0x00}, /* v */
    {0x00,0x00,0xc6,0xc6,0xd6,0xfe,0x6c,0x00}, /* w */
    {0x00,0x00,0xc6,0x6c,0x38,0x6c,0xc6,0x00}, /* x */
    {0x00,0x00,0xc6,0xc6,0x66,0x3e,0x06,0x7c}, /* y */
    {0x00,0x00,0x7e,0x4c,0x18,0x32,0x7e,0x00}, /* z */
    {0x0e,0x18,0x18,0x70,0x18,0x18,0x0e,0x00}, /* { */
    {0x18,0x18,0x18,0x18,0x18,0x18,0x18,0x00}, /* | */
    {0x70,0x18,0x18,0x0e,0x18,0x18,0x70,0x00}, /* } */
    {0x76,0xdc,0x00,0x00,0x00,0x00,0x00,0x00}  /* ~ */
};

static void draw_char(SDL_Renderer *rend, int x, int y, char c, int scale) {
    if (c < 32 || c > 126) c = ' ';
    const unsigned char *glyph = font8x8_basic[c - 32];
    for (int row = 0; row < 8; row++) {
        unsigned char bits = glyph[row];
        for (int col = 0; col < 8; col++) {
            if (bits & (0x80 >> col)) {
                SDL_Rect r = { x + col * scale, y + row * scale, scale, scale };
                SDL_RenderFillRect(rend, &r);
            }
        }
    }
}

static void draw_text(SDL_Renderer *rend, int x, int y, const char *str, int scale, Uint8 r, Uint8 g, Uint8 b) {
    SDL_SetRenderDrawColor(rend, r, g, b, 255);
    int cur_x = x;
    while (*str) {
        draw_char(rend, cur_x, y, *str, scale);
        cur_x += 8 * scale;
        str++;
    }
}

static int text_width(const char *str, int scale) {
    return (int)strlen(str) * 8 * scale;
}

static void draw_centered_text(SDL_Renderer *rend, int center_x, int y, const char *str, int scale, Uint8 r, Uint8 g, Uint8 b) {
    int w = text_width(str, scale);
    draw_text(rend, center_x - (w / 2), y, str, scale, r, g, b);
}

static void present_frame(SDL_Renderer *rend, SDL_Texture *canvas, int flip_h) {
    if (canvas) {
        SDL_SetRenderTarget(rend, NULL);
        if (flip_h) {
            SDL_RenderCopyEx(rend, canvas, NULL, NULL, 0.0, NULL, SDL_FLIP_HORIZONTAL);
        } else {
            SDL_RenderCopy(rend, canvas, NULL, NULL);
        }
    }
    SDL_RenderPresent(rend);
}

#define MAX_EVDEV_FDS 16

static int is_cancel_keycode(unsigned short code) {
    switch (code) {
        case BTN_SOUTH: /* 304 (A/B) */
        case BTN_EAST:  /* 305 (B/A) */
        case BTN_C:     /* 306 */
        case BTN_NORTH: /* 307 (X) */
        case BTN_WEST:  /* 308 (Y) */
        case KEY_ESC:
        case KEY_SPACE:
        case KEY_ENTER:
        case KEY_A:
        case KEY_B:
        case KEY_X:
        case KEY_Y:
            return 1;
        default:
            return 0;
    }
}

static int grab_input_devices(int *fds, int max_fds) {
    glob_t g;
    int count = 0;
    if (glob("/dev/input/event*", 0, NULL, &g) != 0) {
        return 0;
    }
    for (size_t i = 0; i < g.gl_pathc && count < max_fds; i++) {
        int fd = open(g.gl_pathv[i], O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;

        char name[128] = {0};
        if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) >= 0) {
            if (strstr(name, "pwrkey") != NULL || strstr(name, "rk8xx") != NULL) {
                close(fd);
                continue;
            }
        }

        unsigned long evbits = 0;
        if (ioctl(fd, EVIOCGBIT(0, sizeof(evbits)), &evbits) >= 0) {
            if (!(evbits & (1UL << EV_KEY))) {
                close(fd);
                continue;
            }
        }

        if (ioctl(fd, EVIOCGRAB, 1) == 0) {
            /* Drain any stale buffered events */
            struct input_event ev;
            while (read(fd, &ev, sizeof(ev)) == (ssize_t)sizeof(ev)) {}
            fds[count++] = fd;
        } else {
            close(fd);
        }
    }
    globfree(&g);
    return count;
}

static void ungrab_input_devices(int *fds, int count) {
    struct input_event ev;
    for (int i = 0; i < count; i++) {
        while (read(fds[i], &ev, sizeof(ev)) == (ssize_t)sizeof(ev)) {}
        ioctl(fds[i], EVIOCGRAB, 0);
        close(fds[i]);
    }
}

int main(int argc, char *argv[]) {
    int total_seconds = 10;
    int flip_h = 0; /* Default to 0 (normal left-to-right orientation) */

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--no-flip") == 0) {
            flip_h = 0;
        } else if (strcmp(argv[i], "--flip") == 0) {
            flip_h = 1;
        } else {
            int s = atoi(argv[i]);
            if (s > 0 && s <= 30) total_seconds = s;
        }
    }

    /* Initialize SDL2 Video and Joystick */
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_JOYSTICK) < 0) {
        fprintf(stderr, "SDL_Init error: %s\n", SDL_GetError());
        return 0; /* Fallback to proceed if display fails */
    }

    /* Open first joystick if available to capture gamepad input */
    SDL_Joystick *joy = NULL;
    if (SDL_NumJoysticks() > 0) {
        joy = SDL_JoystickOpen(0);
    }

    /* Trigger short haptic vibration */
    system("/usr/local/bin/sdl_rumble 3 200 >/dev/null 2>&1 &");

    SDL_Window *win = SDL_CreateWindow("Shutdown Overlay",
                                       SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                       SCREEN_W, SCREEN_H,
                                       SDL_WINDOW_SHOWN | SDL_WINDOW_FULLSCREEN);
    if (!win) {
        fprintf(stderr, "CreateWindow error: %s\n", SDL_GetError());
        if (joy) SDL_JoystickClose(joy);
        SDL_Quit();
        return 0;
    }

    SDL_Renderer *rend = SDL_CreateRenderer(win, -1,
                                            SDL_RENDERER_ACCELERATED |
                                            SDL_RENDERER_PRESENTVSYNC |
                                            SDL_RENDERER_TARGETTEXTURE);
    if (!rend) {
        rend = SDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
    }
    if (!rend) {
        rend = SDL_CreateRenderer(win, -1, SDL_RENDERER_SOFTWARE);
    }

    /* Create target texture canvas for horizontal hardware flip */
    SDL_Texture *canvas = NULL;
    if (SDL_RenderTargetSupported(rend)) {
        canvas = SDL_CreateTexture(rend,
                                   SDL_PIXELFORMAT_RGBA8888,
                                   SDL_TEXTUREACCESS_TARGET,
                                   SCREEN_W, SCREEN_H);
        if (!canvas) {
            canvas = SDL_CreateTexture(rend,
                                       SDL_PIXELFORMAT_ARGB8888,
                                       SDL_TEXTUREACCESS_TARGET,
                                       SCREEN_W, SCREEN_H);
        }
    }

    /* Grab gamepad/keyboard evdev devices exclusively so playfe/emulators never buffer cancel presses */
    int ev_fds[MAX_EVDEV_FDS];
    int ev_count = grab_input_devices(ev_fds, MAX_EVDEV_FDS);

    Uint32 start_time = SDL_GetTicks();
    Uint32 duration_ms = total_seconds * 1000;
    int cancelled = 0;
    int cancel_code = -1;
    int cancel_released = 0;

    SDL_Event ev;

    /* Main countdown render loop */
    while (1) {
        Uint32 now = SDL_GetTicks();
        Uint32 elapsed = now - start_time;

        /* Check grabbed evdev devices first (prevents event leaking to playfe/emulators) */
        for (int i = 0; i < ev_count; i++) {
            struct input_event ie;
            while (read(ev_fds[i], &ie, sizeof(ie)) == (ssize_t)sizeof(ie)) {
                if (ie.type == EV_KEY && ie.value == 1 && is_cancel_keycode(ie.code)) {
                    cancelled = 1;
                    cancel_code = ie.code;
                    cancel_released = 0;
                    break;
                }
            }
            if (cancelled) break;
        }

        /* Fallback: Check SDL events (e.g. if evdev grab was unavailable or SDL_QUIT) */
        while (!cancelled && SDL_PollEvent(&ev)) {
            if (ev.type == SDL_KEYDOWN) {
                SDL_Keycode k = ev.key.keysym.sym;
                if (k == SDLK_SPACE || k == SDLK_RETURN || k == SDLK_ESCAPE ||
                    k == SDLK_a || k == SDLK_b || k == SDLK_x || k == SDLK_y) {
                    cancelled = 1;
                    cancel_released = 1;
                    break;
                }
            } else if (ev.type == SDL_JOYBUTTONDOWN) {
                if (ev.jbutton.button <= 3) {
                    cancelled = 1;
                    cancel_released = 1;
                    break;
                }
            } else if (ev.type == SDL_QUIT) {
                cancelled = 1;
                cancel_released = 1;
                break;
            }
        }

        if (cancelled) {
            break;
        }

        if (elapsed >= duration_ms) {
            break; /* Timer finished -> Proceed to shutdown */
        }

        /* Direct drawing onto canvas if available */
        if (canvas) {
            SDL_SetRenderTarget(rend, canvas);
        }

        /* 1. Backdrop Overlay (#09090b) */
        SDL_SetRenderDrawColor(rend, 9, 9, 11, 255);
        SDL_RenderClear(rend);

        /* 2. Minimal Header */
        draw_centered_text(rend, 320, 120, "POWER OFF", 2, 113, 113, 122);

        /* 3. Large Countdown Digit Display */
        int remaining_s = (int)((duration_ms - elapsed + 999) / 1000);
        if (remaining_s < 1) remaining_s = 1;
        char num_str[4];
        snprintf(num_str, sizeof(num_str), "%d", remaining_s);

        Uint8 cr, cg, cb;
        if (remaining_s * 3 > total_seconds * 2) {
            cr = 74;  cg = 222; cb = 128; /* Green (top 1/3) */
        } else if (remaining_s * 3 > total_seconds) {
            cr = 245; cg = 158; cb = 11;  /* Yellow (middle 1/3) */
        } else {
            cr = 244; cg = 63;  cb = 94;  /* Red (final 1/3) */
        }
        draw_centered_text(rend, 320, 172, num_str, 10, cr, cg, cb);

        /* 4. Thin Minimal Progress Bar */
        int bar_w = 300;
        int bar_h = 4;
        int bar_x = 320 - (bar_w / 2);
        int bar_y = 286;

        SDL_Rect bar_bg = { bar_x, bar_y, bar_w, bar_h };
        SDL_SetRenderDrawColor(rend, 39, 39, 42, 255);
        SDL_RenderFillRect(rend, &bar_bg);

        float pct = 1.0f - ((float)elapsed / (float)duration_ms);
        if (pct < 0.0f) pct = 0.0f;
        int fill_w = (int)(bar_w * pct);
        if (fill_w > 0) {
            SDL_Rect bar_fill = { bar_x, bar_y, fill_w, bar_h };
            SDL_SetRenderDrawColor(rend, cr, cg, cb, 255);
            SDL_RenderFillRect(rend, &bar_fill);
        }

        /* 5. Minimal Cancel Hint */
        draw_centered_text(rend, 320, 324, "A/B/X/Y TO CANCEL", 2, 113, 113, 122);

        present_frame(rend, canvas, flip_h);
        SDL_Delay(16); /* ~60 FPS smooth animation */
    }

    /* Post-loop feedback animation */
    if (cancelled) {
        /* Vibration confirmation of cancel */
        system("/usr/local/bin/sdl_rumble 2 100 >/dev/null 2>&1 &");

        if (canvas) {
            SDL_SetRenderTarget(rend, canvas);
        }

        SDL_SetRenderDrawColor(rend, 9, 9, 11, 255);
        SDL_RenderClear(rend);

        draw_centered_text(rend, 320, 196, "CANCELLED", 3, 74, 222, 128);
        draw_centered_text(rend, 320, 248, "Returning to game...", 2, 113, 113, 122);

        present_frame(rend, canvas, flip_h);

        /* Show for at least 600ms AND wait until cancel button is released (max 2000ms) */
        Uint32 cancel_start = SDL_GetTicks();
        while (1) {
            Uint32 dt = SDL_GetTicks() - cancel_start;
            for (int i = 0; i < ev_count; i++) {
                struct input_event ie;
                while (read(ev_fds[i], &ie, sizeof(ie)) == (ssize_t)sizeof(ie)) {
                    if (ie.type == EV_KEY && ie.value == 0 && ie.code == cancel_code) {
                        cancel_released = 1;
                    }
                }
            }
            if (dt >= 600 && (cancel_released || dt >= 2000)) {
                break;
            }
            SDL_Delay(16);
        }
        SDL_Delay(50);
    }

    ungrab_input_devices(ev_fds, ev_count);

    if (canvas) SDL_DestroyTexture(canvas);
    if (joy) SDL_JoystickClose(joy);
    SDL_DestroyRenderer(rend);
    SDL_DestroyWindow(win);
    SDL_Quit();

    return cancelled ? 1 : 0;
}
