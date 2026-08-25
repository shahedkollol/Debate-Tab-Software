# Debate Tab App

Tournament tabulation for **British Parliamentary** (4 teams/room) and **Asian
Parliamentary** (2 teams/room) debate, inspired by Tabbycat. Flutter + Firebase,
Android and web.

This repo is a hand-written Flutter scaffold, not a generated project — the
environment it was built in has no Flutter SDK and no access to pub.dev. You run
the `flutter create` step yourself, locally, then drop these files in. That's
steps 1–2 below; everything after is normal.

---

# Setup

## 0. Prerequisites

- Flutter SDK installed (`flutter --version` should work)
- A Firebase account (console.firebase.google.com)
- Node.js installed, for the Firebase CLI

## 1. Create the real Flutter project

```bash
flutter create debate_tab_app --platforms=android,web
```

## 2. Drop in this scaffold

Copy everything from this repo **into** the project `flutter create` just made,
overwriting `lib/main.dart` and `pubspec.yaml`:

```
debate_tab_app/           <- the one `flutter create` made
├── android/              <- keep (from flutter create)
├── web/                  <- keep (from flutter create)
├── lib/                  <- REPLACE with this repo's lib/
├── test/                 <- ADD
├── pubspec.yaml          <- REPLACE with this repo's pubspec.yaml
├── firebase.json         <- ADD
├── firestore.rules       <- ADD
└── firestore.indexes.json <- ADD
```

## 3. Create the Firebase project and connect it

```bash
npm install -g firebase-tools
firebase login

dart pub global activate flutterfire_cli
flutterfire configure
```

`flutterfire configure` selects a Firebase project for generating
`firebase_options.dart` — but that's separate from the plain `firebase` CLI,
which needs its own link to a project before `deploy` works. Set that up once:

```bash
firebase use --add
```

Pick the project `flutterfire configure` just used and accept the default alias.
This writes `.firebaserc`; without it, `firebase deploy` fails with "no current
active project."

`flutterfire configure` will:

- let you pick or create a Firebase project in the browser
- ask which platforms to register (choose Android + Web)
- **overwrite `lib/firebase_options.dart`** with real values

The placeholder `firebase_options.dart` in this repo deliberately throws if it's
still in place — that's your signal `flutterfire configure` hasn't been run.

In the Firebase console, also turn on:

