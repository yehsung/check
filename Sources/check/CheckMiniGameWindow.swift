import AppKit
import SwiftUI
import CheckCore

// MARK: - 왜 팝오버 패널이 아니라 별도 창인가 (v0.2.46)
//
// 미니게임은 처음에 팀 카드 자리를 대체하는 하위 패널이었다. 실사용에서 두 가지가 걸렸다:
//   · 팝오버는 **다른 곳을 클릭하면 닫힌다.** 게임 중에 실수로 바깥을 누르면 판이 통째로 날아간다.
//   · 폭이 340 에 갇힌다(콘텐츠 292). 플래피의 논리 캔버스가 292×200 인데 여백이 0이라 더 키울 길이 없었다.
// 사용자 요구는 "설정 창처럼 별도 팝업으로 띄워 원하는 자리에 옮겨 놓고 하고 싶다" 였다.
//
// 창 계층은 새로 발명하지 않는다 — `CheckSettingsWindow.swift` 가 이미 이 저장소가 치러 본 값이다
// (지연 생성 · 멱등 열기 · 닫아도 파괴 안 함 · 자동저장 이름 · 고착 감시자 + 재생성 상한 · 테스트 알파 0).
// 그 파일의 머리 주석에 적힌 "왜 직접 만든 NSWindow 인가"(SwiftUI `Settings` scene 을 버린 이유)는
// 여기에도 그대로 적용된다. 다른 점만 아래에 적는다.
//
// 설정 창과 다른 점:
//   · `.miniaturizable` 을 **넣는다.** 설정은 잠깐 들렀다 닫는 표면이라 최소화가 오히려 창을 잃는 길이지만
//     (LSUIElement 는 Dock 타일이 없다), 게임 창은 "치워 뒀다 이따 다시" 가 자연스러운 표면이다.
//     Dock 타일이 없어 되찾는 길은 결국 팝오버 레일의 미니게임 버튼(= `show()`)인데, 그 버튼이 최소화된 창도 되살린다.
//   · **창이 키를 잃으면 진행 중인 판을 일시정지하고**(`miniGamePauseRequestToken`), **닫으면 끝낸다**
//     (`miniGameInterruptToken`). 유휴 0% 불변이 팝오버 시절엔 `setMenuPresented(false)` 로 지켜졌는데,
//     창은 팝오버와 무관하게 살아 있으므로 정지 신호가 여기로 옮겨 왔다.
//     0.3.61(build 114)까지는 **키 상실도 판을 끝냈다.** 실사용 제보가 그 대가다 — "테트리스 일시정지하고
//     다른 창을 클릭하면 아예 끝나버려요". 끝낼 이유는 애초에 없었다: 정지 중에는 60Hz 루프가 **이미 완전히
//     멈춰 있다**(`TimelineView(.animation(paused: !game.isPlaying || host.isPaused))` — MiniGameTetris ·
//     MiniGameFlappy). 유휴 0% 는 멈추는 것만으로 지켜진다.
//     돌아온 사람은 [이어하기] 로 3-2-1 뒤 이어서 한다(**자동 재개는 안 한다** — 창이 키를 되찾은 순간에
//     사람이 화면을 보고 있다는 보장이 없다). 안 돌아오면 5분 정지 상한이 그 점수로 확정한다
//     (`CheckMiniGameWindowView.PauseState.pauseLimitSeconds`) — 순위 공정성은 그 상한이 지킨다.
//     그 상한은 **접었을 때 기록이 남는 게임**에만 건다(v0.3.62 — `PauseState.quittingKeepsTheScore`).
//     테트리스·플래피는 `interrupt()` 가 그 점수로 결과를 확정하지만 타이밍 바는 `invalidate()` 뿐이라
//     접어도 남는 것이 없다 — 거기에 상한을 걸면 "점수를 건진다"가 "판을 없앤다"로 뒤집힌다.
//     타이밍 바의 정지는 상한 없이 얼어 있어도 해롭지 않다(루프가 멈춰 유휴 0% 이고, 라운드 토큰이
//     30분에 만료되면 어차피 기록되지 않는다).
//     닫힘은 진입 버튼 하이라이트(`isMiniGamePanelVisible`)도 함께 내린다.

// MARK: - 미니게임 창 컨트롤러

