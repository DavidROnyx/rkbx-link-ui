# Contributing

Thank you for your interest in RKBX Link UI.

## Project expectations

This is a personal, AI-assisted project. Its maintainer is not a professional
software developer and does not operate a formal open-source review team.
Maintenance time is limited, and there is no commitment to review or merge
external code.

Bug reports and carefully scoped suggestions are welcome. Unsolicited pull
requests are not expected and may be closed without review, even when the code
is well intentioned.

## Before writing code

1. Search the existing issues.
2. Open an issue describing the problem, expected behavior, and proposed
   change.
3. Wait for explicit agreement before preparing a pull request.

An agreement to discuss an idea is not a promise that a pull request will be
merged.

## Useful bug reports

Include:

- macOS and hardware version;
- exact Rekordbox version;
- RKBX Link UI commit or release;
- the smallest reproducible sequence;
- relevant logs with license keys and personal network data removed;
- screenshots when the problem concerns the native interface.

Do not post secrets, license keys, private track metadata, or other personal
information.

## Offset discovery changes

Offset-discovery work must follow the documented upstream methodology in
`AGENTS.md` and `docs/calibration-wizard.md`. Speculative layouts or shortcuts
based only on offsets from another Rekordbox version will not be accepted.

## Pull requests requested by the maintainer

When a pull request has been agreed in advance:

- keep it focused on the agreed issue;
- preserve upstream attribution and GPLv3 licensing;
- explain user-visible changes;
- include proportionate tests or manual verification steps;
- avoid committing credentials, generated builds, calibration state, or local
  configuration containing private addresses.

By contributing, you agree that your contribution is licensed under GPLv3.
