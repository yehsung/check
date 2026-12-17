import CheckCore
import Foundation

// 게임 탭 문구(SPEC-ios §3.5). **맥과 같은 뜻이면 같은 문장이다** — 출처를 줄마다 적는다.
//  · 오목 문구는 맥 `GomokuText`(Sources/check/GomokuPanel.swift)를 그대로 옮겼다. 그 표는 맥 앱 타깃 안에 있어
//    폰 모듈이 부를 수 없다(코어로 옮기면 맥 파일을 고쳐야 한다 — 탭 작업 범위 밖). 안내 한 줄(거절·실패)은 코어
//    `GomokuNoticeText` 를 그대로 부른다.
//  · 미니게임 허브 문구는 맥 `MiniGamePanel`(오늘 순위·상품·정지) · `WorkTimerStoreMiniGame`(제출 실패)에서 옮겼다.
//  · 폰에서 새로 생긴 문장(탭 조작·앱을 나감·같은 칸 두 번)만 여기서 처음 쓴다.

/// 게임 탭 첫 화면·미니게임 화면 문구.
package enum GamesText {
    package static let tabTitle = "게임"

    // MARK: 첫 화면 카드

    /// 카드의 오늘 한 줄(최고·순위). 순위 밖이면 최고만.
    ///
    /// 내 줄이 없을 때 "오늘 기록 없음"은 **순위표를 알 때만**이다(`board.knowsPlayerCount` — 공용 `MobileLoadKnowledge`).
    /// 불러오지 못했으면 실패 문구, 아직 모르면 불러오는 중 — 오프라인에서 "오늘 기록 없음"이라 말하던 결함(통합 검증 E-games).
    ///
    /// 점수 글자는 게임마다 단위가 다르다(`kind.scoreText` — 언덕만 "1,985 m", 나머지 넷은 예전 그대로 "12점").
    package static func todayLine(best: Int?, rank: Int?, board: GamesMiniGameBoard, kind: MiniGameKind = .timingBar) -> String {
        guard let best else {
            switch board.placeholder {
            case .rows, .empty: return GamesMiniGameText.noRankToday
            case .failed: return recordLoadFailed
            case .loading: return GamesMiniGameText.loadingCaption
            }
        }
        // 점수 글자는 코어 한 벌(`kind.scoreText`) — 앞 넷은 로캘 자리수 구분 없이 "N점"(맥 게임 표기와 같다), 언덕은 "N m".
        if let rank { return "오늘 최고 " + kind.scoreText(best) + " · " + String(rank) + "위" }
        return "오늘 최고 " + kind.scoreText(best)
    }

    /// 허브 카드: 오늘 순위표를 불러오지 못했다(폰).
    package static let recordLoadFailed = "기록을 불러오지 못했어요"
    /// 허브 오목 카드: 받은함을 불러오지 못했다(폰).
    package static let inboxLoadFailed = "받은 신청을 불러오지 못했어요"

    package static let gomokuCardSubtitle = GomokuPhoneText.subtitle

    /// 허브 오목 카드가 '대국 중'을 앞세울 것인가. **AI 판은 사람의 신청을 가리지 않는다**(2026-09-20 검증 low).
    /// AI 판은 기록도 판돈도 없고 화면을 떠나면 시계가 멈춰 두던 채로 며칠이고 남을 수 있다 — 그 판이 '진행 중인 대국'으로
    /// 카드를 차지하면 사람이 보낸 1:1 신청(루비가 걸린 진짜 대결)이 카드에서 안 보인다. AI 판 중에도 받은함은 계속 받고
    /// 수락도 되므로(코어 `syncOnce`·`respond`), 받은 신청이 있으면 그쪽을 먼저 말한다. 사람 대국은 예전처럼 늘 먼저다.
    package static func hubShowsActiveMatch(active: Bool, isAIMatch: Bool, incoming: Int) -> Bool {
        active && !(isAIMatch && incoming > 0)
    }

    /// 오목 카드의 한 줄. 진행 중인 대국이 먼저다(차례 시간이 흐르고 있다).
    /// 받은 신청이 0건인데 받은함을 **못 불러왔으면** "상대를 골라…"(= 받은 게 없다는 뜻)로 접지 않고 실패를 말한다.
    package static func gomokuLine(incoming: Int, hasActiveMatch: Bool, hasOutgoing: Bool, inboxFailed: Bool = false) -> String {
        if hasActiveMatch { return "진행 중인 대국이 있어요" }
        if incoming > 0 { return "받은 신청 \(incoming)건" }
        if inboxFailed { return inboxLoadFailed }
        if hasOutgoing { return "보낸 신청을 기다리고 있어요" }
        return "상대를 골라 대결을 신청해요"
    }

    package static let openGame = "하기"

    // MARK: w15 재디자인(시안 B 07) — 폰에서 새로 쓴 줄

    /// 오른쪽 위 루비 알약을 누르면(보이스오버 힌트).
    package static let rubyPillHint = "상점을 열어요"
    package static let todayRankTitle = "오늘 내 순위"
    package static let seeAllRankings = "순위 탭에서 전체 보기"
    /// 허브 오목 칩: 진행 중인 판.
    package static let activeMatchChip = "대국 중"
    package static func incomingChip(_ count: Int) -> String { "받은 신청 \(count)건" }

    /// "오늘 내 순위" 행 부제 — 1등 한 줄과 참여 수("1위 민트별 962점 · 8명 참여"). 순위표를 모르면 불러오는 중·실패를 말한다.
    package static func hubRankSubtitle(board: GamesMiniGameBoard, kind: MiniGameKind = .timingBar) -> String {
        switch board.placeholder {
        case .rows:
            guard let leader = board.entries.first else { return GamesMiniGameText.noRankToday }
            return "1위 " + leader.name + " " + GamesMiniGameText.score(leader.bestScore, kind: kind) + " · \(board.entries.count)명 참여"
        case .empty: return "오늘은 아직 아무도 안 했어요"
        case .failed: return GamesMiniGameText.failedCaption
        case .loading: return GamesMiniGameText.loadingCaption
        }
    }
}

