// BEAST's settings page (js/beast/settingspage.js; Trade Center Master release 1 plan B5), with BEAST's real pages
// (pages.js) and settings (settings.js), on a small fake DOM: the gear opens it over a mod's page; BEAST's section, then
// the mod's; each control's write as Lua reads it; Lua's pushes shown; Copy, Paste, Forget and their answers; Esc and
// the trade centre closing.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createPages, CANCEL, TRADE_ROOT } from '../packs/BEAST/UI/UIGameface/js/beast/pages.js';
import { createSettings } from '../packs/BEAST/UI/UIGameface/js/beast/settings.js';
import { createSettingsPage, parseNumber, valueText, TITLE } from '../packs/BEAST/UI/UIGameface/js/beast/settingspage.js';

function node(tag = 'div') {
    const classes = new Set();
    const listeners = {};
    const n = {
        tag, children: [], textContent: '', value: '', type: '',
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        get firstChild() { return n.children[0] || null; },
        appendChild(c) { n.children.push(c); c.parentNode = n; return c; },
        removeChild(c) { n.children.splice(n.children.indexOf(c), 1); return c; },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        fire(ev, extra = {}) { for (const fn of listeners[ev] || []) fn({ stopPropagation() {}, preventDefault() {}, ...extra }); },
        querySelector(sel) { return n.all(sel)[0] || null; },
        all(sel) {
            const cls = sel.replace(/^\./, '');
            const out = [];
            for (const c of n.children) {
                if (c.classList.contains(cls)) out.push(c);
                out.push(...c.all(sel));
            }
            return out;
        },
    };
    return n;
}

const SETTINGS = [
    { owner: 'BEAST', fields: [{ key: 'actionPause', type: 'number', default: 1.5, min: 1, max: 10, help: 'Seconds between actions' }], values: { actionPause: 1.5 } },
    { owner: 'Tcm', fields: [
        { key: 'priceRule', type: 'choice', options: ['recommended', 'odd;one'], default: 'recommended', help: 'Default price' },
        { key: 'recommendedPct', type: 'number', default: -3, min: -50, max: 50, help: 'Recommended ±%' },
        { key: 'quiet', type: 'boolean', default: false },
    ], values: { priceRule: 'recommended', recommendedPct: -3, quiet: false } },
];

function setup() {
    const body = node('body');
    const doc = { body, createElement: tag => node(tag), querySelector: sel => body.querySelector(sel) };
    const market = body.appendChild(node());
    market.className = TRADE_ROOT;
    const sent = [];
    const reports = [];
    const settings = createSettings({ report: () => {} });
    settings.onList(SETTINGS);
    let sp = null;
    const pages = createPages({
        document: doc, report: (m, s, t) => reports.push(`${m} ${s} ${t}`), trigger: (n, v) => sent.push([n, v]),
        setInterval: () => 1, clearInterval: () => {}, openSettings: mod => sp.open(mod),
        // each Esc a second after the last: separate presses (pages.js ESC_GAP_MS)
        now: (() => { let t = 0; return () => (t += 1000); })(),
    });
    pages.onList([{ name: 'Tcm', pages: [{ name: 'Desk', title: 'Trade Center Master - Sales Desk' }] }, { name: 'Plain', pages: [{ name: 'P', title: 'Plain' }] }]);
    sp = createSettingsPage({ document: doc, pages, settings, trigger: (n, v) => sent.push([n, v]), report: () => {} });
    const desk = pages.handle('Tcm').get('Desk');
    return { body, market, sent, settings, pages, sp, desk };
}

const sections = s => s.sp.page().body.children;
const rowsOf = sec => sec.children.filter(c => c.classList.contains('BEAST_setRow'));

test('numbers typed in a box; a choice\'s text as Lua reads it', () => {
    assert.equal(parseNumber('2.5'), 2.5);
    assert.equal(parseNumber(' -3 '), -3);
    assert.equal(parseNumber('1,000,000'), 1000000);
    assert.equal(parseNumber('.5'), 0.5);
    for (const bad of ['', 'abc', '1,00', '1.2.3', '-', '+']) assert.equal(parseNumber(bad), null, bad);
    assert.equal(valueText({ type: 'choice' }, 'odd;one'), 'odd%3Bone');
    assert.equal(valueText({ type: 'choice' }, '50%\n'), '50%25%0A');
    assert.equal(valueText({ type: 'boolean' }, true), 'true');
    assert.equal(valueText({ type: 'number' }, 1.5), '1.5');
});

