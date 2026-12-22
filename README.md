# Mindlink

Drive one or two LEGO Mindstorms EV3 robots from Linux with original Nintendo
Switch Joy-Cons. Each Joy-Con controls one robot. Mindlink works with stock EV3
firmware, so you don't need an SD card or a program on the brick.

[Quick start](#quick-start) · [First drive](#first-drive) · [CLI guide](#cli-guide) · [Two robots](#two-robots) · [Development](#development-and-testing)

![Mindlink dashboard during a simulated turn. Robot 1 drives B forward and C backward, while Robot 2 turns the other way.](docs/images/dashboard.png)

## Quick start

The **dashboard** connects to the EV3 over Bluetooth. For a **USB** connection
to the brick or a terminal-only setup, use the [CLI guide](#cli-guide).
The Joy-Con connects to Linux over Bluetooth in both cases.

On **Arch Linux or Omarchy**, open a desktop terminal and run:

```sh
sudo pacman -S --needed git quickshell nodejs systemd bluez bluez-utils gcc make pkgconf bluez-libs hidapi
git clone https://github.com/epgeroy/mindstorm-controller.git
cd mindstorm-controller
./mindlink
```

`./mindlink` builds the `joyev3` bridge and opens the Quickshell dashboard.
Select **Play dry run** to try it without hardware. The 10-second preview
shows both robots moving forward, turning, reversing, testing the clamp
and braking. Watch the **Motor output** bars for ports B and C.
The preview sends no motor commands.

## First drive

You'll need a Bluetooth adapter, a Linux kernel with `hid-nintendo` and
RFCOMM support, one Joy-Con and an EV3 with two drive motors. If the dashboard
says **Bluetooth off**, start the service and turn on the adapter:

```sh
sudo systemctl start bluetooth.service
bluetoothctl power on
```

### Pair and assign devices

1. **Lift the wheels clear.** Plug the left motor into output **B** and the
   right motor into **C**. Power on the EV3.
2. On the brick, open **Settings → Bluetooth**. Enable **Bluetooth** and
   **Visibility**. Leave **iPhone/iPad** off.
3. Hold **SYNC** on the Joy-Con rail until its lights chase. In Mindlink,
   select **Pair devices → Scan**, then **Pair** beside each device. Enter the
   same PIN on the computer and EV3 when prompted (usually `1234`).
4. Under **Paired devices**, check that the same robot number is highlighted
   for the Joy-Con and EV3. Select the number to change an assignment.
   The Joy-Con should show **Connected**. The EV3 can stay **Paired** until
   you select **Start**. Select **Done**.

Mindlink draws **Joy-Con (R)** in blue and **Joy-Con (L)** in coral, even
when you swap robots. If your controllers have different colors, use the
**+** button to identify the right one and **−** for the left.

For two robots, pair one brick at a time and note its address if both are
named `EV3`. Assign the second pair to the other robot. Mindlink remembers
the assignments and motor settings.

<p align="center">
  <img src="docs/images/devices.png" width="54%" alt="Devices panel with example Bluetooth addresses. The left Joy-Con and first EV3 are assigned to Robot 1, the right Joy-Con and second EV3 to Robot 2.">
  <img src="docs/images/mapping.png" width="43%" alt="Right Joy-Con mapping: Tank drive on B and C, A/B clamp controls on EV3 port A, 35% speed limit and a Reverse motor toggle.">
</p>

### Map controls and drive

Open **Map controls** on the robot you want to drive. For a two-wheel robot,
keep **Tank drive**, ports **B** and **C**, and the **35%** speed limit.
Choose **Direct** instead to control separate motors with the horizontal and
vertical stick axes. In either mode, set **Clamp** to the port where the
clamp motor is plugged in, or **Off** if there's no clamp. Select **Save mapping**.

Hold the Joy-Con upright, center the stick and release all buttons. Select
**Start** and wait for **Ready**. Test one robot at a time.

| Action | Control |
| --- | --- |
| Drive forward or backward | Hold **ZL** (left Joy-Con) or **ZR** (right) and move the stick up or down. |
| Turn in Tank drive | Keep the trigger held and move the stick left or right. |
| Close the clamp | Hold **ZR + A** on the right Joy-Con. |
| Open the clamp | Hold **ZR + B** on the right Joy-Con. |
| Stop just the clamp | Release the face button. Holding A and B together also brakes the clamp. |
| Brake | Release **ZL** or **ZR**. |
| End a session | Select **Stop** for one robot or **STOP ALL** (`Ctrl+.`) for both. |

**First clamp test:** Center the stick so the wheels stay still. Hold the
back trigger **ZR** and briefly tap **A**. If the jaws open, stop the robot
and select **Map controls → Reverse motor → Save mapping**. This reverses
only the clamp. Release the button once the jaws reach the desired position;
Mindlink doesn't detect the end of travel. The top shoulder buttons still
work in the closing direction (**ZR + R** or **ZL + L**).

If the status stays **Locked**, let the stick return to center and release
the trigger and all clamp buttons. If you see **Connect** instead of **Start**,
wake the Joy-Con and check both assignments in **Pair devices**.

### Joy-Con paired but won't connect

Press a face button to wake the controller, then choose **Connect** next to
its name in **Pair devices**. If it keeps disconnecting or BlueZ reports
`br-connection-create-socket`, refresh just that controller's pairing:

1. Select the trash icon beside the affected Joy-Con and confirm **Unpair**.
2. Hold its rail **SYNC** button until the lights chase. Choose **Scan**,
   then **Pair** beside the same Joy-Con.
3. Check that it stays **Connected** and has the intended robot number.
   To test input without an EV3, run `./joyev3 --joycon right --dry-run`
   (or replace `right` with `left`). Press **Ctrl+C** when finished.

## CLI guide

Use `joyev3` directly for Bluetooth or USB, including
[two robots at once](#two-robots) with a left and right Joy-Con.
Hold each controller upright.

### 1. Build and check the Joy-Con

For the CLI alone on Arch/Omarchy, install the following packages and run
`make` from the cloned repository. Use a Linux kernel with `hid-nintendo`
and run as your logged-in user.

```sh
sudo pacman -S --needed gcc make pkgconf bluez bluez-utils bluez-libs hidapi
make
make test
```

Wake a paired Joy-Con by pressing a button. For first-time pairing, hold
the small **SYNC** button on its rail until the lights chase, then select
**Joy-Con (L)** or **Joy-Con (R)** in Bluetooth settings.

```sh
./joyev3 --dry-run
```

If both are connected, use `./joyev3 --dual` to test both, or add `--joycon left`
or `--joycon right` to select one. Center the
stick with the trigger released to unlock. Hold **ZL** (left) or **ZR**
(right) while moving the stick. Up should show `35` on both sides; right
should show `35` and `-35`. Release the trigger to brake. **Ctrl+C** exits.
Dry run is also the default when no connection mode is given.

If no controller is detected, check `bluetoothctl devices Connected` and
`grep -A 7 Joy-Con /proc/bus/input/devices`. The program needs read access
to the Joy-Con's `/dev/input/event*` gamepad device. Close software that
combines Joy-Cons into a virtual gamepad.

### 2. Connect the EV3

Plug the left drive motor into **B** and the right into **C**. Power on the
brick, leave it at the main menu and lift the wheels clear for the first test.

#### Bluetooth

In the brick's **Settings → Bluetooth**, turn on **Bluetooth** and
**Visibility**, and leave **iPhone/iPad** off. Pair the EV3 from the
computer's Bluetooth settings. Accept the pairing on the brick and enter
the same PIN on both devices (usually `1234`). Find its address:

```sh
bluetoothctl devices Paired
```

Use the address next to the **EV3**, replacing the example below.
The bridge opens the serial connection itself (RFCOMM channel 1).

```sh
./joyev3 --bluetooth 00:16:53:01:02:03
```

#### USB

Connect a USB data cable to the EV3's mini-USB **PC** port and run:

```sh
./joyev3 --usb
```

If USB access is denied, `lsusb -d 0694:0005` should show the brick.
For desktop user access, put this line in `/etc/udev/rules.d/70-lego-ev3.rules`,
run `sudo udevadm control --reload-rules`, then unplug and reconnect the EV3:

```udev
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0694", ATTRS{idProduct}=="0005", TAG+="uaccess"
```

### 3. Tune the drive

- `--ports AD` selects left motor A and right motor D. Swap the letters if steering is reversed.
- `--invert-left` and `--invert-right` reverse individual motors. Use both if forward drives backward.
- `--speed 20` lowers the maximum speed from 35% to 20%. Range: 1–100.

### Two robots

**The first target always belongs to the left Joy-Con (ZL), the second to
the right Joy-Con (ZR).** Connect both controllers, then check the two
speed readouts without moving either robot:

```sh
./joyev3 --dual
```

For Bluetooth, pair the EV3s one at a time using the steps above. Note each
address from `bluetoothctl devices Paired` as you go, especially if both
bricks are named `EV3`. Replace these example addresses with yours:

```sh
./joyev3 --dual 00:16:53:00:00:01 00:16:53:00:00:02
```

For USB, use `./joyev3 --list-usb` to find each `usb:SERIAL` identifier.
You can use two USB connections or mix Bluetooth and USB:

```sh
./joyev3 --dual usb:001653000001 usb:001653000002
./joyev3 --dual 00:16:53:00:00:01 usb:001653000002
```

Check the printed assignments, lift both robots' wheels and try each
trigger separately. Both connections must be ready before either robot can
move. Each stick and trigger then controls only its assigned robot. If one
pair disconnects, its readout changes to `OFFLINE` and the other keeps
running. **Ctrl+C stops both.** Restart the command to reconnect a lost pair.

Drive settings apply to both robots in dual mode. For different motor layouts
or speed limits, launch one command per terminal with distinct EV3s, for example:

```sh
./joyev3 --joycon left --bluetooth 00:16:53:00:00:01 --ports BC
./joyev3 --joycon right --usb 001653000002 --ports AD --speed 20
```

### Braking and disconnects

The bridge refreshes motion about every 50 ms and waits for each EV3 reply.
The brick brakes after **250 ms** unless the command is renewed. When idle,
the bridge checks the EV3 connection with a heartbeat every **500 ms**.
Releasing the trigger brakes all assigned motors. If Linux reports a lost
Joy-Con, the bridge attempts to brake its robot and ends that pair's session.
Bluetooth can take time to report a disconnect, so release the trigger
before turning off the controller.

### Dashboard sessions from the CLI

`--session` streams one Joy-Con's status as newline-delimited JSON. Replace
the example addresses with the Joy-Con (`--device`) and stock EV3
(`--bluetooth`) addresses. Use `--dry-run` in place of `--bluetooth MAC`
to test with just the Joy-Con.

```sh
./joyev3 --session --device 02:00:00:00:AA:01 --bluetooth 00:16:53:01:02:03 --ports BC
./joyev3 --session --device 02:00:00:00:AA:01 --dry-run --x-port D --y-port A --button-port C
```

For direct control, specify both axis ports instead of `--ports`. In JSON,
`x` is positive to the right and `y` is negative upward; right and up each
produce positive speed on their assigned motors. In either mode, `--button-port`
selects the clamp output. With **ZR** held, **A** or **R** commands positive
speed and **B** commands negative speed. On the left Joy-Con, hold **ZL + L**
for positive speed. Add `--invert-button` to reverse the motor. Use a different
port **A–D** for each output or `off` to disable an axis or the clamp.
To unlock, center the stick and release the trigger and all clamp buttons.

## Development and testing

Run these checks from the repository root without a Joy-Con or EV3:

```sh
make test
node --test backend/*.test.mjs
./tools/smoke-ui.sh
```

`make test` builds the bridge and checks motor mapping, braking, EV3 packets
and USB routing; the Node tests cover Bluetooth and session management;
the smoke test loads the dashboard offscreen, verifies the backend requests
a simulated Bluetooth inventory and checks the QuickShell log for QML errors.

After `make` or `make test`, optionally run the session simulator. It needs
Ruby 3, Bubblewrap (`bwrap`) with unprivileged user namespaces enabled, a C
compiler (`cc`) and BlueZ headers (`bluez-libs` on Arch).

```sh
ruby tests-sim/session.rb
```

The simulator feeds the real bridge synthetic Joy-Con input and EV3 replies
to verify session JSON, motor commands and braking on trigger release and
**Ctrl+C**.
