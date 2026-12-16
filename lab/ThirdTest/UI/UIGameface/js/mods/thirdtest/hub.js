// ThirdTest's hub page script (phase 1 plan 9.4; test equipment). Loaded by BEAST's beast.js.
// - badges every Trading and Storage row through BEAST's row helper: "T3" and the animal's appeal, the number
//   in the row's star column, so the owner can see the chip follows its animal (a name is a text key, S17 8.1 d);
// - asks its Lua side (registered in onPage) for a pong, and reports it to BEAST's log.
// Its chip sits after Gene Lens's badge on the same row (order 90 against Gene Lens's 10; plan step 12).
// 0.3 (S21 build 2.2): the chip asks the data layer for `appeal` (`fields`), so Q4's scroll check compares the chip
// with the row's own appeal column; a second chip, "T3b", sits right before the name column's sub-label on Trading
// (`{ anchor: '.ListItem_subLabel', at: 'before' }`): a box among preact's own children, on the Market list (Q5).
import { report } from '/js/beast/beast.js';
import { addCopyButton } from '/js/mods/thirdtest/copy.js';
import { addRowBadge } from '/js/beast/rows.js';

// One deliberate error, for BEAST's failure sessions (plan step 12, S19). Change it only in a build copy:
//   'none'   nothing goes wrong (this build);
//   'render' the chip's render throws: BEAST reports it and switches the chip off after 3 errors,
//            and the other mods' badges stay;
//   'import' this script throws as it loads: beast.js reports ThirdTest failed and loads the others.
export const FAIL = 'none';
if (FAIL === 'import') {
    throw new Error('ThirdTest: a deliberate error as the script loads (FAIL = import)');
}

let rendered = 0;

addRowBadge({
    mod: 'ThirdTest',
    id: 'mark',
    screens: ['market', 'storage'],
    order: 90,
    fields: ['appeal'],
    render(row) {
        rendered += 1;
        if (FAIL === 'render') {
            throw new Error('ThirdTest: a deliberate error in render (FAIL = render)');
        }
        const el = document.createElement('div');
        el.className = 'BEAST_chip ThirdTest_chip';
        // the game keeps appeal as display text with a thousands separator, not a number (S17b). The column shows
        // translate(appeal) (MarketAnimalListItem.js:312); for display text that's the same, so a chip reading
        // "[INTEGER_T..." would be a raw key, not a recycled row (Kitten on #40)
        const appeal = row.get('appeal');
        el.textContent = `T3 ${appeal == null ? '?' : String(appeal).slice(0, 10)}`;
        return el;
    },
});

// Q5: an own anchor, before a child preact manages (spec 4.7: only `end` is proven). Trading only: there the name
// can't be edited (canEditName: false), so div.ListItem_subLabel always renders (ListItem.js:126); where a name can
// be edited, a hover swaps it for an input and the anchor goes. Don't add 'storage' (Kitten on #40)
addRowBadge({
    mod: 'ThirdTest',
    id: 'before',
    screens: ['market'],
    order: 90,
    place: { anchor: '.ListItem_subLabel', at: 'before' },
    render() {
        const el = document.createElement('div');
        el.className = 'BEAST_chip ThirdTest_chip';
        el.textContent = 'T3b';
        return el;
    },
});

report('ThirdTest', 'info', 'hub script ran; badges registered: T3 on market and storage rows, T3b before the sub-label on market rows');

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
