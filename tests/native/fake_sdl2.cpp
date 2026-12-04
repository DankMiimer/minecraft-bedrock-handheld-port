// Controlled SDL2 C ABI used to verify adapter lifecycle and state translation.
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

struct Pad { bool present = false; uint8_t buttons[15]{}; int16_t axes[6]{}; };
static Pad pads[2];
static int initFlags, quitFlags, opens, closes;
static std::vector<std::string> mappings;
extern "C" {
int SDL_InitSubSystem(uint32_t flags) { initFlags = flags; return 0; }
void SDL_QuitSubSystem(uint32_t flags) { quitFlags = flags; }
const char* SDL_GetError() { return "fake SDL error"; }
void SDL_PumpEvents() {}
void SDL_GameControllerUpdate() {}
int SDL_NumJoysticks() { return 2; }
int SDL_IsGameController(int index) { return index >= 0 && index < 2 && pads[index].present; }
int32_t SDL_JoystickGetDeviceInstanceID(int index) { return 100 + index; }
Pad* SDL_GameControllerOpen(int index) { ++opens; return &pads[index]; }
void SDL_GameControllerClose(Pad*) { ++closes; }
uint8_t SDL_GameControllerGetButton(Pad* pad, int button) { return pad->buttons[button]; }
int16_t SDL_GameControllerGetAxis(Pad* pad, int axis) { return pad->axes[axis]; }
int SDL_GameControllerAddMapping(const char* mapping) { mappings.emplace_back(mapping); return 1; }
const char* SDL_GameControllerName(Pad*) { return "fake pad"; }
char* SDL_GameControllerMapping(Pad*) { return strdup("00000000000000000000000000000000,fake pad,a:b0,"); }
void SDL_free(void* pointer) { free(pointer); }
void fake_present(int index, int present) { pads[index].present = present; }
void fake_button(int index, int button, int value) { pads[index].buttons[button] = value; }
void fake_axis(int index, int axis, int value) { pads[index].axes[axis] = value; }
int fake_value(int key) {
    switch (key) {
        case 0: return initFlags;
        case 1: return quitFlags;
        case 2: return opens;
        case 3: return closes;
        case 4: return mappings.size();
    }
    return -1;
}
const char* fake_mapping(int index) { return mappings.at(index).c_str(); }
}
