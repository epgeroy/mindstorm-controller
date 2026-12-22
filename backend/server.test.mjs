import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';

test('stdio server persists routes and terminates its worker on stdin EOF', { timeout: 6000 }, async t => {
    const root = mkdtempSync(fileURLToPath(new URL('./.test-', import.meta.url)));
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const mac = '00:16:53:00:00:01';
    const joy = '01:11:22:33:44:55';
    const device = (address, name, connected) => ({
        'org.bluez.Device1': {
            Adapter: { data: '/hci0' }, Address: { data: address }, Name: { data: name },
            Paired: { data: true }, Connected: { data: connected },
        },
    });
    const data = [{
        '/hci0': { 'org.bluez.Adapter1': { Powered: { data: true }, Address: { data: '00:AA:BB:CC:DD:EE' } } },
        '/hci0/dev_0': device(mac, 'Car', false), '/hci0/dev_1': device(joy, 'Joy-Con (L)', true),
    }];
    const executable = (name, code) => writeFileSync(join(root, name),
        `#!${process.execPath}\n${code}`, { mode: 0o700 });
    executable('busctl', `console.log(JSON.stringify(${JSON.stringify({ data })}));`);
    executable('joyev3', `
        process.on('SIGTERM', () => {
            require('node:fs').writeFileSync('stopped', 'yes');
            process.exit(0);
        });
        console.log(JSON.stringify({state:'locked', side:'left', x:0, y:0,
            held:false, button:false, motors:[0,0,0,0]}));
        setTimeout(() => process.exit(1), 5000);
    `);
    const server = fileURLToPath(new URL('./server.mjs', import.meta.url));
    const child = spawn(process.execPath, [server], {
        // No real system tools, Bluetooth, user settings or joyev3 in this environment.
        cwd: root, env: { PATH: root, HOME: root, XDG_STATE_HOME: join(root, 'state') },
    });
    const closed = once(child, 'close');
    t.after(() => child.kill());
    const lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]();
    const next = async () => JSON.parse((await lines.next()).value);
    const startup = await next();
    assert.equal(startup.type, 'snapshot', startup.text);
    assert.equal(startup.routes[0].joy, joy);
    assert.equal(startup.routes[0].ev3, mac);
    child.stdin.write('bad JSON\n');
    assert.equal((await next()).error, true);
    child.stdin.write(JSON.stringify({ cmd: 'route', index: 0, route: { ...startup.routes[0], speed: 19 } }) + '\n');
    assert.equal((await next()).routes[0].speed, 19);
    const saved = JSON.parse(readFileSync(join(root, 'state', 'joyev3', 'routes.json'), 'utf8'));
    assert.equal(saved.routes[0].speed, 19);
    child.stdin.write('{"cmd":"start","index":0}\n');
    assert.equal((await next()).sessions[0].state, 'connecting');
    assert.equal((await next()).sessions[0].state, 'locked');
    assert.equal((await next()).type, 'input');
    child.stdin.end();
    assert.deepEqual(await closed, [0, null]);
    assert.equal(readFileSync(join(root, 'stopped'), 'utf8'), 'yes');
});
