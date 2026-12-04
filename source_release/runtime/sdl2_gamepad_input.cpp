#include "sdl2_gamepad_input.h"

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>
#include <fstream>
#include <map>
#include <sstream>
#include <utility>

// SDL2's stable Linux C ABI, restricted to opaque handles and scalar values.
// Resolve the host library at runtime; never bundle or link a replacement SDL2.
struct Sdl2GamepadInput::Impl {
    struct Controller;
    struct Joystick;
    void* libraryHandle = nullptr;
    bool initialized = false;
    bool focused = true;
    Callbacks sink;
    std::string libraryPath;
    int (*init)(uint32_t) = nullptr;
    void (*quit)(uint32_t) = nullptr;
    const char* (*error)() = nullptr;
    void (*pump)() = nullptr;
    void (*updateControllers)() = nullptr;
    int (*count)() = nullptr;
    int (*isController)(int) = nullptr;
    int32_t (*deviceId)(int) = nullptr;
    Controller* (*open)(int) = nullptr;
    void (*close)(Controller*) = nullptr;
    uint8_t (*button)(Controller*, int) = nullptr;
    int16_t (*axis)(Controller*, int) = nullptr;
    int (*addMapping)(const char*) = nullptr;
    const char* (*name)(Controller*) = nullptr;
    char* (*mapping)(Controller*) = nullptr;
    void (*freeMemory)(void*) = nullptr;
    // SDL_INIT_GAMECONTROLLER implies JOYSTICK and EVENTS, never VIDEO.
    static constexpr uint32_t subsystem = 0x00002000;
    struct Pad {
        Controller* handle = nullptr;
        std::array<bool, BUTTONS> buttons{};
        std::array<float, AXES> axes{};
    };
    std::map<int, Pad> pads;

