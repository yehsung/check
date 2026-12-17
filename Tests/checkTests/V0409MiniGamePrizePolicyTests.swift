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

    @Test("앱 소스 어디에도 상금 숫자를 다시 적은 자리가 없다 — 이름이 달라도(20·10·5 배열 · 정족수 숫자 · 화면 글자) 정본 한 곳만 숫자를 가진다")
    func noOtherSourceRewritesTheNumbers() throws {
        let sources = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var scanned = 0
        var offenders: [String] = []
        var policyFiles = 0
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            scanned += 1
            // 정본 파일은 숫자의 유일한 집이다 — 거기서는 정의가 정확히 한 벌인지만 본다.
            let code = V0351IfConfig.strippingComments(try String(contentsOf: file, encoding: .utf8))
            if file.lastPathComponent == "MiniGamePrizePolicy.swift" {
                policyFiles += 1
                #expect(Self.prizeCopies(in: code).count == 2, "정본 정의가 금액 한 줄 · 정족수 한 줄이 아니다: \(Self.prizeCopies(in: code))")
                continue
            }
            offenders += Self.prizeCopies(in: code).map { "\(file.lastPathComponent): \($0)" }
        }
        #expect(scanned > 100, "Swift 소스를 \(scanned)개밖에 못 읽었다 — 이 검사가 헛돈다")
        #expect(policyFiles == 1, "정본 파일(MiniGamePrizePolicy.swift)을 \(policyFiles)개 찾았다")
        #expect(offenders.isEmpty, "상금 숫자를 정본 밖에 다시 적었다 — `MiniGamePrizePolicy` 를 읽어라: \(offenders)")
    }

    @Test("숫자 재기재 검사기: 이름이 바뀐 사본 · 바뀐 값의 옛 이름 · 화면 글자를 잡고, 주석 · 정본 별명 · 레이아웃 상수는 잡지 않는다")
    func prizeCopyScannerCatchesRenamedCopiesWithoutFalsePositives() {
        // 1차 검사는 글자 `rubyPrizes = [` · `prizeQuorum = 5` 만 봐서, 정족수를 6 으로 바꾸고 맥에 `prizeQuorum = 6` 을 다시 적거나
        // 20·10·5 를 다른 이름으로 적으면 초록이었다(리뷰 U02 nit). 검사기는 정본 값에서 무늬를 만든다 — 정본을 바꾸면 따라 바뀐다.
        let caught = [
            "static let prizeQuorum = 6",
            "static let prizeQuorum: Int = 5",
            "    package static let rubyPrizes = [30, 15, 5]",
            "let payouts = [20, 10, 5]",
            "let payouts: [Int] = [ 20,10 , 5 ]",
            "var minigameQuorum = 7",
            #"Text("자정에 1·2·3등 루비 20·10·5")"#,
            #"let caption = "5명부터 지급""#,
        ]
        for line in caught {
            #expect(Self.prizeCopies(in: line).count == 1, "놓쳤다: \(line)")
        }
        let clean = [
            "static let rubyPrizes = MiniGamePrizePolicy.amounts",
            "package static let prizeQuorum = MiniGamePrizePolicy.quorum",
            "static let prizeSpacing: CGFloat = 6",
            "static let prizeHeight: CGFloat = 28",
            "if players >= prizeQuorum { return caption }",
            "if prizeQuorum == 5 { }",
            #"Text("\(rubyPrizes[0])·\(rubyPrizes[1])·\(rubyPrizes[2])")"#,
            #"return "오늘 \(players)명 참여 · \(prizeQuorum)명부터 지급""#,
            "let tiers = [20, 10, 5, 1]",
            "let ladder = [120, 10, 5]",
            "let quorumCaption = caption(players: 15)",
        ]
        for line in clean {
            #expect(Self.prizeCopies(in: line).isEmpty, "잘못 잡았다: \(line) → \(Self.prizeCopies(in: line))")
        }
        // 주석은 걷고 본다 — 역사를 적은 주석('20·10·5 → 10·5·3')을 지워야 초록이 되는 검사면 안 된다.
        let commented = "// rubyPrizes = [20, 10, 5]\n/* prizeQuorum = 5\n 20·10·5 */\nlet x = 1"
        #expect(Self.prizeCopies(in: V0351IfConfig.strippingComments(commented)).isEmpty)
    }

    /// 주석을 걷은 코드에서 상금 숫자를 다시 적은 줄. 무늬는 정본(`MiniGamePrizePolicy`)에서 만든다.
    /// ① 정본 금액 배열 그대로(이름 무관) ② 이름에 quorum 이 든 칸에 정수 대입 ③ 옛 이름(`rubyPrizes` · `prizeQuorum`)에 숫자 대입(값 무관)
    /// ④ 화면 글자 속 금액('20·10·5') ⑤ 화면 글자 속 정족수('5명부터'). 비교(`>=` · `==`)와 별명 대입은 잡지 않는다.
    static func prizeCopies(in code: String) -> [String] {
        let amounts = MiniGamePrizePolicy.amounts.map(String.init)
        let quorum = String(MiniGamePrizePolicy.quorum)
        let patterns = [
            #"\[\s*"# + amounts.joined(separator: #"\s*,\s*"#) + #"\s*,?\s*\]"#,
            #"(?i)\b\w*quorum\w*\s*(:[^=\n]*)?=\s*\d"#,
            #"\b(rubyPrizes|prizeQuorum)\s*(:[^=\n]*)?=\s*[\[\d]"#,
            #"(?<![\d·])"# + amounts.joined(separator: "·") + #"(?![\d·])"#,
            #"(?<!\d)"# + quorum + "명부터",
        ].map { try! NSRegularExpression(pattern: $0) }
        return code.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line in
            let text = String(line)
            let range = NSRange(text.startIndex..., in: text)
            return patterns.contains { $0.firstMatch(in: text, range: range) != nil }
                ? text.trimmingCharacters(in: .whitespaces) : nil
        }
    }
}
