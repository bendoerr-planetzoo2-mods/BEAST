// Node test of the row helper on the real data layer (rowcore.js createRows + datacore.js createData, wired through
// dataSource as rows.js does): a row element the game moves to another slot while that slot is unread shows the
// animal now in its new slot once the slot is read, never its old slot's (Old Man on #37). The fake list behaves as
// step 6's survey found: a change removes every row, and the Market's adds come later.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRows, dataSource, ROW_SELECTOR, HOST_SELECTOR, BOX_CLASS } from '../packs/BEAST/UI/UIGameface/js/beast/rowcore.js';
import { createData, SCREENS } from '../packs/BEAST/UI/UIGameface/js/beast/datacore.js';

class El {
    constructor(className = '') {
        this.nodeType = 1;
        this.tagName = 'DIV';
        this.className = className;
        this.childNodes = [];
        this.parentNode = null;
        this.textContent = '';
        this.style = {};
        const self = this;
        this.classList = {
            contains: c => self.className.split(' ').includes(c),
            add: c => { if (!self.classList.contains(c)) self.className = `${self.className} ${c}`.trim(); },
            remove: c => { self.className = self.className.split(' ').filter(x => x && x !== c).join(' '); },
        };
    }
    getBoundingClientRect() { return { left: 0, top: 0, width: 0, height: 0 }; }
    appendChild(c) { if (c.parentNode) c.parentNode.removeChild(c); c.parentNode = this; this.childNodes.push(c); return c; }
    insertBefore(c, ref) {
        if (!ref) return this.appendChild(c);
        if (c.parentNode) c.parentNode.removeChild(c);
        c.parentNode = this;
        this.childNodes.splice(this.childNodes.indexOf(ref), 0, c);
        return c;
    }
    removeChild(c) { this.childNodes.splice(this.childNodes.indexOf(c), 1); c.parentNode = null; return c; }
    get firstChild() { return this.childNodes[0] || null; }
    get nextSibling() { const k = this.parentNode ? this.parentNode.childNodes : []; return k[k.indexOf(this) + 1] || null; }
    querySelectorAll(sel) {
        const want = sel.split('.').filter(Boolean);
        const out = [];
        const walk = n => { for (const c of n.childNodes) { if (want.every(w => c.classList.contains(w))) out.push(c); walk(c); } };
        walk(this);
        return out;
    }
    querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
}

const LIST = SCREENS.market;
const slotCtx = i => LIST.concat([`animal_${i}`]);
const animal = n => ({ species: '[Animal_Warthog]', name: `A${n}`, gender: n % 2, colormorphLabel: '', auctionSource: 'Frontier',
    genes: { size: 0.5, longevity: 0.5, fertility: 1, immunity: 1 } });

