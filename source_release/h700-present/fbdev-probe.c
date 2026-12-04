#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum {
    EGL_RED_SIZE = 0x3024,
    EGL_GREEN_SIZE = 0x3023,
    EGL_BLUE_SIZE = 0x3022,
    EGL_ALPHA_SIZE = 0x3021,
    EGL_SURFACE_TYPE = 0x3033,
    EGL_RENDERABLE_TYPE = 0x3040,
    EGL_WINDOW_BIT = 4,
    EGL_OPENGL_ES3_BIT = 0x40,
    EGL_NONE = 0x3038,
    EGL_OPENGL_ES_API = 0x30a0,
    EGL_CONTEXT_CLIENT_VERSION = 0x3098,
    GL_COLOR_BUFFER_BIT = 0x4000,
};

struct native_window {
    unsigned short width;
    unsigned short height;
};

struct pan {
    uint32_t yoffset;
    uint32_t virtual_height;
    double started;
    double duration;
};

static dev_t framebuffer_device;
static pthread_mutex_t pan_lock = PTHREAD_MUTEX_INITIALIZER;
static struct pan pans[2048];
static size_t pan_count;
static volatile sig_atomic_t child_pid;
static volatile sig_atomic_t forwarded_signal;

static double seconds(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + ts.tv_nsec * 1e-9;
}

/* Mali calls the normal libc symbol on its display thread. Only observe fb0 panning. */
int ioctl(int fd, unsigned long request, void *data)
{
    struct stat info;
    bool observe = request == FBIOPAN_DISPLAY && data &&
        fstat(fd, &info) == 0 && S_ISCHR(info.st_mode) &&
        info.st_rdev == framebuffer_device;
    double started = observe ? seconds() : 0.0;
    int result = (int)syscall(SYS_ioctl, fd, request, data);
    if (observe && result == 0) {
        const struct fb_var_screeninfo *var = data;
        double elapsed = seconds() - started;
        pthread_mutex_lock(&pan_lock);
        if (pan_count < sizeof(pans) / sizeof(pans[0]))
            pans[pan_count++] = (struct pan){ var->yoffset, var->yres_virtual, started, elapsed };
        pthread_mutex_unlock(&pan_lock);
    }
    return result;
}

static void die(const char *operation)
{
    perror(operation);
    exit(1);
}

static int open_framebuffer(struct fb_var_screeninfo *var, struct fb_fix_screeninfo *fixed)
{
    int fd = open("/dev/fb0", O_RDWR | O_CLOEXEC);
    struct stat info;
    if (fd < 0 || fstat(fd, &info) < 0 ||
        ioctl(fd, FBIOGET_VSCREENINFO, var) < 0 ||
        ioctl(fd, FBIOGET_FSCREENINFO, fixed) < 0)
        die("reading /dev/fb0");
    if (var->xres != 720 || var->yres != 480 || var->bits_per_pixel != 32 || !fixed->line_length) {
        fprintf(stderr, "expected a 720x480 32-bit framebuffer\n");
        exit(1);
    }
    framebuffer_device = info.st_rdev;
    return fd;
}

static void forward_signal(int signal_number)
{
    forwarded_signal = signal_number;
    if (child_pid > 0)
        kill(-(pid_t)child_pid, signal_number);
}

