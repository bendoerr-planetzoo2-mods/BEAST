// ThirdTest's hub page script (phase 1 plan 9.4; test equipment). Loaded by BEAST's beast.js.
// - badges every Trading and Storage row through BEAST's row helper: "T3" and the animal's appeal, the number
//   in the row's star column, so the owner can see the chip follows its animal (a name is a text key, S17 8.1 d);
// - asks its Lua side (registered in onPage) for a pong, and reports it to BEAST's log.
import { report } from '/js/beast/beast.js';
import { addCopyButton } from '/js/mods/thirdtest/copy.js';
import { addRowBadge } from '/js/beast/rows.js';

let rendered = 0;

addRowBadge({
    mod: 'ThirdTest',
    id: 'mark',
    screens: ['market', 'storage'],
    order: 90,
    render(row) {
        rendered += 1;
        const el = document.createElement('div');
        el.className = 'BEAST_chip ThirdTest_chip';
        // the game keeps appeal as display text with a thousands separator, not a number (S17b)
        const appeal = row.get('appeal');
        el.textContent = `T3 ${appeal == null ? '?' : String(appeal).slice(0, 10)}`;
        return el;
    },
});

report('ThirdTest', 'info', 'hub script ran; badge registered on market and storage rows');

let pongs = 0;
engine.on('ThirdTest_Pong', text => {
    pongs += 1;
    if (pongs === 1) report('ThirdTest', 'info', `page event works: ${text}`);
});
// a ping a second until the first pong (Lua's listener exists from the ready callback)
const ping = setInterval(() => {
    if (pongs > 0) {
        clearInterval(ping);
        report('ThirdTest', 'info', `badges rendered so far: ${rendered}`);
        return;
    }
    engine.trigger('ThirdTest_Ping', 'hub');
}, 1000);

addCopyButton('hub');
