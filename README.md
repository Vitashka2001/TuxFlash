<p align="center">
  <img src="TuxFlash/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="TuxFlash icon">
</p>

<h1 align="center">TuxFlash</h1>

<p align="center">
  <a href="https://github.com/Vitashka2001/TuxFlash/releases/latest"><img src="https://img.shields.io/github/v/release/Vitashka2001/TuxFlash?label=release" alt="Latest release"></a>
  <a href="https://github.com/Vitashka2001/TuxFlash/actions/workflows/ci.yml"><img src="https://github.com/Vitashka2001/TuxFlash/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-lightgrey" alt="Universal">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  A small native macOS app that makes bootable Linux USB sticks and formats drives.<br>
  <a href="#installation">Install</a> · <a href="#usage">Usage</a> · <a href="#faq">FAQ</a> · <a href="docs/DEVELOPMENT.md">Development</a> · <a href="README.uk.md">Українською</a>
</p>

<p align="center">
  <img src="docs/images/main-light.png" width="380" alt="TuxFlash main window">
  &nbsp;
  <img src="docs/images/format-dark.png" width="380" alt="Formatting options in dark mode">
</p>

## Features

- **Write Linux images** — `.iso` / `.img` written byte by byte (like `dd`), so hybrid ISOs of Ubuntu, Fedora,
  Debian, Mint, Arch and others boot straight from the stick. Drag an image onto the window or choose it.
- **Verify** — SHA-256 is calculated while writing; paste the sum from the distribution's site (even a whole
  `SHA256SUMS` line) and TuxFlash compares it. Optionally reads the stick back to check every byte.
- **Format** — FAT32 or exFAT, MBR or GPT, with a volume label; quick or full (zero-fill) format.
- **See what is on the stick** — a usage bar under the device list shows used and free space, and the
  partitions macOS cannot open (a Linux image, for example).
- **Restore stick** — one click turns a stick that held a Linux image back into a normal FAT32 drive.
- **Safe by design** — only external disks are listed (never the system disk), disks over 256 GB are hidden by
  default, every erase is confirmed by name and size, and after the password prompt TuxFlash checks that
  the opened disk is still the very stick you confirmed — not another disk that took its name.
