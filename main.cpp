#include "control.hpp"
#include "options.hpp"

#include <fcntl.h>
#include <linux/input.h>
#include <sys/ioctl.h>

#include <atomic>
#include <chrono>
#include <csignal>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <mutex>
#include <thread>

using namespace std::chrono_literals;
namespace fs = std::filesystem;

constexpr auto help = R"(Usage: ./joyev3 [--dry-run | --bluetooth MAC | --usb [SERIAL]] [options]
       ./joyev3 --dual [LEFT_EV3 RIGHT_EV3] [options]
       ./joyev3 --session --device MAC (--dry-run | --bluetooth MAC)
                (--ports BC | --x-port X --y-port Y) [--button-port P] [--invert-button] [--speed N]

  --dual            Left Joy-Con drives the first EV3, right drives the second.
                    Use a Bluetooth MAC or usb:SERIAL for each. Omit both to dry-run.
  --dry-run         Show wheel speeds without connecting to an EV3 (default)
  --bluetooth MAC   Connect to a paired stock EV3, e.g. 00:16:53:01:02:03
  --usb [SERIAL]    Connect to a stock EV3 via USB
  --list-usb        List connected EV3 serial numbers
  --joycon SIDE     left or right; auto-select if only one is connected
  --device MAC      Select a specific Joy-Con by Bluetooth address
  --session         Stream dashboard status as newline-delimited JSON
  --x-port X        Horizontal stick motor (A-D or off, session only)
  --y-port Y        Vertical stick motor (A-D or off, session only)
  --button-port P   Clamp motor (A-D or off): ZR+A closes, ZR+B opens; ZL+L or ZR+R closes
  --invert-button   Reverse the clamp motor direction (session only)
  --ports BC        Left and right motor ports, in that order (default BC)
  --speed 35        Maximum motor speed, 1 to 100 (default 35)
  --invert-left     Reverse the left motor
  --invert-right    Reverse the right motor

Hold the Joy-Con upright. Hold ZL or ZR to drive, release to brake. Ctrl+C quits.
)";

struct JoyCon {
    int fd = -1;
    bool left = false;

    ~JoyCon() {
        if (fd >= 0)
            close(fd);
    }

    void find(const std::string &side, const std::string &device_id) {
        for (const auto &entry : fs::directory_iterator("/sys/class/input")) {
            auto name = entry.path().filename().string();
            if (!name.starts_with("event"))
                continue;
            auto id = entry.path() / "device/id";
            std::string vendor, product;
            std::ifstream(id / "vendor") >> vendor;
            std::ifstream(id / "product") >> product;
            if (vendor != "057e" || (product != "2006" && product != "2007"))
                continue;
            bool is_left = product == "2006";
            if (!side.empty() && is_left != (side == "left"))
                continue;
            int device = open(("/dev/input/" + name).c_str(), O_RDONLY | O_CLOEXEC);
            if (device < 0)
                continue;
            char uniq[128]{};
            if (!device_id.empty() && (ioctl(device, EVIOCGUNIQ(sizeof uniq - 1), uniq) <= 0 ||
                                       brick_id(uniq) != device_id)) {
                close(device);
                continue;
            }
            // hid-nintendo also exposes an IMU event device, without buttons.
            uint8_t keys[KEY_CNT / 8]{};
            int trigger = is_left ? BTN_TL2 : BTN_TR2;
            if (ioctl(device, EVIOCGBIT(EV_KEY, sizeof keys), keys) < 0 ||
                !(keys[trigger / 8] & (1 << (trigger % 8)))) {
                close(device);
                continue;
            }
            if (fd >= 0) {
                close(device);
                throw std::runtime_error("Multiple Joy-Cons match. Select one with --device MAC or --joycon SIDE.");
            }
            fd = device;
            left = is_left;
        }
        if (fd < 0)
            throw std::runtime_error("No matching readable Joy-Con. Connect it over Bluetooth and check /dev/input access.");
    }

    double axis(int code) const {
        input_absinfo info{};
        if (ioctl(fd, EVIOCGABS(code), &info) < 0 || info.maximum <= info.minimum)
            throw std::runtime_error("Lost Joy-Con stick input.");
        double range = double(info.maximum) - info.minimum;
        return std::clamp(2.0 * (double(info.value) - info.minimum) / range - 1, -1.0, 1.0);
    }

    Input sample() const {
        // Read current state rather than replaying queued events after a slow transfer.
        double x = axis(left ? ABS_X : ABS_RX);
        double y = axis(left ? ABS_Y : ABS_RY);
        uint8_t keys[KEY_CNT / 8]{};
        if (ioctl(fd, EVIOCGKEY(sizeof keys), keys) < 0)
            throw std::runtime_error("Lost Joy-Con button input.");
        auto pressed = [&](int code) -> bool { return keys[code / 8] & (1 << (code % 8)); };
        // hid-nintendo names these by physical position, not the printed letter.
        return {x, y, pressed(left ? BTN_TL2 : BTN_TR2), pressed(left ? BTN_TL : BTN_TR),
                !left && pressed(BTN_EAST), !left && pressed(BTN_SOUTH)};
    }
};

