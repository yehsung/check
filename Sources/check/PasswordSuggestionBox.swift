import AppKit
import SwiftUI

/// 비밀번호를 쓰는 동안 맥이 칸 아래에 띄우는 암호 상자를 치운다.
/// - 칸이 비어 있을 때의 상자는 건드리지 않는다. 저장된 암호를 고르는 자리다.
/// - 글쇠를 읽지 않고, 창 종류 이름도 보지 않는다. 비밀번호 칸에 커서와 글자가 함께 있는 동안에만 0.1초마다 본다.
@MainActor
final class PasswordSuggestionBox {
    /// 비밀번호 칸이 선 창.
    weak var window: NSWindow? { didSet { if window !== oldValue { update() } } }
    /// 칸에 커서가 있는가.
    var isTyping = false { didSet { if isTyping != oldValue { update() } } }
    /// 칸의 글자 수.
    var length = 0 { didSet { if (length > 0) != (oldValue > 0) { update() } } }
    private var timer: Timer?
    var isWatching: Bool { timer != nil }

    /// 볼 까닭이 있을 때만 시계를 돌린다. 창이 다시 켜질 때도 부른다(`PasswordSuggestionAnchor`).
    func update() {
        guard isTyping, length > 0, window?.isVisible == true else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let clock = Timer(timeInterval: 0.1, repeats: true) { [weak self] clock in
            guard let self else { return clock.invalidate() }
            MainActor.assumeIsolated { self.look() }
        }
        clock.tolerance = 0.03
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    private func look() {
        // 팝오버가 닫혔으면 멈춘다. 다시 열리면 `PasswordSuggestionAnchor` 가 `update()` 를 부른다.
        guard let window, window.isVisible else { return update() }
        guard let box = window.childWindows?.first(where: Self.isSuggestion) else { return }
        window.removeChildWindow(box)
        box.orderOut(nil)
        window.makeKey()
    }

    /// 스스로 글쇠를 받을 수 없다면서 켜져 있는 딸린 창. 앱이 띄우는 시트와 말풍선은 여기에 들지 않는다.
    static func isSuggestion(_ child: NSWindow) -> Bool {
        child.isVisible && child.isKeyWindow && !child.canBecomeKey
    }
}

/// 비밀번호 칸이 선 창을 `PasswordSuggestionBox` 에 알려 주는 0pt 표식.
struct PasswordSuggestionAnchor: NSViewRepresentable {
    let box: PasswordSuggestionBox

    final class Marker: NSView {
        var box: PasswordSuggestionBox?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
            guard let window else { return }
            box?.window = window
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: window
            )
        }

        @objc private func windowBecameKey() { box?.update() }
    }

    func makeNSView(context: Context) -> Marker {
        let marker = Marker()
        marker.box = box
        return marker
    }

    func updateNSView(_ marker: Marker, context: Context) {}
}