- **No helper, no `sudo`** — raw disk access goes through macOS's own `authopen` password prompt;
  TuxFlash never sees your password. (If `diskutil` ever refuses to format without administrator rights,
  macOS's standard administrator prompt is shown for that one command.)
- **Native and small** — Swift/SwiftUI, universal (Apple silicon + Intel), no third-party dependencies,
  English and Ukrainian interface, built-in guide.

Windows installer images are intentionally not supported — see
[why, and what to use instead](#windows-images).

## Installation

Requires **macOS 13 Ventura or later** (Apple silicon or Intel).

### Disk image (recommended)

1. Download `TuxFlash-<version>.dmg` from the [latest release](https://github.com/Vitashka2001/TuxFlash/releases/latest).
2. Open it and drag **TuxFlash** onto **Applications**.
3. First launch — see [Opening the app the first time](#opening-the-app-the-first-time).

### Zip archive

Download `TuxFlash-<version>.zip` from the same release, unzip it and move `TuxFlash.app` to
`/Applications`. Each release also lists the SHA-256 of both files in `SHA256SUMS.txt`:

```sh
shasum -a 256 TuxFlash-*.dmg   # compare with SHA256SUMS.txt
```

### Build from source

No Xcode needed — the Command Line Tools are enough (`xcode-select --install`):

```sh
git clone https://github.com/Vitashka2001/TuxFlash.git
cd TuxFlash
./scripts/build-app.sh                 # → build/TuxFlash.app
cp -R build/TuxFlash.app /Applications/
```

`./scripts/make-dmg.sh` additionally packages it as a `.dmg` and `.zip`.
With Xcode you can also open `TuxFlash.xcodeproj`, or build with
`xcodebuild -scheme TuxFlash -configuration Release build`. Details: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

### Opening the app the first time

Release builds are not notarized by Apple yet, so macOS asks for confirmation once:

- **macOS 15 Sequoia and later:** open TuxFlash, click **Done** in the warning, then go to
  **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to TuxFlash.
- **macOS 13–14:** Control-click TuxFlash in Applications, choose **Open**, then **Open** again.
- Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/TuxFlash.app`

Apps you build yourself open without this step.

## Usage

1. Insert a USB stick. If it is the only one, TuxFlash selects it.
2. Keep **Write image**, drop an `.iso` / `.img` onto the window (or click **Choose…**).
3. Optionally paste the image's SHA-256.
4. Click **Start**, check the device name in the confirmation and enter your Mac password when asked.
5. Wait for **Done** — the stick is unmounted and can be unplugged. It stays in the list, and the image
   field is cleared for the next job.

To format, switch **Action** to **Format**. The **Guide** button (⌘?) explains every control,
booting from the stick (boot menu keys, Secure Boot, Intel Macs), formatting recipes and troubleshooting.

<p align="center">
  <img src="docs/images/guide-light.png" width="520" alt="Built-in guide">
</p>

**Language.** TuxFlash follows the macOS language: Ukrainian on a Ukrainian system, English otherwise.
Pick a language explicitly in **TuxFlash → Language** in the menu bar or in **Advanced options**; the app
relaunches in the new language.

**Log.** The **Log** drawer (⌘L) shows every step, including the exact `diskutil` commands with the
**Everything** filter. It can be copied or saved when reporting a problem.

<p align="center">
  <img src="docs/images/log-dark.png" width="380" alt="Log drawer">
</p>

### Windows images

TuxFlash refuses Windows installer ISOs on purpose: they are not hybrid images (a byte-by-byte copy does not
boot), and their `install.wim` is larger than 4 GB, which does not fit on FAT32 while macOS cannot write NTFS.
Use Microsoft's Media Creation Tool on a Windows PC, or follow the manual steps in the built-in guide
(**Guide → Windows images**).

> **Want Windows installers in TuxFlash?** It is doable — the installer is copied onto a FAT32 stick and
> the oversized `install.wim` is split into parts. If TuxFlash is useful to you and you would like this,
> [open an issue](https://github.com/Vitashka2001/TuxFlash/issues/new?template=feature_request.md&title=Windows+installer+support)
> or add a 👍 to an existing one — with some interest I will gladly build it.

## How it works

- Disks are discovered with DiskArbitration; the disks backing `/` and `/System/Volumes/Data` are found
  through IOKit and can never be selected.
- `/usr/libexec/authopen` opens `/dev/rdiskN` after the system password prompt and passes the file
  descriptor back over a socket (`SCM_RIGHTS`) — the same approach as other well-known imaging tools.
- While writing, automatic mounting of the stick is blocked, the Mac is kept awake, and data is written
  in aligned 4 MiB blocks with the cache disabled, hashed on the fly and optionally read back.
- Formatting uses `diskutil eraseDisk`.

## Privacy

TuxFlash makes **no network connections**: no telemetry, no update checks, no downloads. The log stays
on your Mac until you copy or save it yourself.

## FAQ

**After writing, macOS says the disk “is not readable”.**
That is normal for a Linux stick — macOS does not understand its file systems. Click **Ignore** or
**Eject**. TuxFlash itself keeps the fresh stick unmounted, so the message usually appears only when the
stick is plugged in again later.

**Why does macOS ask for my password?**
Writing to a whole disk needs administrator rights. The prompt comes from macOS (`authopen`); TuxFlash
receives an open disk handle, never the password.

**My stick is not in the list.**
Only external disks are shown. Disks larger than 256 GB (as the list counts them — about 275 GB on the
package) are hidden unless **Advanced options → Show large disks** is on, and the disk with the running
macOS is never shown.

**Can it write `.img.xz`, `.zip` or `.dmg` files?**
Not yet — decompress the image first (double-click in Finder, or `xz -d image.img.xz`).

**Can I make the stick usable for files again?**
Yes: switch **Action** to **Format** and click **Restore stick**, or pick a file system and click
**Start**. The built-in guide (**Guide → Formatting**) has recipes for common cases.

**Is it safe to unplug the stick when it says “Done”?**
Yes. All data is flushed to the stick and nothing of it is mounted. The stick stays in the list so you can
format or rewrite it right away; the message disappears when you unplug it.

## Contributing

Bug reports, ideas and pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).
Security problems: please report them privately, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
