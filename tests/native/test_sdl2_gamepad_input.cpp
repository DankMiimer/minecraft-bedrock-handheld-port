#include "sdl2_gamepad_input.h"
#include <cassert>
#include <cstdlib>
#include <dlfcn.h>
#include <map>
#include <tuple>

int main(int argc, char** argv) {
    assert(argc == 2);
    setenv("GAMEWINDOW_SDL2_LIBRARY", argv[1], 1);
    setenv("SDL_GAMECONTROLLERCONFIG", "first,map,a:b0,\nsecond,map,b:b1,", 1);
    unsetenv("SDL_GAMECONTROLLERCONFIG_FILE");
    void* library = dlopen(argv[1], RTLD_NOW);
    assert(library);
    auto present = reinterpret_cast<void (*)(int, int)>(dlsym(library, "fake_present"));
    auto button = reinterpret_cast<void (*)(int, int, int)>(dlsym(library, "fake_button"));
    auto axis = reinterpret_cast<void (*)(int, int, int)>(dlsym(library, "fake_axis"));
    auto value = reinterpret_cast<int (*)(int)>(dlsym(library, "fake_value"));
    auto mapping = reinterpret_cast<const char* (*)(int)>(dlsym(library, "fake_mapping"));
    std::map<int, bool> connected;
    std::map<std::pair<int, int>, bool> buttons;
    std::map<std::pair<int, int>, float> axes;
    int changes = 0;
    Sdl2GamepadInput::Callbacks callbacks;
    callbacks.connection = [&](int id, bool state) { connected[id] = state; ++changes; };
    callbacks.button = [&](int id, int b, bool state) { buttons[{id, b}] = state; ++changes; };
    callbacks.axis = [&](int id, int a, float state) { axes[{id, a}] = state; ++changes; };
    {
        Sdl2GamepadInput input(callbacks);
        std::string error;
        assert(input.start(error));
        assert(input.start(error));
        assert(value(0) == 0x2000); // Never SDL_INIT_VIDEO.
        assert(value(4) == 2 && std::string(mapping(1)) == "second,map,b:b1,");
        assert(!input.library().empty());
        present(0, 1); present(1, 1);
        input.update();
        assert(connected[100] && connected[101] && value(2) == 2);
        button(0, 9, 1); // SDL LEFTSHOULDER -> game-window LB.
        button(1, 14, 1); // SDL DPAD_RIGHT -> game-window DPAD_RIGHT.
        axis(0, 0, -32768); axis(1, 0, 32767);
        axis(0, 4, -100); axis(1, 5, 32767);
        input.update();
        assert((buttons[{100, Sdl2GamepadInput::LB}]));
        assert((buttons[{101, Sdl2GamepadInput::DPAD_RIGHT}]));
        assert((axes[{100, 0}] == -1 && axes[{101, 0}] == 1));
        assert((axes[{100, 4}] == 0 && axes[{101, 5}] == 1));
        int before = changes;
        input.update();
        assert(before == changes); // Holds do not become repeats.
        input.setFocused(false);
        assert((!buttons[{100, Sdl2GamepadInput::LB}] && axes[{100, 0}] == 0));
        before = changes;
        input.update();
        assert(before == changes);
        input.setFocused(true);
        input.update();
        assert((buttons[{100, Sdl2GamepadInput::LB}]));
        present(0, 0);
        input.update();
        assert(!connected[100] && connected[101]);
        assert((!buttons[{100, Sdl2GamepadInput::LB}] && axes[{100, 0}] == 0));
        assert(value(3) == 1);
        present(0, 1);
        input.update();
        assert(connected[100] && value(2) == 3);
    }
    assert(!connected[100] && !connected[101]);
    assert((axes[{101, 0}] == 0 && !buttons[{101, Sdl2GamepadInput::DPAD_RIGHT}]));
    assert(value(3) == 3 && value(1) == 0x2000);
    dlclose(library);
    setenv("GAMEWINDOW_SDL2_LIBRARY", "/nonexistent/SDL2.so", 1);
    Sdl2GamepadInput unavailable(callbacks);
    std::string error;
    assert(!unavailable.start(error) && !error.empty());
}
