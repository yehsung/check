import CheckCore
import Foundation
import Observation
import WebKit
#if os(iOS)
import SwiftUI
import UIKit
#endif

// MARK: - 산타 보스전 판 화면(12-21 · 대표 #d_DsRR0MIxBrlY) — 웹뷰 하나에 번들 `Web/santa-boss.html`(세 기기 같은 파일 · BRIDGE.md)
//
// 미션 화면 산타 줄 [도전] → 앱 루트의 전체 화면 덮개(`MobileRootView`). 떠 있는 동안 앱은 가로다(`GamesStore.rummyInterfaceOrientation` —
// 큐브 · 마작 판과 같은 길). 게임 논리는 800×450(16:9) — 웹이 화면 안에 꽉 채우고 남는 곳은 판 바탕색 띠다.
// 웹 → 앱: ready · start · clear · close. 앱 → 웹: boot · started · cleared · pause(`SantaBossBridge`).
// 표(token)는 이 화면이 쥔다 — 마지막 시작의 표만 유효(서버도 같다). 닫으면 판을 버린다(서버 표는 30분 뒤 저절로 죽는다).
//
// 12-22 입력 연결 검토(IOS-1 · IOS-3): 다리 · 통로 · 웹뷰 설정은 플랫폼 무관(WebKit 은 맥에도 있다) — 맥 `swift test` 가 번들 html +
// 진짜 다리 + 스텁 서버를 묶어 '손가락 → 웹 → 엔진 → 다리 → 서버'를 늘 잰다(`V1029SantaBossInputEngineTests`). 화면(SwiftUI)만 아이폰 전용.

/// 번들 게임 파일 자리(맥 스위트가 파일이 들었는지 잰다).
package enum SantaBossResource {
    package static var url: URL? {
        Bundle.module.url(forResource: SantaBoss.resourceName, withExtension: "html", subdirectory: "Web")
    }
}

/// 판 바탕색 — B 판 html 바탕(#070d18)과 같다. 두 모드 같은 색(게임 화면은 그림이 정한 밤하늘이다).
package enum SantaBossPalette {
    package static let red = 7.0 / 255, green = 13.0 / 255, blue = 24.0 / 255
}

