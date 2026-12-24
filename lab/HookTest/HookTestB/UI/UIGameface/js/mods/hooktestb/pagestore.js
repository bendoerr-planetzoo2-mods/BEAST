// One write per page load, with pageWrites one higher. On the next start, Lua's onReady reads it back. A page without
// BigInt refuses the write itself, because the slot's id is past 2^53.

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
