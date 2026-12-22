#include "control.hpp"
#include "options.hpp"

#include <cassert>
#include <iostream>

using namespace std::chrono_literals;

void test_wheels() {
    Drive drive;
    // Connecting while holding the trigger must not move either wheel.
    assert(drive.update({0, -1, true}) == Motors{});
    assert(drive.update({0, -1, false}) == Motors{});
    assert(drive.update({0, -1, true}) == Motors{});
    assert(!drive.ready);
    drive.update({0.05, -0.05, false});
    assert(drive.ready);
    assert(drive.update({0.1, -0.1, true}) == Motors{});
    assert((drive.update({0, -1, true}) == Motors{0, 35, 35, 0}));
    assert(drive.update({0, -1, false}) == Motors{});
    assert((drive.update({0, 1, true}) == Motors{0, -35, -35, 0}));
    assert((drive.update({1, 0, true}) == Motors{0, 35, -35, 0}));
    assert((drive.update({-1, -1, true}) == Motors{0, 0, 35, 0}));

    drive.invert_right = true;
    drive.limit = 70;
    assert((drive.update({0, -1, true}) == Motors{0, 70, -70, 0}));
    for (int x = -100; x <= 100; ++x) {
        for (int y = -100; y <= 100; ++y) {
            auto motors = drive.update({x / 100., y / 100., true});
            for (int speed : motors)
                assert(std::abs(speed) <= drive.limit);
        }
    }
}

Options cli(std::initializer_list<const char *> args) {
    return parse(args.size(), args.begin());
}

void test_mapping() {
    auto opts = cli({"joyev3", "--session", "--device", "ab:12:34:56:78:ef",
                     "--bluetooth", "00:16:53:01:02:03", "--speed", "60", "--button-port", "C",
                     "--x-port", "D", "--y-port", "A"});
    assert(opts.device == "AB12345678EF" && opts.targets[0].id == "001653010203");
    auto &drive = opts.drive;
    assert(drive.update({0, 0, false, true}) == Motors{});
    assert(drive.update({0, 0, true, true}) == Motors{});
    assert(!drive.ready);
    drive.update({});
    // Diagonal inputs are independent; no differential-drive scaling.
    assert((drive.update({1, -1, true, true}) == Motors{60, 0, 60, 60}));
    assert((drive.update({-1, 1, true, false}) == Motors{-60, 0, 0, -60}));
    assert((drive.update({0.575, 0.1, true, false}) == Motors{0, 0, 0, 30}));
    assert(drive.update({1, -1, false, true}) == Motors{});

    auto wheels = cli({"joyev3", "--session", "--device", "AB:12:34:56:78:EF", "--dry-run",
                       "--button-port", "B", "--ports", "DA", "--speed", "100"}).drive;
    wheels.update({});
    assert((wheels.update({1, 0, true, true}) == Motors{-100, 100, 0, 100}));
    assert(wheels.update({0, 0, false, true}) == Motors{});

    auto button = cli({"joyev3", "--session", "--device", "AB:12:34:56:78:EF", "--dry-run",
                       "--x-port", "off", "--y-port", "off", "--button-port", "A"}).drive;
    button.update({});
    assert(button.mapping.ports() == "A");
    assert(button.update({1, -1, true}) == Motors{});
    assert((button.update({1, -1, true, true}) == Motors{35, 0, 0, 0}));

    auto clamp = cli({"joyev3", "--session", "--device", "AB:12:34:56:78:EF", "--dry-run",
                      "--ports", "BC", "--button-port", "A", "--invert-button"}).drive;
    clamp.update({.a = true, .b = true});
    assert(!clamp.ready);
    clamp.update({});
    assert((clamp.update({.held = true, .a = true}) == Motors{-35, 0, 0, 0}));
    assert((clamp.update({.held = true, .b = true}) == Motors{35, 0, 0, 0}));
    assert(clamp.update({.held = true, .button = true, .b = true}) == Motors{});
    assert(clamp.update({.b = true}) == Motors{});
}

void test_cli() {
    auto defaults = cli({"joyev3"});
    assert(!defaults.session && defaults.targets[0].name == "dry-run");
    auto pair = cli({"joyev3", "--dual", "usb:001653010203", "00:16:53:01:02:04",
                     "--ports", "AD", "--speed", "1", "--invert-left"});
    assert(pair.dual && pair.drive.limit == 1 && pair.drive.invert_left);
    assert(pair.targets[0].id == "001653010203" && pair.targets[1].id == "001653010204");
    assert(cli({"joyev3", "--dual", "--dry-run"}).dual);
    assert(cli({"joyev3", "--usb", "--joycon", "right"}).side == "right");

    auto rejects = [](std::initializer_list<const char *> args) {
        try {
            cli(args);
            assert(false && "Unsafe or ambiguous options accepted");
        } catch (const std::invalid_argument &) {
        }
    };
    const char *mac = "AB:12:34:56:78:EF";
    rejects({"joyev3", "--dual", "usb:AB12345678EF", mac});
    rejects({"joyev3", "--ports", "AA"});
    rejects({"joyev3", "--ports", "BX"});
    rejects({"joyev3", "--speed", "0"});
    rejects({"joyev3", "--speed", "101"});
    rejects({"joyev3", "--speed", "35.5"});
    rejects({"joyev3", "--session", "--dry-run"});
    rejects({"joyev3", "--session", "--device", "xyz", "--dry-run"});
    rejects({"joyev3", "--session", "--device", mac, "--dual"});
    rejects({"joyev3", "--session", "--device", mac, "--bluetooth", "bad"});
    rejects({"joyev3", "--session", "--device", mac, "--bluetooth", mac, "--ports", "BC"});
    rejects({"joyev3", "--session", "--device", mac, "--bluetooth", "00:16:53:01:02:03"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--ports", "BC", "--button-port", "C"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--button-port", "off", "--invert-button"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--x-port", "A", "--y-port", "A"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--x-port", "A", "--y-port", "off",
             "--button-port", "A"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--x-port", "A"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--x-port", "off", "--y-port", "E"});
    rejects({"joyev3", "--session", "--device", mac, "--dry-run", "--ports", "BC",
             "--x-port", "A", "--y-port", "off"});
}

