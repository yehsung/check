import AppKit
import CheckCore
import WebKit

/// 클라우드 맥 '실제 조작 한 판' — 산타 보스전(웹 게임 창) 쪽 문(대표 #d_h7ztTnuhci5N · 상시 규칙 r_aApYP6hSxReM).
///
/// `--check-play-probe santa` 일 때만 돈다(`CheckPlayProbe.isSanta` — 인자가 없으면 아무 일도 안 한다 · 맥 앱스토어 판엔 없다).
///  ① 로그인 없이 게임 창을 연다. 시작 · 잡기는 서버 대신 이 문이 답한다(시험용 가짜 답 — 운영 서버에 아무것도 안 간다).
///  ② 0.2초마다 웹 판 상태(`__xg` — 화면을 보는 눈, 조작은 하지 않는다)를 읽어
///     창 안 숨은 손쉬운 사용 칸(`santa-state`)의 이름 · 값과 기록 파일 한 줄로 낸다(XCUITest · 고리 도구가 읽는다).
///     자리(bx · plx · 단추)는 **판 상자 안 pt**(웹뷰 왼쪽 위 원점) — 읽는 쪽이 판 상자 자리에 더해 누른다.
///  ③ 창을 닫으면(Esc · 닫기 단추 · [나가기]) 1.5초 뒤 다시 연다 — 시험이 닫는 길 셋을 다 눌러 보게(세 번까지).
///  ⑤ `--check-play-entry` 면 창을 열지 않는다 — 로그인한 것처럼 스토어만 채우고(가짜 세션 · 열린 행사 · 상점 두 칸), 사람처럼 메뉴 막대
///     → 팝오버 [산타] 칸 또는 상점 [도전]을 **진짜 클릭으로** 눌러 들어오기를 기다린다(`qa/mac-play/player/EntryPlayer.swift`).
///     창 내용도 안 바꾼다(기록 파일만 쓴다) · 닫힌 창을 다시 열지 않는다. 가짜 세션의 통신은 러너의 주소 막기가 끊는다.
///  ④ `--check-play-god` 이면 맞아도 하트가 안 준다 — 이기는 판(잡기 · 잡은 화면)까지 입력 길을 보려고. 고리 실험만 쓴다.
@MainActor
enum CheckPlaySanta {
    static let stateID = "santa-state"
    static let godArgument = "--check-play-god"
    static let entryArgument = "--check-play-entry"
    static let isEntry = CheckPlayProbe.isSanta && ProcessInfo.processInfo.arguments.contains(entryArgument)
    /// 하트가 줄어드는 판을 고리 도구가 피하며 두게 날아오는 것까지 자주(0.05초) 적는다 — 보기만 한다(조작은 진짜 키).
    static let watchArgument = "--check-play-watch"
    static let watch = ProcessInfo.processInfo.arguments.contains(watchArgument)
    /// 커서를 창에 넣고 멈추는 동작만 되풀이하는 시험(12-23) — 앱 · 페이지 · 게임이 각각 받은 마지막 자리를 함께 적고, 시킨 때에 일부러 멎는다.
    static let hoverArgument = "--check-play-hover"
    static let hover = ProcessInfo.processInfo.arguments.contains(hoverArgument)
    /// 멎은 자리를 한 번 더 넣는 고침을 켠다(끄고 · 켜고를 같은 앱으로 견준다).
    static let cursorFix = ProcessInfo.processInfo.arguments.contains("--check-play-cursor-fix")
    /// 앱을 새로 띄워 첫 화면과 처음 시작의 멎음을 재는 시험(12-24) — 페이지에 장면 시각을 적는 글을 넣고, 판이 2초 돈 뒤 한 번 꺼낸다.
    static let startTiming = ProcessInfo.processInfo.arguments.contains("--check-play-start")
    static let noWarm = ProcessInfo.processInfo.arguments.contains("--check-play-no-warm")
    private static let early = ProcessInfo.processInfo.arguments.contains("--check-play-early")
    private static var timingSent = false
    private static let warmText = "if(!cfg.touch){live=false;warm();}"
    private static let recorder = """
    <script>(()=>{const r=window.__rt={load:Date.now(),f:[],p:[],down:[],key:[]};let last='';\
    window.addEventListener('keydown',e=>{r.key.push([Date.now(),Math.round(performance.timeOrigin+e.timeStamp),window.__xg?__xg.st().phase:'none']);},true);\
    window.addEventListener('pointerdown',()=>{r.down.push(Date.now());},true);\
    const loop=()=>{const now=Date.now();if(r.f.length<3000)r.f.push(now);let q='none';try{q=window.__xg?__xg.st().phase:'none';}catch(_){}\
    if(q!==last){last=q;r.p.push([q,now]);}requestAnimationFrame(loop);};requestAnimationFrame(loop);})();</script>
    """

