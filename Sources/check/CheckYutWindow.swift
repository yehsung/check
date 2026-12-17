import AppKit
import SwiftUI
import CheckCore

// MARK: - 아잉 윷놀이 창(내부 이름 yut) — YUT/SPEC.md §4
//
// 마작 창(`CheckMahjongWindow.swift`)의 틀을 줄여 옮겼다: 지연 생성 · 멱등 `show()` · 닫아도 파괴 안 함 · 고정 크기 ·
// darkAqua · 첫 클릭을 받는 호스팅 뷰 · `close()`(프로그램)와 `windowWillClose`(사람) 두 길로 `onClosed(byUser:)` 를 가른다.
// 닫기 ≠ 기권 — 서버 판은 자리 비움이 되고 서버가 대신 둔다(Y-15). 이 컨트롤러는 판에 쓰는 RPC 를 모른다.

enum YutWindowLayout {
    static let contentSize = CGSize(width: 1040, height: 680)
    static let padding: CGFloat = 20
    static let boardSide: CGFloat = 600
    static var sideWidth: CGFloat { contentSize.width - padding * 3 - boardSide }
}

/// 첫 클릭을 받는 호스팅 뷰(메뉴바 앱 — 첫 누름이 '창 앞으로'에 먹히지 않게).
final class YutHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class CheckYutWindowController: NSObject, NSWindowDelegate {
    static let shared = CheckYutWindowController()
    static let windowTitle = YutNoticeText.title
    static let frameAutosaveName = "check.yut.window"

    private var store: YutStore?
    private var content: (@MainActor (YutStore) -> AnyView)?
    private var windowStorage: NSWindow?
    private(set) var isOpen = false
    var onClosed: (@MainActor (_ byUser: Bool) -> Void)?
    var hasWindow: Bool { windowStorage != nil }
    var currentWindow: NSWindow? { windowStorage }

    /// `safety` = 사람 얼굴 캐릭터 한 표의 주인(새 로비 12-11 — 줄마다 상대 캐릭터 얼굴. 체스 창 꼴 · 약참조). nil 이면 빈 표(이니셜).
    func configure(store: YutStore, safety: WorkTimerStore? = nil, content: (@MainActor (YutStore) -> AnyView)? = nil) {
        self.store = store
        self.content = content ?? { [weak safety] in AnyView(YutPanel(store: $0).appUserAvatarCharacters(from: safety)) }
    }

    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let store, let content else { return nil }
        let created = Self.makeWindow()
        let hosting = YutHostingView(rootView: content(store))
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
        let size = YutWindowLayout.contentSize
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
        store?.windowDidShow()
    }

    func close() {
        windowStorage?.orderOut(nil)
        let wasOpen = isOpen
        isOpen = false
        guard wasOpen else { return }
        store?.windowDidClose(byUser: false)
        onClosed?(false)
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = false
        store?.windowDidClose(byUser: true)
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

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }

    /// 열린 창이 다른 창에 다 가려지면 말풍선 문이 열린다(판 시작 · 내 차례 — 알까기 창과 같은 기준).
    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage else { return }
        applyOcclusion(visible: window.occlusionState.contains(.visible))
    }

    /// 가림 판정을 스토어로 옮긴다(헤드리스 검증 문).
    func applyOcclusion(visible: Bool) {
        guard isOpen else { return }
        store?.windowOcclusionDidChange(visible: visible)
    }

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
