import AppKit
import SwiftUI
import CheckCore

// MARK: - 언덕 드라이브 1:1 창(내부 이름 hill_duel) — 계약 §6 · 설계서 §9 · 시안 mock/duel.png(660×504)
//
// 줄다리기 창(`CheckTugWindow.swift`)의 틀: 지연 생성 · 멱등 `show()` · 닫아도 파괴 안 함 · 고정 크기 · darkAqua · 첫 클릭을 받는 호스팅 뷰.
// 0.4.7 부터 창은 두 단계다(`DuelWindowStage.swift` — 인계 §2): **대기창** 820×600(열두 1:1 창 같은 틀)과 **판**(대국 · 결과) 660×504
// (`HillDuelWindowLayout.contentSize` 그대로). 어느 단계인지는 화면(`HillDuelPanel` 의 `.duelWindowStage`)이 정하고 창 틀은
// `DuelWindowChrome` 이 바꾼다(위 가운데 점 고정 · 화면 안으로).
// 닫기 ≠ 기권 — 서버 판은 그대로 흐르고 보고도 간다(스토어 `windowDidClose`). 가림(occlusion)을 스토어에 알린다(폴링 · 준비 문).
// 페달(→ · D 가속, ← · A 브레이크)은 이 창으로 간 키만 받는다 — 미니게임 창 페달과 **같은 표**(`MiniGameSpaceKey.pedal`)를 쓰고,
// 뗌은 게이트보다 먼저 언제나 보낸다(밟힌 채 굳지 않게). 키 창을 잃거나 ⌘ · ⌃ · ⌥ 가 눌리면 둘 다 놓는다.

enum HillDuelWindowLayout {
    static let contentSize = CGSize(width: 660, height: 504)
    static let padding: CGFloat = 21
    /// 판 그림 칸(시안 343×354 — 논리 292×302 와 같은 비).
    static let canvasSize = CGSize(width: 343, height: 354)
    static let sideWidth: CGFloat = 253
    /// 3-2-1 숫자를 판 그림 가운데에서 위로 올리는 양(출발선의 차 · 아잉이 얼굴을 덮지 않게).
    static let countdownLift: CGFloat = 64
}

/// 첫 클릭을 받는 호스팅 뷰(메뉴바 앱 — 첫 누름이 '창 앞으로'에 먹히지 않게).
final class HillDuelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class CheckHillDuelWindowController: NSObject, NSWindowDelegate {
    static let shared = CheckHillDuelWindowController()
    static let windowTitle = HillDuelNoticeText.title
    static let frameAutosaveName = "check.hill-duel.window"
    /// 대기창 단계 콘텐츠 크기(0.4.7 — 열두 1:1 창 같은 820×600). 창은 이 크기로 태어난다.
    nonisolated static let lobbyContentSize = DuelLobbyLayout.contentSize
    /// 판 단계(대국 · 결과) 콘텐츠 크기 — 지금 판 크기 그대로(`HillDuelWindowLayout.contentSize` 660×504).
    nonisolated static let boardContentSize = HillDuelWindowLayout.contentSize

    private var store: HillDuelStore?
    private var content: (@MainActor (HillDuelStore) -> AnyView)?
    private var windowStorage: NSWindow?
    private(set) var isOpen = false
    /// 닫힘(byUser = 사람이 닫음 · false = 프로그램이 닫음) — 미니게임 창에서 들어온 창이면 사람이 닫을 때 미니게임 창으로 돌아간다.
    var onClosed: (@MainActor (_ byUser: Bool) -> Void)?
    var hasWindow: Bool { windowStorage != nil }
    var currentWindow: NSWindow? { windowStorage }

    func configure(store: HillDuelStore, content: (@MainActor (HillDuelStore) -> AnyView)? = nil) {
        self.store = store
        self.content = content ?? { AnyView(HillDuelPanel(store: $0)) }
    }

    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let store, let content else { return nil }
        let created = Self.makeWindow()
        let hosting = HillDuelHostingView(rootView: content(store))
        hosting.autoresizingMask = [.width, .height]
        created.contentView = hosting
        created.delegate = self
        if !created.setFrameUsingName(Self.frameAutosaveName) { created.center() }
        created.setFrameAutosaveName(Self.frameAutosaveName)
        // 창 단계: 새 창은 대기창으로 둔다(저장된 자리가 판 크기여도 그 **위 가운데 점**을 두고 820×600 으로) · 호스팅 뷰가 창 크기를
        // 붙들지 않게. 판이 서 있으면 화면이 곧바로 판 단계를 알린다.
        DuelWindowChrome.prepare(created, hosting: hosting)
        windowStorage = created
        return created
    }

    @discardableResult
    func prepareWindow() -> NSWindow? { window }

    /// 언덕 1:1 창을 만든다(대기창 크기로 태어난다 — 단계 바꾸기는 `DuelWindowChrome`).
    static func makeWindow() -> NSWindow {
        let size = lobbyContentSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = windowTitle
        window.identifier = NSUserInterfaceItemIdentifier(frameAutosaveName)
        window.contentMinSize = size
        window.contentMaxSize = size
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.alphaValue = CheckPanelVisibility.panelAlpha
        return window
    }

    func show() {
        guard let window else { return }
        if !CheckPanelVisibility.isRunningTests { NSApp.activate() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        // 마지막 단계를 다시 입힌다(대기창 / 판 — 닫힌 사이 바뀐 화면 배율 · 자리도 여기서 맞춘다).
        DuelWindowChrome.reapply(window)
        window.makeKeyAndOrderFront(nil)
        isOpen = true
        HillDuelKeys.install(owner: self, window: { [weak self] in self?.windowStorage }, store: { [weak self] in self?.store })
        store?.windowDidShow()
    }

    func close() {
        windowStorage?.orderOut(nil)
        let wasOpen = isOpen
        isOpen = false
        guard wasOpen else { return }
        if HillDuelKeys.isInstalled(for: self) { HillDuelKeys.remove() }
        store?.windowDidClose()
        onClosed?(false)
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = false
        if HillDuelKeys.isInstalled(for: self) { HillDuelKeys.remove() }
        store?.windowDidClose()
        onClosed?(true)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        store?.windowDidHide()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage, isOpen else { return }
        store?.windowDidShow()
    }

    /// 키 창을 잃었다 — 밟고 있던 페달을 놓는다(뗌이 다른 창으로 가 사라져도 차가 혼자 달리지 않게).
    func windowDidResignKey(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        store?.releasePedals()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage, isOpen else { return }
        store?.windowOcclusionDidChange(visible: window.occlusionState.contains(.visible))
    }

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }

    #if DEBUG
    func discardWindowForTesting() {
        isOpen = false
        guard let old = windowStorage else { return }
        old.delegate = nil
        old.contentView = nil
        old.setFrameAutosaveName("")
        DuelWindowChrome.forget(old)
        old.close()
        windowStorage = nil
    }
    #endif
}

