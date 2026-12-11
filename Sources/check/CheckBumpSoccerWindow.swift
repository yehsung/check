import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 박치기 축구 창 (RULES §5.2 — 888×470 · 연습 + 1:1)
//
// 0.4.7 부터 창은 두 단계다(`DuelWindowStage.swift` — 인계 §2): **대기창** 820×600(열두 1:1 창 같은 틀)과 **판**(1:1 · 연습) 888×470
// (`BumpSoccerWindowLayout.contentSize` 그대로). 어느 단계인지는 화면(`BumpSoccerPanel` 의 `.duelWindowStage`)이 정하고 창 틀은
// `DuelWindowChrome` 이 바꾼다(위 가운데 점 고정 · 화면 안으로).
// 길건너 1:1 창(`CheckCrossyDuelWindow.swift`)의 형제다: 지연 생성 · 멱등 `show()` · 고정 크기(`.resizable` 없음) · `.miniaturizable` ·
// `hidesOnDeactivate=false` · darkAqua · 시험 알파 0 · 첫 클릭을 받는 호스팅 뷰 · 자기 주사율 모니터 · 창 전용 로컬 키 모니터.
// 길건너와 다른 것:
//   · **키를 잃으면 판이 멈춘다**(`windowDidResignKey` → 정지 — RULES §3 '창이 키를 잃으면 자동 정지'). 연습은 서버 시계가 없는
//     기기 판이라 사람이 안 보는 동안 흘려보낼 까닭이 없다. 최소화 · 닫기도 같다(닫기 = 그만하기, 묻지 않음).
//   · **누르고 있는 키가 있다**(←/A · →/D). 그래서 뗌을 늘 받아 놓고, 키를 잃을 때 눌림을 모두 놓는다(남의 창으로 간 뗌을 못 받으므로).
//     ⌘ · ⌃ · ⌥ 가 눌리는 순간에도 이동 키를 놓는다(⌘ 동안 뗀 keyUp 은 사라질 수 있다 — 12-07 검토 · `modifierReleasesHeld`).
//   · App Nap 은 판이 도는 동안만 붙든다(`BumpSoccerActivityHold` — 모델 신호를 이 컨트롤러가 직접 잇는다).
// 사이드바 문 → 이 창: 스토어(`openBumpSoccerFromMiniGame`)가 `BumpSoccerWindowDoor.present` 를 부른다(`CheckApp` 배선 — 시험에서는 nil
// 이라 창이 안 뜬다).

/// 박치기 축구 **판 화면**(1:1 · 연습)의 고정 레이아웃. 순수 상수 — 창 크기를 두 곳에 적지 않는다(대기창은 공용 `DuelLobbyLayout`).
///
/// 판 화면 세 열 [나 232 | 20 | 캔버스 344 | 20 | 상대 232] = 848 · 여백 20×2 → 폭 888.
/// 높이 = 여백 20 + 머리글 40 + 간격 12 + 캔버스 356 + 조작 줄 22 + 여백 20 = 470.
/// 옆 열 = 카드 332 + 간격 12 + 단추 34 = 378(= 캔버스 + 조작 줄).
enum BumpSoccerWindowLayout {
    static let contentPadding: CGFloat = 20
    static let headerHeight: CGFloat = 40
    static let headerSpacing: CGFloat = 12
    static let columnSpacing: CGFloat = 20
    static let sideColumnWidth: CGFloat = 232
    static let sideCardHeight: CGFloat = 332
    static let sideSpacing: CGFloat = 12
    static let actionRowHeight: CGFloat = 34
    static let controlRowHeight: CGFloat = 22
    static let canvasCorner: CGFloat = 14

    /// 판 캔버스 — 미니게임 · 1:1 창들과 **같은 상수 한 벌**.
    static var canvasSize: CGSize { MiniGameWindowLayout.canvasSize }

    static var bodyHeight: CGFloat { canvasSize.height + controlRowHeight }
    static var innerWidth: CGFloat { sideColumnWidth * 2 + columnSpacing * 2 + canvasSize.width }

    static var contentSize: CGSize {
        CGSize(width: innerWidth + contentPadding * 2,
               height: contentPadding * 2 + headerHeight + headerSpacing + bodyHeight)
    }

    /// 창 콘텐츠 좌표(위 → 아래)의 캔버스 사각형.
    static var canvasRect: CGRect {
        CGRect(x: contentPadding + sideColumnWidth + columnSpacing, y: contentPadding + headerHeight + headerSpacing,
               width: canvasSize.width, height: canvasSize.height)
    }
}

