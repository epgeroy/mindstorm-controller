import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { PassThrough } from 'node:stream';
import { Controller } from './controller.mjs';

const left = 'CC:00:00:00:00:02', right = 'CC:00:00:00:00:01';
const a = '00:16:53:00:00:01', b = '00:16:53:00:00:02';
const custom = 'AA:BB:CC:11:22:33';
const device = (mac, kind, paired = true, connected = false) =>
    ({ mac, name: mac, kind, paired, connected });
const devices = () => [
    device(right, 'right', true, true), device(b, 'ev3'),
    device(left, 'left', true, true), device(a, 'ev3'),
];
const sample = { state: 'active', side: 'left', x: 0, y: -1, held: true, button: false, a: false, b: false, motors: [0, 35, 35, 0] };

async function setup(t, inventory = devices(), saved = null) {
    const calls = [], events = [], children = [];
    const bluez = {
        scanning: false, bluetooth: true,
        async read() { return { adapter: 'adapter', bluetooth: this.bluetooth, devices: inventory }; },
        startScan() { this.scanning = true; },
        stopScan() { this.scanning = false; },
        async trust(d) { calls.push(['trust', d.mac]); },
        async connect(d) { calls.push(['connect', d.mac]); d.connected = true; },
        async remove(d) { calls.push(['remove', d.mac]); inventory.splice(inventory.indexOf(d), 1); },
        async pair(adapter, mac, prompt) {
            calls.push(['pair', mac]);
            prompt({ kind: 'pin', text: 'Enter PIN code:' });
            await new Promise(resolve => { this.answer = resolve; });
            prompt(null);
            inventory.find(d => d.mac === mac).paired = true;
        },
        close() { this.closed = true; },
    };
    const config = {
        read: () => saved,
        write(routes, kinds) { this.saved = structuredClone({ routes, kinds }); },
    };
    function launch(file, args) {
        const child = Object.assign(new EventEmitter(), {
            file, args, stdout: new PassThrough(), stderr: new PassThrough(), signals: [],
            kill(signal) { this.signals.push(signal); },
        });
        children.push(child);
        return child;
    }
    const app = new Controller(event => events.push(structuredClone(event)), { bluez, config, launch });
    t.after(() => {
        app.close();
        for (const child of children) child.emit('close', 0);
    });
    await app.refresh(true);
    const command = (cmd, args) => app.command({ cmd, ...args });
    const latest = (type = 'snapshot') => events.findLast(event => event.type === type);
    return { app, command, latest, config, bluez, inventory, calls, events, children };
}

test('preassigns paired sides, limits assignments, retains explicit empty slots after reload', async t => {
    const extras = [device(custom, 'ev3'), device('BE:EF:00:00:00:00', undefined)];
    const { command, latest, children, config } = await setup(t, [...devices(), ...extras]);
    assert.deepEqual(latest().routes.map(r => [r.joy, r.ev3]), [[left, a], [right, b]]);
    assert.equal(latest().devices.length, 5);
    assert.deepEqual(children, []);
    await command('route', { index: 0, route: { ...latest().routes[0], joy: '', speed: 48 } });
    const restored = await setup(t, devices(), config.saved);
    assert.deepEqual(restored.latest().routes, latest().routes);
    assert.equal(restored.latest().routes[0].joy, '');
});

test('rejects duplicate addresses, malformed commands, motor collisions and invalid speeds atomically', async t => {
    const { command, latest, config } = await setup(t);
    const original = latest().routes;
    const saved = config.saved;
    for (const route of [null, 'invalid', []]) {
        await command('route', { index: 0, route });
        assert.match(latest('notice').text, /Route settings must be a JSON object/);
        assert.deepEqual(latest().routes, original);
        assert.equal(config.saved, saved);
    }
    for (const edit of [
        { joy: right.toLowerCase() }, { ev3: b }, { ev3: left }, { joy: a, ev3: left },
        { joy: 'CC:00:00:00:00:02\nconnect bad' }, { speed: 0 }, { speed: 100.5 },
        { leftPort: 'C' }, { rightPort: 'off' }, { buttonPort: 'B' }, { invertButton: 'false' },
        { mode: 'direct', xPort: 'B' }, { mode: 'direct', buttonPort: 'A' },
    ]) {
        await command('route', { index: 0, route: { ...original[0], ...edit } });
        assert.ok(latest('notice').error);
        assert.deepEqual(latest().routes, original);
    }
    await command('swap', { field: 'speed' });
    await command('route', { index: 2, route: original[0] });
    assert.deepEqual(latest().routes, original);
});

test('atomic swaps stop both children and reserve old devices until close, including a blank slot', async t => {
    const { command, latest, children, events } = await setup(t);
    await command('start', { index: 0 });
    await command('start', { index: 1 });
    await command('start', { index: 1 });
    assert.equal(children.length, 2);
    const before = events.length;
    await command('swap', { field: 'joy' });
    assert.equal(events.length, before + 1);
    assert.deepEqual(latest().routes.map(r => r.joy), [right, left]);
    assert.deepEqual(children.map(c => c.signals), [['SIGTERM'], ['SIGTERM']]);
    children[0].emit('close', 0);
    children[1].stdout.write(JSON.stringify(sample) + '\n');
    assert.equal(latest('input'), undefined);
    await command('start', { index: 0 });
    assert.equal(children.length, 2);
    children[1].emit('close', 0);
    await command('start', { index: 0 });
    assert.equal(children.length, 3);
    await command('route', { index: 0, route: { ...latest().routes[0], ev3: '' } });
    assert.deepEqual(children[2].signals, ['SIGTERM']);
    await command('swap', { field: 'ev3' });
    assert.deepEqual(latest().routes.map(r => r.ev3), [b, '']);
});

