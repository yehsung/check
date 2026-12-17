import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 로비 틀 · B11f(#d_9hEwOpsxynWy) — 게임 로비 틀 하나.
/// iOS 뷰는 맥 스위트가 못 그린다 — 원본 글(주석 걷음)로 자리 · 순서 · 치수를 잰다.
@MainActor
@Suite("1.0.25 로비 틀 — 그림 띠 · 받은 신청 줄 · 연습 상대 · 규칙 책")
struct V1025LobbyFrameTests {
    static let frame = "Sources/CheckMobileKit/Games/GamesLobbyFrame.swift"

    @Test("그림 띠: 모서리 24 · 높이 132 · 바탕 = 그림 단색 바탕 · 그림은 오른쪽 끝 · 왼쪽 아래 유리 딱지(전적 · 내 루비)")
    func hero() throws {
        let code = try IntegrationContractTests.code(Self.frame)
        let hero = try GamesChessSpectateTests.block(of: "struct GamesLobbyHero: View", in: code)
        #expect(code.contains("static let height: CGFloat = 132"))
        #expect(hero.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)"))
        #expect(hero.contains("GamesHubTileArt.color(entry?.backdrop") && hero.contains("ZStack(alignment: .bottomLeading)"))
        #expect(hero.contains("AingChip(text: record, tint: .white, size: .overlay)") && hero.contains("MobileTheme.glassChip"))
    }

    @Test("받은 신청 줄: 얼굴 · 글 · 오른쪽 작은 [거절][수락] · 큰 글자면 위아래 — 여섯 게임이 같은 부품")
    func inviteRow() throws {
        let code = try IntegrationContractTests.code(Self.frame)
        let row = try GamesChessSpectateTests.block(of: "struct GamesLobbyInviteRow<Face: View, Texts: View, Decline: View, Accept: View>: View", in: code)
        #expect(row.contains("typeSize.isAccessibilitySize") && row.contains("HStack(spacing: 8) { decline; accept }"))
        for file in ["GamesGomokuScreen", "GamesChessScreen", "GamesReversiLobby", "GamesTetrisDuelScreen", "GamesAlkkagiScreen", "GamesCrossyDuelScreen"] {
            let game = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift")
            #expect(game.contains("GamesLobbyInviteRow {"), "\(file): 받은 신청이 공용 줄이 아니다")
            #expect(!game.contains("let header = typeSize.isAccessibilitySize"), "\(file): 옛 두 층 신청 카드가 남았다")
        }
    }

    @Test("오목 · 알까기: 옛 요약 카드 → 그림 띠 · 연습 상대 = 로봇 아잉 카드 · 알까기 규칙은 머리 책 → 시트")
    func gomokuAndAlkkagi() throws {
        let gomoku = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuScreen.swift")
        #expect(gomoku.contains("GamesLobbyHero(entryID: \"gomoku\"") && !gomoku.contains("summaryCell("))
        let ai = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuAIViews.swift")
        #expect(ai.contains("GamesLobbyPracticeCard(title: GomokuPhoneText.aiButton"))
        let practice = try GamesChessSpectateTests.block(of: "struct GamesLobbyPracticeCard: View", in: try IntegrationContractTests.code(Self.frame))
        #expect(practice.contains("CharacterPortrait(id: \"robot\", mood: .plain, size: 40)"))
        let alkkagi = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesAlkkagiScreen.swift")
        #expect(alkkagi.contains("GamesLobbyHero(entryID: \"alkkagi\"") && alkkagi.contains("GamesLobbyPracticeCard(title: AlkkagiPhoneText.practiceButton"))
        #expect(alkkagi.contains("GamesRulesBookButton(label: AlkkagiPhoneText.rulesTitle)") && alkkagi.contains("GamesRulesListSheet(title: AlkkagiPhoneText.rulesTitle, lines: AlkkagiPhoneText.rulesLines)"))
        // 순서: 그림 띠 → 받은 신청 → 대기방 → 연습 상대 → 상대 → 지금 대결 → 순위
        let order = ["GamesLobbyHero(", "AlkkagiPhoneText.incomingTitle", "GamesDuelRoomsSection(", "GamesLobbyPracticeCard(", "AlkkagiPhoneText.usersTitle",
                     "AlkkagiPhoneText.liveTitle", "GamesAlkkagiRankingSection("]
        let positions = try order.map { try #require(alkkagi.range(of: $0), "\($0)").lowerBound }
        #expect(positions == positions.sorted(), "알까기 로비 순서가 틀 순서가 아니다")
    }

    @Test("여덟 게임 로비 모두 그림 띠 · 옛 요약 두 칸 없음 · 연습 상대 카드 · 신청 줄은 한 카드 안")
    func allLobbies() throws {
        let heroes: [(String, String)] = [
            ("GamesGomokuScreen", "\"gomoku\""), ("GamesChessScreen", "\"chess\""), ("GamesReversiScreen", "\"reversi\""),
            ("GamesTetrisDuelScreen", "\"tetris.duel\""), ("GamesAlkkagiScreen", "\"alkkagi\""), ("GamesCrossyDuelScreen", "\"crossy.duel\""),
            ("GamesRummyLobby", "\"rummy\""), ("GamesMahjongScreen", "\"mahjong\""),
        ]
        for (file, id) in heroes {
            let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift")
            #expect(code.contains("GamesLobbyHero(entryID: \(id)"), "\(file): 그림 띠가 없다")
            #expect(!code.contains("summaryCell("), "\(file): 옛 요약 두 칸이 남았다")
        }
        for file in ["GamesChessAIViews", "GamesReversiAI"] {
            #expect(try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift").contains("GamesLobbyPracticeCard("), "\(file)")
        }
        let mahjong = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMahjongScreen.swift")
        #expect(mahjong.contains("GamesRulesBookButton(label: GamesMahjongText.rules) { sheet = .rules }") && mahjong.contains("GamesLobbyPracticeCard("))
        let crossy = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesCrossyDuelScreen.swift")
        #expect(crossy.contains("GamesRulesListSheet(title: CrossyDuelPhoneText.howTitle, lines: CrossyDuelPhoneText.howLines)"))
        // 뒤집기 · 1:1 테트리스: 받은 신청이 그림 띠 아래(B11f 순서 하나)
        for file in ["GamesReversiScreen", "GamesTetrisDuelScreen"] {
            let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift")
            let summary = try #require(code.range(of: "                summary\n")?.lowerBound ?? code.range(of: "                    summary\n")?.lowerBound)
            let incoming = try #require(code.range(of: "incoming\n", range: summary..<code.endIndex))
            #expect(summary < incoming.lowerBound, "\(file): 받은 신청이 띠 위다")
        }
    }
}