/// 사이드바 문 → 창을 여는 고리(앱 배선이 채운다 — 시험에서는 nil 이라 창이 안 뜬다).
@MainActor
enum BumpSoccerWindowDoor {
    static var present: (@MainActor () -> Void)?
}

/// 1:1 자리(로비 왼쪽)가 열렸는가 — 앱 배선이 서버 문(`BumpSoccerDuelStore.doorOpen` · `bump_soccer_min_build()` ≤ 이 앱 build)에 잇는다.
/// 기본은 닫힘(시험 · 배선 전) — 닫혀 있으면 1:1 칸을 아예 안 그린다(미리보기 그대로).
@MainActor
enum BumpSoccerDuelSlot {
    static var isOpen: @MainActor () -> Bool = { false }
}

/// 첫 클릭을 받는 호스팅 뷰(메뉴바 앱이라 사람은 늘 다른 앱에서 온다 — 비활성 창의 첫 클릭이 '창 앞으로'에 먹히지 않게).
final class BumpSoccerHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class CheckBumpSoccerWindowController: NSObject, NSWindowDelegate {
    static let shared = CheckBumpSoccerWindowController()

    static let windowTitle = BumpSoccerNoticeText.gameName
    /// 창 위치 키 = 창 식별자. `MiniGameSpaceKey.standaloneWindowIDs` 와 키 모니터 게이트가 이 문자열을 읽는다.
    static let frameAutosaveName = "check.bump-soccer.window"

    /// 대기창 단계 콘텐츠 크기(0.4.7 — 열두 1:1 창 같은 820×600). 창은 이 크기로 태어난다.
    nonisolated static let lobbyContentSize = DuelLobbyLayout.contentSize
    /// 판 단계(1:1 · 연습) 콘텐츠 크기 — 지금 판 크기 그대로(`BumpSoccerWindowLayout.contentSize` 888×470).
    nonisolated static let boardContentSize = BumpSoccerWindowLayout.contentSize

    let model: BumpSoccerPracticeModel
    let frameRateMonitor = MiniGameFrameRateMonitor()
    let activityHold: BumpSoccerActivityHold

    private var content: (@MainActor (BumpSoccerPracticeModel, MiniGameFrameRateMonitor) -> AnyView)?
    /// 1:1 스토어(앱 배선 — nil 이면 연습만). 창 보임 · 가림 · 닫힘 · 키 창 잃음을 이 스토어에도 알린다.
    private(set) var duel: BumpSoccerDuelStore?
    private var windowStorage: NSWindow?
    private var screenObserver: NSObjectProtocol?

    private(set) var isOpen = false
    private(set) var frameAutosaveActive = false
    /// 창이 닫혔다 — `true` = 사람이 닫음(빨간 점 · ⌘W), `false` = 프로그램 닫기. 앱 배선이 `duelWindowDidClose(.bumpSoccer, byUser:)` 로 잇는다.
    var onClosed: (@MainActor (_ byUser: Bool) -> Void)?
    var hasWindow: Bool { windowStorage != nil }
    var currentWindow: NSWindow? { windowStorage }

    init(model: BumpSoccerPracticeModel = BumpSoccerPracticeModel(), activityHold: BumpSoccerActivityHold = BumpSoccerActivityHold()) {
        self.model = model
        self.activityHold = activityHold
        super.init()
        model.onHoldingActivityChange = { [weak activityHold] holding in activityHold?.set(holding) }
    }

    // MARK: 배선

    /// 앱 시작 시 1회. `me` = 내 이름 · 착용 캐릭터(왼쪽 카드) · `duel` = 1:1 스토어.
    func configure(me: @escaping @MainActor () -> ChessPlayerFace = { ChessPlayerFace.fallback }, duel: BumpSoccerDuelStore? = nil) {
        self.duel = duel
        content = { model, monitor in
            AnyView(BumpSoccerPanel(model: model, me: me, frameRateMonitor: monitor, duel: duel))
        }
    }

