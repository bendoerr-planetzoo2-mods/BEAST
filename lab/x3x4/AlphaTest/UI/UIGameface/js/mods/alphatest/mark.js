// AlphaTest's page script (session S4, X3). BEAST's page loader imports it into BEAST's hub and park pages;
// the pack swaps no page of its own. It marks the page and reports to the BEAST lab.
const PACK = 'AlphaTest';
window.BEASTMarks = (window.BEASTMarks || []).concat([PACK]);
const page = /HUD/i.test(String(window.location.href || '')) ? 'park' : 'hub';
try {
    engine.trigger('BEASTLab_Report', ['X3', `script ${PACK} (${page})`, 'ok', 'imported by BEAST into its page; marked the page'].join('\t'));
} catch (e) {
    // the lab may not be listening yet; beast.js reports the marks again
}
