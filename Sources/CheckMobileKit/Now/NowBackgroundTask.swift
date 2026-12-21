import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 〔1.0.27 · 기능 조사 12-18 2번〕 '아직 근무 중이에요?' 알림을 누르고 곧바로 앱을 내려도 근무 확인 신호 왕복이 끝까지 가게,
/// 시스템에 짧은 마무리 시간을 청한다(iOS `beginBackgroundTask`). 돌려준 닫개를 왕복이 끝나면 부른다(두 번 불러도 한 번만 닫는다).
/// macOS 시험 빌드에서는 아무것도 안 한다.
@MainActor
enum NowBackgroundTask {
    static func begin(_ name: String) -> @MainActor @Sendable () -> Void {
        #if canImport(UIKit)
        let token = NowBackgroundTaskToken()
        token.id = UIApplication.shared.beginBackgroundTask(withName: name) {
            MainActor.assumeIsolated { token.end() }
        }
        return { token.end() }
        #else
        return {}
        #endif
    }
}

#if canImport(UIKit)
@MainActor
private final class NowBackgroundTaskToken {
    var id: UIBackgroundTaskIdentifier = .invalid

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
#endif
