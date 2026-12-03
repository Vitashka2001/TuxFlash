import XCTest
@testable import TuxFlash

final class VolumeLabelTests: XCTestCase {
    func testFat32SanitizeUppercasesAndTruncates() {
        XCTAssertEqual(VolumeLabel.sanitize("ubuntu", for: .fat32), "UBUNTU")
        XCTAssertEqual(VolumeLabel.sanitize("my long label here", for: .fat32), "MY LONG LAB")
    }

    func testFat32SanitizeDropsForbiddenAndNonASCII() {
        XCTAssertEqual(VolumeLabel.sanitize("a.b*c/d", for: .fat32), "ABCD")
        XCTAssertEqual(VolumeLabel.sanitize("флешка1", for: .fat32), "1")
        XCTAssertEqual(VolumeLabel.sanitize("tab\there", for: .fat32), "TABHERE")
    }

    func testFat32Validate() {
        XCTAssertNil(VolumeLabel.validate("USB", for: .fat32))
        XCTAssertNil(VolumeLabel.validate("BOOT_2024", for: .fat32))
        XCTAssertEqual(VolumeLabel.validate("", for: .fat32), .empty)
        XCTAssertEqual(VolumeLabel.validate("usb", for: .fat32), .invalidCharacter("u"))
        XCTAssertEqual(VolumeLabel.validate("A:B", for: .fat32), .invalidCharacter(":"))
        XCTAssertEqual(VolumeLabel.validate("TWELVECHARSX", for: .fat32), .tooLong(max: 11))
        XCTAssertEqual(VolumeLabel.validate(" USB", for: .fat32), .leadingSpace)
    }

    func testExfatKeepsCaseAndUnicode() {
        XCTAssertEqual(VolumeLabel.sanitize("Флешка", for: .exfat), "Флешка")
        XCTAssertNil(VolumeLabel.validate("Флешка", for: .exfat))
        XCTAssertEqual(VolumeLabel.sanitize("0123456789abcdefXYZ", for: .exfat), "0123456789abcde")
    }

    func testExfatForbidsReservedCharacters() {
        XCTAssertEqual(VolumeLabel.sanitize("a<b>c|d", for: .exfat), "abcd")
        XCTAssertEqual(VolumeLabel.validate("a?b", for: .exfat), .invalidCharacter("?"))
        XCTAssertEqual(VolumeLabel.validate("0123456789abcdef", for: .exfat), .tooLong(max: 15))
    }

    func testSanitizedLabelsAlwaysValidate() {
        let inputs = ["usb", "Ubuntu 24.04 LTS", "a\"b", "  lead", "", "日本語ラベル", "x".padding(toLength: 40, withPad: "y", startingAt: 0)]
        for fs in FileSystem.allCases {
            for input in inputs {
                let label = VolumeLabel.sanitize(input, for: fs)
                guard !label.isEmpty, !label.hasPrefix(" ") else { continue }
                XCTAssertNil(VolumeLabel.validate(label, for: fs), "\(fs) \(input) → \(label)")
            }
        }
    }
}
