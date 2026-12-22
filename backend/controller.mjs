import { setTimeout as delay } from 'node:timers/promises';
import { isDeepStrictEqual } from 'node:util';
import { BlueZ } from './bluez.mjs';
import { address, assignFree, Config, defaults, initialRoutes, validate } from './routes.mjs';
import { Sessions } from './sessions.mjs';

export class Controller {
    constructor(send, { config = new Config(), bluez, launch } = {}) {
        this.send = send;
        this.config = config;
        this.bluez = bluez ?? new BlueZ(() => this.snapshot(), (...args) => this.notice(...args));
        this.sessions = new Sessions(() => this.snapshot(), send, launch);
        this.abort = new AbortController();
        this.bluetooth = false;
        this.devices = [];
        this.routes = [defaults(), defaults()];
        this.kinds = {};
        this.prompt = null;
        this.busy = '';
        try {
            const saved = config.read();
            if (saved) {
                this.routes = saved.routes;
                this.kinds = saved.kinds;
            }
            this.initialize = !saved;
        } catch (error) {
            this.notice(`Cannot load dashboard settings: ${error.message}`, true);
        }
    }

    snapshot() {
        this.send({
            type: 'snapshot', scanning: this.bluez.scanning, bluetooth: this.bluetooth,
            devices: this.devices, routes: this.routes, sessions: this.sessions.status,
            prompt: this.prompt, busy: this.busy,
        });
    }

    notice(text, error = false) {
        this.send({ type: 'notice', text, error });
    }

    save(routes, kinds = this.kinds) {
        const next = validate(routes, this.devices);
        for (const i of [0, 1]) {
            if (!isDeepStrictEqual(next[i], this.routes[i])) this.sessions.stop(i);
        }
        this.routes = next;
        this.kinds = kinds;
        this.initialize = false;
        try {
            this.config.write(next, kinds);
        } catch (error) {
            this.notice(`Cannot save dashboard settings: ${error.message}`, true);
        }
    }

    async refresh(force = false) {
        // A read started before Pair / Remove / Connect completed may still
        // be returning its old result. Follow it with a fresh read.
        if (force && this.reading) await this.reading;
        if (this.reading) return this.reading;
        this.reading = this.readDevices(force);
        try {
            return await this.reading;
        } finally {
            this.reading = null;
        }
    }

    async readDevices(force) {
        let inventory;
        try {
            inventory = await this.bluez.read();
            this.readError = '';
        } catch (error) {
            if (this.abort.signal.aborted) return;
            inventory = { bluetooth: false, devices: [] };
            if (this.readError !== error.message) this.notice(`BlueZ: ${error.message}`, true);
            this.readError = error.message;
        }
        if (this.abort.signal.aborted) return;
        const { bluetooth, adapter, devices } = inventory;
        const stopped = this.bluez.scanning && (!bluetooth || adapter !== this.adapter);
        if (stopped) this.bluez.stopScan();
        this.adapter = adapter;
        const visible = [];
        for (const device of devices) {
            const { mac, name, paired, connected } = device;
            const kind = device.kind ?? this.kinds[mac];
            if (kind) visible.push({ mac, name, kind, paired, connected });
        }
        visible.sort((a, b) => a.mac.localeCompare(b.mac));
        const changed = bluetooth !== this.bluetooth || !isDeepStrictEqual(visible, this.devices);
        this.devices = visible;
        this.bluetooth = bluetooth;
        if (this.initialize && visible.some(d => d.paired)) this.save(initialRoutes(visible));
        if (changed || stopped || force) this.snapshot();
        return inventory;
    }

    async discover(mac) {
        // BlueZ must see a Device1 object before Pair can be called.
        this.bluez.startScan(this.adapter);
        this.snapshot();
        const until = Date.now() + 18000;
        while (this.bluez.scanning && Date.now() < until) {
            await delay(750, null, { signal: this.abort.signal });
            const inventory = await this.refresh();
            const device = inventory?.devices.find(d => d.mac === mac);
            if (device) return device;
        }
    }

