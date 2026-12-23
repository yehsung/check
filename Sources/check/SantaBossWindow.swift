import AppKit
import CheckCore
import WebKit

// MARK: - 산타 보스전 게임 창(12-21) — 웹뷰 하나에 번들 `santa-boss.html`(세 기기 같은 파일 · BRIDGE.md)
//
// 크기 고정 960×540(16:9 — 게임 논리 800×450). 닫으면 판을 버린다(서버 표는 30분 뒤 저절로 죽는다 — 시작만 하고 안 잡은 판은 기록에 남지 않는다).
// 웹 → 앱: ready · start · clear · close. 앱 → 웹: boot · started · cleared · pause(`SantaBossBridge`).
// 표(token)는 이 창이 쥔다 — 마지막 시작의 표만 유효(서버도 같다).

@MainActor
final class SantaBossWindowController: NSObject, NSWindowDelegate {
    static let shared = SantaBossWindowController()
    static let contentSize = NSSize(width: 960, height: 540)
    static let background = NSColor(red: 14 / 255, green: 16 / 255, blue: 48 / 255, alpha: 1)
    /// 창 식별자. ★ `MiniGameSpaceKey.standaloneWindowIDs` 가 이 문자열로 이 창을 알아본다 — 빠지면 미니게임 창을 띄워 둔 채
    /// 이 창에서 누른 스페이스 · Esc 를 미니게임 키 모니터가 먼저 삼키고, 숨은 미니게임 새 판까지 시작한다(입력 연결 검토 F1 · 12-22).
    static let windowIdentifier = "check.santa-boss.window"

    /// 창이 마우스를 통과시키나 — 시험 실행에서만 참(알파 0 시험 창이 대표님 화면의 그 자리 클릭을 가로채지 않게 · 입력 시험은 웹뷰 처리기로 바로 넣는다).
    /// 출시 판(거짓)은 이 함수의 답으로 시험이 잰다(창은 시험에서 늘 참이라 창 값으로는 출시 값을 못 본다 · 검토 B-N1).
    static func passesMouseThrough(runningTests: Bool) -> Bool { runningTests }

    private(set) var window: NSWindow?
    /// 시험이 실제 창의 웹뷰를 찍는다(SantaBossMacScreensTests).
    private(set) var webView: WKWebView?
    private weak var store: WorkTimerStore?
    /// 마지막 시작의 표. 새 시작이 오면 바뀐다.
    private var token: String?
    private(set) var isOpen = false
    /// 지금 읽힌 페이지가 ready 를 보냈나 — 다시 열 때 boot 를 새 값으로 다시 보낸다(닫을 때 미리 읽힌 페이지는 그때 값을 받았다 · 검토 C3).
    private var pageReady = false
    private var settle = SantaBossCursorSettle()
    private var settleTimer: Timer?

