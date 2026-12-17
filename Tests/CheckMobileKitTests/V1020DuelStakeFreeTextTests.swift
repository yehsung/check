import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 · 그룹 개편 대결 묶음(DU-04 '판돈 없이') — 폰 대결 문구가 판돈 0 판에서 '루비 0' · '+0' · '판돈 0' · '0 걸고' 를 말하지 않는다.
/// 게임 추가 인계 `duel/notes/HANDOFF-mobile-duel-text.md` 2장. 맥 짝 = `V0400DuelGroupClientFixTests.macTextNeverSaysZeroStake`.
@MainActor
@Suite struct V1020DuelStakeFreeTextTests {
    /// 0 판 글자에 있으면 안 되는 조각.
    private static let forbidden = ["루비 0", "+0", "판돈 0", "0 걸고", "±0", "−0", "× 0"]

    private static func assertClean(_ texts: [String], _ label: String) {
        for text in texts {
            for bad in forbidden {
                #expect(!text.contains(bad), "\(label): \"\(text)\" 에 \"\(bad)\"")
            }
        }
    }

    @Test("판돈 줄 · 고른 뒤 캡션 · 신청 단추 · 칸 아래 줄 · 접근성 — 여섯 대결 모두 0 이면 '판돈 없이' 꼴")
    func duelStakeTextsSayFree() {
        let free: [String] = [
            GomokuPhoneText.stakeLine(0), GomokuPhoneText.stakePromptChosen(0), GomokuPhoneText.challengeWithStake(0),
            GomokuPhoneText.stakeGainSuffix(0), GomokuPhoneText.stakeGain(0),
            ChessPhoneText.stakeLine(0), ChessPhoneText.stakePromptChosen(0), ChessPhoneText.challengeWithStake(0),
            ChessPhoneText.stakeGainSuffix(0), ChessPhoneText.stakeGain(0), ChessPhoneText.stakeOptionAccessibility(0),
            ChessPhoneText.drawRefund(stake: 0),
            ReversiPhoneText.stakeLine(0), ReversiPhoneText.stakePromptChosen(0), ReversiPhoneText.challengeWithStake(0),
            ReversiPhoneText.stakeGainSuffix(0), ReversiPhoneText.stakeGain(0), ReversiPhoneText.stakeOptionAccessibility(0),
            ReversiPhoneText.drawRefund(stake: 0),
            TetrisPhoneText.stakeLine(0), TetrisPhoneText.stakePromptChosen(0), TetrisPhoneText.challengeWithStake(0),
            TetrisPhoneText.stakeGainSuffix(0), TetrisPhoneText.stakeGain(0), TetrisPhoneText.stakeOptionAccessibility(0),
            TetrisPhoneText.resignWarning(stake: 0),
            CrossyDuelPhoneText.stakeLine(0), CrossyDuelPhoneText.challengeWithStake(0), CrossyDuelPhoneText.resignWarning(stake: 0),
            AlkkagiPhoneText.stakeLine(0), AlkkagiPhoneText.challengeWithStake(0), AlkkagiPhoneText.resignWarning(stake: 0),
        ]
        Self.assertClean(free, "대결")
        #expect(GomokuPhoneText.stakeLine(0) == DuelGroupText.stakeFree)
        #expect(GomokuPhoneText.challengeWithStake(0) == "판돈 없이 도전하기")
        #expect(TetrisPhoneText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(GomokuPhoneText.stakeGainSuffix(0).isEmpty && ChessPhoneText.stakeGain(0).isEmpty, "0 판에 '이기면' 꼬리가 남았다")
        #expect(ChessPhoneText.drawRefund(stake: 0) == DuelGroupText.stakeFreeMatch)
        #expect(TetrisPhoneText.resignWarning(stake: 0) == "기권하면 이번 판은 져요")
        #expect(CrossyDuelPhoneText.resignWarning(stake: 0) == "기권하면 이번 판은 져요")
        #expect(AlkkagiPhoneText.resignWarning(stake: 0) == "기권하면 이번 판은 져요")

        // 판돈이 있는 판은 지금 글자 그대로(1.0.19 와 같은 말).
        #expect(GomokuPhoneText.stakeLine(5) == "5 · 이기면 +5")
        #expect(GomokuPhoneText.challengeWithStake(5) == "5 걸고 도전하기")
        #expect(ChessPhoneText.stakeOptionAccessibility(5) == "판돈 루비 5")
        #expect(ChessPhoneText.drawRefund(stake: 5) == "판돈 5 루비를 돌려받았어요")
        #expect(TetrisPhoneText.resignWarning(stake: 5) == "기권하면 판돈을 잃어요")
        #expect(AlkkagiPhoneText.resignWarning(stake: nil) == "기권하면 이번 판은 져요", "옛 판(판돈 nil) 문구가 바뀌었다")
    }

