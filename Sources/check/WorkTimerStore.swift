import AppKit
import Foundation
import Network
import Observation
import CheckCore

/// 비밀번호 재설정(메일 OTP) 진행 단계. **화면 선택의 유일한 근거**라 별도 Bool 플래그를 두지 않는다 —
/// "보내는 중"과 "입력 대기"를 각각의 Bool 로 표현하면 둘 다 true 인 불가능한 조합이 언제든 만들어진다.
enum PasswordResetPhase: Equatable, Sendable {
    /// 재설정 화면을 띄우지 않음(기본).
    case idle
    /// 이메일 입력 대기.
    case enterEmail
    /// 코드 발송 왕복 중(취소 가능).
    case sending
    /// 코드**만** 입력 대기. 새 비밀번호는 여기서 받지 않는다 — 한 화면에 둘 다 두면 코드가 틀렸을 때
    /// 애써 입력한 새 비밀번호까지 같이 날아간다(사장님 실기에서 나온 요청의 실질 이유).
    case enterCode
    /// 코드 검증 왕복 중(취소 가능).
    case verifying
    /// 코드가 통과했다 — 새 비밀번호**만** 입력 대기. 이 단계에 있다는 것은 recovery 세션을 손에 쥐고 있다는 뜻이다.
    case enterNewPassword
    /// 비밀번호 설정 왕복 중(취소 가능).
    case submitting
}

/// 가입 이메일 인증(코드) 진행 단계. 재설정과 같은 이유로 Bool 플래그 대신 단계 하나다. 화면은 재설정의 코드 화면을
/// 그대로 빌려 쓰므로(PasswordResetPanel · purpose: .signUpConfirmation) 단계도 그 화면이 아는 것만 있다.
enum SignUpConfirmPhase: Equatable, Sendable {
    /// 코드 화면을 띄우지 않음(기본). **지금 서버(가입 즉시 세션)에서는 이 값을 떠나지 않는다.**
    case idle
    /// 코드 입력 대기. 계정은 이미 만들어져 있고 미확인 상태다.
    case enterCode
    /// 코드 검증 왕복 중(취소 가능).
    case verifying
    /// 코드 재전송 왕복 중(취소 가능). 화면은 코드 단계에 머문다 — 재설정과 달리 이메일 화면이 따로 없다.
    case resending
}

@Observable
@MainActor
final class WorkTimerStore {
    // 연속 근무 확인/자동 마감 임계값. 12시간 도달 시 확인, 이후 30분 무응답이면 12시간 시점으로 마감.
    static let longSessionThresholdSeconds: TimeInterval = 12 * 60 * 60
    static let longSessionResponseWindowSeconds: TimeInterval = 30 * 60
    // 잠자기 유예. 이 시간 이하 잠자기는 근무 연속으로 인정, 초과하면 덮은 시각으로 마감.
    static let sleepGraceSeconds: TimeInterval = 5 * 60
    // 방치 세션 자동 마감 임계(초). 하트비트가 이 시간 넘게 끊긴 세션을 방치로 본다(서버 함수와 동일 10분).
    static let abandonedSessionThresholdSeconds: TimeInterval = 10 * 60
    /// 하트비트/폴링 기본 주기(초). refreshLoopSliceSeconds 의 기본값이자 아래 백스톱 임계의 여유분 단위다.
    /// (TeamMemberStatus.stalePresenceSeconds = 90 도 "이 주기의 3배"로 정의돼 있다.)
    static let heartbeatIntervalSeconds: TimeInterval = 30
    /// 흡수 세션 소유권 되찾기(백스톱)가 '전진 없음'을 방치로 단정하는 임계(초) = 7분.
    ///
    /// **이 앱 자신의 계약상 6분까지의 무신호는 정상 근무다.** sleepGraceSeconds(5분) 이하 잠자기는 근무
    /// 연속으로 인정하고, 그 앞뒤로 하트비트 주기가 한 번씩 더 붙기 때문이다 —
    /// 20260712120000_auto_close_stale_sessions.sql 의 근거 주석과 같은 계산이다:
    /// "임계 10분 근거: 잠자기 5분 유예 + 하트비트 30초 주기 → 정상 복귀 시 최대 신호 공백 ~6분 < 10분."
    /// 옛 임계(stalePresenceSeconds 90초)는 이 계약 한가운데를 잘랐다 — 맥 A 가 뚜껑을 3분만 닫아도
    /// (A 자신은 유예 안이라 그대로 근무를 이어간다) 맥 B 가 +100초에 소유권을 뺏고, 그 뒤 B 의 잠자기가
    /// A 의 **살아 있는** 세션을 B 의 덮은 시각으로 마감해 그 뒤 근무가 통째로 사라졌다.
    /// 그래서 반드시 sleepGraceSeconds 에서 파생시킨다(한쪽만 바뀌어 어긋나는 일이 없게).
    /// 여유분 4주기 = 잠들기 직전 1 + 깨어난 뒤 1 + 지터/재시도 2.
    ///
    /// 상한: 클라 스캐빈저/서버 cron 이 10분(abandonedSessionThresholdSeconds)이라 **반드시 그보다 앞서야**
    /// 한다. 7분 + 관측 1주기(30초) = 최악 ~7.5분이라 스캐빈저까지 2.5분 여유가 남는다
    /// (= 되찾은 뒤 하트비트를 두 번 보낼 시간). 이 상하한은 reclaimThreshold… 테스트가 고정한다.
    static let adoptedReclaimStaleSeconds: TimeInterval = WorkTimerStore.sleepGraceSeconds
        + 4 * WorkTimerStore.heartbeatIntervalSeconds
    /// 백스톱이 소유권을 주장하기 전에 요구하는 **연속 '전진 없음' 관측 횟수**. 시간만 보면 안 되는 이유는
    /// last_seen_at 을 상대가 **자기 시계로** 쓰기 때문이다(SupabaseWorkService.upsertStatus) — 두 맥의 시계가
    /// 어긋나면 나이는 관측 즉시 임계를 넘은 것처럼 보인다. 내 시계로 잰 '정체 지속'과 관측 횟수를 함께
    /// 요구하면, 값이 실제로 전진하는 한(= 상대가 살아 있는 한) 몇 번이고 장부가 초기화돼 주장이 성립하지 않는다.
    static let adoptedReclaimMinObservations = 3
    // 클라 스캐빈저 스로틀(초). 폴링마다 정리 RPC 를 난사하지 않도록 마지막 발사 후 이 시간은 재발사하지 않는다.
    static let scavengeThrottleSeconds: TimeInterval = 5 * 60
    /// **자동 재개 상한(초) — 이 기능 전체의 안전선이다. 없애거나 늘리지 마라.**
    ///
    /// 자동 마감된 내 세션을 복귀 시 배너 없이 되살리는 창이다. 앵커는 마감이 **발화한** 시각이 아니라
    /// 그 세션의 `ended_at` 이다: 되살아나는 시간이 정확히 `지금 − ended_at` 이므로, 그 값을 이 상수로
    /// 묶으면 **재계상 상한이 구조적으로 30분**이 된다.
    ///
    /// 왜 이 선이 필요한가: v0.2.46 에서 지운 '이어붙이기(복원)'에는 이 상한이 없었고, 그래서 289분
    /// (4.8시간)짜리 수면 갭을 근무로 되살렸다. 그게 그 기능의 제거 사유다. **이 상한이 이 기능과 그
    /// 버그를 가르는 유일한 선이다.**
    ///
    /// 이 값이 다른 계약과 맞물리는 지점(둘 다 바꾸면 조용히 깨진다):
    ///  · `away`(서버 임계 2시간 30분) 마감은 `ended_at = 마지막 입력`이고 마감은 그로부터 임계만큼
    ///    **뒤에** 발화하므로 갭이 언제나 30분을 넘는다 → 사유 필터 없이도 자동으로 제외된다.
    ///    서버 임계가 30분 밑으로 내려가면 그 계약이 깨진다(서버 쪽 코멘트에도 같은 경고가 있다).
    ///  · `long_session`(12시간)은 갭이 정확히 응답 창(30분)이라 경계에 걸린다 —
    ///    그래서 시간이 아니라 **사유로 명시 제외**한다(canResumeRecentlyClosedSession).
    static let recentAutoCloseResumeWindowSeconds: TimeInterval = 30 * 60
    /// 비근무 상태에서 away_sync() 를 다시 부르기까지의 스로틀(초). 근무 중에는 매 폴링 부른다 —
    /// 마감 판정의 두 재료(임계·closeEligible)가 그 응답에만 있기 때문이다. 비근무일 때는 그 재료를 쓸
    /// 일이 없어 2분 지연이 아무것도 바꾸지 않고, 38명 × 30초 폴링에 요청 하나를 더 얹지 않는다.
    static let awaySyncIdleThrottleSeconds: TimeInterval = 120
    // 팝오버를 열 때 팀 메타(목표/이름/역할/참여코드)를 재조회하는 스로틀(초). 팀원이 바꾼 주간 목표가
    // 내 팝오버에 최대 이 시간 안에 반영되게 한다. 여닫이마다 멤버십을 난사하지 않도록 스로틀을 건다.
    static let teamMetaRefreshThrottleSeconds: TimeInterval = 60
    /// 별명 최대 길이. 서버 set_display_name 의 max_len(12)과 **반드시 같은 값**이다 — 어긋나면 클라가
    /// 통과시킨 이름을 서버가 invalid_long 으로 거절하거나(사용자에겐 원인 불명), 반대로 화면 폭 예산을
    /// 넘는 이름이 팀 목록에서 잘려 보인다. 12 인 근거는 팀 목록 내 행의 실측 폭 예산이다.
    /// `nonisolated` 인 이유: 이 상수를 읽는 곳에 **메인 액터 밖**이 있다(순수 폭 예산 테스트의 `#expect`
    /// 자동클로저는 nonisolated 로 합성된다). 액터에 묶어 두면 그 자리에서 컴파일이 깨지고, 그러면 상한의
    /// 유일한 근거인 폭 예산 단언을 못 세운다. 값은 불변 상수라 액터 격리로 지킬 상태가 애초에 없다.
    nonisolated static let displayNameMaxLength = CheckCoreShared.displayNameMaxLength
    /// 별명 변경 쿨타임(초) = 1주일. 서버가 강제하고 클라는 버튼을 미리 잠그기 위한 거울만 갖는다
    /// (콕찌르기 쿨타임과 같은 규약 — 최종 판정자는 언제나 서버다). `nonisolated` 근거는 위와 같다.
    nonisolated static let displayNameCooldownSeconds: TimeInterval = 7 * 24 * 3600

    var startedAt: Date?
    var accumulatedSeconds: Int = 0
    /// 서버가 내려준 판 1 부트(`app_bootstrap` — 모드 · 화면 문 · 막기 기준). nil = 아직 모름/옛 서버 → 지금 화면(`GroupGates.legacy`).
    /// 채우는 곳은 막기 · 부트 주기(WorkTimerStoreBootstrap)이고, 화면 · 근무 쓰기는 `groupGates` 로만 읽는다(그룹 개편 공용 층).
    var appBootstrap: AppBootstrap?
    /// 옛 판 막기 상태(판 1 §7-2 — 막기 화면 · 메뉴바 점이 읽는다). 채우는 곳 · 막힌 동안의 동작은 WorkTimerStoreBootstrap 머리말.
    @ObservationIgnored let updateGate = UpdateGateState()
    /// 그룹 상태 한 벌(내 그룹 목록 · 현황 원본 · 공개 목록 · 요청 …, WorkTimerStoreGroups). 팀 칸(currentTeamID …)은 고른 그룹의 거울.
    let groupState = GroupStoreState()
    /// 그룹 대화방(그룹 개편 M4 화면 2 — WorkTimerStoreGroupChat). 상태는 따로 두어 스토어 본문에 칸을 흩지 않는다.
    let groupChat = GroupChatState()
    /// 1:1 이모지 반응(맥 0.4.6) — 흐름은 `WorkTimerStoreMessageReactions.swift`.
    let messageReactions = MessageReactionState()
    /// 순위 그룹/전체(그룹 개편 M4 화면 2 — WorkTimerStoreGroupRank). 범위 선택 · 내 순위 스위치.
    let groupRank = GroupRankState()
    /// 가입 · 로그인 · 첫 로그인 한 번 묻기(그룹 개편 M4 화면 2 — WorkTimerStoreGroupAccount).
    let groupAccount = GroupAccountState()
    /// 그룹 신고 · 그룹 확성기 내리기 결과(WorkTimerStoreGroupReports — SF-06 · GR-09).
    let groupReport = GroupReportState()
    /// 그룹 사진 바꾸기(WorkTimerStoreGroupPhoto — 0.4.4).
    let groupPhoto = GroupPhotoState()
    /// accumulatedSeconds 가 귀속하는 KST 하루의 시작 시각. 대입/가산 지점마다 그 시점의 dayStart 로 스탬프해,
    /// 자정을 넘겨 어제 누적이 오늘 표시를 부풀리거나 새 날 마일스톤을 오발화시키지 않게 한다.
    @ObservationIgnored var accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: Date())
    var tickerTask: Task<Void, Never>?
    var refreshTask: Task<Void, Never>?
    var syncTask: Task<Void, Never>?
    let service: SupabaseWorkService
    /// 세션 갱신의 단일 주체(SessionRefreshCoordinator 주석 참조). withSessionRetry 와 리얼타임 선제 갱신이
    /// 반드시 이 문 하나를 지나야 refresh token 회전 경합이 생기지 않는다.
    @ObservationIgnored let sessionRefreshCoordinator = SessionRefreshCoordinator()
    let hasAnonKey: Bool
    let defaults: UserDefaults
    /// access/refresh 토큰 금고(TokenVault.swift). 비밀값은 defaults 가 아니라 **여기로만** 드나든다 —
    /// v0.2.36 까지 토큰이 defaults 평문(kingcheck.plist)에 남아 refresh token 탈취로 영구 계정 탈취가
    /// 가능했다(전면 감사 P0). userID/email 같은 비밀 아닌 값은 여전히 defaults 다.
    @ObservationIgnored let tokenVault: TokenVault
    /// 월간 AI 토큰 사용량 스토어. 프로덕션은 전역 공유(.shared)라 토큰 행/업로드 트랙이 같은 집계를 읽는다.
    /// 테스트(특히 ImageRenderer 렌더)는 격리 인스턴스를 주입해, 뷰 .task 가 도는 렌더 중에도 실홈 스캔이
    /// 테스트 러너의 .standard 를 오염시키지 않게 한다(감지 대신 의존성 주입으로 격리 — 구조적 결정성).
    let tokenUsage: TokenUsageStore
    /// Codex 계정 사용량 스토어(v0.2.41). 프로덕션은 CheckApp 이 `.live()` 를 넘기고, **기본값은 무해 인스턴스**(`inert()`)다 —
    /// 주입을 잊은 테스트가 실제 `codex app-server` 를 띄우는 일이 구조적으로 없다(realtimeTransport 의 fail-closed 와 같은 결).
    /// 업로드 래퍼(uploadTokenUsageIfNeeded(now:))가 스캔 뒤 refreshIfDue 를 부르고, 스냅샷은 업로드 본문과 내 행 툴팁에 실린다.
    let codexAccount: CodexAccountUsageStore
    /// AI **구독 리밋** 스토어(v0.3.45 — 5시간·주간 창). 프로덕션은 CheckApp 이 `.live()` 를 넘기고,
    /// **기본값은 무해 인스턴스**(`inert()`)다 — 주입을 잊은 테스트가 실제 키체인·`agy`·네트워크를 건드리는 일이
    /// 구조적으로 없다(codexAccount 와 같은 fail-closed).
    ///
    /// ★ 위 `tokenUsage`/`codexAccount` 와는 **완전히 별개의 축**이다(퍼센트 vs 토큰 개수 · 본인만 보기 vs 순위판).
    ///   섞이지 않는 근거는 `AILimits.swift` 머리말에 있다.
    let aiLimits: AILimitStore
    var session: SupabaseSession?
    var sessionGeneration = 0
    /// 진행 중 세션의 ID. **불변식: 항상 정규화된(소문자) 형태다** — 대입하는 모든 경로가
    /// canonicalSessionID 를 지난다(start / 서버 흡수 / 강제 로그아웃 복구 / 되돌리기 재개).
    /// 새 대입 지점을 추가한다면 반드시 같은 규약을 지켜라: 대문자로 들어오는 순간 서버가 돌려주는
    /// 소문자 값과의 비교가 전부 어긋나 내 세션이 내 앱에서 '남의 세션'이 된다.
    var currentSessionID: String?

    /// **서버에 그 행이 실재한다고 확인된** 진행 세션 ID. `currentSessionID` 는 "이 맥이 무슨 세션을 살고
    /// 있다고 믿는가"이고, 이 값은 "서버가 그 믿음을 확인해 줬는가"다. 둘은 다르다 — 2026-10-09 사고에서
    /// 맥북은 `94111111` 를 살고 있다고 믿었지만 그 행은 서버에 **들어간 적이 없었다**(INSERT 가 23505 로
    /// 거절됐다). 그런데도 하트비트가 30초마다 그 id 를 공유 행에 써넣었다.
    ///
    /// 확인은 **세 규칙뿐**이고, 전부 "그 행을 봤다"에서 나온다:
    ///  (a) 내 쓰기가 그 행을 돌려받았다 — `startWork` POST / `reopenSession` PATCH 의 representation
    ///  (b) 서버 읽기의 **열린 행 id** 가 그 값이었다 — `TeamMemberStatus.openSession.id`(공유 셀이 아니다)
    ///  (c) 폴링의 열린 행 id 가 **다르면 즉시 지운다** — 도장은 "그때 있었다"가 아니라 "지금 있다"여야 한다.
    ///      이것이 없으면 흡수 맥이 블로커를 종료한 뒤에도 원 소유 맥이 닫힌 id 를 계속 방송한다.
    ///
    /// 영속하지 않는다. `startedAt` 이 영속되지 않아 재시작 복귀는 항상 (.working, nil) 로 떨어지고,
    /// 그 경로의 `adoptRemoteSession` 이 규칙 (b)로 즉시 다시 도장한다.
    @ObservationIgnored var confirmedServerSessionID: String?

    /// 공유 행(`work_statuses.active_session_id` · `work_status_devices.session_id`)에 실어도 되는 값.
    ///
    /// **`currentSessionID` 와 같을 때만 유효하다.** 짝 조건으로 묶은 이유가 이 프로퍼티의 존재 이유 전부다:
    /// 새 세션이 열리면 도장이 **자동으로 무효**가 되므로 "지우기를 빠뜨려 옛 도장이 새 세션을 세탁한다"는
    /// 실패 모드가 구조적으로 사라진다. 두 변수를 따로 들고 다니면 지우는 자리를 하나 빠뜨리는 날이 온다.
    var confirmedSessionID: String? {
        guard let current = Self.canonicalSessionID(currentSessionID),
              current == confirmedServerSessionID
        else { return nil }
        return current
    }

    /// 지금 진행 중인 세션(startedAt/currentSessionID)을 **이 앱 인스턴스가 열었는가**의 반대말.
    /// true = 서버 스냅샷에서 흡수한 세션 — 다른 맥(또는 이 맥의 이전 실행)이 열었다.
    /// 그래서 이 맥의 **자동** 마감 경로(잠자기·12시간·종료 동기화)와 **하트비트**는 이 세션을 건드리지 않는다.
    /// 사용자가 직접 누른 종료(stop)는 그대로 허용한다 — 같은 사람의 명시적 의사이기 때문이다.
    ///
    /// 수명: startedAt 을 세우는 전이가 함께 확정하고, 내리는 전이가 false 로 되돌린다. 값 자체는 영속하지
    /// 않지만, **판정 근거는 영속한다** — start() 가 만든 세션 ID 를 ownedWorkSessionIDKey 에 남겨 두므로
    /// 재시작 후 서버가 든 세션이 그 ID 와 같으면 '내가 이전 실행에서 연 내 세션'으로 되찾는다
    /// (isOwnedByThisMac / claimSessionOwnership). 이 근거가 없던 v0.2.15 이전 트리에서는 근무 중 재시작이
    /// **반드시** 흡수로 판정돼 하트비트가 영구 정지했고, 10분 뒤 내 앱 자신의 스캐빈저가 내 살아 있는
    /// 세션을 마감했다(되돌리기도 사유 문구도 없이). 관찰 대상 아님(뷰가 읽지 않는다).
    ///
    /// **남은 이중 소유 노출(정직하게)**: 소유권을 세우는 쪽(1차 판정 + 백스톱 7분)은 오판할 수 있고,
    /// 그것을 되돌리는 쪽은 releaseOwnershipIfAnotherDeviceClaims 하나뿐이다. 그 규칙은 상대 맥이
    /// work_status_devices 에 **행을 쓰고 있을 때만** 발화하므로, 상대가 v0.2.10~v0.2.16(이 표를 모르는
    /// 버전)이면 침묵한다 — 혼합 함대 기간의 이중 소유 위험은 v0.2.14 와 정확히 같은 수준이고, 노출은
    /// 백스톱 7분(살아 있는 맥은 last_seen_at 이 전진하므로 오판 자체가 성립하지 않는다)과 10분 스캐빈저가
    /// 좁힌다. 두 맥이 모두 이 버전 이상으로 올라오면 서버 스위치 없이 그 순간부터 결정적 반납이 켜진다.
    @ObservationIgnored var adoptedRemoteSession = false

    /// 수동 [근무 종료] 후 자동 시작(넛지) 억제 중인가. 계약: **퇴근을 눌렀으면, 1시간 이상 완전히 자리를
    /// 비웠다 돌아오기 전까지는 다시 자동 출근시키지 않는다.** 이 표식이 없던 시절, 종료 후 컴퓨터를 계속
    /// 쓰면 5분 만에 근무가 저절로 재시작됐다(쿨다운은 '발동 후 1시간'뿐이라 저녁엔 이미 만료 — 프로브 실증).
    /// 영속한다 — 업데이트 재실행·재부팅으로 억제가 사라지면 같은 유령 출근이 그대로 재현된다.
    /// 뷰가 그리는 값이 아니므로 관찰 제외(자격 판정 클로저가 tick 마다 읽는다).
    @ObservationIgnored private(set) var autoStartSuppressed = false

    /// 흡수 상태에서 마지막으로 관측한 서버의 생존신호(lastSeenAt ?? updatedAt).
    /// 소유권 되찾기의 백스톱이 '신선도'가 아니라 **'전진 여부'**로 판정하기 위한 직전 관측값이다:
    /// 살아 있는 소유 인스턴스가 있으면 30초마다 하트비트로 이 값이 전진하고, 없으면 굳는다.
    /// 신선도만 보면 빠른 재시작(신호가 아직 신선함)과 진짜 남의 근무를 가를 수 없다. 관찰 대상 아님.
    @ObservationIgnored var adoptedLastSeenAt: Date?
    /// 위 관측값이 어느 세션의 것인지. 세션이 바뀌면 관측을 처음부터 다시 시작해야 한다 —
    /// 남기면 이전 세션의 신호를 새 세션의 '전진 없음' 근거로 잘못 써서 남의 근무를 가로챈다. 관찰 대상 아님.
    @ObservationIgnored var adoptedLastSeenSessionID: String?
    /// '전진 없음'을 처음 관측한 시각 — **관측자(내) 시계**다. 나이(now - lastSeenAt)는 상대가 자기 시계로 쓴
    /// 값과 내 시계를 빼는 것이라 시계 어긋남만큼 통째로 부풀지만, 이 값은 내가 직접 잰 '정체 지속'이라
    /// 어긋남의 영향을 받지 않는다. 전진이 한 번이라도 관측되면 nil 로 되돌려 처음부터 다시 잰다. 관찰 대상 아님.
    @ObservationIgnored var adoptedStallBeganAt: Date?
    /// 연속으로 '전진 없음'을 본 횟수. 시간 조건과 **함께** 요구한다 — 폴링 한두 번의 관측만으로 소유권을
    /// 넘기면 하트비트 재시도 실패 한 번이 곧 남의 근무 가로채기가 된다. 전진 관측에 0으로 되돌린다. 관찰 대상 아님.
    @ObservationIgnored var adoptedStallObservations = 0

    /// 릴리스 규칙(오판 자가정정)의 관측 장부: **남의 기기 행**을 직전 폴링에서 어떤 last_seen_at 으로
    /// 봤는지(키 = device_id). 판정을 신선도가 아니라 **전진 여부**로 하기 위한 값이라, 두 맥의 시계
    /// 어긋남이 판정에 들어오지 않는다(백스톱 updateAdoptedPresenceTracking 과 같은 규약).
    ///
    /// 이 자리에 예전엔 `lastHeartbeatSentAt`(내 마지막 하트비트 시각)이 있었고, 규칙은 "서버의
    /// last_seen_at 이 내 하트비트보다 60초 앞서면 남이 쓰는 것"이었다. 그 규칙은 **구조적으로 죽어 있었다**:
    /// 폴링 루프가 하트비트 → 상태 읽기 순서라 내가 읽는 값은 언제나 1초 전 내가 쓴 내 값이고
    /// (실측 seen−mine = [-0.89, -0.89, -0.90]), 발화하려면 상대 시계가 내 앞에 있어야 했다
    /// (= 시계가 맞을수록 규칙이 죽는다 — 방향이 거꾸로다). 관찰 대상 아님.
    @ObservationIgnored var foreignDeviceLastSeenAt: [String: Date] = [:]
    /// 위 장부가 어느 세션의 것인지. 세션이 바뀌면 통째로 비운다 — 남기면 이전 세션에서 본 남의 신호를
    /// 새 세션의 '전진' 근거로 재활용해, 방금 내가 연 세션을 첫 폴링에 곧바로 반납한다. 관찰 대상 아님.
    @ObservationIgnored var foreignDeviceTrackingSessionID: String?

    /// 앱 종료 시퀀스 진입 플래그(finishWorkBeforeQuit 이 세운다). 종료 경로의 stop() 은 이 값을 보고
    /// 찔림 꼬리 회수(flushPokesOnWorkEnd)를 건너뛴다 — take_pokes 는 서버에서 원자 소비라, 응답을 받기 전에
    /// 프로세스가 죽으면 그 찔림이 영구 소실된다(다음 실행이 1시간 신선도 안에서 보여줄 수 있었던 것).
    /// 종료 시점은 말풍선을 볼 사람이 없어 이득도 0이다. 되돌리지 않는다(프로세스가 끝나는 일방향 표식).
    @ObservationIgnored var isTerminating = false

    /// 이 종료가 **이 앱의 [업데이트] 단추가 띄운 업데이트**에서 온 것인가(맥 업데이트 뒤 근무 이어 가기 — WorkTimerStoreUpdateResume).
    /// finishWorkBeforeQuit 이 `updateQuitProbe` 로 한 번 묻고 세운다. 종료 경로의 stop() 이 남기는 5분 이어 가기 대상에
    /// 이 표식이 실려, 새 판이 켜질 때 저절로 이어 갈지 가른다. 되돌리지 않는다(프로세스가 끝나는 일방향 표식).
    @ObservationIgnored var terminatingForUpdate = false
    /// 지금 끝나는 것이 업데이트 때문인지 묻는 문(앱이 실행 때 `UpdateRunner.upgradeSpawnedRecently` 로 바꿔 끼운다).
    /// 기본은 false — 시험 · 앱스토어 판은 업데이트 단추가 없다.
    @ObservationIgnored var updateQuitProbe: () -> Bool = { false }
    /// 이 실행의 build(번들 CFBundleVersion). 업데이트로 끝난 근무를 새 판이 이어 갈 때 '정말 올라갔는가'를 이것으로 잰다.
    /// 시험이 바꿔 끼운다. 모르면 nil(개발 빌드 · 시험 호스트) — 그때는 저절로 이어 가지 않는다.
    @ObservationIgnored var appBuildProvider: () -> Int? = { UpdateCheckStore.bundleBuild() }
    /// 0.4.6 이하가 남긴 대상(업데이트 표식 없음)을 가를 때만 읽는다: 그 판의 업데이트 스크립트가 로그에 적은 마지막 '시작' 시각.
    /// 시험이 바꿔 끼운다(WorkTimerStoreUpdateResume `UpdateRelaunchResume.lastUpdateStartInLog`).
    @ObservationIgnored var updateLogLastStart: () -> Date? = { UpdateRelaunchResume.lastUpdateStartInDefaultLog() }
    /// 업데이트 뒤 근무 이어 가기 판정은 실행당 한 번이다(첫 저장 세션 활성화 끝에서).
    @ObservationIgnored var didEvaluateUpdateResume = false

    /// 3D 캐릭터 오버레이 표시 여부 (사용자 토글, UserDefaults 유지).
    var isOverlayEnabled: Bool = true
    /// 할 일 기능이 켜져 있는가(기본 켬). 캐릭터 클릭의 뜻을 가르는 유일한 값이다 —
    /// 켜면 보드 여닫기, 끄면 아파하기. 한 클릭에 두 뜻을 담지 않기 위한 설정이다.
    var isTodoEnabled: Bool = true
    /// 자동 근무 시작(넛지)이 켜져 있는가(기본 켬, 이 맥의 설정). 끄면 컴퓨터를 써도 근무가 저절로 시작되지 않고,
    /// 최근 자동 마감 세션의 30분 자동 재개도 함께 멈춘다 — 둘 다 넛지 발동 한 곳에서만 일어나기 때문이다.
    /// 자동 **종료**에는 짝 스위치를 두지 않는다(사장님 결정 2026-09-15): 끄는 순간 켜 둔 채 퇴근한 맥이
    /// 근무·순위·보상을 부풀리고, 끈 사람만 이득이라 결국 모두가 끄게 된다.
    var autoWorkStartEnabled: Bool = true
    /// 근무 시작·종료 전역 단축키를 쓰는가(기본 켬, v0.3.23). 자동 근무 시작과 같은 **이 맥의 설정**이라 서버로 보내지 않고
    /// 로그아웃에도 지우지 않는다 — 계정이 아니라 이 키보드와 이 맥에 깔린 다른 앱들(조합 충돌)에 대한 답이다.
    var workShortcutEnabled: Bool = true
    /// 전역 단축키 조합(기본 ⌃⌥⌘Space). 저장값이 깨졌거나 허용 안 되는 조합이면 복원 때 기본값으로 접는다.
    var workShortcut: WorkShortcut = .default
    /// 전역 등록의 실제 결과. **조정자(WorkShortcutCoordinator)만 쓴다** — 설정 화면은 읽기만 한다.
    /// 화면이 쓰면 "등록됐다"는 표시가 실제 등록과 갈린다.
    var workShortcutStatus: WorkShortcutStatus = .off
    /// 설정 창에서 새 조합을 기록하는 중인가. 이 동안 조정자는 전역 등록을 내린다(.paused).
    /// **저장하지 않는다** — 기록 중인 채로 저장되면 다음 실행이 전역 단축키가 멈춘 상태로 시작한다.
    var isRecordingWorkShortcut: Bool = false
    /// 위 넷 중 설정값(켜짐·조합·기록 중)이 바뀌었거나 다시 판정해 달라는(`requestWorkShortcutReapply`) 신호를
    /// 조정자에게 알리는 문. 관찰 대상 아님.
    @ObservationIgnored var onWorkShortcutSettingsChanged: (@MainActor () -> Void)?
    /// 0.4.9 A14 '팝업 열기' 단축키(#d_VM4YJpeQ0ITm "처음엔 꺼 두고, 설정에서 키를 정하면 켜지기"). **nil = 꺼짐**(처음 값) — 키를 정하면
    /// 켜지고 [끄기] 로 nil. 근무 단축키와 같은 이 맥의 설정이라 서버로 보내지 않고 로그아웃에도 지우지 않는다(`WorkTimerStorePopoverShortcut.swift`).
    var popoverShortcut: WorkShortcut?
    /// 팝업 단축키 전역 등록의 실제 결과. **조정자(PopoverShortcutCoordinator)만 쓴다.**
    var popoverShortcutStatus: WorkShortcutStatus = .off
    /// 설정 창에서 팝업 단축키를 기록하는 중인가. 저장하지 않는다(근무 쪽과 같은 까닭).
    var isRecordingPopoverShortcut: Bool = false
    /// 팝업 단축키 설정이 바뀌었다는 신호(조정자가 단다). 근무 단축키 쪽이 바뀌어도 함께 울린다 — 겹침 · 기록 중 내림이 서로 걸린다.
    @ObservationIgnored var onPopoverShortcutSettingsChanged: (@MainActor () -> Void)?

    /// 팝오버(MenuBarExtra 창) 표시 여부. 표시 감지(onAppear/창 노티)가 setMenuPresented 로 알린다.
    /// 관찰 대상이 아니다 — 티커/폴링 게이팅 판정에만 쓴다.
    @ObservationIgnored var isMenuPresented = false
    /// 지금 답을 기다리는 로그인 · 가입 요청(없으면 nil). 한 번에 하나만 보낸다(`beginAuthRequest`).
    @ObservationIgnored var authRequest: AuthRequestTicket?
    /// 팝오버를 마지막으로 닫은 시각(맥 셋째 판 §3 h2 pop-3 — 5분 지나 다시 열면 홈으로). `WorkTimerStorePopoverReturn.swift`.
    @ObservationIgnored var menuClosedAt: Date?
    /// 실행당 1회 전체 활성화(토큰 회전+멤버십 확정) 플래그. signOut/clearPersistedSession 에서 리셋.
    @ObservationIgnored var hasActivatedStoredSession = false
    /// 실행 킥(activateStoredSessionOnLaunch)의 Task 핸들. 팝오버 `.task` 가 이 Task 를 먼저 기다리는 이유는
    /// '활성화가 둘로 갈라져서'가 아니다 — hasActivatedStoredSession 이 첫 await 이전에 동기 래치되므로
    /// 두 번째 진입자는 항상 fast path 다. 진짜 이유는 fast path 의 confirmMembership 이 **아직 회전 전인
    /// 낡은 access token** 으로 나갔다가 401 을 만나면, withSessionRetry 가 킥과 **같은 낡은 refresh token 으로**
    /// 두 번째 grant 를 치기 때문이다. GoTrue 의 reuse-detection 창을 벗어나면 그 순간 근무 중 강제 로그아웃이 된다.
    /// 킥이 끝나면 스스로 nil 로 돌아간다(팝오버가 이미 끝난 Task 를 붙잡고 있을 이유가 없다).
    @ObservationIgnored var launchActivationTask: Task<Void, Never>?
    /// 멤버십이 확정적으로 판정된 적 있는지(소속 확인 성공 또는 정상 0행 무소속 확정). 첫 활성화가 오프라인/취소로
    /// 실패하면 false 로 남아, 재오픈 시 activateStoredSession 이 멤버십을 재확정하게 한다. signOut/clearPersistedSession 에서 리셋.
    @ObservationIgnored var membershipConfirmed = false
    /// 메뉴바 라벨 텍스트. 문자열이 실제로 바뀔 때만 대입해 라벨 무효화를 최소화한다.
    var menuBarTitle = ""

    /// 팝오버 표시 상태를 반영한다(idempotent — 중복 신호 무해).
    /// 열림: 낡은 초를 즉시 갱신하고 티커/리그를 재개. 닫힘: 티커 게이팅만 재평가.
    func setMenuPresented(_ presented: Bool) {
        guard isMenuPresented != presented else { return }
        isMenuPresented = presented
        if !presented { noteMenuClosedForHomeReturn() }
        if !presented, showsFirstRunMenuBarHint { showsFirstRunMenuBarHint = false }
        // 셋째 판 — 새 버전 띠를 펼쳐 보여 준 팝오버가 닫히면 그 버전을 '봤다'로 적는다(다음부터 접힌 한 줄 · `UpdateBannerMemory`).
        if !presented { UpdateBannerMemory.shared.popoverDidClose() }
        if presented {
            // 닫고 5분이 지나 다시 열면 하위 화면을 닫고 홈으로(맥 셋째 판 §3 h2 pop-3). 아래 '열린 패널 새로 받기'보다 먼저다.
            returnHomeIfClosedLong()
            // 닫힌 동안 얼어 있던 팝오버 시계를 여는 순간 되맞춘다(티커는 닫힌 팝오버에 이 값을 쓰지 않는다 — M1).
            displayNow = clock()
            // 닫힌 동안 끝난 [신고하고 차단]의 '신고만 됐다' 알림을 이제 띄운다(4초 타이머가 닫힌 동안 흘러가지 않게 — 덧붙임 M-8).
            showHeldGroupReportNotice()
            // 감속(60초) 중이던 티커를 1초 주기로 되돌린다 — 안 그러면 최대 60초 동안 초침이 멈춘 팝오버가 보인다.
            restoreTickerCadenceIfSlowed()
            stopTimerIfIdle()
            // 리그: **팝오버를 다시 여는 것도 '여는 경로'다.** 패널을 연 채 팝오버만 닫았다 여는 동선은 토글을
            // 지나지 않으므로, 여기가 비어 있으면 월요일이 지난 뒤 기본 화면이 지난주로 굳는다(v0.3.37 배포 차단).
            // 패널이 안 보여도 되돌린다 — '다음에 열 때 늘 이번 주부터'가 토글과 같은 규약이다.
            syncLeagueWeekToCurrent()
            if isLeaderboardVisible { loadLeaderboard() }
            if isTokenBoardVisible { loadTokenBoard() }
            // 대화 화면도 명부를 읽는다(머리의 상태·집중 표시 · [보내기] 잠금 — 2026-11-03). 두 화면은 상호 배타라 여는 순간 한 건이다.
            if isPokePanelVisible || isMessagePanelVisible { loadPokeDirectory() }
            // 내 집중을 다른 맥에서 껐을 수 있다 — 켜져 있다고 알 때만 한 행 GET 으로 맞춘다(`refreshMyFocusModeIfFocused`, 2026-11-03).
            if focusMode { Task { @MainActor in await refreshMyFocusModeIfFocused() } }
            if isMiniGamePanelVisible { loadMiniGameBoard() }
            // 지갑 화면(미션 · 울트라)도 같은 규약이다(v0.3.56 검토 수리). 미션 화면은 레일 칸이 되면서 팝오버를 닫았다 열어도
            // 그대로 떠 있는 화면이 됐는데, 주기 sync 는 **근무 중에만** 돈다(`syncUltraWalletIfDue` 의 startedAt 게이트) —
            // 근무 밖에서 패널을 열어 둔 사람은 다시 열어도 낡은 3시간 줄 · 주간 줄 · 잔량을 봤다. 이번 주 근무 줄은 이 sync 에
            // 얹힌 주간 조회가 채운다(1분 창이 막는다 — `syncUltraWallet`). 홈 화면 재오픈은 묻지 않는다(왕복을 늘리지 않는다).
            // 미션 화면을 연 채 다시 열었으면 이 sync 가 도전 미션(v0.3.58)도 함께 묻는다(미션 화면의 `.panelOpen`).
            if isMissionPanelVisible || isUltraPanelVisible { syncUltraWallet(reason: .panelOpen) }
            // 닫힌 동안 자정(KST)을 넘겼으면 그 사실을 적는다(v0.3.64) — 시계는 관찰 밖이라 이것이 없으면 다시 연 화면에 어제
            // [받기] · 레일 배지가 남는다. 요청 0건(새 날의 사실은 다음 조회 박자가 가져온다).
            noteDailyMissionRollover()
            // 오른쪽 줄 [산타] 칸이 끝난 행사에 남거나, 못 읽어 안 서는 일을 막는다(10분에 많아야 한 번 · 행사가 안 열린 때는 0건).
            refreshSantaBossStateForMenu()
            // 개인 기록: 패널이 열려 있으면 재조회하고, 닫혀 있어도 아직 한 번도 못 받았으면 조용히 받아 온다
            // — 월요일 첫 팝오버의 지난주 회고 배너는 retro 가 계산돼 있어야 뜨기 때문이다(실행당 1회 수준).
            // 주가 바뀌었으면(insightsWeekKey 불일치) 반드시 다시 계산한다 — needsInsightsReload 참고.
            if needsInsightsReload {
                loadInsights()
            } else {
                evaluateRetroBanner()
            }
            // 내 제보에 답장이 왔는지 **여는 순간 한 번** 묻는다(v0.3.14). 회고 배너와 같은 자리·같은 빈도다.
            // 폴링에 걸지 않는 이유는 `refreshFeedbackOpenCount` 주석 그대로 — 무료 플랜에 40명이 상시로
            // 물으면 그 자체가 요금제를 넘는다. 서버 RPC 가 아직 없으면 조용히 아무 일도 일어나지 않는다.
            refreshFeedbackReplyBadge()
            // 운영자에게만: 미해결 **신고** 건수를 여는 순간 한 번 묻는다(v0.3.34). 심사에 "접수한 신고는 24시간 안에
            // 확인합니다"라고 약속했는데 신고가 오는 곳은 폰이라, 운영자가 [제보] 화면을 열 때까지 기다리면 그 약속이 운영자의
            // 기억에 매인다. 팝오버를 안 여는 동안은 기존 15초 폴링 tick 이 5분에 한 번 묻는다(`refreshReportOpenCountIfDue`) —
            // 이 한 줄은 여는 순간의 레일 배지를 최신으로 맞출 뿐이다. 비운영자는 묻지도 않는다(가드는 그 함수 안).
            //
            // ★ [신고] 칸이 골라진 채 닫혔다면 **목록부터** 새로 받는다(2026-09-20 재검증 medium). 점이 알림 경로가 된 뒤의
            //   평소 흐름은 "점을 보고 연다"인데, 건수만 물으면 도착한 화면이 옛 목록이나 "받은 신고가 없어요"를 말한다 —
            //   점은 1을 말하는데 목록은 0을 말하는 화면이 된다. 목록 조회는 끝에 건수도 받으므로 두 번 묻지 않는다.
            //   [신고] 칸이 아니면 예전과 같다(제보 칸의 왕복 수는 한 번도 안 는다).
            if showsReportAdmin {
                reloadReportAdminIfShowing()
            } else {
                refreshReportOpenCount()
            }
            refreshEquippedCharacterIfStale()
            // 사람 아바타의 캐릭터 한 표(2026-09-20)를 같은 60초 스로틀로 — 남이 바꿔 입은 캐릭터가 이 맥 목록에 1분 안에 선다.
            // 새 폴링을 만들지 않는다(무료 플랜): 여는 순간뿐이다.
            refreshAppUserCharactersIfStale()
            // 팀원이 바꾼 주간 목표/이름/역할/참여코드를 팝오버 열 때 60초 스로틀로 재조회해 반영한다.
            refreshTeamMetaIfStale()
            // 내 주간 목표(A48 12-08) — 1분에 한 번 넘지 않게(서버 셈 함수가 하루씩 일곱 번 돈다) · 그룹을 바꿨으면 바로. legacy 는 0번.
            refreshPersonalWeeklyGoalIfStale()
            // 오목 받은 신청을 60초 스로틀로 한 번 본다(v0.3.27) — 창이 안 보일 때의 확인 시점 중 하나다.
            // v0.3.30 부터 근무 밖에서도 신청이 오므로 팝오버 배너·메뉴바 점의 신선도가 이 한 줄에 기댄다.
            gomoku.refreshInboxIfStale()
            // 체스 받은 신청도 같은 자리에서 본다(v0.3.44). 체스 폴링은 **창이 보일 때만** 돌고 창을 여는 길은
            // 미니게임 창의 문(v0.3.69 부터 사이드바) 하나뿐이라, 창을 안 연 사람에게는 이 한 줄과 소켓 신호가 신청을 아는 전부다.
            chess.refreshLobbyIfStale()
            // 1:1 테트리스 받은 신청도 같은 자리에서 본다(v0.3.60). 폴링이 창이 보일 때만 도는 것도 체스와 같아서, 창을 안 연
            // 사람에게는 이 한 줄과 소켓 신호가 신청을 아는 전부다.
            tetris.refreshLobbyIfStale()
            // 아잉 큐브 받은 초대도 같은 자리에서 본다(v0.3.69) — 폴링이 창이 보일 때만 도는 것도 같아서, 창을 안 연 사람에게는
            // 이 한 줄과 소켓 신호가 초대를 아는 전부다(공개 방 목록도 이 한 번으로 신선해진다).
            rummy.refreshLobbyIfStale()
            // 아잉 뒤집기 받은 신청도 같은 자리에서 본다 — 폴링이 창이 보일 때만 도는 것도 같아서, 창을 안 연 사람에게는
            // 이 한 줄과 소켓 신호가 신청(TTL 60초)을 아는 전부다.
            reversi.refreshLobbyIfStale()
            // 아잉 마작 받은 초대도 같은 자리에서 본다 — 창을 안 연 사람에게는 이 한 줄과 소켓 신호가 초대(방 TTL 10분)를 아는 전부다.
            mahjong.refreshLobbyIfStale()
            // 1:1 길건너 받은 신청도 같은 자리에서 본다 — 창을 안 연 사람에게는 이 한 줄과 소켓 신호가 신청을 아는 전부다.
            // 팝오버 열기는 **가벼운 로비**(`p_users` false — 사람 목록·전적 없이 받은 신청·진행 판만, CD/SPEC.md §6.3 CS-4)다.
            crossyDuel.refreshLobbyIfStale()
            // 1:1 알까기 받은 신청도 같은 자리 · 같은 가벼운 로비(`p_users` false — alkkagi/v2 SPEC §4.3 메뉴 스로틀 30초)다.
            alkkagi.refreshLobbyIfStale()
            // 아잉 윷놀이 받은 초대도 같은 자리에서 본다 — 폴링이 창이 보일 때만 돌아서, 창을 안 연 사람에게는 이 한 줄과 소켓 신호가
            // 초대(방 TTL 10분)를 아는 전부다(스로틀은 스토어의 로비 박자 20초).
            yut.refreshLobbyIfStale()
            // 아잉 줄다리기 받은 신청도 같은 자리에서 본다 — 폴링이 창이 보일 때만 돌아서, 창을 안 연 사람에게는 이 한 줄과 소켓 신호가
            // 신청(1분)를 아는 전부다(스로틀은 스토어의 로비 박자 20초).
            tug.refreshLobbyIfStale()
            // 언덕 드라이브 1:1 받은 신청도 같은 자리다 — 폴링이 창이 보일 때만 돌아서, 창을 안 연 사람에게는 이 한 줄과 소켓 신호가
            // 신청(1분)을 아는 전부다. 서버 문(`hill_duel_min_build`)이 닫혀 있으면 문 조회 한 번(10분 스로틀)만 하고 로비는 부르지 않는다.
            hillDuel.refreshLobbyIfStale()
            // 박치기 축구 1:1 받은 신청도 같은 자리다 — 서버 문(`bump_soccer_min_build`)이 닫혀 있으면 문 조회 한 번(10분 스로틀)만
            // 하고 로비는 부르지 않는다(언덕 꼴).
            bumpSoccerDuel.refreshLobbyIfStale()
            tankDuel.refreshLobbyIfStale()
            // 메시지 요약 + 이력을 60초 스로틀로 한 번 받는다(v0.3.30) — 대화 패널이 안 보여도 받는다: 안 읽음 점과
            // 메뉴바 점이 이력·요약 중 최신 쪽을 기준으로 계산되기 때문이다(unreadMessagePeerIDs).
            refreshMessageActivityOnMenuOpen()
            // 확성기 배너의 예비 경로(2026-10-30) — 소켓이 끊겨 'megaphone' 신호를 놓쳐도 여는 순간 5분 스로틀로 한 번 맞춘다.
            refreshMegaphoneBannerIfStale()
            // 지난 확성기 페이지(2026-11-11)를 연 채 닫았고 그동안 신호를 놓쳤으면 한 번 읽는다(놓친 신호가 없으면 0건).
            refreshMegaphoneFeedIfSignalMissed()
            // 그룹 대화방(그룹 개편): 닫힌 동안 미뤄 둔 읽기를 열린 규칙으로 · 연 채 닫은 방이 낡았으면 그 방 첫 쪽(문이 닫혀 있으면 0건).
            noteGroupChatMenuPresented()
            // 대화 패널이 떠 있는 채로 다시 열었으면 지금 보이는 대화를 읽음으로 올린다(들고 있는 이력 기준 — 새 이력이
            // 도착하면 그 응답 자리에서 한 번 더 판정한다).
            evaluateMessageReadMarking()
            // 팝오버 열림 시점에 내 월간 토큰을 게이트/스로틀 하에 1회 올리고, **그 뒤에** 내 순위판 행을 받는다.
            // 순서가 곧 기능이다(v0.3.36): 업로드가 이 맥의 값을 서버에 올린 **뒤에** 내 행을 받아야 '연 순간 자가 치유'가
            // 된다. 동시에 발사하면 조회가 업로드보다 먼저 닿아 한 주기 낡은 값이 고정된다.
            //
            // 여기서 로컬 스캔(tokenUsage.refreshIfStale)을 **부르지 않는다**: 같은 열림 이벤트에서 CheckMenuView 의
            // .task 가 이미 runRefreshLoop → refreshIfStale 을 돌리고 있어 중복이고, 무엇보다 이 함수는 테스트가
            // 직접 부르는 자리다(69곳). 여기서 스캔을 킥하면 토큰 스토어를 주입하지 않은 테스트가 전역 .shared 로
            // **개발자의 실제 홈 디렉터리**를 훑게 된다(렌더 테스트가 일부러 격리 인스턴스를 주입하는 것과 같은 이유).
            // 두 번째 줄은 **force 가 아니다**: 업로드가 실제로 닿았으면 래퍼가 이미 force 로 받아 스탬프를 찍었으므로
            // 이 호출은 즉시 반환한다(한 번 열 때 무거운 보드 RPC 가 두 번 나가지 않는다). 업로드가 게이트에 걸려
            // 아무것도 안 올렸을 때만 300초 스로틀 하에 내 행을 새로 받는다.
            Task { @MainActor [weak self] in
                guard let self else { return }
                await uploadTokenUsageIfNeeded()
                await loadMyTokenRowIfDue()
                // 팝오버를 연 순간 리밋도 한 번 당긴다(v0.3.45). **force 지만 스토어의 5분 하한은 지킨다** —
                // Claude 의 사용량 엔드포인트가 5분에 5회로 막기 때문에, 하한이 없으면 팝오버 여닫기만으로
                // 사용자 계정이 5분간 429 에 잠긴다(실측 2026-10-07).
                await refreshAILimitsIfNeeded(force: true)
            }
        } else {
            // 회고 배너는 '이번 팝오버의 안내'다 — 창이 닫히면 내린다. 표시 시점에 이번 주 몫을 이미 소비했으므로
            // (markRetroBannerDisplayed) 다음 오픈의 evaluateRetroBanner 는 이 배너를 다시 올리지 않고,
            // 그 자리를 새 버전 안내 같은 다음 순위 배너가 쓴다. 아직 그려지지 못한 배너(더 급한 배너에 밀린
            // 경우)는 키가 소비되지 않아 다음 오픈에서 다시 올라온다.
            if showsRetroBanner { showsRetroBanner = false }
            // 사람 프로필 카드(2026-12-05)는 '이번 팝오버의 덮개'다 — 다시 열었을 때 낡은 카드가 서지 않게 닫는다(인계 6-9).
            closePersonProfile()
            // 받기 연출(v0.3.58)은 **그 순간**의 것이다 — 남겨 두면 다시 열 때 새로 그려진 줄이 지난 "+50"을 또 띄운다.
            // 받기 실패 문장도 그 순간의 것이다(다시 열면 화면이 새로 묻는다).
            clearMissionClaimBursts()
            clearMissionClaimFailures()
            // 미니게임은 v0.2.46 에 별도 창으로 나갔다 — 팝오버가 닫혀도 창의 판은 계속돼야 하므로 여기서
            // 끝내지 않는다. 창의 정지 신호는 `CheckMiniGameWindowController` 의 닫힘·포커스 상실이다.
            stopTimerIfIdle()
        }
    }

    /// 팝오버를 열 때 개인 기록(히트맵/회고)을 다시 계산해야 하는지(결정적 검증 지점).
    /// 1) 패널을 보고 있으면 늘 최신으로, 2) 아직 한 번도 못 받았으면 회고 배너 판정을 위해 조용히 한 번,
    /// 3) **주가 바뀌었으면 반드시** — WeeklyRetro 는 계산 시점의 now 로 '지난주'를 정하므로, 앱을 켜 둔 채
    ///    주가 넘어가면 store.retro 가 이전 주에 고정된다. 그 상태로는 월요일 첫 팝오버의 회고 배너가
    ///    (첫 로드 때 retro 가 nil 이었다면) 영영 뜨지 않고, 반대로 낡은 회고로 잘못 뜨기도 한다.
    ///    메뉴바 앱은 잠자기로 수 주 연속 살아 있는 것이 정상이라 재시작으로 자연 치유되지 않는다.
    var needsInsightsReload: Bool {
        isInsightsPanelVisible || !insightsLoaded || insightsWeekKey != RetroWeekKey.current()
    }

    /// 리액션 트리거 싱크. 오버레이 컨트롤러가 연결해 마일스톤/팀원 인사를 엔진으로 흘린다(관찰 대상 아님).
    @ObservationIgnored var onReactionTrigger: ((ReactionKind) -> Void)?
    /// 마일스톤 1일 1회 기록기. init 에서 defaults 로 초기화한다.
    @ObservationIgnored var milestoneTracker: MilestoneTracker!
    /// 팀원 출근 인사(offWork→working) 전이 감지기. 로그아웃 시 reset.
    @ObservationIgnored var greetingDetector = TeammateGreetingDetector()
    /// 팀 주간 목표 완료 상태의 직전 관측값. nil=첫 로드(전이로 치지 않음). false→true 로 바뀌는 순간만 축하.
    @ObservationIgnored var teamGoalComplete: Bool?

    // 잠자기/깨어남 옵저버 토큰. 보관해 두어 필요 시 해제할 수 있게 한다(클로저는 [weak self] 라 수명 자체는 안전).
    @ObservationIgnored private var sleepObserverToken: NSObjectProtocol?
    @ObservationIgnored private var wakeObserverToken: NSObjectProtocol?
    @ObservationIgnored private var observedWorkspaceCenter: NotificationCenter?

    // ── 깨움 결합 게이트 (v0.2.38 M7) ──
    /// 네트워크 경로 관측자(주입점). **nil 이면 게이트가 없다** = 깨움 즉시 예전 순서. 테스트 프로세스의 기본값이 nil 이고
    /// 프로덕션은 defaultNetworkPath 가 NWPathMonitor 관측자를 채운다 — 리얼타임 전송자의 nil 규약과 같은 모양이다
    /// (주입을 잊은 테스트가 실제 경로 모니터를 띄우지도, 그 비동기 순서에 흔들리지도 않는다).
    @ObservationIgnored var networkPath: NetworkPathObserving? = WorkTimerStore.defaultNetworkPath()
    /// 결합 대기 상한(초). 넘기면 결합 여부와 무관하게 진행한다 — **영구 대기 금지**(관측자가 무엇이든 스토어가 상한을 건다).
    @ObservationIgnored var wakeGateTimeoutSeconds: TimeInterval = 10
    /// 상한 타이머의 잠(주입). passwordResetSleep 과 같은 규약 — 테스트가 짧게 줄인다.
    @ObservationIgnored var wakeGateSleep: @Sendable (TimeInterval) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 서 있는 게이트. 열리면(결합 또는 상한) 스스로 nil 이 되고 붙잡아 둔 루프를 되살린다(releaseWakeGate).
    @ObservationIgnored var wakeGateTask: Task<Void, Never>?
    /// 게이트가 내려 둔 루프들. 열릴 때 refresh 루프는 **본문 먼저**로, 찔림 폴링은 평소대로 다시 세운다.
    @ObservationIgnored var refreshLoopHeldByWakeGate = false
    @ObservationIgnored var pokePollHeldByWakeGate = false
    /// 게이트 뒤 첫 폴링 본문의 되맞춤 자리에서 넣을 리얼타임 `.didWake` 가 남아 있는가.
    @ObservationIgnored var wakeRejoinPending = false

    /// 마지막으로 팀 상태(work_statuses 4 GET)를 **성공적으로** 받은 시각 — 팝오버 재오픈 15초 스로틀(Q10)의 근거.
    /// v0.2.38 δ 가 이 파일을 못 고쳐 Sync 확장의 약참조 측면 표로 심었던 값을 저장 프로퍼티로 이관했다. 관찰 대상 아님.
    @ObservationIgnored var lastTeamStatusAt: Date = .distantPast
    /// 마지막으로 **성공한** 하트비트 시각(주입 시계) — p_heartbeat=true 인 work_tick 성공, 또는 레거시 하트비트
    /// (sendHeartbeatIfWorking 의 상태 upsert·입력 보고) 성공. work_tick 과부하 중 레거시 하트비트를 한 건 보낼지 가르는
    /// 유일한 근거다(WorkTimerStoreSync `overloadHeartbeatMaxGapSeconds`). 관찰 대상 아님.
    @ObservationIgnored var lastHeartbeatSucceededAt: Date = .distantPast
    /// 마지막으로 레거시 하트비트(상태 upsert·입력 보고)를 **시도한** 시각(주입 시계) — 성공·실패 모두. 과부하 중 구조
    /// 하트비트를 120초에 한 번으로 묶는 두 번째 근거다(성공만 보면 실패가 이어지는 동안 매 틱 나간다). 관찰 대상 아님.
    @ObservationIgnored var lastHeartbeatAttemptAt: Date = .distantPast

    var snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)

    /// 이 스토어의 '지금'. 프로덕션은 항상 `Date()` 라 동작이 바이트 하나 달라지지 않고, 테스트만 갈아 끼운다.
    ///
    /// 왜 필요한가(이 주입점의 전부다): 자리 비움 자동 마감과 되돌리기의 계약은 **KST 자정 클리핑**을 지난다
    /// (마감분의 '오늘 몫' = seen − max(sessionStart, koreanDayStart)). 그래서 그 계약을 검증하는 테스트가
    /// 벽시계 그대로 돌면 **하루 중 언제 실행되는가**에 따라 기대값이 무너진다: KST 00시대에는 2시간 전 시작이
    /// 자정으로 잘려 '오늘 몫'이 0 근처로 붕괴하고, 픽스처를 만든 시각(URLProtocol 워커 스레드)과 스토어가
    /// 판정한 시각 사이의 지연이 그대로 오차가 된다. 실제로 매일 밤 00:00~02:00 사이에 이 테스트가 빨갛게
    /// 떴다(정오에 돌리면 통과 — 그게 시각 의존의 증거다).
    /// 시계를 주입하면 픽스처와 스토어가 **같은 '지금'** 을 쓰게 되어 그 축이 통째로 사라진다.
    /// 주입 범위는 이 계약이 지나는 경로(자동 마감 · 되돌리기 · 흡수 · 배너 유예 · 틱)로 한정한다.
    @ObservationIgnored var clock: () -> Date = { Date() }

    /// **팝오버 시계.** CheckMenuView 의 초 단위 잎(큰 타이머·주간 게이지·팀원 행·쿨타임)이 읽는 '지금'이다.
    /// v0.2.38(M1)부터 티커는 **팝오버가 열려 있을 때만** 이 값을 매초 대입한다 — 닫혀 있어도 뷰 트리는 상주하므로
    /// 그 상태의 대입은 보이지 않는 화면을 매초 재평가·재레이아웃시킬 뿐이었다(계측: 유휴 main 스레드 1.06%,
    /// 15초 샘플 NSHostingView.layout 22~115회). 닫힌 동안 얼어 있다가 setMenuPresented(true) 가 여는 순간
    /// 즉시 되맞추므로 사용자에게는 보이지 않는다.
    /// 그래서 이 값은 **표시 전용**이다: 메뉴바 라벨·마일스톤·자동 마감·복원/흡수 경로는 이 값이 아니라 `clock()` 을
    /// 쓴다(todayDuration(at:)). 얼어 있는 시계로 정책을 판정하면 닫힌 팝오버가 곧 멈춘 근무 기록이 된다.
    var displayNow = Date()
    /// **오버레이 시계.** 캐릭터 패널의 타이머 라벨이 읽을 '지금'(팝오버 시계와 분리 — 둘이 한 값이면 한쪽만 보일 때도
    /// 두 표면이 함께 무효화된다). 티커는 **패널이 보일 때**(overlayClockIsShowing = 오버레이 켜짐 && 근무 중)만
    /// 매초 대입한다. 라벨은 overlayTodayDuration 을 읽는다(CheckCharacter3DView 전환은 β2 완료 후).
    var overlayNow = Date()
    var displayName: String
    var email: String
    var password = ""
    var syncMessage: String
    var teamMembers: [TeamMemberStatus] = []
    // 멀티팀 상태.
    // teamName: 로그인 후 내 팀 이름(미확정 시 "팀"). currentTeamID: 확정된 내 팀 id(무소속이면 nil).
    // teamRole: 확정된 내 역할(owner/member, 무소속이면 nil).
    var teamName = "팀"
    var currentTeamID: String?
    var teamRole: String?

    // (레거시 호환) 초대코드 흐름 전의 가입 뷰/렌더 테스트가 아직 참조하는 팀 목록/선택 상태.
    // 새 가입 흐름은 팀 목록을 노출하지 않으므로 이 값들은 채우지 않는다(형만 유지).
    var teamDirectory: [TeamDirectoryEntry] = []
    var selectedSignupTeamID: String?

    // 초대코드 기반 가입/합류 상태.
    // signupTeamCode: 코드 입력 바인딩. joinPreview: 미리보기 결과(nil=미확인/불일치). joinPreviewMessage: 상태 문구.
    // isCreateTeamMode: 가입 화면 코드 입력 ↔ 팀 만들기 전환. createTeamName/createTeamGoalHours: 팀 만들기 폼.
    // createdTeamCode: 방금 만든 팀의 참여코드(공유 안내용). myTeamInviteCode: owner 일 때만 채워짐.
    var signupTeamCode = ""
    var joinPreview: TeamJoinPreview?
    var joinPreviewMessage = ""
    var isCreateTeamMode = false
    var createTeamName = ""
    var createTeamGoalHours = 60
    var createdTeamCode: String?
    var myTeamInviteCode: String?
    /// 가입 화면에서 고른 소속 센터의 **서버값**(`"seoul"`/`"busan"`). **nil = 미선택이 기본이다.**
    ///
    /// 기본값을 서울로 두지 않는 이유가 이 필드의 존재 이유 전부다: 그러면 부산센터 연수생이 아무것도
    /// 안 하고 서울로 잡히고, 본인은 자기가 뭘 고르지 않았다는 사실조차 모른다(40명 전원이 서울인
    /// 지금은 그 실수가 한동안 안 보인다). 미선택이면 가입 버튼이 막힌다 — canSubmitSignUp.
    var signupCenter: String?
    // 코드 미리보기 재입력 경합 방지용 세대 카운터(세션과 무관 — 비로그인에서도 쓰므로). 마지막 요청만 반영한다.
    var previewGeneration = 0
    // 헤더 주간 목표 편집 인라인 행이 펼쳐져 있는지. 뷰 로컬 @State 였으나, 이 행이 헤더를 90pt 넘게 부풀려
    // 창 높이 상한 계산에 반드시 필요하므로 스토어로 올렸다(CheckMenuView 의 목록 행수 예산이 이 값을 읽는다).
    var isEditingWeeklyGoal = false
    // 팀 주간 목표시간(초). 출처는 오직 teams.weekly_goal_hours(멤버십 조회 시 확정). 앱은 읽기 전용이다.
    // confirmMembership 성공 시 서버 값으로 갱신하고, signOut/무소속이면 기본값으로 되돌린다.
    var teamGoalSeconds = TeamWeeklyGoal.defaultGoalSeconds
    // 목표 write 세대 토큰. updateTeamGoal 성공 시 +1 한다. refreshTeamMeta/confirmMembership 은 fetch 발사 전
    // 이 값을 캡처하고, 응답 반영 시 값이 바뀌었으면(그 사이 새 목표를 write) teamGoalSeconds 대입만 건너뛴다 —
    // 이미 in-flight 였던 낡은 멤버십 응답이 방금 바꾼 목표를 되돌리는 스냅백(80h→40h)을 막는다. 관찰 대상 아님.
    @ObservationIgnored var teamGoalWriteGeneration = 0
    // 서버 미반영 근무 조작의 FIFO 큐. 단일 슬롯이 아니라 큐라, in-flight 중 들어온 반대 조작이나
    // 오프라인에서 쌓인 여러 세션이 유실되지 않고 순서대로 재생된다. 각 항목은 자체 세션 정보를 동봉해
    // currentSessionID 변화와 무관하게 정확히 재생된다.
    //
    // **didSet 으로 defaults 에 영속한다(v0.2.36).** 메모리 전용이던 시절엔 오프라인 중 앱 종료/크래시가
    // 미반영 근무를 통째로 지웠다 — 큐가 곧 서버 쓰기이므로 그 소실은 근무 기록의 영구 소실이다.
    // 대입·append·removeFirst·removeAll(소유자 필터) 전부가 이 관찰자를 지나므로 변이 지점마다
    // 저장 호출을 흩뿌리지 않는다(한 곳이라 새 변이 경로도 자동으로 안전하다).
    // 재생 안전: 크래시 시점에 따라(서버 실행 뒤, removeFirst 영속 전) 같은 항목이 이중 재생될 수 있으나
    // start POST 는 ignore-duplicates, stop PATCH 는 세션 id 필터라 서버 멱등으로 무해하다.
    var pendingItems: [PendingWorkItem] = [] {
        didSet { persistPendingWorkQueue() }
    }
    /// 큐/진행 중 근무의 소유 계정(userID). 강제 로그아웃은 큐를 비우지 않고 이 값만 남기므로, 다음 로그인에서
    /// adoptWorkStateOwner 가 같은 계정이면 이어받고 다른 계정이면 버린다. 관찰 대상이 아니다(뷰가 읽지 않음).
    @ObservationIgnored var workStateOwnerUserID: String?

    // 팀 리그(이번 주 팀별 근무시간) 페이지 상태.
    // leaderboard: 1인당 평균 근무시간 내림차순(동률 시 이름)으로 정렬한 팀 목록. isLeaderboardVisible: 리그 페이지 노출 여부.
    // 페이지가 열려 있는 동안 30초 refresh 루프가 함께 갱신하고, signOut 시 둘 다 초기화한다.
    var leaderboard: [TeamLeaderboardEntry] = []
    var isLeaderboardVisible = false

    // ── 지난 주 보기 (v0.3.37) ── 토큰 순위판의 tokenBoardMonth 계열을 그대로 본뜬 자리다.
    /// 보고 있는 주(KST 월요일 'YYYY-MM-DD'). 기본은 이번 주고 ◂ ▸ 로 6주 전까지 갈 수 있다(미래 불가).
    /// **오프셋(Int)이 아니라 절대 주 키를 든다** — 이유는 `TeamLeagueWeekNavigator` 머리말 참고(주 롤오버).
    var leagueWeekKey: String = TeamLeagueWeekNavigator.currentKey()
    /// **그 주를 고른 시점의 '이번 주'.** 주 롤오버(앱을 켜 둔 채 월요일 0시를 넘김)를 사용자가 일부러 고른 과거 주와
    /// 가르는 단 하나의 값이다 — `leagueWeekKey != currentKey()` 만 보면 ◂ 로 지난주를 보는 사람을 30초마다
    /// 이번 주로 되돌려 버린다. 이 값이 현재 주와 어긋났을 때만 '기준선 자체가 바뀐 것'이다.
    /// 관찰 대상 아님(뷰가 읽지 않는다 — 읽는 것은 항상 leagueWeekKey 다).
    @ObservationIgnored var leagueWeekAnchor: String = TeamLeagueWeekNavigator.currentKey()
    /// 주별 캐시. ◂ ▸ 를 오가도 빈 목록이 깜빡이지 않게 **직전에 본 표를 그대로 두고** 새 응답으로 갈아 끼운다
    /// (토큰 순위판은 달을 옮길 때 비우는데, 거기엔 캐시가 없어서다. 과거 주는 종료된 세션만 세는 **거의 고정된 값**이라
    /// 캐시가 낡을 여지가 그만큼 작다). 주가 넘어가면 통째로 버린다.
    var leagueWeekCache: [String: [TeamLeaderboardEntry]] = [:]
    /// 조회 중 표시. **과거 주에서만 화면에 쓴다** — 이번 주 빈 목록 문구는 예전 그대로(unfilteredCount/fallbackStatus)다.
    var leagueLoading = false
    /// 마지막 조회가 실패로 끝났다. 같은 이유로 과거 주에서만 화면에 쓴다(이번 주는 syncMessage 가 예전처럼 말한다).
    var leagueFailed = false
    /// 서버가 `p_week_offset` 을 아는가. false 면 **주 이동 UI 를 통째로 접는다** — 앱이 db push 보다 먼저 나가는
    /// 창에서 옛 서버는 과거 주를 줄 수 없고, 그때 화살표를 남겨 두면 눌러도 이번 주 표가 과거 주 제목을 달고 뜬다.
    /// 조회마다 다시 판정한다(서버가 고쳐지면 그 다음 조회에서 곧바로 살아난다 — takePokes 와 같은 판단).
    var leagueWeekOffsetSupported = true

    // 팀원 이번 달 AI 토큰 순위 페이지 상태. isLeaderboardVisible 과 상호 배타(하나 열면 다른 것 닫기).
    // tokenBoard: total 내림차순(동률 이름)으로 정렬한 팀원 엔트리. 페이지가 열려 있는 동안 30초 refresh 루프가 갱신하고,
    // signOut 시 함께 초기화한다. 업로드 게이트 상태(마지막 업로드 값/시각)는 관찰 대상이 아니다.
    var tokenBoard: [TokenBoardEntry] = []
    var isTokenBoardVisible = false
    // 보드 첫 성공 로드 여부. 빈 목록일 때 '아직 아무도 안 올림'(로드 완료) 과 '로드 전/실패'(fallbackStatus) 를 구분한다.
    var tokenBoardLoaded = false
    // 지금 보드 조회가 날아가 있는지. ‹ › 월 이동은 목록을 비우고 다시 로드하므로 그 사이 빈 목록 자리에
    // 동기화 문구("동기화됨")가 뜨지 않고 "불러오는 중…"이 뜨게 하는 구분값이다.
    var tokenBoardLoading = false
    /// 마지막 보드 조회가 (취소가 아닌) 실패로 끝났는지. 이 값이 없던 시절엔 월 이동 중 조회가 실패하면
    /// (로드 전 + 진행중 아님 + 빈 목록) 본문 자리에 syncMessage("동기화됨"·"근무 재개됨" 등 무관한 문구)가
    /// 그대로 떴고 재시도 수단도 없었다 — 개인 기록(insightsFailed)과 같은 대칭으로 갈라 준다.
    /// 재조회 시작(performLoadTokenBoard 진입)과 성공에 내려간다.
    var tokenBoardFailed = false
    /// 팝오버 토큰 행 전용 **현재 달 고정** 서버 행(v0.3.36). `tokenBoard` 와 **절대 공유하지 않는다** — 그쪽은 ‹ › 로
    /// 달이 움직여서, 8월 보드를 보다 닫고 나오면 팝오버가 8월 총합을 그리게 된다.
    /// 이 값이 있으면 팝오버 행은 로컬 산식 대신 이 `total` 을 그린다(공유 Codex 계정 사용자의 개인 표시 == 순위표).
    var myTokenRow: TokenRowServerValue?
    /// 마지막 내 행 조회 시각(300초 스로틀 기준). 관찰 대상 아님.
    @ObservationIgnored var lastMyTokenRowFetchAt: Date = .distantPast
    /// 지금 떠 있는 `token_usage_board` 조회(stab-l6) — 같은 달·같은 세대 조회는 이 응답에 붙는다(`fetchTokenBoardCoalesced`). 관찰 대상 아님.
    @ObservationIgnored var tokenBoardFetchInFlight: TokenBoardFetchInFlight?
    /// 직전 월간 업로드가 **실제로 서버에 닿았는가**. 업로드 결정 로직(주입 오버로드)은 이 플래그만 세우고,
    /// 왕복은 얇은 래퍼가 한다 — 그래야 주입 오버로드를 직접 부르는 기존 테스트에 새 네트워크 호출이 생기지 않는다.
    /// 관찰 대상 아님.
    @ObservationIgnored var didUploadTokenUsage = false
    /// 내 행 영속 키. **영속하는 이유**: 이게 없으면 재시작 후 첫 조회가 닿기까지 공유 사용자에게 부푼 로컬값이
    /// 한 번 떴다가 뚝 떨어진다. 11명에게 앱 내 안내를 넣지 않기로 했으므로(2026-09-22 사용자 결정) 그 깜빡임을
    /// 설명해 줄 자리가 화면에 없다 — 그래서 깜빡임 자체를 없앤다.
    nonisolated static let myTokenRowKey = "check.tokenBoard.myRow"
    /// 마지막으로 서버에 올린 월간 사용량. 변경 게이트 기준(같은 값이면 재업로드 안 함). 관찰 대상 아님.
    @ObservationIgnored var lastUploadedUsage: TokenUsageMonthly?
    /// 마지막으로 서버에 올린 계정 집계 키("월합|누적|상태"). usage 가 그대로여도 이 키가 바뀌면 올린다 —
    /// 계정 버킷은 로컬 로그와 무관하게 자라므로(다른 기기·클라우드) 변경 게이트가 usage 만 보면 계정값이 서버에 영영 안 간다.
    @ObservationIgnored var lastUploadedAccountKey: String?
    /// 마지막으로 일별 표(token_usage_device_daily)에 올린 날짜별 값(v0.2.41 토큰 잔디). 월간 upsert 가 성공한 직후 이 맵과
    /// 현재 값을 비교해 **바뀐 날만** 배열로 올린다(처음엔 전부). 성공에만 갱신 — 실패한 날은 다음 주기에 그대로 재시도된다.
    /// 로그아웃에 비운다(다음 계정은 처음부터). 관찰 대상 아님.
    @ObservationIgnored var lastUploadedDaily: [String: TokenUsageDailyValue] = [:]
    /// 위 장부를 마지막으로 **전량 재기준(rebaseline)** 한 KST 날짜. 하루가 바뀌면 장부를 비워 그 달치를 통째로 다시 올린다.
    /// 이유(리뷰 P2): 장부는 "204 를 받았다"만 알 뿐 "서버에 실제로 저장됐다"는 모른다 — 수집 거부 트리거는 행을 조용히
    /// 버리고도 204 를 준다. 운영자가 수집을 껐다(purge 로 행 삭제) 다시 켜면 앱은 그 사이 설정을 다시 읽지 않으므로
    /// (loadTokenUsagePrivacyIfNeeded 는 세션당 1회) 장부가 "이미 올렸다"고 막아 그 날들이 앱 재시작 전까지 복원되지 않았다.
    /// 하루 1회 전량 재업로드면 어떤 경로로 서버와 어긋났든 24시간 안에 스스로 수렴한다(현재 월 최대 31행 = 요청 2건).
    /// 관찰 대상 아님.
    @ObservationIgnored var lastUploadedDailyBaselineDay: String?
    /// 직전 일별 업로드가 (스키마 부재가 아닌) 실패로 끝나 **다시 보내야 하는가**(리뷰 P2). 월간 변경 게이트는 usage/계정 키만
    /// 보므로, 일별만 실패한 뒤 사용자가 AI 를 더 쓰지 않으면 `guard changed` 에서 되돌아가 재시도 자체가 오지 않았다
    /// (그 날 행은 앱 재시작 전까지 안 올라가고, 달이 바뀌면 월 접두어 필터가 그 날을 빼 서버에 영구 구멍이 남는다).
    /// 성공에 내린다. 스키마 부재(마이그레이션 미적용)에는 세우지 않는다 — 배포로만 풀리는 항구적 실패라 60초마다
    /// 되짚어도 고쳐지지 않고, 운영자 신호는 이미 syncMessage 로 떴다. 관찰 대상 아님.
    @ObservationIgnored var tokenDailyRetryPending = false
    /// 마지막 업로드 시도 시각. 60초 스로틀 기준(난사 방지). 관찰 대상 아님.
    @ObservationIgnored var lastTokenUploadAt: Date = .distantPast
    /// 마지막으로 **서버에 올라간** AI 리밋 행들의 지문(v0.3.45 · `AILimitUploadLedger.fingerprint`).
    /// 같으면 보내지 않는다. 실패 시 갱신하지 않아 다음 주기가 재시도한다. 관찰 대상 아님.
    @ObservationIgnored var lastUploadedAILimits: String?
    /// 마지막 **배경** 토큰 스캔 시각(팝오버가 닫힌 근무 중에 도는 저빈도 경로, refreshTokenUsageInBackgroundIfDue).
    /// 업로드 스로틀과 따로 두는 이유: 저쪽이 재는 것은 '서버 왕복'이고 이쪽이 재는 것은 **전량 파일 순회**다 —
    /// 비싼 쪽이 이 스탬프고, 60/600초 주기의 유일한 근거다. 앱 재시작마다 초기화돼도 무해하다
    /// (첫 틱에 한 번 더 도는 것뿐). 관찰 대상 아님.
    @ObservationIgnored var lastBackgroundTokenScanAt: Date = .distantPast
    /// 마지막으로 하트비트로 보고한 스캔 시각. 같은 스캔을 두 번 보고하지 않게 하는 변경 게이트다
    /// (lastUploadedUsage 와 같은 규약 — 성공에만 갱신해 실패는 다음 주기가 그대로 재시도한다). 관찰 대상 아님.
    @ObservationIgnored var lastTokenScanHeartbeatAt: Date?

    // 토큰 순위판이 보고 있는 월(KST 'YYYY-MM'). 기본은 이번 달이고 ‹ › 로 과거 달을 볼 수 있다(미래로는 불가).
    // 패널을 닫으면 이번 달로 되돌린다 — 다음에 열 때 늘 현재 달부터 보이게.
    var tokenBoardMonth: String = TokenUsageMonthKey.current()

    // ── 미니게임 창 (v0.2.46) ── 별도 NSWindow 라 팝오버 패널들과 **상호 배타가 아니다**(공존한다).
    //    이 플래그는 '창이 열려 있다'는 뜻이고, 레일 진입 버튼의 하이라이트와 순위 재조회 게이트로 쓴다.
    var isMiniGamePanelVisible = false
    /// 미니게임 창 사이드바에서 들어간 대결 창(2026-11-03 대표 요청 ⑧). 사람이 그 대결 창을 닫으면 미니게임 창이 다시 뜬다
    /// (`duelWindowDidClose` — 들어갈 때 '대결 창 먼저, 미니게임 창 나중'으로 바꿔 넘어간 것의 되돌림). 화면이 읽지 않으므로 관찰하지 않는다.
    @ObservationIgnored var miniGameDuelReturn: MiniGameDuelDoor?
    /// 값이 바뀌면 게임 잎 뷰가 진행 중인 판을 즉시 끝낸다(MiniGameHost.interruptToken). 팝오버가 닫혀도 뷰 트리는 상주하고
    /// isMenuPresented 는 관찰 대상이 아니라서, **판을 끝내는 신호는 관찰 가능한 이것 하나뿐**이다 — setMenuPresented(false)·
    /// closeMiniGamePanel·selectMiniGame·로그아웃이 올린다. 60Hz 게임 상태는 여기 두지 않는다(잎 뷰 @State).
    /// 게임을 멈추는 **관찰 가능한 신호는 이제 둘**이다(0.3.62) — 끝내는 이것과, 아래에서 멈추기만 하는
    /// `miniGamePauseRequestToken`. 끝내려는 자리가 아래 토큰을 올리면 판이 안 끝나고, 그 반대면 고친 제보가 돌아온다.
    var miniGameInterruptToken = 0
    /// 값이 바뀌면 화면이 진행 중인 판을 **일시정지**한다(끝내지 않는다 — 0.3.62). 올리는 곳은 미니게임 창이
    /// 키를 잃는 순간 하나뿐이다(`CheckMiniGameWindowController.windowDidResignKey` → `requestMiniGamePause()`).
    /// 0.3.61(build 114)까지는 그 자리가 위의 interruptToken 을 올려 판을 통째로 끝냈고, 실사용자가
    /// "테트리스 일시정지하고 다른 창을 클릭하면 아예 끝나버려요"로 제보했다. 토큰을 **나눠 두는** 이유는
    /// '끝내라'는 되돌릴 수 없고 '멈춰라'는 되돌릴 수 있다는 것이다 — 한 토큰에 두 뜻을 담으면 받는 쪽이
    /// 어느 뜻인지 못 가린다. 멈출지 말지는 화면이 정한다(`CheckMiniGameWindowView.PauseState.resigningKey`).
    var miniGamePauseRequestToken = 0
    /// 마지막으로 고른 게임(UserDefaults 영속, 기본 타이밍 바).
    var miniGameKind: MiniGameKind = .timingBar
    /// 오늘(KST) 순위(RPC 행 자체 완결). 종류 전환·로그아웃에 비운다. 3플래그 규약은 tokenBoard 와 같다.
    var miniGameBoard: [MiniGameBoardEntry] = []
    var miniGameBoardLoaded = false
    var miniGameBoardLoading = false
    var miniGameBoardFailed = false
    /// 어제 1등(상품 표시). 순위 조회와 같은 자리에서 **독립 실패**로 받는다.
    var miniGameYesterdayWinner: MiniGameWinner?
    /// 순위 열이 보여 주는 판 [오늘 | 역대](v0.3.67). **앱이 떠 있는 동안만** 기억한다 — 영속하지 않고, 로그아웃도 되돌리지
    /// 않는다(계정이 아니라 이 앱 실행의 보기 선택이다). 어제 1등 카드·상금 안내는 오늘 판에만 있다.
    var miniGameBoardScope: MiniGameBoardScope = .today
    /// 지금 고른 게임의 **역대** 최고 순위(사람마다 한 줄 — `minigame_alltime_board`). 3플래그 규약은 오늘 순위와 같다.
    /// 종류 전환·로그아웃에 비운다.
    var miniGameAllTimeBoard: [MiniGameAllTimeEntry] = []
    var miniGameAllTimeLoaded = false
    var miniGameAllTimeLoading = false
    var miniGameAllTimeFailed = false
    /// 서버에 함수가 아직 없다(PGRST202 · 본문 없는 404 — 앱이 db push 보다 먼저 나간 창). **실패가 아니다** — [다시 시도]
    /// 없이 "준비 중" 한 줄을 그린다(사용자가 고칠 수 없는 일에 실패 문구를 쓰지 않는다).
    var miniGameAllTimeUnavailable = false
    /// 지금 들고 있는 역대 표가 **어느 게임의 최신 응답인가.** nil 이면 다음에 [역대] 를 열 때 다시 받는다 —
    /// 게임을 바꿨거나, [오늘] 을 보는 사이 그 게임 판이 기록돼 표가 낡았다(새 개인 최고가 들어갔을 수 있다).
    /// 화면은 이 값을 그리지 않는다(관찰 대상 아님).
    @ObservationIgnored var miniGameAllTimeFreshKind: MiniGameKind?
    /// 역대 표가 **낡았다고 표시된 횟수**(v0.3.67 — 판 기록 · 게임 전환이 올린다). 받기를 시작할 때 이 값을 쥐고, 응답이 왔을 때
    /// 그 사이 올랐으면 그 응답을 '최신'으로 표시하지 않는다 — 제출 **전에** 떠난 받기가 제출 **뒤에** 닿아 최신 표시를 다시
    /// 세우면, [역대] 로 넘어가도 새 개인 최고가 빠진 표를 안 받는다(검토 지적 2026-10-27).
    @ObservationIgnored var miniGameAllTimeInvalidation = 0
    /// 역대 표 받기의 일련번호와, 마지막으로 **반영한** 받기의 번호. 늦게 닿은 옛 받기가 새 받기의 표를 덮지 않게 한다.
    @ObservationIgnored var miniGameAllTimeFetchSerial = 0
    @ObservationIgnored var miniGameAllTimeAppliedSerial = 0
    /// **진행 중인 판의 장부**(v0.3.67) — 어느 게임의 판이 돌고 있고 지금 몇 점이며, 이미 기록했는가.
    /// 판을 접는 자리(게임 칩 전환 · 창 닫기 · 로그아웃 · [그만두기])가 잎 뷰의 생사와 무관하게 그 점수를 **바로** 올린다
    /// (`settleMiniGameLiveRound`). 잎 뷰가 늦게 `onFinished` 를 불러도 장부가 두 번 올리지 않는다.
    @ObservationIgnored var miniGameLiveRound: MiniGameLiveRound? {
        didSet {
            // 판이 열리고 닫히는 순간 확성기 배너의 미룸이 바뀐다(이 장부는 관찰 밖이라 배너 창이 못 본다 — 여기서 알린다).
            let wasLive = oldValue.map { !$0.settled } ?? false
            let isLive = miniGameLiveRound.map { !$0.settled } ?? false
            if wasLive != isLive { megaphoneBannerDeferralMayHaveChanged() }
            // 〔게임 스위치〕 판이 끝났다 — 판 도중 꺼진 게임이면 이제 켜진 게임으로 옮긴다(하던 판은 끝까지).
            // 다음 차례로 미룬다: 판을 끝낸 문(`finishMiniGameLiveRound`)이 이 뒤에 그 판의 토큰으로 점수를 올린다 — 여기서 바로
            // 게임을 바꾸면 고르기가 토큰을 버려, 끄기 전에 받은 토큰의 점수(계약 §4 '제출은 막지 않음')를 잃는다.
            if wasLive && !isLive, gameSwitches.isOff(oldValue?.kind.switchKey ?? miniGameKind.switchKey) {
                Task { @MainActor [weak self] in self?.reconcileMiniGameSwitchSelection() }
            }
        }
    }
    /// 내 미니게임 순위 공개 여부(profiles.minigame_public 미러). 끄면 순위표에서 빠지고 업로드도 건너뛴다.
    var miniGamePublic = true
    /// 서버값 도착 또는 사용자가 직접 골랐음(tokenUsagePublicLoaded 와 같은 규약 — 폴링 GET 이 선택을 덮지 않게).
    @ObservationIgnored var miniGamePublicLoaded = false
    /// 지금 판의 서버 발급 토큰(v0.3.17 위조 차단). **판이 시작될 때** 받아 두고 제출에 쓴다.
    /// 한 토큰에 한 점수라 제출하면 비운다 — 다음 판은 새 토큰을 받는다.
    /// 관찰 대상이 아니다: 화면이 이 값을 그리지 않는다(그렸다면 60Hz 판 중에 뷰가 다시 그려진다).
    @ObservationIgnored var miniGameRoundToken: String?
    /// 그 토큰이 **어느 게임의 것인가.** 게임을 바꾸면 남은 토큰은 못 쓴다(서버가 게임까지 대조한다) —
    /// 종류를 안 들고 있으면 타이밍바 토큰으로 플래피 점수를 내려다 조용히 거절당한다.
    @ObservationIgnored var miniGameRoundTokenKind: MiniGameKind?
    /// 그 토큰을 **언제 받았나**(서버 `started_at` 의 로컬 거울). TTL(30분)에 가까워지면 새로 받는다.
    @ObservationIgnored var miniGameRoundTokenAt: Date?
    /// **판 세대.** 토큰 요청을 낼 때마다 오르고, 응답은 자기 세대가 아직 최신일 때만 채택된다.
    ///
    /// ★ 이게 없으면 늦게 온 응답이 지금 판의 토큰을 덮는다(실사용 신고 2026-09-14: "플레이 도중에
    ///   '점수를 못 올렸어요' 한 번 떴어. 그다음 판은 또 정상"). 서버는 `(user_id, game)` 당 미사용
    ///   토큰을 **한 행만** 두고 `minigame_start_round` 가 그 행의 id 를 갈아 끼우므로, 요청이 겹치면
    ///   **마지막에 발급된 토큰 하나만 살아 있다** — 옛 응답으로 덮으면 죽은 토큰을 들고 제출한다.
    ///   `sessionGeneration` 과 같은 관용구다(저쪽은 계정 전환, 이쪽은 판 전환).
    @ObservationIgnored var miniGameRoundGeneration = 0
    /// 지금 왕복 중인 토큰 요청의 게임(없으면 nil). 선발급이 도는 중에 판이 시작되면 **또 요청하지 않는다** —
    /// 또 보내면 서버가 started_at 을 새로 찍어 앞 요청이 벌어 둔 여유를 버리고, 앞 요청의 응답은 세대 가드에 버려진다.
    ///
    /// ★ 이게 없던 것이 2026-09-27 진단의 **뿌리 원인**이다. 창 열기·판 시작·제출 뒤 셋이 서로의 진행 중 요청을
    ///   무효화해서, 짧은 판(플래피 즉사)을 연달아 하면 토큰이 영영 도착하지 않았다. 폰 `roundTokenInFlightKind` 와 같다.
    @ObservationIgnored var miniGameRoundTokenInFlightKind: MiniGameKind?
    /// **제출 인편**(v0.3.39) — 아직 서버가 받았다고 확인해 주지 않은 끝난 판들. 폰 `pendingSubmit` 의 맥판인데
    /// 칸이 하나가 아니라 **대기열**이고(까닭은 `WorkTimerStoreMiniGame` 머리 주석), `defaults` 에 계정별로 영속한다
    /// (맥 사용자는 앱을 자주 끄고 켠다 — 종료가 점수를 삼키면 안 된다). 관찰 대상이 아니다: 화면은 이 값을 안 그린다.
    /// 읽고 쓰는 문은 `WorkTimerStoreMiniGame` 의 인편 절 하나다 — 다른 곳에서 직접 만지지 마라(영속과 어긋난다).
    @ObservationIgnored var miniGamePendingSubmits: [MiniGamePendingSubmit] = []
    /// 메모리의 인편이 **어느 계정 것인가**(nil = 아직 안 읽었거나 로그아웃). 계정이 바뀌면 그 계정의 키에서 다시 읽는다.
    @ObservationIgnored var miniGamePendingSubmitsOwner: String?
    /// 지금 제출 왕복이 떠 있는 게임들(인편 재시도가 같은 토큰을 두 번 동시에 보내지 않게 — 폰 `isSubmitting`).
    @ObservationIgnored var miniGameSubmittingKinds: Set<MiniGameKind> = []
    /// 실패 뒤 백오프 재시도 타이머(한 개 — 가장 먼저 돌아오는 인편에 맞춘다).
    @ObservationIgnored var miniGamePendingRetryTask: Task<Void, Never>?
    /// 백오프 간격(초). n번째 실패 뒤 n번째 값을 기다리고, 끝을 넘기면 마지막 값을 반복한다(TTL 안에서만).
    /// 테스트가 줄여 잡는다 — 값 자체는 서버가 준 숫자로 계산하지 않는다(그걸 쓰는 순간 위조 보조 도구다).
    @ObservationIgnored var miniGamePendingRetryDelays: [TimeInterval] = MiniGameSubmitRules.retryDelays
    /// 점수를 못 올렸을 때 사용자에게 보이는 한 줄. **조용히 버리지 않는다** — 삼키면
    /// "잘 놀았는데 순위표에 없다"가 되고 그건 재현도 신고도 안 된다(이 저장소의 규약).
    /// 인편이 살아 있는 동안은 "못 올렸어요"가 아니라 **아직 올리는 중**이라는 문장이다(`MiniGameSubmitCopy.pending`).
    var miniGameSubmitNotice: String?
    /// 결과 줄의 [자랑하기] 한 줄(0.4.9 · 12-18 기능 조사 16번 — `WorkTimerStoreMiniGameBrag.swift`). 앞지른 사람이 있고 오늘 그 게임으로 아직 안 보냈을 때만.
    var miniGameBrag: MiniGameBrag?
    /// 답장하기(12-18) — 1:1 · 그룹 쓰기 칸 위에 선 답장 띠(`WorkTimerStoreChatReply.swift`).
    var messageReply: ChatReplyDraft?
    var groupChatReply: ChatReplyDraft?
    /// 아잉 탱크 이어하기 자리(defaults 에 산다)가 바뀐 횟수 — 관찰 값(시작 카드의 [N번째 판부터] 가 바로 다음 그리기부터 서게).
    var tankCheckpointRevision = 0

    // ── 소속 센터 (v0.3.13) ──
    /// 내 소속 센터의 **서버값**(profiles.center 미러, nil = 미지정이거나 아직 모름).
    /// 서버값 그대로 들고 있는 이유: 설정 화면이 이 값을 그대로 PATCH 로 되돌려 보낸다(화면 글자는
    /// 그릴 때만 CenterLabel.display 로 만든다 — 변환이 두 벌이 되는 순간 한쪽이 틀린다).
    var myCenter: String?
    /// 내 센터를 **서버에서 실제로 받았거나 사용자가 직접 골랐는가.**
    ///
    /// ★ 이 플래그 없이 `myCenter == nil` 을 '미지정'으로 읽으면 로그인 직후 설정 창이 **미지정으로
    ///   한 번 그려졌다가** GET 이 도착하며 '서울'로 바뀐다 — 사용자 눈에는 깜빡임이고, 그 찰나에
    ///   버튼을 누르면 있지도 않던 변경이 PATCH 로 나간다. tokenUsagePublicLoaded 가 기록한 사고와 같다.
    ///   **관찰 대상이다**(@ObservationIgnored 가 아니다): 설정 창이 '불러오는 중'에서 값으로 바뀌는
    ///   순간을 다시 그려야 하는데, 그때 myCenter 는 nil → nil 로 안 바뀔 수도 있다(미지정 계정).
    var myCenterLoaded = false

    // ── 상태메시지 (v0.3.51) ── 쓰기·읽기는 WorkTimerStoreStatusMessage.swift 가 한다.
    /// 내 상태메시지 **서버값** 미러(nil = 없음이거나 아직 모름 — 둘은 `myStatusMessageLoaded` 가 가른다).
    var myStatusMessage: String?
    /// 서버에서 실제로 받았거나 저장에 성공했는가. myCenterLoaded 와 같은 이유로 **관찰 대상**이다 — 설정 행이
    /// '불러오는 중'에서 값으로 바뀌는 순간을 다시 그려야 하는데 값은 nil → nil 일 수 있다(상태 없는 사람).
    var myStatusMessageLoaded = false
    /// 저장 왕복 중. **관찰 대상**이다 — 저장·지우기 버튼을 그동안 잠가 연타로 두 요청이 나가지 않게 한다.
    var isUpdatingStatusMessage = false
    /// 내 값 GET 순번 — GET 이 나갈 때마다 오른다. 늦게 도착한 앞 GET 이 뒤 GET 의 결과를 덮지 않게 한다(뒤가 이긴다).
    @ObservationIgnored var statusMessageFetchSerial = 0
    /// 저장 왕복이 **나갈 때마다** 오른다(성공 여부와 무관). GET 이 떠 있는 사이 이 값이 바뀌었으면 그 GET 은 저장 전의 값이라 버린다 —
    /// 시간 초과로 실패한 저장도 서버에는 닿았을 수 있어 실패에서도 올린다.
    @ObservationIgnored var statusMessageWriteSerial = 0
    /// 설정 행 안 1줄 결과(바꿨어요 · 지웠어요 · 40자 · 쓸 수 없는 글자 …). nil 이면 기본 안내.
    var statusMessageNotice: String?
    /// 위 한 줄이 실패인지(true = danger). 성공·지움은 오류가 아니다(별명 행과 같은 규약).
    var isStatusMessageNoticeError = false

    // ── 제보 창 (v0.2.48) ── 미니게임과 같은 **별도 NSWindow** 라 팝오버 패널들과 상호 배타가 아니다.
    //
    // 로직은 전부 `WorkTimerStoreFeedback.swift` 확장에 있다. 저장 프로퍼티만 여기 있는 이유는 언어 제약이다
    // (`@Observable` 본체 밖 extension 에는 저장 프로퍼티를 넣을 수 없다) — 설계 의도가 아니다.
    //
    // **폴링을 붙이지 마라.** 목록은 창을 열 때·[새로고침]·상태 변경 성공에만 받는다. 26명이 30초마다
    // 요청 하나를 더 내는 것은 무료 플랜의 몫이 아니고, 제보는 초 단위로 바뀌는 표면도 아니다.

    /// 제보 패널이 팝오버 안에 떠 있는가(v0.2.50 — 별도 창에서 하위 패널로 내려왔다).
    /// 레일 진입 버튼의 하이라이트이자 다른 패널과의 상호 배타 깃발이다.
    ///
    /// ★ 이 깃발은 `CheckMenuView.isSubPanelOpen` 에 **반드시 들어가 있어야 한다.** 빠뜨리면 토큰 소모량
    ///   행이 패널과 함께 그려져 창이 700pt 상한을 넘고 푸터(로그아웃/앱 종료)가 잘린다.
    var isFeedbackPanelVisible = false

    // MARK: - 캐릭터 선택 패널 (v0.3.15)
    //
    // 팝오버 **안의** 하위 패널이다(별도 창도 설정 안도 아니다 — 2026-09-13 사용자 확정). 진입점은 레일이
    // 아니라 **헤더 카드의 46×46 마스코트**다: 레일 여섯 칸은 이미 꽉 차 있어 일곱 번째를 더하면 레일이
    // 창 높이를 결정해 버리고, "내 캐릭터를 고른다"는 마스코트를 누르는 편이 더 자연스럽다.
    //
    // ★ **관리자 게이트가 없다**(설정의 칩 줄과 다른 점이 이것뿐이다). 곧 상점이 붙어 일반 사용자도
    //   캐릭터를 갖게 되고, 그때 카드에 잠금·가격이 얹힌다. 지금은 전원이 모든 캐릭터를 고를 수 있는
    //   **의도한 중간 상태**다(사용자 확인). 설정의 칩 줄은 관리자용 빠른 경로로 그대로 남겼다.

    /// 캐릭터 선택 패널이 팝오버 안에 떠 있는가.
    ///
    /// ★ 이 깃발은 `CheckMenuView.isSubPanelOpen` 에 **반드시 들어가 있어야 한다.** 빠뜨리면 토큰 소모량
    ///   행이 패널과 함께 그려져 창이 700pt 상한을 넘고 푸터(로그아웃/앱 종료)가 잘린다.
    var isCharacterPanelVisible = false

    // MARK: - 상점 / 루비 (v0.3.17)
    //
    // 진입점은 **헤더 카드의 루비 잔량 칩**이다(2026-09-13 사용자 확정: "상점 진입 걍 재화 버튼 눌러서
    // 진입으로 하자"). 레일에 일곱 번째 칸을 더하지 않는 이유는 캐릭터 패널과 같다 — 레일이 378pt 인데
    // 제일 짧은 메인 화면이 381pt 라 한 칸(+60pt)이면 곧바로 레일이 창 높이를 결정한다.

    /// 상점 패널이 팝오버 안에 떠 있는가.
    ///
    /// ★ 이 깃발도 `CheckMenuView.isSubPanelOpen` 에 **반드시** 들어가야 한다(캐릭터 패널과 같은 이유).
    var isShopPanelVisible = false

    /// 착용 캐릭터 선택(`check.character.selected`)이 사는 곳. **기본값이 `.standard` 라 앱 동작은
    /// 지금과 완전히 같다** — 뷰(`CheckMenuView.characterDefaults`)도 같은 기본값을 쓴다.
    ///
    /// **왜 주입 지점이 필요한가**(2026-09-13 실측): 스토어가 `UserDefaults.standard` 를 직접 집으면
    /// 그 경로를 타는 테스트가 **전역을 빌려야** 하고, 그 순간 병렬로 도는 다른 스위트(오버레이 격발
    /// 테스트가 착용 캐릭터를 읽는다)가 간헐적으로 빨개진다. 실제로 그렇게 만들었다가 잡았다.
    var characterDefaults: UserDefaults = .standard

    /// 루비 잔량. **nil = 아직 모름**(한 번도 못 읽었거나 실패).
    ///
    /// ★ **0 으로 두지 마라.** 0 은 "모른다"가 아니라 **"없다"** 로 읽힌다 — 실제 잔량이 3인 사용자에게
    ///   화면이 "0"이라고 말한 신고가 이미 있었다(2026-09-13, 헤더 칩). `ultraBalance` 가 같은 이유로
    ///   Optional 인 것과 같은 규약이고, 화면은 nil 을 "—" 로 그린다.
    ///
    /// **서버가 유일한 출처다** — 구매 성공 응답이 실어 준 값으로만 갱신하고, 클라가 스스로 빼지 않는다.
    /// 두 곳에서 빼면 실패한 구매가 화면에서만 차감되는 조합이 생긴다.
    ///
    /// 대입마다 `rubyBalanceWriteSerial` 이 오른다(v0.3.55). 쓰는 자리가 여럿이라(상점 · 뽑기 · 확성기 · 오목 · 체스 · 주간 보상)
    /// 늦게 도착한 응답이 그 사이 들어온 새 값을 덮지 않게 하는 눈금이다(`applyWeeklyWork` 가 읽는다).
    var rubyBalance: Int? {
        didSet { rubyBalanceWriteSerial &+= 1 }
    }
    /// `rubyBalance` 에 대입된 횟수. 화면이 읽지 않는다.
    @ObservationIgnored var rubyBalanceWriteSerial = 0
    /// 한 번에 살 수 있는 울트라 찌르기권 최대 수(서버 `ultra_buy_max`). [소모품] 판 수량의 상한이다(`ultraQuantityMax` —
    /// 없으면 1장 고정. 앱에 숫자를 박지 않는다).
    var ultraBuyMax: Int?
    /// 울트라 1개의 루비 값. 서버가 말해 주기 전에는 nil — 화면은 **모르는 값을 숫자로 단정하지 않는다**
    /// (0 으로 두면 "공짜"라고 말하는 화면이 된다).
    var ultraPrice: Int?
    /// 상점 목록(가격·보유). 순서의 주인은 서버다(가격 오름차순).
    var shopCharacters: [ShopCharacterRow] = []
    /// 한 번이라도 성공적으로 받았는가. **빈 목록과 '아직 안 받음'을 가른다** — 이 구분이 없으면
    /// 로드 전에 모든 캐릭터가 잠긴 것처럼 보인다(3플래그 규약: loaded/loading/failed).
    var shopLoaded = false
    var shopLoading = false
    var shopFailed = false
    /// 상점 변이(뽑기 · 교환 · 구매) 응답을 옮길 때마다 오르는 순번(v0.3.54). `loadShopState` 가 떠날 때 찍어 두고, 도착했을 때
    /// 달라졌으면 그 응답은 **변이 전에 나간 조회**라 잔량·보유·조각을 덮지 않는다(`loadShopState` 주석). 화면이 읽지 않는다.
    @ObservationIgnored var shopMutationSerial = 0
    /// 상점 화면에 띄우는 한 줄(구매 결과·실패). nil 이면 안 띄운다.
    var shopNotice: String?
    /// 상점에서 **고른 것**(아직 산 것이 아니다). nil = 아무것도 안 골랐다.
    ///
    /// ★ **2단 구매의 전부가 이 한 칸이다**(사용자 신고 2026-09-14: "누르면 바로 구입되는데 이건
    ///   실수로 구매하는걸 방지하지 못해. (…) 하단부에 금액과 구매하기 버튼이 떠서 눌러야 구매 되게끔").
    ///   카드를 누르면 여기에 담기기만 하고, **실제 구매는 `confirmShopPurchase()` 하나뿐**이다.
    ///   상품 종류마다 구매 방법이 다르면 그게 곧 실수의 자리라, 울트라도 같은 길을 지난다.
    var shopSelection: ShopSelection?

    /// 상점 탭(v0.3.81 — 캐릭터 | 오목알 · 셋째 판 넷 — 캐릭터 · 뽑기 · 오목알 · 소모품). 상점을 닫아도 남는다(다시 열면 보던 탭) —
    /// [뽑기]만 닫으면 [캐릭터]로 돌아간다(`closeGachaPanel`). 바꾸는 문은 `selectShopTab`.
    var shopTab: ShopTab = .characters
    /// 셋째 판(4-1-1): [캐릭터] 탭에서 고른 칸 — 살 것 · 잠긴 것 · 가진 것 모두 고른다(파랑 테 · 체크). 한 줄 판이 이 칸의 길을 말한다.
    /// `shopSelection` 은 그대로 '살 것'만 담는다(실제 구매는 `confirmShopPurchase()` 하나뿐).
    var shopPickedCharacterID: String?
    /// 방금 산 캐릭터 — 판이 '여우를 샀어요 [지금 입기]'. 다른 칸 · 탭으로 가거나 입으면 내려간다.
    var shopJustBoughtID: String?
    /// 이번에 상점을 연 동안 산 캐릭터 — 칸 순서에서 '가진 것' 묶음(맨 끝)으로 옮기지 않고 제자리에 둔다(산 칸이 눈앞에서 사라지거나
    /// 다른 칸을 누르는 순간 칸들이 밀리지 않게). 상점을 닫으면 비운다(다음에 열면 가진 것 자리로).
    var shopBoughtThisVisit: Set<String> = []
    /// 셋째 판(4-1-5 · §5-2): [소모품] 판에서 고른 울트라 찌르기권 수. 화면 · 사기는 상한으로 접은 `ultraQuantity` 를 읽는다.
    /// 울트라를 새로 고를 때 · 상점을 닫을 때 1 로.
    var shopUltraQuantity = 1
    /// 방금 산 울트라 찌르기권 수 — 판이 '울트라 찌르기권 N장을 샀어요 [콕 찌르기로 ›]'(울트라를 고른 채). 다시 고르면 내려간다.
    var shopUltraBoughtCount: Int?
    /// 울트라 '구매 실패' 뒤 상점 상태를 다시 읽는 동안 [구매하기]를 잠근다(§5-2 — `buy_ultra` 엔 요청 번호가 없어, 끊긴 응답 뒤
    /// 다시 누르면 두 번 살 수 있다). 그 다시 읽기가 끝나면(`loadShopState`) 풀린다.
    var shopUltraRereadPending = false
    /// 상점을 연 문(셋째 판 4-1-2 5번) — 캐릭터 고르기에서 왔으면 ‹ 가 고르기로 돌아간다(`backFromShopPanel`).
    var shopOrigin: ShopOrigin = .home
    /// 오목알 스킨 상점 상태(v0.3.81 — `omok_skins_state`). nil = 아직 못 읽음. 상점을 열 때 · 사기 · 끼기 뒤에 맞춘다.
    var omokSkins: OmokSkinsState?
    /// 이 서버엔 스킨 상점이 없다(함수 없음 — db push 전). '오목알' 탭을 감춘다.
    var omokSkinsUnavailable = false
    /// 끼기 요청이 떠 있다(두 번 눌러도 한 번).
    var omokSkinEquipInFlight = false

    /// 지금 사고 있는 것의 id(`WorkTimerStore.ultraPurchaseID` 면 울트라). nil 이면 구매 중이 아니다.
    /// 하나만 두는 이유: 동시에 둘을 사면 잔량 응답 둘이 뒤섞여 어느 쪽이 최신인지 알 수 없다.
    var purchasingID: String?

    /// 내가 가진 캐릭터 id 집합(아잉은 언제나 포함). 소유 게이트가 읽는 **유일한** 값이다.
    ///
    /// ★ `shopLoaded` 가 false 인 동안에는 **아무것도 잠그지 않는다**(`isCharacterUnlocked` 참고).
    ///   로드 전에는 이 집합이 비어 있어서, 그대로 게이트를 걸면 **이미 산 캐릭터까지 잠긴 채** 첫 화면이
    ///   그려진다. 서버가 말해 주기 전의 침묵을 "안 샀다"로 읽으면 안 된다.
    var ownedCharacterIDs: Set<String> = [CharacterCatalog.builtInAingID]
    /// `ownedCharacterIDs` 를 서버 상점 행으로 마지막에 채운 세션 세대(`applyShopState`). 로그아웃 · 계정 전환은 세대를 올리고 보유는 남기므로,
    /// 이 값이 지금 세대와 다르면 보유는 **앞 계정의 것일 수 있다** — 선물 거르기(`cakeGiftFilteredByOwnership`)가 이 값으로 믿을지 가른다.
    /// 화면이 읽지 않는다.
    @ObservationIgnored var shopOwnershipGeneration: Int?

    /// 이 캐릭터를 고를 수 있는가. **로드 전에는 언제나 true** — 위 주석 참고.
    /// 아잉은 무료라 서버 응답과 무관하게 언제나 true 다.
    func isCharacterUnlocked(_ id: String) -> Bool {
        if id == CharacterCatalog.builtInAingID { return true }
        guard shopLoaded else { return true }
        return ownedCharacterIDs.contains(id)
    }

    /// 상점 목록에서 이 캐릭터의 가격(모르면 nil).
    ///
    /// ★ **루비로 살 수 없는 캐릭터는 nil 이다**(v0.3.54 황금 아잉이 · v0.3.59 무지개 아잉이). 서버는 그 행에도 명목가(1000)를 싣는데, 그 숫자를 그대로 주면
    ///   캐릭터 고르기의 자물쇠 배지가 "1000" 을 말하고 하단 바가 "루비 N개 더 필요해요" 라고 한다 — 둘 다 거짓이다(뽑기·조각으로만 얻는다).
    func shopPrice(of id: String) -> Int? {
        guard let row = shopCharacters.first(where: { $0.id == id }), row.isPurchasable else { return nil }
        return row.price
    }

    // MARK: 캐릭터 뽑기 (v0.3.54) — 상태. 동작은 WorkTimerStoreGacha.swift

    /// `shop_state.gacha`(값 · 내 조각 · 확률표 · 교환값). **nil = 이 서버/능력 번호에는 뽑기가 없다** — 화면이 뽑기를 통째로 숨긴다.
    var gachaInfo: GachaInfo?
    /// 상점 안 뽑기 패널이 열려 있는가(캐릭터 구획·구매 바 자리를 빌린다 — 확성기 작성기와 같은 자리, 둘은 서로 배타).
    var isGachaPanelOpen = false
    /// 0.4.9: 뽑기 기계가 팝오버 상점 안의 보기로 서 있다(`CheckPopoverGiftScreens.swift` — #d_VC9qFiwXjafs B안).
    var isGachaScreenInPopover = false
    /// 0.4.9: 선물 받는 화면을 연 순간의 팝오버 화면(`popoverPanelSignature`) — 그 화면 위에서만 선다. nil 이면 안 열림.
    var cakeGiftScreenSignature: [Bool]?
    /// 뽑기 패널의 보기.
    var gachaPanelMode: GachaPanelMode = .pull
    /// [뽑기] 탭에서 고른 조각 교환 칸(셋째 판 4-1-3 4번 — 칸은 고르기만, 판의 [교환하기]가 실제 교환). nil = 안 고름(판 없음).
    var gachaPickedExchangeID: String?
    /// 뽑기 왕복 중(버튼 잠금 — 연타가 두 번 깎지 않게. 서버 멱등키가 마지막 방어선이다).
    var gachaPulling = false
    /// 교환 왕복 중인 캐릭터 id.
    var gachaExchangingID: String?
    /// 마지막 뽑기 결과. 상점 뽑기 패널이 한 줄로 말한다(연출은 뽑기 창의 기계 몫 — 0.3.54). 패널을 닫았다 열어도 남는다.
    var gachaLastResult: GachaPullResult?
    /// 뽑기 패널의 한 줄(거절·실패·교환 결과). nil 이면 비운다.
    var gachaNotice: String?
    /// 위 한 줄이 실패·거절인가(색).
    var gachaNoticeIsError = false
    /// 동작 한 번 = 요청 id 하나(결과를 모르는 실패 뒤 다시 누르면 같은 id — 두 번 깎지 않는다). 화면이 읽지 않는다.
    @ObservationIgnored var gachaRequestIDs = GachaRequestIDs()
    /// 뽑기 창을 띄우고 내리는 문(테스트 이음새 — 앱은 언제나 `.live`, 곧 `CheckGachaWindowController.shared`). 화면이 읽지 않는다.
    @ObservationIgnored var gachaWindowHooks = GachaWindowHooks.live

    // MARK: 생일 선물 — 케이크 아잉이 (v0.3.66) · 술 한잔 선물 — 이슬 아잉이 (v0.3.74) — 상태. 동작은 WorkTimerStoreCakeGift.swift
    // 이름은 생일 선물 때의 것이다. 담는 것은 선물 전용 캐릭터 선물 **한 장**(종류 = `CharacterGiftOffer.kind` — 생일 · 술 한잔)이다.

    /// 서버가 말한 **열린** 선물(`character_gift_pending` — 생일 또는 술 한잔, 한 번에 하나). nil = 없음(또는 아직 모름). 메뉴 팝오버의 '다시 열기' 카드가 이 값으로 선다 —
    /// 받거나(`settlesGift`) 서버가 없다고 하면 내려간다.
    var cakeGiftOffer: CharacterGiftOffer?
    /// 축하 창이 지금 그리는 선물(창을 연 순간의 사본). 창이 떠 있는 동안 조회가 `cakeGiftOffer` 를 바꿔도 고르던 화면이 흔들리지 않게 나눈다.
    /// 확인 단추는 **이 선물로** 받는다 — 조회가 선물을 내려도(응답을 잃은 수령이 커밋됐다 · 다른 기기에서 먼저 받았다) 서버의 결론
    /// (`replayed` · `already_claimed`)이 받은 뒤 화면으로 데려간다(`canConfirmCakeGift`).
    var cakeGiftPresented: CharacterGiftOffer?
    /// 축하 창에서 고른 캐릭터(아직 받은 것이 아니다 — 확인 단추가 받는다).
    var cakeGiftChoice: String?
    /// 수령 왕복 중(확인 단추 잠금 — 같은 선택으로 다시 불러도 서버는 `replayed` 로 같은 답을 주지만, 연타는 막는다).
    var cakeGiftClaiming = false
    /// 받은 캐릭터 — 축하 창이 '받은 뒤 화면'([지금 입기] · [닫기])으로 넘어간다. nil 이면 고르기 화면.
    var cakeGiftReceivedID: String?
    /// 축하 창의 한 줄(실패 · 거절 — `CakeGiftText.notice`). nil 이면 비운다.
    var cakeGiftNotice: String?
    /// 서버가 **결론을 준** 선물 id(받았다 · 이미 받았다 · 내 선물이 아니거나 없다 — `CharacterGiftClaimOutcome.settlesGift`). 실행 단위다.
    /// 두 자리가 읽는다: ① 같은 id 를 말하는 조회 응답은 수령 전에 떠난 낡은 것이라 버린다(받았는데 '다시 열기' 카드가 되살아나지 않게) ·
    /// ② 축하 창의 확인 단추는 이 집합에 든 선물에만 잠긴다(다시 눌러도 같은 결론만 되풀이된다). 확인 단추가 읽으므로 관찰한다.
    var cakeGiftSettledIDs: Set<String> = []
    /// 마지막으로 선물을 **물어본** 시각(성공 여부 무관). 주기 새로고침의 10분 문이 이 값을 본다. 화면이 읽지 않는다.
    @ObservationIgnored var cakeGiftLastCheckAt: Date?
    /// 조회가 떠 있다(겹쳐 쏘지 않는다). 화면이 읽지 않는다.
    @ObservationIgnored var cakeGiftChecking = false
    /// 이 실행에서 스스로 띄운 선물 id(실행당 한 번 — 닫으면 다시 안 뜨고 '다시 열기' 카드가 남는다). 로그아웃해도 비우지 않는다(실행 단위다).
    @ObservationIgnored var cakeGiftAutoShownIDs: Set<String> = []
    /// 지금 떠 있는 축하 창을 메뉴 팝오버의 [고르기] 로 열었는가(v0.3.69). 참이면 사용자가 창을 닫을 때 팝오버로 돌아간다 — 열 때 팝오버를
    /// 닫았으므로(`openCakeGiftWindow`) 안 돌아가면 화면에 아무것도 안 남는다. 스스로 띄운 창은 거짓(사용자가 팝오버에서 온 것이 아니다).
    @ObservationIgnored var cakeGiftReturnsToPopover = false
    /// 축하 창을 띄우고 내리는 문(테스트 이음새 — 앱은 `.live`, 곧 `CheckCakeGiftWindowController.shared`). 화면이 읽지 않는다.
    @ObservationIgnored var cakeGiftWindowHooks = CakeGiftWindowHooks.live
    /// 조회가 떠 있는 동안 선물이 결론 났다 — 그 조회가 끝나면 다음 선물을 한 번 더 묻는다(v0.3.74 `followUpCakeGiftIfNeeded`). 화면이 읽지 않는다.
    @ObservationIgnored var cakeGiftFollowUpQueued = false
    /// 우리 센터 선물(지역 아잉이)을 서버에 마련해 달라고 이미 말한 세션 세대(`region_gift_ensure` — 세대당 한 번, 성공했을 때만 적는다).
    @ObservationIgnored var regionGiftEnsuredGeneration: Int?
    /// 상점이 안 가진 사람에게 이슬 아잉이(술 한잔 선물 전용)의 잠긴 칸을 세우는가(v0.3.74). 정본은 상수 하나
    /// (`WorkTimerStore.drinkGiftLockedCellPolicy`)이고, 이 칸은 시험이 두 값을 다 재려고 갈아 끼우는 이음새다. 격자가 읽는다.
    var drinkGiftCellPolicy: GiftLockedCellPolicy = WorkTimerStore.drinkGiftLockedCellPolicy
    /// 빼빼로 아잉이(v0.3.77) 잠긴 칸 정책 — 정본은 상수(`WorkTimerStore.peperoGiftLockedCellPolicy`), 이 칸은 시험의 이음새다(이슬 칸과 같다).
    var peperoGiftCellPolicy: GiftLockedCellPolicy = WorkTimerStore.peperoGiftLockedCellPolicy
    /// 빼빼로 장식 미리 굽기의 문(조정자 결정 11-04 — 가진 사람 · 입은 사람만, `PeperoPrewarmGate`). 상점 상태가 가진 것을 확인하거나 선물을 받으면
    /// 이 문을 두드린다. 앱은 언제나 `.shared`(앱 시작이 연 문), 시험은 자기 문을 끼운다(테스트 이음새). 화면이 읽지 않는다.
    @ObservationIgnored var peperoPrewarmGate = PeperoPrewarmGate.shared

    /// 지금 보고 있는 제보 목록. 관리자면 전체, 아니면 내가 보낸 것만 — **그 판정은 서버가 한다**(feedback_list).
    /// 내용은 **사용자가 쓴 글**이다. 로그로 흘리지 마라.
    var feedbackList: [FeedbackReport] = []
    /// 한 번이라도 성공적으로 받았는가(빈 목록과 로드 전을 가른다 — miniGameBoardLoaded 와 같은 3플래그 규약).
    /// 스키마 부재(서버 배포 전)도 여기서 true 가 된다 — 그건 실패가 아니라 '아직 표가 없다'이다.
    var feedbackLoaded = false
    var feedbackLoading = false
    /// 마지막 조회가 (취소도 스키마 부재도 아닌) 실패로 끝났는가. true 면 실패 문구 + [다시 시도].
    var feedbackFailed = false
    /// 보내기/상태 변경의 결과 안내 한 줄. **서버 예외 이름을 그대로 담지 않는다**(FeedbackText 참고).
    var feedbackNotice: String?
    /// 전송 왕복이 떠 있는가. 보내는 동안 버튼을 잠그지 않으면 연타가 24시간 상한을 두 배로 축낸다
    /// (isSendingMessage 와 같은 규약).
    var isSendingFeedback = false
    /// 미해결 제보 건수(관리자만 0 이 아니다 — 서버 `feedback_open_count()` 가 정한다).
    /// 레일 버튼의 배지가 읽는다. 폴링하지 않는다: 목록을 받는 자리에서 함께 갱신한다.
    var feedbackOpenCount: Int = 0
    /// 보내기 탭의 본문 초안. **스토어에 두는 이유**는 전송 성공에 이것을 비우는 일이 스토어의 책임이기 때문이다 —
    /// 뷰 `@State` 에 두면 "성공했는데 글이 그대로 남아 두 번 보낸다"를 헤드리스로 잴 방법이 없다.
    var feedbackDraft: String = ""
    /// 보내기 탭에서 고른 종류(기본 버그).
    var feedbackKind: FeedbackKind = .bug
    /// 받은 제보 탭을 보고 있는가. **관리자 판정과 곱해서** 쓴다(`showsFeedbackInbox`) — 이 값만 보고 그리면
    /// 로그아웃으로 관리자 깃발이 내려간 뒤에도 낡은 true 가 남아 탭이 잠깐 드러난다.
    var feedbackShowsInbox = false
    /// 받은 제보 탭의 상태 필터. nil = 전체.
    var feedbackFilter: FeedbackStatus?
    /// 펼쳐 놓은 제보 id(한 번에 하나). 접혀 있으면 본문은 2줄 말줄임이다.
    var expandedFeedbackID: String?
    /// 펼친 행의 처리 메모 초안. 한 번에 한 행만 펼치므로 한 칸이면 된다 — 행별 사전을 두면
    /// 목록을 새로 받을 때 사라진 제보의 메모가 영영 남는다.
    var feedbackNoteDraft: String = ""
    /// 답장 왕복이 떠 있는가(v0.3.14). 로직은 `WorkTimerStoreFeedback.sendFeedbackReply` 에 있고
    /// 저장 프로퍼티만 여기 있는 이유는 이 블록 머리 주석의 언어 제약 그대로다.
    ///
    /// **관찰 대상이어야 한다**: 이 깃발이 하는 일은 왕복 동안 [답장 보내기]를 잠그고 "보내는 중…"을
    /// 보이는 것인데, 그 사이에 다른 관찰 가능한 값이 하나도 안 바뀐다 — 관찰 밖에 두면 버튼이 멀쩡해
    /// 보이고 연타가 같은 답장을 두 번 보낸다(그리고 두 번째는 서버 트리거가 시각을 안 찍어
    /// 화면상 아무 일도 안 일어난 것처럼 보인다).
    var feedbackReplySending = false

    // MARK: 제보 답장 이력(B15 12-08) — 로직은 `WorkTimerStoreFeedbackThread.swift`, 저장 프로퍼티만 여기
    //
    // 전부 **계정에 묶인다**(로그아웃 블록의 `resetFeedbackThreadState()`). 줄은 사람이 쓴 글이다 — 로그로 흘리지 마라.

    /// 목록 뒤 한 번 받은 이력(nil = 못 받음 · 되돌린 서버 → 지금 화면). 판정은 `FeedbackThreadRules`.
    var feedbackThreadBook: FeedbackThreadBook?
    /// '내가 보낸 제보'에서 펼친 이력(제보 id 소문자). 줄 목록이 선 행만 펼친다.
    var feedbackThreadExpandedID: String?
    /// 이어 쓰기 초안(제보 id 소문자 → 글). 행마다 따로 둔다 — 다른 제보를 펼쳐도 쓰던 글이 따라가지 않는다.
    var feedbackFollowUpDrafts: [String: String] = [:]
    /// 이어 쓰기 왕복이 떠 있는 제보(제보 id 소문자). 한 번에 하나.
    var feedbackFollowUpSendingID: String?
    /// 이어 쓰기 칸 아래 안내 한 줄(제보 id 소문자 → 글).
    var feedbackFollowUpNotices: [String: String] = [:]
    /// 늦게 온 옛 이력이 새 이력을 덮지 않게 하는 차례 번호(받기 · 이어 쓰기마다 올린다).
    @ObservationIgnored var feedbackThreadsSerial = 0

    // MARK: 제보 화면 캡처(11-11) — 로직은 `WorkTimerStoreFeedbackShot.swift`, 저장 프로퍼티만 여기(확장은 저장 프로퍼티를 못 둔다)
    //
    // 전부 **계정에 묶인다**(로그아웃 블록의 `resetFeedbackShotState()`). 캡처에는 남의 이름·대화가 찍혀 있을 수 있어,
    // 남기면 다음 사람이 앞 사람의 화면을 본다.

    /// 보내기 탭에 붙여 둔 캡처들(줄인 JPEG + 미리보기, 최대 `FeedbackShotRules.maxDraft`). **스토어에 두는 이유**는 초안과
    /// 같다 — 파일 고르기 창이 팝오버를 닫아도 살아남아야 한다. 비우는 자리: 제보 글이 나간 순간 · [빼기] · 로그아웃.
    var feedbackShots: [FeedbackShotDraft] = []
    /// 고른 이미지를 줄이는 중(붙이기 버튼과 [보내기]를 잠그고 "준비하는 중…"을 보인다).
    var feedbackShotPreparing = false
    /// 서버에 캡처 함수·버킷이 없다(404 · PGRST202). 붙이기 줄과 칩을 숨긴다. **영구히 기억하지 않는다** — 패널을 열 때 다시 묻는다.
    var feedbackShotServerMissing = false
    /// 이 패널에서 붙이기가 문 닫힘(`unsupported_client`)을 들었다. 붙이기 줄만 숨긴다(칩 · 받은 캡처는 그대로 — 목록은 문과 무관하다).
    /// **영구히 기억하지 않는다** — 패널을 열 때 다시 묻는다(`rearmFeedbackShots`).
    var feedbackShotDoorClosed = false
    /// 목록 뒤 한 번에 받은 캡처 행(제보 id 소문자 → 캡처들). 그림은 아니다 — 그림은 아래 칸에 필요할 때만 받는다.
    var feedbackShotsByReport: [String: [FeedbackShot]] = [:]
    /// 받아 둔 캡처 그림(경로 → 그림, 메모리만). **필요할 때만** 받는다(행을 펼치거나 칩을 눌렀을 때).
    var feedbackShotImages: [String: NSImage] = [:]
    /// 받는 중인 경로들.
    var feedbackShotLoading: Set<String> = []
    /// 못 받은 경로와 그 까닭(지워짐 · 실패). 다시 누르면 다시 묻는다.
    var feedbackShotFailures: [String: FeedbackShotLoadFailure] = [:]
    /// 패널 위 크게 보기(nil = 닫힘).
    var feedbackShotViewer: FeedbackShotViewerState?
    /// 올릴 파일 이름(uuid 소문자). **시도마다 새 값**이다. 시험이 갈아 끼우는 이음새.
    @ObservationIgnored var feedbackShotFileID: () -> String = { UUID().uuidString.lowercased() }
    /// 로그아웃 · [모두 빼기] 뒤 늦게 도착한 준비 결과를 버리는 일련번호.
    @ObservationIgnored var feedbackShotPrepareSerial = 0

    // MARK: 신고 관리(운영자, v0.3.34) — 로직은 `WorkTimerStoreReportAdmin.swift`, 저장 프로퍼티만 여기(확장은 저장 프로퍼티를 못 둔다)
    //
    // "받은 제보" 탭 **안의** [신고] 칸이 읽는 값들이다. 제보 쪽 값(feedback*)과 **한 칸도 나눠 쓰지 않는다** — 목록·펼침·메모
    // 초안·안내 한 줄을 공유하면 제보 칸의 기존 동작이 신고 때문에 흔들린다(SPEC w20: 받은 제보 탭의 동작은 한 걸음도 안 바뀐다).

    /// 받은 제보 탭에서 [신고] 칸을 보고 있는가. **관리자 깃발과 곱해서** 쓴다(`showsReportAdmin`) — 받은 제보 탭과 같은 규약.
    var feedbackInboxShowsReports = false
    /// 운영자 신고 목록(`report_admin_list`). 비운영자에게 서버는 0행을 준다 — 이 배열이 차 있으면 그건 서버가 운영자라고 한 것이다.
    /// 내용에 **사람이 쓴 글**(상세 · 신고된 메시지 원문)이 있다. 로그로 흘리지 마라.
    var reportAdminList: [ContentReportAdminItem] = []
    /// 한 번이라도 받았는가(빈 목록과 로드 전을 가른다 — 제보 목록과 같은 3플래그 규약). 스키마 부재는 여기서 true 가 **아니다**
    /// (아래 `reportAdminSchemaMissing`).
    var reportAdminLoaded = false
    var reportAdminLoading = false
    var reportAdminFailed = false
    /// 마지막 목록 조회가 "서버에 신고 목록 함수가 아직 없다"(PGRST202 — brew 가 db push 보다 먼저 나간 창)로 끝났는가.
    ///
    /// 제보함은 이 창을 빈 목록으로 접는다(표 자체가 없다 = 정말 0건). 신고는 다르다 — 신고 표와 신고 입력(report_content)은
    /// 20260918180000 부터 운영 중이라 **목록 함수만 없는 동안에도 행이 쌓인다.** 그래서 이 창을 "받은 신고가 없어요"로 접으면
    /// 거짓이고, 24시간 약속이 조용히 깨진다. 빨간 실패도 아니고(운영자가 고칠 일은 db push 다) 빈 목록도 아닌 제3의 상태다.
    var reportAdminSchemaMissing = false
    /// [신고] 칸 목록 아래 안내 한 줄(처리 결과·실패). 제보 쪽 `feedbackNotice` 와 **다른 칸**이다.
    var reportAdminNotice: String?
    /// 상태 필터. nil = 전체. 어휘는 제보와 같은 넷(`ContentReportStatus`)이고 라벨만 다르다.
    var reportFilter: ContentReportStatus?
    /// 펼친 신고 id(한 번에 하나).
    var expandedReportID: String?
    /// 펼친 신고의 처리 메모 초안. 펼칠 때 저장된 메모가 실린다 — 칸에 보이는 것이 곧 저장될 것이다.
    var reportNoteDraft: String = ""
    /// 지금 처리 왕복이 떠 있는 신고 id. **하나뿐이다** — 떠 있는 동안 처리 버튼이 전부 잠긴다(두 처리가 겹치면 늦게 온
    /// 실패가 먼저 성공한 처리를 되돌리는 순서 문제가 생긴다 — 제보 상태 칩의 낙관 반영이 그 틈을 갖고 있다).
    var reportUpdatingID: String?
    /// 미해결 신고 건수(운영자만 0 이 아니다 — 서버 `report_open_count()` 가 정한다). 레일 [제보] 배지·받은 제보 탭 배지·
    /// **메뉴바 점**이 읽는다. 관리자 깃발이 내려가면 `ultraUnlimited` 관찰자가 제보 건수와 함께 0 으로 내린다.
    var reportOpenCount: Int = 0

    // MARK: - 서버 공지 (v0.3.40 · app_current_notice)

    /// 지금 보여 줄 공지(닫았거나 없으면 nil). **화면은 이 값만 읽는다.**
    /// 채우는 쪽은 UpdateCheckStore 의 서버 감시(릴리스 조회와 같은 주기 — 켠 뒤 ~5초 · 300초마다 · 깰 때 · 팝오버 열 때)가
    /// `applyAppNotice` 로 넘기는 결과이고, 닫음 표식은 `dismissAppNotice` 가 defaults 에 **기기별 · 계정 무관**으로 남긴다 —
    /// 공지는 사람에게 주는 것이 아니라 이 기기에서 본 것이다(로그아웃·계정 전환에도 닫힘이 유지된다).
    /// 영속하지 않는다: 재실행 5초 뒤 첫 조회가 다시 채운다.
    private(set) var appNotice: AppNotice?

    /// 공지 닫음 표식 키(기기별 · 계정 무관). 공지 id 를 그대로 잇는다 — 서버 CHECK 가 id 를 `[a-z0-9][a-z0-9._-]{0,63}` 로
    /// 좁혀 두어 키에 안전하다. 사용자 id 를 섞지 않는 것이 **의도**다.
    nonisolated static func noticeDismissedKey(_ id: String) -> String { "check.notice.dismissed." + id }

    /// 서버 조회 결과를 반영한다(UpdateCheckStore.onNoticeFetched 가 부른다). nil 은 "지금 보여 줄 공지가 없다"(서버가 내렸다·기간이
    /// 끝났다·옛 서버)라 카드를 내린다. 닫은 id 는 여기서 걸러진다 — 같은 공지가 5분마다 다시 와도 카드는 돌아오지 않고,
    /// **새 id 가 오면 다시 뜬다.** 값이 같으면 대입하지 않는다(@Observable 은 같은 값 대입에도 화면을 다시 그린다).
    ///
    /// 맥 앱스토어 판(v0.3.51)은 **링크를 거른다**: 앱스토어 주소가 아닌 링크(brew·DMG·GitHub 등)는 QR·버튼 문구째 떼고
    /// 제목·본문만 보여 준다(`AppNotice.filtered(for:)` · `MacEdition.allowsNoticeLink`). 화면은 이미 걸러진 값만 받는다.
    func applyAppNotice(_ notice: AppNotice?) {
        let visible: AppNotice? = {
            guard let notice, !defaults.bool(forKey: Self.noticeDismissedKey(notice.id)) else { return nil }
            return notice.filtered(for: macEdition)
        }()
        if appNotice != visible { appNotice = visible }
    }

    /// 이 공지를 닫는다 — **기기별 · 계정 무관**으로 영속한다(id 기준). 다음 조회가 같은 id 를 들고 와도 applyAppNotice 가 거른다.
    /// 보이는 공지가 없으면 아무것도 안 한다(키를 남기지 않는다).
    func dismissAppNotice() {
        guard let appNotice else { return }
        defaults.set(true, forKey: Self.noticeDismissedKey(appNotice.id))
        self.appNotice = nil
    }

    // MARK: - 맥 앱스토어 판 · 계정 삭제 (v0.3.51)

    /// 이 앱의 판(`MacEdition.current` — 컴파일 플래그로 정해진다). **판정은 전부 이 값을 거친다** — 테스트가 `.appStore` 를
    /// 넣어 기본 빌드에서 앱스토어 판의 갈래(공지 링크 거름 · AI 기록 동의 게이트 · Codex 계정 프로브 끔)를 그대로 돌린다.
    @ObservationIgnored var macEdition: MacEdition = .current

    #if !CHECK_MAS
    /// 이 실행이 **물러났다**(v0.3.53 — 같은 맥에 설치된 앱스토어 판이 있다 · `AppStoreEditionRetirement`). 참이면 저장 세션 활성화 ·
    /// 근무 시작 · AI 기록 읽기와 토큰 업로드(`aiToolDataAllowed`) · 깨어남 처리가 **아무것도 하지 않는다**.
    /// 1차 게이트는 앱 쪽이다(메뉴바 아이콘을 안 넣고 배선을 통째로 건너뛴다). 이 값은 그 게이트가 뚫려도(팝오버의 `.task` 가 어떻게든
    /// 돌아도) 서버에 아무것도 안 가게 하는 2차 방어다. 앱스토어 판에는 이 칸도 판정도 없다.
    @ObservationIgnored var retiredForAppStoreEdition = false
    /// 실행 중 물러남이 **시작됐다**(v0.3.53). 참이면 근무 시작만 막는다 — 마무리 동기화(`finishWorkBeforeQuit`, 최대 3초)를
    /// 기다리는 동안 단축키·자동 시작 넛지가 새 근무를 열면 그 세션은 곧 `.terminateNow` 로 마무리 없이 버려진다.
    /// `retiredForAppStoreEdition` 을 앞당기지 않는 이유: 그 값은 AI 기록 읽기·업로드(`aiToolDataAllowed`)까지 꺼서
    /// 마무리 경로의 마지막 업로드를 막는다.
    @ObservationIgnored var retiringForAppStoreEdition = false
    /// 같은 앱의 다른 실행에 양보·교체를 **기다리는 중**이다(v0.3.69 — 하나만 실행 · `SingleInstanceState`). 참이면 깨어남 처리와
    /// 미니게임 인편이 아무것도 하지 않는다. 기다리는 실행은 배선 전이라 서버로 가는 길이 둘뿐이다 — init 이 단 깨어남 관찰과 앱 활성화
    /// (활성화는 앱 쪽이 막는다). 둘 다 저장 세션을 쓰므로, 덮개를 여닫는 사이 이 실행이 갱신 토큰을 돌리면 남는 실행이 재사용으로
    /// 읽혀 로그아웃된다. 물러남 표식을 빌리지 않는다 — 그 값은 '끝까지 아무것도 안 한다'(AI 기록까지 끈다)라 남게 되는 실행에서
    /// 되돌릴 자리가 없다. 남기로 정해지면 `resumeAfterAnotherInstance()` 가 내린다.
    @ObservationIgnored var awaitingAnotherInstance = false

    /// 기다리던 실행이 남게 됐다(v0.3.69 — 상대가 마침 끝났다 · 읽기 전용 자리 사본을 끝냈다). 대기 표식을 내리고 저장 세션 · 근무 큐 ·
    /// 기기 식별자를 **다시 읽는다** — init 은 상대가 끝나기 **전에** 읽었다. 상대는 끝나며 근무를 마무리해(최대 3초) 큐에 퇴근 항목을
    /// 넣거나(오프라인) 토큰을 돌렸을 수 있다. 다시 읽지 않으면 메모리의 낡은 큐가 다음 변경 때 저장본을 통째로 덮어 그 항목이 사라지고
    /// (`pendingItems` 는 바뀔 때마다 통째로 저장한다), 낡은 갱신 토큰은 재사용으로 읽혀 로그아웃된다. 처음 실행끼리 겹쳤으면 기기
    /// 식별자도 디스크에 남은 쪽이 아닐 수 있다. 서버는 치지 않는다 — 시작 처리(세션 활성화)가 곧 이어진다.
    func resumeAfterAnotherInstance() {
        awaitingAnotherInstance = false
        deviceID = Self.resolveDeviceID(defaults: defaults) ?? ""
        let restoredSession = Self.restoredSession(from: defaults, vault: tokenVault)
        let wasSignedIn = session != nil
        session = restoredSession
        workStateOwnerUserID = restoredSession?.userID
        pendingItems = Self.restoredPendingWorkQueue(from: defaults)
        // 사람이 바뀌었으면(상대에서 다른 계정으로 로그인) 손에 든 토큰 행은 남의 숫자다 — init 의 복원 규칙과 같다.
        if let row = myTokenRow, row.userID != restoredSession?.userID { myTokenRow = nil }
        if hasAnonKey, wasSignedIn != (restoredSession != nil) {
            syncMessage = restoredSession == nil ? "로그인 필요" : "동기화됨"
        }
    }
    #endif

    /// 앱스토어 판의 **AI 도구 기록 읽기 동의**(설정 스위치가 그리는 값 — `AIToolDataConsent.key` 의 화면 사본).
    /// 쓰는 길은 `setAIToolDataConsent` 하나다. Developer ID 판에서는 화면에 나오지 않고 판정에도 쓰이지 않는다.
    var aiToolDataConsent = false

    /// 설정 창 본문 자리에 **계정 삭제** 화면이 서 있는가([차단한 사람]과 같은 자리 바꿈 — 본문 높이 계약을 건드리지 않는다).
    var showsAccountDeletionInSettings = false
    /// 계정 삭제 화면의 비밀번호 칸(본인 확인용 재로그인). 화면을 떠나면 비운다.
    var accountDeletionPassword = ""
    /// [계정 삭제]를 한 번 눌러 **확인 단계**에 들어섰는가(2단 확인 — 두 번째 누름만 삭제를 부른다).
    var isConfirmingAccountDeletion = false
    /// 삭제 왕복(재로그인 → 사진 → RPC)이 도는 중. 화면은 이 동안 버튼·뒤로가기를 잠근다.
    var isDeletingAccount = false
    /// 계정 삭제 화면의 결과 한 줄(실패 사유). 성공하면 로그인 화면으로 가므로 여기 남지 않는다.
    var accountDeletionNotice: String?
    /// 〔그룹 개편 · 12-01〕 삭제 화면이 열릴 때 읽은 이 계정의 로그인 수단(`my_account.providers`) — 계정 id 와 같이 쥔다
    /// (다른 계정의 값을 쓰지 않게). nil 이면 토큰 대비 값 → 그것도 모르면 비밀번호 길(`accountDeletionSocialProvider`).
    var accountDeletionProviders: AccountDeletionProviders?
    /// 〔그룹 개편 · 12-01 · 권고 ③〕 계정 삭제 다시 확인 중이다(로그인 창이 떠 있는 동안 + 창이 닫힌 뒤 코드를 바꾸는 동안). 이 동안은
    /// [뒤로] · 덮개 [로그아웃] · [취소]가 그만둔다(`cancelAccountDeletionReauth` — 그만둠 = 지우지 않음). 사진 · RPC 가 도는 짧은 동안은
    /// 지금처럼 잠긴다(`AccountDeletionReauth.closeLocked`).
    var accountDeletionReauthInFlight = false
    /// 이번 다시 확인을 그만뒀다(창 닫기만으로는 코드 교환 뒤 삭제가 이어질 수 있어 따로 적는다 — 흐름이 교환 앞뒤로 본다).
    /// 삭제 흐름은 한 번에 하나라(`isDeletingAccount`) 흐름이 시작할 때 지운다.
    @ObservationIgnored var accountDeletionReauthCancelled = false
    /// 다시 확인 창을 이만큼 넘게 띄워 두면 닫고 '취소'로 끝낸다(`AccountDeletionReauth.timeoutSeconds` — 시험만 줄인다).
    @ObservationIgnored var accountDeletionReauthTimeout: Duration = .seconds(AccountDeletionReauth.timeoutSeconds)
    /// 목록 조회 순번. **늦게 도착한 옛 응답이 새 응답을 덮지 않게** 한다(패널을 연 조회와 처리 성공 뒤 재조회가 겹치는 경우).
    /// 화면이 읽지 않으므로 관찰 대상이 아니다.
    @ObservationIgnored var reportAdminLoadSerial = 0
    /// 폴링 tick 이 미해결 신고 건수를 마지막으로 **발사한** 시각(`refreshReportOpenCountIfDue` 의 5분 스로틀). 판정에만 쓴다.
    @ObservationIgnored var lastReportOpenCountPollAt: Date?

    /// 내 제보에 **답장이 왔다**는 상단 배너의 노출 여부(v0.3.14). 회고 배너(`showsRetroBanner`)와 같은 자리·같은 규약이다.
    ///
    /// ★ **판정 결과만 여기 들어온다.** 뷰(`CheckMenuView.topBanner`)는 이 깃발만 읽는다 — 거기서 시각 비교를
    /// 직접 하면 넘길 수 있는 시각이 매초 갱신되는 `displayNow` 뿐이라, body 최상단이 그것을 관찰 등록해
    /// 팝오버 전체 서브트리가 매초 무효화된다(그 프로퍼티 주석이 못 박은 실제 회귀 지점).
    var showsFeedbackReplyBanner = false
    /// 서버가 말한 **내 제보에 달린 가장 최근 답장 시각**(`feedback_reply_latest()`). 답장이 없으면 nil.
    ///
    /// 관찰 대상이 **아니다** — 이 값을 그리는 화면이 없다. 화면이 보는 것은 위 깃발 하나뿐이고 그 사이에
    /// 판정(`evaluateFeedbackReplyBanner`)이 있다. 관찰에 걸면 배너를 세울 값이 아닐 때도(이미 본 답장)
    /// 팝오버를 열 때마다 조회 응답이 서브트리를 한 번씩 다시 그린다.
    @ObservationIgnored var feedbackReplyLatestAt: Date?
    /// 제보에 함께 실을 macOS 버전. 기본은 이 프로세스의 것이고 테스트가 갈아 끼운다
    /// (appVersionProvider 와 같은 이유 — ProcessInfo 는 주입할 수 없어 포맷을 실증할 방법이 사라진다).
    @ObservationIgnored var osVersionProvider: () -> String = { OSVersionReport.current() }

    // 개인 기록(내 근무 리듬 히트맵 + 지난주 회고) 페이지 상태. 다른 패널들과 상호 배타.
    // heatmap/retro 는 서버 원본 세션에서 순수 계산으로 파생한다(CheckWorkInsights).
    var isInsightsPanelVisible = false
    var insightsLoaded = false
    /// 마지막 조회가 (취소가 아닌) 실패로 끝났는지. '조회 진행중'과 '조회 실패'가 같은 문구("불러오는 중…")를
    /// 쓰면 사용자는 기다려야 할지 재시도해야 할지 알 수 없다 — 토큰 보드(tokenBoardLoading)와 같은 대칭이다.
    /// 재시도 시작(performLoadInsights 진입)에 내려가고 성공에도 내려간다.
    var insightsFailed = false
    /// 지금 들고 있는 heatmap/retro 가 어느 주(RetroWeekKey)를 기준으로 계산된 것인지. 회고는 계산 시점의
    /// '지난주'에 고정되므로, 앱을 켜 둔 채 주가 바뀌면 이 값이 어긋난다 — 팝오버 오픈 훅이 그때 재계산을 건다.
    /// (메뉴바 앱은 잠자기로 수 주 연속 살아 있는 것이 정상 사용 형태라 재시작으로 자연 치유되지 않는다.)
    @ObservationIgnored var insightsWeekKey: String?
    var heatmap: WorkRhythmHeatmap = .empty
    var retro: WeeklyRetro?
    /// 최근 12주 일별 근무 잔디(이슈 #3). heatmap/retro 와 같은 조회·같은 파싱에서 함께 계산되고 함께 비워진다.
    var dailyGrid: WorkDailyGrid = .empty
    /// 첫 주 ~ 이번 주 주별 근무 리듬(2026-11-06 대표 결정 — 이번 주 실시간 + ◀▶ 주별 넘겨보기). 완료 세션만 담고,
    /// 이번 주 칸의 진행 중 근무는 화면이 1분마다 얹는다. heatmap/retro 와 같은 조회에서 함께 계산되고 함께 비워진다.
    var rhythmWeeks: WorkRhythmWeeks = .empty
    /// 보고 있는 주(0 = 이번 주, 1 = 지난주 …). 내 기록을 열 때마다 이번 주로 돌아간다.
    var rhythmWeekOffset = 0
    /// 최근 12주 일별 AI 토큰 잔디(이슈 #3 의 토큰 절반). 같은 조회 안에서 서버 일별 표 + 로컬 일별 맵 + 계정 버킷을 합쳐 계산하고
    /// (WorkTimerStoreInsights), 주가 바뀌거나 로그아웃하면 근무 잔디와 함께 비워진다. 토큰 조회는 **독립 실패**다 — 못 받아도
    /// 근무 잔디·회고·히트맵은 그대로 그려진다. 수집 거부(tokenUsageCollect == false)면 항상 empty(패널도 섹션을 숨긴다).
    var tokenDailyGrid: TokenDailyGrid = .empty
    // 월요일 첫 팝오버에 지난주 회고를 한 번 안내하는 배너의 노출 여부(주당 1회, UserDefaults 로 기록).
    var showsRetroBanner = false

    // 근무 상태 write 세대 토큰. start/stop/autoStop/undo 성공 시 +1 한다. refreshTeamStatus 는 fetch 발사 전
    // 이 값을 캡처하고, 응답 반영(applyRemoteOwnStatus) 시 값이 바뀌었으면 내 상태 흡수를 건너뛴다 —
    // in-flight 였던 낡은 팀 상태 응답이 방금 누른 시작/종료를 되돌리는 스냅백을 막는다(팀 목표의 동일 패턴).
    @ObservationIgnored var workStateWriteGeneration = 0

    // v0.2.47 — 자리 비움 [되돌리기] 인라인 배너(유예 10분)는 제거됐다. 자동 마감의 구제는 이제
    // 배너·버튼이 아니라 **복귀 감지 시점의 자동 재개**(canResumeRecentlyClosedSession, 30분 창)다.
    // 유예형 배너가 다시 생기면 그때 timedBanner/refreshTimedBanner 상태 캐시를 되살려라 —
    // 뷰가 매초 갱신되는 displayNow 로 판정을 직접 부르면 팝오버 서브트리가 매초 무효화된다(회귀 지점).

    /// 지금 별명을 바꿀 수 있는지. 최종 판정자는 서버다(다른 맥에서 방금 바꿨으면 서버가 cooldown 을 준다).
    /// 서버가 준 만료 시각(displayNameAvailableAt)을 우선하고, 없으면 변경 시각 + 쿨타임으로 판정한다.
    func canChangeDisplayName(now: Date) -> Bool {
        guard let availableAt = displayNameAvailableAt
            ?? displayNameChangedAt.map({ Self.displayNameUnlockDate(changedAt: $0) }) else { return true }
        return now >= availableAt
    }

    /// 별명 편집 잠금 상태를 주어진 시각 기준으로 재평가한다. 잠금은 '주 단위' 경계라 매초 재평가할 이유가
    /// 없으므로 티커에는 붙이지 않는다 — 편집을 여는 순간·서버 응답 반영 지점·폴링 1회 로드 직후 세 곳에서만
    /// 부른다. now 를 Optional 로 두는 이유는 refreshTimedBanner 와 같다(인스턴스 메서드 기본 인자가 self 를
    /// 참조할 수 없어 nil 이면 주입 시계로 채운다).
    func refreshDisplayNameLock(now: Date? = nil) {
        let now = now ?? clock()
        let next = !canChangeDisplayName(now: now)
        if isDisplayNameLocked != next { isDisplayNameLocked = next }
    }

    /// 서버 normalize_display_name() 의 거울. **서버가 최종 권한**이고 이건 헛왕복을 줄이는 사전 검증이다.
    /// NFC 합성 → 제어·보이지 않는 서식문자 제거 → 연속 공백 1칸 → 앞뒤 공백 제거.
    /// 길이를 그래핌이 아니라 unicodeScalars 로 세는 이유: 서버가 char_length(코드포인트)로 세므로,
    /// 그래핌으로 세면 클라가 통과시킨 이름을 서버가 거절하는 어긋남이 생긴다(NFC 합성이 그 눈금을 맞춘다).
    /// ZWJ(U+200D)는 **남긴다** — 서버와 같은 규칙이다(지우면 "👨‍👩‍👧" 같은 결합 이모지 이름이 조각난다).
    /// 공백 판정은 서버(POSIX [[:space:]])보다 넓다 — Swift 의 isWhitespace 는 U+00A0·U+3000 도 접는다.
    /// 클라가 **먼저** 접어 보내므로 서버가 더 지울 일이 없어 방향은 안전하다. 다만 가입 경로는 이 함수를
    /// 거치지 않고 원문이 그대로 나간다 — 거긴 서버 규칙만 적용된다(가입에는 12자 상한도 없다).
    nonisolated static func normalizedDisplayName(_ raw: String) -> String {
        let composed = raw.precomposedStringWithCanonicalMapping
        let kept = composed.unicodeScalars.filter { scalar in
            if scalar == "\u{200D}" { return true }          // ZWJ 는 이모지 결합용이라 보존
            let category = scalar.properties.generalCategory
            return category != .control && category != .format
        }
        return String(String.UnicodeScalarView(kept))
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// 별명 변경이 다시 가능해지는 시각. 규칙은 **KST 자정 기준**이다 —
    /// '마지막 변경 + 7일'이 속한 날짜의 00:00 이며, 그 날이 되는 순간 전원이 함께 풀린다.
    ///
    /// 시각 단위(정확히 7×24시간)이던 시절엔 해제 순간이 하루 중 임의의 시각이라(8/5 17:52 → 8/12 17:52)
    /// "8월 12일부터"라는 안내가 그날 아침엔 거짓이었다(실사용 신고). 문구에 시각을 더하는 대신
    /// **규칙을 문구에 맞췄다** — 서버(20260812110000)와 같은 계산이다.
    nonisolated static func displayNameUnlockDate(changedAt: Date) -> Date {
        TeamWeeklyGoal.koreanDayStart(for: changedAt.addingTimeInterval(displayNameCooldownSeconds))
    }

    /// 쿨타임 안내 문구 — **화면에 나가는 문장 그대로**다. 날짜는 KST 기준이라 자정 근처에서 흔들리지 않고,
    /// 해제가 자정이므로 "N월 N일부터"는 그날 0시부터 문자 그대로 참이다.
    nonisolated static func displayNameCooldownMessage(availableAt: Date) -> String {
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.month, .day], from: availableAt)
        return "일주일에 한 번만 바꿀 수 있어요 · \(c.month ?? 1)월 \(c.day ?? 1)일부터"
    }

    /// 편집을 연다. 지금 화면의 내 이름으로 입력을 채워, 다른 맥에서 방금 바꾼 이름 위에서 이어 고치게 한다
    /// (헤더 목표 편집기가 여는 순간 현재 목표로 스테퍼를 맞추는 것과 같은 규약).
    func beginEditingDisplayName(currentName: String) {
        displayNameDraft = currentName
        refreshDisplayNameLock()
        if isDisplayNameLocked, let availableAt = displayNameAvailableAt
            ?? displayNameChangedAt.map({ Self.displayNameUnlockDate(changedAt: $0) }) {
            // 잠겨 있으면 여는 그 자리에서 언제 가능한지 말해 준다. 버튼만 비활성화하면 왜 못 누르는지 모른다.
            displayNameNotice = Self.displayNameCooldownMessage(availableAt: availableAt)
            isDisplayNameNoticeError = false
        } else {
            displayNameNotice = nil
            isDisplayNameNoticeError = false
        }
        isEditingDisplayName = true
    }

    func cancelEditingDisplayName() {
        isEditingDisplayName = false
        displayNameNotice = nil
        isDisplayNameNoticeError = false
    }

    // 이 맥의 기기 식별자(UserDefaults 영속, 최초 1회 생성). 토큰 사용량 원장이 (user_id, month, device_id)
    // 단위라 여러 맥을 써도 서로 덮어쓰지 않고 서버에서 합산된다.
    @ObservationIgnored var deviceID: String = ""

    /// 이 실행에 기기 신원이 있는가. 빈 문자열 = **신원 없음**(resolveDeviceID 가 저장을 확인하지 못했다).
    /// 기기 식별자가 들어가는 서버 쓰기는 전부 이 문을 지난다 — 유령 기기 행은 순위표를 두 배로 만든다.
    var hasDeviceIdentity: Bool { !deviceID.isEmpty }

    // ── 울트라 패널(잔량) ──
    /// 울트라 패널이 떠 있는가. **리그·토큰보드·콕찌르기·개인기록과 상호 배타이고, 그 배타는 양방향이다** —
    /// 한쪽만 걸면 다른 패널을 열어도 이 화면이 위에 남아 굳는다(다른 문이 부르는 `closeUltraPanelForAnotherScreen` 호출부를
    /// 세어 확인할 것 — v0.3.56 부터 `closeUltraPanel` 을 직접 부르는 자리는 [뒤로] 하나다).
    /// v0.3.56 부터 이 화면은 **보유 수량만** 말한다 — 미션 줄 · 이번 주 근무 줄 · 안내줄은 미션 화면으로 갔다.
    var isUltraPanelVisible = false
    /// 어디서 이 패널로 들어왔는가. [뒤로]가 돌아갈 곳을 정하는 유일한 근거다.
    private(set) var ultraPanelOrigin: UltraPanelOrigin = .home

    // ── 미션 화면(v0.3.56) ──
    /// 미션 화면(근무 3시간마다 · 이번 주 근무 · 방금 받은 안내)이 떠 있는가. 레일 [미션] 칸이 연다.
    ///
    /// 사장님 지시(2026-10-16): "울트라 게이지에서는 울트라 보유수량만 표현하고. 나머지는 전부 미션 페이지로 빼내자.
    /// 메인페이지 오른쪽에 주요 버튼들 있는곳으로 빼고 미션 클릭하면 볼 수 있게끔." — 0.3.55 의 주간 줄이 콕찌르기 →
    /// 잔량 배지 → 울트라 화면 안에만 있어서 사장님조차 못 찾았다. 그래서 문을 레일로 꺼냈다.
    /// 다른 하위 패널 **전부와 양방향 배타**다(울트라 패널과 같은 규약 — 여는 자리마다 `closeMissionPanel()` 을 부른다).
    var isMissionPanelVisible = false

    // ── 그룹 화면(그룹 개편 M4) ──
    /// 그룹 화면(그룹 찾기 · 코드로 들어가기 · 만들기 / 고른 그룹 설정)이 떠 있는가. 어느 쪽인지는 `groupState.panelPage`.
    /// 그룹 화면 문(`showsGroupScreens` = `features.groups_ui`)이 닫혀 있으면 열리지 않는다(`openGroupPanel` — 켜는 날까지 숨김).
    /// 다른 하위 패널 **전부와 양방향 배타**다(미션 화면과 같은 규약 — 여는 자리마다 `closeGroupPanel()` 을 부른다).
    var isGroupPanelVisible = false

    /// 초인종 링의 현재 상태. **W1 은 이 값을 읽기만 하고, 쓰는 것은 agent-realtime(W2)이다.**
    /// 출시 기본값 `.idle(.disabled)` 이 곧 "리얼타임 없음"이고, 그 상태에서 폴링이 예전 그대로 돈다.
    var realtimeState: RealtimeState = .idle(.disabled)
    /// 구독 직후 따라잡기가 **실패한** 시각(성공하면 nil 로 되돌린다). 화면 경고의 근거.
    var realtimeCatchUpFailedAt: Date?

    /// 리얼타임 한 벌(전송자·링·타이머·진단)의 수명 소유자. **저장 프로퍼티를 일곱 개 흩뿌리지 않는 이유**는
    /// 로그아웃/잠자기에서 "타이머 하나를 안 껐다"가 이 계층의 대표 누수이기 때문이다 — 한 덩어리면 셀 수 있다.
    /// 전송자가 nil 이면 링은 `.idle(.disabled)` 로 태어나 한 발짝도 움직이지 않는다(fail-closed).
    @ObservationIgnored let realtime: RealtimeRuntime

    /// 1:1 오목 대결 스토어(v0.3.27). 상태·동기화·폴링·RPC 는 전부 그쪽에 있고, 이 스토어는 **소유**와
    /// 계기(팝오버 열림·근무 시작·로그아웃·계정 전환)만 넘긴다. 오목 스토어는 이 스토어를 약참조로 빌린다.
    let gomoku: GomokuStore

    /// 1:1 체스 대결 스토어(v0.3.44). 오목과 **같은 호스트 프로토콜**을 요구한다(`ChessStoreHost = GomokuStoreHost`) —
    /// 같은 소유자가 두 게임의 호스트이므로 멤버를 베껴 적은 두 번째 프로토콜을 두면 한쪽이 언젠가 빠진다.
    let chess: ChessStore

    /// 1:1 테트리스 대결 스토어(v0.3.60). 오목·체스와 **같은 호스트 프로토콜**을 요구한다(`TetrisDuelStoreHost = GomokuStoreHost`).
    /// 판(엔진)도 이 스토어가 들고 단조 시계로 흘린다 — 창을 가리거나 최소화해도 판은 멈추지 않는다(설계 D10).
    let tetris: TetrisDuelStore

    /// 아잉 큐브(2~4인) 스토어(v0.3.69). 오목·체스·테트리스와 **같은 호스트 프로토콜**을 요구한다(`RummyStoreHost = GomokuStoreHost`).
    /// 턴제라 판은 서버 상태 스냅숏 그대로다 — 이 스토어는 차례 중 작업 판(편집기)만 로컬로 든다.
    let rummy: RummyStore

    /// 아잉 뒤집기(1:1 리버시 — 내부 이름 reversi) 스토어. 오목·체스·테트리스·아잉 큐브와 **같은 호스트 프로토콜**을 요구한다
    /// (`ReversiStoreHost = GomokuStoreHost`). 판정은 서버가 하고 이 스토어는 서버 state 를 그대로 든다(AI 연습 판만 로컬).
    let reversi: ReversiStore

    /// 아잉 마작(4인 리치 마작 — 내부 이름 mahjong) 스토어. 아잉 뒤집기와 **같은 호스트 프로토콜**을 요구한다
    /// (`MahjongStoreHost = GomokuStoreHost`). 판정은 서버가 하고 이 스토어는 서버 state 를 그대로 든다(혼자 연습판만 로컬).
    let mahjong: MahjongStore

    /// 1:1 길건너(내부 이름 crossy_duel) 스토어. 아잉 마작과 **같은 호스트 프로토콜**을 요구한다
    /// (`CrossyDuelStoreHost = GomokuStoreHost`). 판정·정산은 서버가 하고 판 구동기(`CrossyGame`)만 이 기기에서 돈다.
    let crossyDuel: CrossyDuelStore
    let alkkagi: AlkkagiOnlineStore
    /// 아잉 윷놀이(1:1 — 내부 이름 yut, 대표 #d_Z2rb2dQABrTX) 스토어. 같은 호스트 프로토콜(`YutStoreHost = GomokuStoreHost`).
    /// 온라인 판은 서버 state 를 그대로 들고, 혼자 연습판만 로컬 엔진(YutGameState + YutBot)으로 돈다. 루비 판돈 없음.
    let yut: YutStore
    /// 아잉 줄다리기(1:1 — 내부 이름 tug) 스토어. 같은 호스트 프로토콜(`TugStoreHost = GomokuStoreHost`).
    /// 승패 · 루비는 서버 보고로만 정하고, 판 중 줄 힘은 누름 장부 · 방송으로 그린다. 연습판은 TugBot.
    let tug: TugStore
    /// 아잉 언덕 드라이브 1:1 유령 경주(내부 이름 hill_duel) 스토어. 같은 호스트 프로토콜(`HillDuelStoreHost = GomokuStoreHost`).
    /// 승패 · 루비는 서버 보고(거리)로만 정하고, 판 중 상대는 방송 프레임(표시 전용 유령)으로 그린다.
    let hillDuel: HillDuelStore
    /// 아잉 박치기 축구 1:1(서버 이름 bump_soccer) 스토어. 같은 호스트 프로토콜(`BumpSoccerDuelStoreHost = GomokuStoreHost`).
    /// 승패 · 루비는 서버(두 최종 보고 대조)만 정하고, 판은 되감기 입력 채널(`BumpSoccerDuelSession`)로 두 기기가 같이 굴린다.
    let bumpSoccerDuel: BumpSoccerDuelStore
    /// 아잉 탱크 1:1(서버 이름 tank_duel) 스토어 — 축구 1:1 과 같은 틀(같은 호스트 프로토콜).
    let tankDuel: TankDuelStore
    /// 1:1 대기방(맥 1:1 여섯 게임 공용 — 방 = 상대 없는 신청). 창 여섯이 `DuelRoomsHub.store` 로 같은 스토어를 본다.
    let duelRooms = DuelRoomStore()
    /// 〔게임 스위치 12-12〕 서버가 끈 게임(`game_switches()`) — 앱에 하나. 처음엔 지난번 읽은 값(계정 무관), 없으면 모두 켜짐.
    /// 꺼진 게임의 칸 · 문 · 받은 신청을 숨긴다(`WorkTimerStoreGameSwitch.swift`).
    let gameSwitches: GameSwitchStore

    /// 확성기(📢 v0.3.51) 작성 스토어 — **폰과 같은 코어 스토어**다(`MegaphoneStore`). 이 스토어는 호스트(세션·루비 미러)만
    /// 빌려 주고, 화면은 상점 패널(`CheckShopPanel`)이 그린다. 오목·체스와 같은 소유 규약(약참조 호스트 · 로그아웃에 reset).
    let megaphone: MegaphoneStore

    /// 확성기 배너(2026-10-30) — 받은 확성기를 화면 위 배너로 띄우고, **메시지함 필터의 유일한 근거**(`hides(messageID:)`)를 쥔다.
    /// 폰과 같은 코어 스토어다(`MegaphoneBannerStore`). 소유 규약은 `megaphone` 과 같다(약참조 호스트 · 로그아웃에 reset).
    /// 맥 배선(필터 자리 · 실시간 · 예비 새로고침 · 본인 배너)은 `WorkTimerStoreMegaphoneBanner.swift`.
    let megaphoneBanner: MegaphoneBannerStore
    /// 지난 확성기(2026-11-11 — 최근 30일 모아 보기). 폰과 같은 코어 스토어다(`MegaphoneFeedStore`). 소유 규약은 `megaphone` 과 같다
    /// (약참조 호스트 · 로그아웃에 reset). 줄은 배너 스토어와 **다른 타입**이라 배너로 다시 뜨지 않는다. 맥 배선은 `WorkTimerStoreMegaphoneFeed.swift`.
    let megaphoneFeed: MegaphoneFeedStore
    /// 루비 내역(0.4.4 — 기능 조사 A02). 상점 자리의 보기(`WorkTimerStoreRubyLedger`).
    let rubyLedger: RubyLedgerStore
    /// 배너 예비 새로고침(팝오버 열기 · 폴링 틱)의 60초 스로틀 장부. 실시간 신호·판정 보류는 이 스로틀을 지나지 않는다.
    @ObservationIgnored var megaphoneBannerLastRefreshAt: Date = .distantPast
    /// 배너 미룸의 마지막 값(바뀐 때만 `deferralChanged()` 를 부른다 — `megaphoneBannerDeferralMayHaveChanged`).
    @ObservationIgnored var megaphoneBannerLastDeferred = false
    /// 맥 기기 등록 장부(그룹 개편 판 1 §3-1 'macos' — 실행 동안만). 배선은 `WorkTimerStoreDeviceRegistration.swift`.
    @ObservationIgnored var macDeviceRegistration = MacDeviceRegistrationLedger()
    /// 운영체제가 준 이 맥의 이름 · 모델 · 판(A45 12-08 `device_describe`). 시험이 갈아 끼우는 이음새 — 시험 실행은 등록 자체가 없다.
    /// 시험 실행은 기본값이 nil 이다 — 이 맥의 실제 이름이 시험 막이 본문에라도 실리지 않게(시험은 값을 직접 꽂는다).
    @ObservationIgnored var macDeviceDescriber: () -> SignedInDeviceDescription? = {
        CheckPanelVisibility.isRunningTests ? nil : MacDeviceDescription.current()
    }

    // MARK: 로그인한 기기(A45 12-08) — 로직은 `WorkTimerStoreSignedInDevices.swift`, 저장 프로퍼티만 여기
    //
    // 이 목록은 `client_devices` 만 본다 — 근무 기기 · 토큰 집계 기기 · AI 리밋 기기 고르개와 섞지 않는다. 전부 계정에 묶인다.

    /// 받은 목록(이 기기가 맨 앞).
    var signedInDevices: [SignedInDevice] = []
    /// 목록을 한 번이라도 받았나(`ok`). 이것이 참일 때만 계정 칸에 '로그인한 기기 · N대' 줄이 선다.
    var signedInDevicesLoaded = false
    /// 서버에 함수가 없다(404 · PGRST202 — 되돌린 서버). 줄 · 화면을 숨긴다.
    var signedInDevicesMissing = false
    /// 차단 · 계정 › 로그인한 기기(하위 화면).
    var showsSignedInDevicesInSettings = false
    /// [빼기]를 눌러 확인을 연 줄(기기 id). 한 번에 하나.
    var signedInDeviceConfirmID: String?
    /// 빼는 중인 줄(기기 id). 한 번에 하나 — 빼는 동안 다른 [빼기]는 잠긴다.
    var signedInDeviceRemovingID: String?
    /// 화면 맨 위 안내 한 줄과 그 색(실패면 빨강).
    var signedInDevicesNotice: String?
    var signedInDevicesNoticeIsError = false
    /// 늦게 온 옛 목록이 새 목록을 덮지 않게 하는 차례 번호.
    @ObservationIgnored var signedInDevicesSerial = 0

    // MARK: 내 주간 목표(A48 12-08) — 로직은 `WorkTimerStorePersonalWeeklyGoal.swift`, 저장 프로퍼티만 여기

    /// 받아 둔 `my_weekly_goal` 응답(못 받음 · 함수 없음이면 nil — 고리는 지금 규칙).
    var personalWeeklyGoal: PersonalWeeklyGoal?
    /// 서버에 함수가 없다(404 · PGRST202). 설정 줄을 숨긴다 — 다음 부르는 때에 다시 묻는다.
    var personalWeeklyGoalMissing = false
    /// 근무 › 내 주간 목표(하위 화면).
    var showsWeeklyGoalInSettings = false
    /// 하위 화면 고르개 값(1~168). [저장] 전엔 서버에 쓰지 않는다.
    var personalWeeklyGoalDraft = 40
    var personalWeeklyGoalSaving = false
    var personalWeeklyGoalNotice: String?
    var personalWeeklyGoalNoticeIsError = false
    /// 디버그 빌드의 '켠 뒤 미리 보기'(서버 스위치가 꺼져 있어도 설정 줄 · 고리를 켠 뒤 모습으로). 출시 빌드 · 시험은 거짓(시험은 직접 켠다).
    @ObservationIgnored var weeklyGoalPreview: Bool = {
        #if DEBUG
        return !CheckPanelVisibility.isRunningTests
        #else
        return false
        #endif
    }()
    /// 늦게 온 옛 읽기가 저장 뒤 값을 덮지 않게 하는 차례 번호.
    @ObservationIgnored var personalWeeklyGoalSerial = 0
    /// 마지막 읽기 시각 · 그때의 고른 그룹(팝오버 열기는 1분에 한 번 · 그룹이 바뀌면 바로).
    @ObservationIgnored var personalWeeklyGoalReadAt: Date = .distantPast
    @ObservationIgnored var personalWeeklyGoalReadTeamID: String?

    /// 미션 보상 연출 싱크. onReactionTrigger 와 **따로 둔 이유**: 그쪽은 `shouldBeVisible` 게이트를 지나므로
    /// 캐릭터를 숨긴 사용자에게는 아무것도 안 뜬다. 보상은 서버가 재화를 이미 올렸고 되돌릴 수 없으므로
    /// 그 게이트를 우회해 peek 으로라도 알려야 한다(배선은 agent-overlay/W2 몫이다).
    @ObservationIgnored var onRewardTrigger: ((ReactionKind) -> Void)?

    // 콕찌르기 페이지 상태. 리그/토큰 보드와 3자 상호 배타(하나 열면 나머지 닫기).
    // pokeDirectory: 앱 사용자 전체(본인 제외), 근무중 먼저·이름순. 페이지가 열려 있는 동안 refresh 루프가 갱신.
    var pokeDirectory: [PokeDirectoryEntry] = []
    var isPokePanelVisible = false
    // 디렉토리 첫 성공 로드 여부('아직 아무도 없음' vs '로드 전/실패' 구분 — tokenBoardLoaded 와 동일 규약).
    var pokeDirectoryLoaded = false
    // 대상별 쿨타임 만료 시각. 성공/서버 cooldown 응답 시 갱신. 표시 카운트다운은 displayNow 기준.
    var pokeCooldownUntil: [String: Date] = [:]
    // 패널 상단 1줄 안내(찌르기 실패 사유 등). 패널 닫기/성공 시 nil.
    var pokeNotice: String?
    // 목록 거르기 칸 '전체 · 근무중 · 자리비움'(2026-11-18 제보). 앱이 켜져 있는 동안 남는다(패널을 닫았다 열어도 고른 칸 그대로) ·
    // 로그아웃하면 전체로 돌아간다(clearPersistedSession). 화면만 거르는 값이라 조회 · 폴링과 무관하다(`PokePresenceFilter`).
    var pokePresenceFilter: PokePresenceFilter = .all
    // 셋째 판 4-4-6 ①② — 콕 목록 맨 위 '그룹 대화방' 묶음을 접어 두었는가(접은 채 기억 — 처음 값은 init 이 defaults 에서) ·
    // 홈 '● N명 근무중 ›'으로 들어왔을 때 그 그룹만 보이는 칩(✕ · 패널을 닫거나 레일로 다시 열면 풀린다). `WorkTimerStorePokeUX3.swift`.
    var pokeGroupRoomsCollapsed = false
    var pokeGroupScope: PokeGroupScope?
    // ── 울트라 재화 지갑 (v0.2.34) ──
    //
    // v0.2.33 의 세 미러(ultraPokeSpentDay / ultraRemainingToday / ultraRemainingDay)는 **통째로 지웠다.**
    // 그 셋은 "오늘 남은 횟수"라는 하루 귀속 개념을 표현하던 값인데, 이번 릴리스에서 울트라는
    // **이월되는 재화**가 됐다. 하루 스탬프를 그대로 두면 자정에 잔량을 버려, 패널 상단 잔량이
    // 다음 sync 까지 조용히 빈칸이 된다 — 재화는 자정에 사라지지 않는데.
    /// 내 울트라 **잔량**. nil = 아직 모름(한 번도 sync 를 못 했거나 실패). **날짜 스탬프가 없는 것이 설계다.**
    /// 화면은 nil 을 0 이 아니라 "—" 로 그린다 — 0 이라고 말하면 그건 거짓말이 될 수 있다.
    var ultraBalance: Int?
    /// 서버가 말해 준 잔량 상한(nil = 모름). **클라에 리터럴 5 를 박지 않는 이유가 이 프로퍼티다** —
    /// 상한은 서버 `ultra_balance_cap()` 하나가 정하고, 클라가 한 벌 더 가지면 서버가 바꿔도 화면만 옛 숫자를 말한다.
    var ultraBalanceCap: Int?
    /// **서버가 말해 준** 무제한 여부(관리자). 클라가 role 로 추측하지 않는다 — 판정은
    /// profiles.role='admin' 하나이고 그것을 아는 쪽은 서버뿐이다(UltraWalletResponse.unlimited 주석).
    /// 기본값 false = "아직 모른다"의 안전한 쪽(숫자를 그린다). 서버가 말해 준 적 없는 사용자에게
    /// 무제한이라고 말하는 것이 그 반대보다 훨씬 나쁘다.
    ///
    /// **깃발이 내려가면 제보 미해결 배지도 같이 내려간다(v0.2.48 수정).** 관리자에서 내려온 뒤
    /// (권한 회수 · 계정 전환) 레일의 제보 배지가 **다음 목록 로드 때까지** 앞서 받은 미해결 건수를 계속
    /// 보여 줬다 — 받은 제보 탭은 `showsFeedbackInbox`(두 값의 곱)로 즉시 닫히는데 배지만 안 닫혀서,
    /// 이제 열 수 없는 화면의 건수가 화면에 남았다.
    ///
    /// 고치는 자리를 **대입 지점(applyUltraWallet)이 아니라 여기**로 잡은 이유: 대입 지점은 하나가
    /// 아니고(지갑 sync 반영 · signOut · 테스트) 앞으로 더 늘어난다. 관찰자에 두면 "관리자가 아닌데
    /// 배지 건수가 남아 있는" 조합이 **어느 경로로도** 만들어지지 않는다. 배지를 그리는 뷰가 관리자
    /// 판정을 하지 않아도 되는 이유가 이것이다(`CheckMenuSideRail.feedbackBadge`).
    /// 반대 방향(false → true)에는 아무것도 하지 않는다 — 건수는 서버가 준다.
    ///
    /// **v0.3.34: 미해결 신고 건수도 같은 자리에서 내려간다.** 그 값은 레일 배지뿐 아니라 **메뉴바 점**까지 켜므로,
    /// 남으면 운영자에서 내려온 사람의 메뉴바에 열 수도 없는 화면의 점이 계속 떠 있다.
    var ultraUnlimited = false {
        didSet {
            guard !ultraUnlimited else { return }
            if feedbackOpenCount != 0 { feedbackOpenCount = 0 }
            if reportOpenCount != 0 { reportOpenCount = 0 }
        }
    }
    /// 마지막 sync 가 **실패**했는가. 잔량 표시의 3분기(불러오는 중 / 못 읽었어요 / 정상)를 가른다.
    /// nil 잔량 하나로는 '아직 안 물어봤다'와 '물어봤는데 못 읽었다'를 가를 수 없다.
    var ultraBalanceFailed = false
    /// 미션 목록(표시용). 서버 응답에서 순수 변환(MissionProgress.rows)으로 만든다.
    var missions: [MissionProgress] = []
    /// 미션을 한 번이라도 성공적으로 받았는가(pokeDirectoryLoaded 와 같은 규약 — 빈 목록과 로드 전을 가른다).
    var missionsLoaded = false
    /// 연속 출근 일수. **표시 전용이고 보상이 없다**(사장님 확정 3). 화면에 보상 칩을 그리지 마라 —
    /// 없는 걸 약속하는 것은 거짓말이고, 서버는 스트릭으로 어떤 적립도 하지 않는다.
    var streakDays = 0
    var streakIncludesToday = false
    /// 미션을 **방금 달성해 루비를 받았다**는 지속 안내(3시간 랩 · 이번 주 근무 단계). 연출(.ultraCharged ·
    /// .rubyReward)은 2초면 사라지므로, 그것만으로는 자리를 비운 사용자에게 아무 증거도 남지 않는다.
    /// v0.3.56 부터 이 줄은 **미션 화면**의 것이다 — 그 화면이 그리고 `closeMissionPanel()` 이 지운다
    /// (예전엔 울트라 화면이 그리고 `closeUltraPanel()` 이 지웠다).
    var missionNotice: String?
    /// 마지막 3시간 랩 안내(맥 셋째 판 4-4-5 4번 — 미션 화면은 이 글을 그리지 않는다, `missionPanelNotice`). 스토어 값 · 시험은 그대로다.
    @ObservationIgnored var missionLapNotice: String?
    /// 미션 줄 › '할 일' 이 보드를 여는 길(AppDelegate 가 잇는다 — 보드는 거기 산다). nil 이면 아무것도 안 함.
    @ObservationIgnored var onOpenTodoBoard: (() -> Void)?
    /// 방금 새로 가입한 사람(맥 셋째 판 4-4-4 4번) — 개인 홈 카드에 '루비 N개를 받았어요 [상점 ›]' 한 줄. 상점을 열거나 로그아웃하면 내린다.
    var showsWelcomeRuby = false
    /// 처음 켜서 저절로 연 팝오버의 맨 위 한 줄(셋째 판 4-4-4 1번). 팝오버가 닫히면 내린다(그 한 번만).
    var showsFirstRunMenuBarHint = false
    /// 소셜 첫 로그인에서 서버 임시 별명이 붙은 새 계정이었다 — 별명을 정하고 나면 위 한 줄을 세운다(옛 계정의 나이 확인만이면 세우지 않는다).
    @ObservationIgnored var welcomeRubyPendingProfile = false
    /// 서버가 말해 준 미션 1호 목표 초(nil = 아직 모름). **판정용이 아니라 발화 시점 계산용이다** —
    /// 클라가 3시간을 넘겼다고 판단해도 받는지 여부는 서버가 정한다.
    @ObservationIgnored var ultraMissionTargetSeconds: Int?
    /// 마지막 지갑 sync 시각. `.periodic` 스로틀(5분)의 유일한 근거다.
    @ObservationIgnored var lastUltraWalletSyncAt: Date?
    /// 이번 주 누적 근무 보상(v0.3.55 · `weekly_work_status`). **nil = 아직 모름**(한 번도 못 받았거나 함수가 없는 옛 서버) —
    /// 그때 미션 화면(v0.3.56 — 예전엔 울트라 화면)은 주간 줄을 **안 그린다**(0분으로 그리면 거짓말이다). 실패는 알던 값을 지우지 않는다(잔량과 같은 규약).
    var weeklyWork: WeeklyWorkStatus?
    /// 마지막 주간 조회를 **발사한** 시각. "1분에 한 번 넘게 묻지 않는다"의 유일한 근거다(WorkTimerStoreWeeklyWork.swift).
    @ObservationIgnored var lastWeeklyWorkFetchAt: Date?
    /// 근무가 끝난 직후의 조회가 1분 창에 막혀 **빚으로 남았다**. 폴링 tick 이 1분이 지나면 갚는다.
    @ObservationIgnored var weeklyWorkFetchOwed = false
    // ── 도전 미션 · 받기(v0.3.58 · `achievements_status` · `achievement_claim` · `weekly_work_claim`) ── 박자 · 반영 · 받기 ·
    //    배지는 WorkTimerStoreAchievements.swift.
    /// 마지막으로 받은 도전 미션. **nil = 아직 모름**(한 번도 못 받았다). 실패는 알던 값을 지우지 않는다(주간 줄과 같은 규약).
    var achievements: AchievementStatus?
    /// 이 서버엔 도전 미션이 없다(404 · PGRST202 — db push 전 창). 참이면 미션 화면이 절을 **조용히 감춘다**(실패 문구도 없다).
    /// 다음 박자에 다시 묻고, 답이 오면 내려간다(앱이 켜진 채 서버가 올라와도 절이 선다).
    var achievementsUnavailable = false
    /// 마지막 조회가 실패했다(네트워크 · 5xx · 해석 실패). 한 번도 못 받았으면 절이 "미션을 불러오지 못했어요" + [다시 시도]를 그린다.
    var achievementsFailed = false
    /// 떠 있는 조회(한 번에 하나 — 겹친 박자는 떠 있는 답을 같이 기다린다).
    @ObservationIgnored var achievementsFetchTask: Task<Void, Never>?
    /// 도전 미션 응답을 옮긴 횟수. 조회가 떠날 때 찍고, 도착했을 때 그 사이 **받기 응답**이 옮겨졌으면 그 조회는 버린다
    /// (받기 전에 떠난 조회가 늦게 와서 방금 받은 줄에 [받기]를 다시 세우지 않게). 화면이 읽지 않는다.
    @ObservationIgnored var achievementsApplySerial = 0
    /// 떠 있는 받기(키 — 전부 받기는 `achievementClaimAllSlot`). 같은 키는 한 번에 하나(두 번 눌러도 요청 1건) · 버튼이 흐려진다.
    var achievementClaimsInFlight: Set<String> = []
    /// 주간 받기가 떠 있다(전부 받기 하나뿐이다).
    var weeklyClaimInFlight = false
    /// 주간 받기 응답을 옮긴 횟수(주간 조회가 떠날 때 찍고, 그 사이 받기가 옮겨졌으면 그 조회는 버린다 — 위와 같은 이유). 화면이 읽지 않는다.
    @ObservationIgnored var weeklyClaimSerial = 0
    /// 마지막 받기가 실패한 도전 미션 키. 그 줄이 [받기] 옆 보조 문장 자리에 실패 문장을 그린다 — 안내줄(`missionNotice`)로 띄우면
    /// 절 **위**에 끼어 줄을 밀고, 아래 줄을 누른 사람에겐 스크롤 밖이라 안 보였다(검토 지적 2026-10-19). 그 키의 받기가 답을 받으면
    /// 내려가고, 미션 화면 · 팝오버를 닫으면 비운다.
    var achievementClaimFailedKeys: Set<String> = []
    /// 마지막 주간 받기가 실패했다(같은 이유로 주간 줄 안에서 말한다).
    var weeklyClaimFailed = false
    /// 받기 연출(줄 자리 → 그 순간). 키는 `MissionClaimBurst.achievementTarget(series:)` · `weeklyTarget`. 미션 화면 · 팝오버를 닫으면 비운다
    /// (다시 열었을 때 지난 연출이 또 재생되지 않게).
    var missionClaimBursts: [String: MissionClaimBurst] = [:]
    /// 연출 순번(같은 줄을 또 받으면 새 순번 → 뷰가 처음부터 다시 그린다). 화면이 읽지 않는다.
    @ObservationIgnored var missionClaimBurstSerial = 0
    // ── 일일 미션(v0.3.64 · 응답의 최상위 `daily` · `daily_mission_claim`) — 반영 · 받기 · 배지는 WorkTimerStoreAchievements.swift.
    /// 떠 있는 일일 받기(키 — 전부 받기는 `achievementClaimAllSlot`). 누적 미션 받기와 **따로** 센다(받는 함수가 다르다).
    var dailyMissionClaimsInFlight: Set<String> = []
    /// 마지막 받기가 실패한 일일 키(그 줄의 보조 문장 자리가 실패를 말한다 — 누적 줄과 같은 규약).
    var dailyMissionClaimFailedKeys: Set<String> = []
    // ── 기간 이벤트 미션(크리스마스 근무 미션 → 순록 아잉이 · 응답의 최상위 `event_missions` · `event_mission_claim`) —
    //    받기 · 배지는 WorkTimerStoreEventMissions.swift.
    /// 떠 있는 이벤트 받기(키). 같은 키는 한 번에 하나(두 번 눌러도 요청 1건) · 버튼이 흐려진다. 누적 · 일일과 **따로** 센다.
    var eventMissionClaimsInFlight: Set<String> = []
    /// 마지막 이벤트 받기가 실패 · 거절된 키 → 그 줄의 부제 자리에 띄울 짧은 안내(어휘마다 — `EventMissionCopy.claimFailure`).
    /// 그 키의 받기가 실패 아닌 답을 받으면 내려가고, 미션 화면 · 팝오버를 닫으면 비운다(누적 줄과 같은 규약).
    var eventMissionClaimFailures: [String: String] = [:]
    // ── 산타 보스전(12-21 · WorkTimerStoreSantaBoss.swift) — 미션 화면 '크리스마스 이벤트' 의 산타 줄 · 게임 창.
    /// 마지막으로 읽은 행사 상태(`event_boss_state` · 시작 · 잡기 응답이 갱신). nil = 모름 · 이 서버엔 행사 없음 → 줄 없음.
    var santaBossState: SantaBossState?
    /// 떠 있는 상태 읽기(같은 때 둘을 띄우지 않는다).
    @ObservationIgnored var santaBossFetchTask: Task<Void, Never>?
    /// 마지막으로 서버가 행사 상태를 답한 때(실패는 안 적는다 · 팝오버를 열 때의 10분 문 — `refreshSantaBossStateForMenu`).
    @ObservationIgnored var lastSantaBossFetchAt: Date?
    /// 서버 시계 − 이 맥 시계(밀리초). 마지막 도전 미션 응답의 `server_now_ms` 로 잰다 — 일일 줄의 "하루가 끝났나"를 **서버 시각**으로
    /// 판정하려고(이 맥의 시계가 틀려도 어제 [받기]를 세우지 않게). 화면이 직접 읽지 않는다(`estimatedServerNowMs()`).
    @ObservationIgnored var achievementsServerClockOffsetMs = 0
    /// 넘긴 것을 **적어 둔** 일일 리셋 시각(`reset_at_ms`). 관찰 대상이다 — 시계는 관찰 밖이라, 자정을 넘긴 사실을 여기 한 번 써야
    /// 열린 화면의 [받기] · "받을 보상 N개" · 레일 배지가 그 자리에서 다시 그려진다(검토 지적 2026-10-22). 쓰는 곳은
    /// `noteDailyMissionRollover()` 하나다(깨우개 · 팝오버 다시 열기 · 막힌 [받기]). 적은 넘김은 시계 차 추정이 흔들려도 되돌아가지 않는다.
    var dailyMissionRolloverNoted: Int?
    /// 게임 결과 조회가 떠 있는 조회에 막혔다 — 그 조회는 판이 서버에 남기 **전**에 떠났을 수 있으니, 끝나면 정확히 한 번 더 묻는다
    /// (검토 지적 2026-10-22 · `GomokuStore` 의 stateAgain 과 같은 꼴 · 타이머 없음 · 최대 +1건). 화면이 읽지 않는다.
    @ObservationIgnored var achievementsRefetchAfterInFlight = false
    // 내 토큰 사용량 공개 여부(profiles.token_usage_public 미러). 로그인 후 서버값 1회 로드, 토글은 낙관 반영.
    var tokenUsagePublic = true
    /// 공개 여부가 **확정**됐는가 — 서버 응답이 왔거나 **사용자가 직접 골랐거나**(setTokenUsagePublic 이 GET 전에 세운다:
    /// 폴링 첫 tick 이 그 선택을 덮지 않게). 그래서 이것은 '서버에서 받았다'의 증거가 아니다 — 그 용도는 아래 플래그다.
    @ObservationIgnored var tokenUsagePublicLoaded = false
    /// 수집 설정(token_usage_collect)이 **서버에서 실제로 도착**했는가. loadTokenUsagePrivacyIfNeeded 가 응답을 받았을 때만
    /// true, 로그아웃 리셋에서 false. Codex 계정 프로브(외부 프로세스)의 게이트가 이것이다(리뷰 2차 P2): tokenUsagePublicLoaded 를
    /// 게이트로 쓰면 로그인 직후 공개 토글 한 번이 '설정 도착'으로 읽혀 거부자의 맥에서 `codex app-server` 가 뜬다.
    @ObservationIgnored var tokenUsageCollectLoaded = false
    /// 집중 모드(콕찌르기 수신 거부, profiles.focus_mode 미러). 켜면 남이 나를 못 찌른다 — 판정은 서버가 한다.
    /// 뷰가 토글 상태를 그리므로 관찰 대상이다. 로그인 후 1회 로드(토큰 설정과 같은 GET)하고 토글은 낙관 반영.
    /// v0.2.51 부터 이 값은 **켜짐/꺼짐만** 말한다. 몇 단(1단 3시간·2단 계속)인지는 이 맥의 기록과 합친 파생값
    /// `focusStage(now:)` 가 말한다 — 서버는 여전히 불리언 하나만 안다(WorkTimerStorePoke 의 '집중 모드 2단' 절).
    var focusMode = false
    /// 집중 모드 단계 기록(defaults, 사용자별 키)이 바뀐 횟수. **관찰 대상인 이유**: 1단 → 2단 전환은 서버값(focusMode)이
    /// true 그대로라, 이 카운터가 없으면 버튼 잎이 다시 그려지지 않는다(기록 자체는 defaults 라 Observation 이 못 본다).
    /// 사용자 누름·만료·서버 꺼짐에서만 오른다 — 초침에는 오르지 않는다.
    var focusStageRevision = 0
    /// 서버가 지금 들고 있다고 **확인된** focus_mode(nil = 모름). 설정 GET 과 PATCH 성공만 쓴다 — 실패는 쓰지 않는다
    /// (실패한 요청은 대개 반영되지 않았다). 1단 → 2단에서 요청을 아끼는 근거이자, 사용자 누름이 실패했을 때 화면이 돌아갈 값이다.
    @ObservationIgnored var focusModeServerValue: Bool?
    /// 날아가는 중인 집중 모드 PATCH 의 값(nil = 없음). **한 번에 하나만** 보낸다(reconcileFocusModeWithServer 주석).
    @ObservationIgnored var focusPatchInFlight: Bool?
    /// 1단 만료 PATCH false 가 실패했을 때 다시 보낼 수 있는 가장 이른 시각(clock 기준). nil = 재시도 대기 없음.
    @ObservationIgnored var focusExpiryRetryAt: Date?
    /// 이 맥에서 단계가 바뀐 횟수(누름·만료). 설정 GET 이 나간 **뒤에** 바뀌었으면 그 응답(더 낡은 서버값)으로 화면을 덮지 않는 근거다.
    @ObservationIgnored var focusIntentSerial = 0
    // 내 토큰 사용량 **수집** 여부(profiles.token_usage_collect 미러). 공개 여부와 독립이다 —
    // 공개는 '남의 순위판에 뜨는가', 수집은 '서버에 쌓이는가'. 앱에서 바꾸는 값이 아니라 서버가 정한다.
    // 실효는 서버 트리거가 내고(구버전 클라도 함께 막힌다), 이 플래그는 헛업로드를 줄이는 부수 장치다.
    // v0.2.41 부터 **관찰 대상**이다 — 내 기록 패널이 이 값으로 토큰 잔디 섹션의 표시/숨김과 본문 높이 예산을
    // 가른다(CheckMenuView: showsTokenGrid). @ObservationIgnored 로 두면 로그인 수십 초 뒤 서버 설정이
    // 도착해 false 로 바뀌어도 body 가 다시 돌지 않아, 거부자에게 (로컬값으로 칠해진) 토큰 잔디가 계속 보이고
    // 높이 예산도 섹션이 있는 값으로 굳는다(팝오버 루트는 v0.2.38 에서 매초 재렌더를 끊어 놔 우연한 갱신도 없다).
    var tokenUsageCollect = true
    // 수신 찔림 폴링 태스크(로그인 중 15초 타이머. 실제 take_pokes 는 근무중에만 나간다 — O1/takePokesIfWorking).
    // refresh 루프와 별도인 이유는 유휴 주기(수백 초)로는 말풍선 전달이 너무 늦기 때문이다.
    var pokePollTask: Task<Void, Never>?
    /// 진행 중인 drain. 있으면 새 요청을 만들지 않고 **트레일링 한 번**으로 접는다(requestDrain 주석).
    @ObservationIgnored var drainInFlight: Task<Void, Never>?
    /// drain 이 도는 동안 새 신호가 왔는가. 끝난 뒤 정확히 1회 더 돈다.
    @ObservationIgnored var drainPendingTrailing = false
    /// 수신 찔림 싱크. 오버레이 컨트롤러가 연결해 움찔+말풍선(숨김 시 peek)으로 표시한다(관찰 대상 아님).
    @ObservationIgnored var onPokesReceived: (([ReceivedPoke]) -> Void)?

    // ── 짧은 메시지(최대 3글자). 찔림과 **같은 표·같은 폴링**으로 도착한다(take_pokes 의 kind="message" 행). ──
    /// 아직 사용자에게 보여주지 않은 수신 메시지 **큐**(도착 순 FIFO). 마지막 1건만 남기지 않는 이유는
    /// 찔림과 메시지의 값이 다르기 때문이다 — 찔림은 "누가 불렀다"가 전부라 배치를 한 문장으로 합쳐도 손실이 없지만
    /// (CheckOverlayWindow.pokeBubbleText), 메시지는 보낸 사람이 3글자를 골라 담은 내용이고 take_pokes 는 서버에서
    /// **원자 소비**라 여기서 덮어쓰면 그 글자는 영영 복구할 수 없다. 15초 폴링이라 두 명이 동시에 보내면 한 틱에
    /// 여러 건이 오는데, 표시 수단인 말풍선은 한 번에 하나뿐이므로 큐로 세워 두고 한 건씩 흘린다.
    /// 찔림 싱크(onPokesReceived)처럼 콜백으로 흘리지 않는 이유도 같다 — 콜백은 배치를 통째로 던져
    /// 이 순서 규약을 우회한다. 표시 권한은 이 큐 하나에만 둔다.
    var receivedMessages: [ReceivedMessage] = []
    /// **말풍선으로 이미 뜬** 마지막 메시지 1건(팝오버의 "놓친 것 확인"용). 큐에서 소비될 때 여기로 옮겨 담기므로
    /// 큐가 비어도 남는다 — 이 칸이 없으면 자리를 비운 사이 온 "밥?"이 6초 뜨고 사라져, 서버가 이미 원자 소비한
    /// 그 글자를 확인할 방법이 앱 어디에도 없다.
    ///
    /// **왜 1건인가**(N건 이력이 아니라): 큐 단계의 손실과 성격이 다르다. 큐에서 덮어쓰면 '한 번도 안 뜬 것'이
    /// 사라지지만, 여기서 밀리는 것은 '떴는데 못 본 것'이다 — 앱은 찔림에 대해 이미 후자를 기록 없이 흘려보내고
    /// 있고, 메시지만 대화 이력을 갖는 것은 다른 제품이다. 팝오버 높이 예산(26명 목록에서 이미 654/700pt)도
    /// 목록을 감당하지 못한다. 한계는 분명하다: 한 틱에 여러 건이 와서 전부 표시되면 마지막 1건만 남는다.
    /// 그게 실제 문제로 확인되면 링 버퍼로 늘리면 되고, 그때 이 이름은 그 목록의 첫 원소로 남는다.
    ///
    /// **영속하지 않는다.** 3글자 메시지는 휘발성이 성격에 맞고, 디스크에 남기면 계정 전환·기기 간 불일치라는
    /// 버그 종을 통째로 들여온다(ultraPokeSpentDay 와 같은 판단).
    var lastShownMessage: ReceivedMessage?
    /// 메시지 전송 결과 1줄 안내. **pokeNotice 와 따로 둔다** — 두 동작이 같은 패널에 살아도 결과는 각자의 것이고,
    /// 한 칸을 나눠 쓰면 찌르기 실패 문구가 메시지 성공 위에 남는다(displayNameNotice 를 따로 둔 것과 같은 규약).
    var messageNotice: String?
    /// 전송 왕복이 떠 있는지. **관찰 대상**이다 — 보내는 동안 버튼을 잠그지 않으면 연타로 같은 말이 두 번 나간다.
    ///
    /// ★ **쿨타임 잠금이 아니다**(v0.2.49). `messageCooldownUntil` 은 통째로 지웠다 — 서버가 메시지 쿨타임을
    ///   폐지했고(찌르기만 60초를 유지한다), 아무도 갱신하지 않는 미러가 남으면 화면에 카운트다운이 되살아난다.
    var isSendingMessage = false

    // ── 메시지 창(v0.2.49) — 12시간 이력 · 대화 상대 목록 · 입력 초안 ──
    //
    // 로직은 전부 `WorkTimerStoreMessages.swift` 확장에 있다. 저장 프로퍼티만 여기 있는 이유는 언어 제약이다
    // (`@Observable` 본체 밖 extension 에는 저장 프로퍼티를 넣을 수 없다) — 설계 의도가 아니다.
    //
    // **폴링을 붙이지 마라.** 이력은 창을 열 때·[새로고침]·전송 성공·**수신 폴링이 새 메시지를 물어왔을 때**만
    // 받는다(마지막 것은 이미 도는 15초 폴링에 얹혀 있다 — `enqueueReceivedMessages`).

    /// 1:1 대화 패널이 팝오버 안에 떠 있는가(v0.2.50 — 별도 창에서 하위 패널로 내려왔다).
    /// 다른 패널과의 상호 배타 깃발이자 "도착 시 이력 갱신" 게이트다.
    ///
    /// ★ 이 깃발도 `CheckMenuView.isSubPanelOpen` 에 들어가 있어야 한다(위 isFeedbackPanelVisible 과 같은 이유).
    var isMessagePanelVisible = false
    /// 대화 말풍선 본문 글자 크기(0.4.5 — ⌘+ · ⌘− · ⌘0, 1:1 · 그룹 대화방이 같이 쓴다 · 이 맥에 저장 — `ChatTextSize.swift`).
    var chatTextSize: ChatTextSize = .standard
    /// 바꿀 때 목록 위에 잠깐 뜨는 "글자 120%"(1초 남짓 뒤 지운다).
    var chatTextSizeNotice: ChatTextSizeNotice?
    @ObservationIgnored var chatTextSizeNoticeTask: Task<Void, Never>?
    /// 안내가 떠 있는 시간(초). 시험이 줄인다.
    @ObservationIgnored var chatTextSizeNoticeSeconds: Double = 1.2
    /// 어디서 이 대화로 들어왔는가. [뒤로]가 돌아갈 곳을 정하는 유일한 근거다(울트라 패널과 같은 규약).
    ///
    /// **`private(set)` 이 아닌 이유는 설계가 아니라 파일 경계다** — 이 값을 쓰는 두 곳
    /// (`openMessagePanel` · `closeMessagePanel`)이 `WorkTimerStoreMessages.swift` 확장에 있고,
    /// Swift 는 다른 파일의 확장에서 private setter 에 못 닿는다(ultraPanelOrigin 은 본체에 붙어 있어
    /// 그 제약을 안 만났을 뿐이다). **그 둘 말고 어디서도 대입하지 마라** — 진입 맥락을 바깥에서 바꾸면
    /// [뒤로]가 사용자가 지나온 적 없는 화면으로 간다.
    var messagePanelOrigin: MessagePanelOrigin = .poke
    /// 사람 프로필 카드(2026-12-05 — 팝업 안 덮개, `WorkTimerStorePersonProfile`). **패널이 아니다** — 높이를 바꾸지 않는
    /// 덧그림이라 `is…Visible = false` 깃발로 짓지 않는다(패널 깃발 시험 `everyPanelFlagIsCountedInTheTokenRowGate`).
    /// 화면은 `visiblePersonProfile`(연 화면 열쇠 == 지금 열쇠)로만 그린다.
    var personProfile: PersonProfileState?
    /// 카드를 여는 순번(늦게 온 보드 · 순위 · 목록 응답이 다음 카드에 붙지 않게).
    @ObservationIgnored var personProfileSerial = 0
    /// 고른 그룹 보드를 마지막으로 받아들인 시각(`clock()` — `adoptGroupBoardSnapshot`). 보드를 비우면 함께 비운다. 남의 근무 중 줄을
    /// '연결 끊김'으로 멈추는 판정(`groupBoardOverdue(now:)`)에 쓴다 — 홈 줄 · 근무 중 수 · 사람 프로필 카드가 같이(덧붙임 M-1 ·
    /// 결재 #d_BkiIxCt8zPeQ). 값을 바꿀 때마다(받음 · 비움) '그 뒤 받기 실패' 표시를 걷고 받은 차례를 올린다.
    @ObservationIgnored var groupBoardReceivedAt: Date? {
        didSet {
            groupBoardMissedAt = nil
            groupBoardReceiptSerial &+= 1
        }
    }
    /// 보드를 받은 **뒤** 받기 시도(30초 박자 · 팝업 즉시 새로고침 · 지금 길)가 새 보드 없이 끝난 시각 — 실패 · 과부하 쉬기 · 백오프
    /// (12-06 검토 H-1). 받기가 잘 되는 동안 근무 밖 박자(약 300초)로 보드가 묵는 것과, 받기가 실제로 끊긴 것을 가른다.
    @ObservationIgnored var groupBoardMissedAt: Date?
    /// `groupBoardReceivedAt` 이 바뀐 차례 — 받기 시도 하나가 새 보드를 받았는지 시계 없이 가른다(`endGroupBoardAttempt`).
    @ObservationIgnored var groupBoardReceiptSerial = 0
    /// 목록(`app_user_directory`)의 `team_ids` — 사람 → 함께 든 그룹(nil = 모름). CheckCore 의 `PokeDirectoryEntry` 에 칸을 더하면
    /// 폰이 같이 쓰는 모델이 바뀌므로 맥 스토어에만 둔다(인계 2-2). `performLoadPokeDirectory` 가 채운다.
    var pokeDirectoryTeamIDs: [String: [String]?] = [:]
    /// 최근 12시간 이력(오래된 것 → 최신). **사람이 쓴 문장이다. 로그로 흘리지 마라.**
    var messageHistory: [MessageHistoryEntry] = []
    /// 한 번이라도 성공적으로 받았는가(빈 이력과 로드 전을 가른다 — 제보 목록과 같은 3플래그 규약).
    /// 스키마 부재(서버 배포 전)도 여기서 true 가 된다 — 그건 실패가 아니라 '아직 함수가 없다'이다.
    var messageHistoryLoaded = false
    var messageHistoryLoading = false
    /// 마지막 조회가 (취소도 스키마 부재도 아닌) 실패로 끝났는가. true 면 실패 문구 + [다시 시도].
    var messageHistoryFailed = false
    /// 지금 보고 있는 대화 상대(nil = 아무도 안 골랐다). 왼쪽 목록의 선택이자 [보내기]의 대상이다.
    var selectedMessagePeerID: String?
    /// 입력 초안. **스토어에 두는 이유**는 전송 성공에 이것을 비우는 일이 스토어의 책임이기 때문이다 —
    /// 뷰 `@State` 에 두면 "성공했는데 글이 그대로 남아 두 번 보낸다"를 헤드리스로 잴 방법이 없다(제보 초안과 같은 규약).
    var messageDraft: String = ""
    /// 상대별 '여기까지 읽었다' 시각. **읽음 기능을 모르는 서버에서만** 안 읽은 점의 근거다(v0.3.30 부터).
    ///
    /// 서버가 읽음을 알면(`message_history_with_reads`·`message_unread_summary`) 점은 서버 판정 + 낙관 읽음
    /// (`messageOptimisticReads`)으로 계산되고 이 값은 쓰이지 않는다 — 기기 시계로 서버 시각을 다시 비교하면 같은 초 안의
    /// 메시지들이 서로 뒤바뀐다. db push 가 앱보다 늦은 창(옛 서버)을 위해 남겨 둔다.
    ///
    /// **영속하지 않는다**(ultraPokeSpentDay 와 같은 판단): 하루면 사라지는 이력에 계정 전환·기기 간
    /// 불일치라는 버그 종을 들여올 이유가 없다. 앱을 다시 켜면 전부 '안 읽음'으로 시작하고, 그건
    /// 틀린 쪽으로 틀려도 안전한 방향이다(못 본 말을 못 봤다고 말한다).
    var messageReadStamps: [String: Date] = [:]

    // ── 메시지 읽음(v0.3.30) — 서버 경계 · 낙관 읽음 · 요약 ──
    //
    // 로직은 `WorkTimerStoreMessages.swift` 의 읽음 절에 있다(저장 프로퍼티만 언어 제약으로 여기 산다).
    // **셋 다 계정에 묶인다** — clearPersistedSession 이 지운다(남기면 다음 사람 화면에 앞 사람의 점이 뜬다).

    /// 서버가 읽음 기능을 지원하는가(마지막 이력 조회가 `message_history_with_reads` 로 성공했는가).
    /// false 면 뷰는 보낸 말풍선 옆 1 을 숨긴다 — 모르는 것을 "안 읽음"이라고 그리면 거짓이다.
    var messageReadReceiptsAvailable = false
    /// 마지막으로 받은 안 읽음 요약(서버 판정)과 그 요청의 일련번호. nil = 아직 못 받았다(옛 서버 포함).
    var messageUnreadSummary: MessageUnreadSummarySnapshot?
    /// [모두 읽음]이 이력을 다시 받는 중인가(두 번 눌러도 한 번만 돈다 — `markAllConversationsRead`).
    var messageMarkAllReadInFlight = false
    /// 마지막 이력이 읽음 칸을 실어 왔을 때의 일련번호와 **서버 순서**. nil = 이력이 읽음을 모른다(옛 서버·아직 안 받음).
    var messageHistoryReadSnapshot: MessageHistoryReadSnapshot?
    /// 상대별 낙관 읽음 — 읽음 처리를 보낸 순간 점을 바로 끄기 위한 기록. 서버 스냅샷이 이 기록보다 **나중에**
    /// 나간 요청이면 서버가 이긴다(`MessageUnreadRules`). 실패해도 되돌리지 않는다(다음 새로고침이 사실을 말한다).
    var messageOptimisticReads: [String: MessageOptimisticRead] = [:]

    // ── 대화창 찌르기 기록(v0.3.65) — 로직은 `WorkTimerStoreMessagePokes.swift` ──
    // 메시지 상태와 **따로** 든다: 찌르기가 `messageHistory` 에 섞이면 메시지 읽음 경계·메뉴바 점·말풍선 필터가 찌르기 id 를 메시지로 읽는다.
    // 셋 다 계정에 묶인다 — clearPersistedSession 이 지운다.

    /// 대화 기록의 찌르기 줄(시간순). 마지막 이력 응답의 찌르기 + 그 뒤 take_pokes 로 받아 바로 넣은 것.
    var messagePokeLog: [MessagePokeLogEntry] = []
    /// 찌르기 기록을 실어 온 마지막 이력의 일련번호와 서버 순서. **nil = 서버가 찌르기 기록을 모른다**(옛 서버로 접었다 · 아직 못 받았다) —
    /// 그때는 찌르기 줄도 찌르기 안 읽음도 없다(지금처럼).
    var messagePokeLogSnapshot: MessageHistoryReadSnapshot?
    /// 마지막 이력 응답의 서버 시각 순위(행 id → 순위). 같은 초의 메시지·찌르기 선후다(`MessageConversationTimeline`).
    var messagePokeChronology: [String: Int] = [:]
    /// 상대별 찌르기 낙관 읽음(메시지의 `messageOptimisticReads` 와 같은 규칙).
    var messagePokeOptimisticReads: [String: MessageOptimisticRead] = [:]

    // ── 이전 대화 더 보기(2026-11-11 — 메시지 30일 보관) — 로직은 `WorkTimerStoreMessageOlder.swift` ──
    // 24시간 머리(`messageHistory`)와 **따로** 든다: 지난 쪽이 머리에 섞이면 읽음 경계(`markTarget`)가 옛 줄을 "마지막 받은 말"로
    // 고르거나 24시간 너머의 받은 말이 메뉴바 점을 켠다. 전부 계정에 묶인다 — clearPersistedSession 이 지운다.

    /// 상대별 지난 쪽(오래된 것 → 최신). 머리보다 앞에 그려진다. 패널을 닫거나 상대를 바꾸면 비운다(가장 사적인 표면).
    var messageOlderPages: [String: [MessageHistoryEntry]] = [:]
    /// 상대별 다음 쪽 커서(서버가 준 가장 오래된 줄의 µs · id). 없으면 다음 누름은 커서 없이 최신부터 묻는다. 화면이 안 읽는다.
    @ObservationIgnored var messageOlderCursors: [String: MessagePageCursor] = [:]
    /// 상대별 "더 이전 쪽이 있는가"(서버 답). 모르면 nil(아직 안 눌렀다).
    var messageOlderHasMore: [String: Bool] = [:]
    var messageOlderLoading = false
    /// 마지막 지난 쪽 조회가 실패했는가(함수 없음이 아니다 — 다시 누르면 다시 묻는다).
    var messageOlderFailed = false
    /// `message_page` 를 쓸 수 있는가(세 갈래 — 문은 없다): nil = 모름(버튼을 보인다) · false = 함수 없는 서버(버튼을 숨긴다)
    /// · true = 한 번이라도 성공했다(입력칸 안내가 30일 문장이 된다). false 는 **영구히 들지 않는다** — 다음 패널 열기에서 nil 로
    /// 되돌린다(db push 는 앱이 떠 있는 동안 끝난다).
    var messageOlderAvailable: Bool?
    /// 지난 쪽을 붙인 직후 대화가 제자리를 지키게 하는 표(뷰가 이 id 를 위에 맞춘다). 번호가 바뀔 때만 움직인다.
    var messageOlderScrollAnchor: MessageOlderScrollAnchor?
    /// 지난 쪽 조회의 순번 — 비울 때마다 올려 날아가던 응답을 버린다(닫기 · 상대 바꾸기 · 차단 · 로그아웃).
    @ObservationIgnored var messageOlderRequestToken = 0

    // ── 메시지 사진(2026-11-11 — 맥 0.3.86) — 로직은 `WorkTimerStoreMessagePhotos.swift`, 전선은 코어 `MessagePhotoWire.swift` ──
    // 24시간 머리(`messageHistory`)에는 사진 칸이 없다 — 사진은 **따로 든 표**(`messagePhotoMeta`)로 배우고 그릴 때만 얹는다(머리 · 안 읽음 ·
    // 읽음 경계는 한 글자도 안 바뀐다). 전부 계정에 묶인다 — clearPersistedSession 이 지운다(그림 캐시까지).

    /// 상대별 사진 칸(메시지 id → 사진 · 설명). 대화를 열 때 · 열린 대화에 받은 말이 올 때 `message_page` 로 배운다(지난 쪽 줄도 든다).
    var messagePhotoMeta: [String: [String: MessagePhotoMeta]] = [:]
    /// 사진 칸을 `message_page` 로 받을 수 있는가: nil 모름 · false 함수 없는 서버(다음 패널 열기까지 안 묻는다) · true 받아 봤다.
    @ObservationIgnored var messagePhotoMetaAvailable: Bool?
    /// 고른 사진(미리 보기 덮개 · 보내기 전). nil = 고른 사진이 없다. 실패해도 남는다(다시 [보내기]).
    var messagePhotoDraft: MessagePhotoDraft?
    /// 고른 사진을 줄이는 중(떼어 낸 작업).
    var messagePhotoPreparing = false
    /// 이 세션에 사진 문이 닫혀 있음을 배웠다(서버 `unsupported_client` · 함수/버킷 없음) — 다음 패널 열기까지 [사진] 버튼을 숨긴다.
    var messagePhotoSendClosed = false
    /// 크게 보기(대화 자리 덮개). nil = 안 띄웠다.
    var messagePhotoViewer: MessagePhotoViewerItem?
    /// 사진 그림 메모리 캐시(저장소 **경로**가 열쇠 — 서명 URL 은 바뀐다). 디스크에 남기지 않는다.
    let messagePhotoImages = MessagePhotoImageCache()
    /// 사진 칸 조회의 비관찰 장부(연 상대 · 덮은 id · 날아가는 조회 · 뒤따를 한 번 · 순번).
    @ObservationIgnored var messagePhotoRuntime = MessagePhotoRuntime()
    /// 사진 바이트 받기(주입 — 시험 전용). nil 이면 서명 URL 로 받는다(시험 프로세스에서는 주입 없이 네트워크로 안 나간다).
    @ObservationIgnored var messagePhotoDataLoader: (@Sendable @MainActor (String) async throws -> Data)?
    /// 머리 변화 뒤 사진 칸 조회를 모으는 잠(주입 — 프로덕션은 실제 수면 `messagePhotoMetaDebounceSeconds`).
    @ObservationIgnored var messagePhotoMetaDebounceSleep: @Sendable (TimeInterval) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 운영자 신고함: 신고 id → 신고된 사진 경로(`report_admin_photo_paths`). `ContentReportAdminRow` 에 칸을 더하지 않는다(V0334 계약).
    var reportAdminPhotoPaths: [String: String] = [:]
    /// 운영자 신고함에서 크게 펼친 사진의 신고 id.
    var reportAdminPhotoEnlargedID: String?
    /// 사진 경로를 이미 물어본 신고 id(사진이 없다는 답도 든다) — 목록을 다시 받아도 새 id 만 묻는다.
    @ObservationIgnored var reportAdminPhotoChecked: Set<String> = []
    /// 읽음 절의 비관찰 장부(일련번호 · 왕복 직렬화 · 스로틀). 한 덩어리로 들어 로그아웃에서 한 줄로 비운다
    /// (RealtimeRuntime 과 같은 이유 — 흩뿌리면 "하나를 안 지웠다"가 이 계층에서 가장 흔한 누수다).
    @ObservationIgnored var messageReadRuntime = MessageReadRuntime()
    /// 메시지 활동 합치기 창의 잠(주입, v0.3.30 m-fix2 · 부록 B-2). `wakeGateSleep` 과 같은 규약 — 프로덕션은 실제 수면이고
    /// (`messageReadSignalCoalesceSeconds` 초), 테스트는 짧게 줄이거나 문으로 갈아 끼워 창이 닫히는 순간을 **정한다**.
    @ObservationIgnored var messageReadSignalSleep: @Sendable (TimeInterval) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 메시지 응답 유실 재시도 앞의 잠(주입, 2026-10-30 안정화). 위와 같은 규약 — 프로덕션은 실제 수면
    /// (`messageSendRetryDelaySeconds` 초), 테스트는 문으로 갈아 끼워 재시도가 나가는 순간을 정한다.
    @ObservationIgnored var messageSendRetrySleep: @Sendable (TimeInterval) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 지금 화면에 서 있는 **대화 뷰들**의 표식(v0.3.31 M4). `CheckMessageView` 가 나타날 때 넣고 사라질 때 뺀다.
    ///
    /// Bool 한 칸이 아니라 집합인 이유: 뷰 정체성이 바뀌는 순간(패널을 다시 세우는 조합) SwiftUI 는 **새 뷰의 나타남과 옛 뷰의
    /// 사라짐을 어느 순서로든** 부를 수 있다. 한 칸에 마지막 쓰기로 적으면 "새 뷰 나타남 → 옛 뷰 사라짐" 순서에서 떠 있는 대화가
    /// 안 보인다고 남는다 — `isMenuPresented` 가 두 출처(onAppear·키 창 통지)로 정확히 그렇게 굳어 도착한 메시지가 안 그려졌다
    /// (V0331MessageArrivalTests 의 콜백 순서 모형). 뷰마다 제 표식을 넣고 빼면 순서와 무관하게 수렴한다.
    @ObservationIgnored var messageConversationViewTokens: Set<UUID> = []
    /// 팝오버 창이 **창 서버 기준으로** 지금 화면에 서 있는가(v0.3.31 M4). nil = 모른다(창을 못 잡았다·질의 실패·테스트).
    ///
    /// **기본값이 nil 을 돌려준다** — 프로덕션 조립(CheckApp)만 실제 질의(`WindowTopAnchor.menuPopoverOnScreen`)를 꽂는다.
    /// 기본값이 실제 질의면 창 앵커 테스트가 남긴 `current` 가 병렬로 도는 메시지 스위트의 판정에 새어 든다.
    @ObservationIgnored var menuPopoverOnScreenProbe: @MainActor () -> Bool? = { nil }

    /// 상점 RPC(`shop_state`·`buy_character`)에 싣는 능력 번호의 **재료**: 이 빌드가 그림을 들고 있는 캐릭터 id.
    /// 기본값은 번들을 한 번 훑은 사실(`CheckMascotAssets.drawableCharacterIDs()` — 초상 둘 + 아틀라스 실재).
    ///
    /// ★ **숫자를 적는 자리가 아니다.** 1 을 박으면 그림을 굽기 전 빌드가 서버에 "robot 그릴 수 있다"고 말하고,
    ///   서버는 카드를 내려 보낸다(맥은 회색 SF 기호 + 이름, 폰은 아잉 그림 — mapC §7 ②③ 실측). B16 이 그 자리다.
    ///
    /// **왜 `var` 인가**(테스트 이음새): 번들은 지금 한 값만 가진다(robot 없음). 그 상태로는 "1 을 보낸다" 분기가
    /// 한 줄도 돌지 않아 **배선을 통째로 지워도 스위트가 초록이다**(실측 — V0343+V0317+MeShopProtocol 37건 전부).
    /// 번들을 기준선으로 삼은 단언이 `[[comparison-baseline-must-differ]]` 그대로 퇴화한 자리라, 가짜 명단을 꽂아
    /// **스토어의 진짜 호출 경로를 양쪽 분기로** 돌린다. 프로덕션에서 이 값을 쓰는 곳은 없다.
    @ObservationIgnored var drawableCharacterIDs: [String] = WorkTimerStore.bundledDrawableCharacterIDs

    // ── 차단 · 신고 (v0.3.34 — 맥, 2026-09-20) ──
    //
    // 로직은 `WorkTimerStoreBlocks.swift`, 문구·규칙은 코어 `BlockReportRules`(폰과 한 벌)에 있다(저장 프로퍼티만 언어 제약으로 여기 산다).
    // **전부 계정에 묶인다** — clearPersistedSession 이 지운다(남기면 다음 사람 화면에서 앞 사람이 차단한 이가 안 보이거나,
    // 앞 사람이 쓰던 신고 글이 새 계정 이름으로 나간다).

    /// 지금 떠 있는 신고·차단 시트(nil = 없음). 시트는 **연 자리**(`BlockReportSurface`)에만 선다 — 팝오버 대화 · 오목 창.
    var blockReportSheet: BlockReportSheet?
    /// 신고 시트의 사유(필수 — 고르기 전에는 nil). 시트를 열 때마다 비운다.
    var reportReason: ContentReportReason?
    /// 신고 시트의 자유 입력(선택 · 200자). **스토어에 두는 이유**는 제보 초안과 같다 — 보내기 성공에 비우는 일이 스토어의 책임이고,
    /// 조합 확정 문(`CheckEditorSend.commitThenSend`)을 지난 뒤 이 값을 읽는 것을 헤드리스로 잰다.
    var reportDetailDraft: String = ""
    /// "신고하면서 차단하기"(기본 켬 — 신고할 정도면 대개 보고 싶지 않다, 폰과 같은 결정).
    var reportAlsoBlock = true
    /// 신고 왕복이 떠 있는가. 도는 동안 시트를 못 닫고 [신고 보내기]가 잠긴다(연타가 24시간 10건 상한을 축낸다).
    var isSendingReport = false
    /// 신고 시트 안의 이유 한 줄(사유 없음 · 200자 초과 · 실패). 실패해도 시트는 쓴 글을 쥔 채 열려 있다.
    var reportNotice: String?
    /// 차단해서 **화면에서 걷어낸** 상대. 서버도 다음 조회부터 그 사람을 빼지만 화면은 응답을 기다리지 않는다(낙관적).
    /// 실패하면 여기서 빼며 사람이 그대로 돌아온다. 오목 스토어의 같은 칸에 **그대로 비춘다**(로비·받은 신청·배너·메뉴바 점).
    var blockHiddenPeerIDs: Set<String> = [] {
        didSet {
            if gomoku.hiddenPeerIDs != blockHiddenPeerIDs { gomoku.hiddenPeerIDs = blockHiddenPeerIDs }
            // 차단은 메시지·찌르기·오목·체스를 **함께** 막는 관계다. 한쪽만 비추면 차단한 사람이
            // 체스 로비·받은 신청에 그대로 남아 "차단했는데 신청이 온다" 가 된다.
            if chess.hiddenPeerIDs != blockHiddenPeerIDs { chess.hiddenPeerIDs = blockHiddenPeerIDs }
            // 테트리스도 같은 관계다(v0.3.60) — 차단한 사람이 로비·받은 신청·배너에 남지 않게.
            if tetris.hiddenPeerIDs != blockHiddenPeerIDs { tetris.hiddenPeerIDs = blockHiddenPeerIDs }
            // 아잉 큐브도 같은 관계다(v0.3.69) — 차단한 사람이 로비·공개 방·받은 초대·배너에 남지 않게. 스토어는 UUID 로 받는다
            // (같음 가드는 스토어 안에 있다).
            rummy.setHiddenPeers(Set(blockHiddenPeerIDs.compactMap { UUID(uuidString: $0) }))
            // 아잉 뒤집기도 같은 관계다 — 차단한 사람이 로비·받은 신청·배너·말풍선에 남지 않게.
            if reversi.hiddenPeerIDs != blockHiddenPeerIDs { reversi.hiddenPeerIDs = blockHiddenPeerIDs }
            // 아잉 마작도 같은 관계다 — 차단한 사람이 로비·공개 방·받은 초대·배너에 남지 않게(큐브 꼴, 같음 가드는 스토어 안).
            mahjong.setHiddenPeers(Set(blockHiddenPeerIDs.compactMap { UUID(uuidString: $0) }))
            // 1:1 길건너도 같은 관계다 — 차단한 사람이 로비·받은 신청·배너·말풍선에 남지 않게(리버시 꼴).
            if crossyDuel.hiddenPeerIDs != blockHiddenPeerIDs { crossyDuel.hiddenPeerIDs = blockHiddenPeerIDs }
            // 1:1 알까기도 같은 관계다 — 차단한 사람이 로비·받은 신청·배너·말풍선·메뉴바 점에 남지 않게(길건너 꼴).
            if alkkagi.hiddenPeerIDs != blockHiddenPeerIDs { alkkagi.hiddenPeerIDs = blockHiddenPeerIDs }
            // 아잉 윷놀이도 같은 관계다 — 차단한 사람이 받은 초대 · 공개 방 · 부를 사람 · 배너 · 말풍선 · 메뉴바 점에 남지 않게(알까기 꼴).
            let yutHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })
            if yut.hiddenPeerIDs != yutHidden { yut.hiddenPeerIDs = yutHidden }
            // 아잉 줄다리기도 같은 관계다 — 차단한 사람이 받은 신청 · 신청할 사람 · 배너 · 말풍선 · 메뉴바 점에 남지 않게(알까기 꼴).
            let tugHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })
            if tug.hiddenPeerIDs != tugHidden { tug.hiddenPeerIDs = tugHidden }
            // 언덕 드라이브 1:1 도 같은 관계다 — 차단한 사람이 받은 신청 · 신청할 사람 · 배너 · 말풍선 · 메뉴바 점에 남지 않게(줄다리기 꼴).
            let hillHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })
            if hillDuel.hiddenPeerIDs != hillHidden { hillDuel.hiddenPeerIDs = hillHidden }
            // 박치기 축구 1:1 도 같은 관계다(소문자 id 로 견준다 — 언덕 꼴).
            let bumpHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })
            if bumpSoccerDuel.hiddenPeerIDs != bumpHidden { bumpSoccerDuel.hiddenPeerIDs = bumpHidden }
            if tankDuel.hiddenPeerIDs != bumpHidden { tankDuel.hiddenPeerIDs = bumpHidden }
        }
    }
    /// 차단 왕복이 떠 있는 상대(한 번에 하나 — 확인 시트를 지난 동작이다).
    var blockingPeerID: String?
    /// 결과 한 줄(차단 되돌림 실패 · 신고 접수). **연 자리에만** 선다 — 팝오버(콕 찌르기 목록 · 대화) 또는 오목 채팅.
    var blockReportNotice: BlockReportNotice?
    /// 내가 차단한 사람들(`list_blocks`) — 설정 → 차단한 사람.
    var blockedPeople: [BlockedUser] = []
    var blocksLoaded = false
    var blocksLoading = false
    var blocksFailed = false
    /// 서버가 아직 차단 RPC 를 모른다(PGRST202). 목록이 "고장"이 아니라 "아직"이라고 말한다.
    var blocksServerNotReady = false
    /// 차단 해제 왕복이 떠 있는 사람들(목록의 여러 줄을 나란히 풀 수 있다).
    var unblockingUserIDs: Set<String> = []
    /// 차단 목록 위 한 줄(해제 실패).
    var blockedListNotice: String?
    /// 설정 창 왼쪽 목차에서 고른 칸(맥 0.4.5 · 대표 #d_RGxBcjgxt1Qg "왼쪽 목차 창으로"). 창을 열 때마다 `.profile` 로 돌아간다.
    /// 차단한 사람 목록은 이제 '차단 · 계정' 칸 안에 바로 선다 — 예전의 쪽 전환 깃발(showsBlockedPeopleInSettings)은 없앴다.
    /// **팝오버 패널 깃발(`is…Visible`)이 아니다** — 설정 창 안의 칸이라 팝오버 자리를 한 톨도 안 먹는다.
    var settingsPane: SettingsPane = .profile

    // ── 원격 기계 연결(aing-scan, 2026-11) ── 로직은 `WorkTimerStoreScanner.swift`. 계정에 묶인다 — clearPersistedSession 이 비운다.

    /// 설정 창이 [원격 기계 연결] 쪽을 보고 있는가(차단 목록과 같은 쪽 전환 — 설정 본문 높이 계약을 먹지 않는다).
    var showsRemoteScannerInSettings = false
    var remoteScannerDevices: [ScannerDevice] = []
    var remoteScannerLoaded = false
    var remoteScannerLoading = false
    var remoteScannerFailed = false
    /// 서버에 스캐너 함수가 아직 없다(앱이 db push 보다 먼저 나간 경우) — 화면이 "준비 중"이라고 말한다.
    var remoteScannerServerNotReady = false
    /// 방금 만든 연결 코드(화면에만 · 저장하지 않는다). 만료 시각이 지나면 화면이 지운다.
    var remoteScannerLinkCode: ScannerLinkCode?
    var remoteScannerMakingCode = false
    /// 목록 위 한 줄(코드 만들기·끊기 실패 등).
    var remoteScannerNotice: String?
    var revokingScannerDeviceIDs: Set<String> = []

    // ── 기본 아바타 = 착용 캐릭터 (2026-09-20 — 맥) ──
    //
    // 로직은 `WorkTimerStoreAvatars.swift`, 판정 규칙은 코어 `AppUserCharacterDirectory`(폰과 한 벌)에 있다(저장 프로퍼티만 언어 제약으로
    // 여기 산다). **계정에 묶인다** — clearPersistedSession 이 비운다(앞 계정의 표가 다음 계정 화면에 남으면 안 된다).

    /// 캐릭터 한 표(`app_user_characters()`) + 내 칸(이 맥의 착용 선택). 창 루트가 환경값으로 흘린다(`appUserAvatarCharacters(from:)`).
    /// 바뀔 때만 새 값을 쓴다(같은 표로 갈아 끼우면 아바타를 다시 그리지 않는다).
    var appUserCharacters = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)
    /// 마지막 조회를 **떠난** 시각(성공·실패 무관 — 60초 스로틀 기준). nil = 이 세션에서 아직 안 물었다.
    @ObservationIgnored var appUserCharactersLastAttemptAt: Date?
    /// 떠 있는 조회의 순번(nil = 안 떠 있다). 떠날 때마다 · 비울 때마다 `appUserCharactersSerial` 이 오른다.
    @ObservationIgnored var appUserCharactersInflightSerial: Int?
    @ObservationIgnored var appUserCharactersSerial = 0
    /// 마지막으로 띄운 조회(테스트가 완료를 기다리는 손잡이).
    @ObservationIgnored var appUserCharactersTask: Task<Void, Never>?

    // ── 내 앱 버전 보고(profiles.app_build / app_version) ──
    /// 이 프로세스가 읽어 올 버전. 기본은 번들이고 테스트가 갈아 끼운다 — Bundle.main 은 프로세스가 정하는
    /// 값이라 주입하지 않으면 "심어지지 않은 빌드"와 "심어진 빌드"를 같은 러너에서 둘 다 실증할 수 없다.
    @ObservationIgnored var appVersionProvider: () -> AppVersionReport? = {
        AppVersionReport.fromInfoDictionary(Bundle.main.infoDictionary)
    }
    /// 이번 실행에서 **이미 보고한** (계정 + 버전) 도장. 같으면 다시 보내지 않는다(lastUploadedUsage 와 같은 변경 게이트).
    ///
    /// **UserDefaults 에 영속하지 않는 이유**는 ultraPokeSpentDay 가 적어 둔 그대로다: 영속이 사 주는 건
    /// '실행당 헛요청 1회 절약'뿐인데(26명·무료 플랜에선 무의미), 대신 계정 전환·기기 간 불일치라는 버그 종을
    /// 통째로 들여온다. 게다가 여기선 방향이 더 나쁘다 — 서버 값이 어떤 이유로든 비면(복구·수동 조치)
    /// 영속 도장을 든 클라는 **영영 다시 안 보내고**, 그 사람은 아무에게도 메시지를 못 받는 상태로 굳는다.
    /// 실행마다 한 번 다시 말하는 쪽이 자가치유한다.
    ///
    /// 계정 ID 를 도장에 섞는 이유: 로그아웃 없이 세션만 갈리는 경로가 있어도 도장이 달라져 새 계정으로 다시 보고한다.
    @ObservationIgnored var reportedAppVersionStamp: String?

    // ── 별명(표시명) 변경 ──
    /// 팀 목록 내 행의 별명 인라인 편집이 열려 있는지. 뷰 로컬 @State 가 아닌 이유: 30초 폴링이 teamMembers 를
    /// 통째로 갈아 끼우면(WorkTimerStoreSync.refreshTeamStatus) ForEach 가 행을 재구성해 편집 상태가 날아간다.
    var isEditingDisplayName = false
    /// 편집 중 입력값. 스토어가 들고 있어야 렌더 스냅샷이 편집 상태를 주입할 수 있고, 폴링 재구성에도 살아남는다.
    var displayNameDraft = ""
    /// 편집 행 안 1줄 안내(중복/쿨타임/길이). 열기·성공·취소 시 nil.
    var displayNameNotice: String?
    /// displayNameNotice 가 실패 사유인지(true=danger). 쿨타임/도움말은 false —
    /// 뷰가 notice != nil 로 추측하면 "일주일에 한 번" 안내가 빨갛게 뜬다.
    var isDisplayNameNoticeError = false
    /// 서버 profiles.display_name_changed_at 미러. **nil = 한 번도 안 바꿨다 = 지금 바로 가능**
    /// (가입 시 자동 생성된 이름은 '변경'이 아니다).
    var displayNameChangedAt: Date?
    /// 서버가 알려 준 '다시 바꿀 수 있는 시각'. changedAt 로 역산했다가 다시 더하는 왕복을 하지 않는다 —
    /// 그 왕복은 경계에서 화면의 월·일을 하루 밀어 버릴 여지만 키운다.
    var displayNameAvailableAt: Date?
    /// 지금은 바꿀 수 없는가(표시용). **뷰는 이 값만 읽는다** — canChangeDisplayName(now:)를 뷰가 직접 부르면
    /// 그 인자로 줄 값이 매초 갱신되는 displayNow 뿐이라, 팀 카드 본체가 초당 1회 무효화되고 sortedMembers
    /// 정렬이 초당 1회 다시 돈다(CheckMenuView 의 TeamPanel 이 금지한 바로 그 회귀).
    var isDisplayNameLocked = false
    /// 저장 왕복 중인지. isUpdatingTeamGoal 과 달리 **관찰 대상**이다 — 저장 버튼을 누른 동안 비활성으로
    /// 잠가야 연타로 두 번째 요청이 나가지 않는다.
    var isUpdatingDisplayName = false
    /// 프로필 사진 삭제 왕복 중인지. **관찰 대상이다** — 되돌리기 버튼을 누른 동안 잠가야 연타로 두 요청이 나가고
    /// 늦게 온 쪽이 방금 세운 성공 문구를 실패로 덮는 일이 없다(별명 저장과 같은 규약).
    var isRemovingAvatar = false
    /// 사진 되돌리기 **2단 확인이 열려 있는지**. 뷰의 `@State` 가 아니라 여기 있는 이유는 설정 창이 닫혀도
    /// 살아 있기 때문이다 — 이 창은 닫을 때 파괴되지 않아(`orderOut`) 뷰 로컬 상태였다면 다음에 열 때
    /// 빨간 [되돌리기]가 이미 무장된 채로 사용자를 맞는다(v0.3.36 검토 지적 ④). 창 컨트롤러가 열 때·닫을 때
    /// `resetAvatarRemovalRow()` 로 접는다([차단한 사람] 쪽을 되돌리는 `closeBlockedPeopleSettings` 와 같은 규약).
    var isConfirmingAvatarRemoval = false
    /// 사진 되돌리기 결과 **한 줄**(설정 행 안에 뜬다). `syncMessage` 만 세우면 팝오버에만 보여서 설정 창에서
    /// 누른 사람은 성공도 실패도 못 본다(v0.3.36 검토 지적 ②) — 별명 행의 `displayNameNotice` 와 같은 규약이다.
    var avatarRemovalNotice: String?
    /// 위 한 줄의 색. 별명 쪽은 Bool(`isDisplayNameNoticeError`) 이지만 여기는 **세 갈래**다 —
    /// 성공 · 표는 비웠는데 파일이 남음(경고) · 실패. Bool 로 접으면 "파일이 남았다"가 성공이나 실패 중
    /// 하나로 뭉개지는데, 그 갈래를 만들려고 코어에 `AvatarRemovalOutcome` 을 둔 것이다.
    var avatarRemovalNoticeTone: AvatarRemovalNoticeTone = .success

    // ── 비밀번호 재설정(메일 OTP) ──
    // 왜 앱 안에서 끝내는가: 재설정 메일의 링크는 `check://auth` 로 가는데 그 스킴을 등록한 앱이 없어
    // 실사용자에게는 빈 화면만 떴다(운영자가 Admin API 로 직접 풀어 주는 것이 유일한 복구였다).
    // 6자리 코드를 메일로 받아 앱에서 입력하면 브라우저·딥링크가 통째로 경로에서 빠진다.
    /// 재설정 진행 단계. UI 는 이 값 하나로 화면을 고른다(idle = 재설정 화면을 아예 띄우지 않음).
    var passwordResetPhase: PasswordResetPhase = .idle
    /// 사용자에게 보일 한국어 안내/오류 한 줄. 단계 전이·사전 검증 실패·서버 응답 지점에서만 대입한다.
    var passwordResetMessage: String?
    /// 코드를 보낸 주소(코드 입력 화면의 "어디로 보냈는지" 표시). **정규화된 값**이다 —
    /// 발송과 검증이 같은 문자열을 써야 GoTrue 가 같은 사용자로 본다(대소문자/앞뒤 공백이 갈리면 검증이 튕긴다).
    var passwordResetEmail = ""
    /// 재발송까지 남은 초. >0 이면 UI 가 [다시 받기]를 잠그고 이 숫자를 보여 준다. 0 이 곧 "지금 다시 받을 수 있다".
    var passwordResetResendSeconds = 0

    /// 지금 날아가 있는 재설정 왕복(발송 또는 검증·설정)의 Task. cancelPasswordReset 이 이걸 취소해
    /// **URLSession 요청 자체**를 끊는다(세대 토큰만으로는 요청이 끝까지 살아 서버에 헛부하를 남긴다).
    /// 관찰 대상 아님(뷰가 읽지 않는다 — 진행 표시는 phase 가 한다).
    @ObservationIgnored var passwordResetTask: Task<Void, Never>?
    /// 재발송 카운트다운 Task. 새 쿨다운을 걸 때/취소·성공으로 흐름이 끝날 때 교체·취소한다. 관찰 대상 아님.
    @ObservationIgnored var passwordResetCooldownTask: Task<Void, Never>?
    /// 재설정 흐름의 세대 토큰. 취소/새 시작마다 +1 한다. 모든 await 뒤에서 이 값을 다시 확인하므로
    /// **늦게 도착한 응답이 이미 닫힌 흐름의 상태를 되살리지 못한다** — 이 코드베이스가 sessionGeneration/
    /// previewGeneration 으로 반복해 쓰는 방어와 같은 규약이다(취소된 흐름이 사용자를 로그인시키는 사고 차단).
    /// 관찰 대상 아님.
    @ObservationIgnored var passwordResetGeneration = 0
    /// 코드 검증에 성공해 손에 쥔 recovery 세션. `enterNewPassword` 단계의 **실체**이자, 비밀번호가 거절돼도
    /// (6자 미만·이전과 동일) 버리지 않고 붙잡아 두는 값이다 — OTP 는 **1회용**이라 여기서 버리면 사용자는
    /// 멀쩡한 코드를 다시 받아야 하고 재발송 쿨다운에 갇힌다. 재시도는 이 세션으로 곧장 설정만 다시 친다.
    ///
    /// **절대 영속하지 않는다**(persistSession 을 태우지 않는다). 재설정은 로그인이 아니라 비밀번호 교체이고,
    /// 디스크에 남기면 다음 실행이 그 토큰으로 되살아나 "로그인한 적 없는데 로그인돼 있다"가 된다.
    /// 흐름이 끝나면(성공/취소) 반드시 비운다. 관찰 대상 아님.
    @ObservationIgnored var passwordResetVerifiedSession: SupabaseSession?
    /// 이번 재설정 흐름에서 코드를 **몇 번 보냈는가**. 쿨다운 길이가 발송 차수에 따라 다르기 때문에 필요하다:
    /// 첫 발송 뒤는 5초(맨 처음 메일이 실제로 안 갈 수 있어 바로 다시 눌러 볼 수 있어야 한다),
    /// 그 뒤 재전송부터는 60초. 취소/재시작(clearPasswordResetState)에서 0 으로 되돌린다. 관찰 대상 아님.
    @ObservationIgnored var passwordResetSendCount = 0
    /// 카운트다운 대기(주입 가능). 프로덕션은 실제 1초 수면이고, 테스트만 갈아 끼워 60초를 실제로 자지 않게 한다
    /// (CheckUpdateCheck.watchdogSleep 과 같은 주입 규약). 시각 판정은 주입 clock 이 하므로 이 둘을 함께
    /// 바꾸면 카운트다운 전체가 결정적으로 돈다. 관찰 대상 아님.
    @ObservationIgnored var passwordResetSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }

    // ── 가입 이메일 인증(코드) ──
    // 재설정과 같은 짝(단계·문구·주소·남은 초 + 비관찰 Task/세대/차수)이다. 재설정 상태와 **합치지 않는** 이유:
    // 같은 값을 두 흐름이 쓰면 "재설정 중 가입"처럼 불가능한 조합이 생기고, 한쪽의 청소가 다른 쪽 왕복을 끊는다.
    // 카운트다운 시계·수면은 재설정 것(clock · passwordResetSleep)을 그대로 쓴다 — 주입 지점을 둘로 늘리지 않는다.
    /// 가입 확인 진행 단계. idle 이 아니면 로그인 카드 대신 코드 화면이 뜬다(재설정 화면이 우선 — 둘이 동시에 idle 을 떠날 길은 없다).
    var signUpConfirmPhase: SignUpConfirmPhase = .idle
    /// 사용자에게 보일 안내/오류 한 줄(재설정 상수 + 가입 전용 상수 — WorkTimerStoreSignUpOTP.swift).
    var signUpConfirmMessage: String?
    /// 코드를 보낸 주소(**정규화된 값** — 가입 요청과 verify 가 같은 문자열이어야 GoTrue 가 같은 사용자로 본다).
    var signUpConfirmEmail = ""
    /// 재발송까지 남은 초. >0 이면 [다시 받기]가 잠기고 숫자가 보인다.
    var signUpConfirmResendSeconds = 0

    /// 떠 있는 가입 확인 왕복(검증/재전송) Task. 취소가 URLSession 요청 자체를 끊는다(재설정과 같은 규약). 관찰 대상 아님.
    @ObservationIgnored var signUpConfirmTask: Task<Void, Never>?
    /// 재발송 카운트다운 Task. 관찰 대상 아님.
    @ObservationIgnored var signUpConfirmCooldownTask: Task<Void, Never>?
    /// 가입 확인 흐름의 세대 토큰(취소/새 시작마다 +1 — 늦게 온 응답이 닫힌 흐름을 되살려 **사용자를 로그인시키지 못한다**). 관찰 대상 아님.
    @ObservationIgnored var signUpConfirmGeneration = 0
    /// 이번 흐름에서 코드를 몇 번 보냈는가(첫 발송 뒤 5초 · 그 뒤 60초 — 재설정과 같은 규칙). 관찰 대상 아님.
    @ObservationIgnored var signUpConfirmSendCount = 0
    /// 가입 요청에 실어 보낸 별명·센터. 코드가 통과해 세션이 생기면 즉시 세션이 온 경로와 **같은 마무리**(completeSignUp)에
    /// 넘긴다. 재시작 뒤 코드 입력 출구(beginSignUpConfirmation)로 들어온 사람은 모를 수 있어 Optional 이다. 관찰 대상 아님.
    @ObservationIgnored var signUpConfirmDisplayName: String?
    @ObservationIgnored var signUpConfirmCenter: String?

    // 잠자기 정책: willSleep 시각을 기록해 didWake 에서 잠든 시간을 판정한다.
    var sleepBeganAt: Date?

    // MARK: - 자리 비움 자동 마감 (v0.2.35 / docs/away-close.md)

    /// 이 맥이 관측한 **마지막 의미 있는 입력** 시각(키·클릭·스크롤 — 마우스 이동 제외, v0.2.17 계약).
    /// 새 타이머를 만들지 않는다: 근무 중 하트비트(30초)가 advanceMeaningfulInput 으로 전진시킨다.
    /// **단조 증가만** 허용하고, 화면 잠금·비콘솔이면 전진하지 않는다 — 잠그고 자러 간 사람은 잠근 시각부터
    /// 카운트되고, 잠금 화면에서 남이 비밀번호를 두드려도 내 근무가 연장되지 않는다. 관찰 대상 아님.
    @ObservationIgnored var lastMeaningfulInputAt: Date?
    /// 마지막 의미 있는 입력 후 경과 초(주입). 기본은 NudgeScheduler 의 그 함수 **그대로** — 신호원이 두 벌이
    /// 되는 순간 "무엇이 사용 중인가"의 정의가 갈린다(넛지는 마우스 이동을 빼는데 여기선 포함, 같은 사고 재발).
    @ObservationIgnored var meaningfulIdleSeconds: () -> TimeInterval = NudgeScheduler.meaningfulIdleSeconds
    /// 지금 이 세션이 사람 앞에 있는가(주입). 기본은 화면 잠금 아님 + 콘솔 세션.
    @ObservationIgnored var inputSessionUsable: () -> Bool = NudgeScheduler.consoleSessionUsable
    /// 서버가 소유하는 자리 비움 정책. **nil 이면 away 마감을 하지 않는다** — 임계를 모르는 채 리터럴로
    /// 마감하는 것이 이 기능에서 가장 나쁜 실패 모드다(구버전 서버·오프라인·RPC 실패 전부 여기로 떨어진다).
    @ObservationIgnored var awayPolicy: AwayPolicy?
    /// 서버가 본 내 열린 세션(lastInputAt/closeEligible). 판정은 이 값과 로컬 관측의 **max** 로 한다.
    @ObservationIgnored var awayOpenSession: AwayOpenSession?
    /// away_sync() 를 마지막으로 부른 시각(스로틀 판정). 관찰 대상 아님.
    @ObservationIgnored var lastAwaySyncAt: Date = .distantPast
    /// 이 서버가 자리 비움 스키마를 갖고 있는가(= away_sync() 가 실제로 응답했는가).
    /// **새 컬럼을 보내는 유일한 게이트다.** 브루 배포는 앱이 db push 보다 먼저 나가는 창을 만드는데,
    /// 그때 last_input_at 을 실으면 하트비트가 통째로 400 이 되고 10분 뒤 서버가 살아 있는 세션을 마감한다.
    /// away_sync 는 같은 마이그레이션 묶음에 있으므로 그 응답이 곧 "새 컬럼이 있다"는 증거다. 관찰 대상 아님.
    @ObservationIgnored var awayServerSupported = false

    // 12시간 확인: 카운터 기준점(근무 시작 또는 마지막 "네, 근무 중이에요" 확인 시점).
    var longSessionAnchor: Date?
    var isLongSessionPromptActive = false
    var promptShownAt: Date?
    // 자동 재개(30분 창)용: 마지막으로 자동 마감한 내 세션.
    var lastAutoClosedSessionID: String?
    var lastAutoClosedStartedAt: Date?
    /// 자동 마감이 **발화한** 시각. 진단·문구용이고 **재개 판정에는 쓰지 않는다** — 되살아나는 양을 묶는
    /// 것이 목적이므로 앵커는 반드시 `lastAutoClosedEndedAt` 이어야 한다(그 상수 주석 참고).
    var lastAutoClosedAt: Date?
    /// 자동 마감된 세션의 `ended_at`. **자동 재개 30분 창의 유일한 앵커다.**
    /// 없으면 재개하지 않는다 — 되살아날 양을 모른 채 되살리는 것이 이어붙이기가 낸 바로 그 결함이다.
    var lastAutoClosedEndedAt: Date?
    /// 그 마감의 사유(서버 어휘 그대로). `long_session` 은 재개하지 않는다 — 재개가 12시간 상한을
    /// 무력화하기 때문이다. **nil(모름)도 재개하지 않는다** — 이 스토어의 다른 자동 판정과 같은 방향의
    /// 안전한 실패다(모를 때는 사용자의 시간을 늘리는 쪽으로 움직이지 않는다).
    @ObservationIgnored var lastAutoClosedReason: AutoCloseReason?
    /// 근무가 저절로 끝난 까닭(맥 셋째 판 — 큰 시간 말풍선 '잠자기로 14:02에 자동 종료됐어요'). 위 재개 대상과 **따로** 둔다:
    /// 재개 대상은 5분 이어 가기 · 30분 창 판정이 지우지만, 이 글은 다음 근무 시작(`start` · `stop`)까지 남는다(`UX3HomeRules.swift`).
    var lastWorkEndNote: WorkEndNote?
    /// 자동 마감이 accumulatedSeconds 에 더한 그 세션의 '오늘 몫'(초). 되돌리기가 이 값을 도로 빼서
    /// 재개된 세션 구간이 누적과 진행분에 이중 계상되는 것을 막는다.
    var lastAutoClosedSeconds: Int = 0
    /// 마감 **직전에** 이 맥이 그 세션에 대해 들고 있던 소유 주장의 강도. 되돌리기가 그대로 물려받는다.
    /// 기본이 .weak 인 이유는 규칙 전체와 같다 — 모르면 약하다. 관찰 대상 아님(뷰가 읽지 않는다).
    @ObservationIgnored var lastAutoClosedClaimStrength: SessionClaimStrength = .weak
    /// 그 마감 때 로그인해 있던 계정 · 고른 팀(0.4.9 — [근무 시작]의 30분 이어 가기가 같은 계정 · legacy 면 같은 팀인지 본다).
    /// 재개 대상을 세우는 두 곳(autoStop · 서버 마감 수용)이 `stampAutoCloseResumeScope()` 로 함께 적는다. 이 맥의 7분 방치 정리는
    /// 비운다(재실행 뒤에만 닿는 길 — WorkTimerStoreAutoCloseResume 머리말 (2)).
    /// 모르면(nil) [근무 시작]은 이어 가지 않는다(WorkTimerStoreAutoCloseResume). 넛지 30분 재개는 이 두 칸을 보지 않는다(그대로).
    @ObservationIgnored var lastAutoClosedOwnerUserID: String?
    @ObservationIgnored var lastAutoClosedTeamID: String?
    /// 이어 가기(`resumeQuickly` — 5분 · 30분 둘 다)가 누적에서 **도로 뺀** 그 세션의 오늘 몫. 서버가 되열지 못해 로컬이 그 세션을
    /// 내려놓을 때(`abandonFailedQuickResume`) 다시 더한다 — 안 더하면 다음 폴링 전까지 '오늘'이 그 몫만큼 모자라다(리뷰 12-18 지적 5).
    /// 메모리에만 산다(재실행 뒤엔 폴링의 서버 today 가 맞춘다). 되열기가 성공하거나 내려놓으면 지운다.
    @ObservationIgnored var quickResumeWithdrawnShare: (sessionID: String, seconds: Int, dayStart: Date)?
    // 클라 스캐빈저(방치 세션 서버 자동 마감 폴백) 마지막 발사 시각. 5분 스로틀 판정에 쓴다(관찰 대상 아님).
    @ObservationIgnored var lastScavengeAt: Date = .distantPast
    /// 팀 메타(목표/이름/역할/참여코드) 마지막 재조회 시각. 팝오버 열 때 60초 스로틀 판정에 쓴다(관찰 대상 아님).
    @ObservationIgnored var lastTeamMetaRefreshAt: Date = .distantPast
    /// work_tick_v2(그룹 개편 — 사람 키 30초 통합) 가용성. 옛 work_tick 게이트(`service.workTickGate`)와 **따로** 센다 — 켜는 날 옛 함수가
    /// 실행권을 잃어 그쪽 게이트가 꺼져도 새 함수는 살아 있고, 새 함수가 없는 서버(G02 전)에서 꺼져도 옛 길은 그대로 돈다.
    @ObservationIgnored let workTickV2Gate = WorkTickGate()
    /// 개인(work_tick_v2 의 board 에 내 줄이 없음)의 오늘 · 이번 주 서버 값 — `my_work_state`(계약 §13-6 L). v2 `me` 에는 그 두 칸이
    /// 없어 내 줄의 오늘 · 이번 주를 이것으로 채운다(`personalOwnTotals`). 관찰 대상 아님 — 결과는 `teamMembers` 로 나간다.
    @ObservationIgnored var personalWorkStateCache: PersonalWorkStateCache?
    /// 팀 목표 변경 중복 호출 방지 플래그(관찰 대상 아님). 저장 버튼 연타/재진입을 막는다.
    @ObservationIgnored var isUpdatingTeamGoal = false


    /// 오늘 누적(초) — **팝오버 시계 기준**(뷰 전용 접근자). 닫힌 팝오버에서는 그 시계가 얼어 있으므로 정책·라벨·복원
    /// 경로는 이 값을 읽지 말고 `todayDuration(at: clock())` 을 써라(M1 — 시계 3종 분리).
    var todayDuration: Int { todayDuration(at: displayNow) }

    /// 오버레이 타이머 라벨용 오늘 누적(초) — 오버레이 시계 기준. 패널이 보일 때만 매초 바뀐다.
    var overlayTodayDuration: Int { todayDuration(at: overlayNow) }

    /// 주어진 시각 기준 오늘 누적(초). **근무 기록의 유일한 산식**이고 어떤 티커·표시 시계에도 매달리지 않는다 —
    /// 메뉴바 라벨(refreshMenuBarTitle)·마일스톤(evaluateTimeMilestones)·복원/흡수 경로가 `clock()` 을 넣어 부른다.
    func todayDuration(at now: Date) -> Int {
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: now)
        // 누적 기여는 그 값이 '오늘' 것일 때만 센다: 스탬프(accumulatedDayStart)가 오늘 자정 이후면 유효,
        // 아니면 0. 자정을 넘겨 어제 누적이 오늘 표시를 부풀리거나 새 날 마일스톤을 오발화시키지 않게 한다.
        let accumulatedContribution = accumulatedDayStart >= dayStart ? accumulatedSeconds : 0
        guard let startedAt else { return accumulatedContribution }
        // 진행 세션 기여를 KST 자정으로 클리핑한다: 자정을 넘긴 세션이 오늘 표시를 부풀리거나 자정 직후
        // 마일스톤이 오발화하지 않게 하고, 시계 되돌림으로 음수가 되면 0으로 클램프한다.
        let effectiveStart = max(startedAt, dayStart)
        return accumulatedContribution + max(0, Int(now.timeIntervalSince(effectiveStart)))
    }

    /// 상태 전이 지점(근무 시작·종료·복원·흡수·되돌리기)에서 표시 시계 둘을 그 시각으로 맞춘다. 전이는 어차피
    /// snapshot 재대입으로 두 표면을 다시 그리므로 여기서의 대입은 "닫힌 팝오버를 매초 건드리지 않는다"(M1)와
    /// 무관하다 — 그 규약은 **티커**의 것이다. 전이 직후 첫 그림이 낡은 시계로 그려지지 않게 하는 것이 목적이다.
    func stampDisplayClocks(_ now: Date) {
        displayNow = now
        overlayNow = now
    }

    /// 내 이번 주 누적(초). 팀 목록에서 내 행의 라이브 주간값을 쓰고, 아직 못 받았으면 오늘 누적으로 대체한다.
    /// 헤더 보조 문구와 내 팀 카드의 "내 주간 목표 진행률" 게이지가 같은 값을 쓰도록 한곳에서 계산한다.
    var myLiveWeeklySeconds: Int {
        guard let userID = session?.userID,
              let mine = teamMembers.first(where: { $0.id == userID })
        else {
            // 그룹 개편(GR-02): 개인(그룹 없음)은 명단이 없다 — group 모드면 내 근무 응답(my_work_state)으로 센다.
            return personalLiveWeeklySeconds(now: displayNow) ?? todayDuration
        }
        return mine.liveWeeklyDurationSeconds(now: displayNow)
    }

    var canSync: Bool {
        hasAnonKey
    }

    /// 가입 버튼을 누를 수 있는가. 키(canSync)에 더해 **소속 센터를 골랐는가**를 본다(v0.3.13).
    /// 로그인 버튼은 이 판정을 쓰지 않는다 — 센터는 계정을 만들 때 정해지는 값이고, 이미 있는 계정으로
    /// 들어오는 길을 막을 이유가 없다(기존 40명은 서버 백필로 이미 서울이다).
    var canSubmitSignUp: Bool {
        canSync && signupCenter != nil
    }

    var isSignedIn: Bool {
        session != nil
    }

    /// 로그인은 되어 있으나 소속 팀이 없는 상태. 무소속 계정에 팀 코드 입력 패널을 띄우는 판정에 쓴다.
    /// 그룹 개편(GR-02): group 모드의 개인(그룹 없음)은 막지 않는다 — `allowsPersonalUse` 가 참이면 거짓이다(개인 = `isPersonal`).
    /// 이 한 정의가 화면 분기(CheckMenuView.content)와 스토어 게이트(단축키 · 넛지 자동 시작)를 함께 연다(짝).
    var isTeamless: Bool {
        isSignedIn && currentTeamID == nil && !allowsPersonalUse
    }

    /// 내가 현재 팀의 owner 인지. owner 여야 팀 카드에서 참여코드 보기/복사를 노출한다.
    var isTeamOwner: Bool {
        teamRole == "owner"
    }

    init(
        service: SupabaseWorkService = SupabaseWorkService(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard,
        // ★ 기본값이 **nil** 이다(KeychainTokenVault() 가 아니라). 기본 인자는 호출 지점에서 평가되므로
        //   금고를 여기서 만들면 주입을 잊은 테스트가 서명 안 된 러너로 실제 로그인 키체인을 오염시킨다.
        //   nil 은 아래에서 defaultTokenVault 로 풀리고, 그 분기가 테스트 프로세스를 걸러 낸다.
        tokenVault: TokenVault? = nil,
        workspaceNotifications: NotificationCenter? = NSWorkspace.shared.notificationCenter,
        tokenUsage: TokenUsageStore = .shared,
        // ★ 기본값이 **nil** 이다(라이브 프로브가 아니라). nil 은 아래에서 무해 인스턴스로 풀린다 — 주입을 잊은 테스트가
        //   실제 `codex` 프로세스를 띄우지 않는다. 프로덕션 조립은 CheckApp 한 곳뿐이고 소스 계약 테스트가 되묻는다.
        codexAccount: CodexAccountUsageStore? = nil,
        // ★ 기본값이 **nil** 이다(라이브 리더가 아니라). nil 은 아래에서 무해 인스턴스로 풀린다 — 주입을 잊은
        //   테스트가 실제 키체인(`security`)·`agy`·제공자 네트워크를 건드리지 않는다. 프로덕션 조립은
        //   CheckApp 한 곳뿐이고 소스 계약 테스트가 되묻는다.
        aiLimits: AILimitStore? = nil,
        // ★ 기본값이 **nil** 이다(라이브 전송자가 아니라). 이 저장소는 기본값이 라이브라서 스텁 주입을
        //   잊은 테스트가 실네트워크로 새어 나간 188초짜리 플레이키를 겪었다 — 그 종을 구조적으로 봉한다.
        //   여기서는 주입을 잊으면 소켓이 **아예 안 열린다**(fail-closed). 프로덕션 조립은 CheckApp 한 곳뿐이고,
        //   그 사실은 소스 계약 테스트가 되묻는다(`LiveRealtimeTransport(` 가 프로덕션에 정확히 1회).
        realtimeTransport: RealtimeTransport? = nil
    ) {
        self.realtime = RealtimeRuntime(transport: realtimeTransport)
        // 오목 스토어는 먼저 host 없이 만들고, 이 초기화가 끝나는 자리에서 자신을 넘긴다(attach) —
        // 저장 프로퍼티를 다 채우기 전에는 self 를 넘길 수 없다.
        self.gomoku = GomokuStore()
        // 체스도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.chess = ChessStore()
        // 테트리스도 같다(v0.3.60) — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.tetris = TetrisDuelStore()
        // 아잉 큐브도 같다(v0.3.69) — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.rummy = RummyStore()
        // 아잉 뒤집기도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.reversi = ReversiStore()
        // 아잉 마작도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.mahjong = MahjongStore()
        // 1:1 길건너도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.crossyDuel = CrossyDuelStore()
        self.alkkagi = AlkkagiOnlineStore()
        // 아잉 윷놀이도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.yut = YutStore()
        // 아잉 줄다리기도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.tug = TugStore()
        // 언덕 드라이브 1:1 도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.hillDuel = HillDuelStore()
        self.bumpSoccerDuel = BumpSoccerDuelStore()
        self.tankDuel = TankDuelStore()
        // 확성기도 같다 — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.megaphone = MegaphoneStore()
        // 확성기 배너도 같다(2026-10-30). 본 것 기록은 이 앱의 defaults 에 둔다(시험은 격리 스위트).
        self.megaphoneBanner = MegaphoneBannerStore(defaults: defaults)
        // 지난 확성기도 같다(2026-11-11) — host 없이 만들고 초기화 끝에서 자신을 넘긴다(attach).
        self.megaphoneFeed = MegaphoneFeedStore()
        self.rubyLedger = RubyLedgerStore()
        self.service = service
        self.defaults = defaults
        self.gameSwitches = GameSwitchStore(service: service, defaults: defaults)
        self.chatTextSize = ChatTextSize.restored(from: defaults)
        let resolvedVault = tokenVault ?? Self.defaultTokenVault(defaults: defaults)
        self.tokenVault = resolvedVault
        self.tokenUsage = tokenUsage
        self.codexAccount = codexAccount ?? CodexAccountUsageStore.inert()
        self.aiLimits = aiLimits ?? AILimitStore.inert()
        milestoneTracker = MilestoneTracker(defaults: defaults)
        hasAnonKey = SupabaseConfig.anonKey(environment: environment) != nil
        email = defaults.string(forKey: Self.emailKey) ?? ""
        displayName = defaults.string(forKey: Self.displayNameKey) ?? ""
        isOverlayEnabled = defaults.object(forKey: Self.overlayEnabledKey) as? Bool ?? true
        isTodoEnabled = defaults.object(forKey: Self.todoEnabledKey) as? Bool ?? true
        autoWorkStartEnabled = defaults.object(forKey: Self.autoWorkStartEnabledKey) as? Bool ?? true
        workShortcutEnabled = defaults.object(forKey: Self.workShortcutEnabledKey) as? Bool ?? true
        workShortcut = Self.restoredWorkShortcut(from: defaults)
        popoverShortcut = Self.restoredPopoverShortcut(from: defaults)
        // 〔게임 스위치〕 지난번 고른 게임이 꺼져 있으면 켜진 첫 게임으로 연다(저장값은 그대로 — 다시 켜지면 돌아온다).
        miniGameKind = Self.initialMiniGameKind(
            stored: MiniGameKind(rawValue: defaults.string(forKey: Self.miniGameKindKey) ?? "") ?? .timingBar,
            off: gameSwitches.off)
        // 앱스토어 판의 AI 기록 읽기 동의(v0.3.51). 키가 없으면 거절이다 — 첫 실행 안내나 설정 스위치만 켠다.
        aiToolDataConsent = defaults.bool(forKey: AIToolDataConsent.key)
        pokeGroupRoomsCollapsed = defaults.bool(forKey: Self.pokeGroupRoomsCollapsedKey)
        // 수동 [근무 종료]의 자동 시작 억제를 복구한다. 단, 앱이 1시간 넘게 죽어 있었다면(밤새 꺼짐·재부팅)
        // 그 공백 자체가 '부재'이므로 여기서 푼다 — 살아 있는 동안의 공백 관측(onAbsenceGap)은 스케줄러가
        // 하지만, 앱이 꺼져 있던 시간은 마지막 생존 스탬프와의 차이로만 잴 수 있다.
        autoStartSuppressed = defaults.bool(forKey: Self.autoStartSuppressedKey)
        if autoStartSuppressed,
           let lastAlive = defaults.object(forKey: Self.nudgeLastAliveAtKey) as? Date,
           Date().timeIntervalSince(lastAlive) >= NudgeScheduler.rearmGapSeconds {
            autoStartSuppressed = false
            defaults.removeObject(forKey: Self.autoStartSuppressedKey)
        }
        // 기기 식별자는 최초 1회 생성 후 영속한다 — 맥 2대가 서로의 월 토큰 원장을 덮어쓰지 않게 하는 키(결함1).
        // 저장이 확인되지 않으면 빈 문자열 = 신원 없음이고(resolveDeviceID 주석), 이 실행은 기기 식별자가
        // 들어가는 서버 쓰기를 통째로 거른다(hasDeviceIdentity 게이트).
        deviceID = Self.resolveDeviceID(defaults: defaults) ?? ""
        let restoredSession = Self.restoredSession(from: defaults, vault: resolvedVault)
        session = restoredSession
        // 이번 실행에서 쌓일 큐/진행 중 근무의 주인은 복구된 세션의 계정이다(비로그인 시작이면 첫 로그인이 정한다).
        workStateOwnerUserID = restoredSession?.userID
        // 이전 실행이 못 보낸 근무 큐를 복원한다(오프라인 중 종료/크래시 생존 — didSet 영속의 반대편).
        // 소유자 필터는 여기서 하지 않는다 — 항목마다 소유자가 붙어 있고, 로그인 확정 시점의
        // adoptWorkStateOwner 가 남의 것만 골라 버린다(강제 로그아웃 보존 계약과 같은 자리).
        pendingItems = Self.restoredPendingWorkQueue(from: defaults)
        // 팝오버 토큰 행의 서버값을 복원한다(v0.3.36). **이번 달 + 복원된 세션의 것일 때만** 살리고, 아니면 버리고 키도 지운다:
        // 달이 바뀌었으면 지난달 총합이고, 사람이 바뀌었으면 남의 숫자다. 이 복원이 없으면 재시작 후 첫 조회가 닿기까지
        // 공유 Codex 계정 사용자에게 부푼 로컬값이 한 번 떴다가 뚝 떨어진다(안내 문구를 넣지 않기로 했으므로 설명할 자리가 없다).
        if let data = defaults.data(forKey: Self.myTokenRowKey),
           let restoredRow = try? JSONDecoder().decode(TokenRowServerValue.self, from: data),
           restoredRow.month == TokenUsageMonthKey.current(),
           let sessionUserID = restoredSession?.userID, restoredRow.userID == sessionUserID {
            myTokenRow = restoredRow
        } else {
            defaults.removeObject(forKey: Self.myTokenRowKey)
        }
        syncMessage = hasAnonKey ? (restoredSession == nil ? "로그인 필요" : "동기화됨") : "Supabase 키 필요"
        observeSleepWake(workspaceNotifications)
        refreshMenuBarTitle()
        gomoku.attach(host: self)
        chess.attach(host: self)
        tetris.attach(host: self)
        rummy.attach(host: self)
        reversi.attach(host: self)
        mahjong.attach(host: self)
        crossyDuel.attach(host: self)
        alkkagi.attach(host: self)
        yut.attach(host: self)
        tug.attach(host: self)
        hillDuel.attach(host: self)
        bumpSoccerDuel.attach(host: self)
        tankDuel.attach(host: self)
        // 〔GGL v2〕 대기방의 `game_blocked`(같은 그룹 사람끼리 막힘)는 공용 고리가 그 게임 키로 그룹 이름 붙은 까닭으로 바꾸고
        // 그룹 목록을 다시 읽는다(WorkTimerStoreGameBlocks · 아이폰 1.0.25 와 같은 문).
        duelRooms.gameBlockHook = makeGameBlockHook()
        duelRooms.attach(host: self)
        DuelRoomsHub.store = duelRooms
        duelRooms.rubyBalanceSource = { [weak self] in self?.rubyBalance }
        // 방에서 선 판은 이 기기가 연 판이다 — 방장(숨이 '시작됨')과 참가자(참가 ok) 모두 그 게임 스토어가 받아 창을 연다.
        duelRooms.onRoomStarted = { [weak self] game, matchID in self?.adoptDuelRoomMatch(game, matchID: matchID) }
        duelRooms.onJoined = { [weak self] game, matchID in self?.adoptDuelRoomMatch(game, matchID: matchID) }
        // v0.3.69: '이 기기가 연 판' 기록(한 판 한 기기 — TetrisDuelStore 머리말 ⑩)을 이 앱의 defaults 에 둔다. 빠지면 기록이
        // 프로세스 안에만 살아, 판 중에 앱을 다시 켠 이 기기가 옛 서버(my_device 없음)에서 자기 판을 못 알아보고 침묵 패를 한다.
        tetris.defaults = defaults
        // 2026-11-03: 오목·체스도 '이 기기가 연 판' 장부를 이 앱의 defaults 에 둔다(`GameDeviceLedger` — 창은 판을 연 기기에서만 저절로
        // 열린다). 빠지면 장부가 프로세스 안에만 살아, 판 중에 앱을 다시 켠 이 기기가 자기 판의 창을 안 띄워 시계를 흘린다.
        gomoku.deviceLedger.defaults = defaults
        chess.deviceLedger.defaults = defaults
        // 2026-11-03: 아잉 뒤집기도 '이 기기가 연 판' 장부를 이 앱의 defaults 에 둔다(오목·체스와 같은 규칙 — 창은 판을 연 기기에서만
        // 저절로 열린다). 빠지면 장부가 프로세스 안에만 살아, 판 중에 앱을 다시 켠 이 기기가 자기 판의 창을 안 띄워 30초를 흘린다.
        reversi.deviceLedger.defaults = defaults
        // 아잉 마작도 같은 장부를 이 앱의 defaults 에 둔다(같은 규칙 — 창·주의·말풍선·깨우기·방 확인은 판을 연 기기에서만).
        mahjong.deviceLedger.defaults = defaults
        // 1:1 길건너도 같은 장부를 이 앱의 defaults 에 둔다(`GameDeviceLedger(game: "crossy_duel")` — 서버 my_device 가 없을 때
        // 이 기기가 연 판을 알아보는 마지막 근거). 빠지면 판 중에 앱을 다시 켠 이 기기가 자기 판을 못 알아보고 침묵 패를 한다.
        crossyDuel.deviceLedger.defaults = defaults
        // v0.3.64: 1:1 판이 끝난(결과를 받은) 순간 일일 미션 진행을 한 번 묻는다 — 새 타이머 없이 이벤트로(`refreshAchievementsAfterGameResult`).
        // 게임 이름은 일일 미션 키(`daily_<게임>`)의 꼬리다 — 그 줄을 이미 채웠으면 묻지 않는다.
        gomoku.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "gomoku") }
        chess.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "chess") }
        tetris.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "tetris_duel") }
        rummy.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "rummy") }
        reversi.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "reversi") }
        mahjong.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "mahjong") }
        crossyDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "crossy_duel") }
        alkkagi.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "alkkagi") }
        yut.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "yut") }
        tug.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "tug") }
        hillDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "hill_duel") }
        // 〔GGL v2〕 언덕 1:1 · 박치기 축구 거절 고리 — `game_blocked`(같은 그룹 사람끼리)면 그룹 이름 붙은 까닭 + 그룹 목록 다시 읽기 ·
        // 받은 신청 카드 까닭도 이 한 값을 읽는다.
        hillDuel.gameBlockHook = makeGameBlockHook()
        bumpSoccerDuel.gameBlockHook = makeGameBlockHook()
        tankDuel.gameBlockHook = makeGameBlockHook()
        // 〔맥 0.4.6 GGL〕 나머지 열 스토어(오목 · 체스 · 테트리스 · 큐브 · 뒤집기 · 마작 · 길건너 · 알까기 · 윷 · 줄다리기)에도 같은 고리.
        installGameBlockHooks()
        // 〔게임 스위치 12-12〕 지난번 값을 열두 스토어 · 대기방 깃발에 넣고, 바뀔 때마다 맞춘다(읽기는 클라 게이트 박자 · 게임 창 열기).
        installGameSwitches()
        bumpSoccerDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "bump_soccer") }
        tankDuel.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: "tank_duel") }
        megaphone.attach(host: self)
        // 차단한(또는 차단을 막 건) 사람의 배너는 줄에 넣지 않는다(공용 코어 — 대소문자 무시).
        megaphoneBanner.isSenderBlocked = { [weak self] senderID in
            MainActor.assumeIsolated {
                guard let self else { return false }
                let id = senderID.lowercased()
                return self.blockHiddenPeerIDs.contains { $0.lowercased() == id }
                    || self.blockedPeople.contains { $0.userID.lowercased() == id }
            }
        }
        megaphoneBanner.attach(host: self)
        megaphoneFeed.attach(host: self)
        rubyLedger.attach(host: self)
        // 실시간 대결 · 미니게임 판 동안 배너를 미룬다(바뀔 때 알리는 쪽은 배너 창 컨트롤러 · 판 장부).
        megaphoneBanner.isBannerDeferred = { [weak self] in self?.isMegaphoneBannerDeferred ?? false }
        // 그룹 알림을 끈 그룹의 확성기(inbox 줄 `quiet`, NT-02)는 큰 배너로 띄우지 않는다 — 받은 기록(지난 확성기)에만 남는다.
        // 옛 서버 · legacy 는 칸이 없어 늘 거짓이다(지금 동작). 맥 배너에는 소리가 없어 끌 것이 배너뿐이다.
        megaphoneBanner.suppressesBanner = { $0.quiet }
        // 보낸 사람 본인에게도 보낸 직후 자기 배너를 한 번(서버 fan-out 에는 본인이 없다 — 계약 C2).
        // group 모드 개인(든 그룹 없음)은 보낼 곳이 없다 — 단추 · Return · 확인 단계가 같은 문을 본다(MG-01).
        megaphone.sendBlockedReason = { [weak self] in self?.megaphoneSendBlockedReason }
        megaphone.onSent = { [weak self] body, megaphoneID in
            self?.presentOwnMegaphoneBanner(body: body, megaphoneID: megaphoneID)
        }
    }

    /// 잠자기/깨어남 노티를 구독한다. 클로저는 [weak self]로 스토어 수명을 넘겨 자동 무력화되므로
    /// 별도 해제가 필요 없다(테스트는 handleSleep/handleWake 를 직접 호출한다).
    private func observeSleepWake(_ center: NotificationCenter?) {
        guard let center else { return }
        observedWorkspaceCenter = center
        sleepObserverToken = center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: nil) { [weak self] _ in
            let now = Date()
            Task { @MainActor in self?.handleSleep(at: now) }
        }
        wakeObserverToken = center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
            let now = Date()
            Task { @MainActor in self?.handleWake(at: now) }
        }
    }

    func toggle() {
        // 시각은 주입 시계로 잰다(프로덕션은 `Date()` 그대로라 동작이 같다). 팝오버 알약과 단축키가 모두 이 한 길(toggle → start)이라
        // 이어 가기 창(5분 · 자동 마감 30분)을 시험이 두 길 모두 같은 시각으로 잴 수 있게 한다(0.4.9).
        let now = clock()
        if snapshot.isWorking {
            stop(now: now)
        } else {
            start(now: now)
        }
    }

    /// 앱 종료 직전 근무를 마무리한다. 로그인 상태가 아니거나 근무중이 아니면 즉시 리턴(요청 0건).
    /// 근무중이면 기존 stop()/enqueueSync 직렬 경로로 퇴근 upsert를 큐에 넣고, 그 sync 체인이
    /// 끝나거나 timeout(초)이 지날 때까지만 기다린다. 타임아웃 시 서버에 열린 세션이 남을 수 있으나
    /// 다음 실행의 refreshTeamStatus/applyRemoteOwnStatus 복구 경로가 이를 정리하므로 종료를 막지 않는다.
    /// 흡수 세션(다른 맥이 연 세션)은 종료 동기화 대상이 아니다 — 이 맥을 끄는 것이 저쪽 근무를 끝내지는
    /// 않는데, 여기서 마감하면 상대가 지금도 일하는 세션이 내 종료 시각으로 잘린다(그 뒤 근무는 통째로 소실).
    func finishWorkBeforeQuit(timeout: Double = 3) async {
        // 아래 stop() 이 종료 경로에서 온 것임을 알린다(가드보다 앞이다 — 이 함수에 들어온 시점이
        // 곧 종료 시퀀스 진입이고, 가드 순서가 바뀌어도 표식이 빠지지 않게).
        isTerminating = true
        // 업데이트 단추가 띄운 업데이트가 앱을 끄는 중인가 — 아래 stop() 이 남기는 이어 가기 대상에 실린다.
        terminatingForUpdate = updateQuitProbe()
        guard session != nil, startedAt != nil, !adoptedRemoteSession else { return }
        stop()
        guard let syncTask else { return }
        await Self.awaitFirst(of: syncTask, orTimeout: timeout)
    }

    /// task 완료 또는 timeout 중 먼저 오는 시점에 리턴한다. 진 쪽(타임아웃/미완료 sync)은 취소하지 않고
    /// 백그라운드에 남겨 두어 종료 지연이 timeout을 넘지 않도록 한다.
    private static func awaitFirst(of task: Task<Void, Never>, orTimeout timeout: Double) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let barrier = QuitBarrier(continuation)
            Task { @MainActor in
                await task.value
                barrier.resume()
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(timeout))
                barrier.resume()
            }
        }
    }

    /// 자동 재개 대상을 지운다(재개 성공/새 근무 시작/수동 종료/로그아웃/계정 전환 공통 경로).
    /// 새 근무를 시작한 뒤에도 남아 있으면 재개가 진행 중 세션을 옛 세션으로 갈아치우므로 반드시 여기서 끊는다.
    func clearRecentAutoCloseResume() {
        if lastAutoClosedSessionID != nil { lastAutoClosedSessionID = nil }
        if lastAutoClosedStartedAt != nil { lastAutoClosedStartedAt = nil }
        if lastAutoClosedAt != nil { lastAutoClosedAt = nil }
        if lastAutoClosedEndedAt != nil { lastAutoClosedEndedAt = nil }
        if lastAutoClosedReason != nil { lastAutoClosedReason = nil }
        if lastAutoClosedSeconds != 0 { lastAutoClosedSeconds = 0 }
        // 재개 대상이 사라졌으면 그 대상의 강도도 함께 잊는다 — 남기면 다음 자동 마감이 강도를 못 채운
        // 경로에서 앞 세션의 strong 을 물려받아, 남이 연 세션에 대고 '내가 열었다'고 주장하게 된다.
        if lastAutoClosedClaimStrength != .weak { lastAutoClosedClaimStrength = .weak }
        // 대상의 계정 · 팀(0.4.9)도 대상과 같은 수명이다 — 남기면 다음 대상이 앞 대상의 계정을 물려받는다.
        if lastAutoClosedOwnerUserID != nil { lastAutoClosedOwnerUserID = nil }
        if lastAutoClosedTeamID != nil { lastAutoClosedTeamID = nil }
        // 5분 이어 가기 대상(0.3.89)도 같은 수명이다 — 새 근무 · 재개 · 로그아웃 · 계정 전환에서 함께 끊긴다.
        // 수동 종료(stop)는 이 함수를 먼저 부른 **뒤** 방금 닫은 세션을 새 대상으로 남긴다.
        clearQuickResumeAnchor()
    }

    func start(now: Date = Date()) {
        guard startedAt == nil else { return }
        #if !CHECK_MAS
        // 물러난 실행(v0.3.53)은 근무를 열지 않는다 — 같은 맥의 앱스토어 판이 근무를 맡는다(단축키·넛지·팝오버 어느 길이든).
        // 물러나는 중(마무리 동기화를 기다리는 동안)에도 열지 않는다 — 열면 곧 버려진다.
        guard !retiredForAppStoreEdition, !retiringForAppStoreEdition else { return }
        #endif
        // 막힌 동안(판 1 §7-2 — 서버가 이 판을 거절 중)은 새 근무를 열지 않는다. 열면 대기열에만 쌓이고 서버엔 못 간다
        // (단축키 · 넛지 · 5분 이어 가기 모두 이 문을 지난다). 이미 보낸 것은 그대로다 — WorkTimerStoreBootstrap 머리말.
        guard !isBlockedForUpdate else { return }
        // 근무가 다시 시작되면 지난 종료의 까닭(시간 말풍선)은 끝이다(셋째 판 — 5분 이어 가기로 이어 가도 같다).
        lastWorkEndNote = nil
        // 종료 5분 안 다시 시작이면 새 세션을 만들지 않고 방금 닫은 그 세션을 이어 간다(0.3.89 — WorkTimerStoreQuickResume).
        // **새 세션을 만들기 전**이어야 한다(순서가 뒤바뀌면 세션이 둘이 된다).
        if let anchor = quickResumeCandidate(now: now) {
            resumeQuickly(anchor, now: now)
            return
        }
        // 인터넷이 잠깐 끊기거나(서버가 무신호 10분으로 닫음) 뚜껑을 닫아(잠자기) **저절로 끝난** 근무에 30분 안 [근무 시작]이면
        // 새 세션 대신 그 세션을 이어 간다(0.4.9 — WorkTimerStoreAutoCloseResume · 대표 12-18 #d_cBpTuX3urbmI). 직접 끈 근무의
        // 5분 이어 가기(위)가 먼저다 — 두 대상은 함께 서지 않지만(stop · autoStop 이 서로를 지운다) 순서로도 못 박는다.
        // '자동 근무 시작' 스위치와 무관하다(사람이 누른 시작이다). 이것도 새 세션을 만들기 **전**이어야 한다.
        // 큐의 `.reopen` 에 그 마감 사유를 싣는다 — 되열기 전에 서버의 그 행이 정말 저절로 닫힌 그대로인지(사람이 폰에서 끝내지
        // 않았는지) 본다(`autoClosedRowAllowsResume`). 사유 없는 `.reopen`(5분 이어 가기)은 그 조회를 하지 않는다.
        if let target = autoCloseResumeCandidate(now: now), let reason = lastAutoClosedReason {
            resumeQuickly(target, now: now, notice: Self.autoCloseResumeNotice, autoCloseReason: reason)
            return
        }
        // 어떤 경로로든 근무가 시작되면 억제는 끝이다 — 수동 시작은 명시적 의사이고, 넛지 시작은
        // 억제 중엔 자격 미달이라 여기 오지 못하므로 이 한 줄이 억제를 세탁하는 일은 없다.
        clearAutoStartSuppression()
        // 근무 상태를 내가 바꿨음을 세대 토큰으로 알린다 — in-flight 였던 낡은 팀 상태 응답이 이 시작을 되돌리지 못하게.
        workStateWriteGeneration &+= 1
        // 새 근무를 시작하면 직전 자동 마감의 재개 대상은 무효다(옛 세션으로 현 세션을 덮어쓰지 못하게 즉시 끊는다).
        clearRecentAutoCloseResume()
        stampDisplayClocks(now)
        startedAt = now
        // 세션 ID 는 **만드는 순간 정규화**한다. Swift 의 UUID().uuidString 은 대문자인데 서버의
        // work_sessions.id / work_statuses.active_session_id 는 Postgres uuid 네이티브 타입이라 소문자로
        // 되돌아온다(입력은 대소문자 무관하게 받는다). 대문자로 들고 있으면 서버가 돌려준 **내 세션 ID** 와
        // 원시 == 비교가 전부 실패해, 근무 시작 후 첫 폴링(≈30초)마다 내 세션이 '남의 세션'으로 재흡수되고
        // 하트비트가 죽는다 — 그 창에서 뚜껑을 5분 넘게 닫거나 앱을 끄면 마감이 나가지 못해 스캐빈저가
        // 시작 시각으로 마감, 그 근무가 0초로 기록된다.
        currentSessionID = Self.canonicalSessionID(UUID().uuidString)
        // 이 세션은 내가 열었다. startedAt == nil 가드를 지나 여기 왔으니 앞선 경로가 이미 표식을 내렸어야 하지만,
        // 한 경로라도 리셋을 빠뜨리면 방금 만든 **내** 세션이 잠자기·12시간 마감과 하트비트에서 영구 제외돼
        // 아무도 닫지 못하는 세션이 된다. 소유권을 확정하는 이 지점에서 무조건 내린다.
        // 세션 ID 를 함께 영속하는 것이 핵심이다 — 이 값이 없으면 근무 중 앱이 재시작될 때(자동 업데이트·크래시·
        // 사용자가 껐다 켬·재부팅) 서버에 열려 있는 **내** 세션이 남의 것으로 판정돼 하트비트가 끊긴다.
        // **강한 소유**: 이 세션은 방금 이 맥이 만들었다. 부분 유니크 인덱스상 열린 세션은 사용자당 하나뿐이라
        // 이 사실을 주장할 수 있는 맥은 최대 한 대다 — 반납 규칙이 동전 던지기(사전식 device_id)에서
        // 결정적 판정으로 바뀌는 근거가 정확히 이 한 줄이다.
        claimSessionOwnership(currentSessionID, strength: .strong)
        longSessionAnchor = now
        clearLongSessionPrompt()
        sleepBeganAt = nil
        // 새 세션이 시작됐다 — 이전 세션의 잠자기 마감 정정 마커는 이 시점부터 낡은 관측이다.
        // 남기면 이 세션과 무관한 옛 sleepBeganAt 이 다음 정정의 재료로 오용될 수 있어 여기서 끊는다.
        clearPendingSleepClose()
        // 근무 시작은 그 자체가 입력이다(수동은 클릭, 넛지 시작은 그 앞 5분의 실제 사용이 근거다).
        // 이 한 줄이 없으면 오전에 자리 비움으로 마감된 사람의 **옛 관측**(예: 10:30)이 그대로 남아,
        // 16:05 에 새로 연 세션의 판정 재료가 된다 — 세션 시작 가드가 막긴 하지만 그 가드 하나에
        // 기대는 대신 여기서 정확한 값을 세운다.
        lastMeaningfulInputAt = now
        snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 0)
        startTimer()
        refreshMenuBarTitle()
        syncCurrentStatus()
        // 근무 시작 직후의 창을 닫는다: takePokesIfWorking 은 `startedAt != nil` 을 요구하는데,
        // 그 값이 방금 섰으므로 다음 폴링 tick(최대 15초) 전까지 도착한 찔림이 붕 뜬다.
        // 리얼타임이 켜진 뒤에도 이 1회는 남는다 — 구독 전이보다 근무 시작이 먼저인 순서가 존재한다.
        // v0.3.30: 근무 밖에서 쌓인(소비 안 된) 메시지도 이 한 번으로 들어온다. 서버 기준 이미 읽은 것은 말풍선으로
        // 안 띄운다(drainReceivedPokes 의 읽음 필터) — 5분 넘은 것은 원래대로 말풍선 없이 소비된다.
        requestDrain()
        // 이 drain 이 곧 "소비 불가 → 가능" 전이의 따라잡기다. 비근무 동안 조인·초인종이 적어 둔 빚을 **여기서 지운다** —
        // 안 지우면 다음 5초 티커·30초 되맞춤이 같은 빚을 또 갚아 근무 시작 한 번에 take_pokes 가 두 번 나간다.
        realtime.catchUpDeferred = false
        // 링은 v0.3.30 부터 **로그인 지점**(startStatusRefreshLoop)에서 이미 붙어 있다 — 근무와 무관하게 메시지·읽음·
        // 오목 신청 신호가 오기 때문이다. 여기서 한 번 더 부르는 것은 로그인 시점에 못 붙었던 링(로그아웃 상태로 남은 링)의
        // 안전망이고, 이미 붙어 있으면 아무 일도 하지 않는다(startRealtimeIfPossible 의 상태 가드).
        startRealtimeIfPossible()
        // 근무 시작 순간 오목 받은 신청을 한 번 본다(v0.3.27). v0.3.30 부터 신청은 근무 밖에서도 오므로 이 계기는
        // 필수가 아니라 신선도 보강이다(소켓·팝오버 열기가 주 경로).
        gomoku.workDidStart()
    }

    func stop(now: Date = Date()) {
        guard let startedAt else { return }
        // 사람이 끝낸 근무에는 '저절로 끝난 까닭'이 없다(셋째 판 시간 말풍선 — 흡수한 근무를 끝낸 경우의 옛 까닭을 남기지 않게).
        lastWorkEndNote = nil
        // stop() 의 호출자는 전부 사용자의 명시적 의사다(팝오버 토글·12시간 배너 [지금 종료]·앱 종료 시퀀스).
        // 자동 마감은 autoStop/서버 경유라 이 함수를 타지 않는다. 그러므로 여기서 자동 시작을 억제한다 —
        // "원치 않으면 근무 종료를 누르면 된다"(v0.2.12 계약)가 실제로 성립하려면 종료가 붙어 있어야 한다.
        //
        // 단, **종료 시퀀스의 stop() 은 예외다.** finishWorkBeforeQuit 의 startedAt != nil 가드를 지나
        // 여기 왔다는 것 자체가 사용자가 [근무 종료]를 누르지 **않은** 채 앱이 끝나는 상황이라는 뜻이므로
        // (⌘Q·재부팅·brew 업그레이드 — 눌렀다면 그 stop 이 먼저 startedAt 을 내렸다), 수동 종료용 억제를
        // 심으면 안 된다 — 심으면 1시간 안에 재실행될 때 init 재무장 판정이 억제를 유지해, 계속 일하는
        // 사용자의 자동 근무시작이 무기한 죽는다(8/20 업그레이드가 함대 전체에 심은 그 결함).
        if !isTerminating {
            suppressAutoStart(now: now)
        }
        // 종료도 내 write 다 — 세대를 올려 in-flight 낡은 응답의 '근무중' 흡수를 무력화한다.
        workStateWriteGeneration &+= 1
        // 서버 복구 경로(applyRemoteOwnStatus)로 시작된 세션이라 start() 를 안 탔을 수 있으므로 여기서도 끊는다.
        clearRecentAutoCloseResume()
        stampDisplayClocks(now)
        // 서버 전송 duration 은 세션 전체를 유지한다(서버가 타임스탬프로 클리핑). 로컬 누적 가산만 오늘 자정으로
        // 클리핑해, 자정을 넘긴 세션이 '오늘 누적'에 통째로 더해져 표시가 점프하는 것을 막는다.
        let duration = max(0, Int(now.timeIntervalSince(startedAt)))
        let sessionStart = startedAt
        let closedTodaySeconds = max(0, Int(now.timeIntervalSince(max(sessionStart, TeamWeeklyGoal.koreanDayStart(for: now)))))
        accumulatedSeconds += closedTodaySeconds
        accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: now)
        // 5분 이어 가기 대상(0.3.89)의 재료 — 소유 증거는 아래 releaseSessionOwnership() 이 지우기 **전에** 붙잡는다.
        let closedSessionID = Self.canonicalSessionID(currentSessionID)
        let closedOwnedStrongly = !adoptedRemoteSession && ownsCurrentSessionStrongly
        self.startedAt = nil
        // 사용자가 직접 누른 종료는 흡수 세션이어도 서버에 쓴다(아래 syncCurrentStatus) — 같은 사람의 명시적
        // 의사이기 때문이다. 그리고 그 세션은 여기서 끝나므로 표식도 영속된 소유 ID 도 함께 내린다.
        // 남겨 두면 (1) 다음에 이 맥에서 시작하는 근무가 '남의 세션'으로 오인돼 자동 마감·하트비트에서
        // 통째로 빠지고, (2) 이미 닫힌 ID 가 소유 표식으로 남아 다음 실행의 재시작 판정을 오염시킨다.
        releaseSessionOwnership()
        longSessionAnchor = nil
        clearLongSessionPrompt()
        sleepBeganAt = nil
        // 이 세션은 정상 경로로 닫힌다 — 잠자기 마감 정정 마커가 남아 있으면(덮은 채 들고 이동해 와서
        // 여기서 직접 종료한 경우) 낡은 관측이 다음 실행의 정정 재료로 오용되므로 함께 지운다.
        clearPendingSleepClose()
        snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: accumulatedSeconds)
        stopTimerIfIdle()
        refreshMenuBarTitle()
        syncCurrentStatus(durationSeconds: duration, sessionStartedAt: sessionStart, endedAt: now)
        // 종료 항목이 큐에 선 **뒤에** 이어 가기 대상을 남긴다(이어 가면 `.reopen` 이 이 종료 뒤에 선다).
        // 종료 시퀀스(⌘Q · 업데이트 재실행)의 종료도 남긴다 — 5분 안에 다시 켜고 시작하면 이어 간다.
        rememberQuickResume(
            sessionID: closedSessionID,
            sessionStartedAt: sessionStart,
            endedAt: now,
            closedTodaySeconds: closedTodaySeconds,
            ownedStrongly: closedOwnedStrongly
        )
        // 수신 찔림 폴링이 '근무 중'으로 제한되므로(O1), 근무가 끝나는 이 순간 꼬리를 한 번 회수하지 않으면
        // 마지막 폴링 이후 도착한 찔림이 다음 근무 시작 때까지 전달되지 못한다(신선도 1시간을 넘기면 영구 소실).
        // 단, 종료 경로의 stop() 에서는 부르지 않는다 — take_pokes 는 서버에서 **원자 소비**라 응답 전에
        // 프로세스가 죽으면 그 찔림은 영구 소실되고(다음 실행이 보여줄 수 있었던 것), 종료 시점엔 말풍선을
        // 볼 사람도 없어 이득이 0이다.
        if !isTerminating {
            flushPokesOnWorkEnd()
            // 주간 누적 근무 보상(v0.3.55)을 근무가 끝난 직후 한 번 묻는다 — 종료 기록이 서버에 닿은 뒤다(그쪽 주석).
            // 종료 시퀀스에서는 부르지 않는다: 볼 사람이 없다.
            refreshWeeklyWorkAfterWorkEnded()
        }
        // ★ 링은 **내리지 않는다**(v0.3.30). 근무가 끝나도 메시지·읽음·오목 신청 신호는 계속 온다(서버가 근무 조건을 풀었다).
        //   끝난 뒤 도착한 초인종은 소비 게이트(realtimeMayConsumePokes)가 take_pokes 대신 서버 표 읽기로 돌린다.
    }

    // MARK: - 첫 출근 인사 (오늘 팀에서 내가 1등)

    /// 오늘 팀에서 내가 첫 출근인가. **이미 받아 둔 팀 상태만으로 판정한다**(새 요청 0).
    ///
    /// 네 조건을 모두 만족해야 한다:
    ///  1. 팀원이 나 말고도 있다 — 나뿐인 팀에서 매일 "1등"은 축하가 아니라 소음이다.
    ///  2. 남들은 오늘 근무 기록이 없고 지금 일하지도 않는다. (남이 밤샘 중이면 `.working` 으로,
    ///     새벽에 끊었으면 자정~종료 몫이 그 사람의 todayDurationSeconds 에 잡혀 여기서 걸린다.)
    ///  3. **나도 오늘 마친 근무가 없다.** 이 줄이 없으면 밤샘하다 새벽 3시에 끊고 3시 반에 다시 켠 사람에게
    ///     "1등 출근"이 뜬다 — 그 사람은 도착한 적이 없고 밤새 앉아 있었다.
    ///  4. **지금 세션이 오늘 시작됐다.** 어제 시작한 세션을 이어받은 것(자정 통과·밤샘 중 앱 재시작으로
    ///     서버 세션 흡수)은 '출근'이 아니라 '이어서 일하는 중'이다. 3번만으로는 이 경로를 못 막는다 —
    ///     진행 중 세션은 아직 누적에 들어가지 않아 '오늘 마친 근무'가 0으로 보이기 때문이다.
    var isFirstArrivalToday: Bool {
        guard let session else { return false }
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: clock())
        // (4) 어제부터 이어지는 세션이면 출근이 아니다.
        if let startedAt, startedAt < dayStart { return false }
        // (3) 오늘 이미 마친 근무가 있으면 첫 출근이 아니다(누적 스탬프가 오늘 것일 때만 센다 — todayDuration 규약).
        if accumulatedDayStart >= dayStart, accumulatedSeconds > 0 { return false }
        let others = teamMembers.filter { $0.id != session.userID }
        guard !others.isEmpty else { return false }
        return others.allSatisfy { $0.todayDurationSeconds == 0 && $0.status != .working }
    }

    /// 오늘 첫 출근 인사를 아직 안 띄웠고 지금 내가 1등이면 true 를 돌려주며 하루치를 소비한다.
    /// 기록은 마일스톤과 같은 KST dayKey 장부라, 같은 날 앱을 껐다 켜도 다시 뜨지 않는다.
    func consumeFirstArrivalGreeting(now: Date? = nil) -> Bool {
        guard isFirstArrivalToday else { return false }
        return milestoneTracker.fireIfNeeded(MilestoneTracker.firstArrivalKey, now: now ?? clock())
    }

    // MARK: - 수동 종료의 자동 시작 억제 (1시간 부재로 재무장)

    /// 수동 [근무 종료]가 부른다. 자동 시작을 억제하고 그 사실을 영속한다.
    /// 자동 마감(잠자기·12시간·자리 비움)은 부르지 않는다 — 그쪽은 사용자 의사 표현이 아니므로
    /// 다음 사용 5분에 정상적으로 자동 시작되는 것이 맞다(이 기능의 존재 이유).
    func suppressAutoStart(now: Date? = nil) {
        autoStartSuppressed = true
        defaults.set(true, forKey: Self.autoStartSuppressedKey)
        // 생존 스탬프도 지금으로 찍는다 — 종료 직후 앱을 껐다 켜도(업데이트 재실행) '죽어 있던 1시간'이
        // 아직 차지 않았음을 다음 실행의 init 재무장 판정이 알 수 있게.
        defaults.set(now ?? clock(), forKey: Self.nudgeLastAliveAtKey)
    }

    /// 억제 해제(멱등). 수동 [근무 시작], 1시간+ 공백 관측(스케줄러 onAbsenceGap), 실행 시 재무장 판정이 부른다.
    func clearAutoStartSuppression() {
        guard autoStartSuppressed else { return }
        autoStartSuppressed = false
        defaults.removeObject(forKey: Self.autoStartSuppressedKey)
    }

    /// 스케줄러의 매 tick 생존 스탬프. 억제 중일 때만 영속한다(그 외엔 쓸 일도 읽을 일도 없다).
    /// 다음 실행의 init 이 이 값과의 차이로 "앱이 죽어 있던 시간"을 재무장 공백으로 잰다.
    func recordNudgeAlive(_ now: Date) {
        guard autoStartSuppressed else { return }
        defaults.set(now, forKey: Self.nudgeLastAliveAtKey)
    }

    // MARK: - 잠자기 정책 (5분 유예)

    /// willSleep. 근무중이면 덮은 시각을 기록한다(깨어날 때 잠든 시간을 재기 위함).
    func handleSleep(at date: Date = Date()) {
        // ⚠️ 아래 가드보다 **앞이다.** 기존 handleSleep 은 비근무 중 잠자기를 통째로 no-op 으로 만드는데,
        //    소켓은 근무 여부와 무관하게 떠 있다. 뒤로 내리면 "로그인만 하고 근무 안 하는 사람"의 소켓이
        //    뚜껑을 닫아도 안 내려가고, 그 죽은 소켓 위에서 깨어나 캐치업이 통째로 안 돈다.
        realtimeApply(.willSleep, at: date)
        guard let sessionStart = startedAt else { return }
        sleepBeganAt = date
        // 이 관측을 defaults 에 영속한다(v0.2.36). 뚜껑을 10분+ 닫으면 서버 스캐빈저가 이 세션을
        // abandoned(복원 불가)로 먼저 마감하는데, 깨어난 뒤의 handleWake 는 폴링이 로컬을 먼저 내리면
        // startedAt 가드에서 조기 반환하고, 잠자는 사이 앱이 죽으면(업그레이드) 아예 불리지 않는다 —
        // 메모리의 sleepBeganAt 만으로는 sleep 정정이 영영 못 나간다. 소비는 Sync 의 서버 정정 수용
        // 지점(applyRemoteOwnStatus 쪽)과 다음 실행이 맡고, 여기는 심는 쪽이다.
        // 흡수 세션은 심지 않는다 — 내 덮개 시각은 남의 세션의 마감 근거가 될 수 없다(autoStop 과 같은 계약).
        if !adoptedRemoteSession, let sessionID = Self.canonicalSessionID(currentSessionID) {
            persistPendingSleepClose(PendingSleepClose(
                sessionID: sessionID,
                sessionStartedAt: sessionStart,
                sleepBeganAt: date,
                lastInputAt: lastMeaningfulInputAt
            ))
        }
    }

    /// didWake. 잠든 시간이 5분 이하면 근무 연속으로 인정, 초과하면 덮은 시각으로 자동 마감한다.
    func handleWake(at date: Date = Date()) {
        #if !CHECK_MAS
        // 물러난 실행(v0.3.53)은 깨어나도 아무것도 하지 않는다 — 재연결·미니게임 인편·집중 모드 만료 PATCH 가 전부 서버를 친다.
        guard !retiredForAppStoreEdition else { return }
        // 다른 실행에 양보·교체를 기다리는 실행(v0.3.69)도 같다 — 저장 세션으로 서버를 치면 남는 실행과 갱신 토큰을 나눠 돌린다.
        guard !awaitingAnotherInstance else { return }
        #endif
        // ⚠️ **맨 앞이다.** 아래로는 조기 리턴 가지가 셋(sleepBeganAt nil / 유예 이내 / 흡수 세션)이라
        //    뒤에 붙이면 실제 경로 대부분에서 재연결이 안 돈다 = 뚜껑을 열어도 찌르기가 영영 안 온다.
        // v0.2.38 M7 — 네트워크 관측자가 있으면(프로덕션) 재연결을 **결합 게이트 뒤**로 미룬다. 깨움 직후에는 모든
        // 루프의 Task.sleep 이 동시에 만료돼 Wi-Fi 가 붙기도 전에 요청이 폭주하고 소켓이 즉시 재연결을 시도했다.
        // 게이트가 열리면(satisfied 또는 상한 10초) 폴링 본문 1회 → 리얼타임 didWake 순서로 발사한다(beginWakeGate).
        // 관측자가 없으면(테스트 기본값·주입 안 함) 예전 그대로 즉시 재연결한다.
        // 아래 로컬 판정(잠자기 정정 마감)은 네트워크와 무관하므로 게이트를 기다리지 않는다 — 그 결과(정정 큐)만
        // 게이트 뒤에서 나간다(enqueueSync 가 게이트를 기다린다). 정정은 늦춰질 뿐 잃지 않는다.
        if networkPath != nil {
            beginWakeGate()
        } else {
            realtimeApply(.didWake, at: date)
        }
        // 미니게임 제출 인편(v0.3.39). 잠들기 전에 서버가 받았다고 확인해 주지 않은 점수가 있으면 **같은 토큰으로** 다시 민다.
        // 게이트 **뒤**에 있어도 게이트보다 먼저 서버를 두드리지 않는다 — 제출 본체가 `awaitWakeGate()` 를 기다린다.
        // 아래 조기 리턴 가지들(sleepBeganAt nil / 유예 이내 / 흡수 세션)보다 앞이어야 하는 이유는 위 재연결과 같다.
        // 12-18: 끊김이 길면 백오프가 5분까지 늘어나므로 깨어남은 그 기다림을 **풀고** 민다(같은 토큰 · 신호마다 한 번).
        retryMiniGamePendingSubmitAfterReconnect()
        // 집중 모드 1단 만료(v0.2.51). 아래 조기 리턴 가지들 **앞**이어야 한다 — 켜 두고 퇴근한 뒤 덮개를 닫은 맥
        // (가장 흔한 만료 시점: 다음 날 아침)은 비근무라 첫 가드에서 곧바로 빠진다. 시각은 인자 date 가 아니라 clock() 이다
        // (켤 때 until 을 적은 시계와 같은 시계로 비교해야 한다). 네트워크가 아직 안 붙었으면 PATCH 가 실패하고 60초 뒤
        // 재시도한다 — 화면은 그동안에도 꺼짐이다(evaluateFocusStageExpiry 주석).
        evaluateFocusStageExpiry(now: clock())
        guard let sleepBeganAt, startedAt != nil else {
            self.sleepBeganAt = nil
            return
        }
        let asleep = date.timeIntervalSince(sleepBeganAt)
        guard asleep > Self.sleepGraceSeconds else {
            self.sleepBeganAt = nil
            // 유예 안 잠자기 = 세션 계속. 스캐빈저 임계(10분)보다 짧아 서버가 먼저 마감했을 수 없으므로
            // 정정 마커는 여기서 소용을 다했다(남기면 다음 잠자기까지 낡은 관측이 산다).
            clearPendingSleepClose()
            return
        }
        // 흡수 세션은 이 맥의 것이 아니다 — 내 덮개를 닫은 시각으로 남의 근무를 마감하지 않고 **아무 것도 하지 않는다**.
        // 로컬 표시만 내리는 것도 무의미하다: 다음 폴링(≤30초)이 (.working, nil) 로 즉시 재흡수해 되돌려 놓는다.
        // 소유 맥이 진짜로 사라지면 스캐빈저가 마지막 신호 시각으로 마감하고, 그때 (.offWork,.some) 가지가
        // 로컬을 정확히 내린다 — 화면이 영원히 '근무중'으로 남는 경로는 그 연쇄가 닫는다.
        guard !adoptedRemoteSession else {
            self.sleepBeganAt = nil
            return
        }
        // ★ 마감 시각 = min(뚜껑 닫은 시각, 마지막 의미 있는 입력). 맥은 **항상 무입력 뒤에 잠들기 때문에**
        //   (절전 설정만큼 기다렸다 잠든다) 지금까지는 매번 그 설정 길이만큼 덤이 붙었다.
        //   시작 시각보다 이르게 내려가지 않게 클램프한다 — 안 하면 duration 이 0이 되어 그 근무가 통째로 사라진다.
        //   (lastMeaningfulInputAt 은 근무 중 하트비트만 전진시키므로 이 세션의 관측이다.)
        let sleepEndedAt = max(
            startedAt ?? sleepBeganAt,
            min(sleepBeganAt, lastMeaningfulInputAt ?? sleepBeganAt)
        )
        autoStop(endedAt: sleepEndedAt, message: "잠자기로 자동 근무종료됨", reason: .sleep)
    }

    // MARK: - 12시간 확인 (30분 무응답 자동 마감)

    /// 근무 틱에서 호출. 12시간 도달 시 확인 배너를 띄우고, 배너 노출 후 30분 무응답이면 12시간 시점으로 마감한다.
    func evaluateLongSession(now: Date) {
        switch longSessionPhase() {
        case nil:
            return
        case .promptOpen(let shownAt):
            guard now.timeIntervalSince(shownAt) > Self.longSessionResponseWindowSeconds else { return }
            // 앵커는 phase 가 있으면 반드시 있다(longSessionPhase 의 가드) — 마감 시각은 앵커 + 12시간이다.
            guard let anchor = longSessionAnchor else { return }
            autoStop(
                endedAt: anchor.addingTimeInterval(Self.longSessionThresholdSeconds),
                message: "장시간 미확인으로 자동 근무종료됨",
                reason: .longSession
            )
        case .countingDown(let anchor):
            if now.timeIntervalSince(anchor) > Self.longSessionThresholdSeconds {
                isLongSessionPromptActive = true
                promptShownAt = now
            }
        }
    }

    /// 장기근무 판정의 국면. 12시간을 세는 중(`countingDown`)이거나 확인 배너가 떠 있어 30분 응답 창을 세는 중(`promptOpen`).
    enum LongSessionPhase: Equatable {
        case countingDown(anchor: Date)
        case promptOpen(shownAt: Date)
    }

    /// evaluateLongSession(판정)과 longSessionDeadline(감속 틱의 깨움 시각)이 함께 읽는 **하나의 가드**.
    /// 흡수 세션의 '12시간'은 남의 맥이 잰 시간이다. autoStop 이 이미 막지만 여기서도 선두에서 끊는 이유는 **배너**
    /// 때문이다 — 마감만 막으면 확인 배너가 뜨고, 사용자가 [네, 근무 중이에요] 를 눌러 앵커를 지금으로 되돌려도 그 세션은
    /// 여전히 남의 것이라 30분마다 되풀이되는 유령 배너가 된다. 배너가 떠 있는데 표시 시각이 없으면(방어) nil — 아무것도 안 한다.
    func longSessionPhase() -> LongSessionPhase? {
        guard !adoptedRemoteSession else { return nil }
        guard startedAt != nil, let anchor = longSessionAnchor else { return nil }
        if isLongSessionPromptActive {
            guard let promptShownAt else { return nil }
            return .promptOpen(shownAt: promptShownAt)
        }
        return .countingDown(anchor: anchor)
    }

    /// 배너의 "네, 근무 중이에요" 액션. 배너를 닫고 12시간 카운터를 지금부터 다시 시작한다.
    func confirmStillWorking() {
        guard isLongSessionPromptActive else { return }
        clearLongSessionPrompt()
        longSessionAnchor = Date()
    }

    func clearLongSessionPrompt() {
        isLongSessionPromptActive = false
        promptShownAt = nil
    }

    // MARK: - 자리 비움 자동 마감 (v0.2.35 / docs/away-close.md)

    /// 마지막 의미 있는 입력 시각을 전진시킨다(단조 증가). 근무 중 하트비트가 30초마다 부르고,
    /// 반환값은 그 요청에 그대로 실린다. **새 타이머를 만들지 않는 것이 이 함수의 존재 이유다.**
    ///
    /// 전진하지 않는 두 경우:
    ///  · 화면 잠금/비콘솔(inputSessionUsable 거짓) — 잠그고 자러 간 사람은 잠근 시각에서 멈추고,
    ///    잠금 화면에서 남이 비밀번호를 두드려도 그 입력이 내 근무를 연장하지 않는다.
    ///  · 관측이 없거나(무한대) 값이 뒤로 가는 경우 — 시계 되돌림·이벤트 소스 리셋이 과거를 만들어도
    ///    이미 관측한 입력을 무효로 만들지 않는다.
    @discardableResult
    func advanceMeaningfulInput(now: Date) -> Date? {
        guard inputSessionUsable() else { return lastMeaningfulInputAt }
        let idle = meaningfulIdleSeconds()
        guard idle.isFinite, idle >= 0 else { return lastMeaningfulInputAt }
        // 미래 시각을 서버에 보내지 않는다(서버도 least(last_input_at, now()) 로 한 번 더 누른다).
        let observed = min(now.addingTimeInterval(-idle), now)
        guard let current = lastMeaningfulInputAt else {
            lastMeaningfulInputAt = observed
            return observed
        }
        if observed > current { lastMeaningfulInputAt = observed }
        return lastMeaningfulInputAt
    }

    /// 판정 기준 시각 = **max(로컬 관측, 서버가 계산한 내 모든 기기 행의 max)**.
    /// 로컬 단독으로 판정하면 "아이맥 켜둔 채 노트북에서 작업"이 결정론적으로 매일 오마감된다(공격이 잡았다).
    /// 서버 단독으로도 안 된다 — 내 맥의 방금 입력은 다음 하트비트까지 서버에 없다.
    func awayLastInputAt() -> Date? {
        [lastMeaningfulInputAt, awayOpenSession?.lastInputAt].compactMap { $0 }.max()
    }

    /// 근무 틱에서 호출(evaluateLongSession 과 같은 자리). 임계를 넘도록 입력이 없으면 **마지막 입력 시각으로**
    /// 소급 마감한다. away 는 long_session 보다 **먼저** 평가한다 — 더 이른 시각이고 복원 가능한 사유다.
    ///
    /// 마감하지 않는 조건(하나라도 걸리면 그대로 통과한다. 모를 때의 안전한 기본값은 "안 끊는다"다):
    ///  1. 흡수 세션(다른 맥이 연 세션) — 남의 근무를 내 무입력으로 마감하지 않는다.
    ///  2. **서버가 임계를 안 줬다**(구버전 서버·오프라인·RPC 실패). 임계는 서버가 소유한다(사장님 확정).
    ///  3. `closeEligible == false` — 혼합 함대(구버전 맥이 섞인 사용자)는 통째로 면제다. 클라가 서버보다
    ///     30분 먼저 발화하므로, 이 게이트를 클라가 무시하면 서버 쪽 완화는 도달조차 못 한다.
    ///  4. 서버가 든 열린 세션이 내 세션이 아니다(찢어진 읽기·다른 맥의 세션) — 남의 판정 근거로 마감 금지.
    ///  5. 기준 시각이 세션 시작보다 이르다 — 서버 백스톱의 `started_at <= last_input` 가드와 같은 조건이다.
    ///     이게 없으면 0초 세션이 만들어져 그 근무가 통째로 사라진다.
    ///  6. 경계는 **배타적**이다(정확히 임계면 마감하지 않는다 — 서버 부등호와 같게 맞춘다).
    func evaluateAwaySession(now: Date) {
        // 관측을 건드리기 **전에** 값싼 가드를 먼저 통과시킨다. 이 함수는 근무 틱마다 불리는데,
        // 부재 판정 상황이 아닌 틱(비근무·정책 없음·흡수 세션 등)에서까지 입력 관측을 전진시키면
        // 이 함수가 "판정만 한다"는 성질을 잃는다. 낡은 관측으로 가드가 어긋나는 경우는 전부
        // **마감하지 않는 쪽**이라(모를 때의 안전한 기본값) 이 순서가 사람을 끊지 않는다.
        guard awayCloseSchedule() != nil else { return }
        // ★ 판정 **직전에** 로컬 관측을 전진시킨다(20260820050000 헤더가 "켜기 전에 함께 고칠 것"으로
        //   명시한 항목). 이 한 줄이 없으면 관측은 하트비트 주기(30초)만큼 낡은 채 판정에 들어가고,
        //   임계 직전에 돌아와 타이핑한 사람이 그 창에서 끊긴다(마감은 소급이라 그 근무가 사라진다).
        //   advanceMeaningfulInput 은 단조 증가 + 잠금/비콘솔 동결 + 무관측(무한대) 무시라, 여기서
        //   불러도 "안 끊기는 쪽으로만" 움직이고 실제 부재를 덮어 주지 않는다.
        advanceMeaningfulInput(now: now)
        // 관측이 전진했을 수 있으니 재료를 다시 읽는다(awayLastInputAt 이 그 값을 본다).
        guard let schedule = awayCloseSchedule() else { return }
        guard now.timeIntervalSince(schedule.lastInput) > schedule.threshold else { return }
        autoStop(endedAt: schedule.lastInput, message: "자리 비움으로 자동 근무종료됨", reason: .away)
    }

    /// 부재 마감의 재료(기준 시각·임계) — 위 여섯 가드를 **전부** 통과할 때만 값이 있다. evaluateAwaySession(판정)과
    /// awayCloseDeadline(감속 틱의 깨움 시각)이 둘 다 이것을 읽는다: 가드가 한 곳에 있어야 "깨우긴 했는데 판정이 다른
    /// 가드에 막힌다" 또는 "판정은 되는데 깨우지 않아 최대 60초 늦는다"가 구조적으로 불가능하다.
    func awayCloseSchedule() -> (lastInput: Date, threshold: TimeInterval)? {
        guard !adoptedRemoteSession else { return nil }
        guard startedAt != nil else { return nil }
        guard let policy = awayPolicy else { return nil }
        guard let open = awayOpenSession, open.closeEligible else { return nil }
        guard let localSessionID = Self.canonicalSessionID(currentSessionID),
              Self.canonicalSessionID(open.sessionID) == localSessionID
        else {
            return nil
        }
        guard let lastInput = awayLastInputAt() else { return nil }
        guard let sessionStart = startedAt, sessionStart <= lastInput else { return nil }
        return (lastInput, policy.closeThresholdSeconds)
    }

    /// 자리 비움 상태를 통째로 비운다(계정 전환 등 이 스토어가 아는 초기화 지점).
    func clearAwayState() {
        lastMeaningfulInputAt = nil
        awayServerSupported = false
        awayPolicy = nil
        awayOpenSession = nil
        lastAwaySyncAt = .distantPast
    }

    // MARK: - 잠자기 마감 정정 마커 (v0.2.36 계약 스텁 — 의미 구현·배선·테스트는 웨이브 소유자가 완성)

    /// 미결 잠자기 마감 마커의 영속 키. 잠자는 사이 앱이 죽어도(업그레이드·크래시) 다음 실행이
    /// 서버의 abandoned 마감을 sleep 으로 정정할 수 있어야 하므로 defaults 에 남긴다.
    static let pendingSleepCloseKey = "check.sleepClose.pending"

    func persistPendingSleepClose(_ marker: PendingSleepClose) {
        guard let data = try? JSONEncoder().encode(marker) else { return }
        defaults.set(data, forKey: Self.pendingSleepCloseKey)
    }

    func pendingSleepCloseMarker() -> PendingSleepClose? {
        guard let data = defaults.data(forKey: Self.pendingSleepCloseKey) else { return nil }
        return try? JSONDecoder().decode(PendingSleepClose.self, from: data)
    }

    func clearPendingSleepClose() {
        defaults.removeObject(forKey: Self.pendingSleepCloseKey)
    }

    /// 자동 마감을 파일 밖(WorkTimerStoreSync 의 서버 정정 수용 지점)에서도 부를 수 있게 하는 내부 관문.
    /// autoStop 자체는 파일-private 을 유지한다(호출자 가드를 한 곳에 모으는 기존 계약 보존).
    func closeOwnedSessionLocally(endedAt: Date, message: String, reason: AutoCloseReason) {
        autoStop(endedAt: endedAt, message: message, reason: reason)
    }

    /// 지정한 종료 시각으로 로컬 상태를 즉시 마감하고, 기존 직렬 sync 경로(enqueueSync)로 서버에 반영한다.
    /// syncMessage 는 사유 문구로 세팅한다(이후 refresh 가 "동기화됨"으로 정규화할 수 있음 — 즉시 피드백 목적).
    ///
    /// reason 은 **서버 어휘 그대로**(work_sessions.auto_closed_reason)다. 기본값을 두지 않는 것은 의도다 —
    /// 새 자동 마감 경로가 생길 때 "이 마감을 무엇이라 부를 것인가"를 반드시 한 번 판단하게 강제한다.
    /// 사유가 안 남으면 서버에는 원인 불명의 마감만 쌓여 사후 분석도 정정도 불가능해진다.
    private func autoStop(endedAt: Date, message: String, reason: AutoCloseReason) {
        guard let sessionStart = startedAt else { return }
        // 흡수 세션(다른 맥이 연 세션)은 이 맥이 **자동으로** 마감하지 않는다. 상대는 지금도 일하고 있는데
        // 내 잠자기·12시간 판정으로 과거 시각 마감을 써 버리면 그 뒤 근무가 통째로 사라진다.
        // 호출자마다 가드를 흩뿌리지 않고 이 한 곳에서 막는 이유: 앞으로 추가될 자동 마감 경로도 자동으로
        // 안전해지기 때문이다(호출자 쪽 가드는 새 경로가 생기면 조용히 빠진다).
        // 로컬 표시를 여기서 내리지 않는 것도 의도다 — 다음 폴링(≤30초)이 즉시 재흡수해 되돌려 놓으므로
        // 무의미하고, 소유 맥이 사라지면 스캐빈저 마감 → (.offWork,.some) 가지가 로컬을 정확히 내린다.
        // 사용자가 직접 누른 종료는 이 경로가 아니라 stop() 이므로 영향받지 않는다.
        guard !adoptedRemoteSession else { return }
        // 잠자기/장시간 미확인 자동 마감도 로컬이 확정한 근무 상태 변경이라 세대를 올린다(낡은 응답의 재개 금지).
        workStateWriteGeneration &+= 1
        // 직전 마감의 재개 대상은 이번 마감이 확정된 순간 무효다(대상은 언제나 최신 하나뿐).
        clearRecentAutoCloseResume()
        // 서버 전송 duration 은 세션 전체(서버가 클리핑). 로컬 누적 가산만 종료일 자정으로 클리핑해 표시 점프를 막는다.
        let duration = max(0, Int(endedAt.timeIntervalSince(sessionStart)))
        let closedTodaySeconds = max(
            0,
            Int(endedAt.timeIntervalSince(max(sessionStart, TeamWeeklyGoal.koreanDayStart(for: endedAt))))
        )
        accumulatedSeconds += closedTodaySeconds
        accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: endedAt)
        // 시간 말풍선의 까닭(셋째 판) — 아래 재개 대상과 달리 다음 근무 시작까지 남는다.
        lastWorkEndNote = WorkEndNote(reason: reason, endedAt: endedAt)
        // ── 자동 재개 대상 등록 ────────────────────────────────────────────────────────
        // **releaseSessionOwnership() 보다 앞이다** — 그 함수가 소유 강도의 증거를 지우기 전에 물려받아야
        // 재개가 '강한 소유자 최대 한 명' 규칙을 깨지 않는다(autoCloseAbandonedOwnSessionIfNeeded 와 같은 규약).
        // 위 adoptedRemoteSession 가드를 지나 여기 왔으므로 이 세션은 이 맥의 것이다.
        //
        // 사유를 그대로 실어 둔다: 재개 판정이 `long_session` 을 **명시적으로** 거절해야 하기 때문이다
        // (12시간 상한을 재개가 무력화하면 안 된다). `away` 는 사유가 아니라 산술로 빠진다 —
        // ended_at = 마지막 입력이고 마감은 그로부터 임계(2시간 30분) 뒤라 갭이 언제나 30분을 넘는다.
        lastAutoClosedSessionID = Self.canonicalSessionID(currentSessionID)
        lastAutoClosedStartedAt = sessionStart
        lastAutoClosedEndedAt = endedAt
        lastAutoClosedReason = reason
        // 강도는 **마감 직전에 이 맥이 그 세션의 소유자였는가**를 그대로 물려받는다(Sync 의 같은 규약).
        // 모르면 weak — 강한 소유자가 둘이 되면 반납 규칙이 사전식 동전 던지기로 되돌아간다.
        lastAutoClosedClaimStrength = isOwnedByThisMac(currentSessionID) ? ownedSessionClaimStrength : .weak
        stampAutoCloseResumeScope()
        // 재개할 때 누적에서 도로 뺄 몫(방금 누적에 더한 그 값). 빼지 않으면 재개된 구간을 두 번 센다.
        lastAutoClosedSeconds = closedTodaySeconds
        lastAutoClosedAt = clock()
        startedAt = nil
        // 이 세션은 여기서 실제로 마감된다 — 영속된 소유 ID 를 남기면 다음 실행이 이미 닫힌 세션을
        // '내 것'으로 되찾으려 들어(서버엔 없는 세션에) 하트비트를 쏘게 된다. 위 가드 덕에 흡수 세션은
        // 이 지점에 오지 못하므로 남의 소유 표식을 지울 위험은 없다.
        releaseSessionOwnership()
        longSessionAnchor = nil
        clearLongSessionPrompt()
        sleepBeganAt = nil
        // 자동 마감(모든 사유)이 확정됐다 — 이 세션의 잠자기 마감 정정 마커도 소용을 다했다.
        // handleWake 가 sleep 사유로 여기 온 경우가 대표다: 정정할 마감을 지금 이 자리에서 직접 내보내므로
        // (아래 syncCurrentStatus 가 사유를 실어 나른다) 마커가 더 살아 있으면 이중 정정의 재료만 된다.
        clearPendingSleepClose()
        snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: accumulatedSeconds)
        stopTimerIfIdle()
        refreshMenuBarTitle()
        syncCurrentStatus(
            durationSeconds: duration,
            sessionStartedAt: sessionStart,
            endedAt: endedAt,
            autoCloseReason: reason
        )
        syncMessage = message
        // 자동 마감도 근무가 끝난 순간이다 — 주간 보상을 한 번 묻는다(v0.3.55). 과거 시각으로 닫는 마감(자리 비움)이라
        // **종료 기록이 서버에 닿은 뒤**여야 한다(먼저 물으면 서버가 열린 세션을 지금까지로 잰다) — 그쪽 함수가 큐를 기다린다.
        if !isTerminating {
            refreshWeeklyWorkAfterWorkEnded()
        }
        // 자동 마감(잠자기·12시간 미확인·자리비움)도 근무 종료지만 **링은 그대로 둔다**(v0.3.30 — stop() 과 같은 이유:
        // 근무 밖에서도 메시지·읽음·오목 신청 신호가 온다).
    }

    @discardableResult
    func signIn() -> Task<Void, Never>? {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            syncMessage = "이메일과 비밀번호 필요"
            return nil
        }
        guard beginAuthRequest() else { return nil }

        let task = Task {
            await signIn(email: trimmedEmail, password: password)
        }
        return task
    }

    @discardableResult
    func signUp() -> Task<Void, Never>? {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty, !trimmedDisplayName.isEmpty else {
            syncMessage = "이메일, 비밀번호, 별명 필요"
            return nil
        }
        // 코드 모드: 미리보기가 확인되어야(joinPreview != nil) 가입 가능. 만들기 모드: 팀 이름 필수.
        if isCreateTeamMode {
            guard !createTeamName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                syncMessage = "팀 이름을 입력해 주세요"
                return nil
            }
        } else {
            guard joinPreview != nil else {
                syncMessage = "팀 코드를 확인해 주세요"
                return nil
            }
        }

        // 센터 미선택은 여기서도 막는다. 버튼은 비활성이지만 **Enter 제출 경로가 따로 있고**,
        // 그 길로 새면 서버가 center 없이 계정을 만들어 영영 미지정인 사람이 생긴다.
        guard let center = signupCenter else {
            syncMessage = "소속 센터를 골라 주세요"
            return nil
        }
        guard beginAuthRequest() else { return nil }

        let task = Task {
            await signUp(
                email: trimmedEmail, password: password, displayName: trimmedDisplayName, center: center)
        }
        return task
    }

    /// 팀 코드 미리보기(가입 화면). signupTeamCode 를 검증해 joinPreview/joinPreviewMessage 를 갱신한다.
    /// 디바운스는 UI 몫이고, 여기선 재입력 경합만 막는다(마지막 요청 우선). 비로그인에서도 호출 가능.
    func previewTeamCode() {
        previewGeneration &+= 1
        Task { @MainActor in await performPreviewTeamCode() }
    }

    /// 무소속 계정 패널의 합류 액션. 로그인 상태에서 signupTeamCode 로 join_team 을 실행한다.
    func joinTeamWithCode() {
        Task { @MainActor in await performJoinTeamWithCode() }
    }

    /// 방금 만든 팀의 참여코드 안내를 닫는다.
    func dismissCreatedTeamCode() {
        createdTeamCode = nil
    }

    func refreshTeamStatus() {
        Task {
            await refreshTeamStatus()
        }
    }

    /// 푸터 [새로고침] 버튼의 액션. **팀 상태만 받던 `refreshTeamStatus()` 와 갈린 이유가 있다.**
    ///
    /// 찌르기 끊김 안내줄은 "새로고침을 눌러 보세요"라고 이 버튼을 가리키는데(`PokeConnectionNotice.panelText`),
    /// 팀 상태 조회는 실시간 링을 건드리지 않는다 — 소켓이 죽은 사람이 몇 번을 눌러도 상태가 안 바뀌고,
    /// 앱을 껐다 켜는 것만이 길이었다(0.3.36 제보: "새로고침 아무리 눌러도 아무일도 안일어나요").
    /// 그래서 이 문은 **링에도 사람의 요청을 넣는다**: 백오프를 지금으로 당기고, 잠자기 마커가 고착된
    /// 맥이면 그 자리에서 다시 붙는다. 붙어 있는 링은 건드리지 않는다(링의 `.userRequestedRetry` 가 가른다).
    ///
    /// 주기 폴링은 이 문을 쓰지 않는다 — 30초마다 사람의 요청을 위조하면 백오프가 의미를 잃는다.
    func refreshFromFooterButton() {
        realtimeApply(.userRequestedRetry)
        refreshTeamStatus()
    }

    /// (레거시 호환) 초대코드 흐름 전의 가입 뷰가 호출하던 팀 목록 로드. 팀 목록 공개를 폐기했으므로 no-op 이다.
    /// 새 가입 흐름은 previewTeamCode()/createTeam 으로 대체됐다.
    func loadTeamDirectory() {}

    /// 트로피 버튼 액션. 리그 페이지를 토글하고, 여는 순간 순위를 로드한다. 토큰 보드/콕찌르기/개인 기록과 상호 배타.
    func toggleLeaderboard() {
        isLeaderboardVisible.toggle()
        if isLeaderboardVisible {
            // v0.2.50 — 하위 패널이 둘 늘었다(1:1 대화 · 제보). **콕찌르기를 내리는 줄보다 앞**이어야 한다:
            // closeMessagePanel() 은 origin 이 .poke 면 그 목록을 되살리므로, 뒤에 두면 되살아난 목록이 남는다.
            closeMessagePanel()
            closeFeedbackPanel()
            closeCharacterPanel()
            closeShopPanel()
            closeTokenBoard()
            closePokePanel()
            closeUltraPanelForAnotherScreen()
            closeMissionPanel()
            closeGroupPanel()
            isInsightsPanelVisible = false
            // 앱을 켜 둔 채 주가 바뀐 경우(지난주를 보고 닫은 뒤 월요일 0시) 낡은 주가 그대로 그려지고 재조회마저
            // 그 주로 나가지 않도록, 여는 순간 이번 주로 맞춘다(토큰 순위판 syncTokenBoardMonthToCurrent 과 같은 근거).
            syncLeagueWeekToCurrent()
            loadLeaderboard()
        }
    }

    /// 리그 페이지를 닫는 경로(뒤로 버튼·토글 끄기). 토큰 순위판과 같은 규약으로 **보던 주를 이번 주로 되돌린다** —
    /// 다음에 열 때 늘 이번 주부터 보이게. (다른 패널을 여는 쪽들은 `isLeaderboardVisible = false` 만 내리는데,
    /// 그쪽은 `toggleLeaderboard` 의 여는 갈래가 같은 되돌림을 한 번 더 하므로 과거 주에 갇힐 수 없다.)
    func closeLeaderboard() {
        if isLeaderboardVisible { isLeaderboardVisible = false }
        syncLeagueWeekToCurrent()
    }

    /// 보고 있던 주가 이번 주와 다르면 이번 주로 되돌리고 주별 캐시를 버린다(**리그를 여는·닫는 모든 경로 공용**).
    /// 캐시를 통째로 버리는 이유: 과거 주 표는 주가 넘어가도 그 주의 사실 그대로지만, **이번 주 표만은** 주 경계를
    /// 넘는 순간 '지난주 표'가 된다. 그 한 칸을 골라 버리느니 전부 버리는 편이 틀릴 자리가 없다(다음 조회 1회 비용).
    ///
    /// ★ 이 함수를 지나야 하는 문은 **넷**이다(하나라도 빠지면 그 문으로 들어온 사람은 과거 주에 갇힌다):
    ///   ① 레일 트로피 버튼/토글 — `toggleLeaderboard()` 의 여는 갈래
    ///   ② 뒤로·닫기          — `closeLeaderboard()`
    ///   ③ **팝오버 재오픈**   — `setMenuPresented(true)`  (v0.3.37 배포 차단: 여기가 비어 있었다. 패널을 연 채
    ///                          팝오버만 닫았다 여는 것이 가장 흔한 동선인데, 그 길은 토글을 지나지 않는다.)
    ///   ④ 주 롤오버          — `revertLeagueWeekIfRolledOver()`(30초 주기 갱신·주 이동 진입에서)
    private func syncLeagueWeekToCurrent() {
        // '이번 주' 는 **스토어의 시계**로 잰다(M1 시계 분리 — 표시 전용 displayNow 도, 맨 Date() 도 아니다). 여기가 Date() 면
        // 시계를 주입한 테스트에서 이 함수들만 실제 오늘을 보고 앵커를 되돌려, 고정 시계로 쓴 테스트가 **쓰인 주에만** 초록이다
        // (2026-09-30 실측: V0337 왕복 렌더가 09-28 월요일부터 빨강). 프로덕션 clock 은 Date() 라 동작은 같다.
        let current = TeamLeagueWeekNavigator.currentKey(clock())
        // 기준선은 언제나 되맞춘다 — 되돌릴 것이 없어도(이미 이번 주) 앵커가 낡아 있으면 다음 틱이 헛되돌린다.
        if leagueWeekAnchor != current { leagueWeekAnchor = current }
        guard leagueWeekKey != current else { return }
        leagueWeekKey = current
        leagueWeekCache.removeAll()
        leaderboard = []
        leagueLoading = false
        leagueFailed = false
    }

    /// **주 롤오버 되돌림.** 앱을 켜 둔 채 월요일 0시를 넘기면 보고 있던 '이번 주'가 지난주가 된다 —
    /// 그 순간 화면은 ① 기본 보기가 지난주로 굳고, ② 굳은 표(주 경계 전에 받은 **이번 주 숫자**)가 과거 주 문구를
    /// 달고 "N명 중 M명 참여"라고 적는다. 둘 다 거짓이다.
    ///
    /// `syncLeagueWeekToCurrent` 와 달리 **사용자가 일부러 고른 과거 주는 건드리지 않는다.** 판정은 주 키가 아니라
    /// 앵커로 한다: 키만 보면 ◂ 로 지난주를 펴 둔 사람도 '이번 주가 아님'이라 30초마다 끌려온다.
    /// 앵커가 어긋났다는 것은 **기준선(이번 주) 자체가 옮겨 갔다**는 뜻이고, 그때는 보던 주가 무엇이든
    /// 새 이번 주로 되돌린다 — 캐시에 남은 옛 '이번 주' 표가 다음 ▸ 에서 과거 주인 척 되살아나기 때문이다.
    func revertLeagueWeekIfRolledOver() {
        guard leagueWeekAnchor != TeamLeagueWeekNavigator.currentKey(clock()) else { return }
        syncLeagueWeekToCurrent()
    }

    /// 리그 주 이동(-1 = ◂ 과거 · +1 = ▸ 현재 쪽). 이동 후 그 주를 다시 로드한다.
    /// 이번 주 너머(미래)와 6주 전 너머로는 네비게이터가 클램프하므로, 값이 그대로면 아무 요청도 발사하지 않는다.
    func stepLeagueWeek(by delta: Int) {
        // 옛 서버에서는 과거 주 자체가 없다 — 화살표는 이미 접혀 있지만, 접힘을 지나쳐 불릴 수 있는 유일한 경로
        // (키보드·테스트·재진입)에서도 이번 주를 벗어나지 않게 여기서 한 번 더 막는다.
        guard leagueWeekOffsetSupported else { return }
        // 주가 넘어간 직후의 한 번(주기 갱신보다 화살표가 빠를 수 있다) — 옮기기 전에 기준선부터 새 이번 주로 맞춘다.
        // 안 그러면 ◂ 한 번이 '옛 이번 주 − 1' 로 가고, 곧이어 오는 틱이 그 화면을 다시 끌어당긴다.
        revertLeagueWeekIfRolledOver()
        let next = TeamLeagueWeekNavigator.step(leagueWeekKey, by: delta, now: clock())
        guard next != leagueWeekKey else { return }
        leagueWeekKey = next
        if leagueFailed { leagueFailed = false }
        if let cached = leagueWeekCache[next] {
            // 이미 본 주 — 빈 목록을 거치지 않고 곧바로 그 표를 되돌려 준다(그리고 아래 조회가 갈아 끼운다).
            if leaderboard != cached { leaderboard = cached }
            if leagueLoading { leagueLoading = false }
        } else {
            // 처음 보는 주 — 직전 주 행이 '그 주인 척' 남지 않도록 비우고 "불러오는 중…"으로 시작한다
            // (본문 자리에 동기화 문구를 띄우지 않는다는 규약. 토큰 순위판 stepTokenBoardMonth 와 같다).
            leaderboard = []
            leagueLoading = true
        }
        loadLeaderboard()
    }

    /// 토큰 순위판을 닫는 **유일한** 경로. 뒤로 버튼·토글·다른 패널 열기가 모두 여기를 지나야
    /// 보고 있던 달이 이번 달로 되돌아간다(다음에 열 때 늘 현재 달부터 — 과거 달에 갇히지 않게).
    func closeTokenBoard() {
        if isTokenBoardVisible { isTokenBoardVisible = false }
        syncTokenBoardMonthToCurrent()
    }

    /// 보고 있던 달이 현재 달과 다르면 현재 달로 되돌리고 그 달의 캐시를 비운다(닫기·열기 공용).
    /// 닫기만으로는 부족하다 — 6월에 열었다 닫으면 이 함수가 조기 반환해 아무것도 정리하지 않으므로
    /// (그 시점엔 6월이 곧 현재 달) 앱을 켜 둔 채 7월이 되면 tokenBoardMonth 가 6월에 굳는다.
    /// 그래서 여는 경로도 반드시 여기를 지나야 월 롤오버 후 첫 오픈이 지난달 캐시를 그리지 않는다.
    private func syncTokenBoardMonthToCurrent() {
        guard tokenBoardMonth != TokenUsageMonthKey.current() else { return }
        tokenBoardMonth = TokenUsageMonthKey.current()
        tokenBoard = []
        tokenBoardLoaded = false
        // 날아가 있던 조회는 달이 바뀌어 어차피 버려진다 — 진행중 표시도 함께 내린다.
        tokenBoardLoading = false
        // 팝오버 행의 서버값도 달에 묶인다. 남기면 달이 바뀐 뒤에도 지난달 총합이 행에 굳는다
        // (이 값은 언제나 TokenUsageMonthKey.current() 로만 받는다 — 여기서 버리고 다음 조회가 이번 달로 다시 채운다).
        myTokenRow = nil
        lastMyTokenRowFetchAt = .distantPast
        defaults.removeObject(forKey: Self.myTokenRowKey)
    }

    /// 토큰 사용량 행 액션. AI 토큰 순위 페이지를 토글하고, 여는 순간 보드를 로드한다. 다른 패널과 상호 배타.
    func toggleTokenBoard() {
        guard !isTokenBoardVisible else {
            closeTokenBoard()
            return
        }
        isTokenBoardVisible = true
        isLeaderboardVisible = false
        closeMessagePanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        closePokePanel()
        closeUltraPanelForAnotherScreen()
        closeMissionPanel()
        closeGroupPanel()
        isInsightsPanelVisible = false
        // 앱을 켜 둔 채 달이 바뀐 경우(6월에 보고 닫은 뒤 7월 1일) 지난달 캐시가 그대로 그려지고
        // 재조회마저 지난달로 나가지 않도록, 여는 순간 현재 달로 맞춘다.
        syncTokenBoardMonthToCurrent()
        // 첫 프레임부터 빈 목록 자리에 "불러오는 중…"이 뜨게 한다(월 이동과 같은 규약 — 본문 자리에 동기화 문구 금지).
        if !tokenBoardLoaded { tokenBoardLoading = true }
        loadTokenBoard()
    }

    /// 콕찌르기 페이지를 닫는 **유일한** 경로. 뒤로 버튼·토글·다른 패널 열기가 모두 여기를 지나야
    /// 실패 안내(pokeNotice)가 함께 사라진다. 예전엔 자기 토글의 else 가지에서만 안내를 비워서,
    /// [내 기록]·리그·토큰 보드로 빠져나갔다가 콕찌르기로 되돌아오면 아무 것도 누르지 않은 새 화면에
    /// 낡은 주황 경고줄이 그대로 떴다(회귀 지점).
    func closePokePanel() {
        isPokePanelVisible = false
        pokeNotice = nil
        pokeGroupScope = nil
        // 메시지 결과 문구도 같은 이유로 여기서 죽인다(pokeNotice 주석의 그 회귀 — 나갔다 돌아오면 낡은 줄이 남는다).
        // 수신 큐(receivedMessages)는 **건드리지 않는다**: 그건 패널이 아니라 말풍선의 것이고,
        // 패널을 닫았다고 아직 한 번도 안 뜬 글자를 버리면 take_pokes 가 이미 소비한 그 글자는 영영 사라진다.
        messageNotice = nil
        // 차단·신고 결과 한 줄(팝오버 몫)도 같다 — 이 목록이 그 줄을 보여 주는 자리다(v0.3.34).
        clearBlockReportNotice(on: .message)
        // 반면 '이미 뜬' 마지막 메시지는 여기서 **소비**한다. 이 패널이 그걸 보여주는 유일한 화면이라
        // 닫았다는 것이 곧 "봤다"의 증거다 — 안 지우면 5분 뒤 다시 열었을 때 같은 말이 새 메시지처럼 또 뜬다.
        // (한 번도 안 열어 본 경우는 여기로 오지 않으므로, 나이 만료는 폴링이 따로 맡는다 — expireLastShownMessage.)
        lastShownMessage = nil
    }

    /// 콕찌르기 버튼 액션. 사용자 목록 페이지를 토글하고, 여는 순간 디렉토리를 로드한다. 다른 패널과 상호 배타.
    func togglePokePanel() {
        if isPokePanelVisible {
            closePokePanel()
        } else {
            closeMessagePanel()
            closeFeedbackPanel()
            closeCharacterPanel()
            closeShopPanel()
            isPokePanelVisible = true
            isLeaderboardVisible = false
            closeTokenBoard()
            closeUltraPanelForAnotherScreen()
            closeMissionPanel()
            closeGroupPanel()
            isInsightsPanelVisible = false
            // 레일로 열면 그룹 칩 없이(셋째 판 4-4-6 ② — 칩은 홈 '● N명 근무중 ›'으로 들어올 때만 선다).
            pokeGroupScope = nil
            loadPokeDirectory()
            // 맨 위 '그룹 대화방' 묶음의 마지막 글 · 안 읽은 수(12-01) — 60초 하한이라 자주 열어도 한 번이다. 문이 닫혀 있으면 0건.
            Task { @MainActor in await refreshGroupChatUnreadIfDue() }
            // 패널을 여는 순간 지갑을 한 번 맞춘다. 잔량 배지가 제목 행에 상시 떠 있으므로
            // 낡은 숫자를 그리면 그게 곧 거짓말이다(미션 적립도 이 호출 안에서 일어난다).
            syncUltraWallet(reason: .panelOpen)
        }
    }

    /// 울트라 패널을 **연다**(토글이 아니다 — 진입점이 둘이라 토글은 배지 두 번 탭에서 엉킨다).
    ///
    /// ★ blocker UI-2: origin 이 `.poke` 여도 **closePokePanel() 을 부르지 않는다.** 그 함수는
    ///   lastShownMessage / pokeNotice / messageNotice 를 죽이는데(그쪽 주석: "닫았다는 것이 곧 봤다의 증거다"),
    ///   **배지를 탭한 것은 '봤다'가 아니다.** take_pokes 는 서버 원자 소비라 그렇게 지운 3글자는 복구 불가다.
    ///   그래서 여기서는 `isPokePanelVisible = false` 한 줄만 내린다.
    func openUltraPanel(from origin: UltraPanelOrigin) {
        ultraPanelOrigin = origin
        closeMessagePanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        if origin == .poke {
            isPokePanelVisible = false
        }
        isUltraPanelVisible = true
        isLeaderboardVisible = false
        closeTokenBoard()
        closeMissionPanel()
        closeGroupPanel()
        isInsightsPanelVisible = false
        syncUltraWallet(reason: .panelOpen)
    }

    /// 울트라 패널을 닫는 **유일한** 경로. 다른 패널을 여는 자리도 전부 여기를 지난다(상호 배타 양방향).
    func closeUltraPanel() {
        guard isUltraPanelVisible else {
            // 이미 닫혀 있으면 origin 도 건드리지 않는다 — 다른 패널 토글이 부를 때 진입 맥락을 지우면
            // 콕찌르기에서 들어와 있던 사용자의 [뒤로]가 엉뚱한 곳으로 간다.
            return
        }
        isUltraPanelVisible = false
        // 안내줄(`missionNotice`)은 **여기서 지우지 않는다**(v0.3.56) — 그 줄은 미션 화면의 것이 됐다(`closeMissionPanel`).
        // 여기서 지우면 울트라 화면만 잠깐 열었다 닫은 사람은 미션 화면에서 그 줄을 영영 못 본다.
        if ultraPanelOrigin == .poke {
            // togglePokePanel 이 아니라 직접 세운다 — 그 토글은 열려 있으면 closePokePanel 을 타서
            // 위 blocker UI-2 의 부작용(안 본 메시지 소비)을 **두 번째로** 일으킨다.
            isPokePanelVisible = true
            loadPokeDirectory()
        }
        ultraPanelOrigin = .home
    }

    /// **다른 화면으로 건너가는 길**에서 울트라 화면을 닫는다(v0.3.56 검토 수리). 다른 패널을 여는 문은 전부 이것을 부르고,
    /// `closeUltraPanel()` 을 직접 부르는 자리는 울트라 화면의 [뒤로] 하나만 남는다.
    ///
    /// 왜 따로 있나: `closeUltraPanel()` 은 [뒤로]의 규약대로 진입 맥락이 `.poke`(콕찌르기 제목의 잔량 배지)면 콕찌르기를
    /// **되살린다**. 그런데 리그 · 토큰판 · 내 기록 · 상점 · 캐릭터 문은 콕찌르기를 먼저 내린 **뒤에** 울트라를 닫아서, 되살아난
    /// 콕찌르기가 새 화면과 함께 섰다(깃발 둘 — 리뷰 실측: [콕찌르기, 상점] · [리그, 콕찌르기] …). 디스패치에서 콕찌르기가
    /// 내 기록 · 상점 · 캐릭터보다 앞이라 **누른 화면이 안 보였다**(0.3.55 부터 있던 결함). 울트라 화면이 잔량만 말하게 되면서
    /// (캡션 "상점에서 루비로 사요") 다음 손이 [상점]이라 더 자주 밟힌다. 그래서 건너갈 때는 진입 맥락을 홈으로 접고 닫는다 —
    /// 되살림도, 곧 버려질 콕찌르기 목록 조회도 안 일어난다. 줄 순서에 기대던 문(제보 · 1:1 대화 — 울트라를 닫은 **뒤에**
    /// 콕찌르기를 내려 결과는 깃발 하나였다)도 같은 문을 쓴다: 순서가 뜻이던 자리를 순서와 무관하게 만든다.
    func closeUltraPanelForAnotherScreen() {
        if isUltraPanelVisible { ultraPanelOrigin = .home }
        closeUltraPanel()
    }

    /// 레일 [미션] 칸 액션(v0.3.56). 미션 화면을 토글하고, **여는 순간 지갑을 한 번 맞춘다** — 3시간 줄의 랩 진행은
    /// 지갑 sync 가, 이번 주 근무 줄은 그 박자에 얹힌 주간 조회가 채운다(`syncUltraWallet` 한 번이 둘 다 부른다 —
    /// 주간 쪽은 1분 창이 막는다). 울트라 화면을 열 때와 같은 이유다: 낡은 숫자를 그리지 않는다.
    ///
    /// 다른 패널 **전부와 양방향 배타**다. 순서가 뜻이다: `closeMessagePanel()` 이 맨 앞이고(origin 이 .poke 면 목록을
    /// 되살린다), 울트라는 되살림 없이 닫는다(`closeUltraPanelForAnotherScreen`).
    func toggleMissionPanel() {
        if isMissionPanelVisible {
            closeMissionPanel()
            return
        }
        closeMessagePanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        isLeaderboardVisible = false
        closeTokenBoard()
        closePokePanel()
        // 콕찌르기 배지로 울트라 화면에 들어와 있던 사람이 [미션]을 누르면, `closeUltraPanel()` 은 [뒤로]의 규약대로
        // 콕찌르기를 **되살린다** — 미션과 콕찌르기가 함께 서고 화면은 콕찌르기가 이긴다(디스패치 순서). 건너가는 문은
        // 진입 맥락을 홈으로 접고 닫는다(되살림 · 목록 조회 둘 다 안 일어난다 — 다른 문들도 같은 함수를 쓴다).
        closeUltraPanelForAnotherScreen()
        closeGroupPanel()
        isInsightsPanelVisible = false
        isMissionPanelVisible = true
        // 이 sync 가 도전 미션(v0.3.58)도 함께 묻는다 — 미션 화면이 떠 있는 `.panelOpen` 이라서다(`achievementsReason(forWallet:)`).
        syncUltraWallet(reason: .panelOpen)
    }

    /// 미션 화면을 닫는 **유일한** 경로(멱등). [뒤로]·레일 재탭·다른 패널을 여는 자리가 전부 여기를 지난다.
    /// 돌아갈 곳은 언제나 홈이다 — 들어오는 문이 레일 한 곳뿐이라 origin 을 물을 이유가 없다(제보·상점과 같은 규약).
    ///
    /// 안내줄(`missionNotice`)은 **이 화면을 떠날 때** 지운다(예전 울트라 화면의 규약을 그대로 옮겼다). 화면을 안 연
    /// 동안 들어온 안내는 남는다 — 다음에 이 화면을 열면 그 줄이 기다리고 있다.
    func closeMissionPanel() {
        guard isMissionPanelVisible else { return }
        isMissionPanelVisible = false
        missionNotice = nil
        // 받기 연출(v0.3.58)도 이 화면의 것이다 — 다시 열 때 지난 "+50"이 또 뜨지 않게. 실패 문장도 같다.
        clearMissionClaimBursts()
        clearMissionClaimFailures()
    }

    /// 개인 기록 버튼 액션. 내 근무 리듬/지난주 회고 페이지를 토글하고, 여는 순간 세션을 로드한다. 다른 패널과 상호 배타.
    func toggleInsightsPanel() {
        isInsightsPanelVisible.toggle()
        if isInsightsPanelVisible {
            closeMessagePanel()
            closeFeedbackPanel()
            closeCharacterPanel()
            closeShopPanel()
            isLeaderboardVisible = false
            closeTokenBoard()
            closePokePanel()
            closeUltraPanelForAnotherScreen()
            closeMissionPanel()
            closeGroupPanel()
            // 근무 리듬은 열 때마다 이번 주부터 보여 준다(대표 결정: "매주 실시간 쌓이고 있는게 보이게끔").
            if rhythmWeekOffset != 0 { rhythmWeekOffset = 0 }
            // 배너 소비 판정은 evaluateRetroBanner 한 곳에만 둔다 — 예전엔 여기서 markRetroBannerSeen() 을
            // 무조건 불러, 아직 회고를 못 받은 상태(첫 조회 실패·오프라인)에서 패널을 열기만 해도 이번 주 키가
            // 소진돼 뒤늦게 회고가 도착해도 그 주 내내 배너가 뜨지 않았다(회귀 지점). 패널이 열려 있으므로
            // evaluateRetroBanner 는 '회고가 있을 때만 소비, 없으면 배너만 내림' 규약을 그대로 적용한다.
            evaluateRetroBanner()
            loadInsights()
        }
    }

    /// 캐릭터 선택 패널을 닫는 **유일한** 경로(멱등). [뒤로]와 다른 패널을 여는 자리들이 전부 여기를 지난다.
    ///
    /// 닫으면서 지울 상태가 없다 — 이 패널이 나르는 값은 UserDefaults 에 사는 선택 하나뿐이라
    /// (`CharacterSelection`), 화면을 닫는 것과 고른 것이 서로에게 아무 영향도 주지 않는다.
    func closeCharacterPanel() {
        guard isCharacterPanelVisible else { return }
        isCharacterPanelVisible = false
    }

    /// 상점 패널을 닫는 **유일한** 경로(멱등). 안내 문구는 닫으면서 지운다 — 다음에 열었을 때
    /// 지난번 구매 결과가 남아 있으면 방금 무슨 일이 일어난 것처럼 읽힌다.
    func closeShopPanel() {
        guard isShopPanelVisible else { return }
        isShopPanelVisible = false
        shopNotice = nil
        // 셋째 판: 고른 칸 · 방금 산 것 · 연 문은 이 한 번의 상점 몫이다 — 다시 열면 고르기 전 화면(판 없음)부터.
        shopSelection = nil
        shopPickedCharacterID = nil
        shopJustBoughtID = nil
        shopBoughtThisVisit = []
        shopUltraQuantity = 1
        shopUltraBoughtCount = nil
        shopOrigin = .home
        // 확성기 작성기는 상점 패널 안에 산다 — 패널을 닫으면 같이 접는다(쓰던 글은 남는다).
        megaphone.close()
        // 지난 확성기 페이지(2026-11-11)도 상점 자리에 선다 — 같이 닫는다(받아 둔 줄은 남는다).
        closeMegaphoneFeed()
        // 루비 내역(0.4.4)도 상점 자리에 선다 — 같이 닫는다.
        closeRubyLedger()
        // 뽑기 패널(v0.3.54)도 상점 안에 산다. 결과는 남긴다(다시 열면 방금 무엇이 나왔는지 보인다).
        closeGachaPanel()
    }

    /// 헤더 루비 칩 액션. 상점을 토글하고, 여는 순간 다른 패널을 전부 내린다(캐릭터 패널과 같은 규약).
    ///
    /// **여는 순간 서버를 한 번 읽는다** — 가격·보유·잔량은 다른 기기에서도 바뀌므로 캐시만 믿으면
    /// "산 게 안 산 걸로 보이는" 화면이 된다. 캐릭터 패널이 네트워크를 안 타는 것과 갈리는 지점이다.
    func toggleShopPanel() {
        if isShopPanelVisible {
            closeShopPanel()
            return
        }
        // 상호 배타. **closeMessagePanel() 이 맨 앞**이어야 한다(toggleCharacterPanel 의 그 이유와 같다).
        closeMessagePanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        isShopPanelVisible = true
        // 상점은 언제나 상점 첫 화면으로 열린다 — 지난 확성기 페이지(2026-11-11) · 루비 내역(0.4.4)이 남아 있으면 내린다.
        closeMegaphoneFeed()
        closeRubyLedger()
        isGachaScreenInPopover = false
        isLeaderboardVisible = false
        closeTokenBoard()
        closePokePanel()
        closeUltraPanelForAnotherScreen()
        closeMissionPanel()
        closeGroupPanel()
        isInsightsPanelVisible = false
        loadShopState()
        // 오목알 스킨 상태(v0.3.81)도 상점 진입에 묻는다 — 가짐 · 낌 · 값은 다른 기기에서도 바뀐다.
        loadOmokSkins()
        // 확성기 카드의 가격(💎50)도 서버가 말한다 — 작성기를 열기 전부터 보이게 같이 읽는다(v0.3.51).
        prefetchMegaphoneInfo()
        // 생일 선물(v0.3.66)도 상점 진입에 묻는다 — 잠긴 케이크 칸을 본 사람이 받을 선물이 있으면 축하 창 · 다시 열기 카드가 선다.
        refreshCakeGift(reason: .shop)
    }

    /// 헤더 마스코트 버튼 액션. 캐릭터 선택 패널을 토글하고, 여는 순간 다른 패널을 전부 내린다.
    ///
    /// **v0.3.17 에서 로드가 생겼다.** 예전에는 "이 패널이 여는 순간 네트워크로 나가는 요청은 하나도
    /// 없다"가 맞았다 — 카탈로그는 번들 캐시이고 선택은 로컬 UserDefaults 뿐이었으니까. 이제 카드에
    /// **소유 여부**가 얹히는데 그것을 아는 쪽은 서버뿐이라, 안 읽으면 `shopLoaded == false` 가 되어
    /// 게이트가 통째로 열린 채(= 전부 고를 수 있는 채) 그려진다. 잠금은 **서버가 말해 준 뒤에만** 건다.
    func toggleCharacterPanel() {
        if isCharacterPanelVisible {
            closeCharacterPanel()
            closeShopPanel()
            return
        }
        // 상호 배타. **closeMessagePanel() 이 맨 앞**이어야 한다 — 그 함수는 origin 이 .poke 면 콕찌르기
        // 목록을 되살리므로, 뒤에 두면 되살아난 목록이 이 패널과 함께 남는다(toggleLeaderboard 의 그 주석).
        closeMessagePanel()
        closeFeedbackPanel()
        closeShopPanel()
        isCharacterPanelVisible = true
        isLeaderboardVisible = false
        closeTokenBoard()
        closePokePanel()
        closeUltraPanelForAnotherScreen()
        closeMissionPanel()
        closeGroupPanel()
        isInsightsPanelVisible = false
        loadShopState()
    }

    /// 회고 배너 [보기] 전용 진입점. 토글이 아니라 **열기**다 — 이미 개인 기록 패널을 보고 있는데 배너를 누르면
    /// 토글이 패널을 닫아 버려(팀 목록으로 되돌아감) 배너가 약속한 동작과 정반대가 된다.
    func openInsightsPanel() {
        guard !isInsightsPanelVisible else {
            markRetroBannerSeen()
            return
        }
        toggleInsightsPanel()
    }

    // MARK: - 제보 답장 알림 배너 (v0.3.14)
    //
    // 사용자 요구(원문): "본인이 보낸 제보에 답장이 오면, 예시로 지난주 근무기록 알림으로 보여주는것처럼.
    // 위에 알림으로 알려줄 수 있으면 좋을듯" — 그래서 회고 배너를 **그대로 베낀다**. 사용자가 지목한
    // 기준이 그것이고, 이미 아는 화면과 같은 모양이어야 무엇을 눌러야 할지 배울 필요가 없다.

    /// 이 계정이 '어디까지 본 답장인지' 적어 두는 UserDefaults 키의 앞자리(계정별 접미사가 붙는다).
    static let feedbackReplySeenAtKey = "check.feedback.replySeenAt"

    /// 위 키에 오가는 시각 표기(ISO8601, 소수초 포함).
    ///
    /// 소수초를 **버리지 않는 이유**: 서버 `admin_note_at` 은 이 표의 규약대로 `clock_timestamp()` 라
    /// 소수초가 붙는다. 초 단위로 깎아 적으면 같은 초 안에 도착한 다음 답장이 '이미 본 시각'과 같은 값이 돼
    /// `latest <= seen` 에 걸리고, 그 답장은 영영 안 뜬다.
    static let feedbackReplyStamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// 이 계정의 '답장 봤음' 키. 회고의 `retroBannerShownWeekKeyForCurrentUser` 와 같은 모양이고 근거도 같다 —
    /// 전역 키 하나면 같은 맥에서 A 가 답장을 확인한 뒤 B 로 로그인했을 때 B 의 답장 알림이 통째로 묻힌다
    /// (로그아웃은 이 기록을 지우지 않는다. 지우면 반대로 A 가 본 답장을 또 본다).
    /// 세션이 없으면 앞자리를 그대로 쓴다 — 그 상태에선 물어볼 답장 자체가 없다.
    var feedbackReplySeenKeyForCurrentUser: String {
        guard let userID = session?.userID, !userID.isEmpty else { return Self.feedbackReplySeenAtKey }
        return "\(Self.feedbackReplySeenAtKey).\(userID)"
    }

    /// 내 제보에 달린 마지막 답장 시각을 한 번 묻고 배너를 판정한다(Task 발사).
    /// 부르는 자리는 **팝오버를 여는 순간 하나뿐**이다(`setMenuPresented`) — 위 훅 주석의 규약 그대로다.
    func refreshFeedbackReplyBadge() {
        guard session != nil else { return }
        let generation = sessionGeneration
        Task { @MainActor in await performRefreshFeedbackReplyBadge(generation: generation) }
    }

    /// 조회 본체. 실패는 **조용히** 넘긴다 — 배너 하나 때문에 화면에 실패 문구를 띄우지 않는다.
    ///
    /// 특히 서버 RPC 배포 전(PGRST202 → `.databaseSchemaMissing`)이 그렇다. 브루 배포가 db push 보다
    /// 앞선 창에서는 이 함수가 **없는 것이 정상**이고, 그동안은 배너가 그냥 안 뜨면 된다
    /// (제보 목록 조회가 세운 관례 — 서버를 기다리는 며칠 동안 모두가 빨간 화면을 보게 하지 않는다).
    func performRefreshFeedbackReplyBadge(generation: Int) async {
        guard session != nil else { return }
        do {
            let latest = try await withSessionRetry { activeSession in
                try await service.fetchFeedbackReplyLatest(accessToken: activeSession.accessToken)
            }
            guard generation == sessionGeneration else { return }
            feedbackReplyLatestAt = latest
        } catch {
            // 취소·스키마 부재·5xx 전부 조용히. 서 있던 배너는 **내리지 않는다** — 못 물어봤다는 사실이
            // "답장이 없다"는 답은 아니다. 다음에 창을 열면 다시 묻는다.
            return
        }
        evaluateFeedbackReplyBanner()
    }

    /// 배너를 세울지 판정한다. 서버가 준 마지막 답장 시각이 이 계정이 '봤다'고 적어 둔 시각보다
    /// **새로울 때만** 세운다(같거나 오래됐으면 이미 본 답장이다).
    func evaluateFeedbackReplyBanner() {
        // 제보 패널을 이미 보고 있으면 배너를 세우지 않는다 — 답장 판이 그 화면 안에 이미 그려져 있어
        // 중복이고, 배너가 겹치면 팝오버 높이만 밀어 올린다(회고가 개인 기록 패널에서 하는 것과 같다).
        // 대신 **본 것으로 친다**: 답장을 읽고 있는 사람에게 창을 닫았다 열 때마다 "답장이 왔어요"를
        // 다시 띄우는 쪽이 훨씬 이상하다.
        guard !isFeedbackPanelVisible else {
            markFeedbackReplyBannerSeen()
            return
        }
        guard let latest = feedbackReplyLatestAt else {
            if showsFeedbackReplyBanner { showsFeedbackReplyBanner = false }
            return
        }
        if let seenText = defaults.string(forKey: feedbackReplySeenKeyForCurrentUser),
           let seen = Self.feedbackReplyStamp.date(from: seenText),
           latest <= seen {
            // 이미 본 답장이다. 떠 있던 배너까지 걷어내는 이유: 이 판정은 방금 끝난 조회의 결과라,
            // '새 답장 없음'인데 화면에 선 안내는 그 순간 거짓이 된다.
            if showsFeedbackReplyBanner { showsFeedbackReplyBanner = false }
            return
        }
        if !showsFeedbackReplyBanner { showsFeedbackReplyBanner = true }
    }

    /// 답장 배너를 '봤음'으로 적고 내린다(배너 X · 제보 패널 진입의 공통 경로).
    ///
    /// 적는 값은 **서버가 준 마지막 답장 시각**이지 `Date()` 가 아니다. 지금 시각을 적으면 이 맥의 시계가
    /// 서버보다 앞선 만큼 "미래까지 봤다"고 선언하는 셈이라 그 사이에 도착한 답장이 영영 안 뜨고,
    /// 반대로 뒤처져 있으면 같은 답장이 계속 뜬다. 아는 시각이 없으면 적을 것도 없다 — 배너만 내리고
    /// 다음 조회가 판정을 다시 한다.
    func markFeedbackReplyBannerSeen() {
        if let latest = feedbackReplyLatestAt {
            defaults.set(Self.feedbackReplyStamp.string(from: latest), forKey: feedbackReplySeenKeyForCurrentUser)
        }
        if showsFeedbackReplyBanner { showsFeedbackReplyBanner = false }
    }

    func startTimer() {
        guard tickerTask == nil else { return }
        tickerTask?.cancel()
        tickerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                // 주기는 매 반복 앞에서 다시 정한다: 팝오버가 열려 있으면 1초, 닫힌 지 1분이 지나면 분 경계·다음 마감 중
                // 이른 쪽(1…60초). 표시값은 wall-clock(clock()) 파생이라 주기가 얼마든 누적 오차가 없다 — tolerance 로
                // 웨이크업을 병합해도 안전하다(마감은 ceil 로 잡아 tolerance 만큼 늦어져도 마감을 지난 뒤 깨운다).
                guard let delay = self?.armNextTickDelay() else { return }
                try? await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(200))
                // 스토어가 해제됐으면 루프를 빠져나간다 — weak self 라 tick 는 no-op 이 되지만 루프 자체는 계속
                // 돌아 좀비가 되므로 self 소멸 시 명시적으로 탈출한다. 취소(감속 해제의 재시작)도 여기서 끝낸다 —
                // 옛 루프가 마지막 틱을 한 번 더 쏘면 새 루프와 겹친다.
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    func stopTimerIfIdle() {
        // 내가 근무중이면 티커를 항상 유지한다(12h 확인/마일스톤/라벨 갱신). 팀원 초침만 필요한 경우는
        // 팝오버가 열려 있을 때만 티커를 돌린다 — 숨김 상태에선 매초 재평가가 낭비이므로 정지한다.
        // 사람 프로필 카드가 떠 있어도 돌린다 — 다른 그룹 기준 카드는 고른 그룹에 근무 중인 사람이 없어도 근무 줄 · 오늘 · 이번 주 ·
        // '연결 끊김'이 시계를 따라야 한다(12-06 검토 S-2). 카드를 열고 닫는 자리가 이 함수를 다시 부른다.
        guard startedAt == nil,
              !(isMenuPresented && (teamMembers.contains(where: { $0.status == .working }) || personProfile != nil)) else {
            startTimer()
            return
        }
        tickerTask?.cancel()
        tickerTask = nil
        // 티커가 서면 감속 장부도 접는다 — 다음 근무의 '팝오버 닫힌 1분' 유예는 처음부터 다시 센다.
        displayIdleSince = nil
        currentTickDelay = 1
    }

    // MARK: - 티커 감속 (v0.2.38 M1 덤)

    /// 초 표시 화면(열린 팝오버)이 없어진 뒤 이 시간(초)이 지나면 티커를 감속한다.
    ///
    /// v0.2.43: 3600 → 60. 감속은 보이는 값에 영향이 없다 — 메뉴바 제목·캐릭터 라벨이 시:분이라 초를 보이는 표면이
    /// 팝오버뿐이고, 팝오버를 열면 `restoreTickerCadenceIfSlowed` 가 즉시 1초로 되돌린다. 그래서 긴 유예의 이유가 없고,
    /// 1분은 팝오버를 여닫는 짧은 흔들림에 티커 태스크를 재생성하지 않기 위한 최소 디바운스다(배터리 3번).
    static let tickerSlowdownAfterSeconds: TimeInterval = 60
    /// 감속 주기(초). 두 상시 표면이 분 단위(HH:MM)라 사용자가 보는 것은 바뀌지 않는다 — 분 경계에 정렬해 깨운다.
    static let slowTickIntervalSeconds: TimeInterval = 60

    /// 초 표시 화면이 없어진 시각(= 팝오버가 닫힌 채로 흐른 시작점). 티커가 매 틱 갱신하고, 팝오버가 열리면 nil.
    @ObservationIgnored var displayIdleSince: Date?
    /// 티커가 마지막으로 정한 주기(초). 1 = 평소, 그 밖 = 감속 중(분 경계 정렬로 1…60). 관찰 대상 아님.
    @ObservationIgnored var currentTickDelay: TimeInterval = 1

    /// 오버레이 시계가 보이는가(= 틱마다 overlayNow 를 대입할 이유가 있는가). 패널 자체의 표시 판정(CheckOverlayWindow)은
    /// 여기서 모른다 — 스토어가 아는 두 사실(토글·근무 중)만으로 판정한다. 그 둘이 참인데 패널이 다른 이유로 숨어 있는
    /// 창(전체화면 등)은 짧고, 그동안의 비용은 예전과 같다.
    /// v0.2.43 부터 이 값은 **감속 판정에 들어가지 않는다** — 캐릭터 라벨이 시:분이라 초를 보일 이유가 없고, 60초 틱에서도
    /// 매 틱 대입되므로 분이 바뀌는 순간 라벨이 바뀐다(secondsSurfaceVisible 참조).
    var overlayClockIsShowing: Bool { isOverlayEnabled && startedAt != nil }

    /// **초를 보여 주는 표면이 지금 보이는가.** 시:분 시계(메뉴바 제목·캐릭터 라벨) 체제에서 초가 흐르는 곳은 열린
    /// 팝오버 하나뿐이다 — 오늘 시계(`MenuBarStatusFormatter.duration`, MM:SS)와 콕찌르기 쿨타임 카운트다운이 거기 있다.
    /// 감속의 유일한 게이트다(nextTickDelay). 오버레이는 들어가지 않는다(overlayClockIsShowing 주석).
    var secondsSurfaceVisible: Bool { isMenuPresented }

    /// 다음 틱까지 잘 시간(초). 티커 루프가 매 반복 앞에서 부른다(currentTickDelay 장부 갱신 포함).
    func armNextTickDelay() -> TimeInterval {
        let delay = nextTickDelay(now: clock())
        currentTickDelay = delay
        return delay
    }

    /// 감속 판정 + 분 경계 정렬 + 마감 정밀 깨움. 순수 함수(장부는 건드리지 않는다) — 테스트가 직접 부른다.
    ///
    /// 감속 조건 둘(전부 참일 때만 60초 이하):
    ///  1. 근무 중(티커가 도는 이유가 근무일 때만 — 팀원 초침 때문에 도는 티커는 팝오버가 열려 있어 애초에 제외),
    ///  2. 초 표시 화면(열린 팝오버)이 없어진 지 **1분 넘게** 지났다(displayIdleSince).
    /// 종전 조건 "오버레이 시계 안 보임 · 메뉴바 라벨이 분 단위 · 1시간 유예"는 v0.2.43 에 사라졌다 — 두 상시 표면이
    /// 시:분이 되면서 초를 보이는 곳이 팝오버뿐이라, 캐릭터를 켠 사람도 근무 첫 1분부터 감속한다(배터리 3번).
    ///
    /// 감속 시 지연 = min(분 경계까지, 다음 마감까지), [1, 60] 클램프:
    ///  · 분 경계: `60 − today % 60` — HH:MM 이 실제 분 넘김보다 늦게 바뀌지 않게(정렬 뒤로는 60초 간격).
    ///  · 마감: 마일스톤(1h/4h/랩)·부재 마감·장기근무 확인/마감·유예형 배너 만료 중 가장 이른 것(nextTickDeadline).
    ///    분 경계보다 앞서면 **그 시각에** 깨워 판정한다 — 감속이 늦춰도 되는 것은 판정 시점뿐이지 사건 시각이 아니다.
    ///    마감 계산은 evaluate* 가 쓰는 같은 가드·같은 상수에서 나온다(awayCloseSchedule · longSessionPhase ·
    ///    nextMilestoneDeadline). 이미 지난 마감(≤ now)은 1 — 다음 틱이 곧바로 판정한다.
    /// 근무 기록 정확성은 주기와 무관하다: 시각은 항상 clock() 이고 todayDuration(at:)·자동 마감 시각은 관측 시각이
    /// 아니라 사건 시각(마지막 입력·12시간 앵커)에서 계산된다.
    func nextTickDelay(now: Date) -> TimeInterval {
        guard startedAt != nil, !secondsSurfaceVisible,
              let since = displayIdleSince,
              now.timeIntervalSince(since) >= Self.tickerSlowdownAfterSeconds
        else { return 1 }
        return slowTickDelay(now: now)
    }

    /// 감속 중 다음 틱까지의 지연(초) — 분 경계와 다음 마감 중 이른 쪽, [1, 60] 클램프. nextTickDelay 의 게이트를 지난 뒤에만 뜻이 있다.
    func slowTickDelay(now: Date) -> TimeInterval {
        let today = todayDuration(at: now)
        let minuteBoundary = Self.slowTickIntervalSeconds - TimeInterval(today % 60)
        guard let deadline = nextTickDeadline(now: now) else { return minuteBoundary }
        let remaining = deadline.timeIntervalSince(now)
        // 이미 지난(또는 정각인) 마감은 다음 틱에서 곧바로 판정한다 — evaluate* 의 부등호가 `>` 라 정각에는 발화하지
        // 않으므로 1초 뒤 틱이 그것을 발화시킨다. 아직 남았으면 올림해 마감을 **지나서** 깨운다.
        guard remaining > 0 else { return 1 }
        return min(minuteBoundary, max(1, ceil(remaining)))
    }

    /// 감속 틱이 놓치면 안 되는 **가장 이른 마감**. 후보가 하나도 없으면 nil(분 경계만 본다).
    func nextTickDeadline(now: Date) -> Date? {
        [nextMilestoneDeadline(now: now), awayCloseDeadline(), longSessionDeadline()]
            .compactMap { $0 }
            .min()
    }

    /// 다음 마일스톤 시각. 후보는 evaluateTimeMilestones 가 보는 발화 지점 그대로다 — 1시간·4시간, 그리고 다음 랩 경계
    /// `(today / missionWorkSeconds + 1) · missionWorkSeconds`(목표가 양수일 때). 오늘 누적을 넘긴 것만 남기고 가장 이른 것.
    /// 서버 목표가 60의 배수가 아니면(예: 10,000초) 랩 경계가 분 경계 사이에 오므로 이 후보가 실제로 분 경계를 앞선다.
    func nextMilestoneDeadline(now: Date) -> Date? {
        guard startedAt != nil else { return nil }
        let today = todayDuration(at: now)
        var candidates = [Self.milestoneHourOneSeconds, Self.milestoneHourFourSeconds]
        if missionWorkSeconds > 0 {
            candidates.append((today / missionWorkSeconds + 1) * missionWorkSeconds)
        }
        guard let next = candidates.filter({ $0 > today }).min() else { return nil }
        return now.addingTimeInterval(TimeInterval(next - today))
    }
    /// evaluateTimeMilestones 의 1시간/4시간 발화 임계(초). 여기 한 곳에서 두 소비자(판정·깨움)가 같은 값을 읽는다.
    static let milestoneHourOneSeconds = 3_600
    static let milestoneHourFourSeconds = 4 * 3_600

    /// 부재 마감 시각 = 마지막 입력 + 서버 임계. evaluateAwaySession 과 **같은 가드**(awayCloseSchedule)를 통과할 때만 값이 있다.
    func awayCloseDeadline() -> Date? {
        guard let schedule = awayCloseSchedule() else { return nil }
        return schedule.lastInput.addingTimeInterval(schedule.threshold)
    }

    /// 장기근무 마감 시각. 확인 배너가 떠 있으면 응답 창 만료, 아니면 앵커 + 12시간 — evaluateLongSession 과 같은 국면(longSessionPhase).
    func longSessionDeadline() -> Date? {
        switch longSessionPhase() {
        case .countingDown(let anchor): return anchor.addingTimeInterval(Self.longSessionThresholdSeconds)
        case .promptOpen(let shownAt): return shownAt.addingTimeInterval(Self.longSessionResponseWindowSeconds)
        case nil: return nil
        }
    }

    /// 초 표시 화면이 다시 생겼다(팝오버 열림). 감속 중이던 티커를 즉시 1초 주기로 되돌린다.
    /// 감속 중이 아니면 티커를 건드리지 않는다 — 재시작은 첫 틱을 1초 미루므로 헛재시작은 초침을 한 번 멈칫하게 한다.
    func restoreTickerCadenceIfSlowed() {
        displayIdleSince = nil
        guard currentTickDelay != 1, tickerTask != nil else { return }
        currentTickDelay = 1
        tickerTask?.cancel()
        tickerTask = nil
        stopTimerIfIdle()
    }

    /// 30초 refresh 루프의 적응형 주기 판정. 근무중/팝오버 열림/미반영 큐가 있으면 빠른 주기(30s)로,
    /// 그 외 유휴에선 느린 주기(300s)로 돈다. 팝오버를 여는 순간의 즉시 refresh(.task)가 감속 지연을 메운다.
    var refreshLoopIsFast: Bool {
        startedAt != nil || isMenuPresented || !pendingItems.isEmpty
    }

    /// 미션 1호(그날 누적 3시간) 목표의 **클라 힌트**. 서버 `mission_work_seconds()` = 10800 과 같은 값이지만
    /// **판정의 출처가 아니다** — 이 숫자는 "이제 서버에 물어볼 만하다"를 정할 뿐이고, 받았는지는 서버가 답한다.
    /// 서버가 목표를 바꾸면 첫 sync 응답의 target_seconds 가 ultraMissionTargetSeconds 를 채워 자가 교정되고,
    /// 그 전에도 5분 주기 `.periodic` sync 가 어차피 잡는다(그래서 이 값이 틀려도 코인이 소실되지 않는다).
    /// 값의 출처는 **하나**다 — 미션 줄의 진행 바 폴백과 같은 상수를 쓴다(둘로 갈리면 화면과 발화가 어긋난다).
    static let missionWorkSecondsHint: Int = MissionProgress.defaultTargetSeconds
    /// 발화 임계. 서버가 말해 준 값이 있으면 그걸 쓰고, 모르면 힌트를 쓴다.
    var missionWorkSeconds: Int { ultraMissionTargetSeconds ?? Self.missionWorkSecondsHint }

    /// refresh 루프의 슬라이스 주기(초). fast 모드는 이 값 1회(기본 30s)를 자고, slow 유휴 모드는 이 값의
    /// 10슬라이스(기본 300s)로 나눠 자며 매 슬라이스마다 fast 전이를 재확인한다. 테스트에서 짧게 줄여 검증한다.
    /// (기본값을 상수에서 파생시킨다 — 이 주기가 곧 하트비트 주기이고, 백스톱 임계가 그 주기를 근거로
    /// 계산되므로 둘이 따로 놀면 임계의 여유분 계산이 조용히 어긋난다.)
    @ObservationIgnored var refreshLoopSliceSeconds: Double = WorkTimerStore.heartbeatIntervalSeconds

    /// 멤버십이 한 번도 확정된 적 없으면 1회 재확정한다(확정됐으면 요청 0건이라 유휴 비용 불변).
    /// 실행 킥(activateStoredSessionOnLaunch)이 오프라인 부팅으로 실패하면 currentTeamID 가 nil 로 남는데,
    /// 그 상태에서는 큐 드레인(performPendingOperation)이 throw 하고 하트비트·넛지도 전부 죽는다.
    /// 팝오버를 한 번도 열지 않는 사용자에게는 refresh 루프가 유일한 회복 경로다.
    func confirmMembershipIfNeeded() async {
        guard session != nil, !membershipConfirmed else { return }
        // 막힌 동안은 쉰다(문지기가 426 으로 막는다 — WorkTimerStoreBootstrap). 풀리면 다음 박자가 확정한다.
        guard !isBlockedForUpdate else { return }
        await confirmMembership()
    }

    func startStatusRefreshLoop() {
        // 수신 찔림 폴링은 refresh 루프와 수명을 같이한다(로그인/활성화 지점에서 함께 시작, 자체 idempotent 가드).
        startPokePolling()
        // 맥 기기 등록(그룹 개편 판 1 §3-1 'macos', 토큰 없음) — 같은 사람은 실행당 한 번, 빌드를 모르면 0건(WorkTimerStoreDeviceRegistration).
        registerMacDeviceIfDue()
        // 초인종도 같은 자리에서 붙는다 — **로그인이 기준이다**(v0.3.30. v0.2.34 의 근무 게이트를 걷었다: 서버가
        // 메시지·오목 신청의 근무 조건을 풀어 근무하지 않는 사람에게도 신호가 온다). take_pokes 소비는 여전히
        // 근무 중 + 이 맥이 주인일 때만이다(realtimeMayConsumePokes).
        // 전송자가 없으면(킬스위치 off·테스트) 이 호출은 아무 일도 하지 않고, 폴링은 위 한 줄 그대로
        // 돈다 — 리얼타임을 통째로 빼도 나머지가 온전히 동작해야 한다는 계약이 이것이다.
        startRealtimeIfPossible()
        // 로그인·실행 직후 안 읽은 메시지 요약을 한 번 받는다(v0.3.30) — 근무 밖에서 쌓인 메시지가 팝오버를 열기 전에도
        // 메뉴바 점으로 뜨는 근거다. 겹치면 뒤따르는 한 번으로 합쳐진다(조인 직후 따라잡기와 몰려도 요청이 불어나지 않는다).
        requestMessageActivityRefresh()
        // 로그인 · 실행 때 저장 세션이 살아난 자리 — 판 1 부트를 바로 묻는다(사람이 바뀌었거나 5분이 됐을 때만, WorkTimerStoreBootstrap).
        requestClientGateRefresh(.signedIn)
        guard refreshTask == nil else { return }
        startRefreshLoopTask(runBodyFirst: false)
    }

    /// refresh 루프 Task 본체. `runBodyFirst` 는 깨움 결합 게이트가 열린 직후 전용이다(v0.2.38 M7) — 첫 반복의 잠을
    /// 건너뛰고 본문부터 돈다(게이트가 미뤄 둔 그 1회 = 단일 tick). 평소 시작은 예전처럼 한 슬라이스를 자고 시작한다.
    /// 본문은 이 안에 그대로 둔다(메서드로 뽑지 않는다) — `self?.reconcileRealtimeWithWorkState()` 배선을 소스 계약
    /// 테스트가 이 모양 그대로 읽는다.
    func startRefreshLoopTask(runBodyFirst: Bool) {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            var skipSleep = runBodyFirst
            while !Task.isCancelled {
                let slice = self?.refreshLoopSliceSeconds ?? 30
                let tolerance = Duration.seconds(slice / 6)
                if skipSleep {
                    // 게이트가 열린 직후: 미뤄 둔 본문을 지금 돈다(잠 없이 1회).
                    skipSleep = false
                } else if self?.refreshLoopIsFast ?? false {
                    // 빠른 주기: 슬라이스 1회(기본 30s)를 잔다.
                    try? await Task.sleep(for: .seconds(slice), tolerance: tolerance)
                } else {
                    // 느린 유휴 주기(기본 300s=슬라이스×10)를 10슬라이스로 쪼갠다. 유휴→근무 전이가 다음 본문까지
                    // 최대 5분 넘게 지연돼 하트비트 신선도(90초)를 어기던 결함을 막는다: 매 슬라이스 후 fast 로
                    // 바뀌었으면 즉시 본문으로 넘어간다(슬라이스 wakeup 은 플래그 확인뿐이라 유휴 비용은 무시 가능).
                    // (예외: work_tick 과부하 백오프 중엔 하트비트가 최대 약 120~150초 간격 — 요청을 늘리지 않으려는 의도다,
                    //  WorkTimerStoreSync `overloadHeartbeatMaxGapSeconds`. 스캐빈저 10분보다 한참 안쪽.)
                    for _ in 0..<10 {
                        try? await Task.sleep(for: .seconds(slice), tolerance: tolerance)
                        if Task.isCancelled { return }
                        // 멤버십 미확정(= 실행 킥이 Wi-Fi 결합 전에 실패)은 유휴 1주기를 기다리지 않는다.
                        // 그동안 팀이 nil 이라 넛지·하트비트·큐 드레인이 전부 죽어 있기 때문이다.
                        // 확정돼 있으면 요청 0건이라 유휴 비용은 그대로고, 회복 상한만 1슬라이스로 내려간다.
                        await self?.confirmMembershipIfNeeded()
                        if self?.refreshLoopIsFast ?? false { break }
                    }
                }
                // 잠에서 깬 반복이 취소된 루프의 것이면 본문을 쏘지 않는다 — 깨움 게이트가 루프를 내리는 순간 만료된
                // 잠이 그대로 본문으로 이어지면 게이트가 막으려던 바로 그 폭주가 된다(M7).
                if Task.isCancelled { return }
                // 옛 판 막기(판 1 §7-2 · 설계 §2-2): 걸쇠를 이 박자에 읽고, 막힌 동안은 본문(대기열 · 하트비트 · 폴링)을 통째로
                // 건너뛴다. 대기열은 버리지 않는다 — 풀리면(서버가 되돌림) 다음 박자가 그대로 내보낸다(WorkTimerStoreBootstrap).
                if self?.holdRefreshLoopForUpdateBlock() == true { continue }
                // 본문 맨 앞이어야 한다: performPendingOperation 은 teamID 가 없으면 throw 하므로,
                // 팀 확정이 큐 드레인보다 앞서야 오프라인에서 쌓인 근무가 **같은 주기에** 재생된다.
                await self?.confirmMembershipIfNeeded()
                await self?.retryPendingSync()
                // v0.2.38 S3: `sendHeartbeatIfWorking → refreshTeamStatus → (되맞춤) → refreshAwayStateIfNeeded` 를
                // work_tick RPC 1건으로 합친다(docs/work-tick.md). 전송만 합치고 의미는 그대로다 — 응답 조각은 그 세
                // 함수가 소비하던 경로로 흘러가고, RPC 를 못 쓰면(함수 없음·실행권 회수·5xx 연속) 같은 틱 안에서 그
                // 세 함수를 같은 순서로 부른다. 되맞춤은 팀 상태와 away 사이 그 자리 그대로라 틱을 둘로 나눠 넘긴다.
                let tick = await self?.workTickIfPossible()
                // 팀 상태가 반영된 **직후**에 링을 근무 게이트에 되맞춘다. 근무 상태는 start()/stop() 말고도
                // 여기서 뒤집힌다: 앱 재시작 복구·다른 맥이 연 세션 흡수·서버가 세션을 닫음.
                // 이 한 줄이 없으면 근무 중 앱을 재시작한 맥은 (start() 를 타지 않으므로) 초인종이 영영
                // 안 붙고, 서버가 세션을 닫아 준 맥은 비근무인 채로 소켓을 계속 들고 있는다.
                self?.reconcileRealtimeWithWorkState()
                // 자리 비움 정책·복원 창(away 조각 반영 또는 폴백 refreshAwayStateIfNeeded). **팀 상태 반영 뒤**여야 한다 —
                // 방금 큐에서 나간 마감 PATCH 가 이미 서버에 반영된 상태로 복원 대상을 묻게 된다.
                // 실패는 삼킨다(정책이 비워져 마감이 멈출 뿐, 팀 폴링은 그대로 산다).
                if let tick { await self?.finishWorkTick(tick) }
                await self?.refreshLeaderboardIfVisible()
                await self?.refreshTokenBoardIfVisible()
                await self?.refreshPokeDirectoryIfVisible()
                // 다른 그룹 기준 사람 프로필 카드가 열려 있으면 그 보드를 60초마다 다시 받는다(덧붙임 M-2).
                self?.refreshPersonProfileBasisIfDue()
                // 내 월간 토큰 사용량을 변경 게이트+60초 스로틀로 서버에 올린다(팀원 보드 최신화). 대부분 게이트에서 즉시 반환.
                // 팝오버가 **열려 있으면** 스캔의 소유자는 뷰 루프(CheckMenuView 의 runRefreshLoop)이므로 여기서는
                // 업로드만 한다. **닫혀 있으면** 그 뷰 루프가 없어 스캔 자체가 돌지 않는다 — 메뉴바를 안 여는 사람은
                // Claude/Codex 를 아무리 써도 서버에 0 으로 남았다(실측: 활동 중인데 이번 달 행이 없는 사람 8명).
                // 그래서 닫힌 동안에는 이쪽이 **근무 중일 때만** 저빈도로 직접 스캔한다.
                // 앱 시작부터 스캔이 돌지 않게 하던 원래 의도는 그 `startedAt != nil` 게이트가 승계한다.
                if self?.isMenuPresented == true {
                    await self?.uploadTokenUsageIfNeeded()
                } else {
                    await self?.refreshTokenUsageInBackgroundIfDue()
                }
                // AI 구독 리밋(v0.3.45). **근무 여부·팝오버와 무관하게** 루프가 도는 동안(= 로그인해 앱이 켜져 있고 맥이 깨어
                // 있는 동안) 매 본문에서 부른다 — 주기(10분)와 5분 하한·429 침묵은 스토어(`AILimitStore.isDue`)가 쥔다.
                // 유휴 본문은 약 5분마다라 실제 읽기는 약 10분마다이고, Claude 의 5분 5회 상한에 한참 못 미친다.
                // ★ 예전 게이트(`isMenuPresented || isWorking`, ~11-19)를 되살리지 마라: 근무 밖에 팝오버를 안 여는 동안
                //   폰 '나' 탭·위젯이 마지막 근무 때 숫자에 멈춰 "27% 이상 · 3시간 전"이 됐다 — 그 숫자를 보는 사람은
                //   맥 앞이 아니라 폰에 있다(대표 결정 2026-11-19 #d_wUQfi8Uo68gx). 잠자기 동안은 루프 자체가 멈춘다.
                // 토큰 축과 **다른 게이트**인 이유: 저쪽은 '남에게 보이는 순위판'이라 수집 설정을 기다리지만(그 주석 참고),
                // 리밋은 본인만 보기(RLS)이고 순위판 RPC 가 그 표를 읽지 않는다(WorkTimerStoreAILimits.swift 머리말).
                // 보기 스위치를 끄면(마스터·제공자) 스토어가 읽기를 통째로 멈춘다 — 끈 사람에게는 이 호출이 아무것도 안 한다.
                await self?.refreshAILimitsIfNeeded()
                // 깨움 게이트가 미뤄 둔 리얼타임 `.didWake` 는 **본문이 끝난 여기**서 넣는다(M7) — 팀 상태 반영·되맞춤 뒤라야
                // 잠자기 정정으로 방금 닫힌 세션에 대고 조인했다가 곧바로 끊는 헛왕복이 없고, 본문의 마지막 요청 뒤라야
                // "폴링 본문 1회 → 조인 1회"가 순서 그대로다. 게이트가 없던 반복에선 no-op.
                self?.flushWakeRejoinIfPending()
            }
        }
    }

    /// 티커 1회분. 루프와 분리해 테스트가 벽시계 없이 직접 부른다(시각은 주입 clock 이 정한다).
    func tick() {
        let now = clock()
        // ★ 시계 3종 분리(M1). 팝오버 시계는 **열려 있을 때만**, 오버레이 시계는 **패널이 보일 때만** 대입한다 —
        //   @Observable 은 대입 자체가 관찰자를 깨우므로, 보이지 않는 표면의 시계를 건드리는 것이 곧 그 표면의
        //   매초 재평가다(닫힌 팝오버의 CheckMenuView 트리는 상주한다). 아래 정책·라벨은 전부 `now`(clock) 로 판정한다.
        if isMenuPresented { displayNow = now }
        // 오버레이 시계는 감속 틱(60초)에서도 매 틱 대입한다 — 시:분 라벨은 분 경계 틱에 맞춰 그 순간 바뀐다.
        if overlayClockIsShowing { overlayNow = now }
        // 감속 장부: 초 표시 화면(열린 팝오버)이 없어진 시각(nextTickDelay 가 1분 유예를 이 값으로 잰다).
        // 오버레이는 보지 않는다 — 캐릭터 라벨이 시:분이라 초를 보일 이유가 없다(secondsSurfaceVisible).
        if !secondsSurfaceVisible {
            if displayIdleSince == nil { displayIdleSince = now }
        } else if displayIdleSince != nil {
            displayIdleSince = nil
        }
        // 집중 모드 1단 만료 확인(v0.2.51). 꺼져 있으면 첫 가드에서 곧바로 빠진다(defaults 도 안 읽는다 — 매 틱 불린다).
        // 이 틱은 비근무 + 팝오버 닫힘이면 멈추므로 이것만으로는 부족하다 — 수신 폴링(localExpiryTick)이 그 공백을 메운다.
        // 팝오버가 열려 있으면 1초 틱이라, 버튼의 "곧 해제"가 끝나는 그 초에 해제 요청이 나간다.
        evaluateFocusStageExpiry(now: now)
        // 자정을 넘겼으면 어제 스탬프의 누적을 0으로 리셋하고 스탬프를 오늘로 갱신한다(하우스키핑). 표시/마일스톤은
        // todayDuration 의 자정 클리핑이 이미 막지만, 누적 원장 자체도 새 날에 맞춘다(이후 refresh 가 서버값 복원).
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: now)
        if accumulatedDayStart < dayStart {
            accumulatedSeconds = 0
            accumulatedDayStart = dayStart
        }
        // snapshot 은 재대입하지 않는다 — 라벨/오버레이/헤더 전체 무효화를 막는다. 라이브 초는 todayDuration
        // (잎 뷰)과 menuBarTitle 파생값으로 흐르고, 여기선 정책 평가와 라벨 문자열만 갱신한다.
        if startedAt != nil {
            // away 를 **먼저** 본다: 더 이른 시각으로 마감하고(사람이 마지막으로 있었던 시각) 복원 가능한
            // 사유를 남기기 때문이다. 순서를 뒤집으면 12시간 미확인 마감이 먼저 발화해 같은 부재가
            // long_session 으로 기록되고, 그 사유는 복원 대상이 아니라 그 시간이 영구 소실된다.
            evaluateAwaySession(now: now)
            evaluateLongSession(now: now)
            evaluateTimeMilestones(now: now)
            refreshMenuBarTitle(now: now)
        }
    }

    /// 메뉴바 라벨 문자열을 현재 상태에서 다시 계산해, 문자열이 실제로 바뀔 때만 대입한다.
    /// (@Observable 은 동일 값 대입도 관찰자를 발화시키므로 != 가드가 무효화 최소화의 핵심이다.)
    /// **팝오버 시계(displayNow)를 읽지 않는다** — 닫힌 팝오버에서 그 시계는 얼어 있고, 이 라벨은 닫혀 있어도 매초
    /// 살아야 한다(M1). now 가 Optional 인 이유는 refreshTimedBanner 와 같다(기본 인자가 self.clock 을 못 읽는다).
    func refreshMenuBarTitle(now: Date? = nil) {
        var derived = snapshot
        if derived.isWorking {
            derived.elapsedSeconds = todayDuration(at: now ?? clock())
        }
        let new = MenuBarStatusFormatter.title(for: derived)
        if menuBarTitle != new {
            menuBarTitle = new
        }
    }

    /// 근무 중 오늘 누적이 1시간/4시간을 넘는 순간 마일스톤 축하를 트리거한다(마일스톤별 1일 1회).
    /// 4시간을 이미 넘긴 채 관측되면 1시간 키는 조용히 소비해 뒤늦게 축하가 터지지 않게 한다.
    func evaluateTimeMilestones(now: Date) {
        guard startedAt != nil else { return }
        // 인자 시각 기준이다(팝오버 시계가 아니라) — 닫힌 팝오버에서도 1h/3h/4h 가 제시각에 발화해야 한다(M1).
        // 임계 상수는 nextMilestoneDeadline(감속 틱의 깨움 시각)과 공유한다 — 여기서 숫자를 다시 쓰면 둘이 갈린다.
        let today = todayDuration(at: now)
        if today >= Self.milestoneHourFourSeconds {
            if milestoneTracker.fireIfNeeded(MilestoneTracker.hourFourKey, now: now) {
                onReactionTrigger?(.milestone)
            }
            _ = milestoneTracker.fireIfNeeded(MilestoneTracker.hourOneKey, now: now)
        } else if today >= Self.milestoneHourOneSeconds {
            if milestoneTracker.fireIfNeeded(MilestoneTracker.hourOneKey, now: now) {
                onReactionTrigger?(.milestone)
            }
        }
        // ★ 3시간 = 미션 1호의 목표다. 이 분기가 **이번 릴리스에 새로 생기는 발화 지점**이고,
        //   이게 없으면 근무만 하고 패널을 한 번도 안 연 사용자는 그날 sync 가 0회라 코인이 영구 소실된다.
        //   축하(onReactionTrigger)를 쏘지 않는 이유: 여기서는 아직 **받았는지 모른다**. 판정은 서버다.
        //   상한에 걸렸을 수도, 이미 받았을 수도 있으므로 연출은 서버가 granted_now 를 준 뒤에만 나간다.
        //   마일스톤 키를 쓰는 것은 **랩당 1회** 스로틀 목적이다(멱등한 RPC 라 두 번 불려도 해는 없지만
        //   무료 플랜에서 15초마다 왕복을 내지 않기 위해).
        //   ★ 미션이 "그날 3시간 1회"에서 "3시간마다 반복 지급(랩)"으로 바뀌었으므로 스로틀 키도
        //     랩 번호를 탄다. 하루 1회 키로는 첫 랩만 즉시 발화하고 랩 2·3·4는 근무 중 5분 주기 sync 가
        //     올 때까지 밀린다 — 받은 순간과 알려 주는 순간이 최대 5분 어긋난다.
        //   missionWorkSeconds 가 0 이하이면 랩을 0으로 접는다. 이 값은 서버가 준 target 에서 오므로
        //   0/음수가 올 여지가 있고, 그대로 나누면 0 나눗셈으로 앱이 죽는다.
        let lap = missionWorkSeconds > 0 ? today / missionWorkSeconds : 0
        if lap >= 1,
           milestoneTracker.fireIfNeeded(MilestoneTracker.ultraLapKey(lap), now: now) {
            syncUltraWallet(reason: .missionCandidate)
        }
    }
}

/// 울트라 패널에 **어디서 들어왔는가**. [뒤로]가 돌아갈 곳을 정하는 유일한 근거다.
/// 홈(메인 목록)에서 들어오면 홈으로, 콕찌르기 제목 행의 잔량 배지에서 들어오면 콕찌르기로 돌아간다.
enum UltraPanelOrigin: Equatable, Sendable {
    case home
    case poke
}

/// 1:1 대화 패널에 들어온 경로. [뒤로]가 돌아갈 곳을 정한다(UltraPanelOrigin 과 같은 모양·같은 이유).
///
/// `.poke` 가 기본값인 이유는 **실제로 그 문 하나뿐이기 때문**이다 — 콕찌르기 목록의 말풍선 버튼.
/// `.overlay` 는 캐릭터 머리 위 도착 말풍선을 누른 경우다: 그때 사용자는 콕찌르기 목록을 보고 있지
/// 않았으므로 [뒤로]가 그 목록을 열면 가 본 적 없는 화면으로 '돌아가게' 된다 — 홈(팀 목록)으로 나간다.
enum MessagePanelOrigin: Equatable, Sendable {
    case poke
    case overlay
    /// 사람 프로필 카드의 [메시지 보내기](2026-12-05). [뒤로]가 카드를 연 화면으로 간다 — 콕 목록은 `closeMessagePanel` 이
    /// 깃발 한 줄로, 그룹 설정 · 대화방은 [뒤로] 전용 `backFromMessagePanel` 이 되살린다(인계 4-1).
    case profile(PersonProfileReturn)
}

extension MilestoneTracker {
    /// 오늘 누적 **3시간** = 미션 1호의 목표. 기존 키(hour1/hour4/teamGoal/firstArrival)에는 이 자리가 없었다 —
    /// 이 키가 곧 blocker(서버 #3)이 지적한 "존재하지 않는 클라 호출 지점"이다.
    ///
    /// **여기서 축하가 터지지 않는다.** 이 키는 랩당 1회 스로틀일 뿐이고, 실제로 받았는지는 서버가 답한다.
    /// (MilestoneTracker 본체는 agent-reactions 소유라 확장으로만 더한다 — 파일 경계를 넘지 않기 위해서다.)
    static let hourThreeKey = "hour3"

    /// 랩 n(누적 3시간·6시간·9시간…)의 스로틀 키.
    ///
    /// **랩 1은 기존 `hourThreeKey`("hour3") 를 그대로 쓴다.** 새 키로 갈아 끼우면 오늘 이미 3시간
    /// 지점에서 발화한 사용자가 같은 랩을 한 번 더 발화한다 — 멱등한 RPC 라 결과는 무해하지만
    /// 무료 플랜에서 불필요한 왕복이고, 무엇보다 마일스톤 장부의 연속성이 끊긴다(어제까지 "hour3" 로
    /// 남은 기록과 오늘부터의 기록이 다른 키가 되어 같은 사건을 두 이름으로 세게 된다).
    static func ultraLapKey(_ lap: Int) -> String {
        lap <= 1 ? hourThreeKey : "hour3.lap\(lap)"
    }
}

extension WorkTimerStore {
    static let emailKey = "check.userEmail"
    static let displayNameKey = "check.displayName"
    static let overlayEnabledKey = "check.overlayEnabled"
    /// 할 일 기능 사용 여부. 켜면 캐릭터 클릭이 보드를 여닫고, 끄면 예전처럼 아파하기가 나온다.
    static let todoEnabledKey = "check.todoEnabled"
    /// 자동 근무 시작(넛지) 사용 여부. 기기별 설정이라 서버로 보내지 않고 로그아웃에도 지우지 않는다.
    static let autoWorkStartEnabledKey = "check.work.autoStartEnabled"
    /// 근무 시작·종료 전역 단축키 사용 여부(Bool). 기기별 설정 — 서버로 보내지 않고 로그아웃에도 지우지 않는다.
    static let workShortcutEnabledKey = "check.workShortcut.enabled"
    /// 전역 단축키 조합(WorkShortcut 의 JSON Data). 기록 중 여부는 저장하지 않는다(isRecordingWorkShortcut 주석).
    static let workShortcutKey = "check.workShortcut.combo"
    /// 마지막으로 고른 미니게임(MiniGameKind.rawValue).
    static let miniGameKindKey = "check.minigame.kind"
    /// 수동 [근무 종료]의 자동 시작 억제 표식(Bool). 1시간 부재 재무장 판정과 함께 쓴다.
    static let autoStartSuppressedKey = "check.nudge.autoStartSuppressed"
    /// 억제 중 스케줄러의 마지막 생존 스탬프(Date). 실행 간 공백(앱이 죽어 있던 시간)을 재는 유일한 근거.
    static let nudgeLastAliveAtKey = "check.nudge.lastAliveAt"
    /// 미반영 근무 큐(pendingItems)의 영속 키(JSON). 오프라인 중 앱 종료/크래시가 미반영 근무를 지우지
    /// 않게 하는 장부다 — didSet 이 쓰고 init 이 복원한다.
    static let pendingWorkQueueKey = "check.workQueue.pending"

    /// pendingItems 의 didSet 전용 영속. 빈 큐는 키 자체를 지운다 — "드레인 완료"가 디스크에도 그대로
    /// 보이게 하고, 낡은 JSON 이 다음 실행에 유령 항목으로 되살아날 여지를 없앤다.
    func persistPendingWorkQueue() {
        guard !pendingItems.isEmpty else {
            defaults.removeObject(forKey: Self.pendingWorkQueueKey)
            return
        }
        guard let data = try? JSONEncoder().encode(pendingItems) else { return }
        defaults.set(data, forKey: Self.pendingWorkQueueKey)
    }

    /// 이전 실행이 남긴 미반영 근무 큐. 깨진 데이터는 빈 큐로 접는다 — 복원 실패로 앱이 죽으면
    /// 그 크래시가 큐보다 더 큰 것을 잃게 한다(다음 didSet 영속이 깨진 원본도 자연히 갈아 끼운다).
    static func restoredPendingWorkQueue(from defaults: UserDefaults) -> [PendingWorkItem] {
        guard let data = defaults.data(forKey: pendingWorkQueueKey) else { return [] }
        return (try? JSONDecoder().decode([PendingWorkItem].self, from: data)) ?? []
    }

    /// 캐릭터 오버레이 표시 여부를 지정하고 설정을 저장한다.
    func setOverlayEnabled(_ enabled: Bool) {
        isOverlayEnabled = enabled
        defaults.set(enabled, forKey: Self.overlayEnabledKey)
        // 켜는 순간 오버레이 시계를 지금으로 맞춘다(첫 그림이 낡은 시계로 그려지지 않게). 티커 케이던스는 건드리지 않는다 —
        // v0.2.43 부터 캐릭터 라벨은 시:분이라 초를 보일 이유가 없고, 감속 틱도 매 틱 overlayNow 를 대입해 분 경계에서
        // 라벨이 바뀐다(종전엔 여기서 restoreTickerCadenceIfSlowed 를 불러 1초로 되돌렸다 — 헛되이 1분간 초 틱이 돌았다).
        if enabled, startedAt != nil {
            overlayNow = clock()
        }
    }

    /// 캐릭터 오버레이 표시를 토글하고 설정을 저장한다.
    func toggleOverlayEnabled() {
        setOverlayEnabled(!isOverlayEnabled)
    }

    /// 할 일 기능을 켜고 끈다(영속). 끄면 캐릭터 클릭이 예전처럼 아파하기로 돌아간다.
    func setTodoEnabled(_ enabled: Bool) {
        if isTodoEnabled != enabled { isTodoEnabled = enabled }
        defaults.set(enabled, forKey: Self.todoEnabledKey)
    }

    /// 설정 창의 '자동 근무 시작' 스위치. 판정은 넛지 자격(CheckOverlayController.isNudgeEligible)이 매 tick 다시 읽으므로
    /// 스케줄러를 따로 흔들지 않는다 — 끄면 다음 tick 에 활성 누적이 0 으로 비고, 켜면 0 분부터 다시 센다.
    func setAutoWorkStartEnabled(_ enabled: Bool) {
        if autoWorkStartEnabled != enabled { autoWorkStartEnabled = enabled }
        defaults.set(enabled, forKey: Self.autoWorkStartEnabledKey)
    }

    // MARK: 근무 시작·종료 전역 단축키 (v0.3.23)
    //
    // 네 세터 모두 **값이 실제로 바뀔 때만** 저장하고 조정자에게 알린다. 같은 값으로 알리면 조정자가 핫키를 풀었다 다시
    // 걸고(그 사이 누른 키는 샌다), 설정 화면이 헛되이 다시 그려진다.

    /// 전역 단축키의 누름이 근무를 토글해도 되는가. 팝오버 근무 알약에 **실제로 손이 닿는** 조건과 같다:
    /// 알약(`WorkTogglePill(enabled: store.canSync, …)`)은 HeaderCard 안에만 있고, HeaderCard 는 `CheckMenuView.content` 가
    /// 로그인(`isSignedIn`)이면서 무소속이 아닐(`!isTeamless`) 때만 그린다.
    /// canSync(hasAnonKey) 하나만 보면 출시 빌드에서 늘 참이라, 로그아웃 상태의 누름이 서버에 아무것도 안 가는 로컬 근무를
    /// 시작하고(재로그인 때 버려진다) 무소속의 누름이 영속 큐에 start 항목을 남긴다.
    /// ★ 두 게이트는 짝이다 — 알약 쪽 분기를 바꾸면 여기도 바꿔라(V0323WorkShortcutTests 가 둘을 함께 되묻는다).
    var canToggleWorkByShortcut: Bool {
        canSync && isSignedIn && !isTeamless
    }

    /// 설정값은 그대로 두고 전역 등록만 다시 판정하게 한다. 설정 창을 열 때(`CheckSettingsWindowController.show()`)와
    /// 단축키 행이 처음 나타날 때(onAppear) 부른다 — macOS 단축키와의 겹침(.conflict)은 그 순간의 시스템 목록으로만 알 수
    /// 있어서, 사용자가 시스템 설정에서 겹치는 단축키를 끄고 돌아왔을 때 누군가 다시 물어야 풀린다.
    func requestWorkShortcutReapply() {
        onWorkShortcutSettingsChanged?()
        onPopoverShortcutSettingsChanged?()
    }

    /// 설정 창의 '근무 시작·종료 단축키' 스위치.
    func setWorkShortcutEnabled(_ enabled: Bool) {
        guard workShortcutEnabled != enabled else { return }
        workShortcutEnabled = enabled
        defaults.set(enabled, forKey: Self.workShortcutEnabledKey)
        onWorkShortcutSettingsChanged?()
        onPopoverShortcutSettingsChanged?()
    }

    /// 새 조합을 저장한다. 허용 안 되는 조합(`WorkShortcut.isAllowed` 거짓)이면 **아무것도 바꾸지 않고** false —
    /// 기록기가 이미 거르지만, 이 문이 최종 관문이어야 ⌘C 같은 조합이 어떤 경로로도 전역에 걸리지 않는다.
    @discardableResult
    func setWorkShortcut(_ shortcut: WorkShortcut) -> Bool {
        guard shortcut.isAllowed else { return false }
        guard workShortcut != shortcut else { return true }
        // 팝업 단축키(0.4.9)와 같은 조합은 받지 않는다 — 한 번 누르면 근무 토글과 팝업 열기가 둘 다 일어난다.
        guard shortcut != popoverShortcut else { return false }
        workShortcut = shortcut
        if let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: Self.workShortcutKey)
        }
        onWorkShortcutSettingsChanged?()
        onPopoverShortcutSettingsChanged?()
        return true
    }

    /// [기본값으로] — ⌃⌥⌘Space 로 되돌린다.
    func resetWorkShortcut() {
        setWorkShortcut(.default)
    }

    /// 기록 시작/끝. 저장하지 않는다(프로퍼티 주석). 조정자가 이 신호로 전역 등록을 내리고(.paused) 되살린다.
    func setRecordingWorkShortcut(_ recording: Bool) {
        guard isRecordingWorkShortcut != recording else { return }
        isRecordingWorkShortcut = recording
        onWorkShortcutSettingsChanged?()
        onPopoverShortcutSettingsChanged?()
    }

    /// 저장된 조합. 깨진 Data·허용 안 되는 조합이면 기본값으로 접는다 — 옛 빌드나 손으로 고친 plist 가 ⌘C 같은 조합을
    /// 남겼을 때 그대로 걸면 이 맥의 모든 앱에서 복사가 죽고, 사용자는 원인을 이 앱에서 찾지 못한다.
    static func restoredWorkShortcut(from defaults: UserDefaults) -> WorkShortcut {
        guard let data = defaults.data(forKey: workShortcutKey),
              let decoded = try? JSONDecoder().decode(WorkShortcut.self, from: data),
              decoded.isAllowed
        else { return .default }
        return decoded
    }

    // toggleTodoEnabled() 는 v0.2.32 에 지웠다. 유일한 호출자이던 팝오버의 TodoToggleControl 이
    // 설정 창으로 이사하면서, 설정 토글은 원하는 값을 아는 상태에서 setTodoEnabled(_:) 를 직접 부른다.
    // 뒤집기 헬퍼가 남아 있으면 "지금 값을 읽고 뒤집는" 경로가 되살아나 바인딩과 경합할 수 있다.

    static let accessTokenKey = "check.session.accessToken"
    static let refreshTokenKey = "check.session.refreshToken"
    static let userIDKey = "check.session.userID"
    /// 이 맥이 **직접 연** 진행 중 근무 세션의 ID. start() 가 클라에서 만든 그 값(= work_sessions 행 id 이자
    /// work_statuses.active_session_id)을 그대로 남긴다. 이 키가 재시작과 '남의 맥'을 가르는 유일한 결정적 근거다.
    static let ownedWorkSessionIDKey = "check.session.ownedWorkSessionID"
    /// 위 소유 ID 가 **사실**인지 **추측**인지(SessionClaimStrength.rawValue). ID 와 함께 영속하지 않으면
    /// 백스톱이 추측으로 세운 소유가 재시작 한 번으로 '내가 연 세션'으로 세탁된다 — 그 순간 진짜 소유자가
    /// 이 맥 앞에서 물러나므로, 고치려던 사고가 재시작을 통해 그대로 되살아난다.
    static let ownedWorkSessionStrengthKey = "check.session.ownedWorkSessionStrength"

    /// 세션 ID 정규화의 **유일한 지점**. 세션 ID 비교는 전부 이 함수를 거친다.
    ///
    /// 왜 필요한가: 앱은 UUID().uuidString(대문자)으로 세션 ID 를 만들고, 서버는 그 값을 Postgres uuid
    /// 네이티브 컬럼에 넣었다가 **소문자**로 돌려준다(work_sessions.id / work_statuses.active_session_id,
    /// 20260701000000_create_check_schema.sql). 같은 세션인데 문자열은 다르다. 원시 == 로 비교하면
    ///   (1) 재시작 복구의 1차 판정(isOwnedByThisMac)이 항상 실패해 내 세션이 흡수로 떨어지고,
    ///   (2) 재흡수 분기(applyRemoteOwnStatus)의 '서버 ID != 내 ID' 가 **항상 참**이 되어 근무 시작 직후
    ///       첫 폴링에서 내 세션이 남의 것으로 뒤집힌다 → 하트비트 정지 → 그 근무가 0초로 기록된다.
    /// LiveE2ETests 는 이 사실을 알고 이미 .lowercased() 비교를 했지만 Sources 쪽엔 정규화가 한 곳도 없었다.
    /// 앞으로 갈라지지 않게 **여기 한 곳**에만 규칙을 둔다(대소문자 무시 == 를 곳곳에 흩뿌리지 않는다).
    nonisolated static func canonicalSessionID(_ sessionID: String?) -> String? {
        guard let sessionID else { return nil }
        return sessionID.lowercased()
    }

    /// 이 맥이 연 진행 중 세션의 ID(없으면 nil). startedAt 은 영속되지 않으므로 재시작 직후의 소유권 판정은
    /// 오직 이 값으로만 할 수 있다. 읽을 때도 정규화한다 — v0.2.15 이하가 **대문자로 영속해 둔 값**이
    /// 그대로 남아 있는 맥(업그레이드 사용자)의 재시작 판정을 구제하는 지점이다.
    var ownedWorkSessionID: String? {
        Self.canonicalSessionID(defaults.string(forKey: Self.ownedWorkSessionIDKey))
    }

    /// 서버가 들고 있는 세션 ID 가 이 맥이 연 그 세션인지. 둘 중 하나라도 없으면 '모른다'이므로 거짓이다
    /// (모를 때 소유를 주장하면 살아 있는 다른 맥의 근무를 가로챈다 — 그건 D2 가 막으려던 바로 그 사고다).
    /// 비교는 반드시 정규화 경유다(대문자 로컬 ID vs 소문자 서버 ID 는 같은 세션이다).
    func isOwnedByThisMac(_ sessionID: String?) -> Bool {
        guard let sessionID = Self.canonicalSessionID(sessionID), let owned = ownedWorkSessionID else {
            return false
        }
        return sessionID == owned
    }

    /// 이 맥의 소유 주장이 어디서 왔는가. **반납 규칙의 유일한 결정자**다.
    /// - strong: 이 맥이 그 세션을 **실제로 열었다** — start() 가 만들었거나, 되돌리기 재개(reopen)를
    ///   이 맥이 서버에 보내 성공했다. 부분 유니크 인덱스(work_sessions_one_open_per_user)상 사용자당 열린
    ///   세션은 하나뿐이므로 **강한 소유자는 최대 한 명**이다(두 번째 start 는 23505 로 거절된다).
    /// - weak: 백스톱(updateAdoptedPresenceTracking)이 '7분째 아무도 안 돌보는 것 같다'고 세운 **추측**이다.
    ///   추측은 틀릴 수 있다(맥 A 의 네트워크가 잠깐 끊겼을 뿐일 수 있다).
    ///
    /// 모르는 값은 언제나 weak 로 읽는다 — 모를 때 '내가 열었다'고 우기면 진짜 소유자가 그 앞에서 물러난다.
    enum SessionClaimStrength: String {
        case strong
        case weak
    }

    /// 영속된 소유 주장의 강도(없거나 해석 불가면 weak). 이 값은 ownedWorkSessionID 가 가리키는 **그 세션**에
    /// 대한 것이다 — 다른 세션을 들고 있을 때 이 값을 그대로 쓰면 안 된다(ownsCurrentSessionStrongly 참조).
    var ownedSessionClaimStrength: SessionClaimStrength {
        SessionClaimStrength(rawValue: defaults.string(forKey: Self.ownedWorkSessionStrengthKey) ?? "") ?? .weak
    }

    /// 지금 들고 있는 세션(currentSessionID)에 대해 이 맥이 **강한 소유자**인가.
    /// 소유 ID 일치까지 함께 요구하는 이유: 강제 로그아웃 재로그인 복구 분기는 소유 표식을 건드리지 않은 채
    /// currentSessionID 만 서버 값으로 갈아 끼운다. 그때 옛 세션의 strong 을 새 세션에 그대로 적용하면
    /// 남이 연 세션에 대고 '내가 열었다'고 방송해, 진짜 소유자가 내 앞에서 물러난다.
    var ownsCurrentSessionStrongly: Bool {
        isOwnedByThisMac(currentSessionID) && ownedSessionClaimStrength == .strong
    }

    /// 이 세션의 소유권이 이 앱 인스턴스에 있다고 확정한다(표식 내림 + 소유 ID·강도 영속 + 흡수 관측 초기화).
    /// 소유권을 세우는 모든 경로(start / 되돌리기 재개 / 재시작 복구 / 백스톱 되찾기)가 여기를 지나야
    /// 한 경로라도 영속을 빠뜨려 다음 재시작이 자기 세션을 남의 것으로 오인하는 일이 없다.
    /// strength 에 기본값을 두지 않는 것은 의도다 — 새 경로가 생길 때 '이 소유는 사실인가 추측인가'를
    /// 반드시 한 번 판단하게 강제한다(기본값이 있으면 조용히 잘못된 쪽으로 굳는다).
    func claimSessionOwnership(_ sessionID: String?, strength: SessionClaimStrength) {
        adoptedRemoteSession = false
        resetAdoptedPresenceTracking()
        // 소유를 새로 확정하는 순간, 릴리스 규칙의 관측 장부도 '아직 아무것도 못 봤음'이다. 앞 세션에서
        // 본 남의 신호를 남기면 방금 되찾은(또는 방금 시작한) 세션을 첫 폴링에서 곧바로 도로 내려놓는다.
        resetForeignDeviceTracking()
        setOwnedWorkSessionID(sessionID, strength: strength)
    }

    /// 진행 중 세션이 끝났다(또는 이 맥의 것이 아니게 됐다). 표식과 영속된 소유 ID 를 함께 비운다.
    func releaseSessionOwnership() {
        adoptedRemoteSession = false
        resetAdoptedPresenceTracking()
        resetForeignDeviceTracking()
        setOwnedWorkSessionID(nil)
        // 이 세션은 더 이상 내 것이 아니다 — 서버가 확인해 준 사실도 함께 내려놓는다. 남겨 두면 그 사이
        // 다른 맥이 세션을 닫아도 이 맥이 닫힌 id 로 공유 행을 계속 덮는다. 세션이 여전히 내 것이라면
        // 다음 폴링의 도장 규칙 (b)가 곧바로 다시 찍는다 — 잃는 것은 한 주기뿐이다.
        // (`currentSessionID = nil` 로 내려가는 경로는 짝 조건이 알아서 무효화하므로 여기만 명시하면 된다.)
        confirmedServerSessionID = nil
    }

    /// 소유 세션 ID 와 그 주장의 강도를 영속한다(nil 이면 둘 다 제거). 값이 같으면 쓰지 않는다 — 30초 폴링이
    /// 도는 경로라 매 주기 같은 값을 디스크에 쓰게 두지 않는다. **정규화해서 쓴다** — 저장 형태가 소문자로
    /// 통일돼야 서버가 돌려주는 값과 그대로 == 비교된다(읽기 쪽 정규화는 옛 대문자 잔존 값 구제용이다).
    ///
    /// strength 기본값이 .weak 인 이유: 이 함수를 강도 없이 부르는 자리(테스트 픽스처, 옛 호출부)는 출처를
    /// 밝히지 않은 주장이다. 모르는 주장을 strong 으로 두면 진짜 소유자가 그 앞에서 물러난다 — 기본값은
    /// 반드시 안전한 쪽(약함)이어야 한다.
    func setOwnedWorkSessionID(_ sessionID: String?, strength: SessionClaimStrength = .weak) {
        let canonical = Self.canonicalSessionID(sessionID)
        // 세션 ID 가 같아도 **강도는 바뀔 수 있다**(같은 세션을 백스톱으로 약하게 들고 있다가 되돌리기 재개로
        // 강해지는 경로가 실재한다). 그래서 ID 조기 반환 안에 강도 쓰기를 가두지 않고 먼저 맞춘다.
        let storedStrength = sessionID == nil ? nil : strength.rawValue
        if defaults.string(forKey: Self.ownedWorkSessionStrengthKey) != storedStrength {
            if let storedStrength {
                defaults.set(storedStrength, forKey: Self.ownedWorkSessionStrengthKey)
            } else {
                defaults.removeObject(forKey: Self.ownedWorkSessionStrengthKey)
            }
        }
        // 비교는 **저장된 원문**과 한다(정규화한 getter 가 아니라). 옛 버전이 대문자로 남긴 값은 getter 를
        // 통과하면 이미 같은 값으로 보여 영영 갈아 끼워지지 않고, 그 맥은 계속 읽기 쪽 정규화에만 의존하게 된다.
        // 여기서 한 번 이관해 두면 디스크 표현이 서버 표현과 같아진다(평상시엔 값이 같아 쓰기 0건 그대로).
        guard defaults.string(forKey: Self.ownedWorkSessionIDKey) != canonical else { return }
        if let canonical {
            defaults.set(canonical, forKey: Self.ownedWorkSessionIDKey)
        } else {
            defaults.removeObject(forKey: Self.ownedWorkSessionIDKey)
        }
    }

    /// 흡수 세션 생존신호 관측을 초기화한다. 흡수가 아니게 되는 모든 지점에서 부른다 —
    /// 남겨 두면 다음 흡수가 **직전 세션의** 신호를 '전진 없음'의 근거로 삼아 첫 폴링에 곧장 소유권을
    /// 주장해 버린다(살아 있는 다른 맥의 근무 가로채기).
    func resetAdoptedPresenceTracking() {
        adoptedLastSeenAt = nil
        adoptedLastSeenSessionID = nil
        // 정체 장부도 함께 비운다 — 남기면 새 세션의 첫 관측이 앞 세션에서 세어 둔 정체 시간/횟수를
        // 물려받아 곧바로 임계를 통과한다(= 방금 다른 맥이 연 멀쩡한 세션을 첫 폴링에 가로챈다).
        adoptedStallBeganAt = nil
        adoptedStallObservations = 0
    }

    /// 릴리스 규칙의 '남의 기기 행' 관측 장부를 비운다(소유권이 바뀌는 모든 지점에서 부른다).
    /// **resetAdoptedPresenceTracking 과 합치면 안 된다**: 그 함수는 흡수가 아닐 때 매 폴링 호출되는데
    /// (updateAdoptedPresenceTracking 의 첫 가드), 릴리스 규칙이 살아 있어야 하는 상태가 바로 그 '흡수 아님'
    /// 상태다. 합치면 장부가 매 폴링 비워져 '전진'을 영원히 관측하지 못한다 = 규칙이 다시 죽는다.
    func resetForeignDeviceTracking() {
        foreignDeviceLastSeenAt = [:]
        foreignDeviceTrackingSessionID = nil
    }

    /// 금고 미주입 시의 기본 금고. **분기는 여기 한 곳뿐이다.**
    /// - 프로덕션: KeychainTokenVault — 토큰이 디스크 평문(kingcheck.plist)에서 로그인 키체인으로 옮겨진다.
    /// - 테스트 프로세스: UserDefaultsTokenVault — 서명 안 된 테스트 러너가 실제 키체인을 오염시키지 않고,
    ///   defaults 에 토큰을 시딩/단언하는 기존 스위트의 계약이 바이트 단위로 보존된다(TokenVault.swift 주석).
    /// 판정은 CheckPanelVisibility.isRunningTests 재사용이다 — 그 주석이 "판정은 여기 한 곳뿐"이라 못 박았고
    /// (dyld 의 .xctest 번들 실측, 프로덕션 상시 false), RealtimeTransport 도 같은 이유로 재사용했다.
    static func defaultTokenVault(defaults: UserDefaults) -> TokenVault {
        CheckPanelVisibility.isRunningTests
            ? UserDefaultsTokenVault(defaults: defaults)
            : KeychainTokenVault()
    }

    static func restoredSession(from defaults: UserDefaults, vault: TokenVault) -> SupabaseSession? {
        // 〔C03 · 12-18〕 금고가 refresh 키를 **이행 전부터** 오염됐다고 적어 두었으면(회전한 새 토큰의 write 가 실패했고 낡은 값을
        // 지우지도 못했다) defaults 의 옛 사본도 낡았다 — v0.2.37 부터 토큰은 defaults 에 쓰이지 않으니 그 사본은 실패한 write 보다
        // 언제나 앞의 값이다. 그 사본으로 grant 를 치면 GoTrue reuse-detection 이 근무 중 강제 로그아웃을 만든다('없다 > 낡았다').
        // 이번 실행의 이행 write 가 오염시킨 경우는 막지 않는다 — 그때 defaults 사본은 방금 쓰려던 바로 그 값(가장 새 값)이다.
        // 〔C03 2차〕 access 키도 같은 규칙이다 — 이행 전부터 오염된 access 의 defaults 사본은 v0.2.36 시절의 만료된 JWT 라, 그것으로
        // '로그인됨'을 세우면 첫 요청이 401 → 강제 로그아웃 길을 탄다(깨끗한 '로그인 필요' 화면이어야 한다).
        let accessFallbackIsStale = vault.isPoisoned(accessTokenKey)
        let refreshFallbackIsStale = vault.isPoisoned(refreshTokenKey)
        migrateLegacyTokens(from: defaults, into: vault)
        // 금고 우선, defaults 는 최후 폴백이다. 폴백이 실제로 잡히는 경우는 키체인 write 가 고장 난 맥
        // (위 이행이 옮기지 못해 defaults 사본을 남긴 경우)뿐이다 — 그 맥에서 폴백이 없으면 brew 업그레이드
        // 직후 첫 실행이 곧바로 로그아웃 화면이 된다. 정상 맥은 이행이 defaults 를 비우므로 폴백이 죽어 있다.
        // userID 도 금고 우선이다. 토큰과 userID 는 **한 세션의 두 조각**인데 v0.3.36 까지 서로 다른 저장소에
        // 흩어져 있었다 — 2026-09-22 사고에서 키체인의 토큰은 멀쩡한데(cdat=20260831104908Z 그대로 =
        // 8/31 이후 한 번도 안 지워졌다) defaults 읽기가 죽자 userID 만 nil 이 되어 세션이 통째로 사라지고
        // 화면이 "로그인 필요"가 됐다. 이건 그 맥만의 문제가 아니다: 디스크 가득참·plist 파손·강제종료 등
        // 어떤 이유로든 defaults 읽기가 한 번 실패하면 모든 사용자가 같은 식으로 로그아웃된다.
        // 이중화가 아니라 **흩어진 조각을 한 금고에 모으는 것**이다 — 두 자리는 persistSession 이 함께 쓰고
        // clearPersistedSession 이 함께 지우므로, "둘이 다를 때 무엇을 믿는가" 하는 분기가 생기지 않는다
        // (금고 write 가 실패한 맥에서만 금고가 비고, 그때는 defaults 폴백이 정확히 옛 동작이다).
        guard let userID = vault.read(userIDKey) ?? defaults.string(forKey: userIDKey) else { return nil }
        let refreshToken = vault.read(refreshTokenKey)
            ?? (refreshFallbackIsStale ? nil : defaults.string(forKey: refreshTokenKey))
        // 〔C03 2차〕 회전 write 가 access 에서만 실패하고(오염 · 비었다) refresh 는 써졌으면 금고에 맞는 refresh 가 있다 — access 가 없다고
        // 세션을 버리면 멀쩡한 사람이 다시 로그인해야 한다. 이미 만료된 자리표시로 세우면 실행 활성화(`refreshPersistedSessionIfPossible`)가
        // 요청보다 먼저 그 refresh 로 새 토큰을 받고, 그 갱신이 일시 실패했으면 첫 요청의 401(PGRST301 — C03 3차)을 `withSessionRetry` 가
        // 갱신한다(밤새 꺼 둔 맥이 만료된 access 로 켜지는 평소 길과 같다). refresh 도 없으면(로그아웃 · 둘 다 오염) 그대로 nil 이다.
        guard let accessToken = SupabaseSession.restoredAccessToken(
            stored: vault.read(accessTokenKey) ?? (accessFallbackIsStale ? nil : defaults.string(forKey: accessTokenKey)),
            refreshToken: refreshToken
        ) else {
            return nil
        }
        return SupabaseSession(accessToken: accessToken, refreshToken: refreshToken, userID: userID)
    }

    /// v0.2.36 이하가 defaults 평문에 남긴 토큰의 1회 자동 이행: 금고에 없고 defaults 에 있으면 금고로
    /// 옮기고 defaults 에서 지운다. **brew 업그레이드 사용자 38명의 로그인 유지가 이 경로 하나에 달렸다** —
    /// 없으면 업그레이드 첫 실행이 전원 로그아웃이다.
    ///
    /// 삭제는 **써진 것을 읽어 확인한 뒤에만** 한다. 금고 계약(write 실패 ⇒ read nil)상 읽어서 같으면
    /// 정말 저장된 것이다. 키체인이 고장 난 맥에서 확인 없이 지우면 마지막 남은 토큰 사본을 태우는 셈이라,
    /// 그 맥은 실패 시 defaults 사본을 남겨 다음 실행이 재시도한다(위 restoredSession 폴백의 짝).
    /// 키별 독립 이행인 이유: refresh 없는 세션(access 만)도 합법이라(persistSession) 묶어 처리하면
    /// 한쪽 부재가 다른 쪽 이행까지 막는다.
    static func migrateLegacyTokens(from defaults: UserDefaults, into vault: TokenVault) {
        for key in [accessTokenKey, refreshTokenKey] {
            // 〔C03〕 오염된 키에는 옛 사본을 옮겨 적지 않는다 — 옮기기가 성공하면 그 성공한 write 가 표식을 지워, 실패한 write 보다
            // 더 낡은 값이 '정상 값'으로 되살아난다.
            guard !vault.isPoisoned(key), vault.read(key) == nil, let legacy = defaults.string(forKey: key) else { continue }
            vault.write(legacy, key: key)
            if vault.read(key) == legacy {
                defaults.removeObject(forKey: key)
            }
        }
        // 세션의 나머지 조각(userID)도 금고로 **옮겨 적는다**. 기존 사용자는 금고에 userID 가 없으므로,
        // 이 한 줄이 없으면 이번 수정이 이미 설치된 맥에는 다음 사고까지 아무 효과가 없다.
        // 위 토큰 이행과 달리 **defaults 사본은 지우지 않는다**: userID 는 비밀이 아니라 유출 지점이 아니고,
        // clearPersistedSession 의 소유 계정 판정처럼 이 값을 defaults 에서 읽는 자리가 그대로 남아 있다.
        if vault.read(userIDKey) == nil, let legacyUserID = defaults.string(forKey: userIDKey), !legacyUserID.isEmpty {
            vault.write(legacyUserID, key: userIDKey)
        }
    }

    func persistSession(_ session: SupabaseSession, email: String? = nil, displayName: String? = nil) {
        // 비밀값(access/refresh)은 **금고로만**, 비밀 아닌 값(email/별명)은 defaults 로 — 이 함수가
        // 그 경계선이다. 여기서 defaults.set(토큰) 을 한 줄이라도 되살리면 평문 유출(P0)이 그대로 재발한다.
        // userID 는 예외로 **양쪽 다** 쓴다. 비밀이 아니라서 defaults 에 있어도 유출이 아니고(그래서 이 줄은
        // 남는다), 동시에 세션의 나머지 조각과 함께 금고에 있어야 defaults 가 죽은 맥에서 세션이 살아남는다
        // (restoredSession 주석의 2026-09-22 사고). 두 자리는 여기서 함께 쓰고 clearPersistedSession 이
        // 함께 지운다 — 한쪽만 고치면 로그아웃 뒤 앞사람 신원이 금고에 남는다.
        tokenVault.write(session.accessToken, key: Self.accessTokenKey)
        tokenVault.write(session.userID, key: Self.userIDKey)
        defaults.set(session.userID, forKey: Self.userIDKey)
        if let refreshToken = session.refreshToken {
            tokenVault.write(refreshToken, key: Self.refreshTokenKey)
        } else {
            // 옛 defaults 경로의 removeObject 와 같은 규약: refresh 없는 세션을 저장하면 앞 세션의
            // refresh 가 지워져야 한다 — 남기면 다음 실행이 남의(앞 세션의) 회전 토큰으로 grant 를 친다.
            tokenVault.delete(Self.refreshTokenKey)
        }
        if let email {
            defaults.set(email, forKey: Self.emailKey)
        }
        if let displayName {
            defaults.set(displayName, forKey: Self.displayNameKey)
        }
    }

    func clearPersistedSession() {
        // 진행 중인 미니게임 판은 **세션을 지우기 전에** 접어 올린다(v0.3.67) — 지운 뒤에는 인편을 그 계정의 키에 못 적는다.
        settleMiniGameLiveRound()
        // 이 경로는 사용자가 누른 로그아웃(signOut)만이 아니라 토큰 만료 강제 로그아웃도 함께 탄다. 그래서
        // 세션을 지우기 전에 '지금까지의 소유 계정'을 남겨 둔다 — 미반영 근무 큐/진행 중 근무는 여기서 버리지
        // 않고(재로그인하면 그대로 재생돼야 한다), 다음 로그인이 다른 계정일 때 adoptWorkStateOwner 가 버린다.
        workStateOwnerUserID = session?.userID ?? defaults.string(forKey: Self.userIDKey) ?? workStateOwnerUserID
        // 세대를 올려 이 시점 이후 완료되는 낡은 Task 의 부수효과를 차단한다(토큰 만료 로그아웃 공통 경로).
        sessionGeneration += 1
        showsWelcomeRuby = false
        welcomeRubyPendingProfile = false
        currentSessionID = nil
        hasActivatedStoredSession = false
        membershipConfirmed = false
        session = nil
        // 소유 세션 ID(ownedWorkSessionIDKey)는 **일부러 남긴다**. 이 함수는 토큰 만료 강제 로그아웃도 타는데,
        // 그 경로는 진행 중 근무(startedAt)와 큐를 일부러 보존한다(아래 주석) — 그 근무의 소유권 증거만 지우면
        // 재로그인 후 재시작이 자기 세션을 남의 것으로 오인해 하트비트가 끊기고, 10분 뒤 스캐빈저가 마감한다.
        // 세션 ID 는 UUID 라 다른 계정과 겹칠 수 없고, 계정이 실제로 바뀌면 adoptWorkStateOwner 가,
        // 사용자가 직접 로그아웃하면 signOut 이 그 자리에서 지운다.
        // 금고와 defaults **둘 다** 지운다. defaults 쪽 토큰 키는 평상시엔 이행이 이미 비워 빈 삭제지만,
        // 키체인 고장 맥이 남긴 평문 사본(migrateLegacyTokens 의 보존 분기)이 로그아웃 후에도 살아남으면
        // 이 수정이 막으려던 유출이 '로그아웃했는데도' 계속되는 셈이라 반드시 함께 지운다.
        // userID 도 금고에서 지운다(persistSession 의 짝). 빼먹으면 로그아웃한 맥의 금고에 앞사람 userID 가
        // 남아, 다음 사람이 로그인하기 전 재시작하면 restoredSession 이 앞사람 신원으로 세션을 세운다.
        [Self.accessTokenKey, Self.refreshTokenKey, Self.userIDKey].forEach(tokenVault.delete)
        [Self.accessTokenKey, Self.refreshTokenKey, Self.userIDKey].forEach(defaults.removeObject)
        // 세션이 사라지면 리그 페이지 상태도 함께 초기화한다(signOut·토큰 만료 로그아웃 공통 경로).
        leaderboard = []
        isLeaderboardVisible = false
        // 보던 주·주별 캐시도 계정의 것이다 — 남기면 다음 사람 화면이 앞 사람이 보던 6주 전 표부터 시작한다.
        leagueWeekKey = TeamLeagueWeekNavigator.currentKey(clock())
        // 기준선도 함께 되맞춘다 — 낡은 앵커를 물려주면 다음 계정의 첫 틱이 이유 없이 표를 한 번 버린다.
        leagueWeekAnchor = TeamLeagueWeekNavigator.currentKey(clock())
        leagueWeekCache.removeAll()
        leagueLoading = false
        leagueFailed = false
        // 서버 능력 판정은 **계정이 아니라 서버의 성질**이지만, 다음 로그인의 첫 조회가 어차피 다시 판정한다.
        // 접힌 채로 물려주면 db push 가 끝난 뒤에도 화살표가 안 보이는 창이 남으므로 열어 둔 상태로 돌려놓는다.
        leagueWeekOffsetSupported = true
        // 토큰 보드 상태와 업로드 게이트도 함께 비운다(리그와 동일 규약). 다음 로그인은 처음부터 다시 올린다.
        tokenBoard = []
        isTokenBoardVisible = false
        tokenBoardLoaded = false
        tokenBoardLoading = false
        tokenBoardFailed = false
        // 팝오버 행의 서버값은 **사람에 묶인 숫자**다 — 안 지우면 재로그인한 다른 사람 팝오버에 앞 사람 숫자가
        // 한 프레임 뜬다(뷰가 userID 를 한 번 더 대조하지만, 값·스탬프·영속본을 함께 비우는 것이 규약이다).
        myTokenRow = nil
        lastMyTokenRowFetchAt = .distantPast
        didUploadTokenUsage = false
        defaults.removeObject(forKey: Self.myTokenRowKey)
        lastUploadedUsage = nil
        lastUploadedAccountKey = nil
        // 일별 업로드 장부도 계정에 묶인다(user_id 행) — 남기면 다음 계정의 첫 업로드가 "이미 올린 날"로 읽혀 그 날들이 통째로 빠진다.
        lastUploadedDaily = [:]
        lastUploadedDailyBaselineDay = nil
        tokenDailyRetryPending = false
        lastTokenUploadAt = .distantPast
        // 하트비트 도장도 계정에 묶인 사실이다(user_id 로 들어간다). 남기면 새 계정의 첫 스캔이 앞 계정의
        // 스캔 시각과 같아 보여 보고가 한 주기 밀린다. 배경 스캔 주기 스탬프는 **일부러 남긴다** —
        // 그건 계정이 아니라 이 맥의 순회 비용을 재는 값이라, 로그아웃/재로그인이 전량 순회를 다시 열 이유가 없다.
        lastTokenScanHeartbeatAt = nil
        // 콕찌르기/공개 설정 상태도 함께 비운다(리그·토큰 보드와 동일 규약).
        pokeDirectory = []
        isPokePanelVisible = false
        pokeDirectoryLoaded = false
        pokeCooldownUntil = [:]
        pokeNotice = nil
        // 거르기 칸도 처음(전체)으로 — 다음 사람이 찌르기 화면을 열자마자 앞 사람이 고른 칸으로 반쯤 빈 목록을 보지 않게.
        pokePresenceFilter = .all
        pokeGroupScope = nil
        // 메시지도 계정에 묶인 상태다. 큐를 남기면 새 계정 화면에 앞 사람에게 온 말이 뜨고,
        // 쿨타임을 남기면 새 계정이 자기 첫 메시지를 못 보낸다(찔림과 같은 규약).
        receivedMessages = []
        lastShownMessage = nil
        messageNotice = nil
        isSendingMessage = false
        // ★ 1:1 대화는 이 앱에서 **가장 사적인 표면**이다 — 나르는 것이 순위 숫자가 아니라 두 사람이 주고받은
        //   문장이라, 남기면 다음 사람이 앞 사람의 대화를 그대로 읽는다.
        //   v0.2.50 부터 별도 창이 아니라 **팝오버 하위 패널**이라 컨트롤러를 부를 일이 없다 — 깃발 하나면
        //   화면에서 사라진다(창 시절엔 깃발만 내리면 내용이 비워진 창이 그대로 떠 있었다).
        //   진입 맥락도 함께 되돌린다: 남겨 두면 다음 계정의 [뒤로]가 앞 사람 맥락의 화면으로 간다.
        isMessagePanelVisible = false
        messagePanelOrigin = .poke
        // 사람 프로필 카드(2026-12-05)도 계정의 것이다 — 다른 그룹 보드 · 순위 · 목록의 함께 든 그룹까지 걷는다(인계 6-10).
        personProfile = nil
        pokeDirectoryTeamIDs = [:]
        groupBoardReceivedAt = nil
        messageHistory = []
        messageHistoryLoaded = false
        messageHistoryLoading = false
        messageHistoryFailed = false
        selectedMessagePeerID = nil
        // 초안도 지운다. 제보 초안은 **일부러 남기지만**(길게 쓴 글이 사라지면 두 번 다시 제보하지 않는다)
        // 여기는 반대다: 남기면 앞 사람이 쓰다 만 말이 새 계정의 입력칸에 남아 엉뚱한 사람에게 나갈 수 있다.
        messageDraft = ""
        messageReadStamps = [:]
        // 읽음(v0.3.30)도 계정에 묶인다. 요약·낙관 읽음을 남기면 다음 계정의 메뉴바에 **앞 사람의 안 읽음 점**이 뜨고,
        // 장부(왕복 직렬화)를 남기면 앞 계정의 늦은 왕복이 새 계정의 요약 조회를 "이미 도는 중"으로 막는다.
        messageReadReceiptsAvailable = false
        messageUnreadSummary = nil
        messageHistoryReadSnapshot = nil
        messageOptimisticReads = [:]
        // 대화창 찌르기 기록(v0.3.65)도 계정에 묶인다 — 남기면 다음 계정의 목록 맨 위에 앞 사람을 찌른 사람이 뜬다.
        messagePokeLog = []
        messagePokeLogSnapshot = nil
        messagePokeChronology = [:]
        messagePokeOptimisticReads = [:]
        // 이전 대화(2026-11-11)도 계정에 묶인다 — 지난 쪽 · 커서를 남기면 다음 사람이 앞 사람의 30일 대화를 읽는다.
        // 쓸 수 있는가도 모름으로 되돌린다(메시지 상태는 계정마다 처음부터 — 입력칸 안내도 다음 성공 전까지 24시간 문장이다).
        clearOlderMessages()
        messageOlderAvailable = nil
        // 메시지 사진(2026-11-11)도 계정에 묶인다 — 사진 칸 · 고른 사진 · 크게 보기 · **그림 캐시**(남의 비공개 사진)를 다 걷는다.
        resetMessagePhotoState()
        // 장부는 **통째로 새것**으로 바꾼다 — 앞 계정의 늦은 Task 는 옛 장부를 붙잡고 있으므로 새 장부의 직렬화·스로틀을
        // 건드릴 수 없다(세대 가드와 이중 안전).
        messageReadRuntime.cancelAll()
        messageReadRuntime = MessageReadRuntime()
        // 차단·신고(v0.3.34)도 계정에 묶인다. 숨김을 남기면 다음 사람 화면에서 앞 사람이 차단한 이가 사라져 있고,
        // 신고 초안을 남기면 앞 사람이 쓰던 글이 새 계정 이름으로 나갈 수 있다(메시지 초안과 같은 판단).
        clearBlockReportState()
        // 캐릭터 한 표도 계정에 묶인다(2026-09-20). 남기면 다음 계정 화면에 앞 계정의 표(숨김 격리 쪽이 다를 수 있다)와
        // 앞 계정의 내 칸이 남고, 떠 있던 조회가 늦게 와 다시 채운다 — 순번을 올려 그 응답을 버린다.
        clearAppUserCharacters()
        // 원격 토큰 스캐너(다른 기기 또는 서버 연결) 쪽 상태도 계정에 묶인다.
        clearRemoteScannerState()
        // 버전 보고 도장도 계정에 묶인다. 남기면 다음 계정이 자기 프로필에 버전을 못 남겨,
        // 그 사람은 근무 중인데도 아무에게서 메시지를 못 받는다(서버가 app_build 를 null 로 본다).
        reportedAppVersionStamp = nil
        tokenUsagePublic = true
        tokenUsagePublicLoaded = false
        // 소속 센터 미러도 계정에 묶인다(v0.3.13). 남기면 새 계정의 설정 창에 **앞 사람의 센터**가
        // 이미 골라진 채로 뜨고, 로딩 플래그까지 남으면 그 값이 '서버가 확인해 준 값'으로 읽힌다.
        myCenter = nil
        myCenterLoaded = false
        // 상태메시지 미러도 계정에 묶인다(v0.3.51). 남기면 새 계정의 설정 창에 **앞 사람의 상태**가 이미 쓰인 채로 뜨고,
        // 로딩 플래그까지 남으면 그 값이 '서버가 확인해 준 내 값'으로 읽혀 [저장]이 남의 문장을 내 프로필에 올린다.
        myStatusMessage = nil
        myStatusMessageLoaded = false
        isUpdatingStatusMessage = false
        // 떠 있던 GET 이 다음 계정에 닿지 않는 것은 세대 가드가 맡는다. 순번은 올려 두기만 한다(어느 쪽이든 앞 계정의 응답은 버려진다).
        statusMessageFetchSerial &+= 1
        statusMessageNotice = nil
        isStatusMessageNoticeError = false
        // 수집 설정 수신 플래그도 계정에 묶인다 — 남기면 다음 계정은 서버 설정을 받기 전에 프로브(외부 프로세스)가 뜬다.
        tokenUsageCollectLoaded = false
        // 집중 모드 미러와 서버 맞추기 장부도 계정에 묶인다(v0.2.51). 남기면 다음 계정 화면에 앞 사람의 켜짐이 설정 GET 전까지
        // 뜨고, 날아가던 PATCH 표식이 남아 새 계정의 첫 누름이 영영 서버에 안 간다(한 번에 한 요청 가드).
        // ★ 단계 **기록(defaults)은 지우지 않는다** — 사용자별 키라 남의 화면에 새지 않고, 같은 사람이 다시 로그인하면 1단이 이어진다.
        focusMode = false
        focusModeServerValue = nil
        focusPatchInFlight = nil
        focusExpiryRetryAt = nil
        // 계정이 바뀌면 남의 재화를 물려받지 않게 반드시 비운다. 이 블록이 없으면 로그아웃 후 재로그인 시
        // **남의 잔량 화면이 그대로 떠 있고**, 거기서 [뒤로]를 누르면 ultraPanelOrigin 이 .poke 로 남아
        // 앞 계정 맥락의 콕찌르기가 열린다(blocker UI-1 이 지적한 그 경로다).
        isUltraPanelVisible = false
        ultraPanelOrigin = .home
        // 미션 화면(v0.3.56)도 계정에 묶인다 — 남기면 다음 사람이 로그인하자마자 앞 사람의 이번 주 근무 줄 자리를 연다.
        isMissionPanelVisible = false
        ultraBalance = nil
        ultraBalanceCap = nil
        // 남의 무제한을 물려받으면 새 계정 화면이 잔량 대신 ∞ 를 그린다(위 블록이 막으려던 그것).
        ultraUnlimited = false
        ultraBalanceFailed = false
        missions = []
        missionsLoaded = false
        missionNotice = nil
        streakDays = 0
        streakIncludesToday = false
        lastUltraWalletSyncAt = nil
        // 주간 보상도 계정에 묶인다 — 남기면 새 계정 화면이 남의 이번 주 시간을 그리고, 다음 조회의 "새로 받은 단계" 판정이
        // 남의 장부와 비교돼 받지도 않은 루비를 받았다고 말한다(`WeeklyWorkStatus.newlyGranted`).
        weeklyWork = nil
        lastWeeklyWorkFetchAt = nil
        weeklyWorkFetchOwed = false
        // 도전 미션 · 받기도 계정에 묶인다(v0.3.58) — 남기면 새 계정 화면이 남의 진행 · 남의 [받기]를 그리고(누르면 내 계정으로
        // 나간다), 받음을 되돌리지 않는 병합(`merged(over:)`)이 남의 받음을 내 줄에 덮는다. 레일 배지도 앞 사람의 것이다.
        // 떠 있던 조회 · 받기의 답은 세대 가드가 버린다(떠 있음 표시도 여기서 내린다 — 답이 버려지면 아무도 안 내린다).
        achievements = nil
        achievementsUnavailable = false
        achievementsFailed = false
        achievementsFetchTask = nil
        achievementClaimsInFlight = []
        weeklyClaimInFlight = false
        missionClaimBursts = [:]
        achievementClaimFailedKeys = []
        weeklyClaimFailed = false
        // 일일 미션 받기(v0.3.64)도 같은 이유로 내린다.
        dailyMissionClaimsInFlight = []
        dailyMissionClaimFailedKeys = []
        // 이벤트 미션 받기도 같은 이유로 내린다.
        eventMissionClaimsInFlight = []
        eventMissionClaimFailures = [:]
        achievementsServerClockOffsetMs = 0
        dailyMissionRolloverNoted = nil
        achievementsRefetchAfterInFlight = false
        // 산타 보스전 상태도 계정에 묶인다(0.4.12) — 남기면 새 계정에 앞 사람의 '이미 잡았어요'가 선다. 떠 있음 표시를 여기서 안 내리면
        // (답은 세대 가드가 버리고 아무도 안 내린다) 앱을 껐다 켤 때까지 산타 상태를 다시 안 읽는다.
        santaBossState = nil
        santaBossFetchTask = nil
        lastSantaBossFetchAt = nil
        // 갱신 조정자도 계정에 묶인다. 진행 중이던 갱신 결과가 새 세션에 적용되면 남의 토큰으로 근무를 기록한다.
        sessionRefreshCoordinator.invalidate()
        // 리얼타임 링도 함께 내린다. realtimeApply 가 소켓을 끊고 예약 타이머를 취소하며 realtimeState 를
        // 쓴다 — 여기서 realtimeState 를 직접 대입하면 링과 화면이 갈리고, 갈린 순간 폴링 억제가 거짓말한다.
        realtimeApply(.signedOut)
        realtime.cancelTimers()
        realtimeCatchUpFailedAt = nil
        // 1:1 오목도 계정에 묶인 상태다(v0.3.27). 창을 닫고 판·신청·루비 미러·폴링을 전부 내린다 —
        // 남기면 다음 사람이 앞 사람의 대국 창과 받은 신청 배너를 그대로 본다.
        gomoku.reset()
        // 체스도 같은 이유로 내린다(v0.3.44). 빠뜨리면 다음 사람이 앞 계정의 체스 판을 본다.
        chess.reset()
        // 테트리스도 같은 이유로 내린다(v0.3.60). 빠뜨리면 다음 사람이 앞 계정의 판·신청을 보고, 앞 계정의 판 루프가
        // 새 세션의 토큰으로 보고를 낸다(세대가 막지만 판 자체가 남는다).
        tetris.reset()
        // 아잉 큐브도 같은 이유로 내린다(v0.3.69). 빠뜨리면 다음 사람이 앞 계정의 방·판·초대를 본다.
        rummy.reset()
        // 아잉 뒤집기도 같은 이유로 내린다. 빠뜨리면 다음 사람이 앞 계정의 판·신청을 보고 앞 계정의 폴링이 새 토큰으로 돈다.
        reversi.reset()
        // 아잉 마작도 같은 이유로 내린다(방·판·초대·연습판·장부 판).
        mahjong.reset()
        // 1:1 길건너도 같은 이유로 내린다(판 구동기·신청·장부 판·폴링). 빠뜨리면 다음 사람이 앞 계정의 판을 보고 앞 계정의 보고가 새 토큰으로 돈다.
        crossyDuel.reset()
        alkkagi.reset()
        yut.reset()
        tug.reset()
        hillDuel.reset()
        bumpSoccerDuel.reset()
        tankDuel.reset()
        // 확성기 작성 글·요청 id·정보도 계정에 묶인다(v0.3.51). 남기면 다음 사람이 앞 사람의 글을 보고 그 id 로 묻는다.
        megaphone.reset()
        // 확성기 배너의 큐·필터 id·스로틀도 계정에 묶인다(2026-10-30). 남기면 앞 사람이 받은 확성기 id 로 다음 사람의 줄을 거른다.
        resetMegaphoneBanner()
        // 지난 확성기 목록·문도 계정에 묶인다(2026-11-11). 남기면 다음 사람이 앞 사람의 목록('내가 보낸' 표시 포함)을 본다.
        megaphoneFeed.reset()
        rubyLedger.reset()
        // 뽑기 정보·결과·요청 id 도 계정에 묶인다(v0.3.54).
        resetGachaState()
        // 생일 선물(v0.3.66)도 계정에 묶인다 — 앞 사람의 선물 창 · 다시 열기 카드를 다음 사람이 보지 않게.
        resetCakeGiftState()
        // 별명 편집/쿨타임도 계정에 묶인 상태다. 남기면 새 계정 화면에 앞 사람의 '언제부터 가능' 안내가 뜬다.
        isEditingDisplayName = false
        displayNameDraft = ""
        displayNameNotice = nil
        isDisplayNameNoticeError = false
        // 사진 되돌리기 행도 계정에 묶인 상태다. 남기면 새 계정 화면에 앞 사람의 결과 한 줄이 뜨고,
        // 확인이 열린 채면 다음 사람의 첫 누름이 곧 삭제가 된다.
        resetAvatarRemovalRow()
        displayNameChangedAt = nil
        displayNameAvailableAt = nil
        isDisplayNameLocked = false
        pokePollTask?.cancel()
        pokePollTask = nil
        // 개인 기록(히트맵/회고)과 토큰 순위 월 위치도 함께 비운다(리그·토큰 보드와 동일 규약).
        // 기기 식별자는 계정이 아니라 이 맥의 설정이므로 남긴다. 회고 배너의 '이번 주 봤음'
        // 기록은 계정별 키(retroBannerShownWeekKeyForCurrentUser)라 지울 필요가 없다 — 다음 계정은 자기 키가
        // 비어 있어 그 주 회고를 정상적으로 받고, 원래 계정으로 돌아와도 같은 주에 두 번 뜨지 않는다.
        isInsightsPanelVisible = false
        insightsLoaded = false
        insightsFailed = false
        // 캐릭터 패널도 함께 내린다. 선택값 자체는 **지우지 않는다** — 그건 계정이 아니라 이 맥의 취향이고
        // (UserDefaults 에 산다), 다시 로그인한 사람에게 자기가 고른 캐릭터가 아잉으로 되돌아가 있으면
        // 그건 로그아웃이 한 일 중 아무도 요청하지 않은 것이다.
        isCharacterPanelVisible = false
        // 미니게임 패널·순위·공개 설정도 계정에 묶인다(순위 행은 남의 것, 공개 여부는 그 계정의 선택). 진행 중이던 판은 끝낸다.
        // 로컬 최고기록은 계정별 키(miniGameBestKey 가 userID 를 포함)라 지울 필요가 없다.
        //
        // ★ **별도 창은 깃발만 내려서는 안 닫힌다**(v0.2.48 수정). `isMiniGamePanelVisible` 은 레일 버튼의
        //   하이라이트일 뿐이고, 화면 위의 NSWindow 를 내리는 것은 컨트롤러의 `close()` 하나다.
        //   대입만 하던 시절엔 로그아웃 뒤 **내용이 비워진 창이 그대로 떠 있었다** — 순위가 사라진 채로.
        //   레일 하이라이트만 꺼져서, 그 창을 닫는 유일한 길이 타이틀바 빨간 점이었다.
        //   `close()` 는 멱등이고 창을 파괴하지 않는다(다시 로그인해 열면 같은 자리에 선다).
        //
        //   **제보 창도 같은 규약이었지만 v0.2.50 에 그 창이 사라졌다**(팝오버 하위 패널이 됐다).
        //   패널은 깃발이 곧 화면이라 부를 컨트롤러가 없다 — 이 함정의 절반이 구조적으로 없어진 것이고,
        //   남은 절반(미니게임·설정)에는 그대로 유효하다.
        isMiniGamePanelVisible = false
        CheckMiniGameWindowController.shared.close()
        miniGameInterruptToken += 1
        miniGameBoard = []
        miniGameBoardLoaded = false
        miniGameBoardLoading = false
        miniGameBoardFailed = false
        miniGameYesterdayWinner = nil
        // 역대 순위(v0.3.67)도 남의 행이라 계정에 묶인다. 보기 선택(miniGameBoardScope)은 앱 실행의 것이라 그대로 둔다.
        miniGameAllTimeBoard = []
        miniGameAllTimeLoaded = false
        miniGameAllTimeLoading = false
        miniGameAllTimeFailed = false
        miniGameAllTimeUnavailable = false
        miniGameAllTimeFreshKind = nil
        miniGamePublic = true
        miniGamePublicLoaded = false
        // 토큰은 **계정에 묶인다**(서버가 소유자를 대조한다). 남기면 다음 사람이 앞 사람 토큰으로
        // 제출을 시도해 조용히 거절당한다 — 화면엔 "점수를 못 올렸어요"만 남아 원인을 못 찾는다.
        miniGameRoundToken = nil
        miniGameRoundTokenKind = nil
        miniGameRoundTokenAt = nil
        miniGameRoundGeneration += 1
        // 세대를 올렸으니 떠 있던 요청의 응답은 버려지고 그 defer 는 깃발을 못 내린다 — 여기서 내린다(안 내리면 그 게임의
        // 다음 요청이 "왕복 중"에 영영 막힌다).
        miniGameRoundTokenInFlightKind = nil
        // 인편은 **메모리에서만** 비운다. 영속본은 그 계정의 키에 그대로 남는다 — 같은 사람이 30분 안에 돌아오면
        // 이어서 올린다(남의 계정으로는 키가 달라 안 나간다). 백오프 타이머도 거둔다(다음 사람의 세션으로 밀면 안 된다).
        miniGamePendingSubmits = []
        miniGamePendingSubmitsOwner = nil
        miniGameSubmittingKinds = []
        miniGamePendingRetryTask?.cancel()
        miniGamePendingRetryTask = nil
        miniGameSubmitNotice = nil
        miniGameBrag = nil
        messageReply = nil
        groupChatReply = nil
        // 제보도 계정에 묶인다(v0.2.48). 남기면 다음 사람이 **앞 사람이 쓴 글**을 그대로 본다 —
        // 이 화면이 나르는 것은 순위 숫자가 아니라 사용자가 쓴 문장이라, 누수의 값이 다른 표면과 다르다.
        // 미해결 건수는 관리자 깃발(ultraUnlimited)과 함께 0 으로 내려간다 — 로그아웃한 사람에게 남의 배지를 보여 줄 이유가 없다.
        // v0.2.50 부터 별도 창이 아니라 **팝오버 하위 패널**이라 컨트롤러를 부를 일이 없다 — 깃발 하나면
        // 화면에서 사라진다(창 시절엔 여기서 `close()` 를 함께 불러야 빈 창이 안 남았다).
        isFeedbackPanelVisible = false
        feedbackList = []
        feedbackLoaded = false
        feedbackLoading = false
        feedbackFailed = false
        feedbackNotice = nil
        isSendingFeedback = false
        feedbackOpenCount = 0
        feedbackDraft = ""
        feedbackKind = .bug
        feedbackShowsInbox = false
        feedbackFilter = nil
        expandedFeedbackID = nil
        feedbackNoteDraft = ""
        // 화면 캡처(11-11)도 계정에 묶인다 — 붙여 둔 캡처 · 받아 둔 그림 · 문 상태를 전부 비운다.
        resetFeedbackShotState()
        // 제보 답장 이력(B15 12-08)도 계정에 묶인다 — 이력 · 초안 · 보내는 중 · 안내를 모두 비운다.
        resetFeedbackThreadState()
        // 로그인한 기기(A45 12-08)도 계정에 묶인다. 그리고 맥 기기 등록 장부를 푼다(계약 맥 몫 필수 ①) — 같은 실행에서 다시 로그인하면
        // 그 로그인으로 다시 등록해야 줄의 로그인 고리가 새 로그인을 가리킨다(안 풀면 목록에 '로그아웃됨'으로 보이고 원격으로 빼도 안 끊긴다).
        resetSignedInDevicesState()
        // 내 주간 목표(A48 12-08)도 계정에 묶인다.
        resetPersonalWeeklyGoalState()
        macDeviceRegistration.settledUserID = nil
        macDeviceRegistration.lastAttemptUserID = nil
        macDeviceRegistration.lastAttemptAt = .distantPast
        // 신고 관리 칸(v0.3.34)도 계정에 묶인다 — 신고 목록은 남이 쓴 글(상세·신고된 메시지 원문)이고 미해결 건수는 메뉴바 점을 켠다.
        resetReportAdminState()
        insightsWeekKey = nil
        heatmap = .empty
        retro = nil
        dailyGrid = .empty
        rhythmWeeks = .empty
        rhythmWeekOffset = 0
        // 토큰 잔디도 계정의 것이다(서버 일별 행 + 이 계정으로 올린 로컬 맵) — 다음 계정에 물려주지 않는다.
        tokenDailyGrid = .empty
        showsRetroBanner = false
        // 답장 알림도 계정의 것이다 — 남기면 다음 사람 화면에 앞 사람의 "답장이 왔어요"가 선다.
        // '어디까지 봤는지' 기록은 계정별 키(feedbackReplySeenKeyForCurrentUser)라 지우지 않는다
        // (회고와 같은 근거 — 지우면 원래 계정으로 돌아왔을 때 본 답장이 다시 뜬다).
        showsFeedbackReplyBanner = false
        feedbackReplyLatestAt = nil
        // 미반영 근무 큐(pendingItems)와 진행 중 근무(startedAt/accumulatedSeconds)는 여기서 비우지 않는다.
        // 이 함수는 토큰 만료 강제 로그아웃(refresh token 부재/무효, 저장 세션 재활성 실패)에서도 불리는데,
        // 여기서 비우면 didSet 영속(v0.2.36, check.workQueue.pending)까지 함께 지워져
        // 오프라인에서 쌓인 근무가 영구 소실된다.
        // 대신 위에서 소유 계정(workStateOwnerUserID)을 남겨, 다음 로그인이 다른 계정이면 그때
        // adoptWorkStateOwner 가 큐와 진행 중 근무를 버린다(계정 오염 방지와 재로그인 재생을 양립시킨다).
        // 자동 재개 대상은 계정에 묶인 sessionID 라 함께 끊는다 — 남기면 재로그인한 다른 계정에서
        // 앞 계정의 세션을 새 계정 자격으로 재개하려 들고 RLS 에서 거부된다.
        clearRecentAutoCloseResume()
        tokenBoardMonth = TokenUsageMonthKey.current()
        // 팀원 인사/팀 목표 축하의 세션 상태도 비운다(다음 로그인의 첫 로드에서 인사 폭탄 금지).
        greetingDetector.reset()
        teamGoalComplete = nil
        refreshTask?.cancel()
        refreshTask = nil
        refreshMenuBarTitle()
    }

    /// 로그인이 성립한 직후, 이 맥에 남아 있던 '계정에 묶인 로컬 근무 상태'(미반영 큐·진행 중 근무)의 주인을
    /// 새 세션 소유자로 확정한다. 같은 계정이면 그대로 이어받아 큐가 순서대로 재생되고(오프라인 근무 보존 —
    /// 토큰 만료로 강제 로그아웃된 뒤 다시 로그인한 흔한 경로), 다른 계정이면 여기서 버린다(앞 계정의 근무가
    /// 새 계정 이름으로 서버에 기록되는 오염 금지).
    func adoptWorkStateOwner(_ userID: String) {
        // 큐 항목은 각자 소유자를 달고 있으므로 남의 것만 정확히 골라 버린다.
        pendingItems.removeAll { $0.ownerUserID != userID }
        let previousOwner = workStateOwnerUserID
        workStateOwnerUserID = userID
        guard let previousOwner, previousOwner != userID else { return }
        // 계정이 바뀌었다 — 진행 중 근무와 그에 딸린 로컬 상태를 모두 끊는다.
        // 오목·체스 상태도 앞 계정의 것이다. 로그아웃 경로가 이미 비웠더라도 한 번 더 — 멱등이다.
        gomoku.reset()
        chess.reset()
        tetris.reset()
        rummy.reset()
        reversi.reset()
        mahjong.reset()
        crossyDuel.reset()
        alkkagi.reset()
        yut.reset()
        tug.reset()
        hillDuel.reset()
        bumpSoccerDuel.reset()
        tankDuel.reset()
        megaphone.reset()
        resetMegaphoneBanner()
        megaphoneFeed.reset()
        rubyLedger.reset()
        resetGachaState()
        resetCakeGiftState()
        startedAt = nil
        accumulatedSeconds = 0
        accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: Date())
        currentSessionID = nil
        // 진행 중 세션을 끊었으니 그 세션을 서술하던 흡수 표식과 영속된 소유 ID 도 함께 내린다. 남기면
        // (1) 새 계정으로 시작하는 첫 근무가 (start() 가 다시 내리기 전까지) 남의 세션으로 취급돼 자동 마감·
        // 하트비트에서 빠지고, (2) 앞 계정의 소유 ID 가 남아 새 계정 화면에서 소유권 판정에 쓰인다.
        releaseSessionOwnership()
        longSessionAnchor = nil
        clearLongSessionPrompt()
        sleepBeganAt = nil
        clearRecentAutoCloseResume()
        // 잠자기 마감 정정 마커도 계정에 묶인 관측이다. 남기면 앞 계정 세션의 sleep 정정이 새 계정의
        // 폴링 수용 지점에서 소비를 시도하게 된다(세션 UUID 가 달라 실해는 없지만 관측 자체가 남의 것이다).
        clearPendingSleepClose()
        // 자리 비움 상태도 계정에 묶인 값이다(서버 정책·열린 세션·입력 관측).
        clearAwayState()
        snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
        tickerTask?.cancel()
        tickerTask = nil
        refreshMenuBarTitle()
    }
}

// MARK: - 깨움 결합 게이트 (v0.2.38 M7)

extension WorkTimerStore {
    /// 프로덕션의 네트워크 경로 관측자. 테스트 프로세스에서는 **nil** 이다(defaultTokenVault·LiveRealtimeTransport 와
    /// 같은 판정) — 게이트가 없으면 handleWake 는 예전 순서(즉시 재연결)로 돌고, 게이트 동작은 관측자를 주입한
    /// V0238ClockTests 가 결정적으로 검증한다.
    static func defaultNetworkPath() -> NetworkPathObserving? {
        CheckPanelVisibility.isRunningTests ? nil : LiveNetworkPathObserver()
    }

    /// handleWake 가 세운다. 게이트가 서 있는 동안 **어떤 루프도 서버를 두드리지 않는다**: 만료된 Task.sleep 이 곧바로
    /// 본문을 쏘지 못하게 refresh 루프와 찔림 폴링을 내려 두고, 결합(또는 상한)이 오면 refresh 루프를 **본문 먼저**로
    /// 다시 세운다(단일 tick). 그 본문의 되맞춤 자리에서 리얼타임 `.didWake` 가 나간다(flushWakeRejoinIfPending).
    /// sync 큐(enqueueSync)도 게이트를 기다리므로 잠자기 정정 PATCH 역시 결합 뒤에 나간다.
    func beginWakeGate() {
        // 앞선 게이트가 아직 열리지 않았다면(연속 깨움·다크웨이크) 그것을 버리고 새로 센다 — 두 게이트가 각자
        // 루프를 재시작하면 본문이 두 번 돈다. 붙잡아 둔 루프 표식은 그대로 남아 새 게이트가 되살린다.
        wakeGateTask?.cancel()
        if refreshTask != nil {
            refreshTask?.cancel()
            refreshTask = nil
            refreshLoopHeldByWakeGate = true
        }
        if pokePollTask != nil {
            pokePollTask?.cancel()
            pokePollTask = nil
            pokePollHeldByWakeGate = true
        }
        wakeGateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // 결합 확인 또는 상한 초과 — 어느 쪽이든 진행한다(영구 대기 금지).
            _ = await self.awaitWakeNetwork()
            guard !Task.isCancelled else { return }
            self.wakeGateTask = nil
            self.releaseWakeGate()
        }
    }

    /// 관측자의 결합 대기와 상한 타이머를 경주시킨다. true = 결합 확인, false = 상한 초과. 관측자가 없으면 즉시 true.
    /// 진 쪽은 취소한다 — 관측자 구현은 취소에 응답해야 한다(LiveNetworkPathObserver 는 onCancel 에서 걸쇠를 푼다).
    func awaitWakeNetwork() async -> Bool {
        guard let networkPath else { return true }
        let timeout = wakeGateTimeoutSeconds
        let sleep = wakeGateSleep
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask { await networkPath.waitUntilSatisfied(); return true }
            group.addTask { await sleep(timeout); return false }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }

    /// 게이트가 열렸다. 내려 둔 루프를 되살리고, 미뤄 둔 재연결을 본문 뒤에 배치한다.
    func releaseWakeGate() {
        let resumeRefresh = refreshLoopHeldByWakeGate
        let resumePoke = pokePollHeldByWakeGate
        refreshLoopHeldByWakeGate = false
        pokePollHeldByWakeGate = false
        guard session != nil else {
            // 게이트 도중 로그아웃 — 루프를 되살리지 않는다(다음 로그인이 새로 세운다). 링도 로그아웃 상태라 no-op.
            wakeRejoinPending = false
            realtimeApply(.didWake, at: clock())
            return
        }
        if resumePoke { startPokePolling() }
        if resumeRefresh {
            // 폴링 본문 1회 → 조인 순서: 본문의 되맞춤 자리에서 flushWakeRejoinIfPending 이 `.didWake` 를 넣는다.
            wakeRejoinPending = true
            startRefreshLoopTask(runBodyFirst: true)
        } else {
            // 루프가 없던 프로세스(로그인 직후 루프 시작 전 등) — 본문이 없으니 바로 재연결한다.
            realtimeApply(.didWake, at: clock())
        }
    }

    /// 서 있는 게이트가 열릴 때까지 기다린다(없으면 즉시). 네트워크로 나가는 큐(enqueueSync)가 부른다.
    func awaitWakeGate() async {
        guard let gate = wakeGateTask else { return }
        await gate.value
    }

    /// 게이트가 미뤄 둔 리얼타임 `.didWake` 를 넣는다(refresh 루프 본문의 되맞춤 직후에서 1회). 남은 것이 없으면 no-op.
    func flushWakeRejoinIfPending() {
        guard wakeRejoinPending else { return }
        wakeRejoinPending = false
        realtimeApply(.didWake, at: clock())
    }
}

/// 네트워크 경로 관측자(주입점). 프로덕션은 NWPathMonitor(LiveNetworkPathObserver), 테스트는 스크립트.
protocol NetworkPathObserving: Sendable {
    /// 경로가 satisfied 가 될 때까지 기다린다. 이미 satisfied 면 즉시 돌아온다. **상한은 호출자(스토어)가 건다** —
    /// 구현이 무엇이든 영구 대기가 될 수 없게. 취소되면 satisfied 와 무관하게 돌아와야 한다(상한이 이겼을 때).
    func waitUntilSatisfied() async
}

/// 프로덕션 네트워크 경로 관측자. **호출마다 새 NWPathMonitor** 를 띄워 첫 보고를 진실로 삼는다 — 잠들기 전에 받아 둔
/// satisfied 를 믿지 않기 위해서다(깨움 직후 오래 산 모니터의 currentPath 는 잠들기 전 값을 들고 있을 수 있고, 그 값으로
/// 즉시 진행하면 게이트가 있으나 마나다). 첫 보고는 보통 수 ms 안에 오므로 이미 결합돼 있을 때의 비용은 사실상 0이다.
final class LiveNetworkPathObserver: NetworkPathObserving {
    private let queue = DispatchQueue(label: "check.network-path", qos: .utility)

    func waitUntilSatisfied() async {
        let monitor = NWPathMonitor()
        let latch = ResumeLatch()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                latch.arm(continuation)
                monitor.pathUpdateHandler = { path in
                    guard path.status == .satisfied else { return }
                    latch.fire()
                }
                monitor.start(queue: queue)
            }
            monitor.cancel()
        } onCancel: {
            // 상한이 이겼다(스토어의 task group 이 취소). 매달린 continuation 을 풀어 자식 Task 가 끝나게 한다 —
            // 안 풀면 group 이 자식을 기다리느라 게이트가 영영 안 열린다(영구 대기 금지의 실체).
            latch.fire()
        }
    }
}

/// continuation 을 **정확히 한 번** 재개하는 걸쇠. 재개 요청이 arm 보다 먼저 와도(이미 취소된 Task) 잃지 않는다.
private final class ResumeLatch: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    private var fired = false

    func arm(_ continuation: CheckedContinuation<Void, Never>) {
        lock.lock()
        if fired {
            lock.unlock()
            continuation.resume()
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func fire() {
        lock.lock()
        guard !fired else {
            lock.unlock()
            return
        }
        fired = true
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume()
    }
}

/// 종료 대기용 단일-resume 장벽. sync 완료와 타임아웃 두 경로가 경쟁하되 continuation은 정확히
/// 한 번만 resume되도록 메인 액터에서 직렬화한다(nil로 만들어 재-resume을 무시).
@MainActor
private final class QuitBarrier {
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}

/// 서버 미반영 근무 조작 한 건. 조작 종류와 그 조작이 속한 세션 정보를 함께 담아, 큐가 나중에 드레인할 때
/// currentSessionID/startedAt 의 이후 변화와 무관하게 정확히 재생되도록 한다(오프라인 복구 정합성).
/// Codable 인 이유: 큐는 defaults 에 영속한다(pendingWorkQueueKey) — 오프라인 중 앱 종료/크래시 생존.
struct PendingWorkItem: Equatable, Codable {
    let id: UUID
    let operation: PendingWorkOperation
    let sessionID: String
    let sessionStartedAt: Date?
    let endedAt: Date?
    /// 이 항목을 만든 계정의 userID. 강제 로그아웃은 큐를 남기므로(오프라인 근무 보존), 다음 로그인 때
    /// 소유자가 다른 항목만 골라 버리는 데 쓴다(앞 계정 근무가 새 계정 이름으로 기록되는 오염 금지).
    let ownerUserID: String?
    /// 자동 마감이면 그 사유(서버 어휘). 사용자가 누른 종료는 nil 이고, 그때 서버로 나가는 요청은
    /// v0.2.34 와 바이트가 같다. 큐에 실어 나르는 이유는 오프라인 재생 때문이다 — 재생 시점에는
    /// 스토어의 근무 상태가 이미 다음 세션으로 넘어가 있어 사유를 되살릴 방법이 없다.
    /// `.reopen` 에서는(0.4.9) **이 항목이 저절로 끝난 근무의 30분 이어 가기**라는 표지이자 그 마감 사유다(nil = 직접 끈 근무의
    /// 5분 이어 가기 — 예전 그대로). 표지가 있으면 되열기 전에 서버의 그 행을 id 로 읽어 정말 저절로 닫힌 그대로인지 본다
    /// (`WorkTimerStore.autoClosedRowAllowsResume`). 서버로 이 값을 보내지는 않는다(`.reopen` 은 ended_at 을 null 로 할 뿐이다).
    let autoCloseReason: AutoCloseReason?
    /// `.reopen`(0.3.89) 전용: 사용자가 [근무 시작]을 누른 시각. 서버가 그 세션을 다시 열 수 없을 때(그새 지워졌거나
    /// 사이에 다른 기기 근무가 있었다) 이 시각으로 새 근무를 연다. 옛 큐(키 없음)는 nil 로 읽힌다.
    let resumeRequestedAt: Date?

    init(
        id: UUID,
        operation: PendingWorkOperation,
        sessionID: String,
        sessionStartedAt: Date?,
        endedAt: Date?,
        ownerUserID: String? = nil,
        autoCloseReason: AutoCloseReason? = nil,
        resumeRequestedAt: Date? = nil
    ) {
        self.id = id
        self.operation = operation
        self.sessionID = sessionID
        self.sessionStartedAt = sessionStartedAt
        self.endedAt = endedAt
        self.ownerUserID = ownerUserID
        self.autoCloseReason = autoCloseReason
        self.resumeRequestedAt = resumeRequestedAt
    }
}

/// 근무 중 잠자기에 들어간 순간의 관측 스냅샷(v0.2.36). willSleep 에서 영속하고, 서버가 그 세션을
/// abandoned 로 먼저 마감해 둔 것을 발견한 쪽(깨어남 순서 불문 — 폴링 수용 지점·다음 실행)이
/// 이 값으로 sleep 정정을 큐에 실은 뒤 지운다. 세션이 정상 경로로 닫히면 그 자리에서 지운다.
struct PendingSleepClose: Codable, Equatable {
    let sessionID: String
    let sessionStartedAt: Date
    let sleepBeganAt: Date
    let lastInputAt: Date?
}

extension WorkTimerStore {
    /// 1:1 대기방에서 선 판을 그 게임 스토어에 넘긴다(이 기기가 연 판 장부에 적고 판을 다시 읽는다 → 원래 길이 창을 띄운다).
    func adoptDuelRoomMatch(_ game: DuelRoomGame, matchID: String) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch game {
            case .gomoku: await self.gomoku.adoptRoomMatch(matchID)
            case .chess: await self.chess.adoptRoomMatch(matchID)
            case .tetris: await self.tetris.adoptRoomMatch(matchID)
            case .reversi: await self.reversi.adoptRoomMatch(matchID)
            case .crossyDuel: await self.crossyDuel.adoptRoomMatch(matchID)
            case .alkkagi: await self.alkkagi.adoptRoomMatch(matchID)
            case .hillDuel: await self.hillDuel.adoptRoomMatch(matchID)
            case .bumpSoccer: await self.bumpSoccerDuel.adoptRoomMatch(matchID)
            case .tankDuel: await self.tankDuel.adoptRoomMatch(matchID)
            }
        }
    }
}
