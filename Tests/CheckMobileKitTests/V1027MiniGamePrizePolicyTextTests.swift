import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.27 U02: 폰 게임 탭(`GamesMiniGameText`)·순위 탭(`RankingsText`)의 상금·정족수가 코어 `MiniGamePrizePolicy` 한 벌을 읽는다.
/// 숫자를 한 벌로 모았을 뿐 **화면 글자는 바이트까지 그대로**여야 한다 — 그 글자를 여기서 박는다(맥 글자는 checkTests `V0409MiniGamePrizePolicyTests`).
@Suite struct V1027MiniGamePrizePolicyTextTests {

    private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    @Test("두 탭의 상금·정족수 상수는 코어 정본과 같다")
    func phoneConstantsReadThePolicy() {
        #expect(GamesMiniGameText.rubyPrizes == MiniGamePrizePolicy.amounts)
        #expect(RankingsText.rubyPrizes == MiniGamePrizePolicy.amounts)
        #expect(GamesMiniGameText.prizeQuorum == MiniGamePrizePolicy.quorum)
        #expect(RankingsText.prizeQuorum == MiniGamePrizePolicy.quorum)
    }

    @Test("게임 탭 글자: 상금 줄 · 1등 칩 · 정족수 세 문장 · 허브 금액이 바뀌기 전과 같다")
    func gamesTabTextIsByteIdentical() {
        #expect(bytes(GamesMiniGameText.prizeCaption) == bytes("자정에 1·2·3등에게 루비 20·10·5"))
        #expect(bytes(GamesMiniGameText.awardedChip) == bytes("루비 +20 받음"))
        #expect(bytes(GamesMiniGameText.quorumCaption(players: 0)) == bytes("오늘은 아직 아무도 안 했어요 · 5명부터 지급"))
        #expect(bytes(GamesMiniGameText.quorumCaption(players: 3)) == bytes("오늘 3명 참여 · 5명부터 지급"))
        #expect(bytes(GamesMiniGameText.quorumCaption(players: 5)) == bytes("오늘 5명 참여 · 지급 조건 충족"))
        #expect(bytes(GamesMiniGameText.quorumCaption(players: 6)) == bytes("오늘 6명 참여 · 지급 조건 충족"))
        #expect(bytes(GamesHubClock.prizes) == bytes("20·10·5"))
    }

    @Test("순위 탭 글자: 상금 줄 · 1등 칩 · 금액 · 한 줄 · 정족수 세 문장이 바뀌기 전과 같다")
    func rankingsTabTextIsByteIdentical() {
        #expect(bytes(RankingsText.prizeCaption) == bytes("자정에 1·2·3등에게 루비 20·10·5"))
        #expect(bytes(RankingsText.awardedChip) == bytes("루비 +20 받음"))
        #expect(bytes(RankingsText.prizeAmounts) == bytes("20·10·5"))
        #expect(bytes(RankingsText.prizeShortLine(players: 6)) == bytes("자정에 1·2·3등 루비 20·10·5 · 6명 참여"))
        #expect(bytes(RankingsText.quorumCaption(players: 0)) == bytes("오늘은 아직 아무도 안 했어요 · 5명부터 지급"))
        #expect(bytes(RankingsText.quorumCaption(players: 4)) == bytes("오늘 4명 참여 · 5명부터 지급"))
        #expect(bytes(RankingsText.quorumCaption(players: 5)) == bytes("오늘 5명 참여 · 지급 조건 충족"))
    }
}
