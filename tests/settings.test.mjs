// Node test of js/beast/settings.js and its place in beast.js (phase 4 plan 5d E4; TCM release 1 plan B2):
// the list's settings, Lua's pushes, a mod's own reader on its page handle, BEAST's own through
// beastSettings, listeners and their errors.
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSettings, beastSettings, setActive, BEAST_OWNER } from '../packs/BEAST/UI/UIGameface/js/beast/settings.js';
import { createPage, ASK_MS } from '../packs/BEAST/UI/UIGameface/js/beast/beast.js';

const LIST_SETTINGS = [
    { owner: 'BEAST', fields: [{ key: 'actionPause', type: 'number', default: 1.5, min: 1, max: 10 }], values: { actionPause: 1.5 } },
    { owner: 'Tcm', fields: { 1: { key: 'duration', type: 'choice', options: ['longest', 'default'], default: 'longest' } }, values: { duration: 'longest' } },
];

test('the list\'s settings: values and fields per owner; Lua\'s empty-table objects read as lists', () => {
    const s = createSettings();
    assert.equal(s.get('BEAST', 'actionPause'), undefined, 'nothing before the list');
    s.onList(LIST_SETTINGS);
    assert.equal(s.get('BEAST', 'actionPause'), 1.5);
    assert.equal(s.handle('Tcm').get('duration'), 'longest');
    assert.deepEqual(s.handle('Tcm').fields().map(f => f.key), ['duration']);
    assert.deepEqual(s.owners(), ['BEAST', 'Tcm']);
    s.onList({});
    assert.equal(s.get('BEAST', 'actionPause'), 1.5, 'an empty list changes nothing');
});

test('a push changes the value and tells that owner\'s listeners; the same value again tells nobody', () => {
    const s = createSettings();
    s.onList(LIST_SETTINGS);
    const heard = [];
    const stop = s.handle('BEAST').onChange((k, v) => heard.push(`${k}=${v}`));
    s.handle('Tcm').onChange((k, v) => heard.push(`tcm:${k}=${v}`));
    s.onPush({ owner: 'BEAST', key: 'actionPause', value: 2 });
    s.onPush({ owner: 'BEAST', key: 'actionPause', value: 2 });
    s.onPush(JSON.stringify({ owner: 'Tcm', key: 'duration', value: 'default' }));
    assert.deepEqual(heard, ['actionPause=2', 'tcm:duration=default']);
    stop();
    s.onPush({ owner: 'BEAST', key: 'actionPause', value: 3 });
    assert.deepEqual(heard, ['actionPause=2', 'tcm:duration=default'], 'removed');
    assert.equal(s.get('BEAST', 'actionPause'), 3);
    s.onPush('not json');
    s.onPush({ owner: 'BEAST' });
    assert.equal(s.get('BEAST', 'actionPause'), 3, 'a push that isn\'t one is ignored');
});

test('a listener registered before the list hears the list\'s values; one that throws is reported, the next still runs', () => {
    const reports = [];
    const s = createSettings({ report: (mod, st, text) => reports.push(`${mod}\t${st}\t${text}`) });
    const heard = [];
    s.handle('BEAST').onChange(() => { throw new Error('boom'); });
    s.handle('BEAST').onChange((k, v) => heard.push(`${k}=${v}`));
    s.onList(LIST_SETTINGS);
    assert.deepEqual(heard, ['actionPause=1.5']);
    assert.deepEqual(reports, ['BEAST\tfail\ta settings listener: boom']);
});

test('beastSettings reads the active page\'s BEAST settings; with none, undefined and a no-op', () => {
    setActive(null);
    assert.equal(beastSettings.get('actionPause'), undefined);
    assert.equal(typeof beastSettings.onChange(() => {}), 'function');
    const s = createSettings();
    setActive(s);
    s.onList(LIST_SETTINGS);
    assert.equal(beastSettings.get('actionPause'), 1.5);
    const heard = [];
    beastSettings.onChange((k, v) => heard.push(v));
    s.onPush({ owner: BEAST_OWNER, key: 'actionPause', value: 1.2 });
    assert.deepEqual(heard, [1.2]);
    setActive(null);
});

// beast.js: the list's settings before start(mod); BEAST_Settings pushes; the page handle's settings
function fakePage(scripts) {
    let now = 0;
    let nextId = 1;
    const timers = new Map();
    const handlers = {};
    const sent = [];
    const env = {
        engine: { on: (n, fn) => { handlers[n] = fn; }, trigger: (n, a) => { sent.push([n, a]); } },
        now: () => now,
        setInterval: (fn, n) => { const id = nextId++; timers.set(id, { at: now + n, fn, every: n }); return id; },
        clearInterval: id => timers.delete(id),
        setTimeout: (fn, n) => { const id = nextId++; timers.set(id, { at: now + n, fn }); return id; },
        clearTimeout: id => timers.delete(id),
        importScript: path => new Promise(resolve => env.setTimeout(() => resolve((scripts[path] || {}).module || {}), 5)),
        addStyle: () => {},
        showLine: () => {},
    };
    async function advance(n) {
        for (let i = 0; i < n; i++) {
            now += 1;
            for (const [id, t] of [...timers]) {
                if (timers.has(id) && t.at <= now) {
                    if (t.every) t.at += t.every;
                    else timers.delete(id);
                    t.fn();
                }
            }
            await new Promise(r => setImmediate(r));
        }
    }
    return { p: createPage(env), advance, deliver: (n, a) => handlers[n](a), sent };
}

test('beast.js: start(mod) gets its settings, read before it starts; a push reaches it; a mod without settings gets null', async () => {
    const seen = [];
    let tcm = null;
    const f = fakePage({
        'js/mods/tcm/main.js': { module: { start: mod => { tcm = mod; seen.push(mod.settings.get('duration')); } } },
        'js/mods/plain/main.js': { module: { start: mod => { seen.push(mod.settings); } } },
    });
    f.p.start();
    f.deliver('BEAST_List', {
        where: 'hub', via: 'push', beast: '0.1.0',
        mods: [
            { name: 'Tcm', version: '0.1.0', css: [], scripts: ['js/mods/tcm/main.js'], settings: true },
            { name: 'Plain', version: '0.1.0', css: [], scripts: ['js/mods/plain/main.js'] },
        ],
        settings: LIST_SETTINGS,
    });
    await f.advance(ASK_MS + 50);
    assert.deepEqual(seen, ['longest', null]);
    const heard = [];
    tcm.settings.onChange((k, v) => heard.push(`${k}=${v}`));
    f.deliver('BEAST_Settings', { owner: 'Tcm', key: 'duration', value: 'default' });
    assert.deepEqual(heard, ['duration=default']);
    assert.equal(f.p.settings.get('BEAST', 'actionPause'), 1.5, 'BEAST\'s own on the page');
});
