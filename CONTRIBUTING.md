# Contributing to Custodian

Thanks for helping. Custodian is free software (GPL-3.0-or-later) with one
maintainer, so the most useful things you can send are clear reports and
small, focused pull requests. These are the working conventions: how to
build and test, how changes are shaped, and the rules that keep users'
libraries safe.

**Reports.** [Open a bug report](https://github.com/szeremeta1/Custodian/issues/new?template=bug_report.md)
(for a deadline problem, give the law, the submission date, the date shown
and the date you expected) or a
[feature request](https://github.com/szeremeta1/Custodian/issues/new?template=feature_request.md).
Report security problems privately, as [SECURITY.md](SECURITY.md) says.

## Ground rules

- **No real records in the repository.** Never commit real requests,
  correspondence, agency replies, requester details, or
  screenshots of a real library. Test fixtures and sample data are
  invented: agencies like "Township of Example", addresses on the reserved
  `.example` domain, phone numbers in the 555-01xx range.
- **No new dependencies, network calls, analytics or telemetry.** Custodian
  is built on Apple frameworks. The one dependency is Sparkle, for
  software updates only (see [Docs/RELEASING.md](Docs/RELEASING.md)). The
  only network uses are Sparkle's update check and the opt-in, read-only
  Refresh from FOIA.gov in Settings → Agencies.
- **Behavior goes through services.** Views never write lifecycle state or
  compute deadlines (see [ARCHITECTURE.md](ARCHITECTURE.md)).

## Requirements

- macOS 15 or later to run; the deployment target is 15.0.
- Xcode 27 to build (Swift 6 language mode, default MainActor isolation,
  approachable concurrency, member import visibility).

## Build and test

**In Xcode.** Open `Custodian.xcodeproj`, choose the `Custodian` scheme and
"My Mac", then Run (⌘R) or Test (⌘U). Signing uses the project's team (no
provisioning profile: the app has no iCloud or push capability, and the
App Group is team-prefixed); without access to that
team, use the command line below or change the team locally (don't commit
it). Development builds never update themselves.

**From the command line, without a development team** (ad-hoc signing, no
entitlements):

```sh
xcodebuild -project Custodian.xcodeproj -scheme Custodian \
  -destination 'platform=macOS' -derivedDataPath build/dd \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= \
  test
```

`build/` is ignored by git. The suite uses Swift Testing and runs against
in-memory stores: under XCTest the app is only a host and opens an empty
in-memory library (`AppEnvironment.testHost()`), so a test run can never
open or migrate a real store. The build is still sandboxed, so test runs
write scratch preferences into the app's container.

The suite must stay green on every commit that lands on `main`.

**Continuous integration.** `.github/workflows/tests.yml` runs the same
command on a GitHub-hosted `xcode-27` runner (Apple Silicon, macOS 27). It
is manual until it has had a green run on a hosted runner (Actions → Tests
→ Run workflow); then it can be switched on for pull requests by adding a
`pull_request` trigger. The App Group port test skips under ad-hoc
signing, because an unsigned build can't publish the port.

Some tests are opt-in: the 5,000-file import scale test runs with
`TEST_RUNNER_CUSTODIAN_PERF=1` in the environment.

**Count the tests** with `grep -r "@Test" CustodianTests | wc -l`.

## The demo library

DEBUG builds accept `-demoData`, which runs the whole app on an in-memory
library of invented agencies, requests, correspondence and generated
documents (`Custodian/Core/Persistence/DemoLibrary.swift`). Nothing real is
read and nothing is saved. Use it for UI work, bug reproduction and
screenshots:

```sh
open -n build/dd/Build/Products/Debug/Custodian.app --args -demoData -demoScreen dashboard
```

The other demo arguments pick the appearance, screen, request, filter,
search, inspector, window size and a quit timer, start from an empty
library or the sample data, open the Setup Assistant at a step, run the
Import sheet to a stage over invented files, fill Assistant Activity, let
assistants in (`-demoAssistants read-write`), and keep windows behind
other apps (`-demoBackground`). They are all listed at the top of that
file. When the app is launched from a script
while another app is in front, the main window may only appear after a
second `open -a` of the same app (a reopen event).

**Screenshots** in `Docs/Screenshots/` are regenerated with
`Scripts/capture-screenshots.sh`, which builds, launches the demo library
once per shot, and captures each window by number (`screencapture -l`). It
needs a logged-in session and Screen Recording permission for the terminal.
Never replace them with captures of a real library.

## Branches, commits and pull requests

- Branch from `main`: `feat/…`, `fix/…`, `docs/…`, `refactor/…`, `perf/…`.
- Commit messages follow the existing history: `type(scope): summary`,
  lower case, saying what changes for the user, e.g.
  `fix(import): a completion date never leaves a request open and resolved`.
  Types in use: `feat`, `fix`, `perf`, `refactor`, `docs`. Scopes are areas
  of the app (`requests`, `dashboard`, `import`, `law-engine`, `backup`,
  `assistants`, …).
- Keep commits small and self-contained; each one builds and passes tests.
- Open a pull request to `main` using the template. The maintainer reviews
  and merges.

## Code conventions

From [ARCHITECTURE.md](ARCHITECTURE.md#conventions), plus what the history
has settled on:

- One primary type per file; files are grouped by feature, not by kind.
- Services take a `ModelContext` as a parameter; only views own contexts.
- Every user-visible mutation goes through a service that logs a timeline
  event and saves. `RequestWorkflowService` is the only writer of lifecycle
  transitions.
- `BusinessDayCalculator` is the only place that counts days; deadline
  precedence (a manual override, then the later of the extension or
  statutory date and the agency's own date) lives in
  `RecordsRequest.effectiveDueDate`. The day of receipt is day zero, and
  a response is due by the end of its due date: nothing is overdue, or
  chased, on the due date itself.
- Engines and parsers are `nonisolated` value types with no SwiftData or
  SwiftUI imports, so they can be tested without an event loop.
- Concurrency is opt-in through actors (`AttachmentStore`,
  `VisionOCRProvider`, `BackupService`); data crosses actors only as
  `Sendable` values.
- With member import visibility on, a file sees only what it imports. On
  the macOS 27 SDK, comparing two SwiftData models with `==` in a file that
  imports SwiftData but not SwiftUI fails to compile; compare
  `persistentModelID` instead.
- Text that users see is plain and specific. Destructive actions confirm
  first and say what will be removed.

## Data model changes

The schema is versioned (`Custodian/Core/Models/CustodianSchema*.swift`).
To change it:

1. Freeze the current live schema as a snapshot (nested model classes that
   exist only for the migration plan), as `CustodianSchemaV1`–`V10` are.
2. Add the next `CustodianSchemaV…` listing the live classes and point
   `CurrentSchema` at it.
3. Add a migration stage to `CustodianMigrationPlan` (lightweight when
   possible).
4. Add an on-disk test to `MigrationTests` that writes data under the old
   schema and reopens it under the plan.

Rules the schema has always kept, which keep lightweight migrations
simple: every attribute has a default, to-one relationships are optional,
to-many relationships are optional arrays, and there are no unique
constraints (enforce uniqueness in code,
as `TagService` does).

Raw values persisted by SwiftData (status keys, law ids, enum raw values,
venue, tier and exemption ids) are **append-only**: never rename or reuse
one. Repairs to existing libraries go in `SeedService.runDataFixups` behind
a new flag, idempotently.

## Jurisdictions

New public-records laws are providers, not rewrites. Follow
[Docs/JURISDICTIONS.md](Docs/JURISDICTIONS.md), and cite sources for every
rule the way [Docs/FOIA.md](Docs/FOIA.md) does.

## Documentation

Update the docs in the same pull request as the change:

- `CHANGELOG.md` — an entry under **Unreleased**.
- `README.md` — features, requirements, or project layout, if affected.
- `ARCHITECTURE.md` — new services, seams, schema versions, or rules.
- `Docs/USER-GUIDE.md` — anything a user sees, including keyboard
  shortcuts (they come from `Custodian/App/AppCommands.swift` and
  `SidebarDestinations.swift`).
- A new button, menu item, toggle or workflow step needs an entry in
  `AssistantParity.swift` (the tools that do the same, or why it's the
  user's alone); then regenerate `Docs/MCP-PARITY.md` with
  `python3 Scripts/mcp-parity-doc.py`. `AssistantParityTests` fails
  otherwise.
- `Docs/JURISDICTIONS.md` and `Docs/Jurisdictions/<ST>.md` for a law
  change.
- Screenshots, if a pictured screen changed visibly.

## Versioning and releases

The version lives in the project file: `MARKETING_VERSION` and
`CURRENT_PROJECT_VERSION` (the build number), set identically on every
target for Debug and Release. The build number only ever goes up: Sparkle
compares it. Releases are cut by the maintainer from `main`;
[Docs/RELEASING.md](Docs/RELEASING.md) is the whole process.

## License

By contributing you agree that your contribution is licensed under the GNU
General Public License, version 3 or later, like the rest of Custodian.

## Security

See [SECURITY.md](SECURITY.md) for how to report a problem and what the app
does and doesn't protect.
