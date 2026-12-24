// FailHang: an import that never settles. After 10 s BEAST reports it as failed and loads the next mods. It needs
// top-level await: without it the import fails at once.
await new Promise(() => {});
