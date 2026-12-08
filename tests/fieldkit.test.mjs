// BEAST's field kit (css/beast/fieldkit.css) has no rule keyed on a descendant `*`: such a rule is tried on every
// element of the page at each restyle and walks its ancestors. S25: `.BEAST_rowBadges *` and two like it made the
// Market's next page and sort frames slower with BEAST on the page, badges or not.
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const css = readFileSync(new URL('../packs/BEAST/UI/UIGameface/css/beast/fieldkit.css', import.meta.url), 'utf8');

test('no selector ends in a descendant `*` (S25)', () => {
    const selectors = css.replace(/\/\*[\s\S]*?\*\//g, '').split('{').slice(0, -1)
        .map(s => s.slice(s.lastIndexOf('}') + 1)).flatMap(s => s.split(',')).map(s => s.trim());
    assert.ok(selectors.length > 5, `selectors read: ${selectors.join(' | ')}`);
    const bad = selectors.filter(s => /\s\*$/.test(s) && !/>\s*\*$/.test(s));
    assert.deepEqual(bad, [], 'use `> *` or a class');
});
