import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 게임 안 순위표 · 범위 — RankRow 공용 + C23 세그먼트 [전체 │ 내 그룹].
@MainActor
@Suite("1.0.25 게임 안 순위 — 공용 순위 줄 · 범위 [전체 │ 내 그룹]")
struct V1025GameRankTests {
    static func code(_ file: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift") }

    @Test("범위 세그먼트 순서: 전체 먼저 · 내 그룹 둘째 — 고른 값 · 처음 값(내 그룹)은 그대로")
    func scopeOrder() throws {
        let bar = try GamesChessSpectateTests.block(of: "struct DuelRankScopeBar: View", in: try Self.code("GamesDuelRankScope"))
        let everyone = try #require(bar.range(of: "Text(DuelRankScopeRules.everyoneLabel)"))
        let groups = try #require(bar.range(of: "Text(DuelRankScopeRules.myGroupsLabel)"))
        #expect(everyone.lowerBound < groups.lowerBound)
        #expect(DuelRankScopeRules.choice(.group()) == .myGroups && DuelRankScopeRules.choice(.global) == .everyone)
    }

    @Test("알까기 · 1:1 길건너 · 마작 순위도 공용 줄(RankRow · RankRowBody · 얼굴 30) — 옛 맨 GroupRow 순위 글자 칸 없음")
    func sharedRows() throws {
        let row = try GamesChessSpectateTests.block(of: "struct GamesSimpleRankRow: View", in: try Self.code("GamesLobbyFrame"))
        #expect(row.contains("RankRow(isMine: isMe") && row.contains("RankRowBody(rank: rank") && row.contains("size: 30"))
        #expect(row.contains("characterHint: characterID") && row.contains("isMe: isMe, onTint: true"))
        for file in ["GamesAlkkagiScreen", "GamesCrossyDuelScreen", "GamesMahjongScreen"] {
            let code = try Self.code(file)
            #expect(code.contains("GamesSimpleRankRow(rank:"), "\(file)")
            #expect(!code.contains("Text(\"\\(entry.rank)\")") && !code.contains("Text(GamesMahjongText.rank(row.rank))"), "\(file): 옛 순위 숫자 칸")
        }
    }
}
