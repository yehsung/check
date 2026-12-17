import Foundation

// MARK: - 제출 인편 (맥 v0.3.39 → 폰 1.0.16 에 코어로 옮겼다)
//
// 끝난 판의 점수는 어떤 경우에도 그 자리에서 사라지지 않는다 — 까닭과 사고 기록은 맥 `WorkTimerStoreMiniGame` 머리 주석에 있다.
// 여기 있는 것은 **두 플랫폼이 같아야 하는 규칙뿐**이다: 인편 한 건의 모양(영속 형식) · status 분류 · 백오프 · 다음에 할 일 판정.
// 왕복·영속·문구는 각자의 스토어(맥 `WorkTimerStore` · 폰 `GamesMiniGameHub`)가 맡는다.
//
// ★ 불변식: **그 게임의 인편이 살아 있는 동안 그 게임의 `start_round` 는 나가지 않는다.** 서버가 (사용자, 게임)당 미사용 토큰을
//   한 행만 두고 갈아 끼우므로, 순서가 뒤집히면 인편의 점수가 `no_token` 으로 죽는다. 토큰을 기다리는 인편(`token == nil`)에
//   받아 주는 요청만이 예외다 — 그 게임에 살아 있는 토큰이 없을 때만 나간다(`nextStep`).
//
// 〔12-18 · 오래 끊긴 뒤 사라진 점수〕 대표 테트리스 446,568점이 서버가 4시간 멈춘 사이 30분 수명에 걸려 버려졌다
//   (인계 `.claude/minigame-offline-1218/HANDOFF-minigame-offline-submit.md`). 그래서 수명을 둘로 가른다 — 서버는 그대로다.
//   · **인편의 수명 = 판이 끝난 KST 날의 끝(자정)** — `deadline` · `MiniGameSubmitRules.pendingDeadline`. 서버는 받은 날(오늘 KST)에
//     적으므로 자정을 넘기면 다른 날 순위표에 들어간다. 그 약속만 지키고, 그 안에서는 끊김이 아무리 길어도 버리지 않는다.
//   · **토큰의 수명 = 30분**(서버 `minigame_round_ttl()`) — 늙은 토큰은 인편을 죽이지 않고 **토큰만 버린다**(`dropStaleToken`).
//     토큰을 기다리는 인편이 되어 다시 이어지면 새 토큰을 받아 올린다(서버 시간 하한은 새 토큰부터 다시 잰다 — 방어는 그대로).
//   · 둘을 한 번에 적용하는 문은 `ageOut(at:)` 하나다(맥 · 아이폰이 같은 함수를 부른다).
//   · 그 뒤 검토(같은 날)로 넷을 더했다 — 보내기 바로 직전 자정 확인(`ensureSendable` · 갱신 뒤 재시도 포함) · 자정 30초 전 마지막
//     재시도(`retryDueAt`) · 토큰을 1분 일찍 늙었다고 봄(`tokenStaleAge`) · 새 토큰을 받으면 백오프 단계 0(`adopt`).

