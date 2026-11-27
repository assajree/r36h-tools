#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>
#include <zlib.h>

#ifndef DMA_BUF_BASE
#define DMA_BUF_BASE 'b'
struct dma_buf_sync {
    uint64_t flags;
};
#define DMA_BUF_SYNC_READ  (1 << 0)
#define DMA_BUF_SYNC_START (0 << 2)
#define DMA_BUF_SYNC_END   (1 << 2)
#define DMA_BUF_IOCTL_SYNC _IOW(DMA_BUF_BASE, 0, struct dma_buf_sync)
#endif

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1e6;
}

static void write_be32(FILE *f, uint32_t v) {
    uint8_t b[4] = {
        (uint8_t)((v >> 24) & 0xFF),
        (uint8_t)((v >> 16) & 0xFF),
        (uint8_t)((v >> 8) & 0xFF),
        (uint8_t)(v & 0xFF)
    };
    fwrite(b, 1, 4, f);
}

static void write_chunk(FILE *f, const char type[4], const uint8_t *data, uint32_t len) {
    write_be32(f, len);
    fwrite(type, 1, 4, f);
    if (len > 0 && data) {
        fwrite(data, 1, len, f);
    }
    uLong crc = crc32(0L, Z_NULL, 0);
    crc = crc32(crc, (const Bytef *)type, 4);
    if (len > 0 && data) {
        crc = crc32(crc, data, len);
    }
    write_be32(f, (uint32_t)crc);
}

static int save_rgb_png(const char *path, const uint8_t *raw, uint32_t w, uint32_t h, uint32_t pitch, uint32_t bpp) {
    size_t row_bytes = (size_t)w * 3 + 1;
    size_t scan_size = row_bytes * h;
    uint8_t *scan = malloc(scan_size);
    if (!scan) return -1;

    for (uint32_t y = 0; y < h; y++) {
        uint8_t *dst = scan + y * row_bytes;
        const uint8_t *src = raw + (size_t)y * pitch;
        *dst++ = 0; /* PNG filter: None */
        if (bpp == 32) {
            for (uint32_t x = 0; x < w; x++) {
                /* XR24 / BGRA little-endian: B, G, R, X */
                dst[0] = src[2];
                dst[1] = src[1];
                dst[2] = src[0];
                dst += 3;
                src += 4;
            }
        } else if (bpp == 16) {
            const uint16_t *src16 = (const uint16_t *)src;
            for (uint32_t x = 0; x < w; x++) {
                uint16_t p = src16[x];
                dst[0] = (uint8_t)(((p >> 11) & 0x1F) * 255 / 31);
                dst[1] = (uint8_t)(((p >> 5) & 0x3F) * 255 / 63);
                dst[2] = (uint8_t)((p & 0x1F) * 255 / 31);
                dst += 3;
            }
        } else if (bpp == 24) {
            for (uint32_t x = 0; x < w; x++) {
                dst[0] = src[2];
                dst[1] = src[1];
                dst[2] = src[0];
                dst += 3;
                src += 3;
            }
        } else {
            free(scan);
            return -2;
        }
    }

    uLongf comp_len = compressBound(scan_size);
    uint8_t *comp = malloc(comp_len);
    if (!comp) {
        free(scan);
        return -1;
    }

    int zrc = compress2(comp, &comp_len, scan, scan_size, 3);
    free(scan);
    if (zrc != Z_OK) {
        free(comp);
        return -3;
    }

    FILE *f = fopen(path, "wb");
    if (!f) {
        free(comp);
        return -4;
    }

    static const uint8_t png_sig[8] = {137, 80, 78, 71, 13, 10, 26, 10};
    fwrite(png_sig, 1, 8, f);

    uint8_t ihdr[13] = {
        (uint8_t)((w >> 24) & 0xFF), (uint8_t)((w >> 16) & 0xFF),
        (uint8_t)((w >> 8) & 0xFF),  (uint8_t)(w & 0xFF),
        (uint8_t)((h >> 24) & 0xFF), (uint8_t)((h >> 16) & 0xFF),
        (uint8_t)((h >> 8) & 0xFF),  (uint8_t)(h & 0xFF),
        8, /* bit depth */
        2, /* color type: truecolor RGB */
        0, /* compression */
        0, /* filter */
        0  /* interlace */
    };
    write_chunk(f, "IHDR", ihdr, 13);
    write_chunk(f, "IDAT", comp, (uint32_t)comp_len);
    write_chunk(f, "IEND", NULL, 0);

    int err = ferror(f);
    fclose(f);
    free(comp);
    return err ? -5 : 0;
}

