import XCTest
@testable import Verbly

final class HotkeyAssignmentTests: XCTestCase {
    private let keys = HotkeyAssignment(dictate: .rightOption, edit: .rightCommand, translate: .rightControl)
    private let all = Set(HotkeyRole.allCases)

    func testAKeyInUseCannotBePicked() {
        XCTAssertEqual(keys.action(using: .rightCommand, besides: .dictate, active: all), .edit)
        XCTAssertNil(keys.picking(.rightCommand, for: .dictate, active: all))
        XCTAssertNil(keys.picking(.rightOption, for: .edit, active: all))
        XCTAssertNil(keys.picking(.rightOption, for: .translate, active: all))
    }

    func testAFreeKeyAndItsOwnKeyCanBePicked() {
        XCTAssertNil(keys.action(using: .fn, besides: .edit, active: all))
        XCTAssertEqual(keys.picking(.fn, for: .edit, active: all),
                       HotkeyAssignment(dictate: .rightOption, edit: .fn, translate: .rightControl))
        XCTAssertEqual(keys.picking(.rightOption, for: .dictate, active: all), keys)
    }

    /// Translate is off by default, so its Right Control is free for dictation. Translate
    /// gets dictation's old key, and turning it on later causes no conflict.
    func testTheKeyOfAnActionThatIsOffIsFree() {
        XCTAssertEqual(keys.picking(.rightControl, for: .dictate, active: [.dictate, .edit]),
                       HotkeyAssignment(dictate: .rightControl, edit: .rightCommand, translate: .rightOption))
    }

    /// Whatever is picked, in any order and with anything turned off, the keys stay different.
    func testKeysNeverRepeat() {
        let actives: [Set<HotkeyRole>] = [[.dictate], [.dictate, .edit], [.dictate, .translate], all]
        var seen = [keys]
        var next = 0
        while next < seen.count {
            for role in HotkeyRole.allCases {
                for key in PushToTalkKey.all {
                    for active in actives {
                        guard let new = seen[next].picking(key, for: role, active: active) else { continue }
                        XCTAssertEqual(Set(HotkeyRole.allCases.map { new[$0].id }).count, 3)
                        if !seen.contains(new) { seen.append(new) }
                    }
                }
            }
            next += 1
        }
        XCTAssertEqual(seen.count, 24) // every way to give 3 actions 3 of the 4 keys
    }
}
