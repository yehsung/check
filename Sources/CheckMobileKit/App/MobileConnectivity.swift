import Foundation
import Observation

// 〔1.0.25 · B44 · 대표 #d_xxaXcoQz8DFj〕 쓰는 도중 인터넷이 끊겼다 돌아오면 **바로** 다시 연결하고(실시간 · 지금 탭 새로 받기 —
// 예전엔 실시간 최대 30초 · 지금 탭 다음 주기까지 기다렸다), 끊긴 동안 탭 화면 위에 '연결 끊김' 한 줄을 보인다.
// 세 기기 가운데 안드로이드 판 14가 먼저 만들었다(f4a4b872 — 인계 `.claude/feature-survey-1206/android/android-v14-b44-done.md`).
// 규칙 · 글자는 그쪽 `PhoneConnectivity.kt` 와 같다. 망을 지켜보는 일은 iOS 어댑터(`MobileNetworkMonitor` — NWPathMonitor)가 하고,
// 판단은 여기서 해서 맥 스위트가 잰다. 서버 고침 없음.

/// 세 기기 같은 글자(정본 = 안드로이드 `ConnectivityText`).
package enum MobileConnectivityText {
    /// 탭 화면 위 한 줄.
    package static let offline = "인터넷 연결이 끊겼어요"
}

package enum MobileConnectivityRules {
    /// 끊긴 뒤 한 줄을 띄우기까지 기다림(초). 와이파이 ↔ 모바일 데이터 갈아타기처럼 잠깐 끊겼다 바로 붙는 경우에 깜박이지 않게.
    /// 돌아오면 기다림 없이 곧바로 내린다.
    package static let offlineGraceSeconds: TimeInterval = 2
}

/// 망 상태 한 칸. 어댑터가 `networkDidChange(online:)` 로 알린다(같은 값이 거듭 와도 된다). 처음 보고 전에는 모른다(nil) — 모르면 한 줄을 띄우지 않는다.
/// 끊김 → 이어짐으로 **바뀐 순간에만** `onReturn` 을 부른다(처음 보고가 이어짐인 것은 '돌아옴'이 아니다 — 앱이 막 켜졌다).
@MainActor
@Observable
package final class MobileConnectivity {
    /// 마지막으로 들은 망 상태(nil = 아직 모름).
    package private(set) var isOnline: Bool?
    /// 탭 화면 위 '연결 끊김' 한 줄을 보일지. 끊긴 지 `offlineGraceSeconds` 가 지나야 참.
    package private(set) var showsOfflineLine = false

    /// 끊겼다가 돌아온 순간(앱 모델이 실시간 · 지금 탭을 바로 다시 붙인다).
    @ObservationIgnored package var onReturn: (@MainActor () -> Void)?
    /// 한 줄 기다림의 잠(시험은 문으로 바꾼다 — 취소를 모르는 대역이어도 표지가 거른다).
    @ObservationIgnored package var graceSleep: @MainActor (TimeInterval) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(seconds))
    }
    @ObservationIgnored private var graceTask: Task<Void, Never>?
    @ObservationIgnored private var graceToken = 0

    package init() {}

    /// 진행 중인 한 줄 기다림(시험이 기다린다).
    package var pendingGrace: Task<Void, Never>? { graceTask }

    package func networkDidChange(online: Bool) {
        let was = isOnline
        guard was != online else { return }
        isOnline = online
        graceToken += 1
        graceTask?.cancel()
        graceTask = nil
        if online {
            if showsOfflineLine { showsOfflineLine = false }
            if was == false { onReturn?() }
        } else {
            let token = graceToken
            graceTask = Task { [weak self] in
                guard let self else { return }
                await self.graceSleep(MobileConnectivityRules.offlineGraceSeconds)
                guard self.graceToken == token else { return }
                self.graceTask = nil
                if self.isOnline == false { self.showsOfflineLine = true }
            }
        }
    }
}
