# Contributing

Thanks for helping with TuxFlash!

- **Bugs:** open an issue with the macOS version, the TuxFlash version, the stick (brand, size) and
  the log (Log drawer → **Everything** → copy).
- **Ideas:** open an issue first for anything bigger than a small fix, so we can agree on the approach.
- **Pull requests:** keep them focused. Before sending one:
  ```sh
  swift build
  swift test                       # needs Xcode; CI runs it too
  python3 scripts/check-strings.py # every UI string has an English translation
  ```
  and go through the relevant parts of the [manual test plan](docs/TESTING.md) with a real stick
  for anything that touches disks.

How the project is built, localized and released: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

By contributing you agree that your work is released under the [MIT license](LICENSE).
