import AppKit
import CheckCore
import Foundation
import Observation
import os

// MARK: - 판 1 부트 주기 · 옛 판 막기 (그룹 개편 맥 M5)
//
// 근거: 계약 판 1 §7-2(새 판은 실행 · 앞으로 올 때 · 5분마다 · app_config 신호 때 다시 묻고, 426 이면 막기 화면) ·
// §7-3 A(서버 문지기 — HTTP 426 · code AING_UPDATE_REQUIRED) · §13-2 ◇30(gate 'probe' 는 사용자에게 꺼진 것) ·
// ◇33(426 본문 고정 — 상태 · code 둘 중 하나만 보여도 막기) · ◇42(로그인 뒤에는 app_bootstrap 이 client_release 를 이긴다),
// 설계 정본 restructure-1125/mac/checkcore-group-layer.md §2-2(걸쇠 · 막힌 동안의 동작) · §2-3(막기 규칙 · 부르는 때),
// 만들기 계획 r4/build-plan.md §2-2 M5(막기 화면 — 본보기 AppStoreEditionRetirement.swift).
//
// 판정은 CheckCore `UpdateGate.decide` 한 곳이다(맥 · 아이폰 · 안드로이드 같은 규칙). 여기서 하는 일은 셋뿐이다:
//  (1) 재료를 모은다 — 로그인 뒤 `app_bootstrap`(→ `store.appBootstrap`), 로그인 전 · 426 직후 `client_release('macos')`,
//      그리고 서비스의 426 걸쇠(`service.updateRequiredLatch`).
//  (2) 결과를 관찰 값 하나(`UpdateGateState.block`)로 내놓는다 — 팝오버 막기 화면(`UpdateGatedMenuContent`)과 메뉴바 점이 읽는다.
//  (3) 막힌 동안 서버로 가는 맥의 자리를 세운다(아래 목록 — 각 자리에 이 파일을 가리키는 주석이 있다).
//
// 막힌 동안(서버가 이 판을 거절 중 · 또는 내 판 < min_build) — 설계 §2-2 '동작(세 기기 같음)':
//  · 팝오버는 막기 화면 하나만 그린다. 다른 화면(레일 · 패널 · 설정 문)으로 가는 길이 없다.
//  · **로그아웃하지 않는다.** 426 의 처분은 `.transient`(AuthErrorRules)라 토큰 갱신 실패 경로도 세션을 지우지 않는다.
//    업데이트한 판이 같은 로그인으로 곧바로 이어 쓴다.
//  · **오프라인 대기열을 버리지 않는다** — 내보내기만 멈춘다(`runPendingSync` 의 가드). 큐는 디스크(pendingWorkQueueKey)에
//    있어 풀리면 다음 박자가, 업데이트하면 새 판이 그대로 이어 보낸다.
//  · **폴링 · 하트비트를 멈춘다** — 30초 박자 본문(대기열 · work_tick · 리그 · 토큰 · 리밋)을 통째로 건너뛰고
//    (`startRefreshLoopTask` → `holdRefreshLoopForUpdateBlock`), 찌르기 폴링(`localExpiryTick`) · 팀 재확정도 쉰다.
//    보내 봐야 문지기가 426 으로 막고, 실패마다 푸터 문구 · 재시도만 돈다.
//  · **새 근무 쓰기를 멈춘다** — 근무를 새로 열지 않는다(`start()` — 단축키 · 넛지 · 5분 이어 가기 모두 그 문을 지난다).
//    **이미 보낸 것은 그대로다**: 서버에 열린 세션 · 올라간 기록을 닫거나 되돌리지 않는다. 하트비트가 멈춘 열린 세션은
//    서버 방치 마감(10분)이 평소처럼 닫는다 — 오프라인 맥과 같은 결과다.
//  · 부트만은 5분마다 계속 묻는다 — 서버가 되돌리면(switch_off · min_build 내림) 그 2xx 가 걸쇠를 비우고
//    (`SupabaseWorkService.loadBootstrap`) 다음 판정에서 막기가 풀린다. 걸쇠는 메모리 값이라 앱을 다시 켜도 풀린다.
//  · 업데이트 안내 · 공지(app_latest_release · app_current_notice — 문지기 허용 경로)는 지금 주기 그대로 돈다.
//  · 실시간 소켓 · 로그인 토큰 갱신(GoTrue)은 문지기 밖이라 그대로 둔다(계약 §7-3 A '그대로 둔다'). 신호 뒤 재조회가
//    426 을 받아도 걸쇠가 다시 설 뿐이다.
//
// 막지 않는 때: 서버 함수가 없거나(옛 서버 — fetch 가 nil · loadBootstrap 이 legacyFallback) 응답이 없으면(네트워크 · 5xx)
// 막지 않는다 — 지금 판과 똑같이 돈다. 빌드를 모르는 개발 빌드는 서버에 묻지 않는다(판 비교로는 막지 않는다). 다만 걸쇠는
// 개발 빌드도 읽는다 — block 서버가 판 없는 개발 빌드를 막는 것은 받아들임(계약 §13-6 N 맥 Q39).
// `gate` 칸('off' · 'probe' · 'block')은 판정에 쓰지 않는다 — 막기는 min_build 와 426 만 가른다. 그래서 'probe' 는
// 자연히 꺼진 것이다(◇42 '새 판은 gate=probe 를 off 로 본다'). block 이라도 내 판이 min_build 이상이면 문지기가 통과시킨다.

