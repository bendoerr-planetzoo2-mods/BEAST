// Harness stand-in for the game's /js/common/data/DataStoreCollection.js (not part of any pack):
// the parts mods use, _source (the child contexts) and dispose().
import * as DS from '/js/common/core/DataStore.js';

export class DataStoreCollection {
    _source = [];
    _listener = null;

    constructor(context = null) {
        if (context == null) return;
        this._listener = DS.getContextChildrenListener(context, (kind, list) => {
            if (kind === DS.ChildrenChangeKind.Reset) this._source = list.slice();
        });
    }

    dispose() {
        if (this._listener != null) DS.releaseListener(this._listener);
        this._listener = null;
        this._source = [];
    }
}
