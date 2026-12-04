#pragma once

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <sys/resource.h>

// Bounded diagnostics, disabled unless a path is explicitly supplied. Callers
// use tmpfs; flush the first row promptly so a watchdog can observe readiness.
struct FrameMetricsState {
    using Clock = std::chrono::steady_clock;
    bool initialized = false;
    FILE* file = nullptr;
    Clock::time_point firstFrame, previousFrame, lastFlush;
    unsigned long long frame = 0;
    unsigned long long limit = 3600;

    ~FrameMetricsState() { if (file) std::fclose(file); }

    void record(Clock::time_point frameStart, Clock::time_point swapEnd) {
        if (!initialized) {
            initialized = true;
            const char* limitText = std::getenv("MCPE_FRAME_METRICS_LIMIT");
            if (limitText && *limitText) {
                char* end = nullptr;
                auto requested = std::strtoull(limitText, &end, 10);
                if (end && !*end && requested > 0 && requested <= 36000) limit = requested;
            }
            const char* path = std::getenv("MCPE_FRAME_METRICS");
            if (path && *path) {
                file = std::fopen(path, "w");
                if (file) {
                    std::setvbuf(file, nullptr, _IOFBF, 64 * 1024);
                    std::fputs("frame,epoch_us,elapsed_us,frame_us,swap_us,user_us,system_us,minflt,majflt,nvcsw,nivcsw,maxrss_kb\n", file);
                    std::fprintf(stderr, "FrameMetrics: recording at most %llu frames to %s\n", limit, path);
                } else std::fprintf(stderr, "FrameMetrics: cannot open %s\n", path);
            }
            firstFrame = previousFrame = lastFlush = frameStart;
        }
        if (!file) return;
        auto elapsed = std::chrono::duration_cast<std::chrono::microseconds>(frameStart - firstFrame).count();
        auto interval = std::chrono::duration_cast<std::chrono::microseconds>(frameStart - previousFrame).count();
        auto swap = std::chrono::duration_cast<std::chrono::microseconds>(swapEnd - frameStart).count();
        auto epoch = std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::system_clock::now().time_since_epoch()).count();
        rusage usage{};
        getrusage(RUSAGE_SELF, &usage);
        auto user = static_cast<long long>(usage.ru_utime.tv_sec) * 1000000LL + usage.ru_utime.tv_usec;
        auto system = static_cast<long long>(usage.ru_stime.tv_sec) * 1000000LL + usage.ru_stime.tv_usec;
        std::fprintf(file, "%llu,%lld,%lld,%lld,%lld,%lld,%lld,%ld,%ld,%ld,%ld,%ld\n",
                     frame, static_cast<long long>(epoch), static_cast<long long>(elapsed),
                     static_cast<long long>(frame ? interval : 0), static_cast<long long>(swap),
                     user, system, usage.ru_minflt, usage.ru_majflt, usage.ru_nvcsw, usage.ru_nivcsw, usage.ru_maxrss);
        previousFrame = frameStart;
        ++frame;
        if (frame == 1 || swapEnd - lastFlush >= std::chrono::seconds(1)) {
            std::fflush(file);
            lastFlush = swapEnd;
        }
        if (frame >= limit) { std::fclose(file); file = nullptr; }
    }
};
