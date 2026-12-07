import Foundation

// MARK: - 언덕 드라이브 1:1 App Nap 붙들기 (길건너 `CrossyDuelActivityHold` 꼴 — 그 파일은 고치지 않는다)
//
// 언덕 1:1 은 판 루프(0.02초)와 보고(방송이 살아 있으면 3초 · 아니면 1초 — 계약 §6-4)가 판의 박자다. 창을 가리거나 다른 앱을
// 앞에 두면 macOS 가 App Nap 으로 타이머를 합쳐 늦춰 보고가 밀리고, 서버가 15초 침묵 패(disconnect)를 낸다(거짓 패배).
// `.userInitiatedAllowingIdleSystemSleep` 이라 시스템 잠자기(뚜껑 닫기 · 유휴 잠자기)는 막지 않는다.
// 쥐는 때: 스토어 `holdsActivity`(이 기기가 두는 진행 중 판). 놓는 때: 판 끝 · 로비 · 로그아웃 · 계정 전환.

@MainActor
final class HillDuelActivityHold {
    static let reason = "1:1 언덕 드라이브 판 진행 중 — 거리 보고를 제때 보낸다"
    private let begin: @MainActor (String) -> NSObjectProtocol
    private let end: @MainActor (NSObjectProtocol) -> Void
    private(set) var token: NSObjectProtocol?

    init(
        begin: @escaping @MainActor (String) -> NSObjectProtocol = { reason in
            ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: reason)
        },
        end: @escaping @MainActor (NSObjectProtocol) -> Void = { ProcessInfo.processInfo.endActivity($0) }
    ) {
        self.begin = begin
        self.end = end
    }

    var isHolding: Bool { token != nil }

    /// 같은 값이 두 번 와도 활동은 하나만 쥔다.
    func set(_ holding: Bool) {
        if holding {
            guard token == nil else { return }
            token = begin(Self.reason)
        } else if let held = token {
            token = nil
            end(held)
        }
    }
}