    async deviceCommand({ cmd, mac: input, kind }) {
        if (this.busy) throw new Error('Another Bluetooth operation is in progress.');
        const mac = address(input);
        if (this.sessions.uses(mac)) throw new Error('Stop the session first.');
        this.busy = `${{ pair: 'Pairing', connect: 'Connecting', remove: 'Removing' }[cmd]} ${mac}…`;
        this.snapshot();
        let temporaryScan = false;
        try {
            let inventory = await this.refresh();
            if (!this.bluetooth) throw new Error('Turn on Bluetooth first.');
            let device = inventory.devices.find(d => d.mac === mac);
            if (!device && cmd === 'pair') {
                temporaryScan = !this.bluez.scanning;
                device = await this.discover(mac);
            }
            if (!device) throw new Error('Device not found. Make it discoverable and scan again.');
            const known = device.kind ?? this.kinds[mac];
            if (kind && known && kind !== known) throw new Error(`Device identified as ${known}.`);
            kind = known ?? kind;
            if (!['left', 'right', 'ev3'].includes(kind)) throw new Error('Choose a device type.');
            const brick = kind === 'ev3';
            const field = brick ? 'ev3' : 'joy';
            const kinds = { ...this.kinds, [mac]: kind };
            if (cmd === 'remove') {
                await this.bluez.remove(device);
                delete kinds[mac];
                const routes = this.routes.map(r => ({ ...r }));
                for (const route of routes) if (route[field] === mac) route[field] = '';
                this.save(routes, kinds);
                this.notice(`Removed ${device.name}.`);
                return;
            }
            if (!device.paired) {
                if (cmd !== 'pair') throw new Error('Pair this device first.');
                const already = this.devices.filter(d => d.paired && (d.kind === 'ev3') === brick);
                if (already.length >= 2)
                    throw new Error(`Two ${brick ? 'EV3s' : 'Joy-Cons'} already paired. Remove one first.`);
                await this.bluez.pair(this.adapter, mac, prompt => {
                    this.prompt = prompt;
                    this.snapshot();
                });
                inventory = await this.refresh(true);
                device = inventory.devices.find(d => d.mac === mac);
                if (!device?.paired) throw new Error('BlueZ did not confirm pairing. Refresh and try again.');
            }
            const routes = this.routes.map(r => ({ ...r }));
            assignFree(routes, mac, kind);
            this.save(routes, kinds);
            if (cmd === 'pair') await this.bluez.trust(device);
            if (brick) {
                this.notice(`${device.name} is paired. Start opens the EV3 serial connection.`);
            } else {
                // Pair can leave a temporary link with Connected=true but no HID profile.
                // Ask BlueZ to open the profile before reporting success.
                try {
                    await this.bluez.connect(device);
                } catch (error) {
                    if (!/br-connection-create-socket|AuthenticationFailed/i.test(error.message)) throw error;
                    const side = kind === 'right' ? 'R' : 'L';
                    throw new Error(`Joy-Con (${side}) failed to connect. Wake it and retry. If it still fails, unpair it, hold SYNC, then scan and pair again.`);
                }
                this.notice(`${device.name} connected.`);
            }
        } finally {
            if (temporaryScan) this.bluez.stopScan();
            this.prompt = null;
            if (!this.abort.signal.aborted) await this.refresh(true);
            this.busy = '';
            this.snapshot();
        }
    }

    async command(message) {
        if (this.abort.signal.aborted) return;
        try {
            const { cmd, index, field } = message;
            if (['route', 'start', 'stop'].includes(cmd) && index !== 0 && index !== 1)
                throw new Error('Choose session 0 or 1.');
            switch (cmd) {
            case 'refresh':
                await this.refresh(true);
                return;
            case 'scan':
                if (typeof message.enabled !== 'boolean') throw new Error('Expected scan enabled flag.');
                if (message.enabled) {
                    if (!this.bluetooth) throw new Error('Turn on Bluetooth first.');
                    this.bluez.startScan(this.adapter);
                } else this.bluez.stopScan();
                break;
            case 'pair': case 'connect': case 'remove':
                await this.deviceCommand(message);
                return;
            case 'answer':
                this.bluez.answer(message.value);
                return;
            case 'route': case 'swap': {
                if (this.busy) throw new Error('Wait for Bluetooth to finish.');
                const routes = this.routes.map(r => ({ ...r }));
                if (cmd === 'route') routes[index] = message.route;
                else {
                    if (!['joy', 'ev3'].includes(field)) throw new Error('Swap joy or ev3.');
                    [routes[0][field], routes[1][field]] = [routes[1][field], routes[0][field]];
                }
                this.save(routes);
                break;
            }
            case 'start':
                if (this.busy) throw new Error('Wait for Bluetooth to finish.');
                if (!this.bluetooth) throw new Error('Turn on Bluetooth first.');
                this.sessions.start(index, this.routes[index], this.devices);
                return;
            case 'stop':
                this.sessions.stop(index);
                break;
            case 'stopAll':
                this.sessions.stopAll();
                break;
            default:
                throw new Error('Unknown dashboard command.');
            }
        } catch (error) {
            if (this.abort.signal.aborted) return;
            this.notice(error.message, true);
        }
        this.snapshot();
    }

    close() {
        this.abort.abort();
        this.sessions.stopAll();
        this.bluez.close();
    }
}
