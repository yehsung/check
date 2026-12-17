import AppKit
import SwiftUI
import CheckCore

// MARK: - 아잉 줄다리기 창(내부 이름 tug) — tug/SPEC.md §3
//
// 윷 창(`CheckYutWindow.swift`)의 틀: 지연 생성 · 멱등 `show()` · 닫아도 파괴 안 함 · 고정 크기 · darkAqua · 첫 클릭을 받는 호스팅 뷰.
// 닫기 ≠ 기권 — 서버 판은 그대로 흐르고 보고도 간다(스토어 `windowDidClose`). 가림(occlusion)을 스토어에 알린다(폴링 · 준비 문).
// 스페이스는 이 창이 키 창일 때만 줄을 당긴다 — 뷰의 `onKeyPress` 가 받고, 키 반복(누르고 있기)은 거른다.

enum TugWindowLayout {
    static let contentSize = CGSize(width: 760, height: 560)
    static let padding: CGFloat = 18
}

/// 첫 클릭을 받는 호스팅 뷰(메뉴바 앱 — 첫 누름이 '창 앞으로'에 먹히지 않게).
final class TugHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class CheckTugWindowController: NSObject, NSWindowDelegate {
    static let shared = CheckTugWindowController()
    static let windowTitle = TugNoticeText.title
    static let frameAutosaveName = "check.tug.window"

    private var store: TugStore?
    private var content: (@MainActor (TugStore) -> AnyView)?
    private var windowStorage: NSWindow?
    private(set) var isOpen = false
    /// 닫힘(byUser = 사람이 닫음 · false = 프로그램이 닫음) — 미니게임 창에서 들어온 창이면 사람이 닫을 때 미니게임 창으로 돌아간다.
    var onClosed: (@MainActor (_ byUser: Bool) -> Void)?
    var hasWindow: Bool { windowStorage != nil }
    var currentWindow: NSWindow? { windowStorage }

    /// `safety` = 사람 얼굴 캐릭터 한 표의 주인(새 로비 12-11 — 줄마다 상대 캐릭터 얼굴. 체스 창 꼴 · 약참조). nil 이면 빈 표(이니셜).
    func configure(store: TugStore, safety: WorkTimerStore? = nil, content: (@MainActor (TugStore) -> AnyView)? = nil) {
        self.store = store
        self.content = content ?? { [weak safety] in AnyView(TugPanel(store: $0).appUserAvatarCharacters(from: safety)) }
    }

    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let store, let content else { return nil }
        let created = Self.makeWindow()
        let hosting = TugHostingView(rootView: content(store))
        hosting.autoresizingMask = [.width, .height]
        created.contentView = hosting
        created.delegate = self
        if !created.setFrameUsingName(Self.frameAutosaveName) { created.center() }
        created.setFrameAutosaveName(Self.frameAutosaveName)
        // 0.4.7 대기창(#d_OXH1glyynva3): 로비 820×600 ↔ 판 크기 — 단계는 패널이 `.duelWindowStage` 로 알린다. 처음은 대기창.
        DuelWindowChrome.prepare(created, hosting: hosting)
        windowStorage = created
        return created
    }

    @discardableResult
    func prepareWindow() -> NSWindow? { window }

    static func makeWindow() -> NSWindow {
        let size = TugWindowLayout.contentSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = windowTitle
        window.identifier = NSUserInterfaceItemIdentifier(frameAutosaveName)
        window.contentMinSize = size
        window.contentMaxSize = size
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        // 게임 창은 늘 어둡게(대표 결재 #d_OXH1glyynva3 "게임 창은 어둡게" — 맥 열두 게임 창 같음). 폰 두 모드는 그대로.
        window.appearance = NSAppearance(named: .darkAqua)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.alphaValue = CheckPanelVisibility.panelAlpha
        return window
    }

    func show() {
        guard let window else { return }
        if !CheckPanelVisibility.isRunningTests { NSApp.activate() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        DuelWindowChrome.reapply(window)
        window.makeKeyAndOrderFront(nil)
        isOpen = true
        TugKeys.install(owner: self, window: { [weak self] in self?.windowStorage }, store: { [weak self] in self?.store })
        store?.windowDidShow()
    }

    func close() {
        windowStorage?.orderOut(nil)
        let wasOpen = isOpen
        isOpen = false
        guard wasOpen else { return }
        if TugKeys.isInstalled(for: self) { TugKeys.remove() }
        store?.windowDidClose()
        onClosed?(false)
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = false
        if TugKeys.isInstalled(for: self) { TugKeys.remove() }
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
        old.close()
        windowStorage = nil
    }
    #endif
}

// MARK: - 키 (이 창 전용)

/// 키 한 번 → 당기기의 **순수 규칙**(NSEvent 없이 시험이 두드린다). 스페이스(49)만 쓴다.
///  · 남의 창 · 로비 · 결과에서는 아무것도 삼키지 않는다(초점 단추 · 다른 창의 키를 빼앗지 않는다).
///  · **키 반복(누르고 있기)은 삼키기만 한다** — 꾹 누르기 · 자동 반복이 힘이 되지 않게(대표 결정 '자동 누르기 거르기').
///  · 카운트다운에도 삼킨다(시작 직전 스페이스가 초점 단추를 누르지 않게 — 입력은 스토어가 버린다).
enum TugKeyRule {
    static func handle(keyCode: UInt16, isUp: Bool, isRepeat: Bool, hasModifier: Bool,
                       belongs: Bool, live: Bool) -> (consumed: Bool, pull: Bool) {
        guard keyCode == MiniGameSpaceKey.spaceKeyCode, belongs, live else { return (false, false) }
        if isUp { return (true, false) }
        guard !hasModifier else { return (false, false) }
        guard !isRepeat else { return (true, false) }
        return (true, true)
    }

    @MainActor
    static func isLive(_ store: TugStore?) -> Bool {
        guard let store else { return false }
        let screen = store.screen
        return screen == .countdown || screen == .playing
    }
}

/// 줄다리기 창의 로컬 키 모니터(앱 하나에 하나). 전역 모니터가 아니다 — 전역 모니터는 우리 앱이 활성일 때 눈이 먼다.
@MainActor
enum TugKeys {
    nonisolated(unsafe) private static var token: Any?
    private static weak var owner: AnyObject?

    static var isInstalled: Bool { token != nil }

    static func isInstalled(for candidate: AnyObject) -> Bool { token != nil && owner === candidate }

    static func install(owner newOwner: AnyObject,
                        window: @escaping @MainActor () -> NSWindow?,
                        store: @escaping @MainActor () -> TugStore?) {
        remove()
        owner = newOwner
        token = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            let isUp = event.type == .keyUp
            let keyCode = event.keyCode
            let hasModifier = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
            let isRepeat = isUp ? false : event.isARepeat
            let windowNumber = event.windowNumber
            let consumed = MainActor.assumeIsolated { () -> Bool in
                let target = store()
                let belongs = MiniGameSpaceKey.strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                                   gameWindow: window())
                let result = TugKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                               belongs: belongs, live: TugKeyRule.isLive(target))
                if result.pull { target?.press() }
                return result.consumed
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
                                 eventWindow: NSWindow?, gameWindow: NSWindow?, store: TugStore?) -> Bool {
        let belongs = MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: gameWindow)
        let result = TugKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                       belongs: belongs, live: TugKeyRule.isLive(store))
        if result.pull { store?.press() }
        return result.consumed
    }
    #endif
}