function world(n) {
    let t = 0;
    const frames = [];
    const intervals = [];
    const data = new Map();
    const listeners = new Map();
    let nextId = 1;
    let children = [];
    const reports = [];
    const ds = {
        getValues(ctx, names) {
            const a = data.get(ctx.join('/'));
            const o = {};
            for (const k of names) o[k] = a ? a[k] : null;
            return o;
        },
        getValue(ctx, prop) {
            const a = data.get(ctx.slice(0, -2).join('/'));
            return a && prop === 'value' ? a.genes[ctx[ctx.length - 1]] : null;
        },
        listen(ctx, fn) { const id = nextId++; listeners.set(id, fn); return id; },
        release(id) { listeners.delete(id); },
    };
    const fire = (kind, ctx) => { for (const fn of listeners.values()) fn(kind, ctx, -1); };
    const env = {
        now: () => t,
        requestFrame: fn => frames.push(fn),
        setInterval: (fn, ms) => { intervals.push({ fn, ms, next: t + ms }); return intervals.length; },
        clearInterval: () => {},
        setTimeout: () => 0,
        report: (mod, status, text) => reports.push(`${mod} ${status} ${text}`),
    };
    const d = createData({ ...env, ds });
    const root = new El('Page');
    const rowEls = [];
    for (let i = 0; i < n; i++) {
        const row = new El(ROW_SELECTOR.slice(1));
        row._component = { props: { context: slotCtx(i) } };
        const host = new El(HOST_SELECTOR.slice(1));
        row.appendChild(host);
        root.appendChild(row);
        rowEls.push(row);
    }
    const options = {};
    const helper = createRows({
        ...env,
        options,
        source: dataSource({ subscribe: d.subscribe, rowAt: d.rowAt, rows: d.rows }, () => undefined),
        document: { createElement: () => new El(), querySelectorAll: sel => root.querySelectorAll(sel), body: root },
        timeReattach: false,
    });
    const chip = text => { const el = new El('BEAST_chip'); el.textContent = text; return el; };
    helper.addRowBadge({ mod: 'Gene', id: 'name', screens: ['market'], render: row => chip(String(row.get('name'))) });
    return {
        rowEls, reports, root,
        // the game's list: every row removed (highest slot first), then the new ones added
        clear() { for (let i = children.length - 1; i >= 0; i--) { data.delete(children[i].join('/')); fire('Removed', children[i]); } children = []; },
        fill(list) { children = list.map((a, i) => { const c = slotCtx(i); data.set(c.join('/'), a); fire('Added', c); return c; }); },
        // the Repeater moves an element to another slot: only its context changes, no list event
        move(el, slot) { el._component.props.context = slotCtx(slot); },
        advance(ms) {
            const end = t + ms;
            while (t < end) {
                t += 16;
                for (const fn of frames.splice(0)) fn();
                for (const iv of intervals) if (t >= iv.next) { iv.next = t + iv.ms; iv.fn(); }
            }
        },
        badge(el) { const box = el.querySelector(HOST_SELECTOR).childNodes.find(c => c.className === BOX_CLASS); return box && box.parentNode ? box.childNodes[0].textContent : null; },
    };
}

test('an element moved to another slot while it is unread shows its new slot\'s animal, not its old one\'s (Old Man on #37)', () => {
    const w = world(6);
    w.fill([0, 1, 2, 3, 4, 5].map(animal));
    w.advance(800);
    assert.deepEqual(w.rowEls.map(el => w.badge(el)), ['A0', 'A1', 'A2', 'A3', 'A4', 'A5']);
    // a Market sort: every row removed; the adds come 1 s later; meanwhile the Repeater moves elements 0 and 5
    w.clear();
    w.advance(300);
    w.move(w.rowEls[0], 5);
    w.move(w.rowEls[5], 0);
    w.advance(700);
    assert.equal(w.badge(w.rowEls[0]), null, 'unread: nothing shown');
    w.fill([5, 4, 3, 2, 1, 0].map(animal));
    w.advance(800);
    assert.equal(w.badge(w.rowEls[0]), 'A0', 'element 0, now in slot 5, shows slot 5\'s animal (A0), not slot 0\'s (A5)');
    assert.equal(w.badge(w.rowEls[5]), 'A5', 'element 5, now in slot 0, shows A5');
    assert.equal(w.reports.filter(r => r.includes('matched the data layer')).length, 0, 'no miss report');
});

test('a filter that shrinks the list: an element moved to a slot that exists shows its animal; no false miss report', () => {
    const w = world(6);
    w.fill([0, 1, 2, 3, 4, 5].map(animal));
    w.advance(800);
    w.clear();
    w.advance(300);
    // the filter leaves three rows; the Repeater puts element 5 in slot 0 and drops elements 0-2
    w.move(w.rowEls[5], 0);
    for (const el of w.rowEls.slice(0, 3)) w.root.removeChild(el);
    w.advance(500);
    w.fill([7, 8, 9].map(animal));
    w.advance(20000);
    assert.equal(w.badge(w.rowEls[5]), 'A7', 'element 5, now in slot 0, shows A7 and keeps it');
    assert.equal(w.reports.filter(r => r.includes('matched the data layer')).length, 0, 'no miss report blaming the key shape');
});