    /// 재는 시험에서만 페이지를 손본다. 고침을 끄라고 하면 미리 그리는 줄을 뺀다(뺀 수를 적어 정말 빠졌는지 본다).
    static func page(_ html: String) -> String {
        guard CheckPlayProbe.isSanta, startTiming else { return html }
        let found = html.components(separatedBy: warmText).count - 1
        CheckPlayProbe.write(["event": "page", "warmFound": found, "warm": !noWarm, "at": Date().timeIntervalSince1970])
        let body = noWarm ? html.replacingOccurrences(of: warmText, with: "") : html
        guard let cut = body.range(of: "<script>") else { return body }
        return body.replacingCharacters(in: cut.lowerBound..<cut.lowerBound, with: recorder)
    }

    private static var appMoves = 0
    private static var appLast = CGPoint.zero
    private static var moveMonitor: Any?
    private static var stallSeen = ""
    static let god = ProcessInfo.processInfo.arguments.contains(godArgument)
    /// 게임 논리 크기(santa-boss.html W×H).
    static let gameWidth: CGFloat = 800

    private static var timer: Timer?
    private static var stateView: CheckPlayStateView?
    private static var reading = false
    private static var opens = 0
    private static var closedAt: Date?
    private static var lastPhase = ""
    private static var round = 0
    private static var godRound = -1
    private static var fakeTries = 0

    static func start(store: WorkTimerStore) {
        if isEntry { prepareEntry(store: store) } else { open(store: store) }
        if hover { startHoverWatch() }
        timer = Timer.scheduledTimer(withTimeInterval: watch || hover ? 0.05 : 0.2, repeats: true) { _ in
            MainActor.assumeIsolated { tick(store: store) }
        }
    }

