import AppKit
import CheckCore
import QuartzCore
import SwiftUI

// MARK: - 화면 박자에 맞춘 프레임 루프

/// 게임 한 장을 **화면이 바뀔 때마다 한 번** 새로 그리게 하는 틀. `TimelineView(.animation(minimumInterval:))` 의 자리에 선다.
///
/// 왜 바꿨나(클라우드 맥 실측 2026-12-25): TimelineView 는 화면이 아니라 제 시계로 돈다. 요구한 16.50ms 와 화면의 16.67ms 가
/// 1.65초마다 겹치고, 그때마다 한 장이 비고 다음 장이 두 배로 움직였다(화면 박자의 8~13% 에 새 그림이 없었다).
/// 정확히 1/60 을 요구하면 어긋난 자리에 걸린 판이 내내 나쁘다. 간격을 고쳐서는 못 없앤다 — 신호를 화면에서 받아야 한다.
///
/// `content` 가 받는 시각은 그 장이 **화면에 나갈 때**다. 판의 속도는 실 dt 를 쓰므로 그대로다.
struct MiniGameBeat<Content: View>: View {
    let refreshHz: Int
    let paused: Bool
    @ViewBuilder let content: (Date) -> Content
    @State private var clock = MiniGameBeatClock()

    var body: some View {
        content(clock.date)
            .onChange(of: Setting(refreshHz: refreshHz, paused: paused, display: MiniGameFrameRateMonitor.shared.display,
                                  screens: MiniGameFrameRateMonitor.shared.screens), initial: true) { _, now in
                now.paused ? clock.stop() : clock.start(refreshHz: now.refreshHz, display: now.display)
            }
            .onDisappear { clock.stop() }
    }

    private struct Setting: Equatable { let refreshHz: Int; let paused: Bool; let display: CGDirectDisplayID?; let screens: Int }
}

/// 화면의 신호(`CADisplayLink`)를 듣는 시계. 멈추면 신호를 아예 끊는다(유휴 0%).
@Observable
@MainActor
final class MiniGameBeatClock {
    private(set) var date = Date()
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var lastTarget = 0.0
    @ObservationIgnored private var hz = 60

    /// 창이 화면 뒤에 가려도 판이 멈추지 않게 창이 아니라 **화면**에서 신호를 받는다. 화면을 옮기면 `display` 가 바뀌어 다시 불린다.
    func start(refreshHz: Int, display: CGDirectDisplayID?) {
        stop()
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let fps = Double(MiniGameFrameRate.targetFPS(forRefreshRate: refreshHz))
        hz = refreshHz
        let link = screen.displayLink(target: Ear(self), selector: #selector(Ear.beat(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: Float(fps), maximum: Float(fps), preferred: Float(fps))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        lastTarget = 0
    }

    /// 이 신호에 새 장을 그리는가. 화면이 요구한 박자(120Hz 에서 60)를 안 지켜 주고 매번 부르면 걸러 듣는다.
    /// 문턱은 요구한 간격에서 **반 신호**를 뺀 자리 — 그래야 240Hz 처럼 여러 신호에 한 장인 화면도 늘 같은 수를 거른다.
    nonisolated static func takes(target: Double, last: Double, refreshHz: Int) -> Bool {
        let fps = MiniGameFrameRate.targetFPS(forRefreshRate: refreshHz)
        return target - last > 1 / Double(fps) - 0.5 / Double(max(refreshHz, fps))
    }

    /// 지금 신호를 듣고 있는가(멈춘 동안 배터리를 안 쓰는지 시험이 본다).
    var isListening: Bool { link != nil }

    fileprivate func beat(_ link: CADisplayLink) {
        guard link === self.link else { return }
        SmoothProbe.heard()
        guard Self.takes(target: link.targetTimestamp, last: lastTarget, refreshHz: hz) else { return }
        lastTarget = link.targetTimestamp
        date = Date(timeIntervalSinceNow: link.targetTimestamp - CACurrentMediaTime())
    }

    /// 신호는 듣는 쪽을 붙들고 있으므로 시계 대신 이 귀를 붙들게 한다 — 뷰가 사라지면 다음 신호에서 스스로 끊는다.
    @MainActor private final class Ear: NSObject {
        weak var clock: MiniGameBeatClock?
        init(_ clock: MiniGameBeatClock) { self.clock = clock }
        @objc func beat(_ link: CADisplayLink) {
            guard let clock else { return link.invalidate() }
            clock.beat(link)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}
