// Loaded only inside the test sandbox. The CLI discovers and opens real files;
// each event file holds one snapshot, replaced atomically by the test driver.
#include <bluetooth/bluetooth.h>
#include <bluetooth/rfcomm.h>
#include <errno.h>
#include <linux/input.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int fail(int error) {
    errno = error;
    return -1;
}

int ioctl(int fd, unsigned long request, ...) {
    if (_IOC_TYPE(request) != 'E')
        return fail(ENOTTY);

    char record[64] = {0}, mac[18], side;
    int x, y, held, button;
    if (pread(fd, record, sizeof record - 1, 0) <= 0 ||
        sscanf(record, "%17s %c %d %d %d %d", mac, &side, &x, &y, &held, &button) != 6)
        return fail(ENODEV);

    va_list args;
    va_start(args, request);
    void *out = va_arg(args, void *);
    va_end(args);
    size_t size = _IOC_SIZE(request);
    int left = side == 'L';
    if (request == EVIOCGUNIQ(size)) {
        snprintf(out, size, "%s", mac);
        return (int)strlen(mac) + 1;
    }
    if (request == EVIOCGBIT(EV_KEY, size) || request == EVIOCGKEY(size)) {
        int caps = request == EVIOCGBIT(EV_KEY, size);
        int trigger = left ? BTN_TL2 : BTN_TR2;
        int shoulder = left ? BTN_TL : BTN_TR;
        unsigned char *keys = memset(out, 0, size);
        if (trigger / 8 < (int)size && (caps || held))
            keys[trigger / 8] |= 1 << (trigger % 8);
        if (shoulder / 8 < (int)size && (caps || (button & 1)))
            keys[shoulder / 8] |= 1 << (shoulder % 8);
        if (!left && BTN_EAST / 8 < (int)size && (caps || (button & 2)))
            keys[BTN_EAST / 8] |= 1 << (BTN_EAST % 8);
        if (!left && BTN_SOUTH / 8 < (int)size && (caps || (button & 4)))
            keys[BTN_SOUTH / 8] |= 1 << (BTN_SOUTH % 8);
        return (int)size;
    }
    int horizontal = request == EVIOCGABS(left ? ABS_X : ABS_RX);
    if (horizontal || request == EVIOCGABS(left ? ABS_Y : ABS_RY)) {
        *(struct input_absinfo *)out = (struct input_absinfo){
            .minimum = -32767, .maximum = 32767, .value = (horizontal ? x : y) * 32767
        };
        return 0;
    }
    return fail(EINVAL);
}

// FD 3 is the connected end of a private Unix stream. Leave send, recv,
// timeouts and shutdown to the kernel, and never open a Bluetooth socket.
int socket(int domain, int type, int protocol) {
    if (domain != AF_BLUETOOTH || type != SOCK_STREAM || protocol != BTPROTO_RFCOMM)
        return fail(EAFNOSUPPORT);
    return dup(3);
}

int connect(int fd, const struct sockaddr *addr, socklen_t length) {
    const struct sockaddr_rc *remote = (const struct sockaddr_rc *)addr;
    const bdaddr_t brick = {{3, 2, 1, 0x53, 0x16, 0}};
    if (fd < 0 || length != sizeof *remote || remote->rc_family != AF_BLUETOOTH ||
        remote->rc_channel != 1 || bacmp(&remote->rc_bdaddr, &brick))
        return fail(ECONNREFUSED);
    return 0;
}