    // MARK: 창

    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let content else { return nil }
        let created = Self.makeWindow()
        let hosting = BumpSoccerHostingView(rootView: content(model, frameRateMonitor))
        hosting.autoresizingMask = [.width, .height]
        created.contentView = hosting
        created.delegate = self
        if !created.setFrameUsingName(Self.frameAutosaveName) { created.center() }
        frameAutosaveActive = created.setFrameAutosaveName(Self.frameAutosaveName)
        // 창 단계: 새 창은 대기창으로 둔다(저장된 자리가 판 크기여도 그 **위 가운데 점**을 두고 820×600 으로) · 호스팅 뷰가 창 크기를
        // 붙들지 않게. 판이 서 있으면 화면이 곧바로 판 단계를 알린다.
        DuelWindowChrome.prepare(created, hosting: hosting)
        windowStorage = created
        observeScreenParameters()
        return created
    }

    /// 박치기 축구 창을 만든다(대기창 크기로 태어난다 — 단계 바꾸기는 `DuelWindowChrome`).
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

    /// 창을 연다(멱등 — 최소화돼 있으면 되살린다).
    func show() {
        guard let window else { return }
        if !CheckPanelVisibility.isRunningTests { NSApp.activate() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        // 마지막 단계를 다시 입힌다(대기창 / 판 — 닫힌 사이 바뀐 화면 배율 · 자리도 여기서 맞춘다).
        DuelWindowChrome.reapply(window)
        window.makeKeyAndOrderFront(nil)
        isOpen = true
        frameRateMonitor.update(for: window)
        installKeys()
        duel?.windowDidShow()
    }

    /// 프로그램 닫기(로그아웃 · 계정 전환). 판은 끝난다(연습 — 잃을 것이 없다).
    func close() {
        windowStorage?.orderOut(nil)
        isOpen = false
        model.windowDidClose()
        duel?.windowDidClose()
        onClosed?(false)
    }

    /// 사람이 닫음 — 연습은 그만하기, **1:1 은 기권이 아니다**(판은 계속 흐르고 장 · 보고도 간다 — 스토어 `windowDidClose`).
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = false
        model.windowDidClose()
        duel?.windowDidClose()
        onClosed?(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        model.windowDidResignKey()
        duel?.releaseKeys()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        model.windowDidResignKey()
        duel?.windowDidHide()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage, isOpen else { return }
        duel?.windowDidShow()
    }

    /// 가려짐 · 다시 보임 — 1:1 스토어의 말풍선 문(규칙 1)과 판 밖 폴링이 이 값을 읽는다.
    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage, isOpen else { return }
        duel?.windowOcclusionDidChange(visible: window.occlusionState.contains(.visible))
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowStorage else { return }
        frameRateMonitor.update(for: window)
    }

    /// 크기 바꾸기 없음 — 지금 단계(대기창 · 판)의 크기 그대로.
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
        guard !BumpSoccerKeys.isInstalled(for: self) else { return }
        BumpSoccerKeys.install(owner: self, window: { [weak self] in self?.windowStorage }, model: { [weak self] in self?.model },
                               duel: { [weak self] in self?.duel })
    }

    #if DEBUG
    func discardWindowForTesting() {
        isOpen = false
        if BumpSoccerKeys.isInstalled(for: self) { BumpSoccerKeys.remove() }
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

// MARK: - App Nap 붙들기 (판이 도는 동안만)

/// 연습 판 프레임 루프가 도는 동안 App Nap 을 막는다 — 창이 가려진 채 루프가 늦춰지면 걸음이 1/30초 상한에 걸려 판이 느려진다.
/// `.userInitiatedAllowingIdleSystemSleep` 이라 시스템 잠자기는 막지 않는다. 정지 · 결과 · 로비에서는 놓는다(유휴 0%).
@MainActor
final class BumpSoccerActivityHold {
    static let reason = "아잉 박치기 축구 판 진행 중 — 프레임을 제때 그린다"
    private let begin: @MainActor (String) -> NSObjectProtocol
    private let end: @MainActor (NSObjectProtocol) -> Void
    private(set) var token: NSObjectProtocol?

    init(begin: @escaping @MainActor (String) -> NSObjectProtocol = { reason in
             ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: reason)
         },
         end: @escaping @MainActor (NSObjectProtocol) -> Void = { ProcessInfo.processInfo.endActivity($0) }) {
        self.begin = begin
        self.end = end
    }

    var isHolding: Bool { token != nil }

    /// 같은 값이 두 번 와도 활동은 하나만 쥔다.
    func set(_ holding: Bool) {
        if holding {
            guard token == nil else { return }
            token = begin(Self.reason)
        } else if let held = token {
            token = nil
            end(held)
        }
    }
}

// MARK: - 키 (이 창 전용)

/// 키 한 번 → 판 입력의 **순수 규칙**. NSEvent 없이 시험이 두드린다.
///
/// ←/A · →/D = 누르고 있기(누름 · 뗌 둘 다 뜻이 있다) · ↑/W = 점프 · 스페이스 = 차기 · esc = 정지/이어하기. 물리 keyCode 라 한글 입력기에서도 같다.
enum BumpSoccerKeyRule {
    enum Control: Equatable, Sendable {
        case left, right, jump, kick, escape
    }

