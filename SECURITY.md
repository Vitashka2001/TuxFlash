# Security policy

TuxFlash writes directly to disks, so bugs that could make it touch the wrong disk, or let another
process misuse the raw-disk access it is granted, are treated as security issues.

## Reporting a vulnerability

Please **do not open a public issue**. Use GitHub's private reporting instead:
**Security → Report a vulnerability** on this repository
([direct link](https://github.com/Vitashka2001/TuxFlash/security/advisories/new)).

Include the macOS version, the TuxFlash version (TuxFlash → About TuxFlash), what you did and what
happened; the log (Log drawer → **Everything** → copy) helps a lot. You will get an answer within a
few days, and a fix is released as soon as it is ready.

## Supported versions

Only the latest release receives fixes.

## What TuxFlash does and does not do

- It makes **no network connections** and collects no data.
- Raw disk access goes through macOS's own `authopen` password prompt; TuxFlash never sees the
  password and installs no privileged helper. Only if `diskutil eraseDisk` refuses to run without
  administrator rights is that single command run through macOS's standard administrator prompt.
- After the password prompt the opened disk is checked against the one the user confirmed (IORegistry
  ID and size), so a disk that took the same BSD name meanwhile is never written.
- Only external disks are offered; disks backing the running system are excluded by IOKit lookup,
  not by name.