/* Start the driver after the geometry change and restore it after every child exit. */
static int with_pages(unsigned pages, char **command)
{
    struct fb_var_screeninfo original, changed, observed;
    struct fb_fix_screeninfo fixed;
    int fd = open_framebuffer(&original, &fixed);
    if (pages < 2 || pages > 4 ||
        (uint64_t)pages * original.yres * fixed.line_length > fixed.smem_len) {
        fprintf(stderr, "%u pages exceed the supported framebuffer geometry\n", pages);
        close(fd);
        return 1;
    }

    sigset_t stop_signals, previous_mask;
    sigemptyset(&stop_signals);
    sigaddset(&stop_signals, SIGINT);
    sigaddset(&stop_signals, SIGTERM);
    sigaddset(&stop_signals, SIGHUP);
    if (sigprocmask(SIG_BLOCK, &stop_signals, &previous_mask) < 0)
        die("blocking launch signals");
    struct sigaction action = { .sa_handler = forward_signal, .sa_mask = stop_signals };
    sigaction(SIGINT, &action, NULL);
    sigaction(SIGTERM, &action, NULL);
    sigaction(SIGHUP, &action, NULL);

    changed = original;
    changed.yres_virtual = pages * changed.yres;
    changed.xoffset = 0;
    changed.yoffset = 0;
    changed.activate = FB_ACTIVATE_NOW;
    printf("FRAMEBUFFER original=%ux%u virtual=%ux%u stride=%u memory=%u requested_pages=%u\n",
           original.xres, original.yres, original.xres_virtual, original.yres_virtual,
           fixed.line_length, fixed.smem_len, pages);
    fflush(stdout);

    int status = 1;
    if (ioctl(fd, FBIOPUT_VSCREENINFO, &changed) == 0 &&
        ioctl(fd, FBIOGET_VSCREENINFO, &observed) == 0 &&
        observed.yres_virtual == changed.yres_virtual) {
        pid_t pid = fork();
        if (pid == 0) {
            if (setpgid(0, 0) < 0)
                _exit(126);
            signal(SIGINT, SIG_DFL);
            signal(SIGTERM, SIG_DFL);
            signal(SIGHUP, SIG_DFL);
            sigprocmask(SIG_SETMASK, &previous_mask, NULL);
            execvp(command[0], command);
            _exit(127);
        }
        if (pid > 0) {
            setpgid(pid, pid);
            child_pid = pid;
            sigprocmask(SIG_SETMASK, &previous_mask, NULL);
            int wait_status;
            pid_t waited;
            do {
                waited = waitpid(pid, &wait_status, 0);
            } while (waited < 0 && errno == EINTR);
            sigprocmask(SIG_BLOCK, &stop_signals, NULL);
            child_pid = 0;
            if (waited == pid && WIFEXITED(wait_status))
                status = WEXITSTATUS(wait_status);
        }
    } else {
        fputs("the kernel did not accept the requested page count\n", stderr);
    }

    original.activate = FB_ACTIVATE_NOW;
    if (ioctl(fd, FBIOPUT_VSCREENINFO, &original) < 0 ||
        ioctl(fd, FBIOGET_VSCREENINFO, &observed) < 0 ||
        observed.yres_virtual != original.yres_virtual)
        die("restoring framebuffer geometry");
    printf("RESTORED virtual=%ux%u\n", observed.xres_virtual, observed.yres_virtual);
    close(fd);
    sigprocmask(SIG_SETMASK, &previous_mask, NULL);
    return forwarded_signal ? 128 + forwarded_signal : status;
}

static void *symbol(void *library, const char *name)
{
    void *address = dlsym(library, name);
    if (!address) {
        fprintf(stderr, "%s: %s\n", name, dlerror());
        exit(1);
    }
    return address;
}

