// It needs top-level await: without it the import fails at once, instead of never settling.
await new Promise(() => {});