test('live commands use exact drive/direct arguments, publish acknowledged frames, and report failure', async t => {
    const { command, latest, children, app, bluez } = await setup(t);
    await command('route', { index: 1, route: {
        ...latest().routes[1], mode: 'direct', speed: 21, xPort: 'off', yPort: 'D', buttonPort: 'C', invertButton: true,
    } });
    await command('start', { index: 0 });
    await command('start', { index: 1 });
    assert.equal(children[0].file, './joyev3');
    assert.deepEqual(children[0].args, ['--session', '--device', left, '--bluetooth', a, '--speed', '35',
        '--button-port', 'off', '--ports', 'BC']);
    assert.deepEqual(children[1].args, ['--session', '--device', right, '--bluetooth', b, '--speed', '21',
        '--button-port', 'C', '--invert-button', '--x-port', 'off', '--y-port', 'D']);
    assert.equal(latest().sessions[0].state, 'connecting');
    assert.equal(latest('input'), undefined);
    children[0].stdout.write(JSON.stringify(sample) + '\n');
    assert.deepEqual(latest('input'), { type: 'input', index: 0, ...sample });
    assert.equal(latest().sessions[0].state, 'active');
    const opening = { ...sample, side: 'right', y: 0, b: true, motors: [0, 0, 21, 0] };
    children[1].stdout.write(JSON.stringify(opening) + '\n');
    assert.deepEqual(latest('input'), { type: 'input', index: 1, ...opening });
    children[0].stderr.write('Lost EV3 reply.\n');
    children[0].emit('close', 1);
    assert.deepEqual(latest().sessions[0], { state: 'error', error: 'Lost EV3 reply.' });
    assert.equal(children[1].signals.length, 0);
    app.close();
    assert.deepEqual(children[1].signals, ['SIGTERM']);
    assert.ok(bluez.closed);
});

test('custom manual brick can pair while Stop and Answer pass through, and never uses profile Connect', async t => {
    const { command, latest, config, calls, children } = await setup(t, [
        device(left, 'left', true, true), device(a, 'ev3'), device(custom, undefined, false),
    ]);
    await command('start', { index: 0 });
    const pairing = command('pair', { kind: 'ev3', mac: custom.toLowerCase() });
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(latest().prompt.kind, 'pin');
    assert.ok(latest().busy);
    await command('stopAll');
    assert.deepEqual(children[0].signals, ['SIGTERM']);
    await command('answer', { value: '1234' });
    await pairing;
    assert.equal(latest().prompt, null);
    assert.equal(latest().busy, '');
    assert.equal(latest().routes[1].ev3, custom);
    assert.equal(config.saved.kinds[custom], 'ev3');
    await command('connect', { kind: 'ev3', mac: custom });
    assert.equal(latest().devices.find(d => d.mac === custom).connected, false);
    assert.deepEqual(calls, [['pair', custom], ['trust', custom]]);
    await command('remove', { kind: 'ev3', mac: custom });
    assert.equal(latest().routes[1].ev3, '');
    assert.equal(config.saved.kinds[custom], undefined);
});

test('manual pair temporarily discovers an unknown address and reuses an existing bond', async t => {
    const { command, latest, bluez, inventory, calls } = await setup(t, [device(right, 'right')]);
    bluez.startScan = function () {
        this.scanning = true;
        inventory.push(device(custom, undefined));
    };
    await command('pair', { kind: 'ev3', mac: custom });
    assert.equal(latest().routes[1].ev3, custom);
    assert.equal(latest().scanning, false);
    assert.deepEqual(calls, [['trust', custom]]);
});

test('opens the Joy-Con input profile even when pairing leaves a temporary Bluetooth link', async t => {
    const joy = device(right, 'right', false);
    const { command, latest, bluez } = await setup(t, [joy]);
    bluez.pair = async () => { joy.paired = joy.connected = true; };
    let profileOpen = false;
    bluez.connect = async () => { profileOpen = true; };
    await command('pair', { mac: right, kind: 'right' });
    // Once the pairing link closes, only an open profile keeps the pad connected.
    joy.connected = profileOpen;
    await command('refresh');
    assert.equal(latest().devices[0].connected, true);
});

test('a failed Joy-Con reconnect offers recovery without removing the bond', async t => {
    const { command, latest, bluez, calls } = await setup(t, [device(right, 'right')]);
    bluez.connect = async () => {
        throw new Error('Command failed: busctl call ...\nCall failed: br-connection-create-socket');
    };
    await command('connect', { mac: right, kind: 'right' });
    assert.match(latest('notice').text, /Joy-Con \(R\).*SYNC/);
    assert.equal(latest().devices[0].connected, false);
    assert.equal(latest().devices[0].paired, true);
    assert.deepEqual(calls, []);
});

test('counts existing bonds before pairing, reconnects without re-pairing, updates scan and radio state', async t => {
    const all = devices();
    all[0].connected = false;
    const { calls, command, latest, bluez } = await setup(t, [...all, device(custom, 'left', false)]);
    await command('scan', { enabled: true });
    assert.equal(latest().scanning, true);
    await command('pair', { mac: custom, kind: 'left' });
    assert.match(latest('notice').text, /already paired/);
    await command('connect', { mac: right, kind: 'right' });
    assert.deepEqual(calls, [['connect', right]]);
    assert.equal(latest().devices.find(d => d.mac === right).connected, true);
    bluez.bluetooth = false;
    await command('refresh');
    assert.equal(latest().bluetooth, false);
    assert.equal(latest().scanning, false);
});
