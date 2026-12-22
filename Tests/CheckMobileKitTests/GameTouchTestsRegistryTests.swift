import Foundation
import Testing
@testable import CheckMobileKit

/// 게임 손가락 시험이 출시 묶음(`ios/scripts/run-game-touch-tests.sh`)에 다 올라 있는가 — 입력 연결 검토 12-22 IOS-1
/// ("UI 시험이 커밋됐지만 어떤 스크립트도 안 부른다"). 손가락 시험 클래스를 새로 만들고 묶음에 안 더하면 여기서 빨갛다.
@Suite("게임 손가락 시험 묶음 — UITests 의 손가락 · 한 판 시험 클래스가 출시 묶음 스크립트에 다 있다")
@MainActor
struct GameTouchTestsRegistryTests {
    @Test("UITests 의 *TouchTests · *PlayUITests 클래스 = 스크립트 GAME_TOUCH_TESTS 표")
    func everyGameTouchTestIsRegistered() throws {
        let root = IntegrationContractTests.root
        let uiTests = root.appendingPathComponent("ios/UITests")
        let files = try FileManager.default.contentsOfDirectory(atPath: uiTests.path).filter { $0.hasSuffix(".swift") }
        let classPattern = try NSRegularExpression(pattern: #"final class (\w+(?:TouchTests|PlayUITests))\s*:"#)
        var classes: Set<String> = []
        for file in files {
            let text = try String(contentsOf: uiTests.appendingPathComponent(file), encoding: .utf8)
            for match in classPattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                if let range = Range(match.range(at: 1), in: text) { classes.insert(String(text[range])) }
            }
        }
        #expect(classes.contains("SantaBossPlayUITests") && classes.contains("AingCheckTankDuelTouchTests"), "손가락 시험 클래스를 못 찾았다: \(classes)")
        let script = try String(contentsOf: root.appendingPathComponent("ios/scripts/run-game-touch-tests.sh"), encoding: .utf8)
        let table = try #require(script.range(of: "GAME_TOUCH_TESTS=(\n")).upperBound
        let body = String(script[table..<(script[table...].range(of: ")")?.lowerBound ?? script.endIndex)])
        let registered = Set(body.split(whereSeparator: \.isWhitespace).map(String.init))
        #expect(classes.subtracting(registered).isEmpty, "출시 묶음에 없는 손가락 시험: \(classes.subtracting(registered).sorted())")
        #expect(registered.subtracting(classes).isEmpty, "묶음에 있는데 클래스가 없다: \(registered.subtracting(classes).sorted())")
    }
}
