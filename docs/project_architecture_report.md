# Debate Tab App — Architecture & System Report

## 1. Executive Summary

**Debate Tab App** is a full-featured tournament tabulation platform for **British Parliamentary (BP)** (4 teams/room) and **Asian Parliamentary (AP)** (2 teams/room) debate formats, inspired by Tabbycat. Built with **Flutter (Android & Web)** and **Firebase (Firestore & Authentication)**.

The project follows a clean **Feature-First + 4-Layer Architecture** pattern:
```
domain/        Pure Dart — models, math, algorithms (Zero Flutter/Firestore dependencies)
data/          Repositories, Firestore collections, serializers
application/   Riverpod State Providers & Services
presentation/  Flutter UI Widgets, Pages, Dialogs
```

---

## 2. Global Directory & Module Map

| Feature Directory | Primary Responsibility | Key Files |
|---|---|---|
| [lib/core/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/core) | Shared routing, theme, and common widgets | [app_router.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/core/router/app_router.dart), [shareable_link.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/core/router/shareable_link.dart), [app_theme.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/core/theme/app_theme.dart) |
| [lib/features/auth/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/auth) | Authentication, user profiles, RBAC, anonymous session gating | [auth_repository.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/auth/data/auth_repository.dart), [public_session_gate.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/auth/presentation/public_session_gate.dart) |
| [lib/features/tournaments/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/tournaments) | Tournament CRUD, dashboard, cascading delete | [tournament_dashboard_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/tournaments/presentation/tournament_dashboard_page.dart), [tournament_repository.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/tournaments/data/tournament_repository.dart) |
| [lib/features/participants/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/participants) | Institutions, teams, speakers, CSV bulk importer | [team_csv.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/participants/domain/team_csv.dart), [participants_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/participants/presentation/participants_page.dart) |
| [lib/features/venues/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/venues) | Venue rooms, priority-based allocation | [venue.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/venues/domain/venue.dart), [venues_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/venues/presentation/venues_page.dart) |
| [lib/features/adjudicators/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/adjudicators) | Judges, test scores, conflict matrices, private tokens | [adjudicator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/adjudicators/domain/adjudicator.dart), [adjudicators_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/adjudicators/presentation/adjudicators_page.dart) |
| [lib/features/availability/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/availability) | Per-round opt-out absence tracking for teams, judges, venues | [round_availability.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/availability/domain/round_availability.dart), [availability_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/availability/presentation/availability_page.dart) |
| [lib/features/draw/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/draw) | Round management, draw generation, adjudicator allocation | [draw_generator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/draw/domain/draw_generator.dart), [allocator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/draw/domain/allocator.dart), [draw_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/draw/presentation/draw_page.dart) |
| [lib/features/motions/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/motions) | Motion pool, info slides, round assignment, release gating | [motion.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/motions/domain/motion.dart), [motions_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/motions/presentation/motions_page.dart) |
| [lib/features/ballots/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/ballots) | Result entry, scoring validation, confirm/discard auditing | [ballots_index_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/ballots/presentation/ballots_index_page.dart), [ballot_form_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/ballots/presentation/ballot_form_page.dart), [ballot_repository.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/ballots/data/ballot_repository.dart) |
| [lib/features/standings/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/standings) | Team & speaker standings calculation, tiebreak algorithms | [standings_calculator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/standings/domain/standings_calculator.dart), [standings_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/standings/presentation/standings_page.dart) |
| [lib/features/break_stage/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/break_stage) | Break categories, seeding, bracket generation, knockout progression | [break_calculator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/break_stage/domain/break_calculator.dart), [bracket_generator.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/break_stage/domain/bracket_generator.dart) |
| [lib/features/feedback/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/feedback) | Adjudicator feedback, ratings, and summary metrics | [feedback_repository.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/feedback/data/feedback_repository.dart), [feedback_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/feedback/presentation/feedback_page.dart) |
| [lib/features/public/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/public) | Anonymous public tab site (`/public/:slug`) | [public_tournament_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/public/presentation/public_tournament_page.dart), [public_standings_release.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/public/domain/public_standings_release.dart) |
| [lib/features/judge/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/judge) | Token-authenticated judge portal (`/judge/:id/:token`) | [judge_home_page.dart](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/judge/presentation/judge_home_page.dart) |

---

## 3. Detailed Feature Breakdown: What is Handled Where

### 1. Authentication & Access Control ([lib/features/auth/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/auth))
* **Email & Password**: Registration and login for tournament administrators and registered accounts.
* **Per-Tournament RBAC**: User roles (`admin`, `adjudicator`, `team`) stored in Firestore (`users/{uid}.tournamentRoles`). Tournament creator is automatically tournament admin.
* **Anonymous Session Gating (`PublicSessionGate`)**: Automatically mints an anonymous Firebase session for public visitors and judges so that database reads pass Firestore security rules without prompting a login dialog.

### 2. Tournament Shell & Navigation ([lib/features/tournaments/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/tournaments))
* **Dashboard (`TournamentDashboardPage`)**: Central navigation hub with 9 section tiles, public site link generator/copier, and format metadata chips.
* **Cascading Delete**: Walks all nested subcollections (rounds, debates, ballots, feedback) and batches their deletion in chunks of 400 with a typed name confirmation.

