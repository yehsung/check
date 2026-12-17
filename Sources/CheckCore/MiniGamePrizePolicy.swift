import Foundation

/// 미니게임 자정 상품의 **한 벌**(U02 · 2026-12-18). 맥 미니게임 창(`CheckMiniGameWindowView.rubyPrizes`·`prizeQuorum`)과
/// 폰 게임 탭(`GamesMiniGameText`)·순위 탭(`RankingsText`)이 전부 이 값을 읽는다 — 예전에는 세 파일에 같은 숫자가 따로 적혀 있었다.
///
/// 서버 `public.ruby_prize_amounts()`(20·10·5) · `public.minigame_prize_quorum()`(5)과 **짝인 상수**다. 서버는 금액을 내려 주지
/// 않으므로(`minigame_yesterday_winner` 는 awarded 참/거짓뿐) 서버 값을 바꾸면 **여기 한 곳**을 같이 바꿔야 화면 안내('자정에 1·2·3등에게
/// 루비 20·10·5' · '5명부터 지급')가 거짓말이 되지 않는다. 안드로이드는 자기 코어(`core/stores`)에 같은 짝을 둔다.
/// 역사: 2026-09-13 울트라 +10(1등만) → 루비 20·10·5(1·2·3등), 2026-10-14(서버 20261014120000) 10·5·3,
/// 2026-10-22(맥 0.3.64 · 서버 20261023131000) 사용자 결정("20 10 5 로 다시 해줘")으로 다시 20·10·5.
package enum MiniGamePrizePolicy {
    /// 1·2·3등 루비(순서대로).
    package static let amounts = [20, 10, 5]
    /// 지급 정족수 — 그날 그 게임 참여 인원이 이만큼 이상이어야 서버가 상을 준다.
    package static let quorum = 5
}
