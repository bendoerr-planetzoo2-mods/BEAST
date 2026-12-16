// FailTest's FailHang (S19; test equipment): an import that never settles. beast.js races each import
// against 10 s (spec 4.4), reports this one failed and loads the mods after it. Needs top-level await
// (plan 9.13): if Gameface can't parse it, the import fails at once instead, and the runbook says so.
await new Promise(() => {});
