import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 탱크 1:1 창 (12-18 · #d_n2D4WxXkAbNo — 연습 없이 1:1 만 · 축구 1:1 창 `CheckBumpSoccerWindow` 꼴)
//
// 대기창(0.4.7 한 모양 820×600 · 공용 `DuelLobbyFrame`) ↔ 판(948×492 — 판 상자 476×400 은 혼자 판 탱크와 같은 칸 34pt).
// 판 동안만 App Nap 을 붙든다(앱 배선이 `holdsActivity` 에 잇는다). 1:1 은 창을 닫아도 기권이 아니다(축구와 같다).

enum TankDuelWindowLayout {
    static let contentPadding: CGFloat = 20
    static let headerHeight: CGFloat = 40
    static let headerSpacing: CGFloat = 12
    static let columnSpacing: CGFloat = 16
    static let sideColumnWidth: CGFloat = 200
    static let sideSpacing: CGFloat = 12
    static let actionRowHeight: CGFloat = 34

    /// 판 상자(혼자 판 탱크와 같은 476×400 — 판 442×374 + 둘레).
    static var boardBox: CGSize { TankMacLayout.boardBoxSize }
    static var sideCardHeight: CGFloat { boardBox.height - sideSpacing - actionRowHeight }

    static var contentSize: CGSize {
        CGSize(width: contentPadding * 2 + sideColumnWidth * 2 + columnSpacing * 2 + boardBox.width,
               height: contentPadding * 2 + headerHeight + headerSpacing + boardBox.height)
    }
}

/// 사이드바 문 → 창을 여는 고리(앱 배선이 채운다 — 시험에서는 nil).
@MainActor
enum TankDuelWindowDoor {
    static var present: (@MainActor () -> Void)?
}

/// 1:1 자리가 열렸는가 — 앱 배선이 서버 문(`TankDuelStore.doorOpen`)에 잇는다. 기본은 닫힘.
@MainActor
enum TankDuelSlot {
    static var isOpen: @MainActor () -> Bool = { false }
}

@MainActor
final class CheckTankDuelWindowController: NSObject, NSWindowDelegate {
    static let shared = CheckTankDuelWindowController()

    static let windowTitle = TankDuelNoticeText.gameName + " 1:1"
    static let frameAutosaveName = "check.tank-duel.window"

    nonisolated static let lobbyContentSize = DuelLobbyLayout.contentSize
    nonisolated static let boardContentSize = TankDuelWindowLayout.contentSize

    let frameRateMonitor = MiniGameFrameRateMonitor()

    private var content: (@MainActor (MiniGameFrameRateMonitor) -> AnyView)?
    private(set) var duel: TankDuelStore?
    private var windowStorage: NSWindow?
    private var screenObserver: NSObjectProtocol?

    private(set) var isOpen = false
    private(set) var frameAutosaveActive = false
    /// 창이 닫혔다 — `true` = 사람이 닫음. 앱 배선이 `duelWindowDidClose(.tankDuel, byUser:)` 로 잇는다.
    var onClosed: (@MainActor (_ byUser: Bool) -> Void)?
    var hasWindow: Bool { windowStorage != nil }
    var currentWindow: NSWindow? { windowStorage }

    // MARK: 배선

    func configure(me: @escaping @MainActor () -> ChessPlayerFace = { ChessPlayerFace.fallback }, duel: TankDuelStore? = nil) {
        self.duel = duel
        content = { monitor in
            AnyView(TankDuelWindowPanel(me: me, frameRateMonitor: monitor, duel: duel))
        }
    }

    // MARK: 창

    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let content else { return nil }
        let created = Self.makeWindow()
        let hosting = BumpSoccerHostingView(rootView: content(frameRateMonitor))
        hosting.autoresizingMask = [.width, .height]
        created.contentView = hosting
        created.delegate = self
        if !created.setFrameUsingName(Self.frameAutosaveName) { created.center() }
        frameAutosaveActive = created.setFrameAutosaveName(Self.frameAutosaveName)
        DuelWindowChrome.prepare(created, hosting: hosting)
        windowStorage = created
        observeScreenParameters()
        return created
    }

    static func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: lobbyContentSize),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = windowTitle
        window.identifier = NSUserInterfaceItemIdentifier(frameAutosaveName)
        window.contentMinSize = lobbyContentSize
        window.contentMaxSize = lobbyContentSize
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
        DuelWindowChrome.reapply(window)
        window.makeKeyAndOrderFront(nil)
        isOpen = true
        frameRateMonitor.update(for: window)
        installKeys()
        duel?.windowDidShow()
    }

    func close() {
        windowStorage?.orderOut(nil)
        isOpen = false
        TankCursor.set(false)
        duel?.windowDidClose()
        onClosed?(false)
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = false
        TankCursor.set(false)
        duel?.windowDidClose()
        onClosed?(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        TankCursor.set(false)
        duel?.releaseKeys()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        duel?.releaseKeys()
        duel?.windowDidHide()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage, isOpen else { return }
        duel?.windowDidShow()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage, isOpen else { return }
        duel?.windowOcclusionDidChange(visible: window.occlusionState.contains(.visible))
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage else { return }
        frameRateMonitor.update(for: window)
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === windowStorage else { return frameSize }
        return sender.frameRect(forContentRect: NSRect(origin: .zero, size: DuelWindowChrome.contentSize(of: sender))).size
    }

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }

    private func observeScreenParameters() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.windowStorage else { return }
                self.frameRateMonitor.update(for: window)
            }
        }
    }

    private func installKeys() {
        guard !TankDuelKeys.isInstalled(for: self) else { return }
        TankDuelKeys.install(owner: self, window: { [weak self] in self?.windowStorage }, duel: { [weak self] in self?.duel })
    }

    #if DEBUG
    func discardWindowForTesting() {
        isOpen = false
        if TankDuelKeys.isInstalled(for: self) { TankDuelKeys.remove() }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        guard let old = windowStorage else { return }
        old.delegate = nil
        old.contentView = nil
        old.setFrameAutosaveName("")
        frameAutosaveActive = false
        DuelWindowChrome.forget(old)
        old.close()
        windowStorage = nil
    }
    #endif
}

