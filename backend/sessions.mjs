import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { sessionArgs } from './routes.mjs';

const idle = () => ({ state: 'idle', error: '' });

function parseInput(line, index) {
    const { state, side, x, y, held, button, a = false, b = false, motors } = JSON.parse(line);
    if (!['locked', 'ready', 'active'].includes(state) || !['left', 'right'].includes(side)
        || !Number.isFinite(x) || !Number.isFinite(y) || typeof held !== 'boolean'
        || typeof button !== 'boolean' || typeof a !== 'boolean' || typeof b !== 'boolean'
        || !Array.isArray(motors)
        || motors.length !== 4 || !motors.every(Number.isFinite))
        throw new Error('Invalid session data.');
    return { type: 'input', index, state, side, x, y, held, button, a, b, motors };
}

export class Sessions {
    constructor(snapshot, send, launch = spawn) {
        this.snapshot = snapshot;
        this.send = send;
        this.launch = launch;
        this.status = [idle(), idle()];
        this.running = [null, null];
    }

    uses(mac) {
        return this.running.some(run => run && [run.joy, run.ev3].includes(mac));
    }

    start(index, route, devices) {
        const { joy, ev3 } = route;
        if (!joy || !ev3) throw new Error('Choose a Joy-Con and an EV3 first.');
        if (this.running[index] || this.uses(joy) || this.uses(ev3))
            throw new Error('Session running or still stopping. Wait for it to exit.');
        const controller = devices.find(d => d.mac === joy);
        const brick = devices.find(d => d.mac === ev3);
        if (!controller?.paired || controller.kind === 'ev3' || !brick?.paired || brick.kind !== 'ev3')
            throw new Error('Pair both devices first.');
        if (!controller.connected) throw new Error('Wake and connect the Joy-Con first.');
        // The EV3 does not expose an auto-connectable BlueZ profile. joyev3
        // establishes RFCOMM itself, so its Connected flag can still be false.
        const child = this.launch('./joyev3', sessionArgs(route), { stdio: ['ignore', 'pipe', 'pipe'] });
        const run = this.running[index] = { child, joy, ev3, stopping: false };
        this.status[index] = { state: 'connecting', error: '' };
        this.snapshot();

        let stderr = '';
        child.stderr.setEncoding('utf8');
        child.stderr.on('data', text => { stderr = (stderr + text).slice(-2048); });
        child.on('error', error => { stderr = error.message; });
        const timeout = () => this.stop(index, 'No response from joyev3.');
        run.timer = setTimeout(timeout, 30000);
        createInterface({ input: child.stdout }).on('line', line => {
            if (run.stopping) return;
            let input;
            try {
                input = parseInput(line, index);
            } catch {
                this.stop(index, 'Invalid response from joyev3. Rebuild the bridge.');
                return;
            }
            clearTimeout(run.timer);
            run.timer = setTimeout(timeout, 3000);
            if (input.state !== this.status[index].state) {
                this.status[index] = { state: input.state, error: '' };
                this.snapshot();
            }
            this.send(input);
        });
        child.once('close', (code, signal) => {
            clearTimeout(run.timer);
            this.running[index] = null;
            if (!run.stopping) {
                const error = stderr.trim() || `joyev3 exited (${signal ?? code}).`;
                this.status[index] = { state: 'error', error };
            }
            this.snapshot();
        });
    }

    stop(index, error = '') {
        const run = this.running[index];
        if (run && !run.stopping) {
            // Reserve both old MACs until close, even after an atomic swap.
            run.stopping = true;
            clearTimeout(run.timer);
            run.timer = setTimeout(() => run.child.kill('SIGKILL'), 1500);
            run.child.kill('SIGTERM');
        }
        this.status[index] = error ? { state: 'error', error } : idle();
        if (error) this.snapshot();
    }

    stopAll() {
        this.stop(0);
        this.stop(1);
    }
}