/// 웹 ↔ 앱 다리. 표를 쥐고 서버 호출은 스토어에 맡긴다. 웹이 그려지지 않을 때 앱 쪽 예비 ✕ 를 세운다(IOS-3).
@MainActor
@Observable
package final class SantaBossWebBridge {
    @ObservationIgnored package weak var me: MeStore?
    @ObservationIgnored package weak var webView: WKWebView?
    @ObservationIgnored package var onClose: (@MainActor () -> Void)?
    /// 웹이 ready 를 보냈다(판이 그려졌다).
    package private(set) var webReady = false
    /// 앱 쪽 예비 ✕ — 웹이 그려지지 않을 때(파일을 못 읽음 · 웹 프로세스가 죽음 · ready 가 안 옴) 갇히지 않게 나가는 길.
    /// 웹 안 ✕ 와 같은 자리 · 같은 모양이고, 웹이 ready 를 보내면 걷힌다.
    package private(set) var showsFallbackClose = false
    /// 판 화면이 뜬 뒤 이만큼 ready 가 안 오면 예비 ✕ 를 세운다.
    @ObservationIgnored package var fallbackDelay: Duration = .seconds(3)
    /// 웹 프로세스가 죽어 처음부터 다시 불러온 횟수.
    @ObservationIgnored package private(set) var reloads = 0
    /// 마지막 시작의 표 · 그 시작 번호(겹친 시작의 늦은 답이 뒤 표를 덮지 않게 — IOS-4).
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var latestStartReq: Int?
    @ObservationIgnored private var fallbackTask: Task<Void, Never>?

    package init() {}

    package func receive(_ text: String) {
        guard let message = SantaBossBridge.parse(text) else { return }
        switch message {
        case .ready:
            webReady = true
            fallbackTask?.cancel()
            showsFallbackClose = false
            send(me?.santaBossBootMessage
                 ?? SantaBossBridge.boot(platform: "ios", touch: true, owned: false, tries: 0, until: ""))
            #if DEBUG
            if SantaBossDemo.mode == "won" { webView?.evaluateJavaScript(SantaBossDemo.autoWinScript, completionHandler: nil) }
            #endif
        case .start(let req):
            latestStartReq = req
            guard let me else { send(SantaBossBridge.started(req: req, ok: false, status: "net", tries: nil, owned: nil)); return }
            Task { @MainActor [weak self] in
                let result = await me.santaBossStart()
                guard let self else { return }
                if result.ok, self.latestStartReq == req { self.token = result.token }
                self.send(SantaBossBridge.started(req: req, ok: result.ok, status: result.status, tries: result.tries, owned: result.owned))
            }
        case .clear(let stats):
            guard let me, let token else { send(SantaBossBridge.cleared(status: "bad_token", owned: false)); return }
            Task { @MainActor [weak self] in
                let result = await me.santaBossClear(token: token, stats: stats)
                self?.send(SantaBossBridge.cleared(status: result.status, owned: result.owned))
            }
        case .close:
            close()
        }
    }

    package func send(_ message: String) {
        webView?.evaluateJavaScript(SantaBossBridge.script(message), completionHandler: nil)
    }

    /// 판을 닫는다(웹 ✕ · [나가기] · 앱 쪽 예비 ✕ 가 모두 이 길).
    package func close() {
        onClose?()
    }

    /// 번들 html 을 (다시) 불러온다. 못 읽으면 예비 ✕ 를 바로 세운다.
    package func load() {
        guard let web = webView else { return }
        webReady = false
        #if DEBUG
        if SantaBossDemo.blank {
            web.loadHTMLString("<html><body style=\"background:#070d18\"></body></html>", baseURL: nil)
            return
        }
        #endif
        if let url = SantaBossResource.url, let html = try? String(contentsOf: url, encoding: .utf8) {
            web.loadHTMLString(html, baseURL: nil)
        } else {
            showsFallbackClose = true
        }
    }

    /// 판 화면이 떴다 — `fallbackDelay` 안에 ready 가 안 오면 예비 ✕.
    package func armFallback() {
        fallbackTask?.cancel()
        let delay = fallbackDelay
        fallbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled, !self.webReady else { return }
            self.showsFallbackClose = true
        }
    }

    package func disarmFallback() {
        fallbackTask?.cancel()
        fallbackTask = nil
    }

    /// 웹 프로세스가 죽었다(메모리 부족 · 오래 뒤 돌아옴) — 판은 잃었다. 처음부터 다시 불러오고, 그래도 안 그려지면 예비 ✕.
    package func webContentDidTerminate() {
        token = nil
        reloads += 1
        load()
        armFallback()
    }

    /// 불러오기가 실패했다 — 예비 ✕.
    package func loadDidFail() {
        webReady = false
        showsFallbackClose = true
    }

    // MARK: 화면 배선 — 아이폰 판 화면(SwiftUI · 맥 스위트에 안 보임)은 아래 넷만 부른다. 줄마다 맥 시험이 값으로 잰다(입력 연결 검토 ② 12-22).

    /// 판 화면이 떴다 — 스토어를 잇고, 닫기 길(웹 ✕ · [나가기] · 예비 ✕)이 판 화면을 내리게 하고, 예비 ✕ 시계를 건다.
    package func screenAppeared(me: MeStore, games: GamesStore) {
        self.me = me
        onClose = { [weak games] in games?.dismissSantaBoss() }
        armFallback()
    }

    /// 판 화면이 내려갔다(어느 길로든) — 시계를 끄고, 화면 깃발을 내리고, 미션 줄을 서버로 맞춘다.
    package func screenDisappeared(me: MeStore, games: GamesStore) {
        disarmFallback()
        onClose = nil
        games.dismissSantaBoss()
        me.santaBossScreenDidClose()
    }

    /// 앱 활성 상태가 바뀌었다 — 뒤로 가면(활성 아님) 눌린 손가락 · 키를 놓게 웹을 멈춘다(판은 웹이 멈춘다).
    package func scenePhaseChanged(isActive: Bool) {
        if !isActive { send(SantaBossBridge.pause) }
    }

    /// 앱 쪽 예비 ✕ 를 눌렀다 — 웹 ✕ 와 같은 닫기 길.
    package func fallbackCloseTapped() {
        close()
    }
}

/// 웹 메시지 · 탐색 통로 — 다리를 약하게 쥔다(`WKUserContentController` 가 처리기를 강하게 쥐어 생기는 고리를 끊는다).
@MainActor
package final class SantaBossScriptProxy: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private weak var bridge: SantaBossWebBridge?
    package init(bridge: SantaBossWebBridge) { self.bridge = bridge }

    package func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String else { return }
        bridge?.receive(text)
    }

    package func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        bridge?.webContentDidTerminate()
    }

    package func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        bridge?.loadDidFail()
    }

    package func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        bridge?.loadDidFail()
    }
}

