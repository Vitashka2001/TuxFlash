import Foundation

/// Errors of disk operations. `userMessage` is what the status line shows;
/// technical details go to the log.
enum OperationError: Error, Equatable {
    enum IODirection: Equatable { case read, write }

    /// The user dismissed the system authorization prompt.
    case authorizationCancelled
    case authorizationFailed(String)
    /// The user pressed «Скасувати».
    case cancelled
    /// A different device now sits behind the selected BSD name.
    case diskChanged
    case diskRemoved
    case writeProtected
    case unmountFailed(String)
    case io(IODirection, offset: Int64, errno: Int32)
    case imageRead(String)
    /// Read-back SHA-256 differs from the image's.
    case verificationFailed
    case commandFailed(String)

    /// Silent errors return the UI to its idle state without an error message.
    var isSilent: Bool { self == .authorizationCancelled }

    var userMessage: String {
        switch self {
        case .authorizationCancelled:
            return L("Авторизацію скасовано")
        case .authorizationFailed(let details):
            return L("Не вдалося отримати доступ до диска: %@", details)
        case .cancelled:
            return L("Скасовано — флешка в непередбачуваному стані, відформатуйте її")
        case .diskChanged:
            return L("Пристрій змінився після вибору — оберіть його знову")
        case .diskRemoved:
            return L("Флешку від'єднано під час операції")
        case .writeProtected:
            return L("Флешка захищена від запису")
        case .unmountFailed(let details):
            return L("Не вдалося відмонтувати флешку (її використовує інша програма?): %@", details)
        case .io(let direction, let offset, let code):
            let verb = direction == .write ? L("запису") : L("читання")
            return L("Помилка %@ на зміщенні %@ (%@ Б): %@", verb, ByteFormat.size(offset), offset, String(cString: strerror(code)))
        case .verificationFailed:
            return L("Перевірка не пройдена: флешка, ймовірно, несправна або підробна (фейковий об'єм)")
        case .imageRead(let details):
            return L("Не вдалося прочитати образ: %@", details)
        case .commandFailed(let details):
            return L("Помилка: %@", details)
        }
    }
}
