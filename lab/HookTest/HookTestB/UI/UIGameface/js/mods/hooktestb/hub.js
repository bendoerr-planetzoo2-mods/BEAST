// HookTestB's hub page script (phase 2 plan step 4a; review point A). Test equipment, loaded by BEAST's
// beast.js, which calls start(mod) with HookTestB's page handle. The probe itself is in pagestore.js.
import { report } from '/js/beast/beast.js';
import { startPageStore } from '/js/mods/hooktestb/pagestore.js';

export function start(mod) {
    startPageStore(mod, report);
}