// MARK: - 키 (이 창 전용)

/// 키 한 번 → 페달의 **순수 규칙**(NSEvent 없이 시험이 두드린다). 표는 미니게임 창과 같은 `MiniGameSpaceKey.pedal`.
///  · **뗌은 게이트보다 먼저 언제나** 페달을 놓는다(남의 창에서 온 뗌이어도 — 놓기는 멱등). 삼키는 것은 이 창 · 판 중의 뗌만.
///  · 누름은 이 창으로 간 키 · 판 중(카운트다운 포함 — 3-2-1 동안 밟아 두면 엔진이 첫 걸음부터 듣는다)만. 수식키가 붙으면 안 받는다(⌘W 보호).
///  · 키 반복(누르고 있기)은 삼키기만 한다 — 이미 밟혀 있다.
enum HillDuelKeyRule {
    struct Outcome: Equatable {
        var consumed: Bool
        var stroke: MiniGameSpaceKey.PedalStroke?
    }

    static func handle(keyCode: UInt16, isUp: Bool, isRepeat: Bool, hasModifier: Bool, belongs: Bool, live: Bool) -> Outcome {
        guard let pedal = MiniGameSpaceKey.pedal(forKeyCode: keyCode) else { return Outcome(consumed: false, stroke: nil) }
        if isUp {
            return Outcome(consumed: belongs && live, stroke: MiniGameSpaceKey.PedalStroke(pedal: pedal, isDown: false))
        }
        guard belongs, live, !hasModifier else { return Outcome(consumed: false, stroke: nil) }
        guard !isRepeat else { return Outcome(consumed: true, stroke: nil) }
        return Outcome(consumed: true, stroke: MiniGameSpaceKey.PedalStroke(pedal: pedal, isDown: true))
    }

    @MainActor
    static func isLive(_ store: HillDuelStore?) -> Bool { store?.acceptsPedals ?? false }

    @MainActor
    static func apply(_ stroke: MiniGameSpaceKey.PedalStroke?, to store: HillDuelStore?) {
        guard let stroke, let store else { return }
        store.pedal(gas: stroke.pedal == .gas, down: stroke.isDown)
    }
}

/// 언덕 드라이브 1:1 창의 로컬 키 모니터(앱 하나에 하나). 전역 모니터가 아니다 — 전역 모니터는 우리 앱이 활성일 때 눈이 먼다.
@MainActor
enum HillDuelKeys {
    nonisolated(unsafe) private static var token: Any?
    private static weak var owner: AnyObject?

    static var isInstalled: Bool { token != nil }

    static func isInstalled(for candidate: AnyObject) -> Bool { token != nil && owner === candidate }

    static func install(owner newOwner: AnyObject,
                        window: @escaping @MainActor () -> NSWindow?,
                        store: @escaping @MainActor () -> HillDuelStore?) {
        remove()
        owner = newOwner
        token = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            // ★ 수식키 사건이 맨 앞 — `isARepeat` 는 키 사건에서만 읽을 수 있다(수식키 사건에서 읽으면 앱이 죽는다).
            if event.type == .flagsChanged {
                if MiniGameSpaceKey.modifierCancelsPedals(event.modifierFlags) {
                    MainActor.assumeIsolated { store()?.releasePedals() }
                }
                return event
            }
            let isUp = event.type == .keyUp
            let keyCode = event.keyCode
            let hasModifier = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
            let isRepeat = isUp ? false : event.isARepeat
            let windowNumber = event.windowNumber
            let consumed = MainActor.assumeIsolated { () -> Bool in
                let target = store()
                let belongs = MiniGameSpaceKey.strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                                   gameWindow: window())
                let outcome = HillDuelKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                                     belongs: belongs, live: HillDuelKeyRule.isLive(target))
                HillDuelKeyRule.apply(outcome.stroke, to: target)
                return outcome.consumed
            }
            return consumed ? nil : event
        }
    }

    static func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        owner = nil
    }

    #if DEBUG
    @discardableResult
    static func handleForTesting(keyCode: UInt16, isUp: Bool, isRepeat: Bool = false, hasModifier: Bool = false,
                                 eventWindow: NSWindow?, gameWindow: NSWindow?, store: HillDuelStore?) -> Bool {
        let belongs = MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: gameWindow)
        let outcome = HillDuelKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                             belongs: belongs, live: HillDuelKeyRule.isLive(store))
        HillDuelKeyRule.apply(outcome.stroke, to: store)
        return outcome.consumed
    }
    #endif
}
