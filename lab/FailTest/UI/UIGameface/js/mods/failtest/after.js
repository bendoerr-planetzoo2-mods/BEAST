// FailTest's FailAfter (S19; test equipment): registered after FailHang, so it loads only once FailHang's
// import has been given up on (spec 4.4: one stuck mod can't stop the others).
import { report } from '/js/beast/beast.js';

report('FailAfter', 'info', "loaded after FailHang's import was given up on");