/// 미니게임 창의 수명·표시·복구를 쥐는 단 하나의 지점.
///
/// **공개 진입점은 `CheckMiniGameWindowController.shared.show()` 하나다**(스토어의 `openMiniGameWindow()`가 그 문으로 간다).
/// 스토어를 물리는 일은 앱 시작 때 `configure(store:content:)` 가 한 번 한다.
@MainActor
final class CheckMiniGameWindowController: NSObject, NSWindowDelegate {
    /// 앱이 쓰는 단 하나의 인스턴스. `init` 을 막지 않은 이유는 **헤드리스 검증**이다 —
    /// 전역만 두면 창 하나 재는 데도 앱 전역 상태를 오염시켜야 한다(설정 창과 같은 근거).
    static let shared = CheckMiniGameWindowController()

    /// 창 제목. CGWindowList 로 밖에서 창을 셀 때의 표식이다.
    /// (2026-09-09 이후 스페이스/ESC 모니터는 이 문자열을 보지 않는다 — 창을 막 연 순간 키 창 판정이
    ///  아직 안 넘어와 스페이스가 죽었다. 게이트는 `isWindowOnScreen` 하나뿐이다.)
    static let windowTitle = "미니게임"

    /// 창 위치를 기억하는 키(UserDefaults `NSWindow Frame …`). 사용자가 자기 자리(예: 두 번째 모니터)로
    /// 옮겨 두면 다음에도 거기서 열려야 한다 — 이 창의 존재 이유가 바로 "원하는 자리에서 하기" 다.
    static let frameAutosaveName = "check.miniGameWindow"

    /// 콘텐츠 크기 — **고정**이다(리사이즈 불가). 사용자 결정 2026-09-08: "창 크기는 수정 불가능하게 해라.
    /// 확대해서 하면 더 쉬워지잖아." 순위표가 걸린 게임이라 캔버스가 사람마다 다르면 겨루는 것이 실력이 아니라
    /// 창 크기가 된다(플래피는 화면이 넓을수록 반응할 여유가 늘고, 타이밍 바는 목표 구간이 픽셀로 넓어진다).
    /// 숫자는 `MiniGameWindowLayout.contentSize` 하나에서 온다 — 두 곳에 적으면 언젠가 갈린다.
    ///
    /// v0.2.48 에 620×420 → 700×470 으로 커졌다(사용자 지적 2026-09-10: "미니게임 창 자체도 좀 꾸며줘").
    /// 넓힌 것은 **크롬**(여백·헤더·하단 스트립·순위 열)뿐이고 **캔버스는 344×356 그대로**다 —
    /// 그래서 이 크기 변경은 위 '같은 조건에서 겨룬다'는 약속을 깨지 않는다. 아래 `show()` 의 되돌림 방어선이
    /// 옛 620×420 자동저장 프레임을 새 고정값으로 끌어올린다(그 경로가 없으면 업데이트한 사람만 옛 크기로 논다).
    ///
    /// v0.3.69 에 700×470 → **888×470** 이 됐다(왼쪽 게임 고르기 사이드바 188 — `MiniGameWindowLayout.sidebarWidth`).
    /// 이번에도 넓힌 것은 크롬뿐이고 캔버스 344×356 · 순위 열 314 는 그대로다. 옛 700 폭 자리를 되살린 창은 오른쪽으로 188 늘어나므로,
    /// 화면 오른쪽 끝에 붙여 두었던 사람은 그만큼이 화면 밖으로 나간다 — `originKeepingOnScreen` 이 안으로 민다.
    static let fixedContentSize = NSSize(
        width: MiniGameWindowLayout.contentSize.width,
        height: MiniGameWindowLayout.contentSize.height
    )

    /// 창을 물릴 재료. **스토어와 콘텐츠를 함께 묶는다** — 따로 두면 스토어만 물리고 콘텐츠는
    /// 플레이스홀더인 채로 배포되는 조합이 만들어진다.
    struct Wiring {
        let store: WorkTimerStore
        /// 창에 담을 뷰. 주입 지점을 남긴 이유는 **창을 뷰 없이 재기 위해서**다(창 계층 검증이 게임 화면의
        /// 내용 변화에 끌려다니면 안 된다).
        let content: @MainActor (WorkTimerStore) -> AnyView
    }

