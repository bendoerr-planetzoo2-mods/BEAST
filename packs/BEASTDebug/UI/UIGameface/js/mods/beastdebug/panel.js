// BEAST Debug's panel on BEAST's hub page (spec 4.8; phase 1 plan step 9). Loaded by beast.js.
// The logic is in debugcore.js. Hub page only: it stays drawn over a park, and panel clicks in a park
// arrive through it (spec 2.74).
import { createDebugPanel } from './debugcore.js';

if (globalThis.engine && typeof globalThis.engine.on === 'function') {
    createDebugPanel({
        engine: globalThis.engine,
        document,
        setInterval: (fn, n) => setInterval(fn, n),
        clearInterval: id => clearInterval(id),
        setTimeout: (fn, n) => setTimeout(fn, n),
        clearTimeout: id => clearTimeout(id),
    }).start();
}