    @Test("탁자 게임(러미 · 마작) — 0 판은 상금 · 분배 · 판돈 글자 없이 '판돈 없이'")
    func tableGamesSayFree() {
        let free: [String] = [
            GamesRummyText.stake(0), GamesRummyText.stakeCaption(0), GamesRummyText.openAndCall(stake: 0),
            GamesRummyText.stakeOption(0), GamesRummyText.joinableAccessibility(title: "민수님의 공개 탁자", stake: 0, seats: "빈자리 2"),
            GamesRummyText.pot(stake: 0, players: 3), GamesRummyText.potFormula(stake: 0, players: 3),
            GamesRummyText.potLine(stake: 0, seats: 3),
            GamesMahjongText.stake(0), GamesMahjongText.split(stake: 0),
        ] + GamesRummyText.splitLines(players: 3, stake: 0)
        Self.assertClean(free, "탁자")
        #expect(GamesRummyText.splitLines(players: 4, stake: 0).isEmpty, "0 판에 등수 분배 줄이 섰다")
        #expect(GamesRummyText.stakeCaption(0) == "판돈 없이 · 한 차례 60초")
        #expect(GamesMahjongText.split(stake: 0) == DuelGroupText.stakeFreeMatch)
        #expect(GamesRummyText.stakeCaption(5) == "판돈 5 · 끝나면 등수대로 · 한 차례 60초")
        #expect(GamesMahjongText.stake(5) == "판돈 5")
    }

    @Test("판돈 단추는 서버 목록(0 은 맨 앞) — 러미 로비 · 못 받으면 3·5·10")
    func offeredStakes() {
        #expect(GamesRummyLobbyPlan.stakes(nil) == [3, 5, 10])
        #expect(DuelStakeInts.offered(serverStakes: [3, 0, 5, 10]) == [0, 3, 5, 10])
    }

    @Test("화면 배선: 판돈 칸은 allCases 가 아니라 offeredStakes · 0 칸은 루비 그림 없이 · 결과 루비 칸은 0 판에 안 선다 — 주석을 걷고 본다")
    func screenWiring() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(path)").filter { !$0.isWhitespace }
        }
        let sheets: [(String, String)] = [
            ("GamesGomokuSheets.swift", "GomokuStake"), ("GamesChessScreen.swift", "ChessStake"),
            ("GamesReversiLobby.swift", "ReversiStake"), ("GamesTetrisDuelScreen.swift", "TetrisDuelStake"),
            ("GamesCrossyDuelScreen.swift", "CrossyDuelStake"), ("GamesAlkkagiScreen.swift", "AlkkagiStake"),
            ("GamesMahjongScreen.swift", "MahjongStake"),
        ]
        for (file, type) in sheets {
            let text = try code(file)
            #expect(!text.contains("ForEach(\(type).allCases"), "\(file) 가 3·5·10 고정 목록을 그린다")
            #expect(text.contains(".offeredStakes"), "\(file) 가 서버 판돈 목록을 안 쓴다")
            // 1.0.25 새 디자인 4단계: 알까기 · 1:1 길건너 · 마작은 공용 판돈 칸(GamesStakeCell)이 0 칸을 그린다.
            #expect(text.contains("DuelGroupText.stakeFree") || text.contains("GamesStakeCell("), "\(file) 의 0 칸이 '판돈 없이'를 안 그린다")
        }
        let cell = try code("GamesLobbyFrame.swift")
        #expect(cell.contains("ifstake<=0{") && cell.contains("Text(DuelGroupText.stakeFree)"), "공용 판돈 칸이 0 을 가르지 않는다")
        #expect(try code("GamesComponents.swift").contains("ifstake<=0{"), "GamesStakeLine 이 0 을 가르지 않는다")
        #expect(try code("GamesGomokuMatch.swift").contains("guardchrome.showsStake,match.stake>0else{returnnil}"))  // 1.0.25 B14 덮개의 루비 칸 문
        #expect(try code("GamesChessMatch.swift").contains("showsRubyDelta:!isRobotMatch&&match.stake>0"))
        #expect(try code("GamesReversiMatch.swift").contains("showsRubyDelta:!isAI&&match.stake>0"))
        #expect(try code("GamesTetrisDuelMatch.swift").contains("showsRuby:match.stake>0"))
        #expect(try code("GamesCrossyDuelMatch.swift").contains("stake:match.stake)"))
        #expect(try code("GamesAlkkagiMatch.swift").contains("guardletdelta=alkkagi.rubyDelta,(state.stake??1)>0else{returnnil}"))  // 1.0.25 B14 덮개의 루비 칸 문
    }
}