test('the gear on a mod\'s page opens the settings page over it: BEAST\'s section, then the mod\'s', () => {
    const s = setup();
    s.desk.show();
    const gear = s.desk.element.querySelector('.BEAST_pageGear');
    assert.ok(gear, 'a mod\'s page has the gear');
    gear.fire('click');
    const page = s.sp.page();
    assert.equal(page.isShown(), true);
    assert.equal(s.desk.isShown(), true, 'the mod\'s page stays under it');
    assert.equal(page.element.querySelector('.BEAST_pageTitle').textContent, TITLE);
    assert.ok(page.element.classList.contains('BEAST_pageOver'));
    assert.equal(page.element.querySelector('.BEAST_pageGear'), null, 'no gear on the settings page itself');
    assert.deepEqual(sections(s).map(sec => sec.querySelector('.BEAST_setOwner').textContent), ['BEAST', 'Tcm']);
    const labels = sections(s).flatMap(sec => rowsOf(sec).map(r => (r.children[0] || {}).textContent));
    assert.deepEqual(labels.filter(l => l !== 'Copy'), ['Seconds between actions', 'Default price', 'Recommended ±%', 'quiet'], 'help text, else the key');
    // a mod with no settings: BEAST's section only
    s.pages.handle('Plain').get('P').show();
    s.sp.open('Plain');
    assert.deepEqual(sections(s).map(sec => sec.querySelector('.BEAST_setOwner').textContent), ['BEAST']);
});

test('each control writes as Lua reads it; Lua\'s push is what shows', () => {
    const s = setup();
    s.desk.show();
    s.sp.open('Tcm');
    const [beast, tcm] = sections(s);
    const pause = beast.querySelector('.BEAST_setNumber');
    assert.equal(pause.value, '1.5');
    pause.value = '2.5';
    pause.fire('keydown', { key: 'Enter' });
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsSet', 'BEAST\tactionPause\t2.5']);
    assert.equal(pause.value, '2.5', 'the box keeps what was typed until Lua answers');
    s.settings.onPush({ owner: 'BEAST', key: 'actionPause', value: 2.5 });
    pause.value = 'abc';
    pause.fire('blur');
    assert.equal(pause.value, '2.5', 'text that isn\'t a number: the box shows Lua\'s value again');
    assert.equal(s.sent.length, 1, 'and nothing is sent');
    pause.value = '7';
    pause.fire('keydown', { key: 'Escape' });
    pause.fire('blur');
    assert.deepEqual([pause.value, s.sent.length], ['2.5', 1], 'Esc drops what was typed');
    const pct = tcm.querySelector('.BEAST_setNumber');
    pct.value = '-80';
    pct.fire('blur');
    s.settings.onPush({ owner: 'Tcm', key: 'recommendedPct', value: -50 });
    assert.equal(pct.value, '-50', 'Lua held it to its min, and the box shows that');
    const chips = rowsOf(tcm)[0].all('.BEAST_setChip');
    assert.deepEqual(chips.map(c => c.textContent), ['recommended', 'odd;one']);
    assert.ok(chips[0].classList.contains('BEAST_setOn'));
    chips[1].fire('click');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsSet', 'Tcm\tpriceRule\todd%3Bone']);
    s.settings.onPush({ owner: 'Tcm', key: 'priceRule', value: 'odd;one' });
    assert.ok(chips[1].classList.contains('BEAST_setOn') && !chips[0].classList.contains('BEAST_setOn'));
    const toggle = rowsOf(tcm)[2].querySelector('.BEAST_setChip');
    assert.equal(toggle.textContent, 'Off');
    toggle.fire('click');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsSet', 'Tcm\tquiet\ttrue']);
    s.settings.onPush({ owner: 'Tcm', key: 'quiet', value: true });
    assert.equal(toggle.textContent, 'On');
});