/// 아직 서버가 받았다고 확인해 주지 않은 끝난 판 한 건 — **제출 인편**. 영속하므로 타입이다.
package struct MiniGamePendingSubmit: Codable, Equatable, Identifiable {
    package let id: UUID
    package let kind: MiniGameKind
    package let score: Int
    /// 이 판의 토큰. nil 이면 **토큰을 기다리는 인편**이다 — 판이 끝난 순간 토큰이 없었다(왕복이 늦었거나 못 받았다).
    /// 왕복 중이던 응답이나 새 요청이 채운다(`adopt(token:at:)`).
    package var token: String?
    /// 그 토큰을 받은 시각(서버 `started_at` 의 로컬 거울). 수명 판정에 쓴다.
    package var tokenIssuedAt: Date?
    /// 판이 끝난 시각. 토큰이 없는 인편의 수명은 여기서 센다.
    package let recordedAt: Date
    /// 지금까지 실패한 횟수(백오프 단계). 영속한다 — 재시작이 백오프를 0 으로 되돌리지 않게.
    package var attempts: Int
    /// 이 시각 전에는 다시 보내지 않는다(백오프). 영속하지 않는다 — 재시작은 그 자체가 재시도 방아쇠다.
    package var nextRetryAt: Date? = nil
    /// 모르는 status 를 받았다 — **방아쇠**(깨어남·재활성화·창 열기·판 시작·판 끝)가 올 때까지 붙든다. 타이머도 제출 꼬리의
    /// 밀기도 이 인편을 건드리지 않는다(이해 못 한 거절을 두드리지 않는다). 영속하지 않는다 — 재시작은 방아쇠다.
    package var heldUntilTrigger: Bool = false
    /// `no_token` 을 받아 **토큰을 기다리는 인편으로 한 번 되돌렸다.** 영속한다 — 재시작이 이 기회를 새로 주면 안 된다.
    ///
    /// 왜 한 번인가: `no_token` 은 우리가 든 토큰을 서버가 모른다는 뜻이고, 그 원인은 그 사이 `start_round` 가 그 행의 id 를
    /// 갈아 끼운 것이다(2026-09-27 실측: 제출과 `start_round` 가 같은 초에 날아가 `start_round` 가 먼저 닿은 여섯 판).
    /// 불변식이 그 경합을 막지만, 뚫렸을 때 점수를 버리지 않고 **새 토큰을 받아 다시** 올린다 — 서버의 시간 하한은
    /// 그대로 선다(새 토큰의 started_at 부터 다시 재므로 하한만큼 기다려야 통과한다 · 플래피 13점이면 11.63초).
    /// 두 번은 주지 않는다: 계속 `no_token` 이면 원인이 경합이 아니므로 두드려도 같은 답이고, 무한 왕복이 된다.
    package var recoveredFromDeadTokenOnce: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, kind, score, token, tokenIssuedAt, recordedAt, attempts, recoveredFromDeadTokenOnce
    }

    package init(id: UUID, kind: MiniGameKind, score: Int, token: String?, tokenIssuedAt: Date?, recordedAt: Date, attempts: Int,
                 nextRetryAt: Date? = nil, heldUntilTrigger: Bool = false, recoveredFromDeadTokenOnce: Bool = false) {
        self.id = id
        self.kind = kind
        self.score = score
        self.token = token
        self.tokenIssuedAt = tokenIssuedAt
        self.recordedAt = recordedAt
        self.attempts = attempts
        self.nextRetryAt = nextRetryAt
        self.heldUntilTrigger = heldUntilTrigger
        self.recoveredFromDeadTokenOnce = recoveredFromDeadTokenOnce
    }

    /// 이 인편이 죽는 시각 = **판이 끝난 KST 날의 끝(다음 자정)** — 토큰 유무와 무관하다(12-18 · 머리 주석).
    /// 예전에는 `min(판 끝, 토큰 발급) + 30분`이었다 — 서버가 30분 넘게 닿지 않으면 끝난 판이 통째로 버려졌다.
    package var deadline: Date { MiniGameSubmitRules.pendingDeadline(recordedAt: recordedAt) }

    package func isExpired(at now: Date) -> Bool { now >= deadline }

    /// 든 토큰이 서버 TTL(30분)에 **닿을 참이다**(`MiniGameSubmitRules.tokenStaleAge` = 29분) — 그대로 보내면 `token_expired` 일 수 있다.
    /// 토큰이 없으면 false. 1분 일찍 보는 까닭은 `tokenStaleAge` 주석(검토 nit-3 · 12-18).
    package func tokenIsStale(at now: Date) -> Bool {
        guard token != nil else { return false }
        return now.timeIntervalSince(tokenIssuedAt ?? recordedAt) >= MiniGameSubmitRules.tokenStaleAge
    }

    /// 백오프 타이머가 이 인편을 위해 돌아올 시각(없으면 nil). 백오프가 **그 KST 날의 끝 30초 전**(`lastChanceLead`)을 넘기면
    /// 그 '마지막 기회'로 당긴다 — 23:57 에 5분 백오프를 받은 인편이 23:58 에 돌아온 서버를 영영 안 보는 일이 없게(검토 nit-2 · 12-18).
    /// 맥 · 아이폰 타이머가 이 값 하나로 잡고(`nextRetryDate`) 이 값 하나로 푼다(`releaseRetries`).
    package var retryDueAt: Date? {
        guard let at = nextRetryAt else { return nil }
        return min(at, deadline.addingTimeInterval(-MiniGameSubmitRules.lastChanceLead))
    }

    /// **서버에 보내기 바로 직전**에 부른다 — 판이 끝난 KST 날이 그 사이 지났으면 `MiniGameSubmitRules.DayPassed` 를 던진다.
    /// 밀기(`ageOut`)가 통과시킨 뒤에도 깨어남 게이트(맥 최대 10초) · 세션 갱신 왕복이 자정을 넘길 수 있다(검토 important-2 · 12-18).
    /// 맥 · 아이폰 모두 **세션 재시도 닫힘 안**에서 부른다 — 401 갱신 뒤의 재시도도 이 문을 다시 지난다.
    package func ensureSendable(at now: Date) throws {
        if isExpired(at: now) { throw MiniGameSubmitRules.DayPassed() }
    }

    /// 30분을 넘긴 토큰만 버린다 — **인편은 버리지 않는다**(토큰을 기다리는 인편이 되어 다시 이어지면 새 토큰을 받는다).
    /// `demoteToTokenWait` 와 같은 길(토큰을 기다리는 인편)이되 셋을 그대로 둔다 — 서버가 답한 것이 아니라 시간이 한 일이라서다.
    ///  · 되살리기 표식(`recoveredFromDeadTokenOnce`) — 서버가 죽었다고 한 적이 없다. 같은 날 안에 몇 번이고 생길 수 있다.
    ///  · 백오프(`attempts` · `nextRetryAt`) — 끊김이 이어지는 중이면 다시 2초부터 두드리게 된다.
    ///  · 붙듦(`heldUntilTrigger`) — 이해 못 한 거절을 두드리지 않는 약속은 토큰이 바뀌어도 그대로다.
    package mutating func dropStaleToken() {
        token = nil
        tokenIssuedAt = nil
    }

    /// 죽은 토큰(`no_token` · `token_expired` — `MiniGameSubmitRules.deadTokenStatuses`)을 받은 인편을 **토큰을 기다리는 인편으로 되돌린다.** 점수는 그대로 두고 토큰만 버린다.
    /// 백오프는 0 으로 되돌린다 — 새 토큰을 받는 일은 앞의 실패와 다른 일이다. 표식을 세워 두 번은 오지 않는다.
    package mutating func demoteToTokenWait() {
        token = nil
        tokenIssuedAt = nil
        attempts = 0
        nextRetryAt = nil
        heldUntilTrigger = false
        recoveredFromDeadTokenOnce = true
    }

    /// 토큰을 기다리던 인편이 토큰을 받았다. **서버에 닿았으므로 백오프 단계를 0 으로 되돌린다**(검토 nit-1 · 12-18) — 4시간 끊김 뒤
    /// 실패 수가 50 언저리로 남으면 다시 이어진 뒤 첫 `too_fast` 가 2초가 아니라 30초를, 망 한 번 끊김이 5분을 기다린다(자정 앞에서 아깝다).
    package mutating func adopt(token: String, at now: Date) {
        self.token = token
        tokenIssuedAt = now
        attempts = 0
        nextRetryAt = nil
    }

    /// 실패 한 번 — 백오프를 한 단계 올린다(n번째 실패 → `delays[n-1]`, 끝은 반복). 얼마나 기다릴지는 **눈먼 고정 간격**뿐이다.
    /// `too_fast`(같은 토큰으로 곧 통과한다)와 토큰 요청 거절이 쓴다. 서버에 닿지 못한 실패는 `noteNetworkFailure` 다.
    package mutating func noteFailure(delays: [TimeInterval], at now: Date) {
        attempts += 1
        let step = min(max(attempts - 1, 0), max(delays.count - 1, 0))
        nextRetryAt = now.addingTimeInterval(delays.isEmpty ? 30 : delays[step])
    }

    /// 서버에 **닿지 못한** 실패 한 번(제출 · 토큰 요청의 네트워크 실패) — 끊김이 길어질수록 늦게 다시 본다
    /// (`MiniGameSubmitRules.networkRetryDelay`). 깨어남 · 연결 회복 방아쇠가 이 기다림을 푼다.
    package mutating func noteNetworkFailure(delays: [TimeInterval], at now: Date) {
        attempts += 1
        nextRetryAt = now.addingTimeInterval(MiniGameSubmitRules.networkRetryDelay(afterFailures: attempts, delays: delays))
    }
}

