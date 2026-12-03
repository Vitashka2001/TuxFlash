# TuxFlash

Нативна macOS-програма для запису завантажувальних Linux-флешок з образів `.iso` / `.img`
(побайтово, режим DD) та форматування флешок (FAT32 / exFAT, MBR / GPT).

Повне ТЗ — у [SPEC.md](SPEC.md).

## Вимоги

- macOS 13 Ventura або новіша
- Xcode 15+ (Swift 5.9+) для збірки `.app`

## Збірка

Xcode-проєкт генерується з `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)) і вже лежить у репозиторії:

```sh
xcodebuild -scheme TuxFlash -configuration Release build
xcodebuild -scheme TuxFlash test
```

Після зміни структури файлів перегенеруйте проєкт: `xcodegen generate`.

Без Xcode (лише Command Line Tools) можна зібрати повноцінний підписаний `.app`
(універсальний, з іконкою, Hardened Runtime, ad-hoc підпис):

```sh
./scripts/build-app.sh     # → build/TuxFlash.app
```

Для швидкої перевірки коду: `swift build && .build/debug/TuxFlash` (без `.app` не працюють системні сповіщення).

> Command Line Tools не мають XCTest і плагінів макросів, тому тести запускаються лише з Xcode,
> а у SwiftUI-коді замість макросу `@State` використовується `State(initialValue:)`.

Іконка генерується скриптом `swift scripts/make-icon.swift`.

Налагодження інтерфейсу (лише Debug-збірка, напр. `.build/debug/TuxFlash`):
`TUXFLASH_DEBUG_APPEARANCE=light|dark`, `TUXFLASH_DEBUG_MODE=format`,
`TUXFLASH_DEBUG_FORCE_HOVER=1` (усі ефекти наведення одразу), `TUXFLASH_DEBUG_OPEN_LOG=1`.

Ручний тест-план із реальною флешкою — у [TESTING.md](TESTING.md).

## Статус

| Етап | Що входить | Стан |
|---|---|---|
| 1 | Каркас, вікно, живий список флешок | ✅ |
| 2 | Форматування, «Відновити флешку» | ✅ |
| 3 | Запис образу | ✅ |
| 4 | Верифікація, SHA-256 | ✅ |
| 5 | Полірування: сповіщення, drag & drop, іконка, помилки | ✅ |