    enum Command: Equatable, Sendable {
        case press(Control, keyCode: UInt16)
        case release(Control, keyCode: UInt16)
    }

    static let leftCodes: Set<UInt16> = [123, 0]
    static let rightCodes: Set<UInt16> = [124, 2]
    static let jumpCodes: Set<UInt16> = [126, 13]

    static func control(forKeyCode code: UInt16) -> Control? {
        if leftCodes.contains(code) { return .left }
        if rightCodes.contains(code) { return .right }
        if jumpCodes.contains(code) { return .jump }
        if code == MiniGameSpaceKey.spaceKeyCode { return .kick }
        if code == MiniGameSpaceKey.escapeKeyCode { return .escape }
        return nil
    }

    /// 수식키 변화(`.flagsChanged`)가 **누르고 있는 이동 키를 놓게 하는가**(12-07 검토 — 언덕 드라이브 3f0dac96 과 같은 길).
    ///
    /// ⌘(· ⌃ · ⌥)가 눌린 동안 뗀 키의 keyUp 은 사라질 수 있다(테트리스 8초 그물 · 언덕 페달이 막은 그 출구). 그러면 ← 를 누른 채 ⌘ 를 누르고
    /// ← 를 뗀 뒤 ⌘ 를 떼면 눌림이 남아 손 뗀 아잉이 혼자 달린다. 그래서 수식키가 **눌리는 순간** 이동 키를 놓는다 — 대가는 "⌘ 를 눌렀다 떼면
    /// 다시 눌러야 한다" 하나다(수식키가 붙은 이동 키는 애초에 게임 키가 아니다 — `hasModifier`, ⌘W 보호). ⇧ · fn · Caps Lock 과
    /// 수식키를 **뗄 때**(빈 깃발)는 놓지 않는다.
    static func modifierReleasesHeld(_ flags: NSEvent.ModifierFlags) -> Bool {
        !flags.intersection([.command, .control, .option]).isEmpty
    }

    /// 키 사건 하나. `belongs` = 키가 향한 창이 이 창인가 · `live` = 판 화면이고 판이 안 끝났는가(정지 · 3-2-1 포함).
    /// 반환: 삼키는가 · 판으로 보낼 명령.
    static func handle(keyCode: UInt16, isUp: Bool, isRepeat: Bool, hasModifier: Bool,
                       belongs: Bool, live: Bool) -> (consumed: Bool, command: Command?) {
        guard let control = control(forKeyCode: keyCode) else { return (false, nil) }
        // 남의 창 · 로비 · 결과에서는 아무것도 삼키지 않는다(초점 단추 · 다른 창의 키를 빼앗지 않는다).
        guard belongs, live else { return (false, nil) }
        // 뗌은 늘 받는다 — 수정 키가 섞여도(⌘ 를 누른 채 ← 를 떼도 눌림이 남지 않게).
        if isUp { return (true, .release(control, keyCode: keyCode)) }
        guard !hasModifier else { return (false, nil) }
        // 키 반복은 삼키기만 한다(누르고 있기는 처음 누름 하나로 충분하고, 점프 · 차기는 새 누름만 뜻이 있다).
        guard !isRepeat else { return (true, nil) }
        return (true, .press(control, keyCode: keyCode))
    }
}

/// 박치기 축구 창의 로컬 키 모니터(앱 하나에 하나). 전역 모니터가 아니다 — 전역 모니터는 우리 앱이 활성일 때 눈이 먼다.
@MainActor
enum BumpSoccerKeys {
    nonisolated(unsafe) private static var token: Any?
    private static weak var owner: AnyObject?

    static var isInstalled: Bool { token != nil }

    static func isInstalled(for candidate: AnyObject) -> Bool { token != nil && owner === candidate }

    /// 모니터가 받는 사건. `.flagsChanged` 는 수식키가 눌리는 순간 이동 키를 놓으려고 받는다(`BumpSoccerKeyRule.modifierReleasesHeld`).
    static let eventMask: NSEvent.EventTypeMask = [.keyDown, .keyUp, .flagsChanged]