    /// 메뉴 막대부터 누르는 판의 준비 — 로그인 · 그룹 · 열린 행사 · 상점 두 칸. 모두 지어낸 값이다.
    private static func prepareEntry(store: WorkTimerStore) {
        store.hasActivatedStoredSession = true
        store.membershipConfirmed = true
        store.session = SupabaseSession(accessToken: "play-probe", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000001")
        store.currentTeamID = "00000000-0000-0000-0000-0000000000aa"
        store.teamName = "시험 그룹"
        store.rubyBalance = 100
        store.shopCharacters = [
            ShopCharacterRow(id: "fox", price: 60, owned: false, gachaOnly: false, giftOnly: false),
            ShopCharacterRow(id: SantaBoss.characterID, price: 2007, owned: false, gachaOnly: true, giftOnly: true),
        ]
        store.shopLoaded = true
        store.applySantaBoss(SantaBossState(phase: .open, startsAt: Date().addingTimeInterval(-86_400), endsAt: max(realEnd, Date().addingTimeInterval(86_400))))
        CheckPlayProbe.write(["event": "entry-ready", "row": store.santaBossRow != nil, "state": "phase=waiting open=0 opens=0 round=0"])
    }

    /// 진짜 행사가 끝나는 때(1월 6일 밤 12시) — 첫 화면의 날짜 글이 진짜와 같게.
    private static let realEnd = Date(timeIntervalSince1970: 1_799_247_600)

    // MARK: 가짜 서버 답(시험 때만)

    static func fakeStart() -> SantaBossStartResult? {
        guard CheckPlayProbe.isSanta else { return nil }
        fakeTries += 1
        CheckPlayProbe.write(["event": "fake-start", "tries": fakeTries])
        return SantaBossStartResult(ok: true, status: "ok", token: "play-probe-\(fakeTries)", tries: fakeTries, owned: false)
    }

    static func fakeClear(token: String, stats: [String: Int]) -> (status: String, owned: Bool)? {
        guard CheckPlayProbe.isSanta else { return nil }
        CheckPlayProbe.write(["event": "fake-clear", "token": token, "stats": stats])
        return ("ok", true)
    }

    // MARK: 창

    private static func open(store: WorkTimerStore) {
        let controller = SantaBossWindowController.shared
        CheckPlayProbe.write(["event": "opening", "at": Date().timeIntervalSince1970])
        controller.show(store: store)
        opens += 1
        NSApp.activate(ignoringOtherApps: true)
        guard let window = controller.window, let web = controller.webView else { return }
        installStateView(window: window, web: web)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(web)
        CheckPlayProbe.write(["event": "opened", "game": CheckPlayProbe.santaValue, "opens": opens])
    }

    /// 창 내용을 [웹뷰 + 숨은 상태 칸] 묶음으로 바꾼다(한 번만 — 창은 닫아도 컨트롤러가 쥐고 다시 쓴다).
    private static func installStateView(window: NSWindow, web: WKWebView) {
        if let stateView, stateView.superview != nil, stateView.superview === web.superview { return }
        let container = NSView(frame: NSRect(origin: .zero, size: SantaBossWindowController.contentSize))
        container.autoresizingMask = [.width, .height]
        window.contentView = container
        web.frame = container.bounds
        web.autoresizingMask = [.width, .height]
        container.addSubview(web)
        let view = CheckPlayStateView(frame: NSRect(x: 0, y: 0, width: 2, height: 2))
        container.addSubview(view)
        stateView = view
        window.makeFirstResponder(web)
    }

    // MARK: 커서 넣기 되풀이(--check-play-hover)

    /// 앱(AppKit)이 받은 마우스 이동을 센다 — 보기만 하고 그대로 넘긴다.
    private static func startHoverWatch() {
        moveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseEntered]) { event in
            MainActor.assumeIsolated {
                if event.type == .mouseMoved { appMoves += 1; appLast = NSEvent.mouseLocation }
            }
            return event
        }
    }

    /// 시킨 멎음: 기록 파일 옆 `<기록>.cmd` 에 '번호 main|web 초' 를 적으면 한 번 멎는다(main = 앱, web = 게임 화면).
    private static func obeyStall(web: WKWebView) {
        guard let log = CheckPlayProbe.logPath(ProcessInfo.processInfo.arguments),
              let text = try? String(contentsOfFile: log + ".cmd", encoding: .utf8), text != stallSeen else { return }
        let f = text.split(separator: " ")
        guard f.count == 3, let seconds = Double(f[2]) else { return }
        stallSeen = text
        CheckPlayProbe.write(["event": "stall", "id": String(f[0]), "where": String(f[1]), "t": Date().timeIntervalSince1970])
        if f[1] == "main" {
            Thread.sleep(forTimeInterval: seconds)
        } else {
            web.evaluateJavaScript("(()=>{const e=performance.now()+\(seconds * 1000);while(performance.now()<e);return 0;})()", completionHandler: nil)
        }
    }

    /// 페이지가 받은 마우스 이동(수 · 마지막 자리)과 게임의 갈 곳. 앱이 넣은 것(isTrusted 거짓)은 따로 센다.
    private static let hoverScript = """
    JSON.stringify((function(){if(!window.__xg)return {};if(!window.__hv){window.__hv={n:0,x:-1,y:-1,f:0};\
    window.addEventListener('pointermove',function(e){if(e.isTrusted){__hv.n++;__hv.x=e.clientX;__hv.y=e.clientY;}else{__hv.f++;}},true);}\
    var s=__xg.st();if(s.phase==='play'&&s.hp<s.max*0.5)__xg.setHp(s.max);\
    return {n:__hv.n,x:__hv.x,y:__hv.y,f:__hv.f,ptr:__xg.ptr()};})())
    """

    private static func hoverFields(web: WKWebView, window: NSWindow?) async -> String {
        guard let text = try? await web.evaluateJavaScript(hoverScript) as? String,
              let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return "" }
        func n(_ k: String) -> Double { (o[k] as? NSNumber)?.doubleValue ?? -1 }
        func local(_ p: CGPoint) -> CGPoint {
            guard let window else { return .zero }
            return web.convert(window.convertPoint(fromScreen: p), from: nil)
        }
        let app = local(appLast), now = local(NSEvent.mouseLocation), scale = web.bounds.width / gameWidth
        let ptr: Int = n("ptr") < 0 ? -1 : Int((n("ptr") * Double(scale)).rounded())
        let isKey: Int = window?.isKeyWindow == true ? 1 : 0
        let fields: [(String, Int)] = [("ptr", ptr), ("dn", Int(n("n"))), ("dx", Int(n("x"))), ("dfix", Int(n("f"))),
                                       ("an", appMoves), ("ax", Int(app.x)), ("cx", Int(now.x)), ("key", isKey)]
        return fields.map { " \($0.0)=\($0.1)" }.joined()
    }

    // MARK: 0.2초 박자

    private static let script = """
    JSON.stringify((function(){if(!window.__xg)return {phase:'loading'};var s=__xg.st(),u=__xg.ui(),c=__xg.clr(),n=__xg.stats();\
    return {phase:s.phase,clk:s.clk,hp:s.hp,max:s.max,ph:s.ph,hearts:s.hearts,ft:s.ft,bx:s.bx,plx:s.plx,shield:s.shield,rage:s.rage,v:__xg.touch().vx,\
    paused:__xg.paused(),shots:n.shots,hits:n.hits,clr:(c&&c.status)||'',tries:__xg.tries(),scr:u.scr||'',geo:u.geo||{},skill:u.skill,ebs:s.ebs,warn:s.warn};})())
    """

    private static func tick(store: WorkTimerStore) {
        let controller = SantaBossWindowController.shared
        if isEntry, controller.isOpen, closedAt != nil || opens == 0 {
            closedAt = nil
            opens += 1
            CheckPlayProbe.write(["event": "opened", "game": CheckPlayProbe.santaValue, "opens": opens, "by": "click"])
        }
        guard controller.isOpen else {
            if isEntry, opens == 0 {
                CheckPlayProbe.write(["t": Date().timeIntervalSince1970, "state": "phase=waiting open=0 opens=0 round=0", "menu": store.isMenuPresented])
                return
            }
            if closedAt == nil {
                closedAt = Date()
                lastPhase = "closed"
                CheckPlayProbe.write(["event": "closed", "opens": opens])
            }
            CheckPlayProbe.write(["t": Date().timeIntervalSince1970, "state": "phase=closed open=0 opens=\(opens) round=\(round)"])
            if let at = closedAt, Date().timeIntervalSince(at) >= 1.5, opens < 4, !isEntry {
                closedAt = nil
                open(store: store)
            }
            return
        }
        guard !reading, let web = controller.webView else { return }
        if hover { obeyStall(web: web) }
        reading = true
        Task { @MainActor in
            defer { reading = false }
            let raw = try? await web.evaluateJavaScript(script)
            guard let text = raw as? String,
                  let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return }
            await note(object, web: web, window: controller.window)
        }
    }

    private static func note(_ o: [String: Any], web: WKWebView, window: NSWindow?) async {
        let phase = o["phase"] as? String ?? "?"
        if phase == "play", lastPhase != "play" { round += 1 }
        lastPhase = phase
        if god, phase == "play", godRound != round {
            godRound = round
            _ = try? await web.evaluateJavaScript("__xg.god(true); 0")
            CheckPlayProbe.write(["event": "god", "round": round])
        }
        let scale = web.bounds.width / gameWidth
        func n(_ key: String) -> Double { (o[key] as? NSNumber)?.doubleValue ?? -1 }
        func pt(_ x: Double) -> Int { Int((x * scale).rounded()) }
        func center(_ key: String) -> String {
            guard let r = (o["geo"] as? [String: Any])?[key] as? [NSNumber], r.count == 4 else { return "" }
            return "\(pt(r[0].doubleValue + r[2].doubleValue / 2)),\(pt(r[1].doubleValue + r[3].doubleValue / 2))"
        }
        var skill = ""
        if let s = o["skill"] as? [NSNumber], s.count >= 2 { skill = "\(pt(s[0].doubleValue)),\(pt(s[1].doubleValue))" }
        let paused = (o["paused"] as? Bool) == true ? 1 : 0
        let parts = [
            "phase=\(phase)", "round=\(round)", "paused=\(paused)", "open=1", "opens=\(opens)",
            "hearts=\(Int(n("hearts")))", "hp=\(Int(n("hp").rounded()))", "max=\(Int(n("max")))", "ph=\(Int(n("ph")))",
            "shots=\(Int(n("shots")))", "hits=\(Int(n("hits")))", "tries=\(Int(n("tries")))",
            "clr=\(o["clr"] as? String ?? "")", "scr=\(o["scr"] as? String ?? "")",
            "clk=\(String(format: "%.2f", n("clk")))", "ft=\(String(format: "%.2f", n("ft")))",
            "shield=\(String(format: "%.2f", n("shield")))", "rage=\(String(format: "%.2f", n("rage")))", "v=\(String(format: "%.1f", n("v")))",
            "bx=\(pt(n("bx")))", "plx=\(pt(n("plx")))", "py=\(pt(330))",
            "start=\(center("start"))", "again=\(center("again"))", "exit=\(center("exit"))", "skill=\(skill)",
            "bw=\(Int(web.bounds.width))", "bh=\(Int(web.bounds.height))", "god=\(god ? 1 : 0)",
        ]
        var state = parts.joined(separator: " ")
        if watch {
            let shots = (o["ebs"] as? [[Any]] ?? []).compactMap { e -> String? in
                guard e.count >= 7, let kind = e[5] as? String else { return nil }
                let v = [0, 1, 2, 3, 4, 6].map { String(format: "%.1f", (e[$0] as? NSNumber)?.doubleValue ?? 0) }
                return (v + [kind]).joined(separator: ":")
            }
            state += " gb=\(String(format: "%.1f", n("bx"))) gx=\(String(format: "%.1f", n("plx")))"
                + " warn=\((o["warn"] as? [NSNumber] ?? []).map { $0.stringValue }.joined(separator: ",")) ebs=\(shots.joined(separator: ";"))"
        }
        if hover { state += await hoverFields(web: web, window: window) }
        // 이르게 누른 판(--check-play-early)은 시작되지 않는 것이 맞아서, 첫 화면이 4초 돈 때에도 꺼낸다.
        if startTiming, !timingSent, (phase == "play" && n("ft") > 2) || (early && phase == "ready" && n("clk") > 4) {
            timingSent = true
            if let text = try? await web.evaluateJavaScript("JSON.stringify(window.__rt||{})") as? String { CheckPlayProbe.write(["event": "timing", "rt": text]) }
        }
        stateView?.setAccessibilityLabel(state)
        stateView?.setAccessibilityValue(state)
        var line: [String: Any] = ["t": Date().timeIntervalSince1970, "state": state]
        if let rect = boardRectOnScreen(web: web, window: window) {
            line["board"] = [rect.minX, rect.minY, rect.width, rect.height].map { Int($0.rounded()) }
        }
        CheckPlayProbe.write(line)
    }

    /// 웹뷰(판)의 화면 자리(CG 좌표 — 주 화면 왼쪽 위 원점, 클릭 · 캡처가 쓰는 좌표).
    private static func boardRectOnScreen(web: WKWebView, window: NSWindow?) -> CGRect? {
        guard let window, let primary = NSScreen.screens.first else { return nil }
        let onScreen = window.convertToScreen(web.convert(web.bounds, to: nil))
        return CGRect(x: onScreen.minX, y: primary.frame.maxY - onScreen.maxY, width: onScreen.width, height: onScreen.height)
    }
}

/// 숨은 상태 칸 — 그리지 않고 누름도 받지 않는다(손쉬운 사용 트리에만 있다).
final class CheckPlayStateView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityIdentifier(CheckPlaySanta.stateID)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