/// 막기 상태 한 벌(관찰 가능 — 팝오버 막기 화면 · 메뉴바 점이 읽는다). 값을 바꾸는 곳은 `WorkTimerStore.reevaluateUpdateGate()` 하나다.
/// 스토어의 저장 칸 하나(`updateGate`)로만 붙는다 — 병렬 갈래(근무 쓰기 · 그룹 화면)와 스토어 파일이 덜 겹치게.
@Observable
@MainActor
final class UpdateGateState {
    /// 지금 막혔으면 그 내용(nil = 열림).
    private(set) var block: UpdateBlock?
    /// 마지막으로 받은 `client_release('macos')` — 로그인 전, 그리고 로그인 뒤 426 을 받은 직후(허용 경로). 로그인 뒤 부트가
    /// 2xx 로 오면 비운다(◇42 — 부트가 이긴다. 남기면 서버가 min_build 를 내려도 낡은 값이 계속 막는다).
    @ObservationIgnored var clientRelease: ClientRelease?
    /// 마지막 서버 조회 **시도** 시각(실패도 친다 — 꺼진 망에서 30초 박자마다 두드리지 않게. `UpdateCheckStore` 와 같은 규약).
    @ObservationIgnored var lastRefreshAt: Date?
    /// 그 조회 때의 사람(nil = 로그인 전). 로그인 · 로그아웃 · 계정 전환이면 5분을 기다리지 않고 다시 묻는다.
    @ObservationIgnored var lastRefreshUserID: String?
    /// 도는 조회(한 번에 하나).
    @ObservationIgnored var refreshTask: Task<Void, Never>?
    /// 조회가 도는 사이 `app_config` 신호가 왔다 — 끝나면 한 번 더 묻는다(그 신호 뒤의 값을 놓치지 않게).
    @ObservationIgnored var rerunAfterRefresh = false
    /// 30초 박자(실행 때 한 번 건다 — `startClientGateCycle`).
    @ObservationIgnored var cycleTask: Task<Void, Never>?
    @ObservationIgnored var observers: [NSObjectProtocol] = []

    var isBlocked: Bool { block != nil }

    /// 판정 결과를 담는다. 바뀌었으면 참(같은 값을 다시 대입해 관찰자를 깨우지 않는다).
    @discardableResult
    func apply(_ decision: UpdateGateDecision) -> Bool {
        let next: UpdateBlock?
        switch decision {
        case .open: next = nil
        case .blocked(let block): next = block
        }
        guard next != block else { return false }
        block = next
        return true
    }
}

extension WorkTimerStore {
    /// 부트를 다시 묻는 주기(계약 §7-2 '5분마다').
    static let clientGateRefreshInterval: TimeInterval = 300
    /// 걸쇠를 읽는 박자(설계 §2-2 '맥은 30초 박자'). 서버를 치지 않는다 — 잠금 아래 메모리 값 하나다.
    static let clientGateBeatInterval: TimeInterval = 30
    /// 앞으로 올 때(팝오버 열기 · 앱 활성화) 다시 묻는 최소 간격 — 여닫이마다 치지 않게(`UpdateCheckStore.serverOpenThrottle` 과 같은 값).
    static let clientGateForegroundThrottle: TimeInterval = 60

