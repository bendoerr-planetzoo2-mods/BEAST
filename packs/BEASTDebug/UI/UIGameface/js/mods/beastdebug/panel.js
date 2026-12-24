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
