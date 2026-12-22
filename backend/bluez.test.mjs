import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { PassThrough } from 'node:stream';
import { BlueZ, inventory } from './bluez.mjs';

const adapter = 'AA:10:20:30:40:50';
const mac = '00:16:53:12:34:56';
const property = data => ({ data });

test('ObjectManager selects a powered adapter and separates Connected from Paired', () => {
    const device = (address, name, paired, connected, extra) => ({
        'org.bluez.Device1': {
            Adapter: property('/hci1'), Address: property(address), Name: property(name),
            Paired: property(paired), Connected: property(connected), ...extra,
        },
    });
    const result = inventory({
        '/hci0': { 'org.bluez.Adapter1': { Powered: property(false) } },
        '/hci1': { 'org.bluez.Adapter1': { Powered: property(true), Address: property(adapter) } },
        '/hci1/dev_0': device(mac, 'WALL-E', true, false),
        '/hci1/dev_1': device('ab:00:00:00:00:01', 'Joy-Con (L)', false, true, { Alias: property('Blue') }),
        '/hci1/dev_2': device('AB:00:00:00:00:02', 'Custom', true, true, { Modalias: property('usb:v057Ep2007d0001') }),
        '/hci1/dev_3': device('AB:00:00:00:00:03', 'Phone', true, true),
    });
    assert.equal(result.adapter, adapter);
    assert.deepEqual(result.devices.map(d => [d.name, d.kind, d.paired, d.connected]), [
        ['WALL-E', 'ev3', true, false], ['Blue', 'left', false, true],
        ['Custom', 'right', true, true], ['Phone', undefined, true, true],
    ]);
    assert.equal(result.devices[1].mac, 'AB:00:00:00:00:01');
    assert.deepEqual(inventory({}), { bluetooth: false, devices: [] });
});

function harness() {
    const prompts = [], notices = [], commands = [];
    const child = Object.assign(new EventEmitter(), {
        stdin: new PassThrough(), stdout: new PassThrough(), stderr: new PassThrough(),
        kill() { this.killed = true; },
    });
    child.stdin.on('data', chunk => commands.push(chunk.toString()));
    const bluez = new BlueZ(() => {}, text => notices.push(text), () => child);
    const pair = () => bluez.pair(adapter, mac, prompt => prompts.push(prompt));
    return { bluez, child, commands, prompts, pair, notices };
}

test('interactive pairing handles split ANSI prompts, redraws and validated replies', async () => {
    const { bluez, child, commands, prompts, pair } = harness();
    const pending = pair();
    child.stdout.write('\x1b[0;94m[ag');
    child.stdout.write('ent]\x1b[0m Enter PIN code: ');
    child.stdout.write('\r[agent] Enter PIN code: ');
    assert.deepEqual(prompts, [{ kind: 'pin', text: 'Enter PIN code:' }]);
    assert.throws(() => bluez.answer('1234\nremove all'));
    bluez.answer('0123');
    child.stdout.write('[agent] Confirm passkey 000123 (yes/no):');
    assert.equal(prompts.at(-1).kind, 'confirm');
    assert.throws(() => bluez.answer('maybe'));
    bluez.answer('yes');
    child.stdout.write('[agent] Authorize service 1234-abcd (yes/no):');
    bluez.answer('no');
    child.stdout.write('Pairing successful\n');
    await pending;
    assert.deepEqual(commands, [`select ${adapter}\npair ${mac}\n`, '0123\n', 'yes\n', 'no\n']);
    assert.equal(prompts.at(-1), null);
    assert.ok(child.killed);
});

test('empty PIN cancels without sending another shell command; BlueZ failures propagate', async () => {
    const { pair, bluez, child, commands } = harness();
    const pending = pair();
    child.stdout.write('[agent] Enter passkey (number in 0-999999):');
    bluez.answer('');
    await assert.rejects(pending, /canceled/);
    assert.equal(commands.length, 1);
    assert.ok(child.killed);
    const failure = harness();
    const retry = failure.pair();
    failure.child.stdout.write('Failed to pair: org.bluez.Error.AuthenticationFailed\n');
    await assert.rejects(retry, /AuthenticationFailed/);
});

test('scan is idempotent and drops the discovery client on error or stop', () => {
    const { bluez, child, notices, commands } = harness();
    bluez.startScan(adapter);
    bluez.startScan(adapter);
    assert.deepEqual(commands, [`select ${adapter}\nscan on\n`]);
    assert.ok(bluez.scanning);
    child.stdout.write('Failed to start discovery: org.bluez.Error.NotReady\n');
    assert.equal(bluez.scanning, false);
    assert.ok(child.killed);
    assert.match(notices[0], /NotReady/);
    const normal = harness();
    normal.bluez.startScan(adapter);
    normal.bluez.stopScan();
    assert.ok(normal.child.killed);
    assert.equal(normal.notices.length, 0);
});
