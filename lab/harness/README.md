# Lab harness

Browser test pages for the lab's page scripts. Not part of any pack.

| Page | Tests | Serve |
|---|---|---|
| `index.html` | The lab's results panel (`panel.js`) | `lab\` as the web root; open `/harness/index.html` |
| `beast.html` | BEAST's page script from X3/X4 | as `index.html` |
| `BEASTLabFrontend_speedtest.html` | SpeedTest's page script (X14/X15) and the panel's script imports (BEASTLab 0.5.0) | the path map below; open `/BEASTLabFrontend_speedtest.html` (the name makes both scripts take it for the hub page) |

## Path map for the SpeedTest page

The page script imports the game's modules by absolute path, so the server maps:

| URL | Folder |
|---|---|
| `/js/common/` | `lab\harness\stubs\js\common\` (stand-ins for the game's DataStore modules) |
| `/js/mods/beastlab/` | `lab\BEASTLab\UI\UIGameface\js\mods\beastlab\` |
| `/js/mods/speedtest/` | `lab\x14\SpeedTest\UI\UIGameface\js\mods\speedtest\` |
| anything else | `lab\harness\` |

A PowerShell server on port 8767 (run from the repo root; `.js` served as `text/javascript`):

```powershell
$root = (Resolve-Path lab).Path; $l = New-Object System.Net.HttpListener; $l.Prefixes.Add('http://localhost:8767/'); $l.Start(); while ($l.IsListening) { $c = $l.GetContext(); $p = $c.Request.Url.AbsolutePath; if ($p.StartsWith('/js/common/')) { $f = $root + '\harness\stubs' + $p.Replace('/', '\') } elseif ($p.StartsWith('/js/mods/beastlab/')) { $f = $root + '\BEASTLab\UI\UIGameface' + $p.Replace('/', '\') } elseif ($p.StartsWith('/js/mods/speedtest/')) { $f = $root + '\x14\SpeedTest\UI\UIGameface' + $p.Replace('/', '\') } else { $f = $root + '\harness' + $p.Replace('/', '\') }; if (($p -notmatch '\.\.') -and (Test-Path -LiteralPath $f -PathType Leaf)) { $b = [IO.File]::ReadAllBytes($f); if ($f.EndsWith('.js')) { $c.Response.ContentType = 'text/javascript; charset=utf-8' } else { $c.Response.ContentType = 'text/html; charset=utf-8' }; $c.Response.Headers.Add('Cache-Control', 'no-store'); $c.Response.OutputStream.Write($b, 0, $b.Length) } else { $c.Response.StatusCode = 404 }; $c.Response.Close() }
```

## What to run on the SpeedTest page

The page must be visible: a hidden tab runs no animation frames, and the script waits on them.

| Step | In the page's console | Expect |
|---|---|---|
| 1 | wait 5 s after loading | `HARNESS.entries`: the panel, `X14 page (hub)` ok, the import ok, and `screen list storage (hub)` (120 rows) |
| 2 | `HARNESS.start()`, wait about 40 s | `HARNESS.runs`: one `ok` run of 20 cases; `HARNESS.copies`: before size 2500 and before table 2500 |
| 3 | `HARNESS.tableShape = 'object'`, run again | the table cases say "arrived as object with number keys" and pass |
| 4 | `HARNESS.dropAsk = true`, start, `HARNESS.stop()` after 8 s, `dropAsk = false`, start again | the first run reports only its screen cases; the second finishes all 20 |

Checked 2026-12-03 (SpeedTest 0.1.0, BEASTLab 0.5.0): all four as expected. Steps 1 and 2 again with SpeedTest 0.1.1 and BEASTLab 0.5.1: as expected.
