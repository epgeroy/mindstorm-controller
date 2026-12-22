#pragma once

#include "ev3.hpp"

#include <charconv>

struct Target {
    std::string name = "dry-run";
    bdaddr_t address{};
    std::string id;

    static Target bluetooth(const std::string &mac) {
        Target target;
        if (str2ba(mac.c_str(), &target.address) != 0)
            throw std::invalid_argument("Expected an EV3 Bluetooth address like 00:16:53:01:02:03.");
        target.name = mac;
        target.id = brick_id(mac);
        return target;
    }

    static Target paired(const std::string &value) {
        if (!value.starts_with("usb:"))
            return bluetooth(value);
        auto serial = brick_id(value.substr(4));
        if (serial.empty())
            throw std::invalid_argument("Specify a USB serial from --list-usb after usb:.");
        return {value, {}, serial};
    }
};

struct Options {
    std::string side, device;
    bool dual = false, session = false;
    std::array<Target, 2> targets;
    Drive drive;
};

inline char motor_port(const std::string &text) {
    if (text == "off")
        return 0;
    if (text.size() != 1 || text[0] < 'A' || text[0] > 'D')
        throw std::invalid_argument("Expected a motor port A-D or off.");
    return text[0];
}

inline Options parse(int argc, const char *const *argv) {
    Options opts;
    auto &mapping = opts.drive.mapping;
    bool mode_set = false, wheels = false, x = false, y = false, button = false;
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto has_value = [&] { return i + 1 < argc && argv[i + 1][0] != '-'; };
        auto value = [&]() -> std::string {
            if (!has_value())
                throw std::invalid_argument("Missing value for " + arg);
            return argv[++i];
        };
        auto once = [&](bool &seen) {
            if (seen)
                throw std::invalid_argument("Repeated option " + arg);
            seen = true;
        };
        if (arg == "--bluetooth" || arg == "--usb" || arg == "--dry-run" || arg == "--dual") {
            if (mode_set)
                throw std::invalid_argument("Choose only one connection mode.");
            mode_set = true;
            if (arg == "--dual") {
                opts.dual = true;
                if (has_value()) {
                    for (auto &target : opts.targets)
                        target = Target::paired(value());
                    if (opts.targets[0].id == opts.targets[1].id)
                        throw std::invalid_argument("Each Joy-Con needs a different EV3.");
                } else if (i + 1 < argc && std::string_view(argv[i + 1]) == "--dry-run") {
                    ++i;
                }
            } else if (arg == "--bluetooth") {
                opts.targets[0] = Target::bluetooth(value());
            } else if (arg == "--usb") {
                opts.targets[0] = has_value() ? Target::paired("usb:" + value()) : Target{"usb:", {}, {}};
            }
        } else if (arg == "--session") {
            once(opts.session);
        } else if (arg == "--device") {
            if (!opts.device.empty())
                throw std::invalid_argument("Choose only one Joy-Con per session.");
            auto mac = value();
            if (bachk(mac.c_str()) != 0)
                throw std::invalid_argument("Expected a Joy-Con Bluetooth address after --device.");
            opts.device = brick_id(mac);
        } else if (arg == "--joycon") {
            opts.side = value();
            if (opts.side != "left" && opts.side != "right")
                throw std::invalid_argument("Use --joycon left or --joycon right.");
        } else if (arg == "--ports") {
            once(wheels);
            mapping.wheels = value();
            if (mapping.wheels.size() != 2)
                throw std::invalid_argument("Choose two different motor ports A-D, e.g. --ports BC.");
        } else if (arg == "--x-port") {
            once(x);
            mapping.x = motor_port(value());
        } else if (arg == "--y-port") {
            once(y);
            mapping.y = motor_port(value());
        } else if (arg == "--button-port") {
            once(button);
            mapping.button = motor_port(value());
        } else if (arg == "--invert-button") {
            once(opts.drive.invert_button);
        } else if (arg == "--speed") {
            auto text = value();
            auto end = text.data() + text.size();
            auto result = std::from_chars(text.data(), end, opts.drive.limit);
            if (result.ec != std::errc{} || result.ptr != end ||
                opts.drive.limit < 1 || opts.drive.limit > 100)
                throw std::invalid_argument("Speed must be an integer from 1 to 100.");
        } else if (arg == "--invert-left") {
            opts.drive.invert_left = true;
        } else if (arg == "--invert-right") {
            opts.drive.invert_right = true;
        } else {
            throw std::invalid_argument("Unknown option " + arg + ". Try --help.");
        }
    }
    if (opts.dual && (!opts.side.empty() || !opts.device.empty()))
        throw std::invalid_argument("--dual uses both Joy-Cons; omit --joycon and --device.");
    if (!opts.device.empty() && !opts.side.empty())
        throw std::invalid_argument("Choose --device or --joycon.");
    if (opts.session && (opts.device.empty() || !mode_set || opts.dual || opts.targets[0].name.starts_with("usb:")))
        throw std::invalid_argument("--session requires --device MAC and either --bluetooth MAC or --dry-run.");
    if (opts.session && opts.targets[0].id == opts.device)
        throw std::invalid_argument("The Joy-Con and EV3 need different Bluetooth addresses.");
    if (!opts.session && (x || y || button))
        throw std::invalid_argument("Individual motor assignments require --session.");
    if (opts.drive.invert_button && !mapping.button)
        throw std::invalid_argument("--invert-button needs an enabled --button-port.");
    if (x || y) {
        if (!x || !y || wheels || opts.drive.invert_left || opts.drive.invert_right)
            throw std::invalid_argument("Use both --x-port and --y-port without wheel options.");
        mapping.wheels.clear();
    } else if (opts.session && !wheels && opts.targets[0].name != "dry-run") {
        throw std::invalid_argument("Specify --ports or both --x-port and --y-port for live sessions.");
    }
    mapping.ports(); // Validate every assignment before opening any devices.
    return opts;
}
