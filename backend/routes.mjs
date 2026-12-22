import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';

export function defaults() {
    return {
        joy: '', ev3: '', mode: 'drive', leftPort: 'B', rightPort: 'C',
        xPort: 'A', yPort: 'B', buttonPort: 'off', invertButton: false, speed: 35,
    };
}

export function address(value) {
    if (typeof value !== 'string' || !/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(value.trim()))
        throw new Error('Enter a Bluetooth address like 00:16:53:01:02:03.');
    return value.trim().toUpperCase();
}

function normalize(route) {
    if (route === null || typeof route !== 'object' || Array.isArray(route))
        throw new Error('Route settings must be a JSON object.');
    const out = defaults();
    for (const key of Object.keys(out)) {
        if (key === 'invertButton' && route[key] === undefined) continue; // Older saved routes.
        out[key] = route[key];
    }
    if (typeof out.invertButton !== 'boolean') throw new Error('Invalid clamp direction.');
    if (out.joy !== '') out.joy = address(out.joy);
    if (out.ev3 !== '') out.ev3 = address(out.ev3);
    if (!['drive', 'direct'].includes(out.mode)) throw new Error('Unknown control mode.');
    if (!Number.isInteger(out.speed) || out.speed < 1 || out.speed > 100)
        throw new Error('Speed must be an integer from 1 to 100.');
    const drive = [out.leftPort, out.rightPort];
    const direct = [out.xPort, out.yPort];
    for (const port of [...drive, ...direct, out.buttonPort]) {
        if (!['A', 'B', 'C', 'D', 'off'].includes(port)) throw new Error('Use ports A–D or off.');
    }
    if (out.mode === 'drive' && drive.includes('off'))
        throw new Error('Drive mode needs two motor ports.');
    const active = (out.mode === 'drive' ? drive : direct).concat(out.buttonPort).filter(p => p !== 'off');
    if (new Set(active).size !== active.length) throw new Error('Each motor needs a different port.');
    return out;
}

export function validate(routes, devices = []) {
    if (!Array.isArray(routes) || routes.length !== 2) throw new Error('Expected two routes.');
    const result = routes.map(normalize);
    const used = new Set();
    for (const route of result) {
        for (const field of ['joy', 'ev3']) {
            const mac = route[field];
            if (!mac) continue;
            if (used.has(mac)) throw new Error('A device can only be assigned once.');
            used.add(mac);
            const device = devices.find(d => d.mac === mac);
            if (device && (device.kind === 'ev3') !== (field === 'ev3'))
                throw new Error('Device type does not match the route.');
        }
    }
    return result;
}

export function assignFree(routes, mac, kind) {
    const field = kind === 'ev3' ? 'ev3' : 'joy';
    if (routes.some(r => r[field] === mac)) return;
    const free = routes.filter(r => !r[field]);
    const preferred = kind === 'ev3' ? free.find(r => r.joy) : routes[kind === 'right' ? 1 : 0];
    const target = free.includes(preferred) ? preferred : free[0];
    if (target) target[field] = mac;
}

export function initialRoutes(devices) {
    const paired = devices.filter(d => d.paired);
    const routes = [defaults(), defaults()];
    // Reserve one of each side before considering extra bonded controllers.
    for (const [i, side] of ['left', 'right'].entries())
        routes[i].joy = paired.find(d => d.kind === side)?.mac ?? '';
    for (const { mac, kind } of paired) assignFree(routes, mac, kind);
    return routes;
}

export function sessionArgs(route) {
    const args = ['--session', '--device', route.joy, '--bluetooth', route.ev3,
        '--speed', String(route.speed), '--button-port', route.buttonPort];
    if (route.invertButton && route.buttonPort !== 'off') args.push('--invert-button');
    if (route.mode === 'drive') return [...args, '--ports', route.leftPort + route.rightPort];
    return [...args, '--x-port', route.xPort, '--y-port', route.yPort];
}

export class Config {
    constructor(file = join(process.env.XDG_STATE_HOME || join(homedir(), '.local/state'),
        'joyev3', 'routes.json')) {
        this.file = file;
    }

    read() {
        let text;
        try {
            text = readFileSync(this.file, 'utf8');
        } catch (error) {
            if (error.code === 'ENOENT') return null;
            throw error;
        }
        const { routes, kinds = {} } = JSON.parse(text);
        const hints = {};
        for (const [mac, kind] of Object.entries(kinds)) {
            if (['ev3', 'left', 'right'].includes(kind)) hints[address(mac)] = kind;
        }
        return { routes: validate(routes), kinds: hints };
    }

    write(routes, kinds) {
        mkdirSync(dirname(this.file), { recursive: true, mode: 0o700 });
        const tmp = `${this.file}.${process.pid}.tmp`;
        writeFileSync(tmp, JSON.stringify({ routes, kinds }, null, 2) + '\n', { mode: 0o600 });
        renameSync(tmp, this.file);
    }
}