    /// 사건 하나에서 판정에 쓰는 값만 뽑은 것(NSEvent 는 메인 액터 클로저로 못 넘긴다 — Swift 6).
    enum Stroke: Equatable, Sendable {
        case key(keyCode: UInt16, isUp: Bool, isRepeat: Bool, hasModifier: Bool, windowNumber: Int)
        /// 수식키 변화. `releasesHeld` = ⌘ · ⌃ · ⌥ 중 하나가 눌려 있다.
        case modifiers(releasesHeld: Bool)
    }

    /// NSEvent → 판정 값. ★ 수식키 사건은 **`isARepeat` 를 읽기 전에** 가른다 — `isARepeat` 은 키 사건(keyDown · keyUp)에서만
    /// 뜻이 있고 `.flagsChanged` 에서 읽으면 예외로 앱이 죽는다. 키 · 수식키 사건이 아니면 nil(그대로 흘린다).
    nonisolated static func stroke(of event: NSEvent) -> Stroke? {
        switch event.type {
        case .flagsChanged:
            return .modifiers(releasesHeld: BumpSoccerKeyRule.modifierReleasesHeld(event.modifierFlags))
        case .keyDown, .keyUp:
            let isUp = event.type == .keyUp
            return .key(keyCode: event.keyCode, isUp: isUp, isRepeat: isUp ? false : event.isARepeat,
                        hasModifier: !event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                        windowNumber: event.windowNumber)
        default:
            return nil
        }
    }

    static func install(owner newOwner: AnyObject, window: @escaping @MainActor () -> NSWindow?,
                        model: @escaping @MainActor () -> BumpSoccerPracticeModel?,
                        duel: @escaping @MainActor () -> BumpSoccerDuelStore? = { nil }) {
        remove()
        owner = newOwner
        token = NSEvent.addLocalMonitorForEvents(matching: eventMask) { event in
            guard let stroke = stroke(of: event) else { return event }
            let consumed = MainActor.assumeIsolated { () -> Bool in
                var eventWindow: NSWindow?
                if case .key(_, _, _, _, let number) = stroke { eventWindow = NSApp.window(withWindowNumber: number) }
                return receive(stroke, eventWindow: eventWindow, gameWindow: window(), model: model(), duel: duel())
            }
            return consumed ? nil : event
        }
    }

    /// 모니터가 뽑은 값 하나를 판정한다(시험이 합성 NSEvent → `stroke(of:)` → 이 문으로 모니터와 같은 길을 밟는다). 반환 = 삼키는가.
    /// 수식키 사건은 **삼키지 않는다**(⌘ 단축키가 살아야 한다) — 눌림만 놓는다(정지하지 않는다).
    @discardableResult
    static func receive(_ stroke: Stroke, eventWindow: NSWindow?, gameWindow: NSWindow?, model: BumpSoccerPracticeModel?,
                        duel: BumpSoccerDuelStore? = nil) -> Bool {
        switch stroke {
        case .modifiers(let releasesHeld):
            if releasesHeld {
                model?.releaseHeldKeys()
                duel?.releaseHeldMoves()
            }
            return false
        case .key(let keyCode, let isUp, let isRepeat, let hasModifier, _):
            return handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                          eventWindow: eventWindow, gameWindow: gameWindow, model: model, duel: duel)
        }
    }

    /// 모니터의 판정 그대로(시험이 합성 NSEvent 없이 밟는 문과 같은 길).
    @discardableResult
    /// 1:1 판(3-2-1 · 판 — 이 기기 판 · 끝 확정 전)이면 키는 1:1 스토어로 간다(esc 는 삼키기만 — 1:1 에 정지가 없다). 아니면 연습.
    static func handle(keyCode: UInt16, isUp: Bool, isRepeat: Bool = false, hasModifier: Bool = false,
                       eventWindow: NSWindow?, gameWindow: NSWindow?, model: BumpSoccerPracticeModel?,
                       duel: BumpSoccerDuelStore? = nil) -> Bool {
        let belongs = MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: gameWindow)
        if let duel, duel.match != nil {
            // 1:1 판이 서 있는 동안 연습 판은 없다(키가 뒤의 연습 모델로 새지 않게 — 결과 · 준비 화면에서도).
            let result = BumpSoccerKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                                  belongs: belongs, live: duel.takesKeys || (isUp && belongs))
            if let command = result.command { duel.apply(command) }
            return result.consumed
        }
        let result = BumpSoccerKeyRule.handle(keyCode: keyCode, isUp: isUp, isRepeat: isRepeat, hasModifier: hasModifier,
                                              belongs: belongs, live: model?.takesKeys ?? false)
        if let command = result.command { model?.apply(command) }
        return result.consumed
    }

    static func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        owner = nil
    }
}