static int run_probe(unsigned frames, int interval)
{
    if (!frames || frames > 1000 || (interval != 0 && interval != 1))
        return 2;
    struct fb_var_screeninfo var;
    struct fb_fix_screeninfo fixed;
    int fd = open_framebuffer(&var, &fixed);
    printf("PROBE EGL native window=%ux%u virtual_height=%u swap_interval=%d\n",
           var.xres, var.yres, var.yres_virtual, interval);

    void *mali = dlopen("/usr/lib/libmali.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!mali) {
        fprintf(stderr, "loading Mali: %s\n", dlerror());
        return 1;
    }

    void *(*get_display)(void *) = symbol(mali, "eglGetDisplay");
    unsigned (*initialize)(void *, int *, int *) = symbol(mali, "eglInitialize");
    unsigned (*bind_api)(unsigned) = symbol(mali, "eglBindAPI");
    unsigned (*choose_config)(void *, const int *, void **, int, int *) =
        symbol(mali, "eglChooseConfig");
    void *(*create_context)(void *, void *, void *, const int *) =
        symbol(mali, "eglCreateContext");
    void *(*create_window)(void *, void *, void *, const int *) =
        symbol(mali, "eglCreateWindowSurface");
    unsigned (*make_current)(void *, void *, void *, void *) =
        symbol(mali, "eglMakeCurrent");
    unsigned (*swap_interval)(void *, int) = symbol(mali, "eglSwapInterval");
    unsigned (*swap)(void *, void *) = symbol(mali, "eglSwapBuffers");
    unsigned (*destroy_surface)(void *, void *) = symbol(mali, "eglDestroySurface");
    unsigned (*destroy_context)(void *, void *) = symbol(mali, "eglDestroyContext");
    unsigned (*terminate)(void *) = symbol(mali, "eglTerminate");
    int (*get_error)(void) = symbol(mali, "eglGetError");
    void (*clear_color)(float, float, float, float) = symbol(mali, "glClearColor");
    void (*clear)(unsigned) = symbol(mali, "glClear");
    void (*finish)(void) = symbol(mali, "glFinish");

    void *display = get_display(NULL);
    void *config = NULL;
    const int attributes[] = {
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
        EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_NONE,
    };
    const int context_attributes[] = { EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE };
    int count = 0, major = 0, minor = 0;
    if (!display || !initialize(display, &major, &minor) || !bind_api(EGL_OPENGL_ES_API) ||
        !choose_config(display, attributes, &config, 1, &count) || count != 1) {
        fprintf(stderr, "EGL display/config failed: %#x\n", get_error());
        return 1;
    }

    struct native_window native = { var.xres, var.yres };
    void *surface = create_window(display, config, &native, NULL);
    void *context = create_context(display, config, NULL, context_attributes);
    if (!surface || !context || !make_current(display, surface, surface, context) ||
        !swap_interval(display, interval)) {
        fprintf(stderr, "EGL window/context failed: %#x\n", get_error());
        return 1;
    }

    double start = seconds();
    unsigned frame = 0;
    for (; frame < frames; frame++) {
        clear_color((float)(frame % 64) / 127.0f, 0.14f, 0.2f, 1.0f);
        clear(GL_COLOR_BUFFER_BIT);
        if (!swap(display, surface)) {
            fprintf(stderr, "swap failed on frame %u: %#x\n", frame, get_error());
            break;
        }
    }
    finish();
    make_current(display, NULL, NULL, NULL);
    destroy_context(display, context);
    destroy_surface(display, surface);
    terminate(display);
    double elapsed = seconds() - start;
    printf("EGL %d.%d swaps=%u seconds=%.6f fps=%.2f pans=%zu\n",
           major, minor, frame, elapsed, frame / elapsed, pan_count);
    for (size_t i = 0; i < pan_count; i++) {
        const struct pan *pan = &pans[i];
        printf("PAN,%zu,%u,%u,%.6f,%.3f\n",
               i, pan->yoffset, pan->virtual_height, pan->started - start, pan->duration * 1000.0);
    }
    close(fd);
    return frame == frames && pan_count ? 0 : 1;
}

int main(int argc, char **argv)
{
    if (argc >= 4 && strcmp(argv[1], "--with-pages") == 0)
        return with_pages((unsigned)strtoul(argv[2], NULL, 10), &argv[3]);
    if (argc == 4 && strcmp(argv[1], "--measure") == 0)
        return run_probe((unsigned)strtoul(argv[2], NULL, 10), atoi(argv[3]));
    fprintf(stderr, "usage: %s --measure FRAMES INTERVAL | --with-pages PAGES COMMAND...\n", argv[0]);
    return 2;
}
