// BEAST Debug on the hub page. The hub page stays drawn over a park, so the panel works there too.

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
