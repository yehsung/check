import CheckCore
import Foundation

// MARK: - 로그아웃 · 앱 끄기 전에 한 번 묻고, 못 보낸 근무 기록을 보낸 뒤 나가기(맥 셋째 판 §3 · 둘째 판 h4)
//
// 새로고침 바로 옆 로그아웃 · 앱 끄기 아이콘이 묻지 않고 실행됐다. 근무 중이면 '근무 종료' 없이 끊기고, 직접 누른 로그아웃은
// 인터넷이 끊긴 동안 쌓여 아직 서버에 못 보낸 근무 기록까지 지웠다(`signOut` 이 `pendingItems = []` 로 큐를 버린다 —
// 저절로 로그아웃될 땐 남겨 두는데). 그래서 팝오버의 로그아웃은 이 길을 지난다:
//   큐브 판 기권(있으면) → 근무 중이면 '근무 종료'(stop) → 큐를 다 보낼 때까지(최대 5초) → signOut.
// 다 못 보냈으면(오프라인 · 실패) **기록을 버리지 않고** 멈춘다 — 화면이 '연결되면 다시 눌러 주세요'와 빨간
// [기록 버리고 로그아웃]을 세운다. 그 단추만 예전 `signOut`(큐를 버림)을 탄다. `signOut` 자체는 그대로다(계정 지우기 · 그 단추가 쓴다).

/// 푸터 줄에서 한 번 묻는 일.
enum FooterConfirmKind: Equatable, Sendable {
    case signOut
    case quit
}

/// 푸터 줄 상태 — 평소(아이콘) · 묻는 중 · 보내는 중 · 못 보냄.
enum FooterConfirmState: Equatable, Sendable {
    case idle
    case ask(FooterConfirmKind)
    case sending
    case failed
}

/// 묻는 글 한 벌(한 줄로 짧게 — 둘째 판 h4 '팝오버 확인 줄에 계정 주소를 넣던 덧붙임은 뺐다').
enum FooterConfirmText {
    static let askSignOut = "로그아웃할까요?"
    static let askSignOutWorking = "로그아웃하면 근무가 끝나요"
    static let askQuitWorking = "끄면 근무가 끝나요"
    static let askQuitGame = "끄면 지금 판에서 나가요"
    static let sending = "못 보낸 기록을 보내는 중…"
    static let failed = "연결되면 다시 눌러 주세요"
    static let cancel = "취소"
    static let signOut = "로그아웃"
    static let quit = "끄기"
    static let discardAndSignOut = "기록 버리고 로그아웃"

    static func ask(_ kind: FooterConfirmKind, isWorking: Bool) -> String {
        switch kind {
        case .signOut: return isWorking ? askSignOutWorking : askSignOut
        case .quit: return isWorking ? askQuitWorking : askQuitGame
        }
    }
}

extension WorkTimerStore {
    /// 못 보낸 기록을 기다리는 최대 시간(초).
    static let gracefulSignOutDrainSeconds: TimeInterval = 5

    /// 이 맥이 연 근무가 돌고 있다(흡수한 남의 맥 근무는 끄거나 로그아웃해도 그 맥에서 이어진다).
    var hasOwnRunningWork: Bool { startedAt != nil && !adoptedRemoteSession }

    /// 앱 끄기를 한 번 물어야 하는가 — 근무 중이거나 큐브 판 중일 때만(평소엔 묻지 않고 끈다).
    var quitNeedsConfirm: Bool {
        hasOwnRunningWork || RummyExitPolicy.needsExitLeave(rummy)
    }

    /// 근무를 마치고 못 보낸 기록을 다 보낸 뒤 로그아웃한다. 다 보냈으면(또는 그 사이 다른 길이 이미 로그아웃했으면) 참,
    /// 못 보냈으면 **로그아웃하지 않고** 거짓 — 기록은 큐에 그대로 남는다.
    @discardableResult
    func signOutGracefully(drainTimeout: TimeInterval = WorkTimerStore.gracefulSignOutDrainSeconds) async -> Bool {
        let generation = sessionGeneration
        // 큐브 판 기권은 그 앞에(둘째 판 h4 — `RummyExitFlow.signOutLeavingRummy` 와 같은 이탈 · 최대 2초).
        if RummyExitPolicy.needsExitLeave(rummy) {
            _ = await rummy.leaveForExit(reason: .signOut)
            guard generation == sessionGeneration else { return true }
        }
        // 근무 중이면 '근무 종료'로 먼저 마친다 — 끝난 근무가 큐에 실린다.
        if hasOwnRunningWork { stop(now: clock()) }
        let drained = await drainPendingWork(timeout: drainTimeout)
        // 기다리는 사이 강제 로그아웃 · 계정 전환이 세션을 바꿨으면 두 번 내리지 않는다.
        guard generation == sessionGeneration else { return true }
        guard drained else { return false }
        signOut()
        return true
    }

    /// 큐를 보내 보고, 다 비었으면 참. `timeout` 이 지나면 기다리기만 멈춘다(보내기는 계속 — 큐는 디스크에 남는다).
    func drainPendingWork(timeout: TimeInterval) async -> Bool {
        guard !pendingItems.isEmpty else { return true }
        guard session != nil else { return false }
        let once = DrainOnce()
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            Task { @MainActor [weak self] in
                await self?.retryPendingSync()
                once.finish(self?.pendingItems.isEmpty ?? false, continuation)
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                // 시간이 끝났을 때도 큐를 본다 — 보내기 Task 는 큐를 비운 뒤에도 그룹 현황 새로 받기(`refreshTeamStatus`)나 앞선 박자를
                // 기다리느라 늦게 끝날 수 있다. 그때 '못 보냈다'고 하면 다 보냈는데도 '연결되면 다시 눌러 주세요'가 선다.
                once.finish(self?.pendingItems.isEmpty ?? false, continuation)
            }
        }
    }
}

/// 두 갈래(보내기 끝 · 시간 끝) 중 먼저 온 것만 답한다.
@MainActor
private final class DrainOnce {
    private var done = false

    func finish(_ value: Bool, _ continuation: CheckedContinuation<Bool, Never>) {
        guard !done else { return }
        done = true
        continuation.resume(returning: value)
    }
}