### 3. Participants & CSV Import ([lib/features/participants/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/participants))
* **Entities**: `Institution` (shared across tournaments), `Team` (with type `normal`, `swing`, `bye`), and embedded `TeamSpeaker`.
* **RFC 4180 CSV / TSV Parser (`team_csv.dart`)**: Hand-rolled pure Dart spreadsheet parser supporting quoted fields, multi-speaker columns, aliases, and prefix detection.

### 4. Venues & Adjudicators ([lib/features/venues/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/venues), [lib/features/adjudicators/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/adjudicators))
* **Venues**: Assigned priority weighting so top brackets get allocated to premier rooms.
* **Adjudicators**: Test scores (1.0–5.0), chair eligibility, and 3-way conflict tracking (teams, institutions, other adjudicators).
* **Private URL Token**: Generates unique `privateUrlToken` allowing judges to access their personal portal without logging in.

### 5. Draw Generation & Allocation ([lib/features/draw/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/draw))
* **Power Matching (`DrawGenerator`)**: Brackets teams by accumulated points from prior confirmed prelim ballots. Pulls up teams when brackets don't divide evenly.
* **BP Position Optimization**: Minimizes repeat positions (OG, OO, CG, CO) across round history.
* **Conflict Swapping**: Swaps teams within brackets to avoid same-institution clashes and rematches.
* **Adjudicator Allocation (`allocator.dart`)**: Allocates panels and chairs to matches based on judge test scores and room bracket importance while respecting conflicts.

### 6. Ballots & Audit ([lib/features/ballots/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/ballots))
* **Overview (`BallotsIndexPage`)**:
  * **"By Round" Tab**: Collapsible rounds listing every room, assigned teams, venue, and ballot status icon (✅ Confirmed, ⚠️ Pending, ❌ Missing).
  * **"Audit" Tab**: Round metrics (confirmed, pending, discarded, missing counts) with full ballot submission trails (submitter UID, timestamp, speaks) and direct **Confirm / Discard** toggle actions.
* **Form (`BallotFormPage`)**: Enforces score ranges (BP 60–100; AP substantive 60–85, reply 30–40), ranking validations, and teammate coverage tracking (`discardedFromRanking`).

### 7. Standings & Tiebreaks ([lib/features/standings/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/standings))
* **Team Standings**:
  * **BP**: Total Points → Total Speaks → 1st Place Counts → 2nd Place Counts → Speaks Standard Deviation.
  * **AP**: Total Wins → Total Speaks → Speaks Standard Deviation.
* **Speaker Standings**: Sums substantive and reply speaker scores while honoring speech-level discards.

### 8. Break Stage & Knockouts ([lib/features/break_stage/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/break_stage))
* **Break Calculation (`BreakCalculator`)**: Computes top-N break qualifiers from preliminary standings per category (Open, ESL, Novice) and flags cut-line ties.
* **Bracket Generation (`BracketGenerator`)**:
  * **BP**: 4-team band fold balancing seed sums across rooms (e.g. Room 1: seeds 1, 16, 17, 32).
  * **AP**: 1 vs N tennis bracket pairing.
* **Knockout Progression**: Generates all elimination rounds in advance and advances winners into subsequent rounds.

### 9. Public Tab Site & Snapshot Publishing ([lib/features/public/](file:///Users/shahedkollol/Downloads/debatetabsoftware/lib/features/public))
* **Gated Views**:
  * **Draws**: Controlled by `round.drawReleased`.
  * **Motions**: Controlled by `round.motionReleased`.
  * **Standings**: Controlled by explicit admin snapshot publishing to `publicReleases/standings`.
  * **Break**: Controlled by `category.roundsGenerated`.

---

## 4. Firestore Database Architecture

```
users/{uid}                                     isSuperAdmin, tournamentRoles
tournaments/{id}                                name, slug, format, creatorUid
  rounds/{roundId}                              stage, roundNo, release flags, silent
    availability/current                        unavailable team/adj/venue ids
    debates/{debateId}                          teams[] (teamId+side), venueId, panel[]
      ballots/{ballotId}                        teamScores[], speakerScores[], confirmed, discarded
  breakCategories/{categoryId}                  breakSize, eligibleTeamIds, entries[]
  publicReleases/standings                      denormalized published snapshot
teams/{teamId}                                  tournamentRef, reference, type, speakers[]
adjudicators/{adjudicatorId}                    tournamentRef, name, testScore, privateUrlToken
  feedback/{feedbackId}                         source, score, comments, submitter*
institutions/{institutionId}                    name, code (shared globally)
venues/{venueId}                                tournamentRef, name, priority
motions/{motionId}                              tournamentRef, roundId?, text, infoSlide?
```

---

## 5. Summary of Architecture Principles

1. **Domain Isolation**: `domain/` contains zero imports from Flutter, Riverpod, or Cloud Firestore. All timestamp fields duck-type `DateTime` / `Timestamp` to ensure testability in pure Dart VM.
2. **Deterministic & Safe Operations**: Standings and bracket generation algorithms are deterministic and idempotent.
3. **Layered Security**: App-level UX visibility checks (`canManage`) are backed by strict Firestore Security Rules requiring authenticated / registered accounts for sensitive mutations and ballot reads.
