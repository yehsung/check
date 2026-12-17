import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 0.4.9 U02: 미니게임 상금·정족수는 코어 `MiniGamePrizePolicy` 한 벌이다
//
// 예전에는 맥 미니게임 창 · 폰 게임 탭 · 폰 순위 탭 세 파일에 `[20, 10, 5]` 와 `5` 가 따로 적혀 있었다(값은 맞았다 — 리뷰 U02).
// 숫자를 한 벌로 모으면서 **화면 글자는 한 글자도 바뀌면 안 된다.** 맥 글자의 바이트 못은 판마다 그 글자를 고치는 쪽이 함께 고치는
// 기존 못(`V0351RubyEconomyMigrationTests.prizePairsAgreeEverywhere` — 0.4.7 상금 줄 · 1등 칩, 0.4.8 셋째 판은 상금 줄 · 말풍선)이 맡는다 —
// 0.4.8 이 맥 상금 글자를 일부러 바꿨으므로 여기서 0.4.7 글자를 또 박으면 0.4.9 로 합칠 때 빨개진다. 여기는 판과 무관한 것만 잰다:
// 맥 상수가 정본을 읽는가, 그리고 숫자를 다시 적은 자리가 없는가. 폰 글자는 CheckMobileKitTests `V1027MiniGamePrizePolicyTextTests` 가 박는다.

@Suite("0.4.9 U02 — 상금 정본 한 벌")
struct V0409MiniGamePrizePolicyTests {

    @Test("맥 미니게임 창의 상금·정족수 상수는 코어 정본(20·10·5 · 5)을 읽는다")
    func macConstantsReadThePolicy() {
        #expect(MiniGamePrizePolicy.amounts == [20, 10, 5])
        #expect(MiniGamePrizePolicy.quorum == 5)
        #expect(CheckMiniGameWindowView.rubyPrizes == MiniGamePrizePolicy.amounts)
        #expect(CheckMiniGameWindowView.prizeQuorum == MiniGamePrizePolicy.quorum)
    }

    @Test("앱 소스 어디에도 상금 숫자를 다시 적은 `rubyPrizes = [` · `prizeQuorum = 5` 가 없다 — 정본 한 곳만 숫자를 가진다")
    func noOtherSourceRewritesTheNumbers() throws {
        let sources = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var scanned = 0
        var offenders: [String] = []
        var policyDefinitions = 0
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            scanned += 1
            let code = try String(contentsOf: file, encoding: .utf8)
            for line in code.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("//") else { continue }
                if trimmed.contains("rubyPrizes = [") || trimmed.contains("prizeQuorum = 5") {
                    offenders.append("\(file.lastPathComponent): \(trimmed)")
                }
                if trimmed == "package static let amounts = [20, 10, 5]" { policyDefinitions += 1 }
            }
        }
        #expect(scanned > 100, "Swift 소스를 \(scanned)개밖에 못 읽었다 — 이 검사가 헛돈다")
        #expect(offenders.isEmpty, "상금 숫자를 정본 밖에 다시 적었다: \(offenders)")
        #expect(policyDefinitions == 1, "정본(`MiniGamePrizePolicy.amounts`) 정의가 \(policyDefinitions)개다")
    }
}
