// ThirdTest on the hub page.
// - "T3" and the animal's appeal on every Trading and Storage row, to compare with the row's own appeal column: that
//   shows whether the chip follows its animal. It comes after Gene Lens Master's badge (order 90 against 10).
// - "T3b" on Trading, before the name column's sub-label: a badge among elements that preact made.
// - It asks its Lua for a pong and logs the answer.
import { report } from '/js/beast/beast.js';
import { addCopyButton } from '/js/mods/thirdtest/copy.js';
import { addRowBadge } from '/js/beast/rows.js';

// One deliberate error, to try how BEAST handles it. Change it only in a build copy:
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
        // the game keeps appeal as display text with a thousands separator, not a number. The column shows
        // translate(appeal) (MarketAnimalListItem.js:312); for display text that's the same, so a chip reading
        // "[INTEGER_T..." would be a raw key, not a recycled row
        const appeal = row.get('appeal');
        el.textContent = `T3 ${appeal == null ? '?' : String(appeal).slice(0, 10)}`;
        return el;
    },
});

// An anchor of its own, before a child that preact manages. Trading only: there the name
// can't be edited (canEditName: false), so div.ListItem_subLabel always renders (ListItem.js:126); where a name can
// be edited, a hover swaps it for an input and the anchor goes. Don't add 'storage'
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