    explicit Impl(Callbacks callbacks) : sink(std::move(callbacks)) {}
    ~Impl() {
        for (auto& pad : pads) {
            neutralize(pad.first, pad.second);
            if (sink.connection) sink.connection(pad.first, false);
            close(pad.second.handle);
        }
        if (initialized) quit(subsystem);
        if (libraryHandle) dlclose(libraryHandle);
    }
    template<typename T> bool resolve(T& fn, const char* symbol, std::string& failure) {
        fn = reinterpret_cast<T>(dlsym(libraryHandle, symbol));
        if (fn) return true;
        failure = std::string("host SDL2 lacks ") + symbol;
        return false;
    }
    void neutralize(int id, Pad& pad) {
        for (int b = 0; b < BUTTONS; ++b) {
            if (pad.buttons[b] && sink.button) sink.button(id, b, false);
            pad.buttons[b] = false;
        }
        for (int a = 0; a < AXES; ++a) {
            if (pad.axes[a] != 0 && sink.axis) sink.axis(id, a, 0);
            pad.axes[a] = 0;
        }
    }
    void loadMappings(std::istream& input) {
        std::string line;
        while (std::getline(input, line)) {
            if (!line.empty() && line.back() == '\r') line.pop_back();
            if (line.empty() || line[0] == '#') continue;
            if (addMapping(line.c_str()) < 0)
                std::fprintf(stderr, "SDL_INPUT invalid mapping: %s\n", error());
        }
    }
    bool start(std::string& failure) {
        if (initialized) return true;
        // A failed start is terminal for this adapter instance.
        if (libraryHandle) { failure = "SDL2 input initialization already failed"; return false; }
        const char* overridePath = std::getenv("GAMEWINDOW_SDL2_LIBRARY");
        libraryHandle = dlopen(overridePath && *overridePath ? overridePath : "libSDL2-2.0.so.0", RTLD_NOW | RTLD_LOCAL);
        if (!libraryHandle) { const char* e = dlerror(); failure = e ? e : "cannot load host SDL2"; return false; }
#define SDL_INPUT_SYMBOL(field, symbol) if (!resolve(field, symbol, failure)) return false
        SDL_INPUT_SYMBOL(init, "SDL_InitSubSystem");
        SDL_INPUT_SYMBOL(quit, "SDL_QuitSubSystem");
        SDL_INPUT_SYMBOL(error, "SDL_GetError");
        SDL_INPUT_SYMBOL(pump, "SDL_PumpEvents");
        SDL_INPUT_SYMBOL(updateControllers, "SDL_GameControllerUpdate");
        SDL_INPUT_SYMBOL(count, "SDL_NumJoysticks");
        SDL_INPUT_SYMBOL(isController, "SDL_IsGameController");
        SDL_INPUT_SYMBOL(deviceId, "SDL_JoystickGetDeviceInstanceID");
        SDL_INPUT_SYMBOL(open, "SDL_GameControllerOpen");
        SDL_INPUT_SYMBOL(close, "SDL_GameControllerClose");
        SDL_INPUT_SYMBOL(button, "SDL_GameControllerGetButton");
        SDL_INPUT_SYMBOL(axis, "SDL_GameControllerGetAxis");
        SDL_INPUT_SYMBOL(addMapping, "SDL_GameControllerAddMapping");
        SDL_INPUT_SYMBOL(name, "SDL_GameControllerName");
        SDL_INPUT_SYMBOL(mapping, "SDL_GameControllerMapping");
        SDL_INPUT_SYMBOL(freeMemory, "SDL_free");
#undef SDL_INPUT_SYMBOL
        if (init(subsystem) != 0) { failure = error(); return false; }
        initialized = true;
        Dl_info info{};
        if (dladdr(reinterpret_cast<void*>(init), &info) && info.dli_fname) libraryPath = info.dli_fname;
        const char* file = std::getenv("SDL_GAMECONTROLLERCONFIG_FILE");
        if (file && *file) { std::ifstream input(file); loadMappings(input); }
        const char* config = std::getenv("SDL_GAMECONTROLLERCONFIG");
        if (config) { std::istringstream input(config); loadMappings(input); }
        std::fprintf(stderr, "SDL_INPUT backend=sdl2 library=%s video_requested=0 event_consumption=0\n", libraryPath.c_str());
        return true;
    }
    void update() {
        if (!initialized) return;
        // Pump without removing any events; Crusty retains its window/input
        // queue. Poll controller state so another SDL consumer cannot steal it.
        pump();
        updateControllers();
        std::map<int, int> present;
        for (int index = 0, total = count(); index < total; ++index) {
            int id = deviceId(index);
            if (id >= 0 && isController(index)) present[id] = index;
        }
        for (auto it = pads.begin(); it != pads.end();) {
            if (present.count(it->first)) { ++it; continue; }
            neutralize(it->first, it->second);
            if (sink.connection) sink.connection(it->first, false);
            close(it->second.handle);
            it = pads.erase(it);
        }
        for (const auto& device : present) {
            if (pads.count(device.first)) continue;
            Controller* handle = open(device.second);
            if (!handle) continue;
            Pad& pad = pads[device.first];
            pad.handle = handle;
            if (sink.connection) sink.connection(device.first, true);
            const char* padName = name(handle);
            std::fprintf(stderr, "SDL_INPUT connected id=%d name=%.160s\n", device.first, padName ? padName : "unknown");
            char* effective = mapping(handle);
            if (effective) {
                std::fprintf(stderr, "SDL_INPUT mapping id=%d %.2048s\n", device.first, effective);
                freeMemory(effective);
            }
        }
        // SDL2 uses a different button order from game-window.
        static const int sdlButtons[BUTTONS] = {0, 1, 2, 3, 9, 10, 4, 6, 5, 7, 8, 11, 14, 12, 13};
        for (auto& device : pads) {
            if (!focused) continue;
            const int id = device.first;
            Pad& pad = device.second;
            for (int b = 0; b < BUTTONS; ++b) {
                bool value = button(pad.handle, sdlButtons[b]) != 0;
                if (value != pad.buttons[b] && sink.button) sink.button(id, b, value);
                pad.buttons[b] = value;
            }
            for (int a = 0; a < AXES; ++a) {
                int16_t raw = axis(pad.handle, a);
                float value = raw < 0 ? raw / 32768.0f : raw / 32767.0f;
                if (a >= LEFT_TRIGGER) value = std::max(0.0f, value);
                if (value != pad.axes[a] && sink.axis) sink.axis(id, a, value);
                pad.axes[a] = value;
            }
        }
    }
};

Sdl2GamepadInput::Sdl2GamepadInput(Callbacks callbacks) : impl(new Impl(std::move(callbacks))) {}
Sdl2GamepadInput::~Sdl2GamepadInput() = default;
bool Sdl2GamepadInput::start(std::string& error) { return impl->start(error); }
void Sdl2GamepadInput::update() { impl->update(); }
void Sdl2GamepadInput::setFocused(bool focused) {
    if (impl->focused && !focused)
        for (auto& pad : impl->pads) impl->neutralize(pad.first, pad.second);
    impl->focused = focused;
}
std::string Sdl2GamepadInput::library() const { return impl->libraryPath; }