- **Authentication → Sign-in method → Email/Password**
- **Authentication → Sign-in method → Anonymous** — required, not optional. The
  public tab site and the judge portal have no account to sign in with, and
  every read rule now demands *some* session, so `PublicSessionGate` signs those
  visitors in anonymously before their first read. Leave this off and `/public`
  and `/judge/{id}/{token}` show "Could not start a session" instead of a tab.
  See [Security rules](#security-rules-and-one-honest-caveat) for what that
  session is and isn't worth.
- **Firestore Database → Create database** (production mode; the rules file
  handles access control)

## 4. Deploy the rules and the indexes

```bash
firebase deploy --only firestore:rules,firestore:indexes
```

Both, not just rules. Three screens (teams, venues, adjudicators) sort with an
`orderBy` on a field they don't filter on, and those queries fail at runtime
until the composite indexes exist. See
[Firestore indexes](#firestore-indexes) for what's in the file and why nothing
else is.

## 5. Create your account

Registration is self-service — run the app (step 6) and use **Create account**
on the login screen. A brand new account starts with **no tournaments and no
admin access anywhere**. Creating a tournament from the picker is what makes you
its admin — scoped to that tournament, not a global role. This is enforced by
`firestore.rules` (`tournaments/{id}.creatorUid`), not just by the app's UI.

**If you want to see and manage *every* tournament**, including ones other people
create later, that's a separate, manually-granted flag:

1. Register normally through the app first.
2. Firestore console → `users` collection → find your document (the ID is your
   account's UID, from Authentication → Users).
3. Edit `isSuperAdmin` from `false` to `true`.

That's the only manual step, deliberately: nothing in the app can grant that flag
to itself or anyone else.

## 6. Run it

```bash
flutter pub get
flutter run -d chrome
```

You land on the login page. Register, and you'll land on the tournament picker —
empty at first. Create a tournament and you're its admin.

---

# Running a tournament

The features in the order you'd actually use them.

### 1. Participants, venues, adjudicators

`/admin/tournaments/:id/participants` — institutions, teams and their speakers.
Teams are typed `normal`, `swing` or `bye`; swing and bye teams fill rooms but
can never break or appear in standings as real entries.

**Bulk import.** The Teams tab has a second FAB that opens a paste box: copy a
block of cells straight out of Excel or Google Sheets and drop it in. Registration
arrives as a spreadsheet, and typing 60 teams in one at a time is the single most
tedious thing a tab team does.

It's a paste box rather than a file picker on purpose — a file picker means a
per-platform plugin, and pasting from a spreadsheet gives tab-separated text
anyway, which the parser detects. A header row is required; everything except the
team-name column is optional:

| Column | Aliases | Notes |
|---|---|---|
| team | `team name`, `reference`, `team code`, `name` | **required** — without it the whole paste is refused rather than guessing by position |
| institution | `school`, `university`, `inst`, `club`, `society` | matched case-insensitively against existing institutions' **name or code**, so a sheet saying "Oxford" finds "Oxford Debating Society" with code "Oxford". Unmatched names are created. |
| speaker1, speaker2… | `spk1`, `s1` | one column per speaker |
| speakers | `speaker names`, `members` | alternative to the above — names split on `;`, `/` or `&` (not comma; in a real CSV that's already a field boundary) |
| type | `team type` | `normal` / `swing` / `bye`, defaults to `normal` |
| prefix | `use prefix`, `institution prefix` | `yes`/`no`/`true`/`false`/`y`/`n`/`1`/`0`. Defaults to **on** when an institution is named, since "Oxford" + "A" reading as "Oxford A" is the overwhelmingly common intent and a bare "A" on a draw is useless. |

The dialog re-parses on every keystroke and previews what it will create before
anything is written. **Errors** skip a single row and name its line; **warnings**
(an unrecognized column, a team with no speakers) don't block. A bad row never
stops the good rows around it, and duplicates are caught case-insensitively on the
*display* name — so "A" from Oxford and "A" from Cambridge are correctly two
different teams.

One limit worth naming: teams are written one at a time, not in a batch, so a
failure partway through leaves the earlier teams created. The dialog says so. A
batch would be atomic but couldn't report which row failed, which is the more
useful thing when a paste of 60 rows goes wrong.

The parse itself is pure Dart in `participants/domain/team_csv.dart` (hand-rolled
RFC 4180, no `package:csv`) and is the most heavily tested thing in the app —
quoted fields containing commas, `""` escapes, newlines inside quotes, and
CRLF/lone-CR endings all have to survive, and none of that needs a Firestore
connection to verify.

`/admin/tournaments/:id/venues` — rooms with a `priority`. Higher priority venues
get allocated first, which is how the main hall ends up hosting the top bracket.

`/admin/tournaments/:id/adjudicators` — judges with a test score and a generated
`privateUrlToken` (see [the judge flow](#the-session-less-judge-flow)).

### 2. Rounds

`/admin/tournaments/:id/draw` — the round list. Each round carries a stage
(`preliminary` / `elimination`), a `roundNo`, and four independent release flags:

| Flag | Gates |
|---|---|
| `drawReleased` | whether the room list shows on the public site |
| `motionReleased` | whether this round's motion shows on the public site |
| `resultsReleased` | whether the round can feed a published standings snapshot |
| `silent` | a round whose results are never published, so teams can't infer the break |

Nothing is released by default. The flags are separate on purpose: releasing a
draw and releasing its motion are different moments in a real tournament.

### 3. Round-level availability

`/admin/tournaments/:id/draw/:roundId/availability` — who can't take part in this
one round, across three independent kinds: teams, adjudicators, venues.

**Opt-out, not opt-in.** The document records who is *un*available, so a round
with no availability document means "everyone's in" and draws correctly with zero
setup. Real Tabbycat models it the other way (nobody available until ticked),
which is safer at scale but costs the tab team a bulk-tick before every round.
The cost of this choice is real and worth naming: forget to mark someone absent
and they get drawn into a room they can't attend.

Stored as one document per round (`rounds/{roundId}/availability/current`), so a
round's whole picture is one read and one write. There's a **Copy from another
round** action, because absences persist — someone who missed round 3 usually
misses round 4.

### 4. Draw

`/admin/tournaments/:id/draw/:roundId` — generate, inspect, edit, release.

The generator brackets teams by points, pulls up where a bracket doesn't divide
evenly, then within a bracket tries to avoid repeat matchups, repeat institutions
and repeated positions, using each team's position history from previous rounds.
Availability filters the pool first. Rooms that couldn't satisfy a constraint come
back carrying **warnings** rather than silently violating it — the tab team decides
whether a repeat matchup is acceptable, not the software.

Scope, stated plainly: one pairing method rather than fold/slide/random as
configurable options; conflict avoidance by swapping *within* a bracket, not full
cross-bracket one-up-one-down; BP position optimization brute-forced per room (24
permutations) rather than the whole-draw joint optimization Tabbycat solves with
the Hungarian algorithm. Each simplification is commented at the point it happens
in `draw_generator.dart`.

`/admin/tournaments/:id/draw/:roundId/allocate` — adjudicator allocation:
strongest panels to the top brackets, with a chair designated per room.
Conflicts live on the adjudicator document as three id lists — teams,
institutions, and other adjudicators they shouldn't sit on a panel with — and a
room the allocator couldn't fill cleanly is flagged rather than quietly
conflicted.

### 5. Motions

`/admin/tournaments/:id/motions` — a pool of motions with optional info slides.
A motion is private until it's both **assigned to a round** and that round has
`motionReleased` set. An unassigned motion is part of the tab team's pool for
later rounds; publishing it would leak what's coming.

### 6. Ballots

`/admin/tournaments/:id/draw/:roundId/ballot/:debateId` — enter, edit, confirm,
discard.

BP scores 3/2/1/0 by room rank; AP scores 1/0. Speaker scores are per speech,
with a `discardedFromRanking` flag for the "covering for an absent teammate"
case: someone giving two constructive speeches has one of the two excluded from
their personal speaker ranking, while both still sum into the team's total.

`discarded` on a ballot voids the entire submission (judge error, resubmission) —
a different thing from `discardedFromRanking` on one speech.

### 7. Standings

`/admin/tournaments/:id/standings` — team and speaker tables, computed from
confirmed, non-discarded ballots in **preliminary rounds only**. Tiebreaks run
points → total speaks → (BP only: firsts, then seconds) → lowest speaker-score
standard deviation. Tied teams share a rank.

This screen shows everything, including silent rounds. What the public sees is a
separate, deliberate snapshot — see [Publishing](#publishing-to-the-public-site).

### 8. Break and knockouts

`/admin/tournaments/:id/break` — break categories (Open, ESL, Novice, …), each
with its own break size and optional eligibility set. An empty eligibility set
means every normal team is eligible.

`/admin/tournaments/:id/break/:categoryId` does three things, in order:

1. **Compute the break.** Takes the top N from standings *in standings order*,
   preserving their existing tiebreak order rather than re-sorting — the break
   has to agree with the published table exactly or the two screens contradict
   each other. Seeds renumber from 1 within the category, so an ESL break doesn't
   inherit open-break seed numbers. Safe to re-run: results change late, and a
   break has to be re-derivable.

   Warnings, never fatal, because the fix is a human decision:
   - a tie *across the cut line* — named teams, and how many of them can break
   - fewer eligible teams than the break size
   - a standing whose team was deleted after results were entered

2. **Generate the elimination rounds.** Creates every round up front (named and
   numbered: Octofinals → Quarterfinals → Semifinals → Grand Final) but only
   draws the first. That's what lets an admin see the whole shape of the knockout
   stage and set motions against each round in advance.

3. **Draw the next round** from the previous one's confirmed results.

**Break sizes** must fold to exactly one final with no byes: BP needs 4 × a power
of two (4, 8, 16, 32, 64), AP needs a power of two. A 12-team BP break is
rejected rather than half-supported — it needs partial-bye rounds, which this
doesn't implement, and silently generating a broken bracket would be worse than
saying so.

**Pairing** folds bands so no room is a group of death. A 32-team BP break gives
8 rooms; room 1 is seeds 1/16/17/32, room 8 is 8/9/24/25 — every room summing to
the same seed total (66). AP folds once, the familiar 1-vs-N tennis bracket.
Advancement re-seeds by *original break seed*, not by knockout placing, which is
what keeps a bracket a bracket.

A room with no confirmed ballot contributes nobody and is reported as
unresolved. `drawNextRound` refuses rather than half-draws, because a partial
knockout round is worse than none: it looks finished.

One simplification worth naming: real BP elimination rooms often randomise
positions or let teams choose. Here the strongest remaining seed takes OG and the
rest fill OO/CG/CO in seed order — deterministic, so regenerating gives the same
rooms, and editable by hand on the draw page afterwards.

### 9. Adjudicator feedback

`/admin/tournaments/:id/feedback` — every judge with their average score (1–5)
and submission count; `/admin/tournaments/:id/feedback/:adjudicatorId` for the
individual submissions.

Feedback is stored under the adjudicator being **rated**
(`adjudicators/{id}/feedback/{feedbackId}`), not under the person rating them.
That makes "show me everything said about this judge" a single subcollection
read, which is the query a tab team actually runs. The cost: "show me everything
I submitted" would need a collection-group query — nothing in the app asks for
it.

An adjudicator with no feedback has `averageScore == null`, not `0` — a judge
nobody has rated is not a judge rated zero. Comment counts ignore
whitespace-only submissions, so "2 comments" never means one blank card.

Both teams and adjudicators can submit, from the judge flow below.

### 10. Deleting a tournament

The tournament dashboard has a delete action behind a **typed confirmation** — you
retype the tournament's name. Deleting removes every round, room, ballot, team,
speaker, adjudicator, venue, motion, break category and feedback document.
Institutions are shared between tournaments and are not touched.

Firestore does not cascade deletes, so the repository walks the tree explicitly
and batches the writes in chunks of 400 (the hard cap is 500 — 400 leaves
headroom). A "second tap to confirm" barrier isn't enough for an action with no
undo and no backup; making an admin retype the name is the cheapest way to
guarantee they read *which* tournament they're about to destroy.

---

# The public tab site

`/public` lists tournaments; `/public/{slug}` is one tournament's tab site — four
tabs, no account, shareable link.

| Tab | Shows | Gated by |
|---|---|---|
| Draws | rooms, sides, chair and panel | `round.drawReleased` (app-level) |
| Standings | team and speaker tables | a published snapshot document (rules-level) |
| Break | seeded break per category | `category.roundsGenerated` (**rules-level**) |
| Motions | motion + info slide | `round.motionReleased` **and** the motion being assigned to a round (app-level) |

Every tab keys off a deliberate release flag, never off "does the data exist".
A generated-but-unreleased draw, an unpublished table and an unannounced break
all sit in Firestore and all have to be invisible here — that gap is the entire
reason those flags exist.

The "app-level" / "rules-level" column matters: two of the four are enforced by
Firestore itself and would hold up against someone querying the database directly
(with a token they minted themselves — see the caveat below), and two are
enforced only by this app's own queries. Which, and why, is in
[Security rules](#security-rules-and-one-honest-caveat) below.

Silent rounds show their draw with "results are not published" rather than being
hidden: competitors still need to know which room to go to.

## Publishing to the public site

Standings on the public site are a **snapshot**, not a live computation. The
admin standings screen has a publish bar (visible to admins only) that writes a
denormalized document to
`tournaments/{id}/publicReleases/standings`, and an Unpublish that removes it.

Why a snapshot at all: public visitors hold an anonymous session at most, and
ballot reads require a *registered* account (see the rules below), so there's
nothing for them to compute a table *from*. Publishing is also
the natural place to be strict — the snapshot counts only rounds that are
preliminary, `resultsReleased` **and** not `silent`, where the admin screen shows
everything.

The publish confirmation names both halves: what was counted, and what was
**withheld**. The withheld list is the important one — an admin who expected a
round to count needs to learn that here, not from a competitor. The bar also
shows which round the live public table stops at, because the two things that go
wrong in practice are publishing too early and forgetting to republish after a
round.

Rows store team and speaker **names**, not ids, so the snapshot stands on its own
for a reader with no access to the `teams` collection.

## The session-less judge flow

`/judge/{adjudicatorId}/{token}` — a judge opens their private link and submits
ballots and feedback with no account at all, authenticated purely by
`Adjudicator.privateUrlToken`.

"Session-less" means *account-less*, which since the rules lockdown is a slightly
narrower claim than it used to be: `PublicSessionGate` gives the route an
anonymous Firebase session so its reads pass `isSignedIn()`. That session is not
an identity and grants nothing beyond reading tournament structure — it can't
read a single ballot. Authorization to *write* still rests entirely on the token.

The token is written *into* the created ballot and feedback documents, because a
Firestore rule can only inspect the request payload and the database — it has no
other way to see it. The rule cross-checks the submitted token against the real
adjudicator record.

Consequence worth knowing: the judge link now needs Anonymous sign-in enabled in
the Firebase console, and a judge whose device can reach Firestore but is blocked
from the Auth endpoint sees "Could not start a session" rather than a ballot form.

### Handing the link out

**Adjudicators → the 🔗 icon on a row.** The dialog shows the judge's full
absolute URL, ready to paste, with **Copy**.

Two things about it:

- **Opening the dialog does not change the link.** It shows the token the
  adjudicator already has, and mints one only if they have none yet. Revoking is
  the separate **Regenerate** button, which confirms first — a leaked link is the
  only reason to use it, because the old URL stops working immediately.
- **The host in the URL is wherever the admin page is open.** On
  `localhost:1234` the dialog quotes `localhost:1234`, which is right for testing
  and useless in an email. Send links from the deployed site.

The URL is built by `shareableLink()` in `lib/core/router/shareable_link.dart`,
which is also what the dashboard's public-site card uses. `main.dart` calls
`usePathUrlStrategy()`, so routes are real paths (`/judge/…`) rather than
go_router's default `/#/judge/…`. The server-side half of that is the
`** → /index.html` rewrite already in `firebase.json`; **any host serving
`build/web` needs an equivalent rewrite**, or a deep link will 404 instead of
booting the app.

---

# Firestore data shape

```
users/{uid}                                     isSuperAdmin, tournamentRoles
tournaments/{id}                                name, slug, format, creatorUid
  rounds/{roundId}                              stage, roundNo, release flags, silent
    availability/current                        unavailable team/adj/venue ids
    debates/{debateId}                          teams[] (teamId+side), venueId, panel[]
      ballots/{ballotId}                        teamScores[], speakerScores[], confirmed
  breakCategories/{categoryId}                  breakSize, eligibleTeamIds, entries[]
  publicReleases/standings                      the published snapshot
teams/{teamId}                                  tournamentRef, reference, type, speakers[]
adjudicators/{adjudicatorId}                    tournamentRef, name, testScore, privateUrlToken
  feedback/{feedbackId}                         source, score, comments, submitter*
institutions/{institutionId}                    shared across tournaments
venues/{venueId}                                tournamentRef, name, priority
motions/{motionId}                              tournamentRef, roundId?, text, infoSlide?
```

Teams, adjudicators, venues and motions are **top-level** collections keyed by a
`tournamentRef` field rather than nested under the tournament. Rounds, debates
and ballots are nested. The split is deliberate: nesting rounds/debates/ballots
keeps a round's data local to one read path, while keeping participants
top-level lets them be queried and sorted without a collection-group query.

Deep nesting also has a rule cost worth knowing: **Firestore rules do not
inherit downward**. Each nested `match` block states its own permissions, which
is why `firestore.rules` repeats the admin check at every level.

## Server timestamps

`submittedAt` and `publishedAt` are written with `FieldValue.serverTimestamp()`
and are deliberately absent from every `toFirestore()` — the client clock isn't
trusted. Consequence: a document reads back with a **null** timestamp until the
server round-trip lands, so nothing sorts by these fields with `orderBy`.
Ordering that needs them is done client-side.

## Firestore indexes

`firestore.indexes.json` carries four entries:

| Collection | Fields | Why |
|---|---|---|
| `teams` | `tournamentRef` + `reference` | equality filter plus `orderBy` on a different field |
| `venues` | `tournamentRef` + `priority` desc | same |
| `adjudicators` | `tournamentRef` + `name` | same |
| `ballots` | `confirmed` + `discarded` | the hottest query in the app; cheap insurance |

**Why there aren't more.** A single equality filter, or a single `orderBy`, is
served by Firestore's automatic single-field indexes. So none of these need an
entry, despite looking like they might:

- motions by `tournamentRef` — single equality filter
- tournaments by `slug` — single equality filter
- rounds by `breakCategoryId` — single equality filter
- debates by round — a subcollection read, no filter at all

A composite index is needed when a query combines an equality filter with an
`orderBy` on a *different* field, which is exactly the three participant screens
above. The `ballots` entry is equality-only and may well be served from
single-field indexes anyway; it's kept because that query runs on every
standings computation and the entry costs almost nothing.

## Security rules, and one honest caveat

`firestore.rules` is the real authorization gate. The client-side `canManage`
check (`profile?.isAdminOf(tournamentId)`) only decides whether to *draw* a
button — it is UX, not security.

**There is no `allow read: if true` anywhere in the ruleset.** Access comes in
two tiers, and the distinction between them is load-bearing:

| Helper | Means | Gates |
| --- | --- | --- |
| `isSignedIn()` | any session, **including anonymous** | reading tournament structure: tournaments, rounds, debates, availability, teams, adjudicators, venues, motions, institutions, published releases |
| `isRegistered()` | a real email/password account | reading ballots; creating ballots, feedback, tournaments; anything in `users`; institution writes |

- **Ballots** are readable only by *registered* accounts. This is the boundary
  that matters: results are not public data, and it's why the public standings
  snapshot exists. Note the judge portal has never been able to read ballots —
  it submits them and that's all.
- **Feedback** is readable only by that tournament's admins. Judges can create
  it via the token check; they can't read what's been said about them.
- **Break categories** are readable only once `roundsGenerated == true`, or by
  that tournament's admins. Who broke is the most sensitive pre-announcement
  data in the app, and this is the one release flag Firestore enforces itself.
- **Creating** anything requires being that tournament's admin, or passing the
  judge-token check for the two documents that flow allows (ballots, feedback).

### How the account-less flows get a session

The public tab site and `/judge/{id}/{token}` have nobody to sign in as, which
is why those collections were world-readable to begin with. Each of those five
routes is now wrapped in `PublicSessionGate`, which calls
`AuthRepository.ensureAnonymousSession()` before the page's first Firestore read.
Three details are deliberate:

- It is a **no-op when a session already exists**. `signInAnonymously()` on a
  signed-in account replaces it, so without that guard an admin would be
  silently logged out for opening `/public` to check their own tab site.
- It waits for Firebase to report initial auth state before signing in. On web
  `currentUser` is null for a moment while persisted sessions restore, and
  signing in during that window would race the restore.
- **The rest of the app treats an anonymous session as signed out**
  (`registeredUserProvider`). It has no `users/{uid}` profile, so admitting it
  would park a spectator on the splash screen forever waiting for a profile that
  never arrives — and would bounce a visitor who once opened `/public` away from
  `/login` as "already signed in". `submitterUid` on a ballot reads from the same
  provider, so a judge's ballot records `unknown` rather than a throwaway uid
  that looks like an account but identifies nobody.

### The caveat: this raises the cost, it does not close the hole

**An anonymous session is not enforcement.** The web API key needed to mint one
is embedded in the client and public by design, so a determined scraper can
still get a token. `drawReleased` and `motionReleased` therefore remain enforced
by the app, not by Firestore: someone who mints a token can still read a draw or
a motion before it's released.

What actually changed is worth stating precisely, because it's easy to overclaim:

1. Reading the database now requires a Firebase client handshake rather than a
   bare unauthenticated REST `GET`.
2. "Has a session" can now be spelled separately from "is a real account", which
   is what keeps ballots and feedback out of anonymous reach.

Point 2 was mandatory, not a bonus. Six rules previously said `isSignedIn()`
meaning "a logged-in human" — including **ballots read** and **ballots/feedback
create**. Enabling anonymous sign-in without splitting them would have been a net
security *loss*: anyone could mint a token and read every ballot in the database
or forge ballots on any debate.

**App Check is the piece that would make this a real boundary.** It attests that
a request came from a genuine instance of your app, which a `curl` loop can't
fake. Enable it in the console and add `firebase_app_check`; the rules don't
change. That is the single highest-value follow-up here, and it isn't done.

Two structural obstacles remain for anyone wanting the release flags enforced
per-document rather than per-session:

- **Rules are not filters.** A `list` query is denied outright unless the rule
  can be proven for every document it could return, so closing a read gap means
  changing the client's queries in lockstep with the rules. That's exactly what
  the break lockdown required: `BreakRepository.watchAnnounced` carries a
  `where('roundsGenerated', == true)` clause that is the client half of the rule,
  and the public site uses a separate provider from the admin screens rather than
  filtering one query's results in Dart.
- **`motions` would need a schema change.** `motionReleased` lives on the
  *round*, and no client `where` clause can prove a fact about a different
  document — so a `released` boolean would have to be denormalized onto each
  motion and kept in sync.

And one that can't be solved in the rules at all: the judge portal reads every
round and every debate in the tournament and filters to its own panels
client-side, because **a judge is told their room before the draw goes public**.
A read rule can't inspect their URL token — only writes carry
`request.resource.data`, which is why `isValidJudgeToken(data)` works for
`create` and is impossible on `read`. So no condition on `debates` admits the
judge and excludes a stranger; only App Check narrows who "a stranger" can be.

---

# Project structure

```
lib/
├── main.dart                      # Firebase init
├── app.dart                       # MaterialApp.router + theme
├── firebase_options.dart          # generated by flutterfire configure
│
├── core/                          # cross-feature, no domain knowledge
│   ├── theme/app_theme.dart
│   ├── router/app_router.dart      # every route + the role-based redirect
│   └── widgets/loading_view.dart
│
└── features/
    ├── auth/                      # sign-in, registration, per-tournament roles,
    │                              #   PublicSessionGate for the no-account routes
    ├── tournaments/               # CRUD, dashboard, delete-with-confirmation
    ├── participants/              # institutions, teams, speakers
    ├── venues/
    ├── adjudicators/              # judges, test scores, private URL tokens
    ├── availability/              # per-round team/adj/venue absences
    ├── draw/                      # rounds, generation, allocation, history
    ├── motions/
    ├── ballots/                   # scoring, confirmation, BP/AP points
    ├── standings/                 # team + speaker tables, tiebreaks
    ├── break_stage/               # categories, seeding, brackets, knockouts
    ├── feedback/                  # adjudicator feedback + summaries
    ├── public/                    # the no-account tab site + publishing
    ├── adjudicator/               # signed-in adjudicator landing
    └── judge/                      # session-less /judge/{id}/{token} flow
```

Every feature splits four ways:

```
domain/        pure Dart — models and algorithms
data/          repositories and services — the only place Firestore appears
application/   Riverpod providers — state
presentation/  widgets and pages
```

## The one architectural rule that matters

**`domain/` is pure Dart.** No `cloud_firestore`, no Riverpod, no Flutter.
Models read a raw `Map<String, dynamic>` and duck-type timestamps:

```dart
submittedAt: submittedAt is DateTime
    ? submittedAt
    : (submittedAt as dynamic)?.toDate() as DateTime?,
```

This isn't purism. A `cloud_firestore` import pulls in
`package:flutter/foundation.dart` → `dart:ui`, which makes the whole transitive
graph unrunnable outside a Flutter host — so one stray `as Timestamp` cast in a
leaf model is enough to make `BracketGenerator` and `BreakCalculator`
untestable. It's also strictly more robust: the plain cast throws if the field
arrives already decoded as a `DateTime`.

The algorithms that carry the real risk — draw generation, points, standings,
break seeding, bracket folding — all live in `domain/` and take plain values, so
they can be tested without a database.

## Providers

`.family` providers are keyed by Dart 3 **records** for structural equality:

```dart
ref.watch(debateListProvider((tournamentId, roundId)));
```

Two separate widgets asking for the same `(tournament, round)` pair share one
stream, rather than each opening their own.

---

# Tests

```bash
flutter test
```

`test/` covers the pure domain layer — the parts where a wrong answer is a wrong
tournament result:

| File | Covers |
|---|---|
| `test/draw/draw_generator_test.dart` | room size per format, bracketing and bracket order, pull-ups (who comes up, and that they're spread one-per-room rather than stacked), BP position optimization against history, determinism, institution and rematch clashes both swapped apart and warned about when unavoidable, `matchupKey` symmetry, empty input |
| `test/standings/standings_calculator_test.dart` | points ordering, zero-ballot teams, every tiebreak in turn (speaks → firsts → seconds → stdev) and that AP never counts firsts, shared ranks with skips, speaker totals, `discardedFromRanking` excluded from the individual but still counted for the team, reply speeches, unspoken speakers absent rather than zero |
| `test/ballots/points_calculator_test.dart` | summing across ballots, a team with no ballots present at `0` rather than missing, stale team ids ignored, AP win/loss, and — pinned deliberately — that this function does *not* filter discarded ballots |
| `test/participants/team_csv_test.dart` | the RFC 4180 parser (quoted commas, `""` escapes, newlines inside quotes, CRLF/lone-CR, unterminated quotes, tab-vs-comma detection), header aliases and fuzzy matching, both speaker-column shapes, type and prefix parsing, per-row validation and duplicate detection, institution collection |
| `test/break_stage/bracket_generator_test.dart` | valid break sizes, round counts and names, the BP band fold (including seed sums), AP pairing, short fields, advancement and re-seeding, unresolved and discarded rooms |
| `test/break_stage/break_calculator_test.dart` | top-N seeding, swing/bye exclusion, restricted categories, short breaks, the tie-across-the-cut-line warning, deleted teams |
| `test/availability/round_availability_test.dart` | opt-out defaults, per-kind isolation, idempotence, immutability, `copyToRound`, byte-identical serialization |
| `test/feedback/feedback_summary_test.dart` | null-vs-zero averages, whitespace comment counts, source round-trips, serialization |
| `test/public/public_standings_release_test.dart` | never-published vs published-and-empty, denormalized names, int-to-double reads, blank-row degradation |

**One thing to know if you're reading this in the environment that built it:**
`flutter test` could not be executed here. It needs a loopback listening socket
to drive `flutter_tester`, and socket creation is denied in that sandbox — the
run dies on `Failed to create server socket ... Operation not permitted` with
every file reported as `loading ... [E]`.

So these files are analyzer-clean (`dart analyze lib/ test/` → no issues) and
every assertion in them was machine-verified against the real library code by a
throwaway plain-Dart runner — 121 checks, all passing — but **the suite itself has
never been run by the Flutter harness.** On your machine, `flutter test` will run
it for real. Do that first.

That runner earned its keep: it caught two assertions of mine that were simply
wrong about the code's behaviour, one of which crashed it. Both were fixed in the
tests, not the code — the documented behaviour in each case turned out to be the
better one. Where a test now pins something surprising, the reason is in a comment
next to it.

---

# Deliberately not built

- **Cloud Functions.** Everything is client-side plus rules. An earlier plan had
  a function copying released debates into a `publicDraws` collection; the
  published-snapshot pattern replaced it for standings, and draws are read
  directly (see the rules caveat above).
- **Tabbycat's full draw optimizer.** One pairing method, in-bracket swaps for
  conflict avoidance, per-room position brute force. Good enough to run a
  tournament; not the Hungarian-algorithm whole-draw solve.
- **Adjudicator feedback questionnaires.** Feedback is one 1–5 score plus a
  comment, not Tabbycat's configurable question sets.
- **Partial-bye brackets.** Break sizes that don't fold cleanly are rejected
  rather than approximated.
- **Randomised elimination positions.** Deterministic seed order, editable by
  hand.
- **Live-updating public standings.** Publishing is explicit, and that's the
  point.
- **Printed ballots / PDF export.** Wants `pdf` + `printing`, and the environment
  this was built in can't reach pub.dev — adding them would mean shipping code
  that had never been compiled, which is worse than not shipping it. The layout
  work is real but the dependency is the blocker, not the design.
- **CSV *export*.** Import exists because registration arrives as a spreadsheet.
  Export is the mirror image and would reuse none of the parser — the standings
  screens are the thing a tab team actually copies out of, and they're already
  selectable text.
- **Speaker-level break categories.** Breaks are team-only. A best-speaker award
  is read off the speaker standings table by hand.
- **App Check.** Not "not needed" — it is the one item on this list that closes a
  real gap rather than trims a feature. Anonymous sessions make every read
  require a Firebase handshake, but the key to mint one is public, so App Check
  is what would turn that into an actual boundary. Left out because it needs
  per-platform attestation setup (reCAPTCHA for web, Play Integrity for Android)
  against a live console this build has no access to, and a half-configured App
  Check locks the app out of its own database. Enable it in the console and add
  `firebase_app_check`; `firestore.rules` doesn't change.
