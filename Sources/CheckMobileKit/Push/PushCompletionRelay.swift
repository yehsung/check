import Foundation

/// 시스템 알림 콜백(`UNUserNotificationCenterDelegate`)의 **완료 처리기를 메인 스레드에서** 부르는 다리.
///
/// 〔12-06 · 대표 "메세지 알림와서 누르면 안들어가지고 튕기는"〕 UIKit 은 알림 응답(`didReceive`)의 완료 처리기 안에서,
/// 장면이 아직 앞에서 활성이 아니고 앱도 활성으로 가는 중이 아니면(잠금 화면 · 알림 센터에서 누름, 콜드 실행 복원 중 나감 등)
/// 메인 스레드인지 단언한다 — 아니면 'Call must be made on main thread'(NSInternalInconsistencyException)로 앱이 꺼진다.
/// 예전 어댑터는 `nonisolated … async` 증인이었다. 그 꼴은 Swift 가 만든 썽크가 본문을 마친 뒤 **일반 실행자 스레드에서**
/// 완료 블록을 부른다(build 39 바이너리 · 시뮬레이터 실측 5/5). 그래서 완료 처리기 판으로 받고, 일은 메인 액터에서 끝낸 뒤
/// 완료도 메인 액터에서 부른다. `@MainActor async` 증인은 Swift 6 에서 컴파일되지 않는다(보내기 불가 값이 경계를 넘는다).
///
/// 플랫폼과 무관하게 둔다 — iOS 전용 어댑터는 맥 스위트가 컴파일하지 않지만 이 다리는 `swift test` 로 스레드를 잰다.
package enum PushCompletionRelay {
    /// `work` 를 메인 액터에서 돌리고, 끝나면 그 값으로 `completion` 을 **메인 스레드에서** 한 번 부른다.
    /// `work` 가 안에서 다른 실행자로 건너가도(서버 호출 · 대기) 완료는 메인으로 돌아와서 부른다.
    package static func run<Value: Sendable>(
        _ work: @escaping @MainActor @Sendable () async -> Value,
        completion: @escaping (Value) -> Void
    ) {
        let done = Completion(completion)
        Task { @MainActor in
            let value = await work()
            done.call(value)
        }
    }

    /// 시스템이 넘긴 완료 블록은 보내기 가능(Sendable) 표시가 없다 — 메인 액터 안에서 한 번만 부르므로 상자에 담아 건넨다.
    private final class Completion<Value>: @unchecked Sendable {
        private let body: (Value) -> Void

        init(_ body: @escaping (Value) -> Void) {
            self.body = body
        }

        @MainActor
        func call(_ value: Value) {
            body(value)
        }
    }
}