/// `ageOut(at:)` 이 한 일 — 부르는 쪽이 영속 · 문구 · 로그를 맞춘다.
package struct MiniGamePendingAging: Equatable {
    /// 판이 끝난 KST 날을 넘겨 지운 인편들(부르는 쪽이 한 줄 알린다).
    package var expired: [MiniGamePendingSubmit] = []
    /// 30분을 넘긴 토큰만 버리고 토큰을 기다리게 된 인편 수.
    package var demoted = 0

    package var changed: Bool { !expired.isEmpty || demoted > 0 }
}

/// 인편 문구 가운데 **두 플랫폼이 같은 글자**여야 하는 것(12-18). 맥 `MiniGameSubmitCopy.expired` · 아이폰 `GamesMiniGameText.submitDayPassed`.
package enum MiniGameSubmitText {
    /// 판이 끝난 KST 날이 지나도록 서버에 닿지 못해 그 점수를 버렸다(자정을 넘겨 올리면 다른 날 순위표에 들어간다).
    /// "점수를 못 올렸어요 — …" 꼴은 옛 문구와 같고, 까닭만 바꿨다 — 그 판은 어떤 재시도로도 안 올라가므로 "다시 해 주세요"가 아니다.
    package static let dayPassed = "점수를 못 올렸어요 — 그사이 날짜가 바뀌었어요"
}

