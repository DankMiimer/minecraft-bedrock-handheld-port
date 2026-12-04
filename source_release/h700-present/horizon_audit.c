#define _GNU_SOURCE
#include <link.h>
#include <linux/fb.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "fbdev.h"

extern int horizon_fb_ioctl(int, unsigned long, ...);

static unsigned (*egl_initialize)(void *, int *, int *);
static unsigned (*egl_swap)(void *, void *);
static void *(*egl_create_window)(void *, void *, void *, const int *);
static unsigned (*egl_destroy_surface)(void *, void *);
static int (*mali_ioctl)(int, unsigned long, ...);
static pthread_once_t setup_once = PTHREAD_ONCE_INIT;
static bool active;
static struct timespec last_report;

static void setup(void)
{
    const char *enable = getenv("HORIZON_TEST_FB_FLIPS");
    if (!enable || strcmp(enable, "1") != 0 || !egl_swap || !egl_create_window || !egl_destroy_surface)
        return;
    fbdev_setup();
    active = true;
    clock_gettime(CLOCK_MONOTONIC, &last_report);
}

static unsigned initialize(void *display, int *major, int *minor)
{
    pthread_once(&setup_once, setup);
    return egl_initialize(display, major, minor);
}

static void *create_window(void *display, void *config, void *window, const int *attributes)
{
    if (active)
        fbdev_new_window(720, 480);
    return egl_create_window(display, config, window, attributes);
}

static unsigned destroy_surface(void *display, void *surface)
{
    if (active)
        fbdev_new_window(720, 480);
    return egl_destroy_surface(display, surface);
}

static unsigned swap(void *display, void *surface)
{
    if (!active)
        return egl_swap(display, surface);
    fbdev_swap();
    unsigned result = egl_swap(display, surface);
    fbdev_swap_done(result != 0);
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    double elapsed = (now.tv_sec - last_report.tv_sec) + (now.tv_nsec - last_report.tv_nsec) * 1e-9;
    if (elapsed >= 10.0) {
        double average, maximum, waited, queue;
        int count = fbdev_take_stats(&average, &maximum, &waited, &queue);
        fprintf(stderr, "[horizon-flips] %.2f flips/s, count %d, swap-to-flip mean %.2f ms max %.2f ms, gate wait %.2f ms/frame\n",
                count / elapsed, count, average, maximum, count ? waited / count : 0.0);
        last_report = now;
    }
    return result;
}

static int framebuffer_ioctl(int fd, unsigned long request, ...)
{
    va_list arguments;
    va_start(arguments, request);
    void *data = va_arg(arguments, void *);
    va_end(arguments);
    if (active && (request == FBIOPAN_DISPLAY || request == FBIOGET_VSCREENINFO))
        return horizon_fb_ioctl(fd, request, data);
    return mali_ioctl(fd, request, data);
}

unsigned int la_version(unsigned int version)
{
    return version < LAV_CURRENT ? 0 : LAV_CURRENT;
}

unsigned int la_objopen(struct link_map *map, Lmid_t namespace_id, uintptr_t *cookie)
{
    *cookie = (uintptr_t)map;
    return namespace_id == LM_ID_BASE ? LA_FLG_BINDTO | LA_FLG_BINDFROM : 0;
}

uintptr_t la_symbind64(Elf64_Sym *symbol, unsigned index, uintptr_t *reference,
                       uintptr_t *definition, unsigned *flags, const char *name)
{
    (void)index;
    struct link_map *caller = (void *)*reference;
    struct link_map *provider = (void *)*definition;
    uintptr_t address = symbol->st_value;
    *flags |= LA_SYMB_NOPLTENTER | LA_SYMB_NOPLTEXIT;
    if (strstr(caller->l_name, "libmali") && strcmp(name, "ioctl") == 0) {
        mali_ioctl = (void *)address;
        return (uintptr_t)framebuffer_ioctl;
    }
    if (caller->l_name[0] || !(strstr(provider->l_name, "libEGL") || strstr(provider->l_name, "crusty")))
        return address;
    if (strcmp(name, "eglInitialize") == 0) {
        egl_initialize = (void *)address;
        return (uintptr_t)initialize;
    }
    if (strcmp(name, "eglCreateWindowSurface") == 0) {
        egl_create_window = (void *)address;
        return (uintptr_t)create_window;
    }
    if (strcmp(name, "eglDestroySurface") == 0) {
        egl_destroy_surface = (void *)address;
        return (uintptr_t)destroy_surface;
    }
    if (strcmp(name, "eglSwapBuffers") == 0) {
        egl_swap = (void *)address;
        return (uintptr_t)swap;
    }
    return address;
}
