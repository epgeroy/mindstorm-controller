#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

struct Input {
    double x = 0, y = 0; // evdev convention: right and down are positive
    bool held = false, button = false;
    bool a = false, b = false; // right Joy-Con face buttons
};

using Motors = std::array<int, 4>; // A, B, C, D

struct Mapping {
    std::string wheels = "BC"; // empty for independent axes
    char x = 0, y = 0, button = 0; // zero means off

    std::string ports() const {
        std::string enabled = wheels;
        for (char port : {x, y, button})
            if (port)
                enabled += port;
        for (char port : enabled)
            if (port < 'A' || port > 'D' || std::count(enabled.begin(), enabled.end(), port) != 1)
                throw std::invalid_argument("Each enabled output needs a different motor port A-D.");
        return enabled;
    }
};

struct Drive {
    Mapping mapping;
    int limit = 35;
    bool invert_left = false, invert_right = false, invert_button = false;
    bool ready = false;

    static double axis(double value) {
        constexpr double dead_zone = 0.15;
        double magnitude = (std::abs(value) - dead_zone) / (1 - dead_zone);
        return std::copysign(std::clamp(magnitude, 0.0, 1.0), value);
    }

    Motors update(Input input) {
        double turn = axis(input.x), forward = -axis(input.y);
        const bool close = input.a || input.button;
        const bool open = input.b;
        // Opposing commands brake, but neither counts as neutral at startup.
        if (!input.held && turn == 0 && forward == 0 && !(mapping.button && (close || open)))
            ready = true;
        if (!ready || !input.held)
            return {};

        Motors motors{};
        if (mapping.wheels.empty()) {
            if (mapping.x)
                motors[mapping.x - 'A'] = std::lround(turn * limit);
            if (mapping.y)
                motors[mapping.y - 'A'] = std::lround(forward * limit);
        } else {
            double scale = limit / std::max(1.0, std::abs(forward) + std::abs(turn));
            int left = std::lround((forward + turn) * scale);
            int right = std::lround((forward - turn) * scale);
            motors[mapping.wheels[0] - 'A'] = invert_left ? -left : left;
            motors[mapping.wheels[1] - 'A'] = invert_right ? -right : right;
        }
        if (mapping.button && close != open)
            motors[mapping.button - 'A'] = close != invert_button ? limit : -limit;
        return motors;
    }
};

using Packet = std::vector<uint8_t>;

// Stock EV3 direct command: length, counter, reply requested, no VM memory.
inline Packet command(uint16_t counter, std::string_view ports, const Motors &motors) {
    Packet bytes{0, 0, uint8_t(counter), uint8_t(counter >> 8), 0, 0, 0};
    if (ports.empty())
        bytes.push_back(0x01); // opNOP: still require a reply with every output off
    for (char port : ports) {
        int speed = motors[port - 'A'];
        uint8_t mask = 1 << (port - 'A');
        if (speed == 0) {
            bytes.insert(bytes.end(), {0xa3, 0, mask, 1}); // OUTPUT_STOP, brake
        } else {
            // OUTPUT_TIME_SPEED: signed LC1 speed, no ramps, 250 ms (LC2),
            // brake at expiry. The brick stops even if the bridge disappears.
            bytes.insert(bytes.end(), {0xaf, 0, mask, 0x81, uint8_t(speed),
                                      0, 0x82, 250, 0, 0, 1});
        }
    }
    bytes[0] = bytes.size() - 2;
    return bytes;
}