std::atomic_bool quitting{false};
static_assert(std::atomic_bool::is_always_lock_free);
void quit(int) { quitting = true; }

struct Display {
    bool session;
    std::mutex mutex;
    std::array<std::string, 2> lines;

    explicit Display(bool session) : session(session) {}

    void show(bool left, const Status &status, const std::string &wheels) {
        if (session) {
            if (!(std::cout << status.json(left) << '\n' << std::flush))
                throw std::runtime_error("Dashboard stream closed.");
            return;
        }
        std::string state = !status.ready ? "LOCKED" : status.input.held ? "ACTIVE" : "BRAKE";
        update(left, state + " L:" + std::to_string(status.motors[wheels[0] - 'A'])
                     + " R:" + std::to_string(status.motors[wheels[1] - 'A']));
    }

    void update(bool left, std::string status, const char *error = nullptr) {
        std::lock_guard lock(mutex);
        std::string label = left ? "ZL: " : "ZR: ";
        if (error)
            std::cerr << (session ? "" : "\n") << label << error << '\n';
        if (session)
            return;
        auto &line = lines[left ? 0 : 1];
        if (line == label + status)
            return;
        line = label + status;
        std::cout << '\r' << lines[0] << (lines[0].empty() || lines[1].empty() ? "" : " | ")
                  << lines[1] << "          " << std::flush;
    }
};

struct Pair {
    JoyCon joy;
    Ev3 brick;
    Control<Ev3> control;

    void connect(const Options &opts, int index) {
        const auto &target = opts.targets[index];
        joy.find(opts.dual ? (index == 0 ? "left" : "right") : opts.side, opts.device);
        if (!opts.session)
            std::cout << (joy.left ? "Left Joy-Con (ZL)" : "Right Joy-Con (ZR)")
                      << " -> " << target.name << " | motor ports: " << opts.drive.mapping.wheels
                      << " | limit: " << opts.drive.limit << "%\n" << std::flush;
        bool live = target.name != "dry-run";
        if (target.name.starts_with("usb:"))
            brick.open_usb(target.id);
        else if (live)
            brick.open_bluetooth(target.address);
        control.start(opts.drive, live ? &brick : nullptr);
    }

    bool run(Display &display) try {
        while (!quitting) {
            auto next = std::chrono::steady_clock::now() + 50ms;
            auto input = joy.sample();
            if (quitting)
                break;
            auto status = control.update(input);
            if (!quitting) {
                display.show(joy.left, status, control.wheels());
                std::this_thread::sleep_until(next);
            }
        }
        control.brake();
        display.update(joy.left, "STOPPED");
        return true;
    } catch (const std::exception &error) {
        try {
            control.brake();
        } catch (...) {
            // The brick's timed command expires if the connection has failed.
        }
        display.update(joy.left, "OFFLINE", error.what());
        return false;
    }
};

int main(int argc, char **argv) try {
    for (int i = 1; i < argc; ++i) {
        std::string_view arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            std::cout << help;
            return 0;
        }
        if (arg == "--list-usb") {
            auto bricks = usb_bricks();
            if (bricks.empty())
                std::cout << "No USB EV3s found.\n";
            for (const auto &brick : bricks)
                std::cout << (brick.serial.empty() ? "(no serial)" : "usb:" + brick.serial)
                          << "  " << brick.path << '\n';
            return 0;
        }
    }
    auto opts = parse(argc, argv);
    std::array<Pair, 2> pairs;
    // Establish and brake both connections before either can accept movement.
    for (int i = 0; i < (opts.dual ? 2 : 1); ++i) {
        try {
            pairs[i].connect(opts, i);
        } catch (const std::exception &error) {
            if (!opts.dual)
                throw;
            throw std::runtime_error(std::string(i == 0 ? "Left: " : "Right: ") + error.what());
        }
    }
    std::signal(SIGINT, quit);
    std::signal(SIGTERM, quit);
    if (opts.session)
        std::signal(SIGPIPE, SIG_IGN); // A closed parent pipe should take the normal brake path.
    else
        std::cout << "Center each stick and release its trigger. Hold to drive; release to brake. Ctrl+C quits.\n";

    // Each connection waits for its own EV3 replies, never the other robot's.
    Display display(opts.session);
    bool second_ok = true;
    std::thread second;
    if (opts.dual)
        second = std::thread([&] { second_ok = pairs[1].run(display); });
    bool first_ok = pairs[0].run(display);
    if (second.joinable())
        second.join();
    if (!opts.session)
        std::cout << '\n';
    return first_ok && second_ok ? 0 : 1;
} catch (const std::exception &error) {
    std::cerr << error.what() << '\n';
    return 1;
}
