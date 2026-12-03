// Harness stand-in for the game's /js/common/core/DataStore.js (not part of any pack).
// The store is window.HARNESS_DS (made by the harness page): a tree of contexts, each
// { props: {}, children: Map(name -> node) }. Children listeners get the "Complete" (reset)
// change with the child contexts a frame later, as the game's listeners arrive asynchronously.
export const ChildrenChangeKind = { Add: 'Added', Remove: 'Removed', Reset: 'Complete' };

function store() {
    return window.HARNESS_DS;
}

export function node(context, create) {
    let n = store().root;
    for (const name of context) {
        let c = n.children.get(String(name));
        if (!c) {
            if (!create) return null;
            c = { props: {}, children: new Map() };
            n.children.set(String(name), c);
        }
        n = c;
    }
    return n;
}

export function getValue(context, propertyName) {
    store().calls++;
    const n = node(context, false);
    if (!n) throw `no context ${context.join('.')}`;
    return n.props[propertyName];
}

export function getValues(context, propertyNames) {
    store().calls++;
    const n = node(context, false);
    if (!n) throw `no context ${context.join('.')}`;
    return propertyNames.map(p => n.props[p]);
}

let nextId = 1;
const listeners = new Map();

export function children(context) {
    const n = node(context, false);
    return n ? [...n.children.keys()].map(k => context.concat([k])) : [];
}

export function getContextChildrenListener(context, callback) {
    const id = nextId++;
    listeners.set(id, { key: context.join('/'), context, callback });
    requestAnimationFrame(() => {
        if (listeners.has(id)) callback(ChildrenChangeKind.Reset, children(context));
    });
    return id;
}

export function releaseListener(id) {
    listeners.delete(id);
}

// the harness's fake Lua calls this after changing a list
export function notifyChildren(context) {
    const key = context.join('/');
    requestAnimationFrame(() => {
        for (const l of listeners.values()) {
            if (l.key === key) l.callback(ChildrenChangeKind.Reset, children(l.context));
        }
    });
}
