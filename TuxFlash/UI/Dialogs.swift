import AppKit

/// Modal confirmations. Kept out of views so the business flow stays in `AppState`.
@MainActor
enum Dialogs {
    /// «УВАГА: всі дані на SanDisk Ultra (disk4, 29,8 ГБ) буде знищено. Продовжити?»
    static func confirmErase(_ disk: DiskInfo, details: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = L("УВАГА: всі дані на %@ (%@, %@) буде знищено. Продовжити?",
                              disk.productName, disk.bsdName, ByteFormat.size(disk.sizeBytes))
        alert.informativeText = details
        alert.addButton(withTitle: L("Скасувати"))
        alert.addButton(withTitle: L("Продовжити"))
        // "Скасувати" is first, so Return does not destroy data by accident.
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// The pasted SHA-256 differs from the image's: writing is allowed, but only on purpose (п.5.2).
    static func confirmChecksumMismatch() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("SHA-256 образу не збігається з указаним")
        alert.informativeText = L("Образ може бути пошкодженим або підробленим. Все одно записати його?")
        alert.addButton(withTitle: L("Скасувати"))
        alert.addButton(withTitle: L("Записати"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// Asked when the user closes the app while an operation runs.
    static func confirmQuitDuringOperation() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Операція ще виконується")
        alert.informativeText = L("Якщо закрити програму зараз, флешка залишиться в непередбачуваному стані.")
        alert.addButton(withTitle: L("Не закривати"))
        alert.addButton(withTitle: L("Перервати й закрити"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// The interface language changes after a relaunch; offer it right away.
    static func confirmRelaunchForLanguage() -> Bool {
        let alert = NSAlert()
        alert.messageText = L("Мову буде змінено після перезапуску")
        alert.informativeText = L("Перезапустити TuxFlash зараз?")
        alert.addButton(withTitle: L("Перезапустити"))
        alert.addButton(withTitle: L("Пізніше"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}
