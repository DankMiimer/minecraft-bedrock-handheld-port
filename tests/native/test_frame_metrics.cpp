#include "frame_metrics.h"
#include <cassert>
#include <fstream>
#include <string>

int lines(const char* path) {
    std::ifstream input(path);
    int count = 0;
    std::string line;
    while (std::getline(input, line)) ++count;
    return count;
}

int main(int argc, char** argv) {
    assert(argc == 2);
    setenv("MCPE_FRAME_METRICS", argv[1], 1);
    setenv("MCPE_FRAME_METRICS_LIMIT", "3", 1);
    FrameMetricsState metrics;
    auto start = FrameMetricsState::Clock::now();
    metrics.record(start, start + std::chrono::microseconds(10));
    assert(lines(argv[1]) == 2); // Visible before a crash or destructor.
    for (int i = 1; i < 100; ++i) {
        auto frame = start + std::chrono::milliseconds(i * 20);
        metrics.record(frame, frame + std::chrono::microseconds(10));
    }
    assert(lines(argv[1]) == 4); // Header and exactly three frames.
    assert(metrics.file == nullptr);
    unsetenv("MCPE_FRAME_METRICS");
    FrameMetricsState disabled;
    disabled.record(start, start);
    assert(disabled.file == nullptr);
}