    static let updateGateLogger = Logger(subsystem: "kingcheck", category: "updateGate")

    /// 다시 묻는 계기(계약 §7-2 · 설계 §2-3 '부르는 때').
    enum ClientGateTrigger: Equatable {
        /// 30초 박자 — 5분이 됐거나 사람이 바뀌었을 때만 묻는다(그 밖엔 걸쇠만 읽는다).
        case beat
        /// 로그인 · 실행 때 저장 세션이 살아남(`startStatusRefreshLoop`) — 사람이 바뀌었으면 바로 묻는다.
        case signedIn
        /// 앱이 앞으로 옴(팝오버 열기 · 앱 활성화) — 1분 하한.
        case foreground
        /// 실시간 `app_config` 신호(공용 갈래가 이벤트를 더하면 `handleAppConfigSignal` 을 부른다) — 하한 없이 바로.
        case appConfigSignal
    }

    /// 막혔는가(근무 쓰기 · 폴링 자리가 읽는 한 줄).
    var isBlockedForUpdate: Bool { updateGate.isBlocked }

    /// 걸쇠 · 판 정보 · 부트로 다시 판정한다(서버를 치지 않는다). 막힘 ↔ 열림이 바뀐 순간을 남긴다.
    /// 로그인 전에는 사람 부트를 재료로 쓰지 않는다 — 지난 사람의 min_build 로 막지 않게.
    @discardableResult
    func reevaluateUpdateGate() -> UpdateGateDecision {
        let decision = UpdateGate.decide(
            myBuild: service.clientIdentity?.build,
            release: updateGate.clientRelease,
            bootstrap: session == nil ? nil : appBootstrap,
            refusal: service.updateRequiredLatch.snapshot
        )
        let wasBlocked = updateGate.isBlocked
        if updateGate.apply(decision) {
            if case .blocked(let block) = decision, !wasBlocked {
                let reason = block.reason == .serverRefused ? "서버 거절(426)" : "min_build \(block.minBuild ?? -1)"
                Self.updateGateLogger.notice("막기 시작: \(reason, privacy: .public)")
            } else if !updateGate.isBlocked {
                Self.updateGateLogger.notice("막기 풀림")
            }
        }
        return decision
    }

    /// 30초 박자 본문 맨 앞에서 부른다(`startRefreshLoopTask`). 걸쇠를 이 박자에 읽고, 막혔으면 참 — 본문을 건너뛴다.
    func holdRefreshLoopForUpdateBlock() -> Bool {
        reevaluateUpdateGate().isBlocked
    }

    /// 이 계기로 지금 서버에 다시 물을 때인가.
    func clientGateRefreshDue(_ trigger: ClientGateTrigger, now: Date) -> Bool {
        guard let last = updateGate.lastRefreshAt else { return true }
        // 로그인 · 로그아웃 · 계정 전환: 부트는 사람마다다(모드 · 문 · me).
        if updateGate.lastRefreshUserID != session?.userID { return true }
        let elapsed = now.timeIntervalSince(last)
        switch trigger {
        case .appConfigSignal: return true
        case .foreground: return elapsed >= Self.clientGateForegroundThrottle
        case .beat, .signedIn: return elapsed >= Self.clientGateRefreshInterval
        }
    }

    /// 다시 묻기를 건다(한 번에 하나). 때가 아니면 걸쇠만 다시 읽는다. 빌드를 모르면(개발 빌드) 묻지 않는다.
    func requestClientGateRefresh(_ trigger: ClientGateTrigger, now: Date = Date()) {
        guard service.clientIdentity != nil else {
            reevaluateUpdateGate()
            return
        }
        if updateGate.refreshTask != nil {
            if trigger == .appConfigSignal { updateGate.rerunAfterRefresh = true }
            return
        }
        guard clientGateRefreshDue(trigger, now: now) else {
            reevaluateUpdateGate()
            return
        }
        updateGate.refreshTask = Task { @MainActor [weak self] in
            await self?.refreshClientGate(now: now)
            guard let self else { return }
            self.updateGate.refreshTask = nil
            if self.updateGate.rerunAfterRefresh {
                self.updateGate.rerunAfterRefresh = false
                self.requestClientGateRefresh(.appConfigSignal)
            }
        }
    }