    private var wiring: Wiring?
    /// 지연 생성된 창. **닫아도 파괴하지 않는다** — 사용자가 옮겨 둔 자리와 창 크기가 매번 초기화되는 게 더 나쁘다.
    private var windowStorage: NSWindow?

    /// 표시 의도(헤드리스 검증 지점). 실제 표시 여부는 창 서버가 아는 사실이고 `isVisible` 은
    /// 이 저장소에서 이미 한 번 거짓말했다 — 그래서 '의도'와 '사실'을 다른 이름으로 분리해 둔다.
    private(set) var isOpen = false

    /// 창을 이미 만들었는가(헤드리스 검증 지점). `window` 를 읽으면 그 순간 만들어지므로 이 문으로만 묻는다.
    var hasWindow: Bool { windowStorage != nil }

    /// 지금 쥐고 있는 창(**읽기 전용** — 진단·헤드리스 검증 지점). 만들지 않는다.
    /// 창을 식별자로 `NSApp.windows` 에서 찾으면 다른 인스턴스(테스트가 여럿 띄운 경우)의 창을 집을 수 있다.
    var currentWindow: NSWindow? { windowStorage }

    /// 창이 지금 화면에 떠 있는가(스페이스 모니터의 유일한 게이트).
    ///
    /// `isVisible` 은 이 저장소에서 한 번 거짓말한 적이 있어(v0.2.27) '의도(`isOpen`)'와 함께 본다 —
    /// **둘 다 참일 때만** 스페이스를 게임이 가져간다. 창을 닫았는데 모니터가 남아 있어도 여기서 막힌다.
    var isWindowOnScreen: Bool { isOpen && (windowStorage?.isVisible ?? false) }

    /// 지금 창이 실제로 자리를 저장하고 있는가(헤드리스 검증 지점).
    private(set) var frameAutosaveActive = false

    /// 이 인스턴스의 고착 확인 지연(초). 프로덕션은 언제나 `Self.stuckWindowCheckSeconds`. **테스트만** 짧게 주입한다.
    let stuckWindowCheckSeconds: Double

    /// 창이 선 화면의 주사율을 들고 있는 곳(v0.2.50). 프로덕션은 언제나 전역 하나 —
    /// **테스트만** 자기 것을 주입한다(전역을 오염시키지 않고 "갱신이 일어났는가"를 값으로 재기 위해서다).
    let frameRateMonitor: MiniGameFrameRateMonitor

