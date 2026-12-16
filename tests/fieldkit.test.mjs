// Check fieldkit.css and BEAST's page scripts for CSS that is slow or doesn't work in the game.
//
// Usage: node --test tests/fieldkit.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

const css = readFileSync(new URL('../packs/BEAST/UI/UIGameface/css/beast/fieldkit.css', import.meta.url), 'utf8');

// Does the selector end in `*`, other than `> *`? The game checks such a rule against every
// element.
export function universalKeyed(selector) {
    const s = selector.trim();
    if (!/(^|[\s>+~])\*(:[^\s>+~]*)?$/.test(s)) return false;
    return !/>\s*\*(:[^\s>+~]*)?$/.test(s);
}

test('the check finds every way to end a selector in `*`, and allows `> *`', () => {
    for (const s of ['.a *', '.a *:hover', '.a *::before', '*', '.a + *', '.a ~ *', '.a * .b *']) {
        assert.equal(universalKeyed(s), true, s);
    }
    for (const s of ['.a > *', '.a > *:first-child', '.a', '.a .b', '.a *.b', ':root']) {
        assert.equal(universalKeyed(s), false, s);
    }
});

test('no selector in fieldkit.css ends in `*`, except after `>`', () => {
    const selectors = css.replace(/\/\*[\s\S]*?\*\//g, '').split('{').slice(0, -1)
        .map(s => s.slice(s.lastIndexOf('}') + 1)).flatMap(s => s.split(',')).map(s => s.trim());
    assert.ok(selectors.length > 5, `selectors read: ${selectors.join(' | ')}`);
    assert.deepEqual(selectors.filter(universalKeyed), [], 'use `> *` or a class');
});

// The game silently ignores a declaration with a var() fallback, or with a variable in a
// shorthand like border.
const declarations = css.replace(/\/\*[\s\S]*?\*\//g, '').split(/[;{}]/).map(d => d.trim()).filter(d => d.includes(':'));

test('fieldkit.css has no var() fallback', () => {
    assert.deepEqual(declarations.filter(d => /var\(\s*--[\w-]+\s*,/.test(d)), []);
});

test('fieldkit.css has no variable in a shorthand such as border or margin', () => {
    const shorthand = /^(border|border-color|border-(top|right|bottom|left)|background|font|margin|padding|outline)\s*:/;
    assert.deepEqual(declarations.filter(d => shorthand.test(d) && d.includes('var(')), []);
});

test("BEAST's page scripts have no var() fallback in their styles", () => {
    const dir = new URL('../packs/BEAST/UI/UIGameface/js/beast/', import.meta.url);
    const found = readdirSync(dir).filter(f => f.endsWith('.js'))
        .filter(f => /var\(\s*--[\w-]+\s*,/.test(readFileSync(new URL(f, dir), 'utf8')));
    assert.deepEqual(found, []);
});
