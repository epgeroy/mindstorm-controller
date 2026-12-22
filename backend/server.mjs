import { createInterface } from 'node:readline';
import { Controller } from './controller.mjs';

let closed = false;
const controller = new Controller(message => {
    if (!closed) process.stdout.write(JSON.stringify(message) + '\n');
});
const input = createInterface({ input: process.stdin, crlfDelay: Infinity });
let timer;
function close() {
    if (closed) return;
    closed = true;
    clearTimeout(timer);
    controller.close();
    input.close();
    process.stdin.destroy();
}
for (const signal of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(signal, close);
process.stdout.on('error', close);
input.on('close', close);

// Do not serialize commands behind pairing: answers and Stop must get through.
input.on('line', line => {
    try {
        void controller.command(JSON.parse(line));
    } catch {
        controller.notice('Invalid JSON command.', true);
    }
});

async function poll(startup = false) {
    await controller.refresh(startup);
    if (!closed) timer = setTimeout(poll, controller.bluez.scanning ? 800 : 2500);
}
void poll(true);
