// ThirdTest on the park page.
import { report } from '/js/beast/beast.js';
import { addCopyButton } from '/js/mods/thirdtest/copy.js';

report('ThirdTest', 'info', 'park script ran');

let pongs = 0;
engine.on('ThirdTest_Pong', text => {
    pongs += 1;
    if (pongs === 1) report('ThirdTest', 'info', `page event works: ${text}`);
});
const ping = setInterval(() => {
    if (pongs > 0) {
        clearInterval(ping);
        return;
    }
    engine.trigger('ThirdTest_Ping', 'park');
}, 1000);

addCopyButton('park');
