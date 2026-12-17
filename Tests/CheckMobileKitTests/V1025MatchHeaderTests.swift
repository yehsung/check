import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 대국 머리 — 왼쪽 나가기 · 가운데 이름 15/600 + 부제 12(판돈 · 관전 n) · 오른쪽 책 · ⋯.
/// iOS 뷰는 맥 스위트가 못 그린다 — 원본 글(주석 걷음)로 자리를 잰다.
@MainActor
@Suite("1.0.25 대국 머리 — 이름 + 판돈 부제 · 책 → 규칙 시트")
struct V1025MatchHeaderTests {
    static func code(_ file: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift") }

    @Test("책: 판 안에서도 로비와 같은 규칙 시트 — 체스(코어 깃발) · 알까기(판 · 연습) · 1:1 테트리스 · 1:1 길건너")
    func book() throws {
        #expect(try Self.code("GamesChessMatch").contains("GamesRulesBookButton(label: ChessPhoneText.rulesTitle) { store.isRulesVisible = true }"))
        let alkkagi = try Self.code("GamesAlkkagiMatch")
        #expect(alkkagi.components(separatedBy: ".gamesRulesBook(AlkkagiPhoneText.rulesTitle)").count - 1 == 2, "알까기 판 · 연습 둘 다")
        #expect(try Self.code("GamesTetrisDuelMatch").contains(".gamesRulesBook(TetrisPhoneText.rulesTitle) { GamesTetrisRulesSheet() }"))
        #expect(try Self.code("GamesCrossyDuelMatch").contains(".gamesRulesBook(CrossyDuelPhoneText.howTitle)"))
        let frame = try Self.code("GamesLobbyFrame")
        let modifier = try GamesChessSpectateTests.block(of: "struct GamesRulesBookToolbar<Sheet: View>: ViewModifier", in: frame)
        #expect(modifier.contains("ToolbarItem(placement: .topBarTrailing)") && modifier.contains(".sheet(isPresented: $isShown) { sheet() }"))
    }

    @Test("판돈 · 관전 수는 머리 부제 — 1:1 테트리스 옛 머리 띠 칩을 올림 · 1:1 길건너는 새로")
    func stakeSubtitle() throws {
        let tetris = try Self.code("GamesTetrisDuelMatch")
        #expect(tetris.contains("GamesNavTitle(title: TetrisPhoneText.title)"))
        #expect(tetris.contains("GamesStakeLine(stake: match.stake, suffix: TetrisPhoneText.stakeGainSuffix(match.stake), gemSize: 13)"))
        let strip = try GamesChessSpectateTests.block(of: "private func topStrip(_ chrome: GamesTetrisDuelChrome) -> some View", in: tetris)
        #expect(!strip.contains("chrome.stakeLine") && !strip.contains("GamesWatcherBadge"), "판돈 칩이 머리 띠에 남았다")
        #expect(strip.contains("GamesTetrisDuelElapsedLeaf") && strip.contains("TetrisPhoneText.resign"), "경과 · [기권]은 띠에 그대로")
        let crossy = try Self.code("GamesCrossyDuelMatch")
        #expect(crossy.contains("GamesNavTitle(title: CrossyDuelPhoneText.title)") && crossy.contains("GamesStakeLine(stake: stake, suffix: GomokuPhoneText.stakeGainSuffix(stake)"))
    }

    @Test("마작 탁자: 글자 알약 둘 → 큐브 탁자와 같은 유리 원 30(나가기 · 책) · 하는 일 · 보이스오버 낱말 그대로")
    func mahjongChrome() throws {
        let table = try Self.code("GamesMahjongTable")
        #expect(table.contains("glassCircle(\"chevron.left\", label: mahjong.isPractice ? GamesMahjongText.practiceEnd : GamesMahjongText.leave)"))
        #expect(table.contains("if mahjong.isPractice { mahjong.endPractice() } else { confirmingLeave = true }"))
        #expect(table.contains("glassCircle(\"book\", label: GamesMahjongText.rules, action: onRules)"))
        #expect(!table.contains("smallButton("))
        let layout = GamesMahjongTableLayout(size: CGSize(width: 844, height: 390))
        #expect(layout.chrome.height == 30 && layout.chrome.maxY < layout.leftSeat.minY && layout.chrome.minY > layout.info.maxY)
    }
}
