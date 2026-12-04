# Changelog

All notable changes to TuxFlash. Versions follow [Semantic Versioning](https://semver.org).

## [0.1.0] — 2026-12-04

First public release.

### Added
- Write `.iso` / `.img` images byte by byte to USB sticks and SD cards, with SHA-256 calculated while
  writing, comparison with a pasted checksum (also a whole `SHA256SUMS` line) and optional read-back verification.
- Image inspection: hybrid ISO / plain ISO / raw image detection, volume label, Windows installer images refused.
- Format as FAT32 or exFAT with MBR or GPT and a volume label; quick or full (zero-fill) format.
- Usage bar under the device list: used / free space of mounted volumes, partitions macOS does not mount,
  unallocated space; updates live as the stick is mounted, unmounted or filled.
- **Restore stick**: one click back to FAT32 / MBR / “USB” after a Linux image.
- Safety: only external disks listed, system disks detected through IOKit, disks over 256 GB hidden by default,
  confirmation with device name and size, re-check of the device right before writing and again after the
  password prompt (IORegistry ID and size, so a disk that took the same name is never written), the image
  opened and size-checked before the stick is touched, an image lying on the target stick refused,
  automatic mounting blocked while writing, the Mac kept awake.
- The stick's own write cache is flushed before verifying and before “can be unplugged” is shown;
  4K-sector devices are written in whole 4096-byte blocks.
- Raw disk access through the system `authopen` prompt — no helper tool, no `sudo`.
- Log drawer with filters, copy and save; built-in guide (Linux and Windows images, formatting, troubleshooting).
- English and Ukrainian interface following the system language (English unless macOS is in Ukrainian),
  switchable in the app menu and in Advanced options.
- Status messages that clear themselves; “can be unplugged” disappears when the stick is actually pulled out.
- After writing, the stick is left unmounted but stays in the list (ready to format or rewrite right away),
  and the image field is cleared for the next job.
- Drag & drop, system notifications, light and dark appearance, universal binary (Apple silicon + Intel).

[0.1.0]: https://github.com/Vitashka2001/TuxFlash/releases/tag/v0.1.0
