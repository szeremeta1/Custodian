## What changes

<!-- What a user (or a contributor) will notice. One or two sentences. -->

## Why

<!-- The problem, statute, or issue this addresses. Cite the provision for
     deadline, exemption or appeal rules. -->

## How it was checked

- [ ] Full test suite passes (`xcodebuild … test`, see CONTRIBUTING.md)
- [ ] New or changed logic has tests (engines, services, parsers)
- [ ] Tried in the app; for UI changes, with the `-demoData` library

## Checklist

- [ ] No real requests, correspondence or requester details
      in code, tests, screenshots or this description
- [ ] Schema changes add a new schema version, a migration stage and a
      `MigrationTests` case; persisted raw values are only appended
- [ ] Lifecycle changes go through `RequestWorkflowService`; deadlines only
      through the deadline engine
- [ ] `CHANGELOG.md` has an entry under Unreleased
- [ ] README / ARCHITECTURE / Docs/USER-GUIDE updated if affected
      (including keyboard shortcuts and screenshots)
- [ ] New buttons, menu items or toggles have an `AssistantParity` entry,
      and `Docs/MCP-PARITY.md` is regenerated