// MARK: - 키 (이 창 전용)

/// 키 한 번 → 1:1 입력의 **순수 규칙**(NSEvent 없이 시험이 두드린다). W A S D · 방향키 = 누르고 있기(누름 · 뗌) · 스페이스 = 지뢰 ·
/// esc = 삼키기만(1:1 에 정지가 없다). 발사 · 겨눔은 마우스(판 위)다. 물리 keyCode 라 한글 입력기에서도 같다.
enum TankDuelKeyRule {
    enum Command: Equatable, Sendable {
        case move(bit: Int, down: Bool)
        case mine
        case swallow
    }

    static func moveBit(forKeyCode code: UInt16) -> Int? {
        switch code {
        case 126, 13: TankInput.up
        case 125, 1: TankInput.down
        case 123, 0: TankInput.left
        case 124, 2: TankInput.right
        default: nil
        }
    }

    /// 키 사건 하나. `belongs` = 키가 향한 창이 이 창인가 · `live` = 판(3-2-1 · 판 중)인가. 반환: 삼키는가 · 명령.
    static func handle(keyCode: UInt16, isUp: Bool, isRepeat: Bool, hasModifier: Bool,
                       belongs: Bool, live: Bool) -> (consumed: Bool, command: Command?) {
        let bit = moveBit(forKeyCode: keyCode)
        let isSpace = keyCode == MiniGameSpaceKey.spaceKeyCode
        let isEscape = keyCode == MiniGameSpaceKey.escapeKeyCode
        guard bit != nil || isSpace || isEscape else { return (false, nil) }
        guard belongs, live else { return (false, nil) }
        if isUp {
            if let bit { return (true, .move(bit: bit, down: false)) }
            return (true, nil)
        }
        guard !hasModifier else { return (false, nil) }
        guard !isRepeat else { return (true, nil) }
        if let bit { return (true, .move(bit: bit, down: true)) }
        if isSpace { return (true, .mine) }
        return (true, .swallow)
    }
}

/// 탱크 1:1 창의 로컬 키 모니터(앱 하나에 하나 — 전역 모니터는 우리 앱이 활성일 때 눈이 먼다).
@MainActor
enum TankDuelKeys {
    nonisolated(unsafe) private static var token: Any?
    private static weak var owner: AnyObject?

    static func isInstalled(for candidate: AnyObject) -> Bool { token != nil && owner === candidate }

    static func install(owner newOwner: AnyObject, window: @escaping @MainActor () -> NSWindow?,
                        duel: @escaping @MainActor () -> TankDuelStore?) {
        remove()
        owner = newOwner
        token = NSEvent.addLocalMonitorForEvents(matching: BumpSoccerKeys.eventMask) { event in
            guard let stroke = BumpSoccerKeys.stroke(of: event) else { return event }
            let consumed = MainActor.assumeIsolated { () -> Bool in
                var eventWindow: NSWindow?
                if case .key(_, _, _, _, let number) = stroke { eventWindow = NSApp.window(withWindowNumber: number) }
                return receive(stroke, eventWindow: eventWindow, gameWindow: window(), duel: duel())
            }
            return consumed ? nil : event
        }
    }

    /// 수식키 사건은 삼키지 않는다(⌘ 단축키가 살아야 한다) — ⌘ · ⌃ · ⌥ 가 눌리면 이동 눌림만 놓는다(축구 · 언덕과 같은 길).
    @discardableResult
    static func receive(_ stroke: BumpSoccerKeys.Stroke, eventWindow: NSWindow?, gameWindow: NSWindow?, duel: TankDuelStore?) -> Bool {
        switch stroke {
        case .modifiers(let releasesHeld):
            if releasesHeld { duel?.releaseHeldMoves() }
            return false
        case .key(let keyCode, let isUp, let isRepeat, let hasModifier, _):
            guard let duel, duel.match != nil else { return false }
            let belongs = MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: gameWindow)
            let result = TankDuelKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                                belongs: belongs, live: duel.takesKeys || (isUp && belongs))
            switch result.command {
            case .move(let bit, let down): duel.setMove(bit, down: down)
            case .mine: duel.pressMine()
            case .swallow, nil: break
            }
            return result.consumed
        }
    }

    static func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        owner = nil
    }
}
