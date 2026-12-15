// ParkFetchTest's park script (lab/p4; phase 4 plan 5d E5; Zoo Breeding Master release 1 plan B8). Test equipment, not a
// product. Subscribes to the park's animals with every group, watching; a chip at the zoo's lower left shows the last
// snapshot, and each snapshot is a line in BEAST's log. No game imports at the top, so Node tests it.
export const CHIP = 'ParkFetchTest_chip';

// "PF 214 animals, 9 species, 3 at the trade centre, 41 pairs bonded, seq 2"
export function summary(seq, snap) {
    const animals = (snap && Array.isArray(snap.animals)) ? snap.animals : [];
    const species = new Set(animals.map(a => a.species));
    const trade = animals.filter(a => a.lt === 'trade').length;
    const bonded = animals.filter(a => a.bond && a.bond.ring).length;
    return `PF ${animals.length} animals, ${species.size} species, ${trade} at the trade centre, ${bonded} bonded, seq ${seq}`;
}

export function install(doc, subscribe, report) {
    const c = doc.createElement('div');
    c.className = `BEAST_chip ${CHIP}`;
    c.textContent = 'PF waiting';
    if (c.style) {
        c.style.position = 'fixed';
        c.style.left = '1rem';
        c.style.bottom = '17rem';
        c.style.zIndex = '20';
    }
    doc.body.appendChild(c);
    return subscribe('park', ['genes', 'parents', 'bonds', 'growth'], ({ seq, snapshot }) => {
        const line = summary(seq, snapshot);
        c.textContent = line;
        report('ParkFetchTest', 'info', line);
    }, 'ParkFetchTest');
}

// BEAST calls it once the script has imported (beast.js)
export async function start() {
    const { subscribe } = await import('/js/beast/data.js');
    const { report } = await import('/js/beast/beast.js');
    install(globalThis.document, subscribe, report);
}
