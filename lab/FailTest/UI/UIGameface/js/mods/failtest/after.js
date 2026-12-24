// FailAfter: listed after FailHang, so it loads only once BEAST has given up on FailHang's import.
import { report } from '/js/beast/beast.js';

report('FailAfter', 'info', "loaded after FailHang's import was given up on");
