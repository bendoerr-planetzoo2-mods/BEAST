// HookTestB's page store probe, through the handle that BEAST gives start(mod). Each line goes to BEAST's log.
// - onReady: the slot as Lua sent it, and whether the page has BigInt. Without it the page can't write the slot's
//   64-bit id.
// - One write per page load: the object that get() gave, with pageWrites one higher. Lua answers ok or why not. A
//   page without BigInt refuses it itself, because the id is past 2^53.
// - On the next start, Lua's onReady reads pageWrites back.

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