/// 웹뷰 만들기(두 플랫폼 같은 설정 — 맥 시험이 아이폰과 같은 웹뷰를 잰다). 스크롤 · 확대 · 되돌아가기 몸짓을 끈다.
package enum SantaBossWebKit {
    @MainActor
    package static func makeWebView(bridge: SantaBossWebBridge, proxy: SantaBossScriptProxy, frame: CGRect) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(proxy, name: SantaBoss.messageHandlerName)
        config.mediaTypesRequiringUserActionForPlayback = .all
        #if os(iOS)
        config.allowsInlineMediaPlayback = false
        #endif
        #if DEBUG
        // 실제 터치 시험(UI 시험 `SantaBossPlayUITests`)용 — 판 상태 한 줄 · 맞지 않는 몸. 데모 인자로만 켜진다.
        for source in SantaBossDemo.userScripts {
            config.userContentController.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        #endif
        let web = WKWebView(frame: frame, configuration: config)
        web.navigationDelegate = proxy
        web.allowsBackForwardNavigationGestures = false
        #if os(iOS)
        let background = UIColor(red: SantaBossPalette.red, green: SantaBossPalette.green, blue: SantaBossPalette.blue, alpha: 1)
        web.isOpaque = false
        web.backgroundColor = background
        web.scrollView.backgroundColor = background
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        // 확대 끔: 실제 근거는 html viewport(user-scalable=no · maximum-scale=1). 줌 배율 범위도 1 로 묶는다(핀치 인식기는 만들 때 없을 수 있다).
        web.scrollView.minimumZoomScale = 1
        web.scrollView.maximumZoomScale = 1
        web.allowsLinkPreview = false
        #endif
        bridge.webView = web
        bridge.load()
        return web
    }

    @MainActor
    package static func tearDown(_ web: WKWebView) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: SantaBoss.messageHandlerName)
    }
}

#if os(iOS)

private let santaBossBackground = Color(red: SantaBossPalette.red, green: SantaBossPalette.green, blue: SantaBossPalette.blue)

struct SantaBossScreen: View {
    let me: MeStore
    let games: GamesStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var bridge = SantaBossWebBridge()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            santaBossBackground.ignoresSafeArea()
            SantaBossWebView(bridge: bridge)
            if bridge.showsFallbackClose {
                SantaBossFallbackClose { bridge.fallbackCloseTapped() }
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        // 가로 판 아래 끝의 [던지기] 단추 자리에서 홈 막대 몸짓이 먼저 먹지 않게(큐브 판과 같다).
        .defersSystemGestures(on: .all)
        // 배선은 다리 함수 넷만(맥 시험이 값으로 재고, 아래 부르는 줄은 소스 계약 시험이 지킨다).
        .onAppear { bridge.screenAppeared(me: me, games: games) }
        .onDisappear { bridge.screenDisappeared(me: me, games: games) }
        .onChange(of: scenePhase) { _, phase in bridge.scenePhaseChanged(isActive: phase == .active) }
    }
}

/// 앱 쪽 예비 ✕ — 웹 안 ✕(`#x`: 오른쪽 위 10pt · 40pt 원 · 금테)와 같은 자리 · 같은 모양. 웹이 그려지지 않을 때만 선다.
private struct SantaBossFallbackClose: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 233 / 255, blue: 176 / 255))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(red: 26 / 255, green: 16 / 255, blue: 8 / 255).opacity(0.82)))
                .overlay(Circle().stroke(Color(red: 216 / 255, green: 168 / 255, blue: 74 / 255), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("닫기")
        .accessibilityIdentifier("santa-boss-fallback-close")
        .padding(.top, 10)
        .padding(.trailing, 10)
    }
}

/// 웹뷰(UIKit). 설정은 `SantaBossWebKit` 한 곳.
struct SantaBossWebView: UIViewRepresentable {
    let bridge: SantaBossWebBridge

    func makeCoordinator() -> SantaBossScriptProxy { SantaBossScriptProxy(bridge: bridge) }

    func makeUIView(context: Context) -> WKWebView {
        SantaBossWebKit.makeWebView(bridge: bridge, proxy: context.coordinator, frame: .zero)
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: SantaBossScriptProxy) {
        SantaBossWebKit.tearDown(uiView)
    }
}

#endif