/// 제출 응답을 어떻게 읽는가 — 두 플랫폼 공통.
package enum MiniGameSubmitRules {
    /// **토큰**의 수명(초) = 서버 토큰 TTL(`minigame_round_ttl()` 30분). 넘긴 토큰은 버리고 인편은 토큰을 기다린다(`dropStaleToken`).
    /// 12-18 전에는 이 값이 인편 자체의 수명이었다 — 지금 인편의 수명은 `pendingDeadline`(그 KST 날의 끝)이다.
    package static let pendingTTL: TimeInterval = 30 * 60

    /// 인편이 든 토큰을 **늙었다고 보는** 나이 = 서버 TTL − 1분(검토 nit-3 · 12-18). 앱은 토큰 나이를 **응답을 받은 때**부터 재고
    /// 서버는 `started_at`(요청이 닿은 때)부터 잰다. 게다가 보내기는 깨어남 게이트(맥 최대 10초) · 세션 갱신 왕복만큼 늦을 수 있다 —
    /// 앱이 29분 55초로 본 토큰이 서버에 닿을 땐 30분을 넘는다. 그러면 `token_expired` 가 한 번뿐인 되살리기를 쓰고, 이미 `no_token`
    /// 으로 썼다면 점수가 버려진다. 1분 일찍 버리고 새 토큰을 받는 값은 서버 하한을 새 토큰부터 다시 기다리는 것뿐이다.
    package static let tokenStaleAge: TimeInterval = pendingTTL - 60

    /// 백오프가 그 KST 날의 끝을 넘겨 돌아오면 **끝나기 이만큼 전에** 한 번 더 본다(`MiniGamePendingSubmit.retryDueAt` · 검토 nit-2).
    /// 30초면 깨어남 게이트(10초)와 갱신 왕복을 지나도 자정 전에 닿는다. 닿지 못하면 보내기 직전 확인(`ensureSendable`)이 막는다.
    package static let lastChanceLead: TimeInterval = 30

    /// 보내기 직전 확인(`MiniGamePendingSubmit.ensureSendable`)이 던진다 — 판이 끝난 KST 날이 그 사이 지났다. 망 실패가 아니다:
    /// 받은 쪽은 그 인편을 자정 넘김으로 버리고(`ageOut` 길 — 한 줄 알림) 다음 인편을 민다.
    package struct DayPassed: Error, Equatable {
        package init() {}
    }

    /// 인편이 죽는 시각 = 판이 끝난(`recordedAt`) KST 날의 **다음 자정**. 맥 · 아이폰이 이 함수 하나로 잰다(`MiniGamePendingSubmit.deadline`).
    /// 서버는 받은 날(오늘 KST)에 적는다 — 자정을 넘겨 올리면 다른 날 순위표에 들어간다. 그 밖의 까닭으로는 버리지 않는다.
    package static func pendingDeadline(recordedAt: Date) -> Date {
        let calendar = TeamWeeklyGoal.kstCalendar
        let dayStart = calendar.startOfDay(for: recordedAt)
        return calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(24 * 60 * 60)
    }

    /// 백오프 간격(초). 값 자체는 서버가 준 숫자로 계산하지 않는다(그걸 쓰는 순간 위조 보조 도구다).
    /// `too_fast` 는 이 표를 그대로 반복한다(30초마다 — 경과가 자라 곧 통과한다).
    package static let retryDelays: [TimeInterval] = [2, 8, 30]

    /// 네트워크 실패 백오프의 끝(초). 끊김이 길면 5분에 한 번만 본다 — 4시간이면 약 50번(예전 30초 반복은 약 480번).
    /// 그 사이 깨어남 · 연결 회복이 오면 기다리지 않고 바로 민다(맥 `handleWake` · 실시간 재연결 / 아이폰 앱 복귀 · 망 돌아옴).
    package static let networkRetryCap: TimeInterval = 5 * 60

    /// n번째(1부터) 네트워크 실패 뒤 기다릴 초: 앞은 `delays` 그대로(2 · 8 · 30), 그 뒤로는 실패마다 두 배씩 늘어 `cap` 에서 멈춘다
    /// (60 · 120 · 240 · 300 · 300 …). `delays` 의 끝 값이 이미 `cap` 이상이면 그 값을 반복한다(시험이 줄여 잡은 표도 같은 모양으로 는다).
    /// 늘어나는 구간은 **1초 아래에서 출발하지 않는다**(검토 nit-7 · 12-18) — 시험이 끝이 0 인 표를 주입하면 0 × 2 가 영영 0 이라
    /// 쉼 없이 두드렸다. 표 안의 값(n ≤ 표 길이)은 그대로 준다: 시험들이 0.05초 표로 타이머를 빨리 돌린다(그 몇 번은 유한하다).
    package static func networkRetryDelay(afterFailures failures: Int, delays: [TimeInterval] = retryDelays,
                                          cap: TimeInterval = networkRetryCap) -> TimeInterval {
        guard let last = delays.last else { return min(30, cap) }
        let n = max(failures, 1)
        if n <= delays.count { return max(delays[n - 1], 0) }
        let ceiling = max(cap, last, 1)
        var value = last > 0 ? last : 1
        for _ in 0..<(n - delays.count) {
            value *= 2
            if value >= ceiling { return ceiling }
        }
        return value
    }

    /// 서버가 **명시적으로 거절**한 status. 이걸 받으면 그 토큰으로는 영영 못 올리므로 제출 인편을 지운다.
    /// 단 죽은 토큰 둘(`deadTokenStatuses` — `no_token` · `token_expired`)은 **한 번은** 토큰을 기다리는 인편으로 되돌린다(12-18 · 두 번째에 여기로 온다).
    /// (`token_used` 는 여기 없다 — 그건 **성공**이다. `too_fast` 도 없다 — **재시도 대상**이다.)
    ///
    /// ⚠️ `unauthorized`·`no_profile` 도 여기다. 둘은 **토큰이 아니라 호출자 쪽 거절**이라
    /// `minigame_submit_score` 가 uid·프로필 검사에서 곧장 돌아오고 30분 TTL 판정까지 가지도 않는다 —
    /// 즉 스스로 `token_expired` 로 바뀌지 않는다. 지우지 않으면 인편이 남아 **앱을 켤 때마다 영원히**
    /// 같은 토큰을 다시 보낸다(그 사이 선발급은 인편 가드에 막혀 그 게임의 새 토큰도 못 받는다).
    /// 다만 `deadTokenStatuses` 에는 넣지 않는다 — 그 판이 아니라 호출자가 거절당했다.
    package static let terminalStatuses: Set<String> =
        ["invalid", "no_token", "token_expired", "unauthorized", "no_profile"]

    /// 시간이 흐르면 **같은 토큰으로 통과하는** 거절. `too_fast` 는 토큰을 소모하기 전에 돌아오고(토큰이 살아 있다) 서버가
    /// 재는 경과는 자라기만 한다 — 그래서 인편을 남기고 **백오프 타이머**를 건다.
    /// 모르는 status 는 여기 없다: 남기되 타이머 없이 방아쇠에서만 다시 보낸다 — 이해 못 한 거절을 두드리지는 않되
    /// 점수를 버리지도 않는다(그 KST 날의 끝이 끝을 낸다).
    package static let retryableStatuses: Set<String> = ["too_fast"]

    /// 토큰이 죽은 거절. terminal 의 부분집합이어야 한다. 첫 번은 새 토큰으로 되살리고(`demoteToTokenWait` · 인편당 한 번),
    /// 두 번째에는 **그 판은 영영 못 올린다**로 끝난다(문구가 "다시 해 주세요"와 갈린다).
    package static let deadTokenStatuses: Set<String> = ["no_token", "token_expired"]

    /// 〔게임 스위치 12-12〕 판 시작(`minigame_start_round`)이 토큰 없이 돌려주는 '이 게임은 꺼졌다'(계약 CONTRACT-game-switch §4).
    /// 제출(`minigame_submit_score`)은 막지 않는다 — 끄기 전에 받은 토큰은 TTL 안에 그대로 올라간다.
    package static let gameOffStatus = "game_off"

    /// 판 시작이 토큰 없이 돌아왔을 때 **그 게임의 토큰 기다리는 인편을 지울** 거절인가(참이면 백오프를 세우지 않는다).
    ///
    /// 왜: 옛 판은 거절을 가리지 않고 `[2, 8, 30]` 초 뒤 30초마다 다시 청했다 — 꺼진 게임은 같은 답만 오니 인편 수명(30분) 동안
    /// 한 사람 · 한 게임에 약 60번 서버를 두드리고, 화면엔 '기록을 올리는 중이에요'가 30분 떠 있다가 '연결을 확인해 주세요'라는
    /// 거짓 안내로 끝났다(`.claude/game-switch-1212/devices/OLD-APPS.md` §2). 꺼진 게임엔 올릴 길이 없으므로 그 인편을 지우고
    /// 앱이 안내 한 줄(`GameSwitchText.off`) + 스위치 다시 읽기(force)를 한다. 망 실패 · 모르는 거절은 지금처럼 백오프(거짓).
    package static func startRefusalDropsTokenWaits(_ status: String) -> Bool { status == gameOffStatus }
}