    func show(store: WorkTimerStore) {
        self.store = store
        let window = self.window ?? makeWindow()
        if !CheckPanelVisibility.isRunningTests { NSApp.activate() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        if let webView { window.makeFirstResponder(webView) }
        isOpen = true
        if pageReady { sendBoot() }
        startCursorWatch()
    }

    // MARK: 커서가 멎은 자리(SantaBossCursorSettle)

    /// 시험 실행은 대표님 맥의 진짜 커서를 읽지 않는다 — 시험은 `cursorSeen` 을 바로 부른다.
    private func startCursorWatch() {
        guard !CheckPanelVisibility.isRunningTests, settleTimer == nil else { return }
        // 시험 문(산타)에서는 고침을 켜라고 할 때만 — 끄고 · 켜고를 견준다. 출시 코드에는 이 줄이 없다.
        if CheckPlayProbe.isSanta, !CheckPlaySanta.cursorFix { return }
        settle = SantaBossCursorSettle()
        // 지금 자리를 먼저 외운다 — 창을 열자마자 앱이 멎은 사이에 들어온 커서도 '움직였다'로 안다.
        _ = settle.sample(NSEvent.mouseLocation, onGame: false)
        let timer = Timer(timeInterval: SantaBossCursorSettle.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window, NSEvent.pressedMouseButtons == 0 else { return }
                let point = NSEvent.mouseLocation
                // 창 밖에 있을 때도 자리는 외운다 — 그래야 창에 처음 들어온 것을 '움직였다'로 안다.
                let onGame = window.isKeyWindow && NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == window.windowNumber
                self.cursorSeen(at: point, onGame: onGame)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        settleTimer = timer
    }

    /// 커서를 한 번 봤다(화면 좌표). 움직이다 멎었고 판 위에 있으면 그 자리를 게임에 넣는다.
    func cursorSeen(at screenPoint: NSPoint, onGame: Bool = true) {
        guard settle.sample(screenPoint, onGame: onGame), let window, let web = webView else { return }
        let p = web.convert(window.convertPoint(fromScreen: screenPoint), from: nil)
        guard web.bounds.contains(p) else { return }
        web.evaluateJavaScript(SantaBossCursorSettle.script(x: p.x, y: web.isFlipped ? p.y : web.bounds.height - p.y), completionHandler: nil)
    }

    private func makeWindow() -> NSWindow {
        let config = WKWebViewConfiguration()
        config.userContentController.add(SantaBossScriptProxy(owner: self), name: SantaBoss.messageHandlerName)
        let web = WKWebView(frame: NSRect(origin: .zero, size: Self.contentSize), configuration: config)
        web.allowsMagnification = false
        // 페이지가 뜨기 전 웹뷰는 제 바탕(어두운 모드 회색)을 칠한다 — 투명하게 두면 창의 남색이 보인다(느린 맥에서 회색 창이 2초 · 12-23).
        web.setValue(false, forKey: "drawsBackground")
        web.allowsBackForwardNavigationGestures = false
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.contentSize),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = SantaBossCopy.title
        window.contentMinSize = Self.contentSize
        window.contentMaxSize = Self.contentSize
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Self.background
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.alphaValue = CheckPanelVisibility.panelAlpha
        window.ignoresMouseEvents = Self.passesMouseThrough(runningTests: CheckPanelVisibility.isRunningTests)
        window.identifier = NSUserInterfaceItemIdentifier(Self.windowIdentifier)
        window.contentView = web
        window.delegate = self
        window.center()
        self.window = window
        webView = web
        load()
        return window
    }

    /// 번들 게임 파일을 다시 읽는다(창을 처음 만들 때 · 닫았다 다시 열 때 — 새 판으로).
    private func load() {
        token = nil
        pageReady = false
        guard let url = CheckResources.bundle.url(forResource: SantaBoss.resourceName, withExtension: "html"),
              let html = try? String(contentsOf: url, encoding: .utf8) else { return }
        webView?.loadHTMLString(CheckPlaySanta.page(html), baseURL: nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        isOpen = false
        settleTimer?.invalidate()
        settleTimer = nil
        // 닫은 판은 버린다 — 다음에 열면 처음 화면부터(표도 버린다). 줄의 '잡았어요'는 상태 다시 읽기가 맞춘다.
        load()
        store?.refreshSantaBossState()
    }

    func windowDidResignKey(_ notification: Notification) {
        send(SantaBossBridge.pause)
    }

    // MARK: 다리

    fileprivate func receive(_ text: String) {
        guard let message = SantaBossBridge.parse(text) else { return }
        switch message {
        case .ready:
            pageReady = true
            sendBoot()
        case .start(let req):
            guard let store else { send(SantaBossBridge.started(req: req, ok: false, status: "net", tries: nil, owned: nil)); return }
            Task { @MainActor [weak self] in
                let result = await store.santaBossStart()
                guard let self else { return }
                if result.ok { self.token = result.token }
                self.send(SantaBossBridge.started(req: req, ok: result.ok, status: result.status, tries: result.tries, owned: result.owned))
            }
        case .clear(let stats):
            guard let store, let token else { send(SantaBossBridge.cleared(status: "bad_token", owned: false)); return }
            Task { @MainActor [weak self] in
                let result = await store.santaBossClear(token: token, stats: stats)
                self?.send(SantaBossBridge.cleared(status: result.status, owned: result.owned))
            }
        case .close:
            close()
        }
    }

    private func sendBoot() {
        let state = store?.santaBossState
        send(SantaBossBridge.boot(platform: "mac", touch: false, owned: state?.owned ?? false, tries: state?.tries ?? 0,
                                  until: SantaBossWire.untilLabel(endsAt: state?.endsAt)))
    }

    private func send(_ message: String) {
        webView?.evaluateJavaScript(SantaBossBridge.script(message), completionHandler: nil)
    }
}

/// 웹 메시지 통로 — 컨트롤러를 약하게 쥔다(`WKUserContentController` 가 처리기를 강하게 쥐어 생기는 고리를 끊는다).
@MainActor
private final class SantaBossScriptProxy: NSObject, WKScriptMessageHandler {
    weak var owner: SantaBossWindowController?
    init(owner: SantaBossWindowController) { self.owner = owner }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String else { return }
        owner?.receive(text)
    }
}
