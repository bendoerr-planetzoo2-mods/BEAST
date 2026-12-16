// FailTest's FailThrow (S19; test equipment): a script that throws as it loads. beast.js reports the mod
// failed and loads the others (spec 4.4).
throw new Error('FailThrow: a deliberate error as the script loads');