/// 미니게임 허브 문구(맥 `MiniGamePanel` · `WorkTimerStoreMiniGame` 과 같은 말).
package enum GamesMiniGameText {
    /// [오늘] 판의 머리 제목. 글자의 정본은 코어 `MiniGameBoardScope.today.boardTitle` 이고(소스 계약이 그 값과 묶는다),
    /// 미니게임 화면은 전환 때문에 그 열거값을 **직접** 읽는다(`hub.boardScope.boardTitle`) — 여기는 같은 값의 별명으로
    /// 남겨 둔다(순위 탭 글자 `RankingsText.miniGameRankTitle` 과 짝을 맞추는 자리이기도 하다).
    package static let rankTitle = "오늘 순위"
    /// 자정 상품(루비). 서버 `ruby_prize_amounts()` 와 짝인 상수(맥 `MiniGamePanel.rubyPrizes` · 같은 탭 `RankingsText.rubyPrizes`).
    /// 2026-10-14(1.0.7 · 서버 20261014120000) 20·10·5 → 10·5·3, 2026-10-22(맥 0.3.64 · 서버 20261023131000) 사용자 결정
    /// ("일반 미니게임 3종 상금루비 올려야할듯 20 10 5 로 다시 해줘")으로 다시 20·10·5. 서버는 금액을 내려 주지 않으므로 바꿀 땐 세 곳을 함께.
    package static let rubyPrizes = [20, 10, 5]
    /// 상품 정족수. 서버 `minigame_prize_quorum()` 과 짝인 상수(맥 `MiniGamePanel.prizeQuorum`).
    package static let prizeQuorum = 5
    /// 이 게임에 자정 상금이 있는가 — 아잉 탱크는 상금이 없다(설계서 §8.4 · 결정 D5). 없는 게임에서는 상금 줄을 **숨긴다**(거짓 안내 방지).
    package static func showsPrize(_ kind: MiniGameKind) -> Bool { kind != .tank }

    package static let prizeCaption = "자정에 1·2·3등에게 루비 \(rubyPrizes[0])·\(rubyPrizes[1])·\(rubyPrizes[2])"
    package static let emptyBoard = "아직 기록이 없어요 — 첫 기록의 주인공이 되세요"
    package static let loadingCaption = "불러오는 중…"
    package static let failedCaption = "순위를 불러오지 못했어요"
    package static let retry = MobileLoadText.retry
    package static let awardedChip = "루비 +\(rubyPrizes[0]) 받음"
    package static let yesterdayChampion = "어제 1등"
    package static let noRankToday = "오늘 기록 없음"

    // MARK: 역대 순위 [오늘 | 역대] (맥 0.3.67 → 폰 1.0.15)
    //
    // 글자는 **맥 네 줄을 그대로** 옮긴 것이다 — 같은 기능이 두 말을 하면 안 된다(설계서 ②). 출처는
    // `Sources/check/MiniGamePanel.swift` 의 642(규칙) · 643(날짜) · 644(실패) · 646(준비 중) 줄이고,
    // `MeTextParityTests` 꼴 소스 계약이 맥 코드에 그 문장이 아직 있는지 되묻는다.
    // 머리 제목("오늘 순위" · "역대 순위")은 **코어 한 벌**(`MiniGameBoardScope.boardTitle`)이라 여기 베끼지 않는다 —
    // 맥 `MiniGamePanel.allTimeRankTitle` 도 그 값을 가리킨다.
    //
    // [순위] 탭 미니게임 판도 아래 [역대] 글자를 이 한 벌에서 읽는다(`RankingsStore.miniGameAllTimeEmptyText` · `RankingsMiniGameSection`).
    package static let allTimeRankTitle = MiniGameBoardScope.allTime.boardTitle
    /// [역대] 바닥 두 줄: 무엇이 올라가는가 + 날짜가 무엇인가. **상금 이야기는 없다** — 상금은 오늘 판의 것이다.
    package static let allTimeRuleCaption = "사람마다 가장 높은 점수 하나만 올라가요"
    package static let allTimeDayCaption = "날짜는 그 점수를 처음 낸 날이에요"
    package static let allTimeFailedCaption = "역대 순위를 불러오지 못했어요"
    /// 서버에 함수가 아직 없다(PGRST202 · 본문 없는 404 — 앱이 db push 보다 먼저 나간 창). **실패가 아니라서**
    /// [다시 시도] 를 달지 않는다: 사용자가 고칠 수 없는 일이고 두드려 봐야 같은 답이다(맥과 같은 판정).
    package static let allTimeUnavailableCaption = "역대 순위는 준비 중이에요 — 곧 열려요"

    /// [역대] 빈 목록 문구. 맥 `MiniGamePanel.allTimeEmptyText` 와 **같은 순서로** 가른다:
    /// 실패(한 번도 못 받았다) → 준비 중 → 불러오는 중 → 아직 없음.
    ///
    /// **순서가 곧 뜻이다.** 준비 중을 먼저 보면 마이그레이션 전 창에서 네트워크 실패까지 "곧 열려요"로 덮이고,
    /// 불러오는 중을 먼저 보면 이미 받은 빈 표가 영원히 "불러오는 중…"으로 보인다.
    /// 뷰 안 삼항이 아니라 여기 있는 이유는 `GamesWatcherCount` 와 같다 — `#if os(iOS)` 뷰는 macOS 스위트가 한 줄도 못 본다.
    package static func allTimeEmpty(failed: Bool, loaded: Bool, unavailable: Bool) -> String {
        if failed, !loaded { return allTimeFailedCaption }
        if unavailable { return allTimeUnavailableCaption }
        if !loaded { return loadingCaption }
        return emptyBoard
    }

    /// 판이 끝난 KST 날이 지나도록 서버에 닿지 못해 버려졌다(12-18 — 그 전에는 30분이었고 글자가 "연결을 확인하고 다시 해 주세요"였다).
    /// 살아 있는 동안은 `submitRetrying` 이다. 글자는 맥과 한 벌(`MiniGameSubmitText.dayPassed`).
    package static let submitDayPassed = MiniGameSubmitText.dayPassed
    /// 서버 거절 — 맥 `performSubmitMiniGameScore` 와 같은 문장. status 이름·need_seconds 는 화면에 싣지 않는다.
    package static let submitRefused = "점수를 못 올렸어요"
    /// 인편이 살아 있다(네트워크 실패 · `too_fast` · 토큰 대기) — **아직 지지 않았고 곧 다시 보낸다.**
    ///
    /// `submitRefused`("못 올렸어요")와 **일부러 가른다**: 이 응답은 거절이 아니라 아직 이르다는 뜻이고,
    /// 서버가 `used_at` 을 찍기 전에 돌려주므로 그 토큰으로 조금 뒤 다시 보내면 통과한다
    /// (`GamesMiniGameHub.retryableSubmitStatuses`). 이 자리에 "못 올렸어요"를 쓰면 **올라갈 점수를 못 올렸다고**
    /// 말하는 거짓말이 된다. status 이름·`need_seconds`·`elapsed_seconds` 는 여기에도 싣지 않는다(위조 보조).
    package static let submitRetrying = "점수를 올리는 중이에요 — 잠깐만요"
    /// 토큰이 죽어 **그 판은 영영 못 올리는** 거절(`no_token`·`token_expired`).
    ///
    /// "다시 해 주세요"(복구된다는 뜻)를 쓰지 않는다: 토큰이 두 번 죽었으면 이번 판은 어떤 재시도로도 안 올라간다.
    /// 그걸 "다시 해 주세요"로 그리면 사용자는 없는 복구를 기다린다. 첫 번은 새 토큰으로 되살린다(`submitRetrying`).
    package static let submitTokenDead = "이번 판은 순위에 못 올렸어요 — 다음 판부터 다시 올라가요"

    // MARK: 일시정지(맥과 같은 문장 — `CheckMiniGameWindowView.pauseTitle` · `resumeAction` · `quitAction`)

    package static let pauseTitle = "일시정지"
    package static let resumeAction = "이어하기"
    package static let quitAction = "그만두기"
    /// 3-2-1 밑 한 줄(맥 정지 화면과 같은 문장).
    package static let resumeCountdownCaption = "곧 다시 시작해요"

    /// 정지 카드 부제 — **게임마다 접는 결과가 다르다**(`GamesMiniGamePausePolicy`). 같은 문구를 쓰면 한쪽이 거짓말이 된다.
    /// 플래피만 맥과 다른 문장이다: 폰 플래피는 접으면 **버린다**(2026-11-01 사용자 답 "지금처럼 버림").
    package static func pauseSubtitle(_ kind: MiniGameKind) -> String {
        switch kind {
        case .timingBar, .flappy: return "지금 그만두면 이번 판 점수는 기록되지 않아요"
        case .tetris: return "지금 그만두면 지금까지 쌓은 점수가 기록돼요"
        case .crossy: return "지금 그만두면 지금까지 간 줄 수가 점수로 기록돼요"
        // 언덕은 맥과 같은 뜻(접으면 그때까지 간 거리를 확정 — 설계서 §2.8)이라 맥 정지 카드와 같은 글자다.
        case .hill: return "지금 그만두면 지금까지 간 거리가 점수로 기록돼요"
        // 아잉 탱크 — 맥과 같은 뜻(접으면 그때까지 깬 판을 확정) · 맥 정지 카드와 같은 글자.
        case .tank: return "그만두면 여기까지 깬 판이 기록돼요"
        }
    }

    /// 5분 상한으로 판이 끝났다(테트리스·길건너). 그 점수가 토큰을 들고 인편에 올랐을 때만 세운다 —
    /// 토큰을 기다리거나 토큰이 죽은 판에 이 말을 쓰면 안 올라간 점수를 올렸다고 하는 거짓말이 된다.
    package static let pauseCapEnded = "5분 넘게 멈춰서 여기까지 기록했어요"

    /// 공개를 끈 사람(맥 설정 문구 "끄면 내 최고기록이 순위표에 안 보이고 올라가지도 않아요." 와 같은 뜻).
    package static let privateNotice = "미니게임 순위 공개가 꺼져 있어 점수가 올라가지 않아요"

    /// 폰 조작 안내(맥 `MiniGameKind.controlHint` "클릭 또는 스페이스" 의 폰판).
    package static let controlHint = "화면을 탭"
    package static var startAction: String { "\(controlHint)해서 시작" }
    package static var againAction: String { "\(controlHint)해서 다시" }

    /// 한 줄 규칙(맥 `MiniGameKind.howToPlay` 에서 조작 동사만 폰에 맞췄다).
    package static func howToPlay(_ kind: MiniGameKind) -> String {
        switch kind {
        case .timingBar: return "마커가 밝은 구간에 오면 탭 · 10라운드"
        case .flappy: return "탭해서 점프 · 기둥 사이를 지나갈수록 +1"
        // 테트리스만 두 줄이다. 규칙 줄은 **코어 한 벌**(`kind.howToPlay`)을 그대로 쓰고, 조작 줄만 폰 것이다.
        //
        // ⚠️ 조작 줄에 **"탭해서 회전"이 반드시 들어가야 한다.** 폰에서 시계 회전은 캔버스 탭이고(버튼은
        // 반시계다) 그 사실을 말하는 자리가 시작 카드뿐이라, 빼면 아무도 시계 회전을 못 찾는다.
        // 홀드·즉시 내리기는 글자가 붙은 진짜 버튼이라 여기서는 어디에 있는지만 가리킨다.
        case .tetris: return kind.howToPlay + "\n끌어서 이동 · 탭해서 회전 · 버튼으로 홀드·즉시 내리기"
        // 길건너도 두 줄이다. 규칙 줄은 코어 한 벌, 조작 줄만 폰 것이다.
        //
        // ⚠️ **"쓸어서"와 "탭하면 앞으로"가 둘 다 있어야 한다.** 맥은 방향키 넷이라 한 줄로 끝나지만 폰은 조작이
        // 둘로 갈린다(쓸기 = 그 방향 한 칸 · 탭 = 앞으로 한 칸). 그 사실을 말하는 자리가 시작 카드뿐이라,
        // 하나만 적으면 쓸기를 모르는 사람은 뒤·좌·우로 갈 길을 영영 못 찾는다.
        case .crossy: return kind.howToPlay + "\n쓸어서 그 방향으로 한 칸 · 탭하면 앞으로 한 칸"
        // 언덕도 두 줄이다. 규칙 줄은 코어 한 벌, 조작 줄만 폰 것이다(맥은 "→ · D 가속" 키 줄).
        //
        // ⚠️ **"누르고 있기"가 반드시 들어가야 한다.** 페달은 탭이 아니라 누르는 동안만 듣는다 — 테트리스 버튼처럼 톡 치면
        // 차가 한 뼘 가고 선다. 그 사실을 말하는 자리가 시작 카드뿐이다.
        // 조작 줄은 **한 줄**로 둔다(검토 12-06 — 358pt 카드에서 "… · 브레이크는 멈춘 뒤 뒤로"까지 넣으면 넷째 줄이 "뒤 뒤로"
        // 두 글자로 꺾여 부제가 다섯 줄이 됐다). '멈춘 뒤엔 뒤로'는 브레이크 페달 위 작은 글자가 늘 말한다(`hillBrakeCaption`).
        case .hill: return kind.howToPlay + "\n아래 페달을 누르고 있기"
        // 아잉 탱크 — 규칙 줄은 코어 한 벌, 조작 줄만 폰 것(설계서 §7.2 두 막대 + 지뢰 단추).
        case .tank: return kind.howToPlay + "\n" + GamesTankText.controlHint
        }
    }

    /// 머리 줄 "최고 N점"(맥 하단 스트립과 같은 표기 — 자리수 구분 없음). 언덕은 "최고 1,985 m"(`kind.scoreText`).
    package static func bestLine(_ best: Int, kind: MiniGameKind = .timingBar) -> String { "최고 " + kind.scoreText(best) }

    /// 머리 줄 "오늘 N위". 순위표 밖이면 "오늘 기록 없음" — **순위표를 알 때만**. 모르면(불러오는 중·실패) nil 이고 머리 줄에서 뺀다
    /// (실패는 아래 순위 카드가 말한다 — 머리에 "오늘 기록 없음", 아래에 "순위를 불러오지 못했어요"가 함께 뜨던 결함).
    package static func rankLine(_ rank: Int?, knowsBoard: Bool) -> String? {
        if let rank { return "오늘 \(rank)위" }
        return knowsBoard ? noRankToday : nil
    }

    /// 정족수 안내(맥 `MiniGamePanel.quorumCaption` 과 같은 문장).
    package static func quorumCaption(players: Int) -> String {
        if players >= prizeQuorum { return "오늘 \(players)명 참여 · 지급 조건 충족" }
        if players == 0 { return "오늘은 아직 아무도 안 했어요 · \(prizeQuorum)명부터 지급" }
        return "오늘 \(players)명 참여 · \(prizeQuorum)명부터 지급"
    }

    /// 순위 행 점수(자리수 구분 없음).
    package static func score(_ value: Int) -> String { String(value) + "점" }
    /// 순위 행 · 어제 1등 · 결과 카드 점수. 글자는 코어 한 벌(`kind.scoreText`) — 앞 넷은 "962점"(자리수 구분 없음),
    /// 언덕만 "1,985 m". 단위를 여기서 다시 적지 않는다(맥 순위 행과 같은 글자여야 한다).
    package static func score(_ value: Int, kind: MiniGameKind) -> String { kind.scoreText(value) }

    /// 언덕 머리 줄 칩 "12월 6일 코스" — 씨앗(서울 yyyymmdd, `HillCourse.seed`)에서 읽는다. 시계를 읽지 않는다(자정을 넘긴
    /// 화면에서 글자와 길이 갈리지 않게 — 출발하는 순간 구동기가 씨앗을 오늘로 맞추면 칩도 같이 바뀐다).
    package static func hillCourseChip(seed: UInt64) -> String {
        "\(Int((seed / 100) % 100))월 \(Int(seed % 100))일 코스"
    }

    /// 언덕 시작 카드의 행동 줄. 출발은 **둘 다**다 — 캔버스 탭(엔진 `action()`)과 페달(엔진 `setControls`, 설계서 §2.1).
    package static let hillStartAction = "탭하거나 페달을 밟으면 출발"

    /// 언덕 캔버스 보이스오버 값 "533 미터, 커피 64%, 언덕"(설계서 §5.3). 느린 값만이다 — 기울기 · 속도를 넣으면 보이스오버가 자기 말을 끊는다.
    package static func hillValue(meters: Int, fuelPercent: Int, stage: String) -> String {
        "\(meters) 미터, 커피 \(fuelPercent)%, \(stage)"
    }

    /// 페달 글자(설계서 §5.3 — "◀ 브레이크 · 멈춘 뒤엔 뒤로" / "가속 ▶ · 누르고 있기"). 보이스오버는 머리 글자 + 힌트.
    package static let hillGas = "가속"
    package static let hillBrake = "브레이크"
    package static let hillGasCaption = "누르고 있기"
    package static let hillBrakeCaption = "멈춘 뒤엔 뒤로"
    package static let hillPedalHint = "누르고 있기"

    /// 캔버스 보이스오버. 테트리스만 조작이 다르다(탭 = 시계 회전 · 이동은 액션 · 나머지는 진짜 버튼).
    package static func canvasAccessibility(_ kind: MiniGameKind) -> String {
        switch kind {
        case .timingBar, .flappy: return "\(kind.title) 게임 화면 — 탭해서 조작"
        case .tetris: return "\(kind.title) 게임 화면 — 탭해서 회전 · 이동은 액션으로"
        // 길건너는 테트리스와 달리 **직접 조작 트레잇을 그대로 둔다**(`allowsDirectInteraction` — 두 게임과 같은 쪽).
        // 쓸기·탭이 곧 게임이고 겨냥할 작은 과녁이 없기 때문이다. 그래서 보이스오버 방향 액션을 따로 내지 않고
        // 라벨이 조작 둘을 그대로 말한다.
        case .crossy: return "\(kind.title) 게임 화면 — 탭해서 앞으로 · 쓸어서 그 방향으로"
        // 언덕은 캔버스가 조작이 아니다(페달 둘이 따로 있다) — 탭은 카드에서만 뜻이 있다. 그래서 직접 조작 트레잇을 걸지 않고
        // 라벨이 페달을 가리킨다.
        case .hill: return "\(kind.title) 게임 화면 — 조작은 아래 페달"
        // 탱크는 눈 없이 놀 수 없다(설계서 §7.2) — 판 시작 · 깸 · 맞음만 읽고, 조작 띠가 안내 한 줄을 단다.
        case .tank: return "\(kind.title) 게임 화면 — \(GamesTankText.voiceOverNotice)"
        }
    }

    // MARK: 테트리스 조작(폰에서 처음 쓰는 줄)

    /// 버튼 줄 — 아이콘 아래 한 줄. 회전은 **방향을 나눈다**: 캔버스 탭이 시계, 버튼이 반시계다.
    /// 버튼까지 시계면 캔버스 탭과 완전히 겹쳐 자리 하나를 버리고 반시계가 폰에서 사라진다(설계 G).
    package static let tetrisHold = "홀드"
    /// 홀드 소진(조각당 1회) — 보이스오버 값. 버튼을 비활성으로 만들지 않으므로 목록에서 사라지지 않고 이 값만 붙는다.
    package static let tetrisHoldSpent = "이미 썼어요"
    package static let tetrisRotateCounterClockwise = "반시계"
    package static let tetrisHardDrop = "즉시 내리기"

    /// 보이스오버 이동 액션. **버튼이 없는 조작만** 여기 둔다 — 홀드·반시계·즉시 내리기는 이미 진짜 버튼이라
    /// 액션으로 또 내면 같은 동작이 목록에 두 번 선다.
    package static let tetrisMoveLeft = "왼쪽 한 칸"
    package static let tetrisMoveRight = "오른쪽 한 칸"
    package static let tetrisSoftDrop = "한 칸 내리기"

    /// 이동 액션 뒤 알림. 조각 자리는 **너무 빨리 바뀌어** `accessibilityValue` 에 둘 수 없다
    /// (L1 0.355초/칸 · L15 0.00082초/칸 — 값에 넣으면 보이스오버가 자기 말을 끝없이 끊는다).
    package static func tetrisColumnAnnouncement(_ column: Int) -> String { "\(column)열" }
    package static func tetrisDropAnnouncement(moved: Bool) -> String {
        moved ? "한 칸 내려갔어요" : "더 못 내려가요"
    }

    /// 캔버스 `accessibilityValue`(테트리스) — **느린 값만**이다. 조각·열·행을 넣으면 위 알림과 같은 이유로 무너진다.
    package static func tetrisValue(score: Int, level: Int, lines: Int) -> String {
        "\(score)점, 레벨 \(level), \(lines)줄"
    }
}

