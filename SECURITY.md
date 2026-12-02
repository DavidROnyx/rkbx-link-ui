# Security policy

## Supported versions

Security fixes are normally made only on the latest public revision. There is
no guaranteed response or support period.

## Reporting a vulnerability

Do not publish exploitable details, credentials, private network information,
or license keys in a public issue.

Use GitHub's private vulnerability reporting feature for this repository when
it is available. If private reporting is unavailable, open a public issue that
contains only a short request for a private contact channel and no sensitive
technical detail.

The project is maintained on a best-effort basis. Receipt, response time, and a
fix cannot be guaranteed.

## Important security characteristics

- The application reads another local process after the user deliberately
  re-signs Rekordbox with `get-task-allow`.
- Re-signing removes Rekordbox's original notarized signature.
- The scanner is intended to be read-only and must never write to Rekordbox
  memory.
- OSC and Ableton Link may transmit data over the selected local networks.
- Users are responsible for reviewing configured destination addresses.
