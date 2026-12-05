// HookTestB's page store probe (phase 2 plan step 4a; review point A, Lilith on #27). Test equipment.
// It runs the page store in game, through the handle beast.js gives start(mod):
// - onReady: the slot as Lua pushed it (its runs, page writes, the id and how the page reads it, and
//   whether the page has BigInt, which decides whether a 64-bit id can be written from the page,
//   plan deviation 9.5 e);
// - one write per page load: the same object get() gave, with pageWrites one higher. Lua answers it:
//   ok, or the reason it was refused; a page without BigInt refuses it itself (the id is past 2^53);
// - the next start's Lua onReady reads pageWrites back (HookTestB's "page writes N").
// Every line goes to BEAST's log through report(); nothing every frame.

export function startPageStore(mod, report, name = 'HookTestB') {
    if (!mod || !mod.store) {
        report(name, 'warn', 'page store: the handle has no store');
        return;
    }
    let written = false;
    mod.store.onReady(v => {
        const writes = v && typeof v.pageWrites === 'number' ? v.pageWrites : 0;
        report(name, 'info', `page store ready: runs ${v ? String(v.runs) : '?'}, page writes ${writes}, id ${v ? typeof v.id : '?'} `
            + `${v ? String(v.id) : '?'}, typeof BigInt ${typeof BigInt}`);
        if (written || !v) return;
        written = true;
        // the object get() gave, changed in place: it keeps what the page store remembers about it
        v.pageWrites = writes + 1;
        mod.store.set(v).then(
            () => report(name, 'info', `page store write ok: page writes ${writes + 1}`),
            e => report(name, 'warn', `page store write refused: ${(e && e.message) || e}`));
    });
}
