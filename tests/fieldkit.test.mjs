// BEAST's field kit (css/beast/fieldkit.css) has no rule keyed on a universal `*` other than `> *`: a rule whose
// rightmost part is `*` is tried on every element of the page at each restyle, and with a descendant, `+` or `~`
// combinator it walks the page around it. S25: `.BEAST_rowBadges *` and two like it made the Market's next page
// slower with BEAST on the page, badges or not.
// Run from the repo root:  node --test "tests/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

const css = readFileSync(new URL('../packs/BEAST/UI/UIGameface/css/beast/fieldkit.css', import.meta.url), 'utf8');

// a selector's rule is keyed on `*` when its rightmost compound is `*` with nothing but pseudo-classes or elements
// (`*`, `*:hover`, `*::before`; `*.b` is keyed on `.b`); it is allowed only right after `>` (Kitten, Lilith,
// Old Man on #60)
export function universalKeyed(selector) {
    const s = selector.trim();
    if (!/(^|[\s>+~])\*(:[^\s>+~]*)?$/.test(s)) return false;
    return !/>\s*\*(:[^\s>+~]*)?$/.test(s);
}

test('the check catches every spelling of a universal key but `> *` (S25)', () => {
    for (const s of ['.a *', '.a *:hover', '.a *::before', '*', '.a + *', '.a ~ *', '.a * .b *']) {
        assert.equal(universalKeyed(s), true, s);
    }
    for (const s of ['.a > *', '.a > *:first-child', '.a', '.a .b', '.a *.b', ':root']) {
        assert.equal(universalKeyed(s), false, s);
    }
});

test('no field kit selector is keyed on a universal `*`, except `> *` (S25)', () => {
    const selectors = css.replace(/\/\*[\s\S]*?\*\//g, '').split('{').slice(0, -1)
        .map(s => s.slice(s.lastIndexOf('}') + 1)).flatMap(s => s.split(',')).map(s => s.trim());
    assert.ok(selectors.length > 5, `selectors read: ${selectors.join(' | ')}`);
    assert.deepEqual(selectors.filter(universalKeyed), [], 'use `> *` or a class');
});

// Gameface supports neither a var() fallback nor a variable inside a shorthand such as border-color or border
// (Coherent's supported-features tables; the game writes neither once in its 724 stylesheets): it drops the
// declaration without a word. The field kit writes plain var() and per-side longhands, as the game does (Kitten on #87)
const declarations = css.replace(/\/\*[\s\S]*?\*\//g, '').split(/[;{}]/).map(d => d.trim()).filter(d => d.includes(':'));

test('no var() fallback in the field kit (Kitten on #87)', () => {
    assert.deepEqual(declarations.filter(d => /var\(\s*--[\w-]+\s*,/.test(d)), []);
});

test('no variable inside a shorthand: border-color, border, border-<side> (Kitten on #87)', () => {
    const shorthand = /^(border|border-color|border-(top|right|bottom|left)|background|font|margin|padding|outline)\s*:/;
    assert.deepEqual(declarations.filter(d => shorthand.test(d) && d.includes('var(')), []);
});

test("no var() fallback in BEAST's page code's inline styles either (the Old Man on #87)", () => {
    const dir = new URL('../packs/BEAST/UI/UIGameface/js/beast/', import.meta.url);
    const found = readdirSync(dir).filter(f => f.endsWith('.js'))
        .filter(f => /var\(\s*--[\w-]+\s*,/.test(readFileSync(new URL(f, dir), 'utf8')));
    assert.deepEqual(found, []);
});
