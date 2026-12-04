# Manual test plan

Done by a person with a real USB stick. After each step it is worth looking at the **Log** drawer (⌘L);
if something is wrong, copy the log (filter **Everything**) into the issue.

## Device list
- [ ] Insert a stick → it appears as `Vendor Model (diskN) — NN.N GB`, the log says “Connected”.
- [ ] Select the stick and unplug it → the selection is cleared, **Start** is disabled.
- [ ] The internal disk, mounted `.dmg` images and the system disk are never listed.
- [ ] A disk over 256 GiB is listed only with **Show large disks**.
- [ ] A write-protected SD card → “[read-only]”, **Start** is disabled.
- [ ] The usage bar under the list matches Finder's used / free numbers; copying a file to the stick updates
      it within a few seconds; a stick with a Linux image shows a grey “Not mounted” part; hovering a part names it.
- [ ] ⏏ → “The stick was ejected — it can be unplugged”; the message disappears as soon as the stick is pulled out.

## Writing an image
For each of: Ubuntu Desktop, Debian netinst, Fedora Workstation, Linux Mint, Arch.
- [ ] Type “hybrid ISO (…)”, the volume label is shown.
- [ ] SHA-256 from the distribution's site → **Compute** → “SHA-256 matches”.
- [ ] Write with verification → “Done — the image was written, verified…”, a system notification; the stick stays
      in the list, nothing of it is mounted (no Finder volume, no “not readable” dialog), the image field is
      cleared; the message disappears when the stick is unplugged.
- [ ] Right after writing, **Format** the same stick without re-plugging → works, the new volume mounts in Finder.
- [ ] Boots on a UEFI PC; on legacy BIOS (if available).
- [ ] Drop an `.iso` onto the window → the image is chosen, mode “Write image”.
- [ ] Drop another file (`.txt`, `.img.xz`) → “Only .iso and .img images are supported”.
- [ ] Windows ISO → red “Windows images are not supported”, **Start** is disabled.
- [ ] Wrong SHA-256 → “does not match”; **Start** asks “Write it anyway?”.
- [ ] An image that lies on the selected stick itself → **Start** is disabled, “The image is on this very stick”.
- [ ] Pull the stick while the password prompt is open, plug in another one, enter the password → the log says
      the device changed, nothing is written to the new stick.
- [ ] **Cancel** during “Verifying…” → “The image is written but the check was cancelled”.

## Formatting
- [ ] FAT32 / MBR, label `TEST` → readable on macOS and Windows.
- [ ] exFAT / GPT → readable on macOS and Windows.
- [ ] Without **Quick format** → zero-fill progress with speed and time left.
- [ ] **Restore stick** after a Linux ISO → FAT32, label `USB`, readable in Finder.
- [ ] “Done — formatting finished” disappears by itself after about 10 s.

## Failures and cancelling
- [ ] Cancel the system password prompt → quietly back to the initial state.
- [ ] **Cancel** while writing → “Cancelled — the stick is in an unpredictable state, format it”.
- [ ] Unplug the stick while writing → “The stick was unplugged during the operation”.
- [ ] Close the window / ⌘Q while writing → “An operation is still running” dialog.
- [ ] The Mac does not sleep during a long write (Activity Monitor → “Preventing Sleep”: TuxFlash).
- [ ] An error message stays until a stick is plugged in or out, or the device/action changes.
- [ ] Press ⏏ and immediately Return → nothing starts while the eject is running.

## Interface
- [ ] **Advanced options** and **Log** open and close smoothly: the window grows/shrinks from its top edge,
      nothing spills outside it.
- [ ] Switching **Write image** ↔ **Format** is just as smooth; the device rows do not move sideways.
- [ ] Partition scheme / file system toggles slide smoothly and show the arrow cursor.
- [ ] The first click on a button works while the guide window is in front, and while a text field has focus.
- [ ] The guide (⌘?) opens; its sidebar slides in and out (⌃⌘S); every topic reads well.
- [ ] First launch follows the system: Ukrainian on a Ukrainian macOS, English on any other.
      **TuxFlash → Language → English / Українська** (and the picker in **Advanced options**) offers a relaunch
      and the app comes back in that language; **System default** returns to the system language.
- [ ] Light and dark appearance.
