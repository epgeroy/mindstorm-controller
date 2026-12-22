import { execFile, spawn } from 'node:child_process';
import { promisify, stripVTControlCharacters } from 'node:util';

const exec = promisify(execFile);
const DEVICE = 'org.bluez.Device1';
const ADAPTER = 'org.bluez.Adapter1';

function identify(mac, props) {
    const product = props.Modalias?.data?.match(/v057ep(2006|2007)/i);
    if (product) return product[1] === '2006' ? 'left' : 'right';
    for (const name of [props.Name?.data, props.Alias?.data]) {
        const joy = name?.match(/\bJoy[- ]?Con\s*\(([LR])\)/i);
        if (joy) return joy[1].toUpperCase() === 'L' ? 'left' : 'right';
        if (/\bEV3/i.test(name)) return 'ev3';
    }
    // Stock LEGO bricks can have arbitrary user-assigned names.
    if (mac.startsWith('00:16:53:')) return 'ev3';
}

// One ObjectManager read gets names, bonds and actual link status together.
// Retain unclassified entries internally so a manual MAC can resolve them.
export function inventory(objects) {
    const adapters = Object.entries(objects).filter(([, obj]) => obj[ADAPTER]);
    const selected = adapters.find(([, obj]) => obj[ADAPTER].Powered.data) ?? adapters[0];
    if (!selected) return { bluetooth: false, devices: [] };
    const [path, obj] = selected;
    const adapter = obj[ADAPTER].Address.data;
    const bluetooth = obj[ADAPTER].Powered.data;
    const devices = [];
    for (const [devicePath, interfaces] of Object.entries(objects)) {
        const props = interfaces[DEVICE];
        if (props?.Adapter?.data !== path) continue;
        const mac = props.Address.data.toUpperCase();
        devices.push({
            mac, name: props.Alias?.data || props.Name?.data || mac,
            kind: identify(mac, props), paired: props.Paired?.data === true,
            connected: props.Connected?.data === true, path: devicePath,
        });
    }
    return { bluetooth, adapter, devices };
}

// bluetoothctl's agent is interactive even with pipes, provided no command
// appears in argv. Prompts have ANSI escapes, may repeat on redraw, and
// usually do not end with a newline. Never forward arbitrary input to it.
export function agentPrompt(text) {
    const match = text.match(/\[agent\]\s*(Enter PIN code:|Enter passkey[^:\r\n]*:|(?:Confirm passkey \d+|Accept pairing|Authorize service [\w-]+) \(yes\/no\):)/i);
    if (match) return { kind: /^Enter/i.test(match[1]) ? 'pin' : 'confirm', text: match[1] };
}

export class BlueZ {
    constructor(onChange, notice, launch = spawn) {
        this.onChange = onChange;
        this.notice = notice;
        this.launch = launch;
        this.abort = new AbortController();
    }

    async bus(...args) {
        const { stdout } = await exec('busctl', ['--system', '--json=short', ...args], {
            signal: this.abort.signal, timeout: 25000, maxBuffer: 8 * 1024 * 1024,
        });
        return stdout;
    }

    async read() {
        const reply = await this.bus('call', 'org.bluez', '/',
            'org.freedesktop.DBus.ObjectManager', 'GetManagedObjects');
        return inventory(JSON.parse(reply).data[0]);
    }

    connect(device) {
        return this.bus('call', 'org.bluez', device.path, DEVICE, 'Connect');
    }

    trust(device) {
        return this.bus('set-property', 'org.bluez', device.path, DEVICE, 'Trusted', 'b', 'true');
    }

    remove(device) {
        return this.bus('call', 'org.bluez', device.path.split('/dev_')[0],
            ADAPTER, 'RemoveDevice', 'o', device.path);
    }

    terminal(adapter, command) {
        const child = this.launch('bluetoothctl', ['--agent', 'KeyboardDisplay'], {
            env: { ...process.env, LC_ALL: 'C', TERM: 'dumb', COLUMNS: '256',
                XDG_CACHE_HOME: '/dev/null' }, // Disable readline history.
        });
        child.stdout.setEncoding('utf8');
        child.stderr.setEncoding('utf8');
        child.stdin.on('error', () => {}); // EPIPE on exit; handled by close.
        child.stdin.write(`select ${adapter}\n${command}\n`);
        return child;
    }

    get scanning() {
        return Boolean(this.scanner);
    }

    startScan(adapter) {
        if (this.scanner) return;
        const child = this.scanner = this.terminal(adapter, 'scan on');
        let tail = '';
        const failed = message => {
            if (child !== this.scanner) return;
            this.stopScan();
            this.notice(message, true);
            this.onChange();
        };
        const receive = chunk => {
            tail = (tail + chunk).slice(-4096);
            const error = stripVTControlCharacters(tail).match(/Failed to start discovery[^\r\n]*|No default controller available|Controller \S+ not available/);
            if (error) failed(error[0]);
        };
        child.stdout.on('data', receive);
        child.stderr.on('data', receive);
        child.on('error', e => failed(e.message));
        child.on('close', () => failed('Bluetooth discovery stopped.'));
    }

    stopScan() {
        const child = this.scanner;
        this.scanner = null;
        // Discovery belongs to this D-Bus client. Closing it releases just
        // our discovery session, even when the desktop is also scanning.
        child?.kill();
    }

    pair(adapter, mac, prompt) {
        return new Promise((resolve, reject) => {
            const child = this.agent = this.terminal(adapter, `pair ${mac}`);
            const timeout = setTimeout(() => finish(new Error('Pairing timed out.')), 90000);
            let tail = '';
            const finish = error => {
                if (child !== this.agent) return;
                clearTimeout(timeout);
                this.agent = this.reply = null;
                child.kill();
                prompt(null);
                if (error) reject(error);
                else resolve();
            };
            const receive = chunk => {
                if (child !== this.agent) return;
                tail = (tail + chunk).slice(-8192);
                const text = stripVTControlCharacters(tail);
                const error = text.match(/Failed to (?:pair|register agent|connect)[^\r\n]*|Device \S+ not available|No default controller available|Request canceled/);
                if (error) return finish(new Error(error[0]));
                if (/Pairing successful|Connection successful/.test(text)) return finish();
                const display = text.match(/\[agent\]\s*(?:PIN code|Passkey):\s*(\d+)[\r\n]/i);
                if (display) {
                    this.notice(`Enter ${display[1]} on the device.`);
                    tail = '';
                }
                const next = agentPrompt(text);
                if (!next || this.reply) return;
                this.reply = value => {
                    if (value === '') return finish(new Error('Pairing canceled.'));
                    if (next.kind === 'confirm') {
                        if (!['yes', 'no'].includes(value)) throw new Error('Answer yes or no.');
                    } else if (typeof value !== 'string' || !/^\d{1,16}$/.test(value)) {
                        throw new Error('Enter the numeric Bluetooth PIN.');
                    }
                    this.reply = null;
                    tail = '';
                    prompt(null);
                    child.stdin.write(`${value}\n`);
                };
                prompt(next);
            };
            child.stdout.on('data', receive);
            child.stderr.on('data', receive);
            child.on('error', finish);
            child.on('close', () => finish(new Error('Bluetooth pairing interrupted.')));
        });
    }

    answer(value) {
        if (!this.reply) throw new Error('No Bluetooth question is pending.');
        this.reply(value);
    }

    close() {
        this.abort.abort();
        this.stopScan();
        this.agent?.kill();
    }
}
