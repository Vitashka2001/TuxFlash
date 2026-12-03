import AppKit

/// Modal confirmations. Kept out of views so the business flow stays in `AppState`.
@MainActor
enum Dialogs {
    /// «УВАГА: всі дані на SanDisk Ultra (disk4, 29,8 ГБ) буде знищено. Продовжити?»
    static func confirmErase(_ disk: DiskInfo, details: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "УВАГА: всі дані на \(disk.productName) (\(disk.bsdName), \(ByteFormat.size(disk.sizeBytes))) буде знищено. Продовжити?"
        alert.informativeText = details
        alert.addButton(withTitle: "Скасувати")
        alert.addButton(withTitle: "Продовжити")
        // "Скасувати" is first, so Return does not destroy data by accident.
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// The pasted SHA-256 differs from the image's: writing is allowed, but only on purpose (п.5.2).
    static func confirmChecksumMismatch() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "SHA-256 образу не збігається з указаним"
        alert.informativeText = "Образ може бути пошкодженим або підробленим. Все одно записати його?"
        alert.addButton(withTitle: "Скасувати")
        alert.addButton(withTitle: "Записати")
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// Asked when the user closes the app while an operation runs.
    static func confirmQuitDuringOperation() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Операція ще виконується"
        alert.informativeText = "Якщо закрити програму зараз, флешка залишиться в непередбачуваному стані."
        alert.addButton(withTitle: "Не закривати")
        alert.addButton(withTitle: "Перервати й закрити")
        return alert.runModal() == .alertSecondButtonReturn
    }
}
