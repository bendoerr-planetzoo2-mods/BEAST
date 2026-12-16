// FailTest's FailRender (S19; test equipment): a row badge whose render throws on every call. BEAST reports
// the first error and switches the badge off after three (spec 4.7); the other mods' badges stay.
import { addRowBadge } from '/js/beast/rows.js';
import { report } from '/js/beast/beast.js';

let calls = 0;
addRowBadge({
    mod: 'FailRender',
    id: 'boom',
    screens: ['market', 'storage'],
    order: 95,
    render() {
        calls += 1;
        throw new Error(`FailRender: a deliberate error in render (call ${calls})`);
    },
});
report('FailRender', 'info', 'registered a badge whose render throws');
