// Test ParkFetchTest's park script: it shows each snapshot on its chip and in the log.
//
// Usage: node --test tests/parkfetchtest.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createParkData } from '../packs/BEAST/UI/UIGameface/js/beast/parkdata.js';
import { install, summary, CHIP } from '../lab/ParkFetchTest/UI/UIGameface/js/mods/parkfetchtest/park.js';

test('ParkFetchTest asks for every group, and shows a snapshot on its chip and in the log', () => {
    const body = { children: [], appendChild(c) { this.children.push(c); return c; } };
    const doc = { body, createElement: () => ({ className: '', textContent: '', style: {} }) };
    const sent = [];
    const logged = [];
    const park = createParkData({ trigger: (n, v) => sent.push([n, v]), report: () => {}, defer: fn => fn() });
    const off = install(doc, (screen, fields, fn, mod) => (screen === 'park' ? park.subscribe(fields, fn, mod) : null), (m, s, t) => logged.push(`${m} ${s} ${t}`));
    assert.equal(typeof off, 'function');
    assert.deepEqual(sent, [['BEAST_ParkAsk', 'ParkFetchTest\tlist,genes,parents,bonds,growth\t1']]);
    assert.equal(body.children[0].className, `BEAST_chip ${CHIP}`);
    const snap = { seq: 2, groups: ['list', 'genes', 'parents', 'bonds', 'growth'], animals: [{ species: 'Wolf', lt: 'habitat', bond: { ring: true } }, { species: 'Wolf', lt: 'trade' }, { species: 'Zebra', lt: 'habitat' }] };
    park.onChunk({ seq: 2, part: 1, parts: 1, text: JSON.stringify(snap) });
    assert.equal(body.children[0].textContent, 'PF 3 animals, 2 species, 1 at the trade centre, 1 bonded, seq 2');
    assert.deepEqual(logged, ['ParkFetchTest info PF 3 animals, 2 species, 1 at the trade centre, 1 bonded, seq 2']);
    assert.equal(summary(0, null), 'PF 0 animals, 0 species, 0 at the trade centre, 0 bonded, seq 0');
});