/// 한 게임의 인편을 두고 **지금 할 일**.
package enum MiniGamePendingStep: Equatable {
    /// 이 인편을 보낸다(토큰을 실었다).
    case submit(MiniGamePendingSubmit)
    /// 맨 앞 인편에 토큰을 받아 준다(이 게임에 살아 있는 토큰이 없다). 왕복 중이면 그 응답이 오니 부르는 쪽이 건너뛴다.
    case requestToken
    /// 지금은 할 일이 없다(인편이 없거나 · 붙들렸거나 · 백오프 중이다).
    case wait
}

extension Array where Element == MiniGamePendingSubmit {
    /// 이 게임의 인편을 어떻게 밀까. 토큰을 실은 인편은 게임당 하나뿐이다(서버가 미사용 토큰을 한 행만 두므로 둘일 수 없다).
    /// 그 인편이 붙들렸거나 백오프 중이면 이 게임은 통째로 건너뛴다 — 그 인편의 토큰이 살아 있으니 **새 토큰도 청하지 않는다**(불변식).
    package func nextStep(for kind: MiniGameKind, at now: Date) -> MiniGamePendingStep {
        let entries = filter { $0.kind == kind }
        if let ready = entries.first(where: { $0.token != nil }) {
            if ready.heldUntilTrigger { return .wait }
            if let at = ready.nextRetryAt, at > now { return .wait }
            return .submit(ready)
        }
        guard let head = entries.first else { return .wait }
        if head.heldUntilTrigger { return .wait }
        if let at = head.nextRetryAt, at > now { return .wait }
        return .requestToken
    }

