#pragma once

#include <functional>
#include <memory>
#include <string>

// Input-only SDL2 adapter. These IDs match game-window's public gamepad IDs;
// its integration patch asserts the endpoints. No SDL video/event ownership.
class Sdl2GamepadInput {
public:
    enum Button { A, B, X, Y, LB, RB, BACK, START, GUIDE, LEFT_STICK,
                  RIGHT_STICK, DPAD_UP, DPAD_RIGHT, DPAD_DOWN, DPAD_LEFT, BUTTONS };
    enum Axis { LEFT_X, LEFT_Y, RIGHT_X, RIGHT_Y, LEFT_TRIGGER, RIGHT_TRIGGER, AXES };
    struct Callbacks {
        std::function<void(int, bool)> connection;
        std::function<void(int, int, bool)> button;
        std::function<void(int, int, float)> axis;
    };

    explicit Sdl2GamepadInput(Callbacks callbacks);
    ~Sdl2GamepadInput();
    Sdl2GamepadInput(const Sdl2GamepadInput&) = delete;
    Sdl2GamepadInput& operator=(const Sdl2GamepadInput&) = delete;
    bool start(std::string& error);
    void update();
    void setFocused(bool focused);
    std::string library() const;

private:
    struct Impl;
    std::unique_ptr<Impl> impl;
};
