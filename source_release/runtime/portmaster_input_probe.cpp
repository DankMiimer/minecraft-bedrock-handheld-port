#include "sdl2_gamepad_input.h"
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <thread>

int main(int argc, char** argv) {
    double seconds = 8;
    if (argc == 3 && std::string(argv[1]) == "--seconds") {
        char* end = nullptr;
        seconds = std::strtod(argv[2], &end);
        if (!end || *end || !std::isfinite(seconds) || seconds < 0 || seconds > 60) return 2;
    } else if (argc != 1) return 2;
    Sdl2GamepadInput::Callbacks callbacks;
    callbacks.connection = [](int id, bool connected) {
        std::printf("semantic connection id=%d connected=%d\n", id, connected);
    };
    callbacks.button = [](int id, int button, bool pressed) {
        std::printf("semantic button id=%d button=%d pressed=%d\n", id, button, pressed);
    };
    callbacks.axis = [](int id, int axis, float value) {
        std::printf("semantic axis id=%d axis=%d value=%.4f\n", id, axis, value);
    };
    Sdl2GamepadInput input(callbacks);
    std::string error;
    if (!input.start(error)) { std::fprintf(stderr, "SDL input probe: %s\n", error.c_str()); return 1; }
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds((int)(seconds * 1000));
    do {
        input.update();
        std::this_thread::sleep_for(std::chrono::milliseconds(16));
    } while (std::chrono::steady_clock::now() < deadline);
    std::puts("Semantic SDL probe completed; game actions and physical labels are not verified.");
    return 0;
}