    init(stuckWindowCheckSeconds: Double = CheckMiniGameWindowController.stuckWindowCheckSeconds,
         frameRateMonitor: MiniGameFrameRateMonitor = .shared) {
        self.stuckWindowCheckSeconds = stuckWindowCheckSeconds
        self.frameRateMonitor = frameRateMonitor
        super.init()
        // 화면 **구성**이 바뀌는 갈래(창은 그 자리에 있는데 주사율만 바뀐다: 디스플레이 설정에서 75 → 60,
        // 모니터를 뽑았다 꽂기, 가변 주사율 전환). 창이 화면 사이를 옮기는 갈래는 아래 windowDidChangeScreen 이다 —
        // 둘 중 하나만 달면 나머지 절반에서 게임이 옛 간격으로 계속 돈다.
        // (selector 등록은 macOS 10.11+ 에서 zeroing-weak 이라 따로 뗄 필요가 없다.)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersDidChange(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    /// 화면 구성이 바뀌었다 — 지금 창이 선 화면에서 주사율을 다시 읽는다. 창이 없으면 읽을 것도 없다
    /// (다음 `show()` 가 읽는다).
    @objc private func screenParametersDidChange(_ notification: Notification) {
        guard windowStorage != nil else { return }
        frameRateMonitor.screensChanged(for: windowStorage)
    }

    // MARK: - 배선

    /// 앱 시작 시 1회. 스토어와 담을 뷰를 물린다(두 번 불러도 안전 — 마지막 배선이 이긴다).
    func configure(
        store: WorkTimerStore,
        content: @escaping @MainActor (WorkTimerStore) -> AnyView = { store in
            // 뷰는 주어진 크기를 채운다(레이아웃은 전부 `MiniGameWindowLayout` 의 상수다 — 창이 안 바뀐다).
            // 배경을 창 쪽에서 채우지 않으면 화면 배율이 바뀌는 순간 시스템 회색 판이 드러난다.
            AnyView(
                CheckMiniGameWindowView(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(CheckTheme.background)
            )
        }
    ) {
        wiring = Wiring(store: store, content: content)
    }

    // MARK: - 창

    /// 창(첫 `show()` 에 생성). 게임을 한 번도 안 여는 실행이 대부분이라 앱 시작 시 만들지 않는다.
    /// **배선 전이면 nil 이다** — 스토어 없이 만든 창은 담을 게 없다.
    private var window: NSWindow? {
        if let windowStorage { return windowStorage }
        guard let wiring else { return nil }
        let created = Self.makeWindow()
        let hosting = NSHostingView(rootView: wiring.content(wiring.store))
        hosting.autoresizingMask = [.width, .height]
        created.contentView = hosting
        created.delegate = self
        // 저장된 자리가 있으면 거기서, 없으면 화면 중앙에서. `setFrameAutosaveName` 은 저장만 하고
        // 복원은 `setFrameUsingName` 이 한다(설정 창과 같은 함정).
        if !created.setFrameUsingName(Self.frameAutosaveName) {
            created.center()
        }
        // 자동저장은 **위치만** 의미가 있다. 옛 버전(리사이즈 가능하던 판)이 저장해 둔 크기나 다른 화면 배율에서
        // 온 값이 복원되면 고정 크기로 되돌린다 — 안 그러면 그 맥만 더 큰(=더 쉬운) 캔버스로 논다.
        if created.frame.size != created.frameRect(forContentRect: NSRect(origin: .zero, size: Self.fixedContentSize)).size {
            created.setContentSize(Self.fixedContentSize)
        }
        // 되살린 자리가 지금 크기로는 화면 밖으로 삐져나갈 수 있다(v0.3.69 — 창이 188pt 넓어졌다 · 모니터를 뗐다).
        // 만드는 순간에는 `created.screen` 이 아직 nil 이라 화면 목록 전체에서 가장 많이 겹치는 화면을 고른다.
        created.setFrameOrigin(Self.originKeepingOnScreen(created.frame, visibleFrames: NSScreen.screens.map(\.visibleFrame)))
        // 반환값을 버리지 않는다 — 같은 이름이 이미 등록돼 있으면 false 를 돌려주고 자리 저장이 조용히 죽는다.
        frameAutosaveActive = created.setFrameAutosaveName(Self.frameAutosaveName)
        windowStorage = created
        return created
    }

    /// 미니게임 창을 만든다.
    static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: fixedContentSize),
            // `.resizable` 은 **없다**(크기 고정 — 위 fixedContentSize 주석). `.miniaturizable` 은 넣는다
            // (치워 뒀다 팝오버 레일의 미니게임 버튼으로 되찾는다 — 그 버튼이 최소화된 창도 되살린다).
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = windowTitle
        window.identifier = NSUserInterfaceItemIdentifier(frameAutosaveName)
        // 최소 = 최대 = 고정. styleMask 에서 `.resizable` 을 뺐어도 프로그램적 리사이즈·화면 배율 변화가
        // 남아 있어 두 값을 같이 못 박는다.
        window.contentMinSize = fixedContentSize
        window.contentMaxSize = fixedContentSize
        // 초록 버튼(확대)도 막는다 — 눌러도 아무 일이 없으면 사용자는 앱이 멈춘 줄 안다.
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        // 우리가 창을 붙들고 재사용하므로 닫힘에 딸린 해제가 끼면 다음 `show()` 가 해제된 창을 만진다.
        window.isReleasedWhenClosed = false
        // 다른 앱을 클릭해도 창은 남는다(게임을 켜 둔 채 잠깐 다른 일을 볼 수 있어야 한다 — 판은 멈춘다).
        window.hidesOnDeactivate = false
        // ★ 앱 전체가 다크다(`CheckTheme`). 시스템 외관을 따르면 밝은 테마에서 흰 배경에 흰 글자가 난다.
        window.appearance = NSAppearance(named: .darkAqua)
        // 지금 보고 있는 화면으로 온다. `.canJoinAllSpaces` 는 떠 있는 보조 패널의 계약이지 이 창의 것이 아니다.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        // 테스트 실행일 때만 알파 0(프로덕션은 1). 판정은 `CheckPanelVisibility` 한 곳뿐이다.
        window.alphaValue = CheckPanelVisibility.panelAlpha
        return window
    }