    /// 실시간 `app_config` 신호 자리(계약 §7-2 '`app_config` 신호 때'). 공용 갈래가 개인 채널 이벤트를 더하면 여기를 부른다.
    func handleAppConfigSignal() {
        requestClientGateRefresh(.appConfigSignal)
    }

    /// 서버에 한 번 묻고 다시 판정한다. 로그인 뒤 = `app_bootstrap`(→ `appBootstrap`), 로그인 전 = `client_release('macos')`.
    ///
    /// - 함수가 없는 서버: 부트는 `.legacyFallback`(= 지금 화면), client_release 는 nil → 막지 않는다.
    /// - 응답 없음(네트워크 · 5xx · 취소): 지난 값을 둔다 — 새로 막지 않고, 막혀 있으면 그대로.
    /// - 426: 걸쇠는 서비스가 이미 세웠다. 화면에 쓸 판 정보(새 버전 · 받을 곳)를 허용 경로 `client_release` 로 다시 읽는다(설계 §2-3).
    /// - 부트 2xx(status ok): 서비스가 걸쇠를 비운다(서버가 되돌림) → 아래 판정에서 풀린다.
    func refreshClientGate(now: Date = Date()) async {
        guard service.clientIdentity != nil else {
            reevaluateUpdateGate()
            return
        }
        // 실행 킥(저장 세션 활성화)이 토큰을 돌리는 중이면 먼저 기다린다 — 돌리기 전 토큰으로 나갔다가 401 이면 같은 낡은
        // refresh token 으로 두 번째 갱신을 치게 된다(`activateStoredSession` 과 같은 까닭).
        if let launchActivationTask { await launchActivationTask.value }
        updateGate.lastRefreshAt = now
        updateGate.lastRefreshUserID = session?.userID
        if session != nil {
            let generation = sessionGeneration
            do {
                let boot = try await withSessionRetry { activeSession in
                    try await service.loadBootstrap(accessToken: activeSession.accessToken)
                }
                guard generation == sessionGeneration else { return }
                if appBootstrap != boot { appBootstrap = boot }
                updateGate.clientRelease = nil
            } catch SupabaseWorkServiceError.updateRequired {
                guard generation == sessionGeneration else { return }
                await refreshClientRelease()
            } catch {
                // 응답 없음 — 지난 값을 둔다.
            }
        } else {
            // 로그인 전: 사람 부트는 없다. 지난 사람의 부트(모드 · 문 · 막기 기준)를 남기지 않는다 — 화면은 지금 화면(legacy).
            if appBootstrap != nil { appBootstrap = nil }
            await refreshClientRelease()
        }
        reevaluateUpdateGate()
    }

    /// `client_release('macos')`(anon · 문지기 허용 경로). nil = 이 서버에 함수가 없다 → 판 정보 없음(막지 않음).
    /// 옛 서버에 그 함수가 있어도 'macos' 줄이 없으면 `unknown_platform` 이고, 판정이 막지 않는다.
    private func refreshClientRelease() async {
        do {
            let release = try await service.fetchClientRelease(for: .macos)
            if updateGate.clientRelease != release { updateGate.clientRelease = release }
        } catch {
            // 응답 없음 — 지난 값을 둔다.
        }
    }

    /// 실행 때 한 번 건다(AppDelegate — 로그인 전에도 돈다). 30초 박자: 걸쇠를 읽고, 5분이 됐거나 사람이 바뀌었으면 다시 묻는다.
    /// 앱이 앞으로 올 때(활성화)도 묻는다(1분 하한). 깨어남은 박자가 맡는다 — 잠든 동안 5분이 지났으면 깬 뒤 첫 박자에 묻는다.
    /// 시험은 이 함수를 부르지 않고 `requestClientGateRefresh` · `refreshClientGate` 를 직접 부른다.
    func startClientGateCycle(beat: TimeInterval = WorkTimerStore.clientGateBeatInterval,
                              notificationCenter: NotificationCenter = .default) {
        guard updateGate.cycleTask == nil else { return }
        let observer = notificationCenter.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.requestClientGateRefresh(.foreground) }
        }
        updateGate.observers.append(observer)
        updateGate.cycleTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.requestClientGateRefresh(.beat)
                try? await Task.sleep(for: .seconds(beat), tolerance: .seconds(beat / 6))
            }
        }
    }
}
