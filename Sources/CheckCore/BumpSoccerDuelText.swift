import Foundation

// 아잉 박치기 축구 1:1 사용자 문구 — **한 곳**(창 · 배너 · 말풍선 · 메뉴바 점이 모두 여기서 읽는다).
// 상태 문구는 계약 §3 표 · 끝 사유는 `BumpSoccerNoticeText.endReason`(RULES §2.13). 진단 어휘(세션 · 서버 · RPC)는 쓰지 않는다.
// 15바이트 이하 한글 리터럴은 Release 에서 사라질 수 있어(메모 short-korean-literals) 바이트 검사 시험에는 긴 글만 쓴다.

package nonisolated enum BumpSoccerDuelText {
    /// 사이드바 · 미니게임 목록의 짧은 이름(S1 — 언덕 '언덕 드라이브' 와 같은 꼴). 16바이트.
    package static let shortName = "박치기 축구"
    package static let title = "1:1 박치기 축구"
    package static let someone = "사용자"
    package static let oneOnOne = "1:1"
    /// 1:1 본판 규칙 한 줄(판 행이 없을 때 — 로비). 판이 서 있으면 판 행 규칙으로 `BumpSoccerNoticeText.rulesLine` 을 부른다(12-08).
    package static let tagline = BumpSoccerNoticeText.rulesLine(.duel)

    // 로비
    package static let duelHeading = "1:1 대결"
    package static let peopleHeading = "신청할 사람"
    package static let noPeople = "지금 신청할 수 있는 사람이 없어요"
    package static let incomingHeading = "받은 신청"
    package static let outgoingHeading = "보낸 신청"
    package static let rankingHeading = "순위"
    package static let recordHeading = "내 전적"
    package static let stakeHeading = "판돈"
    package static let noStake = "판돈 없이"
    package static func stake(_ ruby: Int) -> String { ruby == 0 ? noStake : "\(ruby)루비" }
    package static let challenge = "신청"
    package static let accept = "수락"
    package static let decline = "거절"
    package static let cancel = "취소"
    package static let working = "근무 중"
    package static let inMatch = "대결 중"
    package static let focused = "집중 중"
    package static let outdated = "업데이트 전"
    /// 로비 사람 줄 — 그룹이 막은 사람(그룹 이름 없음 · 계약 §14 · GGL §6-1 — 공용 글표 '이 게임 못 함' 그대로, 다른 게임 로비와 같은 글).
    package static let cannotPlay = GameBlockText.lobbyUserBlocked
    package static func waitingFor(_ name: String) -> String { "\(name)님의 대답을 기다려요" }
    package static func record(wins: Int, losses: Int, draws: Int) -> String { "\(wins)승 \(losses)패 \(draws)무" }

    // 준비 · 느린 연결 · 카운트다운
    package static let connecting = "상대와 연결을 재는 중…"
    package static let waitingReady = "상대 준비를 기다려요"
    package static let slowTitle = "연결이 느려요"
    package static let slowBody = "판이 둔하거나 무효가 될 수 있어요 · 그래도 할까요?"
    package static let slowContinue = "계속"
    package static let slowQuit = "그만두기"
    package static let slowOpponentPicking = "상대가 고르는 중"
    package static let slowOpponentContinued = "계속을 눌렀어요"
    package static let slowOpponentQuit = "그만두기를 눌렀어요"
    package static let slowMineContinued = "계속을 눌렀어요 · 상대를 기다려요"
    package static func slowDeadline(_ seconds: Int) -> String { "\(max(0, seconds))초 안에 골라 주세요" }
    package static func slowRTT(_ ms: Int64) -> String { "왕복 \(ms)ms" }
    /// 핑 메아리가 한 번도 없었을 때(준비 왕복 = `LockstepPinger.fallbackRTTMs` — 잰 값이 아니다) 느린 연결 카드의 왕복 자리 글.
    package static let slowNoEcho = "응답이 없어요"
    /// 느린 연결 카드 머리 오른쪽 글(12-08) — 잰 왕복이 있을 때만 'ms'. 서버 `slow_link.rtt_ms` 는 두 준비 왕복 중 큰 값이라 어느 한
    /// 쪽이라도 메아리를 못 받았으면 8000 이다 → '응답이 없어요'('왕복 8000ms' 는 잰 적 없는 숫자다). 값이 없으면 nil(안 그린다).
    package static func slowRTTLine(_ ms: Int64?) -> String? {
        guard let ms else { return nil }
        return ms == LockstepPinger.fallbackRTTMs ? slowNoEcho : slowRTT(ms)
    }
    package static let getReady = "곧 시작해요"
    /// 세션 전 기다림 카드 한 줄(판 화면 가운데). 내 최종 보고가 서버에 있는데 세션이 없으면(그 뒤 앱을 다시 켬) 판은 내 쪽에서
    /// 끝났고 결과만 기다린다 — '곧 시작해요'가 아니다. 판 도중 다시 켠 앱이 `lost_state` 기권 답을 기다리는 동안도 같다(12-08 —
    /// 기권 답이 `final_sent` 면 위 갈래로 이어진다 · 세 기기 같은 글).
    package static func waitingLine(_ match: BumpSoccerDuelMatch?) -> String {
        guard let match else { return connecting }
        if match.otherDevice { return otherDevice }
        if awaitsResult(match) { return resultChecking }
        if match.startAtServerMs != nil { return getReady }
        return match.meReady ? waitingReady : connecting
    }
    /// 최종 보고 뒤 결과를 기다리는 카드의 아랫줄(위 '결과 확인 중…' 밑).
    package static let resultSoon = "판이 끝났어요 · 결과가 곧 나와요"
    /// 기다림 카드 아랫줄 — 판이 시작된다는 말은 결과를 기다리는 판에는 틀린 말이다.
    package static func waitingSubline(_ match: BumpSoccerDuelMatch?) -> String? {
        guard let match else { return nil }
        return awaitsResult(match) ? resultSoon : matchStarted(match.opponentName)
    }
    /// 판은 내 쪽에서 끝났고 결과만 기다린다 — 내 최종 보고가 서버에 있음 · 다시 켠 앱이 `lost_state` 기권을 냄(답 전).
    package static func awaitsResult(_ match: BumpSoccerDuelMatch) -> Bool { match.meFinalSent || match.lostStateResignSent }

    // 판
    package static let me = "나"
    package static let opponentHeading = "상대"
    package static let resign = "기권"
    package static let resignConfirm = "기권하면 이 판은 져요 · 기권할까요?"
    package static let backToLobby = "로비로"
    package static let rematch = "다시 신청"
    package static let curtainOpponent = "상대 연결을 기다리는 중"
    package static let curtainMine = "연결이 끊겼어요 · 다시 잇는 중"
    /// 가림막 머리 줄 — 숫자 N 은 바로 아래 큰 글자로 따로 보인다(머리 줄에 또 적지 않는다).
    package static func curtainTitle(mine: Bool) -> String { mine ? curtainMine : curtainOpponent }
    package static let curtainBudget = "한 판에 합쳐 15초까지 기다려요"
    package static let curtainHint = "잠깐 기다려요"
    package static let judging = "판정 중…"
    package static let resultChecking = "결과 확인 중…"
    package static let resumed = "다시 시작"
    package static let controlsLine = "← → 이동 · ↑ 점프 · 스페이스 차기"
    /// 상대 카드 작은 글자 — 상대 기기(RULES §2.10 '상대 기기 표시는 처음부터'). 모르는 기기 · 아직 모르면 nil(글자 없음).
    /// 판 머리 칩('1:1 · 판돈 없이') · 캔버스 칩('1:1')과 같은 글을 세 번 쓰지 않는다(12-07 K5).
    package static func platformBadge(_ platform: String?) -> String? {
        switch platform?.lowercased() {
        case "mac": return "맥"
        case "ios": return "아이폰"
        case "android": return "안드로이드"
        case "windows": return "윈도우"
        default: return nil
        }
    }
    /// 점수를 모를 때(내 최종 보고 뒤 다시 켠 앱 — 세션이 없다) 점수판 · 시계 · 옆 카드 골 자리 글(12-07 K5: '0:0 · 1:00' 대신).
    package static let unknownScore = "—"
    /// 시작 연출 아래 띠 글(연습 '살구 아잉 · 보통' 자리).
    package static func introCaption(_ opponentName: String) -> String { "\(displayName(opponentName))님과 1:1" }

    // 결과
    package static let voidHeadline = "무효"
    package static func rubyDelta(_ delta: Int) -> String { delta > 0 ? "+\(delta)루비" : (delta < 0 ? "\(delta)루비" : "") }
    package static let recordFootnote = "1:1 · 전적에 남아요"
    /// 판돈 0 판의 결과 루비 줄(RULES §3.1 '판돈 없는 판이에요').
    package static let noStakeResult = "판돈 없는 판이에요"
    /// 결과 카드 아랫줄 — 까닭 줄(RULES §6 끝 문구)과 겹치지 않게. 무효의 '전적에 남지 않아요'는 판돈 0 이면 까닭 줄이 이미 말한다.
    ///  · 정산(판돈 0): '판돈 없는 판 · 전적에 남아요' · 정산(루비 오감): '+10루비 · 1:1 · 전적에 남아요' · 판돈 비김: '1:1 · 전적에 남아요'
    ///  · 무효(판돈 0): '판돈 없는 판이에요' · 무효(판돈 있음 — 까닭 줄은 '돌려받았어요'): '전적에 남지 않아요'
    package static func resultFootnote(isVoid: Bool, stake: Int, delta: Int) -> String {
        if isVoid { return stake == 0 ? noStakeResult : BumpSoccerNoticeText.voidFreeTail }
        if delta != 0 { return rubyDelta(delta) + " · " + recordFootnote }
        return stake == 0 ? "판돈 없는 판 · 전적에 남아요" : recordFootnote
    }
    /// 결과 카드 점수 밑 상대 이름표(연습은 '컴퓨터').
    package static let opponentShort = "상대"

    // 창 밖(메뉴바 점 · 배너 · 말풍선)
    package static var dotReason: String { "\(BumpSoccerNoticeText.gameName) 1:1 신청" }
    package static func bannerTitle(name: String?) -> String { "\(displayName(name))님이 박치기 축구 1:1을 신청했어요" }
    package static func bannerSubtitle(stake: Int) -> String { "\(oneOnOne) · \(stake == 0 ? noStake : "판돈 \(stake)루비")" }
    package static func matchStarted(_ name: String) -> String { "\(name)님과 박치기 축구가 시작돼요" }
    package static let sidebarHelp = "1:1 박치기 축구 · 컴퓨터와 연습도 돼요"
    package static func displayName(_ name: String?) -> String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? someone : trimmed
    }

    // 상태값(계약 §3 표 그대로)
    package static let checkConnection = "연결을 확인해 주세요"
    package static let updateRequired = "앱을 업데이트해 주세요"
    package static let otherDevice = "다른 기기에서 대결 중이에요"
    /// 〔GGL v1 이름 `target_game_blocked` — v2 서버는 보내지 않는다〕 와도 `game_blocked` 와 같은 글(공용 글표 그대로).
    package static let targetGameBlocked = GameBlockText.targetBlocked
    package static let serverBusy = "지금 대결하는 사람이 많아요 · 잠시 뒤 다시 해 주세요"

    /// 상태 → 화면 한 줄. nil = 띄울 글 없음. 〔GGL §4-1〕 `game_blocked` 는 공용 이름 없는 글(`GameBlockText.blockedFallback`) —
    /// 스토어 · 대기방이 `GameBlockHook` 으로 내 그룹 이름 붙은 까닭으로 바꾸고 `team_mine` 을 다시 읽는다.
    package static func status(_ status: BumpSoccerDuelStatus) -> String? {
        switch status {
        case .ok, .stale, .notActive, .notFound, .finalSent, .unknown: return nil
        case .notSignedIn: return "다시 로그인해 주세요"
        case .suspended: return "이용이 제한된 계정이에요"
        case .unsupportedClient: return updateRequired
        case .updateRequired: return "앱을 업데이트해야 할 수 있어요"
        case .targetOutdated: return "상대 앱이 아직 업데이트 전이에요"
        case .invalid: return "지금은 신청할 수 없어요"
        case .blackout: return "조용한 시간에는 신청할 수 없어요"
        case .targetFocused: return "상대가 집중 중이에요"
        case .disputeHold: return "최근 무효가 된 판이 많아 7일 동안 판돈 대결을 할 수 없어요 · 판돈 없는 판은 돼요"
        case .pairHold: return "이 상대와는 7일 동안 판돈 대결을 할 수 없어요"
        case .gameBlocked: return GameBlockText.blockedFallback
        case .targetGameBlocked: return targetGameBlocked
        // 〔게임 스위치〕 서버가 이 게임을 껐다(만들기 · 초대 · 신청 · 수락 · 들어가기 · 시작) — 한 줄 안내 + 스위치 다시 읽기(스토어 고리).
        case .gameOff: return GameSwitchText.off
        case .serverBusy: return serverBusy
        case .busy, .targetBusy: return "지금 다른 판 중이에요"
        case .alreadyPending: return "보낸 신청이 있어요"
        case .insufficient: return "루비가 모자라요"
        case .notPending: return "이미 끝난 신청이에요"
        case .expired: return "신청 시간이 지났어요"
        case .otherDevice: return otherDevice
        }
    }

    /// 대기방 참가 실패(`room_gone` + `reason`, 계약 §9). `host_…` 이면 방이 닫혔다(nil — 공용 '방이 닫혔어요'),
    /// 그 밖은 축구 몫 거절이라 방은 그대로 열려 있고 §3 문구를 띄운다.
    package static func roomGoneReason(_ reason: String?) -> String? {
        guard let reason, !reason.isEmpty, !reason.hasPrefix("host_") else { return nil }
        let status = BumpSoccerDuelStatus(rawValue: reason) ?? .unknown
        return self.status(status)
    }

    /// 방 참가 실패가 '방이 닫힘'인가(`host_…` 또는 사유 없음).
    package static func roomGoneClosesRoom(_ reason: String?) -> Bool {
        guard let reason, !reason.isEmpty else { return true }
        return reason.hasPrefix("host_")
    }
}
