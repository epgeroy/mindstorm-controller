#pragma once

#include "drive.hpp"

#include <chrono>
#include <sstream>

struct Status {
    Input input;
    bool ready;
    Motors motors;

    std::string json(bool left) const {
        std::ostringstream out;
        out << "{\"state\":\"" << (!ready ? "locked" : input.held ? "active" : "ready")
            << "\",\"side\":\"" << (left ? "left" : "right")
            << "\",\"x\":" << input.x << ",\"y\":" << input.y
            << std::boolalpha << ",\"held\":" << input.held << ",\"button\":" << input.button
            << ",\"a\":" << input.a << ",\"b\":" << input.b
            << ",\"motors\":[" << motors[0] << ',' << motors[1] << ',' << motors[2] << ',' << motors[3]
            << "]}";
        return out.str();
    }
};

// A live controller only publishes a new state after the corresponding EV3 reply.
template<class Brick>
class Control {
    using Clock = std::chrono::steady_clock;
    static constexpr auto heartbeat = std::chrono::milliseconds(500);
    Drive drive;
    std::string ports;
    Brick *brick = nullptr;
    bool moving = false;
    Clock::time_point next_check;

public:
    void start(const Drive &config, Brick *target, Clock::time_point now = Clock::now()) {
        drive = config;
        drive.ready = false;
        ports = drive.mapping.ports();
        brick = target;
        brake();
        next_check = now + heartbeat;
    }

    void brake() {
        if (brick)
            brick->drive(ports, {});
        moving = false;
    }

    Status update(Input input, Clock::time_point now = Clock::now()) {
        auto motors = drive.update(input);
        bool motion = motors != Motors{};
        if (brick && (motion || moving || now >= next_check)) {
            brick->drive(ports, motors);
            next_check = now + heartbeat;
        }
        moving = motion;
        return {input, drive.ready, motors};
    }

    const std::string &wheels() const { return drive.mapping.wheels; }
};
