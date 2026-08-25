# Diagrams

Four documents. Everything in them was read out of the source — field names are
the literal Firestore keys from `lib/features/*/domain/`, paths are literal
`GoRoute` strings from `lib/core/router/app_router.dart`, and screen structure
comes from the widget trees. None of it is a redrawing from memory.

| File | What it answers |
| --- | --- |
| `firestore-schema.mmd` | What are the collections and fields, and how do they relate? |
| `firestore-tree.mmd` | What are the real document *paths*, and which rule guards each one? |
| `screen-flow.mmd` | How do the 31 routes connect, and which entry point leads where? |
| `wireframes.html` | What does each screen actually contain? |
| `sample-teams-36.csv` | Test data for the participant import — see below |

The two Firestore files are deliberately separate. An ER diagram can show fields
and cardinality but structurally cannot show that `ballots` lives at
`tournaments/{id}/rounds/{id}/debates/{id}/ballots/{id}` while `teams` is
top-level with a `tournamentRef` field — and that distinction is the single most
load-bearing fact about this schema, because it decides which reads are possible
and which rules are writable. `firestore-tree.mmd` carries it.

## Rendering the `.mmd` files

They are Mermaid. Any of:

- paste into <https://mermaid.live>
- open in VS Code with the **Markdown Preview Mermaid Support** extension
- commit them — GitHub renders Mermaid in `.md` fenced blocks; for a raw `.mmd`
  file, wrap the contents in a ` ```mermaid ` fence first

To get an image or PDF out of one:

```bash
npx -y @mermaid-js/mermaid-cli -i docs/firestore-schema.mmd -o docs/firestore-schema.pdf
```

## Rendering the wireframes

`wireframes.html` is self-contained — no JavaScript, no CDN, no external fonts.
Open it in a browser and print. The `@page` rules are already set for A4
portrait with `break-inside: avoid` on every frame, so **Print → Save as PDF**
produces a clean sheet with no screen split across a page boundary.

```bash
open docs/wireframes.html
```

Or headless, without opening a window:

```bash
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --no-pdf-header-footer --print-to-pdf=docs/wireframes.pdf docs/wireframes.html
```

## `sample-teams-36.csv`

36 teams across 15 institutions, 72 speakers, sized so it folds cleanly both
ways: **9 BP rooms of four, or 18 AP rooms of two**. A break of 8 or 16 also
divides without a partial bye, so the whole pipeline — draw, ballots, standings,
break, elimination rounds — runs on it end to end.

To load it: **Participants → Import CSV**, then paste the file's contents. The
dialog is a paste box, not a file picker, so open the file in any text editor and
copy it — or `pbcopy < docs/sample-teams-36.csv`.

Verified by running the real `parseTeamCsv` over it: **36 rows accepted, 0
errors, 0 warnings**, 15 institutions, 72 distinct speaker names, exactly 2
speakers per team.

It is also a parser test, not just filler. It deliberately contains:

| Case | Where |
| --- | --- |
| A comma inside a quoted field | `"University of California, Berkeley"` |
| An RFC 4180 escaped quote `""` | `Alexander ""Sasha"" Petrov` → `Alexander "Sasha" Petrov` |
| Non-ASCII names | `Zoë`, `José Álvarez`, `Ingrid Sørensen` |
| An apostrophe | `James O'Brien` |
| Blank cells on a row that is still valid | the two swing teams have no institution |
| `type` and `prefix` columns exercised | 34 `normal` + 2 `swing`; prefix on/off |
| A team reference reused 15 times | every institution has a team `A` — unique only *after* the institution prefix is applied, which is what `prefix` is for |

Two things to expect after importing it:

- **Institution codes need shortening.** A newly created institution gets the
  full name as its code, so Berkeley's teams will read
  *"University of California, Berkeley A"* on a draw. Fix it once on the
  Institutions tab and every team follows.
- **Swing teams are included on purpose** — 34 competing teams plus 2 swings is
  the realistic way a field reaches a multiple of four. They never break. If you
  want 36 competing teams instead, change `swing` to `normal` on the last two
  rows and give them institutions.

A leading UTF-8 BOM — which Excel writes when you *Save As CSV* — is tolerated;
checked directly, since a BOM ahead of the `team` header would otherwise read as
an unrecognized column and fail the whole import.

## Why there are no `.pdf` files checked in

Neither render step could run in the environment these were written in.

- **Mermaid** needs `@mermaid-js/mermaid-cli` from npm, and the sandbox reaches
  only two hosts. No `mmdc`, and no CDN to load `mermaid.js` from either — which
  also rules out hand-writing an HTML wrapper around the diagram source.
- **Chrome** is installed, but it aborts before rendering: it cannot create its
  `ProcessSingleton` socket. `bind()` on a unix socket returns `EPERM` here,
  confirmed directly. This is the same restriction that stops `flutter test`
  from opening its loopback listener.

Both commands above are the real thing and should work on your machine as-is;
they were simply not executed, so treat them as untested rather than verified.