    /// 〔게임 스위치〕 이 게임의 **토큰 기다리는 인편**(`token == nil`)을 지운다 — 판 시작이 `game_off` 였을 때
    /// (`MiniGameSubmitRules.startRefusalDropsTokenWaits`). 토큰을 이미 든 인편은 남긴다(제출은 꺼져도 받는다 — 계약 §4).
    /// 지운 수를 돌려준다(0 이면 영속할 것 없음).
    @discardableResult
    package mutating func removeTokenWaits(for kind: MiniGameKind) -> Int {
        let before = count
        removeAll { $0.kind == kind && $0.token == nil }
        return before - count
    }

    /// 백오프 타이머가 돌아올 시각 — 가장 먼저 돌아오는 인편(`retryDueAt`). 그 KST 날의 끝을 넘기는 백오프는 끝 30초 전으로 당겨
    /// 마지막 한 번을 본다(검토 nit-2). 그 마지막 기회도 지났으면 잡지 않는다(그때는 자정에 읽으면서 버린다).
    package func nextRetryDate(after now: Date) -> Date? {
        compactMap { entry -> Date? in
            guard let due = entry.retryDueAt, due > now else { return nil }
            return due
        }.min()
    }

    /// 백오프 타이머가 `fired`(잡을 때 고른 시각)에 돌아왔다 — 그때까지 돌아오기로 한 인편의 기다림을 푼다(당겨 잡은 마지막 기회 포함).
    /// 타이머가 돌아온 것이 곧 '그 시각이 됐다'다 — 시계를 주입한 시험은 시계가 안 흘러서 시각을 다시 재면 영영 못 나간다.
    /// 맥 `scheduleMiniGamePendingRetry` · 아이폰 `schedulePendingRetry` 가 같은 함수를 부른다.
    package mutating func releaseRetries(dueBy fired: Date) {
        for index in indices {
            if let due = self[index].retryDueAt, due <= fired { self[index].nextRetryAt = nil }
        }
    }

