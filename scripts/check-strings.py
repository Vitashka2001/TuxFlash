#!/usr/bin/env python3
"""Checks the English localization against the sources.

Keys are the Ukrainian UI texts. They are collected from `L("…")` calls and from
SwiftUI initializers that take a LocalizedStringKey literal (Text, Button, …).
Fails when:
  * a Cyrillic string literal is used anywhere else (it would not be translated),
  * a SwiftUI key literal contains interpolation (its key would silently differ),
  * a key has no English translation, or the placeholder counts differ.
Unused translations are reported as warnings.

Usage: scripts/check-strings.py [--list]   (--list prints the keys found)
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "TuxFlash"
STRINGS = SOURCES / "Resources" / "en.lproj" / "Localizable.strings"
# Long-form text kept in both languages side by side, not in Localizable.strings.
SKIP_FILES = {"GuideContent.swift"}

CYRILLIC = re.compile(r"[А-Яа-яЇїІіЄєҐґ]")
LITERAL = r'"((?:[^"\\]|\\.)*)"'
SWIFTUI_CALLS = (
    r"(?:\bL|\bText|\bButton|\bToggle|\bLabel|\bPicker|\bTextField|\bSectionHeader|\bFormRow"
    r"|\bCollapsibleSection|\bWindow|\.help|\.navigationTitle)"
)
KEY_CALL = re.compile(SWIFTUI_CALLS + r"\(\s*" + LITERAL)
ANY_LITERAL = re.compile(LITERAL)
PLACEHOLDER = re.compile(r"%(?:\d+\$)?@")


def strip_comment(line: str) -> str:
    """Drops a trailing // comment that is not inside a string literal."""
    in_string = False
    i = 0
    while i < len(line):
        c = line[i]
        if c == "\\" and in_string:
            i += 2
            continue
        if c == '"':
            in_string = not in_string
        elif not in_string and line.startswith("//", i):
            return line[:i]
        i += 1
    return line


def collect():
    keys, problems = {}, []
    for path in sorted(SOURCES.rglob("*.swift")):
        if path.name in SKIP_FILES:
            continue
        for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if "l10n-ignore" in raw or raw.lstrip().startswith(("//", "///", "*")):
                continue
            line = strip_comment(raw)
            where = f"{path.relative_to(ROOT)}:{number}"
            covered = set()
            for match in KEY_CALL.finditer(line):
                key = match.group(1)
                covered.add(match.start(1))
                if "\\(" in key:
                    if CYRILLIC.search(key):
                        problems.append(f"{where}: interpolation inside a localized literal: \"{key}\"")
                    continue
                if CYRILLIC.search(key):
                    keys.setdefault(key, where)
            for match in ANY_LITERAL.finditer(line):
                if match.start(1) not in covered and CYRILLIC.search(match.group(1)):
                    problems.append(f"{where}: not localized: \"{match.group(1)}\"")
    return keys, problems


def load_strings():
    table = {}
    if STRINGS.exists():
        pair = re.compile(r'^\s*' + LITERAL + r'\s*=\s*' + LITERAL + r'\s*;\s*$')
        for line in STRINGS.read_text(encoding="utf-8").splitlines():
            match = pair.match(line)
            if match:
                table[match.group(1)] = match.group(2)
    return table


def main():
    keys, problems = collect()
    if "--list" in sys.argv:
        for key in sorted(keys):
            print(key)
        return 0
    english = load_strings()
    for key, where in sorted(keys.items(), key=lambda kv: kv[1]):
        if key not in english:
            problems.append(f"{where}: no English translation for \"{key}\"")
        elif len(PLACEHOLDER.findall(key)) != len(PLACEHOLDER.findall(english[key])):
            problems.append(f"{where}: placeholder count differs for \"{key}\"")
    unused = sorted(set(english) - set(keys) - {"uk"})
    for key in unused:
        print(f"warning: unused translation \"{key}\"")
    for problem in problems:
        print(f"error: {problem}")
    print(f"{len(keys)} keys, {len(english)} translations, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