/// 게임 결과 덮개 문구(B14 · 새 디자인 4단계) — 덮개 접기 · 펼치기 · 아래 단추 줄 공통. 게임마다 다른 제목 · 까닭 · [다시] 글은 각 게임 문구 그대로.
package enum GamesResultText {
    package static let fold = "결과 접기"
    package static let foldHint = "판을 볼 수 있게 결과를 아래로 접어요"
    package static let expandHint = "결과를 다시 펼쳐요"
    package static let backToLobby = "로비로"
    package static func rubyAccessibility(_ text: String) -> String { "루비 \(text)" }
}

/// 오목 화면 문구 — 맥 `GomokuText` 를 옮긴 것(같은 문장). 폰에서 새로 쓴 줄은 `// 폰` 으로 표시했다.
package enum GomokuPhoneText {
    package static let title = "1:1 오목"
    package static let subtitle = "렌주룰 · 흑 선공 · 한 수 30초"
    package static let rulesButton = "규칙"
    package static let rulesTitle = "렌주 규칙"
    package static let close = "닫기"

    /// 한 수 제한(초)의 설계값. 링이 몇 초에서 가득 차는지만 정한다 — 실제 값은 스토어 `turnSeconds`(서버 로비)를 먼저 쓴다.
    package static let turnSeconds: Double = 30

    package static let lobbyTitle = "상대 고르기"
    package static let lobbyCaption = "근무 중이 아니어도 신청하고 받을 수 있어요"
    package static let emptyUsers = "지금 대결할 수 있는 사람이 없어요"
    package static let loadingUsers = "상대 목록을 불러오고 있어요"
    /// 폰: 맥은 연결 안내 한 문장(`GomokuNoticeText.checkConnection`)이지만, 폰은 절마다 "무엇을 못 불러왔나" + 공용 [다시 시도]로 말한다
    /// (`MobileLoadText` 규칙 — 탭마다 갈리던 실패 모양을 맞췄다).
    package static let usersLoadFailed = "상대 목록을 불러오지 못했어요"
    package static let reloadUsers = MobileLoadText.retry
    package static let challenge = "도전"
    package static let stakeTitle = "판돈"
    /// v0.3.64(2026-10-22 사용자 결정 "멀티 미니게임 수수료 다시 제거해줘"): 판돈 수수료가 없어졌다 — 이긴 사람은 2×판돈을 받는다.
    /// 맥 `GomokuText.stakeCaption` 과 같은 문장이다. 화면 어디에도 "수수료" 글자를 남기지 않는다(`GamesDuelFeeCopyTests`).
    package static let stakeCaption = "수락하는 순간 두 사람 모두 걸고, 이기면 판돈만큼 더 받아요"
    package static func stakePromptTitle(name: String) -> String { "\(name)님에게 신청" }
    package static let stakePromptCaption = "판돈을 고르세요"
    /// 0 판(그룹 모드 '판돈 없이')은 "판돈 없이" — "판돈 0 · 이기면 +0" 을 만들지 않는다(대결 묶음 인계 2-2).
    package static func stakePromptChosen(_ stake: Int) -> String { stake <= 0 ? DuelGroupText.stakeFree : "판돈 \(stakeLine(stake))" }
    package static func challengeWithStake(_ stake: Int) -> String { stake <= 0 ? "판돈 없이 도전하기" : "\(stake) 걸고 도전하기" }
    package static let stakeShortfall = "루비가 모자라요"
    package static let incomingTitle = "받은 신청"
    package static let outgoingTitle = "보낸 신청"
    package static let noIncoming = "받은 신청이 없어요"
    /// 폰: 받은함을 불러오지 못했다(빈 목록을 "없어요"로 말하지 않는다).
    package static let incomingLoadFailed = GamesText.inboxLoadFailed
    package static let loadingIncoming = "받은 신청을 불러오고 있어요"
    package static let accept = "수락"
    package static let decline = "거절"
    package static let cancel = "취소"

    package static let myTurn = "내 차례예요"
    package static let opponentTurn = "상대 차례예요"
    package static let blackPassed = "흑이 둘 곳이 없어 차례가 백으로 넘어갔어요"
    package static let resign = "기권"
    package static let resignConfirm = "기권하면 건 루비를 잃어요"
    /// 확인 시트 본문 — 되돌릴 수 없다는 것만 한 줄로.
    package static let resignConfirmMessage = "지금 기권하면 이 판은 상대가 이겨요."
    package static let resignNow = "기권하기"
    package static let keepPlaying = "계속 두기"

    package static let backToLobby = "로비로"
    package static let rematch = "같은 판돈으로 다시 신청"

    /// 폰: 호버가 없어 **첫 탭은 미리보기, 같은 칸을 한 번 더 누르면 둔다**(SPEC-ios §3.5).
    package static let placeHint = "같은 칸을 한 번 더 누르면 둬요"
    /// 폰: 서버 시계 규칙 안내 한 줄 — 앱을 나가도 차례 시간은 서버에서 흐른다.
    package static let clockRunsInBackground = "앱을 나가도 차례 시간은 흘러요"
    /// 폰: 나 카드의 이름(스토어는 상대만 들고 있다 — 맥 `GomokuPlayerFace.fallback` 과 같은 "나").
    package static let me = "나"
    /// 별명을 모르는 상대(탈퇴·익명화·옛 응답). 신고·차단 시트가 이름을 부를 때 쓰며, 차단 목록의 폴백("사용자")과 뜻이 같다.
    package static let opponentFallbackName = "상대"

    package static func record(_ record: GomokuRecord?) -> String {
        guard let record else { return "전적 —" }
        return "\(record.wins)승 \(record.losses)패 \(record.draws)무"
    }

    /// 상대 행 상태 칩. 우선순위: 대국 중 > 업데이트 필요 > 근무 중/근무 안 함.
    package static func status(for user: GomokuUser) -> String {
        if user.inMatch { return "대국 중" }
        if !user.isCapable { return "업데이트 필요" }
        return user.isWorking ? "근무 중" : "근무 안 함"
    }

    package static func reasonLabel(_ reason: GomokuForbiddenReason) -> String {
        switch reason {
        case .doubleThree: return "3-3 금수"
        case .doubleFour: return "4-4 금수"
        case .overline: return "장목 금수"
        case .budget: return "판정할 수 없는 자리"
        }
    }

    /// 상태줄(금수 자리를 눌렀을 때).
    package static func forbiddenStatus(_ reason: GomokuForbiddenReason) -> String {
        reason == .budget ? "판정할 수 없는 자리예요" : "\(reasonLabel(reason))라 둘 수 없어요"
    }

    /// "5 · 이기면 +5" — 꼬리 숫자는 **순이익**(`DuelFee.winnerNet` — v0.3.64 부터 수수료 0 이라 +판돈)이다. 결과 카드의 +N 과 같은 눈금.
    /// 0 → "판돈 없이"(`DuelGroupText.stakeLine`).
    package static func stakeLine(_ stake: Int) -> String { DuelGroupText.stakeLine(stake) }

    package static func stoneName(_ color: GomokuColor) -> String { color == .black ? "흑 · 먼저 둬요" : "백" }

    package static func remaining(_ seconds: Double) -> String { "\(Int(max(0, seconds).rounded(.up)))초" }

    package static func clockAccessibility(_ seconds: Double) -> String { "남은 시간 \(remaining(seconds))" }

    package static func outcomeTitle(_ outcome: GomokuOutcome?) -> String {
        switch outcome {
        case .won?: return "이겼어요!"
        case .lost?: return "졌어요"
        case .draw?: return "무승부"
        case nil: return "대국이 끝났어요"
        }
    }

    package static func endReason(_ reason: GomokuEndReason?, outcome: GomokuOutcome?) -> String {
        switch (reason, outcome) {
        case (.five?, .won?): return "5목을 완성했어요"
        case (.five?, _): return "상대가 5목을 완성했어요"
        case (.timeout?, .won?): return "상대의 시간이 다 됐어요"
        case (.timeout?, _): return "시간이 다 됐어요"
        case (.resign?, .won?): return "상대가 기권했어요"
        case (.resign?, _): return "기권했어요"
        case (.boardFull?, _): return "판이 가득 찼어요 · 건 루비는 돌려받아요"
        case (.abandoned?, _): return GomokuNoticeText.abandoned(outcome: outcome)
        case (nil, _): return ""
        }
    }

    /// 루비 변화(+10 / −10 / ±0).
    package static func rubyDelta(_ delta: Int) -> String {
        if delta > 0 { return "+\(delta)" }
        if delta < 0 { return "−\(-delta)" }
        return "±0"
    }

    package static func incomingTitle(name: String) -> String { "\(name)님의 신청" }
    package static func outgoingTitle(name: String) -> String { "\(name)님에게 신청했어요" }

    package static let chatTitle = "대화"
    package static let chatMute = "끄기"
    package static let chatUnmute = "켜기"
    package static let chatEmpty = "아직 나눈 말이 없어요"
    /// 폰: ↩ 로 보내는 안내는 키보드의 보내기 키가 말한다.
    package static let chatPlaceholder = "메시지 입력"
    package static let chatSend = "보내기"
    /// 글자 수는 상한 근처에서만(맥 `GomokuChatComposer.counterFromRatio` 0.8 — 100자 중 80자부터).
    package static let chatCounterFromRatio = 0.8

    // MARK: w15 재디자인(시안 B 08·09) — 폰에서 새로 쓴 줄

    package static let recordTitle = "전적"
    package static let myRubyTitle = "내 루비"
    package static func peopleCount(_ count: Int) -> String { "\(count)명" }
    package static func liveCount(_ count: Int) -> String { "\(count)판" }
    package static let inMatchButton = "대국 중"
    package static let needsUpdate = "앱 업데이트가 필요해요"
    /// " · 이기면 +5"(판돈 5 의 줄 꼬리 — 순이익, `DuelFee.winnerNet`).
    /// 0 판은 꼬리 없음("").
    package static func stakeGainSuffix(_ stake: Int) -> String { stake <= 0 ? "" : " · 이기면 +\(DuelFee.winnerNet(stake: stake))" }
    /// "이기면 +5" — 판돈 시트의 칸 아래 줄(앞 가운뎃점 없음 · 순이익). 체스 `ChessPhoneText.stakeGain` 과 같은 말.
    /// 0 판은 "" — 칸 아래 줄을 그리지 않는다.
    package static func stakeGain(_ stake: Int) -> String { stake <= 0 ? "" : "이기면 +\(DuelFee.winnerNet(stake: stake))" }
    /// "42초 남음"(받은 신청 머리 · 보낸 신청 부제).
    package static func remainingPhrase(_ seconds: Double) -> String { "\(remaining(seconds)) 남음" }
    /// "민트별 · 달토끼".
    package static func livePair(_ live: GomokuLiveMatch) -> String { live.a.displayName + " · " + live.b.displayName }

    /// 대결이 시작된 뒤 흐른 시간을 말로("35초째" · "1분 35초째" · "1시간 2분째").
    package static func elapsedPhrase(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        if total < 60 { return "\(total)초째" }
        if total < 3600 { return "\(total / 60)분 \(total % 60)초째" }
        return "\(total / 3600)시간 \((total % 3600) / 60)분째"
    }

    /// 상대 행 부제(칩 대신 회색 글 — 시안 B 08). 대국 중이면 누구와 두는지(로비의 대결 중 목록에서 찾는다).
    package static func opponentStatus(for user: GomokuUser, liveMatches: [GomokuLiveMatch]) -> String {
        // 〔GGL §6-1〕 그룹이 막은 사람이 먼저다(그 그룹에 있는 동안 늘 간다 — 이름 · 까닭은 말하지 않는다).
        if user.gameBlocked { return GameBlockText.lobbyUserBlocked }
        if user.inMatch {
            let partner = liveMatches.first { $0.a.id == user.id || $0.b.id == user.id }
                .map { $0.a.id == user.id ? $0.b.displayName : $0.a.displayName }
            return partner.map { "대국 중 · \($0)\(withParticle($0))" } ?? "대국 중"
        }
        if !user.isCapable { return needsUpdate }
        return user.isWorking ? "근무 중" : "근무 안 함"
    }

    /// 받침이 있으면 "과", 없으면(한글이 아니어도) "와" — "달토끼와" · "민트별과".
    package static func withParticle(_ name: String) -> String {
        guard let scalar = name.unicodeScalars.last, (0xAC00...0xD7A3).contains(scalar.value) else { return "와" }
        return (scalar.value - 0xAC00) % 28 == 0 ? "와" : "과"
    }

    package static func stoneShort(_ color: GomokuColor) -> String { color == .black ? "흑" : "백" }
    /// 상대 카드 부제 "백 · 근무 중".
    package static func playerSubtitle(color: GomokuColor, isWorking: Bool) -> String {
        stoneShort(color) + " · " + (isWorking ? "근무 중" : "근무 안 함")
    }
    /// 내 차례 부제 꼬리 — 미리보기 돌이 섰으면 그 칸("I8 한 번 더 누르면 둬요"), 아니면 규칙 한 줄.
    package static func myTurnHint(preview: GomokuPoint?) -> String {
        guard let preview else { return placeHint }
        return "\(preview.notation) 한 번 더 누르면 둬요"
    }
    /// 내 카드 부제(상대 차례) "흑 · 상대 차례예요".
    package static func myWaitingLine(color: GomokuColor) -> String { stoneShort(color) + " · " + opponentTurn }

    /// 대화 음소거 — 무엇을 끄는지 말한다(비평: '끄기'만으로는 소리인지 알림인지 모른다).
    package static let chatMuteAction = "대화 끄기"
    package static let chatUnmuteAction = "대화 켜기"
    package static let chatOpen = "대화 펼치기"
    package static let chatClose = "대화 접기"
    package static let chatWrite = "메시지 쓰기"
    package static let moreMenu = "더보기"
    package static func resultOpponent(_ name: String) -> String { "상대 · \(name)" }

    package static let liveTitle = "지금 대결 중"
    package static let noLiveMatches = "지금 대결 중인 사람이 없어요"
    /// 폰: 로비를 불러오지 못했다(대결 중 목록은 로비 응답에 실린다 — [다시 시도]는 바로 위 상대 고르기 절에 있다).
    package static let liveLoadFailed = "대결 중인 판을 불러오지 못했어요"

    /// 대결이 시작된 뒤 흐른 시간(m:ss).
    package static func elapsed(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    package static func autoPlacedCount(_ count: Int) -> String { "\(GomokuNoticeText.autoPlacedStone) \(count)개" }

    package static func more(_ count: Int) -> String { "외 \(count)건" }

    /// 칸 보이스오버(SPEC-ios §3.5 "H8, 비어 있음"). 사실만 말한다 — 둘 수 있는지는 금수·차례 줄이 말한다.
    package static func cellAccessibility(
        _ point: GomokuPoint, stone: GomokuColor?, isLastMove: Bool, isAuto: Bool,
        forbidden: GomokuForbiddenReason?, isPreview: Bool
    ) -> String {
        var parts = [point.notation]
        switch stone {
        case .black?: parts.append("흑돌")
        case .white?: parts.append("백돌")
        case nil:
            if isPreview {
                parts.append("미리보기 돌 · 한 번 더 누르면 둬요")
            } else if let forbidden {
                parts.append(reasonLabel(forbidden))
            } else {
                parts.append("비어 있음")
            }
        }
        if stone != nil, isLastMove { parts.append("마지막 수") }
        if stone != nil, isAuto { parts.append(GomokuNoticeText.autoPlacedStone) }
        return parts.joined(separator: ", ")
    }

    // MARK: AI 대국(1.0.1) — 맥 `GomokuText` 의 AI 절(docs/plan/gomoku-ai.md §5)을 그대로 옮겼다. 폰에서 새로 쓴 줄은 `// 폰`.

    package static let aiButton = "AI와 두기"
    package static let aiButtonHelp = "루비·전적 없이 AI와 연습해요"
    package static let aiPromptTitle = "AI와 두기"
    package static let aiPromptCaption = "돌 색을 고르면 바로 시작해요"
    /// 사용자 결정 둘(루비 안 걸기 · 기록 안 남기기)을 시작 전에 한 번, 대국 중에 한 번 더 말한다(맥과 같은 두 자리).
    package static let aiNoRecord = "루비·전적·순위에 남지 않아요"
    package static let aiPlayBlack = "흑 · 먼저 둬요"
    package static let aiPlayWhite = "백 · 나중에 둬요"
    package static let aiThinking = "AI가 생각 중이에요"
    package static let aiThinkingShort = "생각 중"
    package static let aiStakeChip = "AI 대국 · 기록 없음"
    /// 판 머리 칩: 난이도까지(예 "AI 대국 · 보통 · 기록 없음") — 맥 0.3.82 `GomokuText.aiStakeChip(_:)` 와 같은 글자(폰 1.0.18).
    package static func aiStakeChip(_ difficulty: GomokuAIDifficulty) -> String { "AI 대국 · \(aiDifficultyName(difficulty)) · 기록 없음" }
    /// 난이도 고르기(맥 0.3.82 과 같은 글자 — 대표 11-10 "몇수앞까지 계산할지에 제한"). 쉬움 2 · 보통 6 · 어려움(생각 시간이 허락하는 데까지).
    package static let aiDifficultyTitle = "난이도 · AI가 몇 수 앞까지 계산할지"
    package static func aiDifficultyName(_ difficulty: GomokuAIDifficulty) -> String {
        switch difficulty {
        case .easy: return "쉬움"
        case .normal: return "보통"
        case .hard: return "어려움"
        }
    }
    package static func aiDifficultyDepth(_ difficulty: GomokuAIDifficulty) -> String {
        if let plies = difficulty.lookahead { return "\(plies)수 앞까지" }
        return "끝까지 계산"
    }
    package static let aiResignConfirm = "기권하면 이 판은 AI가 이겨요"
    package static let aiRematch = "같은 색으로 다시 두기"
    package static let aiRematchHelp = "같은 돌 색으로 AI와 새 판을 시작해요"
    package static let aiOpponentLine = "상대 · AI"
    /// 폰: 맥 `aiInfoClock`("창을 닫거나 가리면 …")의 폰판 — 폰에는 창이 없고, 사람 시계가 멈추는 계기는 **화면을 떠남 · 앱을 나감**이다
    /// (`GamesStore` 가 둘을 코어의 창 숨김·가림으로 옮긴다). 1:1 의 `clockRunsInBackground`("앱을 나가도 차례 시간은 흘러요")와
    /// 정반대 사실이라 AI 판에서 그 줄을 그대로 두면 거짓말이 된다.
    package static let aiClockPauses = "화면을 떠나거나 앱을 나가면 내 시계가 멈춰요 · 한 수 30초가 지나면 자동으로 놓여요"

    /// AI 판 결과 이유. 1:1 문구는 루비("건 루비는 돌려받아요")·"상대"를 말해서 AI 판에는 쓰지 않는다(맥 `aiEndReason` 과 같은 표).
    package static func aiEndReason(_ reason: GomokuEndReason?, outcome: GomokuOutcome?) -> String {
        switch (reason, outcome) {
        case (.five?, .won?): return "5목을 완성했어요"
        case (.five?, _): return "AI가 5목을 완성했어요"
        case (.resign?, _): return "기권했어요"
        case (.boardFull?, _): return "판이 가득 찼어요"
        case (.abandoned?, _): return GomokuNoticeText.abandoned(outcome: outcome)
        case (.timeout?, _): return "시간이 다 됐어요"
        case (nil, _): return ""
        }
    }

    /// 판 전체 요약(보이스오버 머리).
    package static func boardAccessibility(_ match: GomokuMatchState, forbiddenCount: Int) -> String {
        var black = 0
        var white = 0
        for y in 0..<GomokuBoard.size {
            for x in 0..<GomokuBoard.size {
                guard let point = GomokuPoint(x: x, y: y) else { continue }
                switch match.board[point] {
                case .black?: black += 1
                case .white?: white += 1
                case nil: break
                }
            }
        }
        var parts = ["오목판", "흑 \(black)개", "백 \(white)개"]
        parts.append(match.lastMove.map { "마지막 수 \($0.notation)" } ?? "아직 둔 돌이 없어요")
        if match.isFinished {
            parts.append("대국이 끝났어요")
        } else {
            parts.append(match.turn == match.myColor ? myTurn : opponentTurn)
        }
        if forbiddenCount > 0 { parts.append("금수 자리 \(forbiddenCount)곳") }
        return parts.joined(separator: ", ")
    }
}