    /// 시간이 한 일을 반영한다 — **맥 · 아이폰이 인편을 읽고 밀 때마다 부르는 한 문**이다(규칙이 두 벌이 되지 않게).
    ///  · 판이 끝난 KST 날을 넘긴 인편은 지운다(돌려준다 — 부르는 쪽이 한 줄 알린다). 토큰이 살아 있어도 지운다: 서버가 오늘 날짜로 적는다.
    ///  · 토큰이 30분을 넘긴 인편은 토큰만 버린다(`dropStaleToken` — 토큰을 기다리는 인편이 된다).
    /// 바뀐 것이 없으면 빈 결과다(부르는 쪽이 영속을 건너뛴다).
    @discardableResult
    package mutating func ageOut(at now: Date) -> MiniGamePendingAging {
        var aging = MiniGamePendingAging()
        aging.expired = filter { $0.isExpired(at: now) }
        if !aging.expired.isEmpty {
            let gone = Set(aging.expired.map(\.id))
            removeAll { gone.contains($0.id) }
        }
        for index in indices where self[index].tokenIsStale(at: now) {
            self[index].dropStaleToken()
            aging.demoted += 1
        }
        return aging
    }

    /// 깨어남 · 연결 회복 — 백오프 기다림을 지금으로 당긴다(붙든 인편은 그대로 — 그건 방아쇠가 푼다). 영속하지 않는 값이다.
    package mutating func clearBackoff() {
        for index in indices { self[index].nextRetryAt = nil }
    }
}
