import Foundation

// 아잉 언덕 드라이브 1:1 사용자 문구 — **한 곳**(창 · 배너 · 말풍선 · 메뉴바 점이 모두 여기서 읽는다).
// 규칙 글은 설계서 §9 · 대표 결정 #d_BUsrA9tavC4Q(추천대로): 같은 길 동시 출발 · 1,000 m 먼저 또는 3분 뒤 더 멀리 ·
// 넘어지면 3초 쉬고 조금 뒤에서 다시 · 커피가 떨어지면 내 판은 거기서 끝.

package nonisolated enum HillDuelNoticeText {
    package static let title = "1:1 언덕 드라이브"
    package static let gameName = "아잉 언덕 드라이브"
    package static let tagline = "같은 길 동시 출발 · 1,000 m에 먼저 닿으면 이겨요"
    package static let sidebarHelp = "같은 길을 동시에 달리는 1:1 언덕 드라이브 창을 열어요"
    package static let someone = "사용자"

    // 로비
    package static let peopleHeading = "신청할 사람"
    package static let noPeople = "지금 신청할 수 있는 사람이 없어요"
    package static let incomingHeading = "받은 신청"
    package static let outgoingHeading = "보낸 신청"
    package static let rankingHeading = "순위"
    package static let rankingEmpty = "아직 순위가 없어요"
    package static let rankingRule = "승점 = 이긴 판 − 진 판"
    package static let howToHeading = "이기는 법"
    package static let howTo = "같은 길을 동시에 출발해요. 1,000 m에 먼저 닿거나, 3분이 지났을 때 더 멀리 간 사람이 이겨요. 상대 차는 반투명 유령으로 보여요."
    package static let stakeHeading = "판돈"
    package static let noStake = "판돈 없이"
    package static func stake(_ ruby: Int) -> String { ruby == 0 ? noStake : "\(ruby)루비" }
    package static let challenge = "신청"
    package static let accept = "수락"
    package static let decline = "거절"
    package static let cancel = "취소"
    package static let working = "근무 중"
    package static let inMatch = "대결 중"
    package static let focused = "집중 모드"
    package static let outdated = "앱 업데이트 필요"
    package static func waitingFor(_ name: String) -> String { "\(name)님의 대답을 기다려요" }
    package static func expiresIn(_ seconds: Int) -> String { "\(max(0, seconds))초 남음" }
    /// 받은 신청 카드(로비 · 폰 결과 화면 다시 하기 자리)의 제목 — '구름빵님의 신청'. 세 기기 같은 글(12-07 결정 H1 · 아이폰 글이 기준).
    package static func incomingTitle(_ name: String?) -> String { "\(displayName(name))님의 신청" }
    /// 판돈 한 줄 — '판돈 5루비 · 이기면 +5', 판돈 없는 신청은 '판돈 없이'(다른 대결 게임과 같은 낱말). 받은 신청 카드 · 보낸 신청 줄 ·
    /// 창 밖 신청 글이 모두 이 한 줄이다(세 기기 같은 글 — 아이폰 글이 기준, 12-07 결정 H5 · H6 · H7).
    package static func stakeLine(_ stake: Int) -> String { stake > 0 ? "판돈 \(stake)루비 · 이기면 +\(stake)" : noStake }
    /// 신청 카드 · 줄의 둘째 줄 — 판돈 한 줄 + ' · 42초 남음'(만료 시각 · 서버 지금은 서버 ms). 받은 신청 카드 · 보낸 신청 줄이 같이 쓴다
    /// (판돈 없는 신청은 '판돈 없이 · 42초 남음' — 12-07 결정 H5). 만료 시각을 모르면 판돈 한 줄만.
    package static func inviteDetail(stake: Int, expiresAtMs: Double?, serverNowMs: Double) -> String {
        guard let expiresAtMs else { return stakeLine(stake) }
        return stakeLine(stake) + " · " + expiresIn(Int(((expiresAtMs - serverNowMs) / 1000).rounded(.up)))
    }
    package static func record(wins: Int, losses: Int, draws: Int) -> String { "\(wins)승 \(losses)패 \(draws)무" }

    // 판
    package static func stakeChip(_ stake: Int) -> String { stake == 0 ? noStake : "판돈 \(stake) · 이기면 +\(stake)" }
    package static let me = "나"
    package static let opponentHeading = "상대"
    package static let resign = "기권"
    package static let backToLobby = "로비로"
    package static let waitingReady = "상대를 기다려요"
    package static let getReady = "곧 출발해요"
    /// 준비 기다림 겹의 제목 — 같은 계정 다른 기기가 두는 판이면 '다른 기기에서 이 판을 하고 있어요'.
    package static func waitingTitle(otherDevice: Bool) -> String { otherDevice ? self.otherDevice : waitingReady }
    /// 준비 기다림 겹의 부제. 다른 기기 판은 **없다**(nil — 12-07 결정 H2 · 아이폰 7cc8be12): 이 기기엔 엔진이 없어 판 내내 이 겹이라
    /// '곧 출발해요'는 이미 달리는 판에도 붙는 거짓말이 된다.
    package static func waitingSubtitle(otherDevice: Bool) -> String? { otherDevice ? nil : getReady }
    package static let go = "출발!"
    package static let judging = "판정 중…"
    package static let connectionTrouble = "연결 확인 중"
    package static let crashPause = "3초 쉬고 조금 뒤에서 다시 출발해요"
    package static func respawnIn(_ seconds: Int) -> String { "\(max(1, seconds))초 뒤 다시 출발" }
    package static let outOfCoffee = "커피가 떨어졌어요 · 내 판은 여기까지"
    package static let finishedLine = "결승! 상대를 기다려요"
    package static let timeUpLine = "3분 끝! 판정을 기다려요"
    /// 출발 30초가 지난 판에서 앱을 다시 켜면 그 판은 다시 켠 자리(서버 거리 그대로)에서 끝난다 — 끝 알약 · 결과 까닭이 '커피가 떨어졌어요'
    /// 대신 이 글(12-07 결정 G2 · 세 기기 같은 글). 규칙은 그대로다(다시 켠 엔진은 출발선부터라 이어 붙일 수 없다).
    package static let relaunchStopped = "앱을 다시 켜서 이 판은 여기서 멈췄어요"
    /// 내 판이 끝나 판정을 기다리는 알약의 큰 줄(맥 판 그림 · 폰 글자 겹이 같이 읽는다). `stoppedByRelaunch` = 한 장의 같은 이름 칸.
    package static func endLine(_ status: HillGame.DuelStatus, stoppedByRelaunch: Bool = false) -> String {
        switch status {
        case .finished: finishedLine
        case .outOfCoffee: stoppedByRelaunch ? relaunchStopped : outOfCoffee
        case .running, .respawning: timeUpLine
        }
    }
    /// 한 장의 끝 알약 큰 줄(맥 판 그림 · 폰 글자 겹이 **이것 하나**를 읽는다). 3분이 지나 판정을 기다리는 사이 다시 켠 앱
    /// (`relaunchedAfterTimeUp`)은 다시 켠 엔진이 따라잡다 커피가 떨어져도 '다시 켬' · 커피 글이 아니라 3분 끝 글(12-07 결정 H4 —
    /// 내 판은 다시 켜기 전에 3분으로 끝났다).
    package static func endLine(_ shot: HillDuelSnapshot) -> String {
        if shot.relaunchedAfterTimeUp { return timeUpLine }
        return endLine(shot.myStatus, stoppedByRelaunch: shot.stoppedByRelaunch)
    }
    package static func meters(_ m: Int) -> String { "\(m.formatted(.number.grouping(.automatic))) m" }
    package static func remaining(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "남은 시간 \(s / 60):\(String(format: "%02d", s % 60))"
    }
    package static func gap(_ meters: Int) -> String {
        meters == 0 ? "나란히" : (meters > 0 ? "\(meters) m 앞" : "\(-meters) m 뒤")
    }
    package static let statRunning = "달리는 중"
    package static let statCrashed = "넘어짐 · 쉬는 중"
    package static let statOut = "커피 끝"
    package static let statGoal = "결승"
    package static func opponentStatus(_ status: HillGame.DuelStatus?, gap: Int?) -> String {
        let head: String
        switch status {
        case .respawning: head = statCrashed
        case .outOfCoffee: head = statOut
        case .finished: head = statGoal
        case .running, nil: head = statRunning
        }
        guard let gap, status == .running || status == nil else { return head }
        // gap 은 '나 − 상대' — 상대 쪽에서 읽으면 부호가 뒤집힌다.
        return "\(head) · \(HillDuelNoticeText.gap(-gap))"
    }
    /// 유령 이름표 옆 칩 — 상대 판이 끝났을 때만(결승 · 커피 끝). 끝난 뒤 방송이 멎어도 유령은 마지막 자리에 서고 이 칩이 까닭을 말한다
    /// ('연결 확인 중'이 아니다 — 12-07 검토 F1). 달림 · 넘어짐 · 모름은 nil.
    package static func ghostChip(_ status: HillGame.DuelStatus?) -> String? {
        switch status {
        case .finished?: return statGoal
        case .outOfCoffee?: return statOut
        case .running?, .respawning?, nil: return nil
        }
    }
    /// 끝난 판의 상대 줄 — 굳은 거리(달리는 중 · 넘어짐 같은 마지막 방송 상태는 끝난 판에 맞지 않는다).
    package static func opponentFinal(_ m: Int) -> String { "끝 · \(meters(m))" }
    package static let crashesHeading = "넘어진 횟수"
    package static let winRuleGoal = "1,000 m 먼저"
    package static let winRuleTime = "3분이 지나면 더 멀리 간 사람"
    package static let controlsLine = "→ · D 가속 · ← · A 브레이크"
    package static let controlsNote = "넘어지면 3초 쉬고 조금 뒤에서 다시 출발"

    // 결과
    package static let won = "이겼어요!"
    package static let lost = "졌어요"
    package static let drew = "비겼어요"
    /// 결과 카드의 끝난 까닭. `stoppedByRelaunch`(한 장의 같은 이름 칸 — 다시 켠 자리에서 멈춘 내 판)면 커피 까닭(`fuel`)은
    /// '커피가 떨어졌어요' 대신 `relaunchStopped`(12-07 결정 G2). 다른 까닭(결승 · 3분 · 기권 …)은 커피를 말하지 않아 그대로다.
    package static func reasonText(_ reason: HillDuelEndReason, won: Bool?, stoppedByRelaunch: Bool = false) -> String {
        switch reason {
        case .goal: return won == false ? "상대가 먼저 결승에 닿았어요" : (won == nil ? "둘이 같이 결승에 닿았어요" : "먼저 결승에 닿았어요")
        case .time: return won == nil ? "3분이 끝났어요 · 같은 거리" : "3분이 끝났어요 · 더 멀리 간 쪽이 이겨요"
        case .fuel:
            if stoppedByRelaunch { return relaunchStopped }
            return won == nil ? "둘 다 커피가 떨어졌어요 · 같은 거리" : "둘 다 커피가 떨어져 더 멀리 간 쪽이 이겨요"
        case .resign: return won == true ? "상대가 기권했어요" : "기권했어요"
        case .disconnect: return won == true ? "상대 연결이 끊겼어요" : "연결이 오래 끊겨 판이 끝났어요"
        case .abandoned: return "상대가 떠났어요"
        case .noShow: return "제때 준비하지 않아 판이 서지 않았어요(루비는 돌려받아요)"
        case .void: return "판이 무효가 됐어요(루비는 돌려받아요)"
        case .unknown: return ""
        }
    }
    package static func rubyDelta(_ delta: Int) -> String { delta > 0 ? "+\(delta)루비" : (delta < 0 ? "\(delta)루비" : "") }

    // 창 밖(맥 팝오버 배너 · 메뉴바 점 · 말풍선 · 폰 게임 탭 칩 · 알림) — 게임 화면 밖이라 **게임 이름이 든** 글(12-07 결정 H6).
    // 아이폰 받은 신청 카드 글이 기준이다: 제목 '구름빵님의 신청'에 게임 이름(`title` — 아이폰 게임 탭 카드 이름과 같다)을 넣고,
    // 둘째 줄은 판돈 한 줄(`stakeLine`). 남은 초는 넣지 않는다 — 창 밖 글은 1초마다 다시 쓰지 않는다(알림 · 말풍선은 한 번 쓴 글).
    /// 메뉴바 점 보이스오버 사유 · 말풍선 마지막 접기 — '1:1 언덕 드라이브 신청'(길건너 · 알까기 점 사유와 같은 꼴).
    package static var dotReason: String { "\(title) 신청" }
    /// 창 밖 받은 신청 제목 — '구름빵님의 1:1 언덕 드라이브 신청'.
    package static func inviteTitle(name: String?) -> String { "\(displayName(name))님의 \(title) 신청" }
    /// 창 밖 받은 신청 둘째 줄 — '판돈 5루비 · 이기면 +5' · 판돈 없으면 '판돈 없이'.
    package static func inviteSubtitle(stake: Int) -> String { stakeLine(stake) }
    package static func displayName(_ name: String?) -> String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? someone : trimmed
    }
    package static func matchStarted(_ name: String) -> String { "\(name)님과 언덕 드라이브가 시작돼요" }

    // 상태값
    package static let checkConnection = "연결을 확인해 주세요"
    package static let updateRequired = "이 앱으로는 아직 1:1 언덕 드라이브를 할 수 없어요"
    package static let versionMismatch = "길 판이 달라요 · 앱을 업데이트해 주세요"
    package static let otherDevice = "다른 기기에서 이 판을 하고 있어요"

    package static func status(_ status: HillDuelRPCStatus) -> String? {
        switch status {
        case .ok, .stale, .unknown: return nil
        case .notSignedIn: return "로그인이 필요해요"
        case .suspended: return DuelGroupText.suspended
        case .unsupportedClient: return updateRequired
        case .versionMismatch: return versionMismatch
        case .invalid: return "신청할 수 없는 상대예요"
        case .blackout: return "지금은 신청을 보낼 수 없는 시간이에요"
        case .targetFocused: return "상대가 집중 모드예요"
        case .targetOutdated: return "상대 앱이 아직 1:1 언덕 드라이브를 몰라요"
        case .busy: return "지금 다른 대결 중이에요"
        case .targetBusy: return "상대가 다른 대결 중이에요"
        case .alreadyPending: return "이미 보낸 신청이 있어요"
        case .insufficient: return "루비가 모자라요"
        case .notFound: return "없는 신청이에요"
        case .notPending: return "이미 끝난 신청이에요"
        case .expired: return "신청이 만료됐어요"
        case .notActive: return "이미 끝난 판이에요"
        case .otherDevice: return otherDevice
        // 〔GGL v2〕 같은 그룹 사람끼리라 못 함(그룹 이름 붙은 글은 스토어가 GameBlockHook 으로 바꾼다) · 옛 이름 target_game_blocked 도 같은 글.
        case .gameBlocked: return GameBlockText.blockedFallback
        case .targetGameBlocked: return GameBlockText.targetBlocked
        // 〔게임 스위치〕 서버가 이 게임을 껐다(만들기 · 초대 · 신청 · 수락 · 들어가기 · 시작) — 한 줄 안내 + 스위치 다시 읽기(스토어 고리).
        case .gameOff: return GameSwitchText.off
        }
    }
}
