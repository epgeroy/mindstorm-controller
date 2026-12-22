#pragma once

#include "drive.hpp"

#include <bluetooth/bluetooth.h>
#include <bluetooth/rfcomm.h>
#include <hidapi.h>
#include <sys/socket.h>
#include <unistd.h>

#include <array>
#include <cerrno>
#include <cctype>
#include <stdexcept>
#include <string>
#include <system_error>

// The stock EV3 uses its Bluetooth address without colons as its USB serial.
inline std::string brick_id(std::string id) {
    std::erase(id, ':');
    for (char &c : id)
        c = std::toupper(static_cast<unsigned char>(c));
    return id;
}

struct UsbBrick {
    std::string serial, path;
};

inline std::vector<UsbBrick> usb_bricks() {
    std::vector<UsbBrick> bricks;
    auto *devices = hid_enumerate(0x0694, 0x0005);
    for (auto *dev = devices; dev; dev = dev->next) {
        std::wstring serial = dev->serial_number ? dev->serial_number : L"";
        bricks.push_back({brick_id({serial.begin(), serial.end()}), dev->path});
    }
    hid_free_enumeration(devices);
    return bricks;
}

inline std::string usb_path(const std::vector<UsbBrick> &bricks, const std::string &serial) {
    std::string path;
    for (const auto &brick : bricks) {
        if (!serial.empty() && brick.serial != serial)
            continue;
        if (!path.empty())
            throw std::runtime_error("Multiple USB EV3s match. Use a unique serial from --list-usb.");
        path = brick.path;
    }
    if (path.empty())
        throw std::runtime_error("No matching USB EV3 found. Check --list-usb, cable and power.");
    return path;
}

class Ev3 {
    int socket_fd = -1;
    hid_device *usb = nullptr;
    uint16_t counter = 0;

public:
    Ev3() = default;
    Ev3(const Ev3 &) = delete;
    Ev3 &operator=(const Ev3 &) = delete;

    ~Ev3() {
        if (socket_fd >= 0)
            close(socket_fd);
        if (usb)
            hid_close(usb);
    }

    void open_bluetooth(const bdaddr_t &address) {
        sockaddr_rc remote{};
        remote.rc_family = AF_BLUETOOTH;
        remote.rc_channel = 1;
        remote.rc_bdaddr = address;
        socket_fd = socket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM);
        if (socket_fd < 0 ||
            connect(socket_fd, reinterpret_cast<sockaddr *>(&remote), sizeof remote) < 0)
            throw std::system_error(errno, std::generic_category(), "EV3 Bluetooth connection failed");
        timeval timeout{0, 300000};
        if (setsockopt(socket_fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof timeout) ||
            setsockopt(socket_fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof timeout))
            throw std::system_error(errno, std::generic_category(), "Bluetooth timeout setup");
    }

    void open_usb(const std::string &serial) {
        usb = hid_open_path(usb_path(usb_bricks(), serial).c_str());
        if (!usb)
            throw std::runtime_error("Cannot open USB EV3. See USB permissions in README.md.");
    }

    void drive(std::string_view ports, const Motors &speeds) {
        auto packet = command(++counter, ports, speeds);
        std::array<uint8_t, 1024> reply{};
        if (usb) {
            // Linux hidraw requires a leading zero for an unnumbered HID report.
            std::array<uint8_t, 1025> report{};
            std::copy(packet.begin(), packet.end(), report.begin() + 1);
            if (hid_write(usb, report.data(), report.size()) != int(report.size()) ||
                hid_read_timeout(usb, reply.data(), reply.size(), 300) < 5)
                throw std::runtime_error("EV3 USB transfer failed or timed out.");
        } else {
            // Keep at most one command outstanding, so a slow link cannot queue motion.
            if (send(socket_fd, packet.data(), packet.size(), MSG_NOSIGNAL) != ssize_t(packet.size()) ||
                recv(socket_fd, reply.data(), 5, MSG_WAITALL) != 5)
                throw std::runtime_error("EV3 Bluetooth transfer failed or timed out.");
        }
        if (reply[0] != 3 || reply[1] != 0 || reply[2] != packet[2] ||
            reply[3] != packet[3] || reply[4] != 0x02)
            throw std::runtime_error("EV3 rejected the command or sent an unexpected reply.");
    }
};
