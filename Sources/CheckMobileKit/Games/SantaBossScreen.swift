import CheckCore
import Foundation
#if os(iOS)
import SwiftUI
import UIKit
import WebKit
#endif

// MARK: - 산타 보스전 판 화면(12-21 · 대표 #d_DsRR0MIxBrlY) — 웹뷰 하나에 번들 `Web/santa-boss.html`(세 기기 같은 파일 · BRIDGE.md)
//
// 미션 화면 산타 줄 [도전] → 앱 루트의 전체 화면 덮개(`MobileRootView`). 떠 있는 동안 앱은 가로다(`GamesStore.rummyInterfaceOrientation` —
// 큐브 · 마작 판과 같은 길). 게임 논리는 800×450(16:9) — 웹이 화면 안에 꽉 채우고 남는 곳은 #0e1030 띠다.
// 웹 → 앱: ready · start · clear · close. 앱 → 웹: boot · started · cleared · pause(`SantaBossBridge`).
// 표(token)는 이 화면이 쥔다 — 마지막 시작의 표만 유효(서버도 같다). 닫으면 판을 버린다(서버 표는 30분 뒤 저절로 죽는다).

/// 번들 게임 파일 자리(맥 스위트가 파일이 들었는지 잰다).
package enum SantaBossResource {
    package static var url: URL? {
        Bundle.module.url(forResource: SantaBoss.resourceName, withExtension: "html", subdirectory: "Web")
    }
}

#if os(iOS)

/// 판 바탕색(웹의 띠와 같다 — 두 모드 같은 색: 게임 화면은 그림이 정한 밤하늘이다).
private let santaBossBackground = Color(red: 14 / 255, green: 16 / 255, blue: 48 / 255)

struct SantaBossScreen: View {
    let me: MeStore
    let games: GamesStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var bridge = SantaBossWebBridge()

    var body: some View {
        ZStack {
            santaBossBackground.ignoresSafeArea()
            SantaBossWebView(bridge: bridge)
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            bridge.me = me
            bridge.onClose = { [weak games] in games?.dismissSantaBoss() }
        }
        .onDisappear {
            bridge.onClose = nil
            games.dismissSantaBoss()
            me.santaBossScreenDidClose()
        }
        .onChange(of: scenePhase) { _, phase in
            // 앱이 뒤로 가면 눌린 손가락 · 키를 놓는다(판은 웹이 멈춘다).
            if phase != .active { bridge.send(SantaBossBridge.pause) }
        }
    }
}

/// 웹 ↔ 앱 다리. 표를 쥐고 서버 호출은 스토어에 맡긴다.
@MainActor
final class SantaBossWebBridge {
    weak var me: MeStore?
    weak var webView: WKWebView?
    var onClose: (@MainActor () -> Void)?
    /// 마지막 시작의 표. 새 시작이 오면 바뀐다.
    private var token: String?

    func receive(_ text: String) {
        guard let message = SantaBossBridge.parse(text) else { return }
        switch message {
        case .ready:
            send(me?.santaBossBootMessage
                 ?? SantaBossBridge.boot(platform: "ios", touch: true, owned: false, tries: 0, until: ""))
            #if DEBUG
            if SantaBossDemo.mode == "won" { webView?.evaluateJavaScript(SantaBossDemo.autoWinScript, completionHandler: nil) }
            #endif
        case .start(let req):
            guard let me else { send(SantaBossBridge.started(req: req, ok: false, status: "net", tries: nil, owned: nil)); return }
            Task { @MainActor [weak self] in
                let result = await me.santaBossStart()
                guard let self else { return }
                if result.ok { self.token = result.token }
                self.send(SantaBossBridge.started(req: req, ok: result.ok, status: result.status, tries: result.tries, owned: result.owned))
            }
        case .clear(let stats):
            guard let me, let token else { send(SantaBossBridge.cleared(status: "bad_token", owned: false)); return }
            Task { @MainActor [weak self] in
                let result = await me.santaBossClear(token: token, stats: stats)
                self?.send(SantaBossBridge.cleared(status: result.status, owned: result.owned))
            }
        case .close:
            onClose?()
        }
    }

    func send(_ message: String) {
        webView?.evaluateJavaScript(SantaBossBridge.script(message), completionHandler: nil)
    }
}

/// 웹뷰. 스크롤 · 확대 · 되돌아가기 몸짓을 끈다. 안전 영역 안에 놓인다(✕ 단추가 노치에 가리지 않게).
struct SantaBossWebView: UIViewRepresentable {
    let bridge: SantaBossWebBridge

    func makeCoordinator() -> SantaBossScriptProxy { SantaBossScriptProxy(bridge: bridge) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: SantaBoss.messageHandlerName)
        config.allowsInlineMediaPlayback = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        #if DEBUG
        // 실제 터치 시험(UI 시험 `SantaBossPlayUITests`)용 — 판 상태 한 줄 · 맞지 않는 몸. 데모 인자로만 켜진다.
        for source in SantaBossDemo.userScripts {
            config.userContentController.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        #endif
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 14 / 255, green: 16 / 255, blue: 48 / 255, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsBackForwardNavigationGestures = false
        web.allowsLinkPreview = false
        bridge.webView = web
        if let url = SantaBossResource.url, let html = try? String(contentsOf: url, encoding: .utf8) {
            web.loadHTMLString(html, baseURL: nil)
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: SantaBossScriptProxy) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: SantaBoss.messageHandlerName)
    }
}

/// 웹 메시지 통로 — 다리를 약하게 쥔다(`WKUserContentController` 가 처리기를 강하게 쥐어 생기는 고리를 끊는다).
@MainActor
final class SantaBossScriptProxy: NSObject, WKScriptMessageHandler {
    private weak var bridge: SantaBossWebBridge?
    init(bridge: SantaBossWebBridge) { self.bridge = bridge }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String else { return }
        bridge?.receive(text)
    }
}

#endif
