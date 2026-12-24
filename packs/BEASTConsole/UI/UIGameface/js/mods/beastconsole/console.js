// BEAST Console on the hub page. The hub page stays drawn over a park, so the console works there too.

import { createConsole } from './consolecore.js';
import { createHelpers, HELP } from './helpers.js';
import { screenSource } from '/js/beast/rowcore.js';
import { rowStats } from '/js/beast/rows.js';
import { getValue } from '/js/common/core/DataStore.js';

if (globalThis.engine && typeof globalThis.engine.on === 'function') {
    const perf = globalThis.performance;
    const now = perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now();
    const helpers = createHelpers({
        document,
        now,
        requestFrame: fn => globalThis.requestAnimationFrame(fn),
        setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
        importModule: path => import(path),
        getComputedStyle: typeof globalThis.getComputedStyle === 'function' ? e => globalThis.getComputedStyle(e) : null,
        source: screenSource(getValue),
        rowStats,
    });
    createConsole({
        engine: globalThis.engine,
        document,
        now,
        compile: (names, body) => new Function(...names, body),
        setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
        clearTimeout: id => globalThis.clearTimeout(id),
        helpers,
        help: HELP,
    }).start();
}