static uint32_t find_active_plane(int fd, uint32_t *out_fb_id) {
    drmModePlaneRes *pres = drmModeGetPlaneResources(fd);
    if (!pres) return 0;

    uint32_t best_plane = 0;
    uint32_t best_fb = 0;
    for (uint32_t i = 0; i < pres->count_planes; i++) {
        drmModePlane *p = drmModeGetPlane(fd, pres->planes[i]);
        if (!p) continue;
        if (p->fb_id != 0 && p->crtc_id != 0) {
            best_plane = p->plane_id;
            best_fb = p->fb_id;
            drmModeFreePlane(p);
            break;
        }
        drmModeFreePlane(p);
    }
    drmModeFreePlaneResources(pres);
    *out_fb_id = best_fb;
    return best_plane;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <output.png>\n", argv[0]);
        return 1;
    }
    const char *out_path = argv[1];
    double t0 = now_ms();

    int fd = -1;
    char dev[32];
    for (unsigned i = 0; i < 4; i++) {
        snprintf(dev, sizeof(dev), "/dev/dri/card%u", i);
        fd = open(dev, O_RDONLY | O_CLOEXEC);
        if (fd >= 0) break;
    }
    if (fd < 0) {
        fprintf(stderr, "Failed to open /dev/dri/card*: %s\n", strerror(errno));
        return 2;
    }

    drmSetClientCap(fd, DRM_CLIENT_CAP_UNIVERSAL_PLANES, 1);

    uint32_t fb_id = 0;
    uint32_t plane_id = find_active_plane(fd, &fb_id);
    if (!plane_id || !fb_id) {
        fprintf(stderr, "No active DRM plane found\n");
        close(fd);
        return 3;
    }

    /* Wait for VBlank so the current front buffer was just flipped & won't be overwritten for >=16ms */
    drmVBlank vbl;
    memset(&vbl, 0, sizeof(vbl));
    vbl.request.type = DRM_VBLANK_RELATIVE;
    vbl.request.sequence = 1;
    drmWaitVBlank(fd, &vbl);

    /* Re-read plane right after VBlank to grab the freshly presented front buffer */
    drmModePlane *p = drmModeGetPlane(fd, plane_id);
    if (p) {
        if (p->fb_id != 0) fb_id = p->fb_id;
        drmModeFreePlane(p);
    }

    drmModeFB *fb = drmModeGetFB(fd, fb_id);
    if (!fb || !fb->handle) {
        fprintf(stderr, "Failed to get FB %u: %s\n", fb_id, strerror(errno));
        if (fb) drmModeFreeFB(fb);
        close(fd);
        return 4;
    }

    int prime_fd = -1;
    if (drmPrimeHandleToFD(fd, fb->handle, O_RDONLY | O_CLOEXEC, &prime_fd) != 0 || prime_fd < 0) {
        fprintf(stderr, "drmPrimeHandleToFD failed: %s\n", strerror(errno));
        drmModeFreeFB(fb);
        close(fd);
        return 5;
    }

    size_t map_size = (size_t)fb->pitch * fb->height;
    void *map = mmap(NULL, map_size, PROT_READ, MAP_SHARED, prime_fd, 0);
    if (map == MAP_FAILED) {
        fprintf(stderr, "mmap prime buffer failed: %s\n", strerror(errno));
        close(prime_fd);
        drmModeFreeFB(fb);
        close(fd);
        return 6;
    }

    uint8_t *ram = malloc(map_size);
    if (!ram) {
        munmap(map, map_size);
        close(prime_fd);
        drmModeFreeFB(fb);
        close(fd);
        return 7;
    }

    struct dma_buf_sync sync_start = { .flags = DMA_BUF_SYNC_START | DMA_BUF_SYNC_READ };
    struct dma_buf_sync sync_end   = { .flags = DMA_BUF_SYNC_END   | DMA_BUF_SYNC_READ };
    ioctl(prime_fd, DMA_BUF_IOCTL_SYNC, &sync_start);

    double t_copy0 = now_ms();
    memcpy(ram, map, map_size);
    double t_copy1 = now_ms();

    ioctl(prime_fd, DMA_BUF_IOCTL_SYNC, &sync_end);

    uint32_t w = fb->width, h = fb->height, pitch = fb->pitch, bpp = fb->bpp;

    /* Release DRM resources immediately before PNG encoding */
    munmap(map, map_size);
    close(prime_fd);
    drmModeFreeFB(fb);
    close(fd);

    int rc = save_rgb_png(out_path, ram, w, h, pitch, bpp);
    free(ram);

    double t_end = now_ms();
    if (rc != 0) {
        fprintf(stderr, "save_rgb_png failed (%d)\n", rc);
        return 8;
    }

    printf("FB %u: %ux%u bpp=%u memcpy=%.1fms total=%.1fms\n",
           fb_id, w, h, bpp, t_copy1 - t_copy0, t_end - t0);
    return 0;
}
