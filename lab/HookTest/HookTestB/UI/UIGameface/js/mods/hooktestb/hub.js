// HookTestB on the hub page. The probe is in pagestore.js.
import { report } from '/js/beast/beast.js';
import { startPageStore } from '/js/mods/hooktestb/pagestore.js';

export function start(mod) {
    startPageStore(mod, report);
}
