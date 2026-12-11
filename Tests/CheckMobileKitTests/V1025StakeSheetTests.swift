import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 규칙 · 판돈 시트 — 판돈 = 아래 시트, 칸 고르기(고른 칸 라벤더 테 2 + 체크) + 주 단추.
@MainActor
@Suite("1.0.25 판돈 시트 — 고른 칸 테 2 + 체크 한 꼴")
struct V1025StakeSheetTests {
    static func code(_ file: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift") }

    @Test("공용 판돈 칸: 라벤더 옅은 바탕 + 테 2 + 체크 · 모자라면 흐린 가격 + 비활성 · 고르기만")
    func cell() throws {
        let cell = try GamesChessSpectateTests.block(of: "struct GamesStakeCell: View", in: try Self.code("GamesLobbyFrame"))
        #expect(cell.contains("strokeBorder(isSelected ? MobileTheme.accent : Color.clear, lineWidth: 2)"))
        #expect(cell.contains("checkmark.circle.fill") && cell.contains("MobileTheme.accentTint"))
        #expect(cell.contains("RubyPrice(stake, isShort: !affordable") && cell.contains(".disabled(!(affordable && enabled))"))
    }

    @Test("알까기 · 1:1 길건너 · 마작이 공용 칸 — 옛 테 1.5 · 흐림 0.45 · 나눔 막대 없음 · 큐브 칸에 체크")
    func adopters() throws {
        for file in ["GamesAlkkagiScreen", "GamesCrossyDuelScreen"] {
            let code = try Self.code(file)
            #expect(code.contains("GamesStakeCell(stake: stake.rawValue, isSelected: selected == stake"), "\(file)")
            #expect(code.contains("gainLine: GomokuPhoneText.stakeGain(stake.rawValue)"), "\(file)")
            #expect(!code.contains("lineWidth: 1.5)") && !code.contains(".opacity(affordable ? 1 : 0.45)"), "\(file): 옛 칸이 남았다")
        }
        let mahjong = try Self.code("GamesMahjongScreen")
        #expect(mahjong.contains("GamesStakeCell(stake: stake.rawValue, isSelected: mahjong.selectedStake == stake, affordable: true)"))
        #expect(!mahjong.contains("Picker(GamesMahjongText.stakeLabel"))
        let rummy = try Self.code("GamesRummyLobbyRows")
        let tile = try GamesChessSpectateTests.block(of: "private func stakeTile(_ stake: Int) -> some View", in: rummy)
        #expect(tile.contains("lineWidth: 2") && tile.contains("checkmark.circle.fill"))
        // 이미 같은 꼴인 넷(오목 · 체스 · 뒤집기 · 1:1 테트리스) — 테 2 + 체크가 남아 있다.
        for file in ["GamesGomokuSheets", "GamesChessScreen", "GamesReversiLobby", "GamesTetrisDuelScreen"] {
            let code = try Self.code(file)
            #expect(code.contains("lineWidth: 2)") && code.contains("checkmark.circle.fill"), "\(file)")
        }
    }
}