    // MARK: - 열기 / 닫기

    /// 미니게임 창을 연다(멱등 — 여러 번 불러도 창은 하나다. 최소화돼 있으면 되살린다).
    ///
    /// `NSApp.activate()` 가 필요한 이유는 설정 창과 같다(LSUIElement 라 활성 앱이 되는 일이 거의 없다).
    /// **테스트에서는 활성화하지 않는다** — 알파 0 은 창을 감출 뿐 포커스는 못 막는다.
    func show() {
        guard let window else { return }
        if !CheckPanelVisibility.isRunningTests {
            NSApp.activate()
        }
        // 최소화해 둔 창은 makeKeyAndOrderFront 만으로 돌아오지 않는다(Dock 타일이 없는 앱이라 되찾을 길이 이것뿐이다).
        if window.isMiniaturized { window.deminiaturize(nil) }
        // 크기 고정의 마지막 방어선. contentMaxSize 는 **사용자** 리사이즈만 막는다 — 프로그램적 setFrame,
        // 옛 자동저장 프레임 복원, 화면 배율 변화는 통과하므로 열 때마다 되돌린다(그 맥만 더 쉬운 캔버스가 되지 않게).
        let fixedFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: Self.fixedContentSize)).size
        if window.frame.size != fixedFrame {
            window.setContentSize(Self.fixedContentSize)
            // 되돌린 크기가 화면 밖으로 삐져나가면 안으로 민다(`setContentSize` 는 왼쪽 아래 원점을 지키고 오른쪽·위로 자란다).
            window.setFrameOrigin(Self.originKeepingOnScreen(window.frame, visibleFrames: NSScreen.screens.map(\.visibleFrame)))
        }
        window.makeKeyAndOrderFront(nil)
        isOpen = true
        // 이제서야 창이 화면에 섰다 — 프레임 상한의 재료를 여기서 읽는다(v0.2.50). 창을 만드는 시점에는
        // `window.screen` 이 아직 nil 이라 주 화면으로 읽히고, 사용자가 두 번째 모니터에 놓아 둔 창이면
        // 그 값이 틀린다. 근거·표는 `MiniGameFrameRate`.
        frameRateMonitor.update(for: window)
        armStuckWindowWatchdog()
    }

    /// 창 `frame` 이 화면 밖으로 삐져나가면 안으로 민 원점(순수 — 헤드리스 검증 지점, v0.3.69).
    ///
    /// 기준 화면은 창과 **가장 많이 겹치는** 화면의 `visibleFrame`(메뉴바·Dock 을 뺀 자리)이고, 어느 화면과도 안 겹치면
    /// (모니터를 뗐다) 첫 화면이다. 창이 화면보다 크면 **왼쪽과 위**를 맞춘다 — 제목 막대가 화면 안에 남아야 사람이 옮길 수 있다.
    /// 이미 안에 있으면 원점을 그대로 돌려준다(사용자가 둔 자리를 건드리지 않는다).
    nonisolated static func originKeepingOnScreen(_ frame: NSRect, visibleFrames: [NSRect]) -> NSPoint {
        guard let first = visibleFrames.first else { return frame.origin }
        func overlap(_ screen: NSRect) -> CGFloat {
            let shared = screen.intersection(frame)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        let best = visibleFrames.max { overlap($0) < overlap($1) } ?? first
        let screen = overlap(best) > 0 ? best : first
        var origin = frame.origin
        // 가로: 오른쪽 끝을 먼저 맞추고 왼쪽 끝으로 덮는다 → 화면보다 넓으면 왼쪽이 맞는다.
        origin.x = max(min(origin.x, screen.maxX - frame.width), screen.minX)
        // 세로(원점이 아래): 바닥을 먼저 맞추고 위 끝으로 덮는다 → 화면보다 높으면 위(제목 막대)가 맞는다.
        origin.y = min(max(origin.y, screen.minY), screen.maxY - frame.height)
        return origin
    }

    /// 미니게임 창을 내린다(멱등). 창과 그 안의 상태는 남는다 — 다시 열면 같은 자리에 같은 크기로 선다.
    func close() {
        stuckWindowWatchdog?.cancel()
        stuckWindowWatchdog = nil
        windowStorage?.orderOut(nil)
        isOpen = false
    }

    /// 사용자가 타이틀바의 빨간 점을 눌렀을 때. 우리가 부른 `close()` 가 아니므로 여기서 의도를 맞추고,
    /// **진행 중인 판을 끝내며**(유휴 0%) 레일 진입 버튼의 하이라이트도 내린다.
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        stuckWindowWatchdog?.cancel()
        stuckWindowWatchdog = nil
        isOpen = false
        endRound(closing: true)
    }

    /// 다른 창으로 포커스가 갔다. 창은 그대로 떠 있고 **판도 살아 있다 — 일시정지만 한다**(0.3.62).
    ///
    /// 0.3.61(build 114)까지 이 자리는 `endRound(closing: false)` 였다. 근거는 "보이지도 않는 창에서 60Hz
    /// 루프가 계속 돌면 안 된다(유휴 0% 불변)" 였는데, **정지 중에는 그 루프가 이미 완전히 멈춰 있다**
    /// (`TimelineView(.animation(paused:))` — 머리 주석). 즉 끝낼 이유가 애초에 없었고, 실사용자는 그 대가를
    /// "테트리스 일시정지하고 다른 창을 클릭하면 아예 끝나버려요"로 돌려보냈다.
    ///
    /// 멈출지 말지는 **화면이** 정한다(`PauseState.resigningKey`) — 판이 안 도는 중이거나 이미 정지 중이면
    /// 아무 일도 없다. 여기서 그것을 못 가리는 이유는 진행 여부·정지 상태가 전부 허브 뷰의 @State 안이라는
    /// 것이다. 안 돌아오면 5분 정지 상한이 그 점수로 확정한다(**접었을 때 기록이 남는 게임만** —
    /// `PauseState.quittingKeepsTheScore`. 타이밍 바는 접어도 남는 것이 없어 빼 두었다) — 순위 공정성은 거기서 지켜진다.
    /// **창을 닫는 것은 지금도 판을 끝낸다**(`windowWillClose`). 닫음은 "그만두겠다"는 분명한 의사표시다.
    func windowDidResignKey(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        // 스토어가 없으면(배선 전) 아무 일도 없다 — `endRound` 의 가드와 같은 규약이다.
        wiring?.store.requestMiniGamePause()
    }

    /// **창이 다른 화면으로 옮겨졌다**(v0.2.50). 주사율이 통째로 달라지는 순간이다 — 75Hz 노트북 화면에서
    /// 60Hz 외장 모니터로 끌어다 놓으면 프레임 상한도 같이 가야 한다(안 가면 그 화면에서 저더가 생긴다).
    /// 값은 `MiniGameFrameRateMonitor` 한 곳에만 있고, 게임 뷰는 그것을 읽어 스케줄을 다시 잡는다.
    func windowDidChangeScreen(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        frameRateMonitor.update(for: windowStorage)
    }

    /// 크기 고정의 마지막 문. `.resizable` 이 없어도 AppKit 은 프로그램적 리사이즈(화면 배율 변경 등)를
    /// 이 델리게이트에 물어 오므로, 여기서 언제나 고정값을 돌려준다.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === windowStorage else { return frameSize }
        return sender.frameRect(forContentRect: NSRect(origin: .zero, size: Self.fixedContentSize)).size
    }

    /// 초록 버튼(확대) 거부. 버튼은 이미 비활성이지만 ⌥클릭·접근성 경로가 남아 있다.
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }

    /// 창이 앞으로 왔다. 의도를 맞춘다(다른 경로로 창이 올라온 경우에도 `isOpen` 이 사실과 갈리지 않게).
    func windowDidBecomeKey(_ notification: Notification) {
        guard (notification.object as AnyObject?) === windowStorage else { return }
        isOpen = true
    }

    /// 진행 중인 판을 끝낸다(+ 닫힘이면 진입 버튼 하이라이트도 내린다). 스토어가 없으면(배선 전) 아무 일도 없다.
    ///
    /// 부르는 자리는 이제 **창 닫힘 하나**다(0.3.62 전에는 키 상실도 여기로 왔다). `closing` 을 남겨 두는 것은
    /// 스토어의 `closeMiniGamePanel()` 경로와 신호 모양을 같게 유지하려는 것이다.
    private func endRound(closing: Bool) {
        guard let store = wiring?.store else { return }
        // 돌던(또는 멈춰 둔) 판의 점수를 **지금** 올린다(v0.3.67) — 닫힌 창 안의 잎 뷰가 토큰을 언제 볼지에 기대지 않는다.
        store.settleMiniGameLiveRound()
        store.miniGameInterruptToken += 1
        if closing, store.isMiniGamePanelVisible { store.isMiniGamePanelVisible = false }
    }

    // MARK: - 창이 화면에 못 올라갔을 때의 복구

    /// 주문 뒤 창이 실제로 떴는지 확인하기까지 두는 여유(초). 근거는 `CheckSettingsWindowController` 와 같다.
    static let stuckWindowCheckSeconds: Double = 0.5
    /// 한 실행에서 허용하는 재생성 횟수(상한이 없으면 창 서버가 계속 거부하는 극단에서 무한 루프다).
    static let maxStuckWindowRebuilds = 3

    private var stuckWindowWatchdog: Task<Void, Never>?
    /// 이 실행에서 실제로 다시 만든 횟수(헤드리스 검증 지점).
    private(set) var stuckWindowRebuilds = 0

    /// `makeKeyAndOrderFront` 도 조용히 실패할 수 있다(v0.2.27 실측). 그때 통한 복구는 창을 버리고 새로 만드는 것뿐이었다.
    private func armStuckWindowWatchdog() {
        stuckWindowWatchdog?.cancel()
        let delay = stuckWindowCheckSeconds
        stuckWindowWatchdog = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled, self.isOpen,
                  let stuck = self.windowStorage, Self.isOnScreen(stuck) == false
            else { return }
            self.rebuildStuckWindow()
        }
    }

    /// 못 뜨는 창을 버리고 새로 만들어 다시 연다. 잃는 것은 창 안의 SwiftUI `@State`(진행 중이던 판)뿐이고,
    /// 자리·크기는 `frameAutosaveName` 이 되살린다.
    func rebuildStuckWindow() {
        guard stuckWindowRebuilds < Self.maxStuckWindowRebuilds, let old = windowStorage else { return }
        stuckWindowRebuilds += 1
        // 델리게이트를 먼저 뗀다 — 아래 close() 의 windowWillClose 가 우리에게 오면 새 창을 세우는 도중에
        // isOpen 이 뒤집히고 진행 중인 판까지 끝난다.
        old.delegate = nil
        old.contentView = nil
        // ★ 자동저장 이름을 반드시 놓아준다(안 풀면 재생성된 창이 자리를 영영 저장하지 못한다).
        old.setFrameAutosaveName("")
        frameAutosaveActive = false
        // `orderOut` 이 아니라 `close()` — AppKit 은 close 할 때까지 창 목록에서 붙들고 있다(설정 창 실측).
        old.close()
        windowStorage = nil
        show()
    }

    /// 이 창이 지금 **실제로** 화면에 올라가 있는가를 창 서버에 직접 묻는다.
    /// 판정이 두 벌이 되지 않게 `CheckTodoBoardController.isOnScreen` 을 그대로 부른다(설정 창과 같은 근거).
    static func isOnScreen(_ window: NSWindow) -> Bool? {
        CheckTodoBoardController.isOnScreen(window)
    }

    /// 지금 창의 상태를 한 줄로(진단·사후 분석에서 같은 문장을 본다).
    var diagnosticState: String {
        guard let windowStorage else { return "window=none isOpen=\(isOpen) rebuilds=\(stuckWindowRebuilds)" }
        let onScreen = Self.isOnScreen(windowStorage).map(String.init(describing:)) ?? "unknown"
        let f = windowStorage.frame
        return "window=\(windowStorage.windowNumber) isOpen=\(isOpen) isVisible=\(windowStorage.isVisible)"
            + " onScreen=\(onScreen) alpha=\(windowStorage.alphaValue) autosave=\(frameAutosaveActive)"
            + " frame=\(Int(f.origin.x)),\(Int(f.origin.y)),\(Int(f.width)),\(Int(f.height))"
            + " rebuilds=\(stuckWindowRebuilds)"
    }
}