void test_packets() {
    // Wire examples: brake on B/C and a timed pivot on A/D.
    Packet stop{13, 0, 0x34, 0x12, 0, 0, 0, 0xa3, 0, 2, 1, 0xa3, 0, 4, 1};
    assert(command(0x1234, "BC", {}) == stop);
    Packet pivot{27, 0, 1, 0, 0, 0, 0,
                 0xaf, 0, 1, 0x81, 35, 0, 0x82, 0xfa, 0, 0, 1,
                 0xaf, 0, 8, 0x81, 0xdd, 0, 0x82, 0xfa, 0, 0, 1};
    assert(command(1, "AD", {35, 0, 0, -35}) == pivot);
    // An unmapped motor must not receive even a brake. Every motion expires.
    Packet mixed{31, 0, 2, 0, 0, 0, 0,
                 0xaf, 0, 8, 0x81, 0x9c, 0, 0x82, 0xfa, 0, 0, 1,
                 0xa3, 0, 1, 1,
                 0xaf, 0, 2, 0x81, 100, 0, 0x82, 0xfa, 0, 0, 1};
    assert(command(2, "DAB", {0, 100, 50, -100}) == mixed);
    assert((command(3, "", {}) == Packet{6, 0, 3, 0, 0, 0, 0, 1}));
}

struct RecordingBrick {
    bool connected = true;
    std::vector<Motors> writes;

    void drive(std::string_view ports, const Motors &motors) {
        assert(ports == "BC");
        if (!connected)
            throw std::runtime_error("No reply");
        writes.push_back(motors);
    }
};

void test_control() {
    RecordingBrick brick;
    Control<RecordingBrick> live, dry;
    auto now = std::chrono::steady_clock::time_point{};
    live.start({}, &brick, now);
    assert(brick.writes.size() == 1 && brick.writes.back() == Motors{});
    auto locked = live.update({0, -1, true, true}, now);
    assert(locked.json(false) == R"({"state":"locked","side":"right","x":0,"y":-1,"held":true,"button":true,"a":false,"b":false,"motors":[0,0,0,0]})");
    assert(live.update({}, now + 50ms).json(true).starts_with(R"({"state":"ready")"));
    assert(brick.writes.size() == 1);
    auto active = live.update({1, 0, true}, now + 100ms);
    assert(active.json(true) == R"({"state":"active","side":"left","x":1,"y":0,"held":true,"button":false,"a":false,"b":false,"motors":[0,35,-35,0]})");
    live.update({1, 0, true}, now + 150ms);
    assert(brick.writes.size() == 3 && brick.writes[1] == active.motors && brick.writes[2] == active.motors);
    live.update({1, 0, false}, now + 200ms);
    assert(brick.writes.size() == 4 && brick.writes.back() == Motors{});
    live.update({}, now + 700ms);
    assert(brick.writes.size() == 5 && brick.writes.back() == Motors{});

    brick.connected = false;
    try {
        live.update({}, now + 1200ms);
        assert(false && "An idle link failure must surface");
    } catch (const std::runtime_error &) {
    }
    try {
        live.start({}, &brick, now);
        assert(false && "Never announce a controller before the startup brake reply");
    } catch (const std::runtime_error &) {
    }
    dry.start({}, nullptr, now);
    assert(!dry.update({1, 0, true}, now).ready);
    dry.update({}, now);
    assert(dry.update({1, 0, true}, now).motors == active.motors);
    brick.connected = true;
    live.start({}, &brick, now);
    live.update({}, now);
    live.update({1, 0, true}, now);
    live.brake();
    assert(brick.writes.back() == Motors{});
}

void test_usb() {
    // Discovery order cannot determine which controller drives which USB brick.
    std::vector<UsbBrick> bricks{{"001653AABB02", "/dev/hidraw4"}, {"001653AABB01", "/dev/hidraw7"}};
    assert(usb_path(bricks, brick_id("001653aabb01")) == "/dev/hidraw7");
    std::reverse(bricks.begin(), bricks.end());
    assert(usb_path(bricks, brick_id("00:16:53:AA:BB:01")) == "/dev/hidraw7");
    assert(usb_path(bricks, "001653AABB02") == "/dev/hidraw4");
    for (auto serial : {"", "001653AABB03"}) {
        try {
            usb_path(bricks, serial);
            assert(false && "Missing or ambiguous USB targets must be rejected");
        } catch (const std::runtime_error &) {
        }
    }
}

int main() {
    test_wheels();
    test_mapping();
    test_cli();
    test_packets();
    test_control();
    test_usb();
    std::cout << "Drive, dashboard, CLI, EV3 command and USB routing tests passed.\n";
}