test('a write Lua held to the value it already had: the box shows Lua\'s value when the answer comes (Old Man, Kitten on #77)', () => {
    const s = setup();
    s.settings.onPush({ owner: 'BEAST', key: 'actionPause', value: 10 });
    s.desk.show();
    s.sp.open('Tcm');
    const pause = sections(s)[0].querySelector('.BEAST_setNumber');
    assert.equal(pause.value, '10');
    pause.value = '12';
    pause.fire('blur');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsSet', 'BEAST\tactionPause\t12']);
    s.sp.onDone({ owner: 'BEAST', op: 'Set', ok: true });
    assert.equal(pause.value, '10', 'no push came; the answer puts Lua\'s value back');
    pause.value = '11';
    pause.fire('keydown', { key: 'Enter' });
    s.sp.onDone({ owner: 'BEAST', op: 'Set', ok: false, why: 'x' });
    assert.equal(pause.value, '10', 'a refused write too');
    const result = sections(s)[0].querySelector('.BEAST_setResult');
    assert.equal(result.textContent, 'x', 'and it says why');
    s.sp.onDone({ owner: 'BEAST', op: 'Set', ok: true });
    assert.equal(result.textContent, '', 'a write that took clears it');
});

test('Copy, Paste and Forget go to Lua for their owner; the answers show in the section', () => {
    const s = setup();
    s.desk.show();
    s.sp.open('Tcm');
    const tcm = sections(s)[1];
    const tools = rowsOf(tcm).at(-1);
    const [copy, paste, forget] = ['Copy', 'Paste', 'Forget'].map(w => tools.all('.BEAST_setChip').find(c => c.textContent === w));
    const box = tools.querySelector('.BEAST_setPaste');
    const result = tools.querySelector('.BEAST_setResult');
    copy.fire('click');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsCopy', 'Tcm']);
    s.sp.onDone({ owner: 'Tcm', op: 'Copy', ok: true });
    assert.equal(result.textContent, 'Copied');
    paste.fire('click');
    assert.equal(s.sent.at(-1)[0], 'BEAST_SettingsCopy', 'an empty box sends nothing');
    box.value = 'BEAST settings Tcm: priceRule=recommended;\nquiet=true';
    paste.fire('click');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsPaste', 'Tcm\tBEAST settings Tcm: priceRule=recommended; quiet=true']);
    s.sp.onDone(JSON.stringify({ owner: 'Tcm', op: 'Paste', ok: true, why: 'left out: quiet' }));
    assert.equal(result.textContent, 'Pasted (left out: quiet)');
    assert.equal(box.value, '', 'the box is emptied once pasted');
    s.sp.onDone({ owner: 'Tcm', op: 'Paste', ok: false, why: 'these are Other\'s settings, not Tcm\'s' });
    assert.equal(result.textContent, 'these are Other\'s settings, not Tcm\'s');
    forget.fire('click');
    assert.deepEqual(s.sent.at(-1), ['BEAST_SettingsForget', 'Tcm']);
    s.sp.onDone({ owner: 'Nobody', op: 'Forget', ok: true });
    assert.equal(result.textContent, 'these are Other\'s settings, not Tcm\'s', 'another owner\'s answer changes nothing here');
});

test('Esc closes the settings page first, then the mod\'s page; the mod\'s page closing closes both', () => {
    const s = setup();
    const cancel = { inputName: CANCEL, button: { isPressed: () => true } };
    s.desk.show();
    s.sp.open('Tcm');
    assert.equal(s.pages.blockInput(cancel), true);
    assert.equal(s.sp.page().isShown(), false);
    assert.equal(s.desk.isShown(), true, 'the first Esc closes the settings page only');
    s.pages.blockInput(cancel);
    assert.equal(s.desk.isShown(), false);
    assert.equal(s.pages.blockInput(cancel), false, 'the third is the game\'s');
    s.desk.show();
    s.sp.open('Tcm');
    s.pages.onHub(false);
    assert.equal(s.sp.page().isShown(), false);
    assert.equal(s.desk.isShown(), false, 'hub-close: both');
    s.desk.show();
    s.sp.open('Tcm');
    s.desk.hide();
    assert.equal(s.sp.page().isShown(), false, 'the mod\'s page closing closes the settings page over it');
    s.desk.show();
    s.sp.open('Tcm');
    s.pages.handle('Plain').get('P').show();
    assert.equal(s.sp.page().isShown(), false, 'another mod\'s page closes it too');
    s.market.classList.add('hidden');
    assert.equal(s.sp.open('Tcm'), false, 'not with the trade centre closed');
});
