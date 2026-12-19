import AppKit
import MachO
import Observation
import os
import SceneKit
import SwiftUI
import CheckCore


/// 우리 떠 있는 패널(캐릭터·할 일 보드)의 공통 바탕 — **테스트 실행에서만** 마우스 받기를 창 서버에 내리지 않는다.
///
/// 2026-09-17 실측: 테스트는 이 패널들을 알파 0 으로 **실제 화면에** 띄운다(`CheckPanelVisibility`). 그런데 알파 0 이어도
/// `ignoresMouseEvents = false` 를 **명시한** 떠 있는 패널은 그 자리 클릭을 가로챘다(실험 앱 실클릭: 명시 false 는 가로챔,
/// 미지정 패널·일반 창은 통과). 할 일 보드(언제나 false)와 캐릭터(몸체 위에서 false)가 바로 그 모양이라, AI 세션이 테스트를
/// 돌리는 동안 사용자 화면 곳곳의 보이지 않는 사각형이 클릭을 먹었다 — "오목판 한 영역만 안 놓인다", "평소에도 특정 영역만
/// 안 눌린다"(같은 시각 화면에 테스트 프로세스의 알파 0 레벨 3 창이 25개 떠 있었다).
///
/// 그래서 테스트 실행에서는 창 서버 값을 언제나 통과(true)로 두고, 읽기는 **앱이 의도한 값**을 돌려준다 — 기존 테스트가
/// 단언하는 히트-스루·못 박기 규칙은 손대지 않고 그대로 잰다. 프로덕션은 부모 구현을 그대로 탄다.
class CheckMousePanel: NSPanel {
    /// 테스트 실행에서 앱이 마지막으로 정한 값. nil 이면 아직 안 정했다(부모 기본값을 돌려준다).
    private var intendedIgnoresMouseEvents: Bool?

    override var ignoresMouseEvents: Bool {
        get {
            guard CheckPanelVisibility.isRunningTests else { return super.ignoresMouseEvents }
            return intendedIgnoresMouseEvents ?? super.ignoresMouseEvents
        }
        set {
            guard CheckPanelVisibility.isRunningTests else {
                super.ignoresMouseEvents = newValue
                return
            }
            intendedIgnoresMouseEvents = newValue
            super.ignoresMouseEvents = true
        }
    }

    /// 창 서버에 실제로 내린 값(검증 지점) — 테스트 실행에서는 언제나 true 여야 한다.
    var windowServerIgnoresMouseEvents: Bool { super.ignoresMouseEvents }
}

/// 블록 기반 노티 옵저버 토큰과 그 센터를 함께 담는 상자(Sendable).
///
/// 왜 `NSObjectProtocol?` 을 그냥 들고 있지 않은가 — 해제 경로가 `deinit` 이기 때문이다. Swift 6 에서 deinit 은
/// **비격리**라 격리된 저장 프로퍼티를 읽지 못하고(`NSObjectProtocol` 은 Sendable 이 아니다), Sendable 상자에 넣어야
/// deinit 이 토큰을 꺼내 `removeObserver` 를 부를 수 있다(CheckTodoBoardWindow 의 모니터 토큰 상자와 같은 이유).
/// `removeObserver` 는 어느 스레드에서 불러도 된다(문서).
private final class OverlayObserverToken: @unchecked Sendable {
    let center: NotificationCenter
    let raw: NSObjectProtocol
    init(center: NotificationCenter, raw: NSObjectProtocol) {
        self.center = center
        self.raw = raw
    }
    func remove() { center.removeObserver(raw) }
}

/// 근무중일 때만 화면 우상단(메뉴바 바로 아래)에 떠 있는 3D 캐릭터 오버레이 패널과 그 표시/숨김·재배치를 관리한다.
///
/// 패널은 앱 시작 시 1회 생성해 숨김으로 시작한다. 루트 뷰(`CheckOverlayRootView`)가 store의
/// `snapshot.isWorking`을 관찰하다가 변화를 콜백으로 전달하면 여기서 `orderFrontRegardless`/
/// `orderOut`으로 전환한다. 패널은 클릭 통과(`ignoresMouseEvents=true`)라 작업을 방해하지 않으며,
/// 모든 Space·전체화면 앱 위에서도 유지되도록 `collectionBehavior`를 설정한다.
@MainActor
final class CheckOverlayController {
    /// 오버레이 패널 크기(pt).
    static let panelSize = NSSize(width: 140, height: 170)
    /// 화면 가장자리 여백(pt).
    static let edgeMargin: CGFloat = 24
    /// 클릭(때리기)과 드래그(이동)를 가르는 이동 임계(pt). 이보다 적게 움직이면 클릭으로 본다.
    static let dragThreshold: CGFloat = 4
    /// 드래그로 옮긴 위치(우상단 앵커 오프셋 [dx, dy])를 저장하는 UserDefaults 키.
    static let overlayOffsetKey = "check.overlayOffset"

    /// 근무 종료 인사(꾸벅, 0.4s) 후 패널을 숨기기까지의 상한(초). 인사가 끝난 직후 내려가고, 최대 1초를 넘지 않는다.
    static let farewellHideDeadline: TimeInterval = ReactionKind.commuteEnd.duration + 0.15

    /// 넛지 자동 근무 시작 시 등장 말풍선에 띄우는 안내 문구/지속시간(A3). "물어보기" 대신 "안내만" 한다.
    static let nudgeAutoStartText = "일하는 것 같아서 근무 시작했어요!"
    static let nudgeAutoStartBubbleSeconds: Double = 8

    /// 오늘 팀에서 1등으로 출근했을 때의 등장 말풍선(하루 1회, store 의 dayKey 장부가 보증).
    static let firstArrivalText = "오늘 1등 출근이에요!"
    static let firstArrivalBubbleSeconds: Double = 6

    /// 깜빡임 간격(초) 범위. 사람의 자연스러운 깜빡임보다 성기게 둔다 — 메뉴바 옆 작은 캐릭터라
    /// 너무 잦으면 '깜빡임'이 아니라 '떨림'으로 읽힌다.
    static let blinkIntervalRange: ClosedRange<Double> = 3.0...7.0

    // MARK: - 렌더 정지 사유(v0.2.38) — 보이지 않는 순간에만 3D 렌더를 멈춘다

    /// 3D 렌더를 멈추는 사유. **부재(자리비움)는 사유가 아니다** — 캐릭터는 근무 중 항상 살아 있어야 한다는
    /// 제품 결정. 여기 있는 것은 전부 "화면에 그려도 아무도 못 보는" 상태뿐이다.
    ///
    /// 집합으로 관리하는 이유: 뚜껑을 닫으면 화면 슬립과 잠금이 **겹쳐서** 온다. 단일 Bool 이면 먼저 풀리는 쪽
    /// (screensDidWake — 비밀번호 화면이 뜨는 순간)이 렌더를 되살려, 잠금 화면 뒤에서 다시 GPU 를 태운다.
    /// 하나라도 남아 있으면 정지, 전부 풀려야 재개다.
    enum RenderSuspendReason: Hashable, Sendable, CaseIterable {
        /// 디스플레이가 꺼졌다(NSWorkspace.screensDidSleep ↔ screensDidWake).
        case screensAsleep
        /// 잠금 화면(loginwindow 의 배포 노티 "com.apple.screenIsLocked" ↔ "…Unlocked").
        /// 해제 노티가 유실되면 `reconcileStaleRenderSuspension` 이 콘솔 세션 판정으로 걷어낸다(안전밸브).
        case screenLocked
        /// 콘솔 세션이 비활성(빠른 사용자 전환 — NSWorkspace.sessionDidResignActive ↔ sessionDidBecomeActive).
        /// 위와 같은 안전밸브의 대상이다(콘솔 세션 판정이 온콘솔 여부도 본다).
        case sessionInactive
    }

    /// 해제 노티 유실 안전밸브가 **콘솔 세션 판정으로** 걷어낼 수 있는 사유. `.screensAsleep` 은 여기 없다 — 콘솔 세션 판정은
    /// 디스플레이 상태에 대해 아무 말도 하지 않는다.
    ///
    /// `.screensAsleep` 은 **다른 근거로만** 걷는다(2026-11-22, 설계 §3.3 H2): 주입된 `displaysAwake()` 가 **true**(활성 디스플레이가
    /// 있고 하나도 안 잔다)일 때다. 깨움 노티(`screensDidWake`)가 한 번 빠지거나 순서가 뒤집히면(`onMain` 이 다른 스레드의 sleep 을
    /// 메인의 wake 뒤로 미룰 수 있다) 프로세스가 끝날 때까지 캐릭터가 굳던 구멍이다. nil(모름)·false 면 그대로 둔다.
    static let staleReleasableReasons: Set<RenderSuspendReason> = [.screenLocked, .sessionInactive]

    /// 잠금/해제 배포 노티 이름. **비공개 이름**이라 계약이 없다 — 안 오면 아무 일도 없어야 하고(기본값은 렌더 유지),
    /// 오면 정지/재개다. 테스트가 같은 이름으로 주입 센터에 게시한다.
    static let screenLockedNotification = Notification.Name("com.apple.screenIsLocked")
    static let screenUnlockedNotification = Notification.Name("com.apple.screenIsUnlocked")

    /// 새 버전 감지 시 캐릭터가 띄우는 말풍선 문구/지속시간. 버전당 1회만(도배 금지).
    static let updateBubbleText = "새 업데이트가 있어요!"
    static let updateBubbleSeconds: Double = 6

    /// 숨김 상태(비근무·오버레이 꺼짐)에서 찔림을 받으면 잠깐 나타났다 사라지는 peek 노출 시간(초).
    /// 움찔 모션(≈1.15s) + 말풍선(6s) 을 다 보여줄 만큼 두고 여유를 더한 값.
    static let pokePeekSeconds: Double = 8

    /// 수신 메시지 큐를 다시 들여다보는 tick(초).
    ///
    /// **한 건이 몇 초 떠 있는지는 여기서 정하지 않는다.** 표시 시간의 주인은 기존 말풍선 타이머
    /// (`ReactionEngine.pokedBubbleSeconds` = 6초)이고, 이 값은 "앞 말풍선이 스스로 꺼졌는가"를 다시 보는
    /// 눈금일 뿐이다. 두 곳에서 시간을 정하면 언젠가 한 건이 뜨자마자 다음 건에 밀린다(스토어가 큐 회전
    /// 권한을 표시 쪽에 넘긴 이유와 같은 사고 — WorkTimerStore.consumeCurrentMessage 주석).
    ///
    /// 1초인 근거: 6초 말풍선 뒤에 붙는 지연이 최대 1초라 사람 눈에는 '이어서 뜬다'로 읽히고, 루프는
    /// **큐가 빌 때까지만** 도므로 총 깨어남이 (건수 × 약 7회)에 그친다. 메시지가 0건인 평시에는
    /// 태스크 자체가 없다(상시 루프 신설 금지 규약).
    static let messageBubbleTickSeconds: Double = 1.0

    /// 울트라 격발 지속(초). ReactionKind.ultraPoked.duration · ReactionActions.ultraPoked 총 길이와
    /// **같은 값**이어야 모션이 끝나는 순간 창도 접힌다.
    static let ultraSeconds: Double = 5
    /// 격발 복원 워치독의 여유(초). 정상 경로(ultraTask)가 취소·예외·런루프 지연으로 죽어도 이 시각을 넘겨
    /// 화면이 덮인 채 남지 않도록, **메인 타이머와 독립된** 두 번째 태스크가 여기서 강제 원복한다.
    /// 격발은 가리되 막지는 않지만(클릭 통과를 못 박는다), 원복이 실패하면 화면 전체가 영영 캐릭터에 덮이고
    /// 패널 프레임이 전체화면인 채로 오염돼 다음 근무 시작 때까지 따라온다. 안전밸브다.
    static let ultraWatchdogGrace: Double = 1.0

    /// 캐릭터 패널. **`var` 인 이유:** 윈도우 서버가 이 창의 "모든 Space" 소속을 잃으면(2026-11-22 대표 맥 실측 —
    /// Space 12개 중 2개에만 남았다) 내렸다 올리기로는 안 낫고 창을 새로 만들어야 낫는다(`rebuildPanel`).
    /// 바깥(CheckApp)은 이 값을 **매번 다시 읽는다** — 창 객체를 붙들어 두는 곳이 생기면 그곳만 옛 창을 본다.
    private(set) var panel: NSPanel
    /// 리액션 조율기. 표시 중일 때만 이벤트를 받아 캐릭터 wrapper 에 SCNAction 을 건다.
    let engine: ReactionEngine
    /// 표시 의도 상태. 헤드리스 환경에서도 결정적으로 검증할 수 있는 지점(실제 표시 여부는 `panel.isVisible`).
    private(set) var shouldBeVisible = false
    /// 넛지 스케줄러 가동 의도. NudgeScheduler 의 loopTask 는 private 이라 밖에서 볼 수 없으므로,
    /// `syncNudgeScheduler` 의 판정 결과를 여기 남겨 "실행 직후부터 감지가 돌고 있는가"를 헤드리스로 검증한다
    /// (shouldBeVisible 과 같은 성격의 검증 지점 — 실제 루프 존재가 아니라 이 클래스의 결정을 고정한다).
    private(set) var nudgeSchedulerRunning = false

    private let notificationCenter: NotificationCenter
    private var screenObserver: OverlayObserverToken?
    /// 렌더 정지 사유 옵저버(슬립/깨움·잠금/해제·세션 비활성/활성). deinit 이 전부 해제한다.
    private var renderSuspendObservers: [OverlayObserverToken] = []
    /// 현재 살아 있는 렌더 정지 사유(헤드리스 검증 지점). 비어 있지 않으면 `engine.renderSuspended == true` 다.
    private(set) var renderSuspendReasons: Set<RenderSuspendReason> = []
    /// 콘솔 세션 판정(화면 잠금 아님 + 온콘솔). 넛지와 **같은 주입**(`nudgeSessionUsable`)을 공유한다 — 진실의 출처가
    /// 하나여야 "넛지는 잠금이 풀렸다는데 캐릭터는 아직 잠겼다"는 상태가 생기지 않는다. 안전밸브만 쓴다.
    private let consoleSessionUsable: () -> Bool
    /// 깜빡임 스케줄러의 수면. 프로덕션은 실제 `Task.sleep` 이고 **테스트만** 갈아 끼운다(`ultraSleep`·`messageBubbleSleep`
    /// 과 같은 주입 규약 — 시간을 기다리는 대신 깨울 사람을 고른다). 안전밸브가 이 루프에 얹혀 있어, 이 주입이 없으면
    /// "해제 노티 없이도 다음 tick 에 재개된다"를 3~7초 실시간으로만 검증할 수 있다.
    var blinkSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0), tolerance: .seconds(1))
    }

    // MARK: Space 소속 감시(2026-11-22) — 주입 자리. init 서명을 건드리지 않는다(init 을 부르는 시험 30여 곳이 그대로 컴파일된다).

    /// 패널이 지금 그 화면의 Space 에 있는가. 프로덕션은 SkyLight 읽기 + 공개 신호 교차 확인(`OverlaySpaceProbe.presence`).
    /// nil = 모름 → 아무것도 하지 않는다.
    ///
    /// **테스트 실행에서는 기본값이 언제나 nil 이다.** 기존 시험 30여 개가 이 컨트롤러를 진짜 창으로 띄우는데, 기본값이
    /// 실제 윈도우 서버를 물으면 그 시험들의 결과가 "그 순간 이 맥의 Space 구성"(전체 화면 Space 위에서 돌았는가 등)에 따라
    /// 갈린다 — 창이 조용히 갈아 끼워져 `controller.panel` 을 붙든 단언이 간헐적으로 빨개진다. 고장을 일부러 주입하는 시험만
    /// 이 값을 갈아 끼운다(`CheckMousePanel` 과 같은 단 하나의 전환 지점 `CheckPanelVisibility.isRunningTests`).
    var spacePresence: @MainActor (NSWindow) -> OverlaySpacePresence? = { window in
        CheckPanelVisibility.isRunningTests ? nil : OverlaySpaceProbe.presence(of: window)
    }
    /// 소속 확인 사이의 수면(`spaceCheckDelaySeconds`). 프로덕션은 실제 `Task.sleep` — **취소되면 즉시 돌아오므로**
    /// 깨어난 쪽이 `Task.isCancelled` 와 세대를 반드시 본다(이 파일의 다른 태스크와 같은 함정).
    var spaceCheckSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 재생성 상한(1시간 슬라이딩 창)의 시계.
    var panelRebuildClock: () -> Date = { Date() }
    /// 디스플레이가 깨어 있는가(설계 §3.3 H2). true 일 때만 `.screensAsleep` 을 깨움 노티 없이 걷는다. nil = 모름(그대로 둔다).
    /// 테스트 실행에서는 기본값이 nil 이다 — 위 `spacePresence` 와 같은 이유(그 순간 이 맥의 화면 상태가 기존 시험에 새지 않게).
    var displaysAwake: () -> Bool? = {
        CheckPanelVisibility.isRunningTests ? nil : OverlayDisplayProbe.allActiveDisplaysAwake()
    }
    /// 수리 사다리 1단(뷰 이동 없음). 시험이 횟수를 세려고 감쌀 수 있다.
    var panelSpaceRepair: @MainActor (NSWindow) -> Void = { OverlayPanelRepair.reapplyCollectionBehavior($0) }
    /// 렌더러 박동 창(`renderHeartbeatSeconds`)의 수면. 프로덕션은 실제 `Task.sleep`. 이 태스크는 취소하지 않는다(로그 한 줄뿐).
    var renderHeartbeatSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }

    private let store: WorkTimerStore
    /// 드래그로 옮긴 위치를 영속하는 저장소(테스트 격리를 위해 주입 가능).
    private let defaults: UserDefaults
    /// 업데이트 감지 스토어(주입, 옵셔널). 패널 표시 중 새 버전이 감지돼 있으면 버전당 1회 말풍선을 띄운다.
    /// 네트워크 체크는 여기서 새로 치지 않는다 — 하루 1회 킥은 팝오버(CheckMenuView `.task`)가 담당하고,
    /// 컨트롤러는 이미 채워진 공유 상태를 읽어 표시만 한다(유휴 0% 불변 · 상시 루프 신설 금지).
    private let updateCheck: UpdateCheckStore?

    // MARK: - 근무 시작 제안(넛지) — 안내만 하고 즉시 자동 시작(A3)
    /// 넛지 감지 스케줄러(비근무·로그인 상태일 때만 가동). onNudge → nudgeAutoStart.
    /// getter 가 internal 인 이유: [F5] 쿨다운 리셋 배선은 이 스케줄러의 cooldownUntil 로만 관측된다 —
    /// 헤드리스 검증 지점(shouldBeVisible 과 같은 성격, 대입은 여전히 이 클래스만 한다).
    private(set) var nudgeScheduler: NudgeScheduler!
    /// 캐릭터 몸체 위 클릭만 우리 창이 소비하도록 hitTest 하고, 로컬 마우스 이벤트(down/dragged/up/moved)를
    /// 컨트롤러로 넘기는 호스팅 뷰(패널 contentView).
    /// (자기 참조 클로저를 담은 루트 뷰를 얹은 뒤 대입하므로 init 순서상 IUO var 로 둔다.)
    private var contentHostingView: CharacterHitTestingView<CheckOverlayRootView>!

    // A1: 커서가 캐릭터 몸체 위인지 추적하는 전역 mouseMoved 모니터(패널 표시 중에만 설치). 몸체 위면 클릭 통과를
    // 잠시 해제(ignoresMouseEvents=false)해 우리 창이 클릭을 소비·리액션/드래그로 쓰고, 몸체 밖(여백 포함)은 통과.
    private var mouseMoveMonitor: Any?
    // ★ 같은 목적의 **로컬** 모니터. 전역 모니터는 "남의 앱으로 배달되는 이벤트"만 본다 — 우리 앱이 활성이면
    //   커서 이동은 우리 앱으로 배달되므로 전역 모니터가 **한 건도 못 받는다**(실측: 같은 머신에서 mouseMoved
    //   12건을 합성했을 때 비활성 구간 global=13/local=0, 활성 구간 **global=0/local=13**).
    //   전역 모니터가 이 기계의 유일한 입구였기 때문에, 활성 구간에서는 updateHitThrough 가 영영 안 불려
    //   `ignoresMouseEvents` 가 true 로 굳고 **캐릭터를 클릭도 드래그도 못 하게 된다**.
    private var localMouseMoveMonitor: Any?
    // 드래그 임시 상태(다운~업 사이에만 유효).
    private var dragAnchor: NSPoint = .zero        // 좌클릭 다운 시점의 마우스 좌표.
    private var originAtDragStart: NSPoint = .zero // 다운 시점의 패널 origin.
    private var isDragCandidate = false            // 패널 안에서 다운되어 드래그 후보가 됨.
    private var didDrag = false                    // 임계를 넘겨 실제 이동으로 확정됨.
    private var facingHysteresis = DragFacingHysteresis() // 드래그 수평 방향 판정(미세 떨림 무시).
    // 근무 종료 인사 후 숨김을 보장하는 워치독.
    private var farewellTask: Task<Void, Never>?
    // 밤샘 졸기 스케줄러(패널 표시 중에만 90±30초 간격으로 시간창을 확인).
    private var drowsyTask: Task<Void, Never>?
    private var blinkTask: Task<Void, Never>?
    // 숨김 상태에서 찔림을 peek 로 보여주는 동안만 유효한 자동 퇴장 태스크. updateWorking 양쪽에서 취소한다.
    private var pokePeekTask: Task<Void, Never>?
    /// 근무 밖 peek 동안 메시지 말풍선 자리만 클릭을 받게 하는 mouseMoved 모니터(맥 셋째 판 §3 h6 acct-3 — 8초).
    private var peekBubbleMonitors: [Any] = []
    // 수신 메시지 큐를 한 건씩 흘리는 펌프. **큐가 비면 스스로 멈춘다**(nil 로 돌아온다) — 평시에는 없다.
    private var messageDrainTask: Task<Void, Never>?
    // 그룹 대화방 새 글 말풍선 펌프(MS-06). 메시지 펌프와 같은 규약 — 큐(`store.groupChat.bubbles`)가 비면 스스로 멈춘다.
    private var groupChatDrainTask: Task<Void, Never>?
    /// 받은 오목 대결 신청 말풍선 큐(v0.3.27). 메시지 큐와 **같은 규약**이다 — 못 띄우면 소비하지 않는다.
    private(set) var gomokuInviteQueue: [GomokuInvite] = []
    private var gomokuDrainTask: Task<Void, Never>?
    /// 지금 캐릭터 머리 위에 떠 있는 신청 말풍선(문구 · 대국 id). 클릭 자리 판정이 **둘을 함께** 본다 —
    /// 말풍선이 다른 문구로 바뀐 뒤에도 옛 대국 id 로 창을 여는 일이 없게.
    private(set) var shownGomokuInvite: (text: String, matchID: String)?
    /// 신청 말풍선을 눌렀을 때 열 곳(인자 = 대국 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenGomoku: ((String) -> Void)?
    /// 창이 안 보이는 사람에게 "내 차례"를 알리는 말풍선(v0.3.27). **한 건만** 기다린다 — 차례 알림은 가장 최근 것만
    /// 뜻이 있다(두 수 전의 "내 차례예요"는 거짓이다). 양보 규칙은 신청 말풍선과 같다.
    private(set) var pendingGomokuAttention: GomokuAttention?
    private var gomokuAttentionTask: Task<Void, Never>?
    /// 지금 떠 있는 차례 말풍선(문구 · 대국 id). 누르면 그 대국의 창을 연다(신청 말풍선과 같은 클릭 자리).
    private(set) var shownGomokuAttention: (text: String, matchID: String)?
    /// 1:1 체스(v0.3.44)의 같은 네 칸. **오목과 형제**이고 규약이 글자 그대로 같다 — 다른 것은 문구와 여는 창뿐이다.
    /// 체스는 오목의 자동 착수 장치를 전부 버렸으므로(DECISIONS B4 — 시간 소진 = 패배) 이 말풍선이 없으면
    /// 창을 닫은 사람은 판돈이 걸린 판을 조용히 시간패한다.
    private(set) var chessInviteQueue: [ChessInvite] = []
    private var chessDrainTask: Task<Void, Never>?
    private(set) var shownChessInvite: (text: String, matchID: String)?
    /// 체스 말풍선을 눌렀을 때 열 곳(인자 = 대국 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenChess: ((String) -> Void)?
    private(set) var pendingChessAttention: ChessAttention?
    private var chessAttentionTask: Task<Void, Never>?
    private(set) var shownChessAttention: (text: String, matchID: String)?
    /// 1:1 테트리스(v0.3.60)의 같은 네 칸. 체스와 형제이고 규약이 글자 그대로 같다 — 다른 것은 문구와 여는 창, 그리고
    /// 차례가 없어 알림이 "대결이 시작됐어요" 하나뿐이라는 것이다(창을 못 띄운 사람은 준비하지 못해 판이 무산된다).
    private(set) var tetrisInviteQueue: [TetrisDuelInvite] = []
    private var tetrisDrainTask: Task<Void, Never>?
    private(set) var shownTetrisInvite: (text: String, matchID: String)?
    /// 테트리스 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenTetrisDuel: ((String) -> Void)?
    private(set) var pendingTetrisAttention: TetrisDuelAttention?
    private var tetrisAttentionTask: Task<Void, Never>?
    private(set) var shownTetrisAttention: (text: String, matchID: String)?
    /// 아잉 큐브(v0.3.69)의 같은 네 칸. 테트리스와 형제이고 규약이 글자 그대로 같다 — 다른 것은 문구와 여는 창, 그리고
    /// 초대가 1인 신청이 아니라 **방**(`RummyRoom`)이고 알림 문구를 스토어가 짓는다(`onAttention: (String)`)는 것이다.
    /// 판은 차례 60초라 창을 닫아 둔 사람에게 "내 차례" 말풍선이 없으면 시간 초과 벌칙이 쌓여 기권한다(3회 연속).
    private(set) var rummyInviteQueue: [RummyRoom] = []
    private var rummyDrainTask: Task<Void, Never>?
    private(set) var shownRummyInvite: (text: String, matchID: UUID)?
    /// 아잉 큐브 말풍선을 눌렀을 때 열 곳(인자 = 방·판 id, 모르면 nil). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenRummy: ((UUID?) -> Void)?
    private(set) var pendingRummyAttention: String?
    private var rummyAttentionTask: Task<Void, Never>?
    private(set) var shownRummyAttention: (text: String, matchID: UUID?)?
    /// 아잉 뒤집기(1:1 리버시)의 같은 일곱 칸. 체스와 형제다 — 다른 것은 문구(`ReversiText`)와 여는 창, 그리고 받은 신청이
    /// **여러 건**일 수 있어 살아 있음 판정이 테트리스처럼 목록 전체(`visibleIncomingInvites`)를 본다는 것이다.
    /// 한 수 30초라 창을 닫아 둔 사람에게 "내 차례" 말풍선이 없으면 자동 착수 3번으로 **판돈을 잃는다**.
    private(set) var reversiInviteQueue: [ReversiInvite] = []
    private var reversiDrainTask: Task<Void, Never>?
    private(set) var shownReversiInvite: (text: String, matchID: String)?
    /// 아잉 뒤집기 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenReversi: ((String) -> Void)?
    private(set) var pendingReversiAttention: ReversiAttention?
    private var reversiAttentionTask: Task<Void, Never>?
    private(set) var shownReversiAttention: (text: String, matchID: String)?
    /// 아잉 마작(4인 리치 마작)의 같은 일곱 칸. 아잉 큐브와 형제다 — 받은 초대가 여러 건일 수 있어 살아 있음은 **큐브형**
    /// (`visibleInvites` 목록 전체)으로 본다. 알림은 `MahjongAttention` 네 갈래(판 시작 · 국마다 첫 내 결정 · 자리 비움 · 닫기 안내).
    private(set) var mahjongInviteQueue: [MahjongRoom] = []
    private var mahjongDrainTask: Task<Void, Never>?
    private(set) var shownMahjongInvite: (text: String, matchID: String)?
    /// 아잉 마작 말풍선을 눌렀을 때 열 곳(인자 = 방·판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenMahjong: ((String?) -> Void)?
    private(set) var pendingMahjongAttention: MahjongAttention?
    private var mahjongAttentionTask: Task<Void, Never>?
    private(set) var shownMahjongAttention: (text: String, matchID: String)?
    /// 1:1 길건너의 같은 일곱 칸. 테트리스와 형제이고 규약이 글자 그대로 같다(CD/SPEC.md §9.5 #16) — 다른 것은 문구(`CrossyDuelText`)와
    /// 여는 창이다. 차례가 없어 알림은 "대결이 시작됐어요" 하나뿐이다(창을 못 띄운 사람은 준비하지 못해 판이 무산된다).
    private(set) var crossyDuelInviteQueue: [CrossyDuelInvite] = []
    private var crossyDuelDrainTask: Task<Void, Never>?
    private(set) var shownCrossyDuelInvite: (text: String, matchID: String)?
    /// 1:1 길건너 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenCrossyDuel: ((String) -> Void)?
    private(set) var pendingCrossyDuelAttention: CrossyDuelAttention?
    private var crossyDuelAttentionTask: Task<Void, Never>?
    private(set) var shownCrossyDuelAttention: (text: String, matchID: String)?
    /// 1:1 알까기의 같은 일곱 칸. 길건너와 형제이고 규약이 글자 그대로 같다(alkkagi/v2 SPEC §6 #2) — 다른 것은 문구(`AlkkagiText`)와
    /// 여는 창, 그리고 알림이 **둘**(판 시작 · 내 차례)이라는 것이다. 한 수 30초라 창을 닫아 둔 사람에게 "내 차례" 말풍선이 없으면
    /// 세 번 넘겨 **판돈을 잃는다**.
    private(set) var alkkagiInviteQueue: [AlkkagiInvite] = []
    private var alkkagiDrainTask: Task<Void, Never>?
    private(set) var shownAlkkagiInvite: (text: String, matchID: String)?
    /// 1:1 알까기 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenAlkkagi: ((String) -> Void)?
    private(set) var pendingAlkkagiAttention: AlkkagiAttention?
    private var alkkagiAttentionTask: Task<Void, Never>?
    private(set) var shownAlkkagiAttention: (text: String, matchID: String)?
    /// 아잉 윷놀이의 같은 일곱 칸(초대 넷은 마작 초대 칸의 형제 — 받은 초대가 여러 건일 수 있어 살아 있음은 목록 전체 `visibleInvites`).
    /// 알림 셋은 알까기와 형제다 — 판 시작 · 내 차례 둘. 한 결정 30초라 창을 닫아 둔 사람에게 "내 차례" 말풍선이 없으면
    /// 서버가 대신 던지다가 자리 비움으로 넘긴다.
    private(set) var yutInviteQueue: [YutRoom] = []
    private var yutDrainTask: Task<Void, Never>?
    private(set) var shownYutInvite: (text: String, matchID: String)?
    /// 아잉 윷놀이 말풍선을 눌렀을 때 열 곳(인자 = 방 · 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenYut: ((String) -> Void)?
    private(set) var pendingYutAttention: YutAttention?
    private var yutAttentionTask: Task<Void, Never>?
    private(set) var shownYutAttention: (text: String, matchID: String)?
    /// 아잉 줄다리기의 신청 칸 넷(윷 초대 칸의 형제 — 받은 신청이 여러 건일 수 있어 살아 있음은 목록 전체 `visibleInvites` 로 본다).
    /// 판 시작 알림은 창을 여는 것으로 대신한다(앱 배선 `onMatchStarted`).
    private(set) var tugInviteQueue: [TugInviteRow] = []
    private var tugDrainTask: Task<Void, Never>?
    private(set) var shownTugInvite: (text: String, matchID: String)?
    /// 아잉 줄다리기 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenTug: ((String) -> Void)?
    /// 언덕 드라이브 1:1 의 신청 칸 셋 + 시작 주의 칸 셋(줄다리기 신청 칸 · 알까기 주의 칸의 형제). 살아 있음은 스토어 `visibleInvites` ·
    /// 시작 주의는 `hillDuelAttentionIsCurrent`(창이 안 보이거나 가려졌고 그 판이 진행 중) 로 본다.
    private(set) var hillDuelInviteQueue: [HillDuelInviteRow] = []
    private var hillDuelDrainTask: Task<Void, Never>?
    private(set) var shownHillDuelBubble: (text: String, matchID: String)?
    private(set) var pendingHillDuelAttention: HillDuelAttention?
    private var hillDuelAttentionTask: Task<Void, Never>?
    /// 언덕 드라이브 1:1 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenHillDuel: ((String) -> Void)?
    /// 박치기 축구 1:1 의 신청 칸 셋 + 시작 주의 칸 셋(언덕 1:1 의 형제). 살아 있음은 스토어 `visibleInvites` · 시작 주의는
    /// `bumpSoccerAttentionIsCurrent`(창이 안 보이거나 가려졌고 그 판이 진행 중)로 본다.
    private(set) var bumpSoccerInviteQueue: [BumpSoccerDuelInviteRow] = []
    private var bumpSoccerDrainTask: Task<Void, Never>?
    private(set) var shownBumpSoccerBubble: (text: String, matchID: String)?
    private(set) var pendingBumpSoccerAttention: BumpSoccerDuelAttention?
    private var bumpSoccerAttentionTask: Task<Void, Never>?
    /// 박치기 축구 1:1 말풍선을 눌렀을 때 열 곳(인자 = 판 id). nil 이면 클릭 자리를 만들지 않는다(배선은 CheckApp).
    var onOpenBumpSoccer: ((String) -> Void)?
    /// 탱크 1:1 신청 · 시작 주의 말풍선(축구의 형제 — 12-18).
    private(set) var tankDuelInviteQueue: [TankDuelInviteRow] = []
    private var tankDuelDrainTask: Task<Void, Never>?
    private(set) var shownTankDuelBubble: (text: String, matchID: String)?
    private(set) var pendingTankDuelAttention: TankDuelAttention?
    private var tankDuelAttentionTask: Task<Void, Never>?
    var onOpenTankDuel: ((String) -> Void)?

    // MARK: - 할 일 보드 훅
    //
    // 오버레이는 보드를 **모른다**. 여기 뚫린 콜백으로 사실만 알리고 판단은 전부 보드 컨트롤러가 한다 —
    // 그래야 캐릭터 패널의 프레임·클릭통과·울트라 복귀 같은 이미 아픈 기계에 새 조건이 섞이지 않는다.

    /// 캐릭터 몸통을 눌렀다. **true 를 돌려주면 그 클릭은 보드가 가져간 것**이라 아파하기를 재생하지 않는다.
    /// 할 일 기능이 꺼진 사용자에게는 배선이 false 를 돌려주므로 예전 동작(아얏)이 그대로 남는다.
    var onCharacterTapped: (() -> Bool)?
    /// 울트라 격발이 시작/종료됐다. 보드는 격발 동안 화면에서 비켜야 한다(전체화면 연출 위에 겹칠 수 없다).
    var onUltraBegan: (() -> Void)?
    /// restoresVisibility 가 false 면 근무 종료 경로라 보드를 되살리지 않는다(캐릭터와 같은 규약).
    var onUltraEnded: ((Bool) -> Void)?
    /// 근무가 끝났다(표시 → 숨김 전이). 보드는 인사를 기다리지 않고 즉시 닫고 저장한다.
    var onWorkEnded: (() -> Void)?
    /// 캐릭터 패널이 새 자리로 갔다(드래그 중·드래그 종료·재배치). 보드가 따라와야 한다.
    ///
    /// 두 번째 인자는 **오버레이가 그 프레임을 클램프할 때 실제로 쓴 화면 visibleFrame** 이다. 받는 쪽이
    /// 화면을 다시 찾게 두지 않는 이유는 둘이다: ① 60Hz 드래그 경로에서 NSScreen 순회가 한 번 더 도는 낭비,
    /// ② 더 나쁜 것 — 두 판정이 **다른 화면을 고를 수 있다**. 오버레이는 커서가 놓인 화면으로 클램프하는데,
    /// 받는 쪽이 '패널과 가장 많이 겹치는 화면'으로 다시 고르면 모니터 경계를 넘는 중(패널은 아직 옛 화면에
    /// 절반 걸쳐 있고 커서만 새 화면)에 보드만 옛 화면 안으로 클램프되어 캐릭터와 갈라진다.
    var onCharacterFrameChanged: ((NSRect, NSRect) -> Void)?
    /// 보드가 열려 있는가. 졸기 스케줄러가 물어본다 — 보드를 보며 생각하는 동안 잠들면 "얘 죽었나"로 읽힌다.
    var isBoardOpen: (() -> Bool)?

    /// 울트라 격발 중에만 유효한 원복 상태. nil 이면 격발 중이 아니다(isUltraActive 의 근거).
    ///
    /// `startedAt` 은 **이 격발이 시작된 시각**이고 마감의 유일한 근거다(재수신마다 armUltraRestore 가
    /// 다시 찍는다 = 5초 재시작). 마감을 별도 저장 필드로 두지 않는 이유: 두 값이 갈리는 순간
    /// "격발 중인데 마감이 없다"는 조합이 생기고, 그 조합에서는 **아무도 원복을 강제하지 못한다** —
    /// 이 기능의 유일한 치명 사고 모드가 정확히 그것이다. 상태와 마감을 한 몸으로 묶으면 그 조합 자체가
    /// 존재할 수 없다(ultraDeadline 은 이 값에서 파생만 한다).
    private struct UltraRestoreState { let frame: NSRect; let hadMouseMonitor: Bool; var startedAt: Date }
    private var ultraRestoreState: UltraRestoreState?
    /// 격발 동안 비켜 둔 **내 캐릭터 노드**(강한 참조). 원복은 이 노드를 그대로 도로 붙이는 것이다 —
    /// 아잉을 다시 만들면 USDZ 재로드 + 감은눈 굽기가 메인 스레드에서 또 돌고, 격발은 5초 안에 교체·원복
    /// 두 번이다. nil 이면 이번 격발은 갈아입지 않았다(모르는 ID·이미 그 캐릭터·씬 미마운트).
    private var ultraStashedCharacter: SCNNode?
    /// 정상 원복 타이머(5초).
    private var ultraTask: Task<Void, Never>?
    /// ★ 안전밸브: 정상 원복과 **독립된** 워치독 태스크. ultraTask 가 어떤 이유로 죽어도(취소·스케줄 유실)
    ///   deadline 이 지나면 여기서 강제로 원복한다. 격발 중 화면이 클릭을 먹으므로, 영원히 덮인 채 남으면
    ///   사용자는 화면을 되찾을 수단이 없다(메뉴바와 ⌘⌥Esc 뿐이다).
    private var ultraWatchdogTask: Task<Void, Never>?
    /// 격발이 반드시 걷혀야 하는 시각. 헤드리스 검증 지점이자 워치독의 판정 근거.
    ///
    /// **저장하지 않고 원복 상태에서 파생한다.** 저장 필드였을 때는 "격발 중(원복 상태 있음)인데 마감은
    /// nil" 이나 그 반대가 원리적으로 가능했고(두 대입이 서로 다른 경로에 흩어져 있었다), 앞의 조합에서는
    /// 시간 기반 방어가 통째로 무력해진다. 파생값이면 두 사실이 언제나 같은 한 값에서 나온다.
    var ultraDeadline: Date? {
        ultraRestoreState.map { $0.startedAt.addingTimeInterval(ultraDeadlineSeconds) }
    }
    /// 격발 세대. 재수신으로 5초를 리셋할 때마다 오른다. 취소된 옛 워치독이 즉시 깨어나 **방금 시작한**
    /// 격발을 잘라먹는 것을 막는 유일한 수단이다(취소 여부만 봐서는 두 경우를 구분할 수 없다).
    private var ultraGeneration = 0
    /// 이 인스턴스의 격발 지속(초) = 정상 원복 타이머(ultraTask)가 자는 시간. 프로덕션은 언제나
    /// `Self.ultraSeconds` 다. **테스트만** 짧게 주입해 "타이머가 스스로 깨어나 원복하는가"를 실시간으로
    /// 검증한다. 이 주입 지점이 없으면 그 검증에 매번 5~6초가 들어 아무도 안 쓰게 되고, 실제로
    /// `ultraTask`/`ultraWatchdogTask` **생성을 통째로 지워도 스위트가 초록인** 구멍이 있었다
    /// (값 판정 함수 enforceUltraDeadline 만 밖에서 불러 검증했기 때문이다).
    let ultraDurationSeconds: Double
    /// 이 인스턴스의 강제 원복 상한(초) — **격발이 시작된 시각 기준**이다(마감 시각의 유일한 근거).
    /// 프로덕션은 `ultraSeconds + ultraWatchdogGrace`. 위와 같은 이유로 테스트에서만 짧게 주입한다.
    let ultraDeadlineSeconds: Double
    /// 정상 원복 타이머(`ultraTask`)의 수면. 프로덕션은 실제 `Task.sleep` 이고, **테스트만** 갈아 끼운다
    /// (`WorkTimerStore.passwordResetSleep` 과 같은 주입 규약).
    ///
    /// 왜 지속(초) 주입만으로는 부족했는가 — "타이머가 스스로 깨어나는가"를 짧은 실시간 값(0.3초)으로 보던
    /// 판은 **제품이 아니라 그날의 메인 액터 대기열**을 시험했다. 이 스위트는 다수가 `@MainActor` 이고
    /// ImageRenderer 렌더·첫 3D 마운트 같은 **동기** 작업이 메인 스레드를 통째로 잡는다(실측: `Task.sleep(10ms)`
    /// 한 번이 84.15초 뒤에 재개). 그래서 단독 실행은 초록, 전체 실행만 빨간불이 났다 — 원인을 엉뚱한 곳으로
    /// 가리키는 최악의 실패다. 수면 자체를 쥐면 그 축이 사라진다: 테스트는 시간을 기다리는 대신
    /// **깨울 사람을 고른다**.
    ///
    /// 워치독과 **따로** 두는 것이 핵심이다. 두 성질("정상 타이머가 스스로 깨어난다" / "워치독이 스스로
    /// 깨어난다")은 서로를 가려 준다 — 한쪽을 재운 채 다른 한쪽만 시험할 수 있어야 각 태스크 생성을
    /// 지우는 변이가 실제로 빨간불이 된다(한 지점으로 합치면 "둘 중 누군가 깨웠다"밖에 증명 못 한다).
    var ultraSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 워치독(`ultraWatchdogTask`)의 수면. 위와 같은 이유로 분리된 주입 지점이다. 프로덕션 기본값은 동일하다.
    var ultraWatchdogSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 메시지 펌프 tick 의 수면. 프로덕션은 실제 `Task.sleep` 이고 **테스트만** 갈아 끼운다(위 두 주입과 같은 규약).
    /// 실시간 1초를 기다리는 판으로는 "여러 건이 순서대로 다 뜨는가"를 검증할 수 없다 — 이 스위트는 메인 액터가
    /// 통째로 수십 초 밀리는 일이 있어(위 ultraSleep 주석의 84.15초 실측) 그런 판은 제품이 아니라 그날의 대기열을
    /// 시험한다. 수면을 쥐면 테스트가 시간을 기다리는 대신 **깨울 사람을 고른다**.
    var messageBubbleSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 검증 지점: 격발이 패널을 화면 크기로 키우기 **직전**에 부른다(v0.3.21). 테스트는 이 순간 어떤 캐릭터가 서 있는지
    /// 잰다 — "울트라는 갈아입은 뒤에 동작한다"는 주장을 순서 그대로 확인하는 유일한 자리다. 프로덕션은 nil.
    var onUltraWillCoverScreen: (() -> Void)?
    /// 클릭 통과 값 못 박기. non-nil 인 동안 `setIgnoresMouseEvents` 는 어떤 호출자가 무엇을 요구하든
    /// 이 값만 쓴다. 이게 없으면 히트-스루 기계(updateHitThrough / restorePassThroughAfterExit)가
    /// 커서 위치에 따라 값을 뒤집어 5초 격발이 "막다 말다" 하는 최악의 상태가 된다.
    private var pinnedIgnoresMouseEvents: Bool?
    /// 엔진의 몸체 투영 캐시를 계산한 패널 크기(자세한 이유는 `isBodyAtScreenPointFresh`).
    private var bodyHitCacheSize: NSSize?
    /// `updateWorking` 재진입 래치. AppKit 이 우리 자신의 프레임 변경 도중에 SwiftUI 를 평가해
    /// `.onChange` → updateWorking 을 되부르는 것을 막는다(자세한 이유는 updateWorking 주석).
    private var isUpdatingWorking = false
    /// 래치가 삼킨 재진입 호출 수(단조 증가). 래치를 빌려 쓰는 쪽(표시 직전 갱신 · 울트라 세우기)이 자기 구간에서 이 값이 올랐는지 보고,
    /// 올랐을 때만 끝난 뒤 스토어와 한 번 맞춘다 — 삼킨 것이 없으면 아무것도 하지 않는다(기존 흐름을 건드리지 않는다).
    private var reentrantUpdatesSwallowed = 0
    /// 직전 updateWorking 이 관측한 **근무 여부**([F5] 쿨다운 리셋의 전이 판정 근거). shouldBeVisible 과
    /// 별개다 — 그쪽은 표시 여부(근무 AND 오버레이 켜짐)라, 캐릭터를 꺼 둔 사용자는 근무가 끝나도
    /// 표시 전이가 없어 표시 기준으로는 리셋이 영영 죽는다.
    private var wasWorkingAtLastUpdate = false
    /// 헤드리스 검증 지점(shouldBeVisible·nudgeSchedulerRunning 과 같은 성격 — 실제 창 상태가 아니라
    /// 이 클래스의 결정을 고정한다).
    var isUltraActive: Bool { ultraRestoreState != nil }
    /// 헤드리스 검증 지점. '이 클래스가 A1 히트-스루 기계를 떼었는가'를 고정한다.
    var hasMouseMoveMonitor: Bool { mouseMoveMonitor != nil }
    /// 헤드리스 검증 지점. **우리 앱이 활성일 때의 유일한 입구**(로컬 모니터)를 달았는가.
    /// 이 값이 false 인 채로 패널이 떠 있으면 활성 구간에서 캐릭터가 클릭·드래그를 통째로 잃는다.
    var hasLocalMouseMoveMonitor: Bool { localMouseMoveMonitor != nil }
    /// 헤드리스 검증 지점. '클릭 통과 값을 못 박았는가'(nil = 평시 자동 토글).
    var pinnedIgnoresMouseEventsValue: Bool? { pinnedIgnoresMouseEvents }
    /// 헤드리스 검증 지점. 몸체 투영 캐시를 **어느 패널 크기에서** 허용했는가(nil = 아직 물어본 적 없음).
    /// 엔진이 스스로 뷰 크기로 캐시를 키잉하므로 이 층은 두 번째 겹이다 — 그래서 동작으로는 관측되지 않고,
    /// 이 값이 그 겹이 실제로 살아 있음을 고정하는 유일한 지점이다.
    var bodyHitCacheSizeValue: NSSize? { bodyHitCacheSize }
    /// 헤드리스 검증 지점. 메시지 펌프가 도는 중인가(shouldBeVisible·nudgeSchedulerRunning 과 같은 성격).
    /// **평시 false 여야 한다** — 큐가 비었는데 true 면 상시 루프가 하나 남은 것이다.
    var isDrainingMessages: Bool { messageDrainTask != nil }
    /// 헤드리스 검증 지점. 숨김 peek 의 **자동 퇴장 타이머가 서 있는가**(shouldBeVisible 과 같은 성격).
    ///
    /// 이 값이 없으면 "엔진이 거부했을 때 창을 띄우지 않는다"를 창 상태만으로 증명해야 하는데, 그 앞 요청이
    /// 이미 창을 띄워 둔 경우(연속 peek)와 구분되지 않는다. 여기서 보는 것은 **이번 호출이 peek 를 새로
    /// 무장했는가**다 — beginPeek 이 수용된 경로에서만 이 태스크를 다시 만든다.
    var isPeekArmed: Bool { pokePeekTask != nil }

    // MARK: Space 소속 감시 — 상태(헤드리스 검증 지점은 private(set))

    /// 소속 확인 간격(초). 놓침 1회 뒤 이만큼 자고 다시 본다(2회 연속이어야 고친다). 새 패널의 첫 커밋(25~55ms 실측)보다
    /// 넉넉히 길어 "막 올린 새 창의 빈 목록"을 놓침으로 세지 않는다.
    static let spaceCheckDelaySeconds: Double = 0.75
    /// 연속 몇 번 "현재 Space 에 없음"이어야 고치는가.
    static let spaceMissesToRepair = 2
    /// 재생성 상한(1시간 슬라이딩 창). 넘으면 `.error` 한 번만 남기고 멈춘다 — 다음 창이 열리면 다시 허용한다.
    /// 할 일 보드는 "실행당 3회"지만 캐릭터는 며칠씩 떠 있고 원인이 다시 올 수 있어 시간 창이다.
    static let maxPanelRebuildsPerHour = 3
    /// 사다리 1단(collectionBehavior 재적용)의 상한 — 같은 장부의 두 배. 1단은 화면에 아무 흔적이 없지만 판정이 틀린 세계에서
    /// 무한히 돌지 않게 묶는다.
    static let maxPanelReapplicationsPerHour = 6
    /// 재생성 직후 같은 값의 `updateWorking` 재통지를 무시하는 시간(초, 반론 R1). 재통지는 다음 런루프에 온다(실측 0.5초 안) —
    /// 메인 스레드가 잠깐 막혀도 놓치지 않게 넉넉히 둔다(삼키는 것은 아무것도 안 바뀐 호출뿐이라 길어도 잃는 것이 없다).
    static let rebuildRenotifyGraceSeconds: Double = 2.0

    /// 이 프로세스에서 실제로 다시 만든 횟수.
    private(set) var panelRebuilds = 0
    private var panelRebuildTimes: [Date] = []
    private var panelReapplyTimes: [Date] = []
    /// 연속 놓침 수(모름·건너뜀이면 0 으로 돌아간다).
    private(set) var spaceMissStreak = 0
    /// 이번 고장 한 건에서 마지막으로 쓴 수리 단(nil = 아직 안 고쳤다 / 나았다).
    private(set) var spaceRepairStage: PanelRepairRung?
    /// 마지막 재확인 결과(헤드리스 검증 지점 — 로그와 같은 값).
    private(set) var lastSpaceRepairVerdict: SpaceRepairVerdict?
    private var spaceCheckTask: Task<Void, Never>?
    private var spaceCheckGeneration = 0
    private var spaceRepairVerifyTask: Task<Void, Never>?
    private var spaceRepairVerifyGeneration = 0
    /// 지금 패널이 한 번이라도 올라간 적이 있는가. 안 올린 새 창은 SkyLight 가 `[]` 를 돌려주므로 표시 직전 판정을 건너뛴다.
    private(set) var panelHasBeenOrderedIn = false
    /// 진단 로그의 `after=` — 고장 전에 무슨 사건이 있었는가(Space 전환·잠금 해제·깨움·화면 구성·울트라·표시).
    private var lastSpaceEvent: SpaceCheckEvent = .launch
    /// 이 창의 첫 저하 전이를 이미 남겼는가(같은 창에서 같은 로그를 반복하지 않는다).
    private var spaceDegradationLogged = false
    /// 상한 로그를 이미 남겼는가(넘은 동안 한 번만).
    private var panelRepairCapLogged = false
    /// 같은 값 재통지를 무시하는 마감(반론 R1). 재생성이 세운다.
    private var rebuildRenotifyGraceUntil: Date?
    /// 재생성 전 SCNView·Metal 장치(반론 R5 — 재확인 로그가 "같은 것인가"를 적는다).
    private var rebuildViewIdentity: (view: ObjectIdentifier?, device: UInt64?)?

    /// 렌더러 박동을 재는 창(초). 표시 · peek · 울트라 수신 · 재생성 뒤 이만큼 그린 프레임 수를 한 줄로 남긴다(반론 (c)·D1).
    static let renderHeartbeatSeconds: Double = 2.0
    /// 마지막 렌더러 박동(헤드리스 검증 지점 — 로그와 같은 값).
    private(set) var lastRenderHeartbeat: RenderHeartbeat?
    /// 마지막 수리 재확인까지 그린 프레임 수(수리 시점부터 — 반론 R5. 헤드리스 검증 지점).
    private(set) var lastSpaceRepairFrames: UInt64?
    /// 수리 시점의 프레임 수(재확인이 차이를 적는다).
    private var spaceRepairFrameMark: UInt64 = 0

    init(
        store: WorkTimerStore,
        notificationCenter: NotificationCenter = .default,
        engine: ReactionEngine? = nil,
        defaults: UserDefaults = .standard,
        workspaceNotifications: NotificationCenter? = NSWorkspace.shared.notificationCenter,
        // 잠금/해제 배포 노티의 출처(테스트만 주입 — 평범한 NotificationCenter 에 같은 이름으로 게시한다).
        // nil 이면 잠금 사유는 영영 오르지 않는다(렌더 유지 쪽이 안전한 기본).
        distributedNotifications: NotificationCenter? = DistributedNotificationCenter.default(),
        updateCheck: UpdateCheckStore? = nil,
        ultraDurationSeconds: Double = CheckOverlayController.ultraSeconds,
        ultraDeadlineSeconds: Double
            = CheckOverlayController.ultraSeconds + CheckOverlayController.ultraWatchdogGrace,
        // 넛지 스케줄러의 시간·입력·세션 판정(테스트만 주입, 프로덕션 기본값은 실제 시스템 그대로).
        // 이 주입이 없으면 컨트롤러를 관통하는 넛지 배선([F5] 쿨다운 리셋 등)을 결정적으로 검증할 수 없다 —
        // 실제 idle/잠금은 돌리는 맥의 상태라, 잠긴 원격/CI 맥에서는 모든 tick 이 적립 없이 통과한다.
        nudgeIdleSeconds: @escaping () -> TimeInterval = NudgeScheduler.meaningfulIdleSeconds,
        nudgeClock: @escaping () -> Date = { Date() },
        nudgeSessionUsable: @escaping () -> Bool = NudgeScheduler.consoleSessionUsable
    ) {
        self.notificationCenter = notificationCenter
        self.store = store
        self.defaults = defaults
        self.updateCheck = updateCheck
        self.ultraDurationSeconds = ultraDurationSeconds
        self.ultraDeadlineSeconds = ultraDeadlineSeconds
        self.consoleSessionUsable = nudgeSessionUsable
        self.engine = engine ?? ReactionEngine()
        panel = Self.makePanel(size: Self.panelSize)

        let engineRef = self.engine
        let root = CheckOverlayRootView(
            store: store,
            engine: engineRef,
            onWorkingChange: { [weak self] working in self?.updateWorking(working) }
        )
        let hosting = CharacterHitTestingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: Self.panelSize)
        hosting.autoresizingMask = [.width, .height]
        contentHostingView = hosting
        panel.contentView = hosting

        // A1: 캐릭터 몸체 위에서만 우리 창이 클릭을 받도록 hitTest 를 몸체 판정에 배선하고, 로컬 마우스 이벤트를
        // 컨트롤러의 기존 스크린 좌표 핸들러로 넘긴다(전역 클릭 모니터 삭제).
        hosting.bodyHitTest = { [weak self] screenPoint in self?.withinBody(screenPoint) ?? false }
        hosting.onMouseDown = { [weak self] location in self?.handleMouseDown(at: location) }
        hosting.onMouseDragged = { [weak self] location in self?.handleMouseDragged(at: location) }
        hosting.onMouseUp = { [weak self] location in self?.handleMouseUp(at: location) }
        // ignoresMouseEvents=false 인 동안엔 전역 모니터가 자기 창 위 이동을 못 보므로, 트래킹 영역의
        // mouseMoved/mouseExited 로 몸체 이탈을 감지해 통과(true)로 되돌린다.
        hosting.onMouseMovedInside = { [weak self] location in self?.updateHitThrough(at: location) }
        hosting.onMouseExited = { [weak self] in self?.restorePassThroughAfterExit() }

        // 스토어(소유 파일)가 감지한 마일스톤/팀원 인사 트리거를 엔진으로 흘린다. 표시 중일 때만 반응한다
        // (숨겨진 패널에 파티클/애니메이션을 남기지 않기 위해).
        store.onReactionTrigger = { [weak self] kind in
            guard let self, self.shouldBeVisible else { return }
            self.engine.request(kind)
        }

        // 수신 찔림 싱크. onReactionTrigger 와 달리 shouldBeVisible 게이트를 걸지 않는다 — 숨김 상태에서도
        // peek(잠깐 나타나 움찔+말풍선 후 사라짐)로 전달하는 것이 핵심 요구다. 캐릭터 표시를 꺼 둔 사용자에게도
        // 똑같이 peek 한다 — 서버가 이미 소비한 찔림이라 여기서 버리면 영영 전달되지 않는다.
        // 폴링/신선도 필터는 스토어가 끝냈으므로 여기선 받은 배치를 그대로 표시만 한다.
        store.onPokesReceived = { [weak self] pokes in self?.handleReceivedPokes(pokes) }

        // 미션 보상 통지. onReactionTrigger 와 달리 shouldBeVisible 게이트를 걸지 않는다 — 수신 찔림과 같은
        // 이유다. 서버가 이미 잔량을 올린 뒤라 여기서 버리면 사용자는 늘어난 줄 모른 채 남고, 그 재화는
        // 되돌릴 수도 다시 통지될 수도 없다. 판단(무엇을 이 경로로 보낼지)은 스토어가 한다.
        store.onRewardTrigger = { [weak self] kind in self?.presentReward(kind) }

        // 3글자 메시지는 **콜백이 아니라 큐**로 온다(스토어 receivedMessages). 도착만 여기서 감지하고
        // 표시 순서는 큐가 정한다 — 자세한 이유는 armMessageWatch 주석.
        armMessageWatch()
        // 그룹 대화방 새 글 말풍선(MS-06)도 같은 수법 — 큐 도착만 감지하고 순서는 큐가 정한다.
        armGroupChatBubbleWatch()

        // 넛지 스케줄러: 자격은 store 로 구성(로그인·팀·비근무·억제 아님·설정 켜짐), 발동은 자동 근무 시작(안내만)으로.
        // 공백 관측/생존 스탬프는 수동 종료 억제의 해제·영속 판정으로 잇는다(스케줄러는 store 를 모른다).
        nudgeScheduler = NudgeScheduler(
            idleSeconds: nudgeIdleSeconds,
            clock: nudgeClock,
            isEligible: { [weak self] in self?.isNudgeEligible ?? false },
            onNudge: { [weak self] in self?.nudgeAutoStart() },
            isSessionUsable: nudgeSessionUsable,
            onAbsenceGap: { [weak self] in self?.store.clearAutoStartSuppression() },
            onAliveTick: { [weak self] now in self?.store.recordNudgeAlive(now) },
            workspaceNotifications: workspaceNotifications
        )

        reposition()
        observeScreenChanges()
        observeRenderSuspension(workspace: workspaceNotifications, distributed: distributedNotifications)
        // Space 가 바뀔 때마다 캐릭터 창이 새 Space 에 실제로 있는지 본다(2026-11-22 — 소속을 잃은 창은 전체 화면 Space 에서
        // 통째로 없었다). 토큰은 렌더 정지 옵저버와 같은 상자에 담아 deinit 해제 경로를 같이 쓴다.
        observeActiveSpaceChanges(workspace: workspaceNotifications)
        // 넛지 스케줄러를 실행 시 여기서 한 번 가동한다. 이 줄이 없으면 유일한 기동 지점이 updateWorking 의
        // defer 뿐이고, updateWorking 은 숨겨진 패널의 SwiftUI 루트 뷰가 `.onChange(initial: true)` 를 실제로
        // 평가해 줄 때만 불린다 — 즉 자동 근무 시작 전체가 "숨긴 패널의 body 도 평가된다"는 검증 안 된 런타임
        // 가정에 매달린다. MenuBarExtra(.window) 에서 똑같은 종류의 가정이 이미 한 번 틀려(팝오버를 열기 전엔
        // 콘텐츠 뷰가 아예 생성되지 않았다) D1 킥을 만들게 했다. start() 는 loopTask 가드로 멱등이라 루트 뷰가
        // 곧바로 한 번 더 불러도 루프가 두 개 생기지 않는다.
        syncNudgeScheduler()
    }

    deinit {
        // 옵저버의 주인은 노티 센터다 — 컨트롤러가 죽어도 등록은 센터에 남는다. 블록은 weak self 라 무해하지만
        // 등록 자체가 영영 남고, 배포 센터(잠금 노티)는 프로세스 밖 데몬과의 구독이다. 프로덕션은 프로세스 수명이라
        // 여기 오지 않지만 테스트는 컨트롤러를 수백 개 만든다 — 그래서 해제 경로는 마지막 문인 deinit 이다.
        screenObserver?.remove()
        renderSuspendObservers.forEach { $0.remove() }
    }

    /// 넛지 자동 시작 자격: 로그인됨·팀 있음(group 모드는 개인도 — `isTeamless` 가 판정)·비근무·억제 아님·설정 켜짐.
    /// (표시중 조건은 소멸 — 안내만 하고 바로 시작.)
    ///
    /// 자동 시작은 기본으로 켜진 동작이고, v0.3.22 부터 설정의 '자동 근무 시작'으로 끌 수 있다(이 맥의 설정).
    /// 켜 둔 채 원치 않게 한 번 시작된 근무는 예전처럼 '근무 종료'로 되돌린다 — 그 종료가 억제를 세운다.
    /// 캐릭터 표시(`isOverlayEnabled`)는 자격에서 **뺀다**. 예전엔 AND 로 걸려 있어 캐릭터를 숨긴 사용자에게는
    /// 자동 시작이 영영 일어나지 않았다. 캐릭터가 숨겨져 있으면 등장 말풍선 대신 메뉴바 아이콘이 근무중으로
    /// 바뀌어 알린다 — 알림 채널은 사라지지 않는다.
    private var isNudgeEligible: Bool {
        store.isSignedIn
            // 팀 칸이 아니라 무소속 게이트로 본다 — 팝오버 근무 알약 · 단축키와 같은 판정(짝, GR-02 개인 근무).
            && !store.isTeamless
            && store.snapshot.isWorking == false
            // 수동 [근무 종료] 억제 중엔 자동 시작하지 않는다(1시간+ 부재 후 재무장 — store 가 관리).
            && !store.autoStartSuppressed
            // 설정에서 끈 사람. 이 한 조건이 넛지 자동 시작과 **저절로 되는** 30분 자동 재개를 함께 끈다 —
            // 재개(resumeRecentlyClosedSession)도 nudgeAutoStart 안에서만 불리고, 그 첫 줄이 이 자격을 다시 본다.
            // 사람이 누른 [근무 시작]의 30분 이어 가기(0.4.9 — 뚜껑 · 인터넷 끊김)는 이 스위치와 무관하다(start() 가 판정한다).
            && store.autoWorkStartEnabled
    }

    /// 근무 상태 변화에 따라 패널을 표시/숨김한다. 표시 직전 항상 우상단으로 재배치한다.
    /// 사용자가 캐릭터 표시를 꺼두면(isOverlayEnabled=false) 근무중이어도 표시하지 않는다.
    ///
    /// 표시 시: 폴짝 점프+스핀(commuteStart). 숨김 시: 앞으로 꾸벅 인사(commuteEnd) 후 패널을 내린다.
    /// 인사 완료 콜백은 렌더 루프가 돌 때 오고, 워치독이 최대 `farewellHideDeadline` 내 숨김을 보장한다.
    func updateWorking(_ isWorking: Bool) {
        // ★ 재생성 직후의 같은 값 재통지는 삼킨다(반론 R1). 호스팅 뷰를 새 창으로 옮기면 SwiftUI 가 **다음 런루프에**
        //   `.onChange(of:initial:)` 를 다시 흘릴 수 있는데, 그때는 아래 래치가 이미 풀려 있다. 비근무에서 그 재통지가
        //   updateWorking(false) 로 오면 방금 띄운 찌르기 peek 를 취소하고 창을 내리고, 근무 중이면 출근 점프를 다시 재생한다.
        //   삼키는 것은 **아무것도 안 바뀐 호출**(근무 여부와 표시 의도가 둘 다 그대로)뿐이다 — 진짜 전이는 그대로 통과한다.
        //   실측(OverlaySpaceRebuildTests R1a·R1b, 이 문을 지운 변이): 옮긴 뒤 0.5초 안에 재통지가 와서 peek 가 취소·숨김되고
        //   근무 중에는 `.commuteStart` 가 다시 재생됐다. 로그인 변화 재통지의 몫(넛지 스케줄러 동기화)은 삼켜도 그대로 한다.
        if let until = rebuildRenotifyGraceUntil {
            if panelRebuildClock() < until {
                if isWorking == wasWorkingAtLastUpdate && (isWorking && store.isOverlayEnabled) == shouldBeVisible {
                    syncNudgeScheduler()
                    return
                }
            } else {
                rebuildRenotifyGraceUntil = nil
            }
        }
        // ★ 재진입 차단. 이 함수는 패널 프레임·표시를 바꾸고, 그 변경은 NSHostingView 가 SwiftUI 루트 뷰를
        //   **그 자리에서** 다시 평가하게 만든다 → `.onChange(of: store.snapshot.isWorking)` 가 이 함수를
        //   자기 실행 도중에 되부른다. 중첩 호출은 새 정보가 없다(우리 자신의 그리기가 만든 통지이고,
        //   updateWorking 은 스토어를 건드리지 않으므로 인자 값도 바깥 호출과 같다).
        //   그런데 그 중첩 호출이 먼저 끝까지 달려 orderOut 까지 해 버리면, 바깥 호출은 "이미 숨겨진 창"을
        //   보고 `wasVisible && panel.isVisible` 을 놓쳐 **근무종료 인사를 통째로 건너뛴다** —
        //   사용자는 "수고했어!" 없이 캐릭터가 사라지는 걸 본다(울트라 격발 중 종료에서 실제로 났다).
        if isUpdatingWorking {
            reentrantUpdatesSwallowed &+= 1
            return
        }
        isUpdatingWorking = true
        defer { isUpdatingWorking = false }
        // ★ [F5] 근무 → 비근무 **실전이**에서 넛지 쿨다운을 즉시 만료한다(v0.2.36). 서버가 하트비트 10분
        //   끊김(뚜껑·네트워크)으로 세션을 abandoned 마감하면 재시작의 유일한 자동 수단은 넛지(최소 5분)인데,
        //   닫힌 세션이 직전 넛지로 시작된 것이면 쿨다운(1시간)이 stop/start 를 넘어 생존해 재시작이 강하 후
        //   최대 44분까지 밀린다(주입 테스트로 재현). 쿨다운의 목적(무시당한 제안을 1시간 안에 반복하지 않기)은
        //   **사용자가 무시한 경우에만** 성립하고, 서버/자동 마감으로 끝난 근무는 무시가 아니다.
        //   수동 [근무 종료] 뒤에도 리셋되지만 그 경우 억제(suppressAutoStart)가 자동 시작을 막으므로 계약
        //   훼손은 없다. 재통지(onChange of isSignedIn 등 — 전이 아님)에 리셋이 나가지 않도록 직전 관측값으로
        //   전이만 가려 쏘고, 자리는 아래 울트라 조기 리턴들보다 **앞**이다 — 격발 중 도착한 종료 전이도,
        //   오버레이를 꺼 둔 사용자(표시 전이가 없는)의 종료 전이도 여기서는 놓치지 않는다.
        let wasWorking = wasWorkingAtLastUpdate
        wasWorkingAtLastUpdate = isWorking
        if wasWorking && !isWorking {
            nudgeScheduler.resetCooldown()
        }
        let visible = isWorking && store.isOverlayEnabled
        let wasVisible = shouldBeVisible
        shouldBeVisible = visible
        defer { syncNudgeScheduler() }
        // 진행 중이던 찔림 peek 는 어느 방향 전이에도 승격/무효화된다: (true) 정상 표시가 소유권을 가져가고,
        // (false) 정상 숨김 경로가 퇴장을 처리하므로 peek 의 지연 orderOut 이 뒤늦게 끼어들지 않게 취소한다.
        pokePeekTask?.cancel()
        pokePeekTask = nil
        disarmPeekBubbleClicks()
        // 격발 중 근무 상태가 바뀌면(직접 종료·자동 마감·표시 토글) 전체화면을 즉시 접는다. 이 줄이 없으면
        // 화면을 덮은 채로 근무종료 인사가 재생되고, farewell 워치독이 orderOut 해도 **프레임이 전체화면인
        // 채로 남아** 다음 근무 시작 때 캐릭터가 화면 전체로 뜬다(게다가 클릭을 먹는 채로 남는다).
        // endUltraTakeover 가 내부에서 cancelActiveReaction 을 부르므로 울트라(우선순위 4)가 비켜나
        // 아래 정상 분기의 commuteEnd(3)가 수용된다.
        //
        // **단, 실제 전이(wasVisible != visible)일 때만이다.** 이 함수는 SwiftUI 의 재통지로도 불린다 —
        // `.onChange(of: store.isSignedIn)`·`.onChange(of: store.isOverlayEnabled)` 가 근무 상태는 그대로인 채
        // onWorkingChange(store.snapshot.isWorking) 를 다시 흘린다(토큰 갱신 한 번이면 충분하다).
        // 그 재통지까지 접어 버리면 5초 격발이 아무 이유 없이 사라지고 그 위에 commuteStart 점프가 얹힌다.
        // 보낸 사람은 하루 몫을 이미 태웠으므로 이건 복구되지 않는 손실이다.
        if isUltraActive && wasVisible != visible { endUltraTakeover(restoresVisibility: false) }
        // 전이가 아닌 재통지는 여기서 물러난다. 아래 분기는 격발 중에 실행되면 안 된다 —
        // 숨김 분기의 orderOut/renderActive=false 는 전체화면 격발을 그대로 지우고,
        // 표시 분기의 reposition()+request(.commuteStart) 는 전체화면 프레임을 작은 기본 위치로 되돌린다.
        if isUltraActive { return }
        if visible {
            farewellTask?.cancel()
            farewellTask = nil
            engine.renderActive = true
            reposition()
            if !wasVisible {
                // 표시 전이: 걸린 채 남은 렌더 정지 사유를 먼저 걷고(깜빡임 tick 은 표시 중에만 돈다 — 설계 §3.3),
                // 숨어 있던 창이 소속을 잃었으면 **올리기 전에** 고친다(아직 화면에 없으니 아무도 못 본다 — 설계 §3.2).
                reconcileStaleRenderSuspension()
                refreshPanelBeforeShowingIfDegraded(.shown)
            }
            panel.orderFrontRegardless()
            if !wasVisible {
                notePanelShown(.shown)
            }
            installMouseMoveMonitor()
            startDrowsyScheduler()
            startBlinkScheduler()
            // 오늘 팀에서 1등 출근이면 등장 말풍선을 1회 갈아 끼운다. 넛지 자동 시작이 이미 오버라이드를
            // 세워 뒀으면 건드리지 않는다 — 그쪽이 "왜 저절로 시작됐는지"를 설명하는 더 급한 문구다.
            if engine.commuteStartBubbleOverride == nil, store.consumeFirstArrivalGreeting() {
                engine.setCommuteStartBubbleOverride(
                    text: Self.firstArrivalText,
                    seconds: Self.firstArrivalBubbleSeconds
                )
            }
            engine.request(.commuteStart)
        } else {
            // 근무가 끝났다. 보드는 인사(0.55초)를 기다리지 않고 **즉시** 닫고 저장한다 —
            // 사라지는 캐릭터 옆에 남은 보드는 유령이고, 자동 마감·다른 맥 흡수처럼 사용자 조작 없이
            // 오는 경로에서는 저장 시점이 특히 중요하다.
            if wasVisible { onWorkEnded?() }
            stopDrowsyScheduler()
            stopBlinkScheduler()
            removeMouseMoveMonitor()
            engine.greetingText = nil
            if wasVisible && panel.isVisible {
                // 자는 중이어도 근무종료는 즉시 인터럽트되어 꾸벅 인사 + "수고했어!" 후 퇴장한다.
                beginFarewellHide()
            } else {
                // 표시된 적 없는 경로: 혹시 남아 있을 졸기 상태를 정리하고 렌더를 멈춘다.
                engine.stopSleeping()
                engine.renderActive = false
                panel.orderOut(nil)
            }
        }
    }

    /// 근무 종료 인사(꾸벅)를 재생하고, 워치독(최대 `farewellHideDeadline`)으로 패널을 내린다.
    /// 인사 동안 렌더 루프(renderActive)를 유지해 꾸벅이 실제로 보이게 하고, 숨긴 뒤 렌더를 멈춘다.
    private func beginFarewellHide() {
        farewellTask?.cancel()
        engine.request(.commuteEnd)
        farewellTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.farewellHideDeadline))
            // ★ 취소 검사가 없으면 **cancel() 이 곧 즉시 실행**이다. `Task.sleep` 은 취소되는 순간 throw 하고
            //   `try?` 가 그걸 삼키므로, 잠들어 있던 태스크가 그 자리에서 다음 줄로 내려와 finishHide 를 부른다
            //   — 취소한 쪽이 막으려던 바로 그 일을 취소가 앞당겨 일으킨다.
            //   실측(단독 실행 재현): 근무 종료 인사 중 울트라가 도착해 beginUltraTakeover 가 이 태스크를
            //   cancel 하면, 20ms 뒤 renderActive=false·panel.isVisible=false — 전체화면 격발이 뜨자마자
            //   지워지고 남은 5초 동안 렌더까지 멈춘 채로 남았다(isUltraActive 만 true). 보낸 사람의
            //   하루치 몫이 그대로 증발한다. beginUltraTakeover 의 farewell 취소 주석이 막겠다고 적어 둔
            //   사고가 실제로는 그 취소 때문에 일어나고 있었다.
            //   이 파일의 다른 태스크(drowsy·blink·pokePeek·ultra)는 전부 같은 가드를 이미 갖고 있다.
            guard !Task.isCancelled else { return }
            self?.finishHide()
        }
    }

    /// 패널을 실제로 내린다(멱등). 인사 도중 다시 근무가 시작되면(shouldBeVisible==true) 숨기지 않는다.
    private func finishHide() {
        farewellTask?.cancel()
        farewellTask = nil
        guard !shouldBeVisible else { return }
        engine.renderActive = false
        panel.orderOut(nil)
    }

    // MARK: - 근무 시작 제안(넛지) — 안내만 하고 즉시 자동 시작(A3)

    /// 넛지 스케줄러를 현재 store 상태에 맞춰 가동/정지한다(비근무·로그인이면 가동, 아니면 정지·카운트 리셋).
    ///
    /// 팀 확정 여부는 여기서 따로 배선하지 않는다 — 스케줄러는 매 tick 마다 `isEligible()` 을 다시 물어
    /// 자격 미달이면 활성 누적을 0 으로 리셋하므로, 자격을 잃는 즉시 발동이 막히고 되찾으면 0 분부터
    /// 새로 센다. 자격 변화마다 start/stop 을 흔들 이유가 없다(루프 1개는 60초 주기 유휴).
    private func syncNudgeScheduler() {
        if store.isSignedIn && store.snapshot.isWorking == false {
            nudgeScheduler.start()
            nudgeSchedulerRunning = true
        } else {
            nudgeScheduler.stop()
            nudgeSchedulerRunning = false
        }
    }

    /// 넛지 발동 콜백: 물어보지 않고 즉시 근무를 시작한다. 자격을 재확인한 뒤, 등장 말풍선을 안내 문구로 1회
    /// 덮어쓸 오버라이드를 세팅하고 근무를 세운다. 이후 store 관찰 → updateWorking(true) 경로가
    /// 패널 표시 + commuteStart 리액션을 자연 처리하고, perform(.commuteStart)이 오버라이드를 소비한다.
    ///
    /// 원치 않는 시작을 되돌리는 수단은 평소와 같은 '근무 종료' 버튼 하나다 — 전용 되돌리기 UI 는 두지 않는다.
    ///
    /// ★ **이 자리가 "사람이 돌아왔다"의 유일한 증거 지점이다**(최근 10분 안에 실제 사용 5분). 잠에서 깨어난
    ///   복귀도 여기로 들어온다 — NudgeScheduler 는 didWake 에 활성 누적을 0 으로 되돌리므로, 깨어난 뒤
    ///   그 5분을 처음부터 다시 채워야 발화한다.
    ///
    /// ★ **새 세션을 만들기 **전에** 재개 대상을 본다. 순서가 뒤바뀌면(start 를 먼저 하면) 세션이 두 개가
    ///   되거나 재개가 조용히 죽는다 — v0.2.46 에서 지운 이어붙이기의 결함이 정확히 그 순서 문제였다.
    ///   재개 조건은 스토어가 소유한다(내 소유 · 비근무 · 사유 ≠ long_session · ended_at 30분 이내).
    func nudgeAutoStart() {
        guard isNudgeEligible else { return }
        // 말풍선 오버라이드는 캐릭터가 표시될 때만 세운다 — 숨김 상태에서 세워 두면 소비되지 않은 채 남아,
        // 몇 시간 뒤 사용자가 캐릭터를 다시 켜는 순간(commuteStart) 낡은 안내가 뒤늦게 튀어나온다.
        if store.isOverlayEnabled {
            engine.setCommuteStartBubbleOverride(
                text: Self.nudgeAutoStartText,
                seconds: Self.nudgeAutoStartBubbleSeconds
            )
        }
        // 반환값이 순서의 계약이다: 태울 재개가 있으면 Task 를 돌려주고, 그때는 새 세션을 만들지 않는다.
        // (재개 왕복이 실패해도 새 세션을 대신 만들지 않는다 — 다음 넛지 주기가 다시 판정하고, 그때는
        //  30분 창이 이미 닫혔을 수 있어 정상적으로 새 세션이 열린다. 예외 하나(0.4.9): 서버의 그 행이 사람이 끝낸 근무로
        //  드러나면(폰 [근무 종료] — 사유 없음) 스토어가 그 Task 안에서 이 아래 줄과 같은 새 근무(start)를 연다.)
        if store.resumeRecentlyClosedSession() != nil { return }
        store.start()
    }

    // MARK: - 때리면 아파하기 · 드래그 이동 · 클릭 통과 토글 (A1)

    /// 전역 mouseMoved 모니터를 켠다(패널 표시 중에만). 핸들러는 Task 를 만들지 않고 MainActor.assumeIsolated 로
    /// 동기 처리해 60Hz churn 을 피한다(전역 모니터 콜백은 메인 런루프에서 온다).
    private func installMouseMoveMonitor() {
        guard mouseMoveMonitor == nil else { return }
        panel.acceptsMouseMovedEvents = true
        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateHitThrough(at: NSEvent.mouseLocation)
            }
        }
        // ★ 우리 앱이 **활성**인 동안의 유일한 입구. 전역 모니터는 그 구간에 한 건도 받지 못한다(실측 수치는
        //   localMouseMoveMonitor 선언부 주석). 이 앱은 LSUIElement 라 평소엔 비활성이지만, 설정 창은
        //   `NSApp.activate()` 로 **명시적으로 활성화**하고(CheckSettingsWindow) 활성 상태는 **창을 닫아도
        //   풀리지 않는다** — 같은 머신 실측: accessory 앱이 창을 닫은 뒤에도 isActive=true 가 유지됐고,
        //   사용자가 다른 앱을 클릭한 순간에야 전역 모니터가 다시 이벤트를 받았다. 즉 이 줄이 없으면
        //   "설정을 한 번 열었더니 그 뒤로 캐릭터가 안 움직인다"가 되고, 근무 종료·재시작으로도 안 풀린다
        //   (그 경로는 전역 모니터를 다시 달 뿐이고, 그 모니터가 침묵 중이다).
        //   반환한 이벤트는 손대지 않고 그대로 흘린다 — 우리는 관찰만 한다.
        localMouseMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            MainActor.assumeIsolated {
                self?.updateHitThrough(at: NSEvent.mouseLocation)
            }
            return event
        }
    }

    /// mouseMoved 모니터(전역·로컬)를 끄고, 드래그 상태와 클릭 통과를 초기 상태(통과)로 되돌린다(숨김 중 유실 대비).
    private func removeMouseMoveMonitor() {
        if let mouseMoveMonitor {
            NSEvent.removeMonitor(mouseMoveMonitor)
        }
        mouseMoveMonitor = nil
        if let localMouseMoveMonitor {
            NSEvent.removeMonitor(localMouseMoveMonitor)
        }
        localMouseMoveMonitor = nil
        isDragCandidate = false
        didDrag = false
        // 숨김/리셋 시 정면 복귀(드래그 중 숨겨져 mouseUp 이 유실돼도 방향이 남지 않게).
        engine.setDragFacing(0)
        facingHysteresis.reset()
        // 숨김 중엔 커서를 볼 수 없다 — 다시 뜰 때 캡슐이 켜진 채 남지 않게(decl-18).
        engine.setPointerOverCharacter(false)
        setIgnoresMouseEvents(true)
    }

    /// 커서(스크린 좌표)가 몸체 위면 클릭 통과를 해제(우리 창이 클릭을 받음), 아니면 통과로 되돌린다.
    /// 드래그 중(isDragCandidate)에는 토글하지 않는다(드래그 이벤트 수신이 끊기지 않게).
    ///
    /// (테스트 진입점이라 internal 이다 — 격발 중 이 문을 두드려도 값이 안 흔들린다는 U3 못 박기를
    ///  헤드리스로 실증하려면 밖에서 부를 수 있어야 한다.)
    func updateHitThrough(at screenPoint: NSPoint) {
        guard shouldBeVisible else { return }
        // ★ 사용자가 캐릭터 근처에서 마우스를 움직이는 **바로 그 순간** 굳은 문을 스스로 연다. 아래 셋은
        //   전부 "열려 있어야 정상인데 닫힌 채 남을 수 있는" 값이고, 닫힌 채 남으면 증상이 똑같다 —
        //   캐릭터가 클릭도 드래그도 안 먹는다. 태스크가 전부 죽은 세계에서도 이 경로는 살아 있다.
        recoverStuckInputGates()
        guard !isDragCandidate else { return }
        let over = isBodyAtScreenPointFresh(screenPoint)
        // 근무 시간 캡슐은 몸 위에 커서가 있을 때만 보인다(맥 셋째 판 decl-18) — 클릭 통과와 같은 판정 하나를 쓴다.
        engine.setPointerOverCharacter(over)
        setIgnoresMouseEvents(!over)
    }

    /// 마우스가 우리 문을 두드릴 때마다 도는 자가 복구. **여기서 고치는 것은 전부 '값이 굳은 상태'다.**
    ///
    /// 이 파일의 입력 경로는 사슬 하나다: 마우스 이동 → updateHitThrough → `ignoresMouseEvents=false`
    /// → 패널이 클릭을 받음 → handleMouseDown. 사슬 앞쪽 값이 하나라도 굳으면 뒤는 전부 죽는데,
    /// 그 굳음을 풀어 줄 사람이 지금까지 **다음 울트라뿐**이었다(실사용 신고: "울트라 맞고 나서 풀렸다").
    /// 근무 종료·재시작은 이 값들을 건드리지 않으므로 사용자가 스스로 할 수 있는 일이 없었다.
    ///
    /// `now` 는 테스트 주입점이다(시각 판정을 벽시계에서 떼어 낸다).
    func recoverStuckInputGates(now: Date = Date()) {
        // ① 상한을 넘긴 격발. 정상 타이머·워치독이 **둘 다** 죽은 세계(취소 유실·스케줄 유실·앱 정지)에서도
        //    사용자가 캐릭터를 만지는 순간 여기서 걷힌다. 마감 전에는 절대 걷지 않는다 — 5초 격발은
        //    가려야 하고, 격발 중 드래그를 허용하면 화면만 한 패널이 끌려가 saveOffset 이 전체화면 기준
        //    오프셋을 영속해 사용자가 캐릭터를 두었던 자리가 영영 날아간다.
        if isUltraActive, let deadline = ultraDeadline, now >= deadline {
            endUltraTakeover()
        }
        // ② 주인 없는 못 박기. 못 박기는 격발만 걸고 endUltraTakeover 만 푸는데, 그 짝이 어떤 이유로든
        //    어긋나면 `setIgnoresMouseEvents` 가 인자를 통째로 무시해 히트-스루가 영구 정지한다.
        if pinnedIgnoresMouseEvents != nil, !isUltraActive {
            pinIgnoresMouseEvents(nil)
        }
        // ③ 주인 없는 드래그 후보. mouseUp 은 유실될 수 있고(다른 Space·앱 전환·창 유실 — 이 파일이
        //    여러 곳에서 이미 그 전제를 적어 두었다), 유실되면 `isDragCandidate` 가 true 로 남아
        //    **updateHitThrough 자신이 위에서 막힌다** = 통과값이 굳는다. 버튼이 실제로 눌려 있지 않다면
        //    그 후보는 유령이다(진짜 드래그 중에는 pressedMouseButtons 의 0번 비트가 서 있다).
        if isDragCandidate, NSEvent.pressedMouseButtons & 1 == 0 {
            isDragCandidate = false
            didDrag = false
            engine.setDragFacing(0)
            facingHysteresis.reset()
        }
    }

    /// 몸체 판정을 묻되, **패널 크기가 달라졌으면 엔진의 투영 캐시를 먼저 버린다.**
    ///
    /// 엔진 캐시는 "카메라·모델이 고정이라 패널 위치와 무관"하다는 전제로 사는데 그 전제는 **크기**에는
    /// 성립하지 않는다 — 투영은 뷰 크기로 하기 때문이다. 울트라가 그 크기를 화면만 하게 바꿨다 되돌리므로,
    /// 큰 뷰에서 계산된 rect 가 작은 뷰에 남으면 프리체크가 **영영** 탈락한다(같은 머신 실측: 926 정사각에서
    /// 캐시를 채운 뒤 140×170 으로 줄이면 캐릭터 정중앙조차 몸체가 아니라고 답한다 → 클릭·드래그 전멸,
    /// 다음 울트라가 캐시를 버릴 때까지 복구 불가 = 신고된 증상과 같다).
    /// 크기를 기억해 두고 달라졌을 때만 버리므로 평시 비용은 NSSize 비교 한 번이다.
    private func isBodyAtScreenPointFresh(_ screenPoint: NSPoint) -> Bool {
        let size = panel.frame.size
        if bodyHitCacheSize != size {
            engine.invalidateBodyHitCache()
            bodyHitCacheSize = size
        }
        return engine.isBodyAtScreenPoint(screenPoint)
    }

    /// 커서가 호스팅 뷰(패널) 밖으로 나갔을 때: 통과로 되돌린다(이후엔 전역 모니터가 다시 감지). 드래그 중엔 유지.
    func restorePassThroughAfterExit() {
        guard !isDragCandidate else { return }
        engine.setPointerOverCharacter(false)
        setIgnoresMouseEvents(true)
    }

    /// 클릭 통과 여부를 == 가드로만 바꾼다(불필요한 창 속성 변경 churn 방지).
    ///
    /// **못 박기(pin)가 걸려 있으면 인자를 무시한다.** 울트라 격발 5초 동안은 클릭을 우리가 먹어야
    /// 화면이 실제로 막히는데(U3), 히트-스루 기계는 커서가 몸체 밖으로 나가는 순간 통과로 되돌리려 든다 —
    /// 화면을 덮은 거대 몸체에서는 그 판정이 프레임마다 뒤집혀 "막다 말다" 하는 최악이 된다.
    private func setIgnoresMouseEvents(_ ignore: Bool) {
        let value = pinnedIgnoresMouseEvents ?? ignore
        if panel.ignoresMouseEvents != value {
            panel.ignoresMouseEvents = value
        }
    }

    /// 클릭 통과 값을 못 박고 즉시 적용한다(nil 이면 못 박기 해제 — 이후 평소 토글로 돌아간다).
    private func pinIgnoresMouseEvents(_ value: Bool?) {
        pinnedIgnoresMouseEvents = value
        if let value, panel.ignoresMouseEvents != value {
            panel.ignoresMouseEvents = value
        }
    }

    /// 클릭/드래그 판정의 이중 안전 가드. 뷰가 attach 된 실사용에선 몸체(지오메트리) 위인지로 강화하고,
    /// 뷰 미부착(헤드리스 테스트)에선 패널 프레임 안인지로 폴백한다. 로컬 이벤트 경로라 사실상 몸체에서만 온다.
    ///
    /// 울트라 격발 중에는 항상 거짓이다. 격발은 클릭 통과를 못 박으므로(ignoresMouseEvents=true) 애초에
    /// 이벤트가 오지 않지만, 로컬 이벤트 경로가 한 프레임 먼저 도착하는 경우까지 막아 드래그 후보가
    /// 서지 않게 한다 — 화면만 한 패널이 드래그되면 saveOffset 이 전체화면 기준 오프셋을 영속해
    /// 사용자가 캐릭터를 두었던 자리가 영영 날아간다.
    private func withinBody(_ screenPoint: NSPoint) -> Bool {
        if isUltraActive { return false }
        // 도착 알림 말풍선은 **몸체 밖**(머리 위)이라 지오메트리 판정에 걸리지 않는다. 열 곳이 배선돼 있고
        // 지금 그 말풍선이 떠 있을 때만 그 사각형을 몸체로 쳐 준다 — 그래야 패널이 클릭 통과를 풀고
        // (updateHitThrough → ignoresMouseEvents=false) 그 클릭이 우리에게 온다.
        // **배선 전(onOpenMessages == nil)에는 언제나 nil 이라 지금 동작은 한 톨도 달라지지 않는다.**
        if let rect = messageArrivalBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 오목 대결 신청 말풍선(v0.3.27)도 같은 이유로 몸체로 쳐 준다(열 곳이 배선돼 있고 그 말풍선이 떠 있을 때만).
        if let rect = gomokuInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 체스 말풍선(v0.3.44)도 같은 이유로 몸체로 쳐 준다.
        if let rect = chessInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 테트리스 말풍선(v0.3.60)도 같은 이유로 몸체로 쳐 준다.
        if let rect = tetrisInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 아잉 큐브 말풍선(v0.3.69)도 같은 이유로 몸체로 쳐 준다.
        if let rect = rummyInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 아잉 뒤집기 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = reversiInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 아잉 마작 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = mahjongInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 1:1 길건너 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = crossyDuelInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 1:1 알까기 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = alkkagiInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 아잉 윷놀이 초대 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = yutInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 아잉 줄다리기 신청 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = tugInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 언덕 드라이브 1:1 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = hillDuelBubbleScreenRect(), rect.contains(screenPoint) { return true }
        // 박치기 축구 1:1 말풍선도 같은 이유로 몸체로 쳐 준다.
        if let rect = bumpSoccerBubbleScreenRect(), rect.contains(screenPoint) { return true }
        return engine.hasAttachedView
            ? isBodyAtScreenPointFresh(screenPoint)
            : panel.frame.contains(screenPoint)
    }

    /// 알림 말풍선 클릭 배선점 — 누르면 메시지 창이 열린다. **그 창이 아직 없어 지금은 언제나 nil 이고**,
    /// nil 인 동안은 말풍선에 화살표도 안 붙고 클릭 자리도 생기지 않는다. 배선은 통합 담당이 한다.
    /// (엔진에 두는 이유: 말풍선을 그리는 뷰와 클릭을 받는 컨트롤러가 **같은 값 하나**를 봐야
    ///  "화살표는 있는데 눌러도 아무 일이 없다"가 생기지 않는다.)
    var onOpenMessages: (() -> Void)? {
        get { engine.onOpenMessages }
        set { engine.onOpenMessages = newValue }
    }

    /// 지금 **누를 수 있는** 도착 알림 말풍선이 떠 있으면 그 화면 사각형, 아니면 nil.
    ///
    /// 셋을 모두 만족해야 한다: 열 곳이 배선돼 있고(nil 이면 누를 자리를 만들지 않는다),
    /// 격발 중이 아니고(전체화면 울트라가 이기는 것이 기존 우선순위다), 지금 떠 있는 문구가 알림형이다.
    /// 캐릭터를 꺼 둔 사용자에게는 애초에 이 경로가 오지 않는다 — `handleClick` 이 `shouldBeVisible` 을 먼저 본다.
    func messageArrivalBubbleScreenRect() -> NSRect? {
        guard engine.onOpenMessages != nil, !isUltraActive else { return nil }
        guard let text = engine.greetingText, OverlayMessageBubble.isArrival(text) else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 좌클릭 다운: 표시 중이고 몸체 위면 드래그 후보로 삼는다(리액션은 아직 발화하지 않고 업 시점에 판정).
    ///
    /// 격발 중에는 아예 받지 않는다. 받으면 화면만 한 패널이 드래그 후보가 되어 마우스를 따라 움직이고,
    /// 업 시점의 saveOffset 이 **전체화면 프레임 기준 오프셋**을 영속해 사용자가 캐릭터를 두었던 자리가
    /// 영영 날아간다. 클릭은 패널이 먹되(막는 게 목적) 아무 일도 일어나지 않는 것이 맞다.
    func handleMouseDown(at location: NSPoint) {
        // 굳은 문은 여기서도 먼저 연다 — 이 이벤트가 그 문을 통과해 들어왔더라도(패널이 클릭을 받는 상태),
        // 상한을 넘긴 격발이 남아 있으면 아래 `!isUltraActive` 가드가 이 클릭을 통째로 버린다.
        recoverStuckInputGates()
        if handlePeekBubbleClick(at: location) { return }
        guard shouldBeVisible, !isUltraActive, withinBody(location) else { return }
        isDragCandidate = true
        didDrag = false
        dragAnchor = location
        originAtDragStart = panel.frame.origin
        // 새 제스처는 정면에서 시작(전역 up 유실로 직전 방향이 남아 있어도 초기화). 기준점을 다운 지점으로 잡는다.
        engine.setDragFacing(0)
        facingHysteresis.begin(at: location.x)
    }

    /// 좌클릭 드래그: 후보일 때 이동량을 반영한다. 임계를 넘기면 이동 확정(didDrag)하고 패널을 따라 옮긴다
    /// (클램프로 화면 밖 이탈은 막는다).
    func handleMouseDragged(at location: NSPoint) {
        guard isDragCandidate else { return }
        let delta = NSPoint(x: location.x - dragAnchor.x, y: location.y - dragAnchor.y)
        if !didDrag, hypot(delta.x, delta.y) > Self.dragThreshold {
            didDrag = true
        }
        guard didDrag else { return }
        let proposed = NSPoint(x: originAtDragStart.x + delta.x, y: originAtDragStart.y + delta.y)
        let visible = currentVisibleFrame(near: location)
        // 걷기 판정의 근거는 **패널이 실제로 옮겨졌는가**다(마우스가 움직였는가가 아니다). 화면 가장자리에
        // 닿아 클램프되면 커서는 계속 가는데 캐릭터는 제자리다 — 그때 다리만 움직이면 미끄러지는 것으로 보인다.
        let originBefore = panel.frame.origin
        panel.setFrameOrigin(Self.clampedOrigin(proposed, panelSize: Self.panelSize, in: visible))
        let moved = panel.frame.origin != originBefore
        // 보드가 열려 있으면 캐릭터를 따라온다. 이 한 줄이 없으면 캐릭터만 움직이고 보드는 옛 자리에 남는다
        // (실사용 신고). 60Hz 경로라 Task 를 만들지 않고 프레임만 넘긴다 — 받는 쪽도 setFrame 1회로 끝낸다.
        // 화면 찾기(NSScreen 순회)는 바로 위에서 이미 한 번 했으므로 그 값을 그대로 넘겨 재탐색을 없앤다.
        //
        // **닫혀 있으면 아예 부르지 않는다.** 받는 쪽이 어차피 조기 반환하니 결과는 같지만, 이 경로는
        // 프레임마다 돌고 배선은 프레임 통지마다 '보드 쪽 바라보기'를 다시 계산한다 — 보드가 닫혀 있으면
        // 그게 매 프레임 setDragFacing(0) 이라, 바로 아래 드래그 방향(±1)과 번갈아 쓰이며 == 가드를 무력화하고
        // facing 노드에 프레임당 두 번의 헛 회전을 남긴다(값은 마지막 것이라 보이는 결과만 우연히 맞다).
        if isBoardOpen?() == true {
            onCharacterFrameChanged?(panel.frame, visible)
        }
        // 드래그 확정 후, 수평 이동 방향(히스테리시스)을 캐릭터가 바라보게 한다.
        // ★ 위 통지보다 **뒤**여야 한다 — 드래그 중에는 '가는 방향'을 보는 것이 기존 계약이고(보드는 어차피
        //   따라붙어 있다), 통지가 계산한 '보드 쪽'은 여기서 덮인다. 놓는 순간 handleMouseUp 의 마지막
        //   통지가 방향을 다시 보드 쪽으로 돌려놓는다. **순서는 그대로 두었다**(위 통지 → 여기).
        //
        // `moving:` 이 스프라이트 걷기를 켠다(사용자: "걷기 필요해"). 이동 중이면 옆모습 걷기, 방향만 잡고
        // 멈추면 옆모습 idle — 멈춤은 엔진의 틱 루프가 스탬프로 판정한다(드래그 이벤트는 멈추면 안 온다).
        // 보드가 열려 있을 때도 그대로다: 방향은 위 통지가 계산한 '보드 쪽'을 이 줄이 덮는다는 기존 계약이
        // 걷기에도 똑같이 적용된다(끌고 가는 동안에는 가는 방향으로 걷는다).
        engine.setDragFacing(facingHysteresis.update(x: location.x), moving: moved)
    }

    /// 좌클릭 업: 드래그 후보를 종료한다. 이동이 없었으면(클릭) 기존 handleClick 판정, 이동이 있었으면
    /// 위치만 옮기고 우상단 오프셋으로 영속한다.
    func handleMouseUp(at location: NSPoint) {
        guard isDragCandidate else { return }
        isDragCandidate = false
        // ★ 걷기는 **여기서 무조건** 멈춘다. 아래 정면 복귀에는 보드 계약(열려 있으면 방향은 보드 쪽이 정한다)이
        //   걸려 있지만, **걷기에는 그 계약이 없다** — 손을 뗀 캐릭터가 계속 걷는 것은 어느 경우에도 틀렸다.
        //   방향은 건드리지 않으므로 아래 순서(보드 통지 → 정면 복귀 판정)는 그대로다.
        engine.setWalking(false)
        if didDrag {
            saveOffset()
            // 놓은 자리로 보드를 최종 정렬한다. **위치는 마지막 dragged 통지와 같은 값이라 중복이지만,
            // 이 호출의 진짜 목적은 방향이다** — 드래그 중에는 위 handleMouseDragged 가 '가는 방향'으로
            // facing 을 덮어써 왔으므로, 손을 뗀 지금 다시 '보드 쪽'으로 돌려놓을 사람이 여기밖에 없다.
            // (보드가 좌↔우로 뒤집히는 드래그에서 특히 중요하다 — 뒤집힌 뒤의 방향은 여기서만 결정된다.)
            if isBoardOpen?() == true {
                let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
                onCharacterFrameChanged?(panel.frame, currentVisibleFrame(near: center))
            }
        } else {
            handleClick(at: location)
        }
        didDrag = false
        facingHysteresis.reset()
        // ★ 정면 복귀는 **보드가 닫혀 있을 때만**이다. 이 줄이 무조건 돌던 시절, 클릭으로 보드를 연
        //   바로 그 순간(handleClick 안에서 보드 쪽을 바라보게 해 놓았는데) 여기서 즉시 0 으로 되돌려
        //   "보드 쪽을 본다"가 한 프레임도 못 보고 사라졌다(실사용 신고). 보드가 열려 있으면 방향은
        //   보드를 띄운 쪽(앱 배선)이 정하므로 여기서 손대지 않는다.
        if !(isBoardOpen?() ?? false) {
            engine.setDragFacing(0)
        }
    }

    // MARK: 근무 밖 메시지 말풍선 누르기(맥 셋째 판 §3 · 둘째 판 h6 acct-3)
    //
    // 근무 밖 peek 는 '마우스를 받지 않는 알림'이라 말풍선에 '›'가 있어도 눌리지 않았다. peek 8초 동안만 말풍선 자리에서 클릭 통과를
    // 풀어(몸체 · 다른 자리는 그대로 통과) 그 클릭을 근무 중과 같은 길(`onOpenMessages`)로 보낸다. 콕 · 업데이트 · 근무 시작 말풍선은 그대로다.

    /// peek 가 섰다 — 말풍선 자리 위 마우스를 지켜본다(정상 표시 중이면 정상 경로의 모니터가 맡는다).
    private func armPeekBubbleClicks() {
        guard !shouldBeVisible, peekBubbleMonitors.isEmpty, engine.onOpenMessages != nil else { return }
        panel.acceptsMouseMovedEvents = true
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePeekBubbleHitThrough(at: NSEvent.mouseLocation) }
        }) {
            peekBubbleMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updatePeekBubbleHitThrough(at: NSEvent.mouseLocation) }
            return event
        }) {
            peekBubbleMonitors.append(local)
        }
    }

    /// peek 가 끝났다(8초 · 근무 상태 바뀜) — 모니터를 걷고, 숨김 중이면 다시 클릭 통과로.
    private func disarmPeekBubbleClicks() {
        for monitor in peekBubbleMonitors { NSEvent.removeMonitor(monitor) }
        peekBubbleMonitors.removeAll()
        if !shouldBeVisible { setIgnoresMouseEvents(true) }
    }

    /// 근무 밖 peek 중 커서가 메시지 말풍선 위면 클릭을 받고, 아니면 통과(시험 진입점이라 internal).
    func updatePeekBubbleHitThrough(at screenPoint: NSPoint) {
        guard !shouldBeVisible, isPeekArmed else { return }
        setIgnoresMouseEvents(!(messageArrivalBubbleScreenRect()?.contains(screenPoint) ?? false))
    }

    /// 근무 밖 peek 중 메시지 말풍선 위 클릭이면 그 대화를 연다. 열었으면 참(다른 클릭 판정은 하지 않는다).
    @discardableResult
    func handlePeekBubbleClick(at location: NSPoint) -> Bool {
        guard !shouldBeVisible, isPeekArmed, !isUltraActive,
              let rect = messageArrivalBubbleScreenRect(), rect.contains(location) else { return false }
        engine.onOpenMessages?()
        return true
    }

    /// 클릭 좌표가 몸체 위면 리액션을 요청한다(좌표 주입 가능 — 테스트용).
    /// 자는 중이면 hit 대신 wake(화들짝 + "깜빡 졸았다!")로 깨우고, 아니면 평소처럼 아파하기(hit).
    func handleClick(at location: NSPoint) {
        // 격발 중 클릭은 삼킨다(조기 해제도, 때리기도 없다 — 막는 게 목적인데 첫 클릭에 사라지면 의미가 없다).
        guard shouldBeVisible, !isUltraActive, withinBody(location) else { return }
        // 도착 알림 말풍선 위 클릭은 **메시지 창 열기**다. 아파하기·보드보다 먼저 본다 — 이 클릭의 뜻은
        // 하나뿐이어야 하고(말풍선을 눌렀는데 캐릭터가 "아얏!" 하면 무엇을 한 건지 알 수 없다),
        // 말풍선은 몇 초만 떠 있으므로 그 짧은 창에서는 알림이 이긴다.
        // 오목 대결 신청 말풍선(v0.3.27)도 같은 규약이다 — 누르면 **그 대국**의 대결 창. 아파하기·보드보다 먼저 본다.
        if let rect = gomokuInviteBubbleScreenRect(), rect.contains(location), let matchID = gomokuBubbleMatchID() {
            onOpenGomoku?(matchID)
            return
        }
        if let rect = chessInviteBubbleScreenRect(), rect.contains(location), let matchID = chessBubbleMatchID() {
            onOpenChess?(matchID)
            return
        }
        if let rect = tetrisInviteBubbleScreenRect(), rect.contains(location), let matchID = tetrisBubbleMatchID() {
            onOpenTetrisDuel?(matchID)
            return
        }
        if let rect = rummyInviteBubbleScreenRect(), rect.contains(location), let target = rummyBubbleTarget() {
            onOpenRummy?(target.matchID)
            return
        }
        if let rect = reversiInviteBubbleScreenRect(), rect.contains(location), let matchID = reversiBubbleMatchID() {
            onOpenReversi?(matchID)
            return
        }
        if let rect = mahjongInviteBubbleScreenRect(), rect.contains(location), let matchID = mahjongBubbleMatchID() {
            onOpenMahjong?(matchID)
            return
        }
        if let rect = crossyDuelInviteBubbleScreenRect(), rect.contains(location), let matchID = crossyDuelBubbleMatchID() {
            onOpenCrossyDuel?(matchID)
            return
        }
        if let rect = alkkagiInviteBubbleScreenRect(), rect.contains(location), let matchID = alkkagiBubbleMatchID() {
            onOpenAlkkagi?(matchID)
            return
        }
        if let rect = yutInviteBubbleScreenRect(), rect.contains(location), let matchID = yutBubbleMatchID() {
            onOpenYut?(matchID)
            return
        }
        if let rect = tugInviteBubbleScreenRect(), rect.contains(location), let matchID = tugBubbleMatchID() {
            onOpenTug?(matchID)
            return
        }
        if let rect = hillDuelBubbleScreenRect(), rect.contains(location), let matchID = hillDuelBubbleMatchID() {
            onOpenHillDuel?(matchID)
            return
        }
        if let rect = bumpSoccerBubbleScreenRect(), rect.contains(location), let matchID = bumpSoccerBubbleMatchID() {
            onOpenBumpSoccer?(matchID)
            return
        }
        if let rect = tankDuelBubbleScreenRect(), rect.contains(location), let matchID = tankDuelBubbleMatchID() {
            onOpenTankDuel?(matchID)
            return
        }
        if let rect = messageArrivalBubbleScreenRect(), rect.contains(location) {
            engine.onOpenMessages?()
            return
        }
        if engine.state == .sleeping {
            // 자는 애를 깨우는 건 그 자체로 완결된 상호작용이다. 깨우면서 보드까지 열면 두 연출이 겹치고,
            // 사용자는 "깨우려던 것"과 "열려던 것" 중 무엇을 한 건지 알 수 없다. 다음 클릭이 보드를 연다.
            engine.request(.wake)
            return
        }
        // 할 일 기능을 켠 사람에게 클릭은 **보드 여닫기**이고, 끈 사람에게는 예전 그대로 **아파하기**다.
        // 한 클릭에 두 뜻을 담으면 움찔과 '보드 쪽 돌아보기'가 같은 0.5초 안에서 부딪친다 —
        // 설정으로 가르면 각자에게 클릭의 뜻은 언제나 하나뿐이라 헷갈릴 여지가 없다.
        if onCharacterTapped?() == true { return }
        engine.request(.hit)
    }

    // MARK: - 밤샘 졸기 스케줄러

    private func startDrowsyScheduler() {
        guard drowsyTask == nil else { return }
        drowsyTask = Task { @MainActor [weak self] in
            var rng = SystemRandomNumberGenerator()
            while !Task.isCancelled {
                let interval = DrowsyWindow.nextInterval(using: &rng)
                // 졸기 진입은 정밀할 필요가 없으므로 tolerance 를 둬 타이머 coalescing(전력 절감)을 허용한다.
                try? await Task.sleep(for: .seconds(interval), tolerance: .seconds(10))
                guard let self, !Task.isCancelled else { return }
                // 업데이트 감지 편승: 서버 감시(UpdateCheckStore)가 채워 둔 공유 상태를 읽어, 표시 중 새 버전이면
                // 버전당 1회 말풍선을 띄운다(여기서는 네트워크를 치지 않는다). 새 버전을 안 **그 순간**의 말풍선은
                // onNewVersionAvailable 이 따로 시도한다 — 이 tick 은 그때 캐릭터가 안 보였던 경우를 줍는 그물이다.
                // 이번 tick 에 업데이트 말풍선을 띄웠으면 졸기는 건너뛴다(말풍선 채널 충돌 방지).
                if self.showUpdateBubbleIfNeeded() { continue }
                // 판정은 아래 프로퍼티 하나로 모은다 — 40~80분마다 한 번 도는 루프 안에 조건을 묻어 두면
                // 그 조건이 맞는지 아무도 검증할 수 없다(테스트가 그 루프를 기다릴 수 없으므로).
                guard self.canEnterDrowsy else { continue }
                self.engine.request(.drowsy)
            }
        }
    }

    /// 지금 졸아도 되는가(헤드리스 검증 지점). 조건은 셋이다:
    ///  · 표시 중(근무중 + 캐릭터 켬) — 안 보이는데 자는 건 의미가 없다,
    ///  · 다른 리액션이 없다 — 연출 도중 잠들면 그 연출이 끊긴다,
    ///  · **보드가 닫혀 있다** — 할 일을 보며 생각하는 동안 눈을 감으면 "얘 죽었나"로 읽힌다.
    ///  · **렌더가 정지돼 있지 않다**(v0.2.38) — 화면 슬립·잠금 중의 졸기는 💤 파티클로 정지를 무효화한다(엔진도 거부한다).
    var canEnterDrowsy: Bool {
        shouldBeVisible && engine.state == .idle && !(isBoardOpen?() ?? false) && !engine.renderSuspended
    }

    private func stopDrowsyScheduler() {
        drowsyTask?.cancel()
        drowsyTask = nil
    }

    // MARK: - 깜빡임 스케줄러

    /// 표시 중일 때만 3~7초마다 한 번 깜빡인다. 엔진이 idle 이 아니면(자는 중·리액션 중) 스스로 물러나므로
    /// 여기서는 표시/격발 여부만 본다. tolerance 를 크게 둬 타이머 coalescing(전력 절감)을 허용한다 —
    /// 깜빡임은 정확한 시각이 의미 없는 앰비언트 연출이다.
    ///
    /// 렌더 정지 안전밸브(`reconcileStaleRenderSuspension`)도 이 tick 에 얹는다: 표시 중에만 도는 유일한 짧은 주기
    /// 루프라(졸기는 40~80분) 해제 노티가 유실돼도 최대 한 주기(≤7초) 뒤 재개된다. 사유가 없을 땐 비용 0 이다.
    private func startBlinkScheduler() {
        guard blinkTask == nil else { return }
        blinkTask = Task { @MainActor [weak self] in
            var rng = SystemRandomNumberGenerator()
            while !Task.isCancelled {
                let interval = Double.random(in: CheckOverlayController.blinkIntervalRange, using: &rng)
                // 수면 동안 self 를 붙들지 않는다(주입 클로저만 꺼내 쓴다).
                guard let sleep = self?.blinkSleep else { return }
                await sleep(interval)
                guard let self, !Task.isCancelled else { return }
                self.reconcileStaleRenderSuspension()
                // Space 소속 안전망: 사건(Space 전환·표시·해제) 노티를 놓쳐도 이 주기에 잡힌다. 연속 놓침 수를 공유한다.
                self.runSpaceCheck(event: .blinkTick)
                // 전체화면 격발 중엔 깜빡이지 않는다 — 5초 연출의 표정을 건드리지 않는다.
                guard self.shouldBeVisible, !self.isUltraActive else { continue }
                self.engine.blink()
            }
        }
    }

    private func stopBlinkScheduler() {
        blinkTask?.cancel()
        blinkTask = nil
    }

    // MARK: - 업데이트 넛지 말풍선 (버전당 1회)

    /// 표시 중(근무중)·idle 이고, 감지된 새 버전에 대해 아직 말풍선을 안 띄웠으면 1회 띄우고 true 를 돌려준다.
    /// 조건 미충족이면 false(졸기 등 다음 로직으로 진행). shouldShowBubble 은 영속 기록으로 버전당 1회를 보장한다.
    @discardableResult
    func showUpdateBubbleIfNeeded() -> Bool {
        guard let updateCheck, shouldBeVisible, engine.state == .idle else { return false }
        guard updateCheck.shouldShowBubble() else { return false }
        updateCheck.markBubbleShown()
        engine.showBubble(Self.updateBubbleText, seconds: Self.updateBubbleSeconds)
        return true
    }

    // MARK: - 콕찌르기 수신(움찔 + 말풍선, 숨김 시 peek)

    /// 수신 찔림 배치를 하나의 말풍선 문구로 조합한다(순수 함수 — 테스트 가능). 1명이면 "…님이 콕 찔렀어요!",
    /// 2명 이상이면 "<첫이름>님 외 N명이 콕 찔렀어요!"(중복 이름은 유지, 첫 번째는 배치 순서 첫 이름).
    nonisolated static func pokeBubbleText(names: [String]) -> String {
        guard let first = names.first else { return "" }
        if names.count == 1 {
            return "\(first)님이 콕 찔렀어요!"
        }
        return "\(first)님 외 \(names.count - 1)명이 콕 찔렀어요!"
    }

    /// 스토어가 신선도 필터를 끝내 전달한 수신 찔림 배치를 표시한다(배치당 움찔 1회 + 말풍선 1개).
    /// 표시 중이면 즉시 움찔, 숨김이면 peek(잠깐 나타났다 사라짐 — 캐릭터 표시를 꺼 뒀어도 동일).
    func handleReceivedPokes(_ pokes: [ReceivedPoke]) {
        guard !pokes.isEmpty else { return } // 빈 배치 무시.
        // 같은 폴링에 울트라가 2건 와도 격발은 1회다 — 첫 울트라가 배치 전체를 대표한다.
        // 캐릭터 표시를 꺼 뒀어도 전체화면 격발은 그대로 재생한다(사용자 결정: 강등하지 않는다).
        if let ultra = pokes.first(where: { $0.kind == .ultra }) {
            // ⑥ 찌른 사람의 **착용 캐릭터**가 화면을 덮친다(사용자 확정: "나 로 가자"). 이름과 같은 자리에서
            //    같은 찔림의 캐릭터 ID 를 읽는다 — 둘이 다른 찔림에서 오면 "A 님의 울트라"인데 B 가 나온다.
            beginUltraTakeover(
                text: Self.ultraBubbleText(name: ultra.fromName, otherCount: pokes.count - 1),
                characterID: ultra.fromCharacterID
            )
            return
        }
        // 격발 중 도착한 일반 찔림은 여기서 삼킨다. 전체화면 발광 위에 작은 움찔·다른 말풍선을 겹치면
        // 화면만 어지럽고, 엔진도 우선순위(4 > 3)로 어차피 거부한다 — 상태를 흔들기 전에 먼저 막는다.
        if isUltraActive { return }
        let text = Self.pokeBubbleText(names: pokes.map { $0.fromName })
        if shouldBeVisible && panel.isVisible {
            // 정상 표시 중: 움찔+말풍선만(정상 경로가 창 수명을 소유). request 는 진행 중 찌름을 인터럽트해 갱신한다.
            engine.request(.poked(bubbleText: text))
        } else {
            beginPeek(.poked(bubbleText: text))
        }
    }

    // MARK: - 미션 보상 통지(울트라 충전) — 서버가 이미 재화를 올린 뒤라 되돌릴 수 없다
    //
    // 스토어가 `ultra_wallet_sync` 응답에서 grantedNow 를 보고 부른다. 이 경로가 침묵하면 사용자는
    // 잔량이 늘었다는 사실을 **패널을 열기 전까지** 모른다(배지는 콕찌르기 화면 · 미션 행과 missionNotice 는 미션 화면 안이다).

    /// 보상 리액션을 지금 화면 상태에 맞는 경로로 흘린다.
    ///
    /// 가드 모양은 `handleReceivedPokes`(:882 / :886)와 **일부러 같다** — 같은 판단을 두 벌로 적으면
    /// 언젠가 한쪽만 바뀐다.
    ///  · **격발 중이면 삼킨다.** 전체화면 발광 위에 작은 움찔·다른 말풍선을 겹치지 않는다. 엔진도
    ///    우선순위(4 > 3)로 어차피 거부하므로, 상태를 흔들기 전에 먼저 막는다.
    ///  · **정상 표시 중이면** 움찔+말풍선만(정상 경로가 창 수명을 소유한다). `panel.isVisible` 까지 보는 이유는
    ///    :886 과 같다 — `shouldBeVisible` 은 의도이지 실제 창이 아니고, 둘이 어긋난 순간(근무 시작 직후
    ///    프레임 전이 중) request 만 하면 아무도 못 보는 곳에서 재생이 소진된다.
    ///  · **그 밖(비근무·캐릭터 표시 꺼짐)이면** peek. 찔림과 **똑같이** 8초만 보여 준다.
    ///
    /// ★ `.goalAchieved`(팀 주간 목표)는 이 경로로 오지 않는다 — 기존 `onReactionTrigger`(:345, shouldBeVisible
    ///   게이트) 그대로다. 그 감지는 근무 여부와 무관한 폴링에서 도는데(WorkTimerStoreSync), 비근무·숨김
    ///   사용자가 남의 달성 때문에 8초 팝업을 맞으면 안 된다. 게이트를 우회할 근거가 있는 것은 `.ultraCharged`
    ///   하나뿐이다(서버가 이미 재화를 올렸고 되돌릴 수 없다). 그래도 이 함수는 종류를 가리지 않는다 —
    ///   무엇을 이 경로로 보낼지는 **스토어의 결정**이고, 여기서 두 번째 화이트리스트를 만들면 그 결정이
    ///   두 파일에 흩어진다.
    func presentReward(_ kind: ReactionKind) {
        if isUltraActive { return }
        if shouldBeVisible && panel.isVisible {
            engine.request(kind)
        } else {
            // 반환값을 버리지 않는다: 거부되면 창을 띄우지 않는 것이 beginPeek 의 계약이다(:946 의 재발 금지).
            beginPeek(kind)
        }
    }

    // MARK: - 3글자 메시지 수신(말풍선 — 찔림과 **같은 채널·같은 peek**)
    //
    // 여기에 새 말풍선 장치는 없다. 문구를 만들어 기존 찔림 경로(`.poked` 리액션 → showBubble, 숨김이면
    // beginPokePeek)에 태우는 것이 전부다. 그래서 지속시간(6초)·페이드·다음 리액션과의 인터럽트 규칙·
    // peek 창(8초)·캐릭터 미-attach 폴백이 전부 찔림과 같은 기계에서 나온다 — 메시지만 따로 어긋날 여지가 없다.

    /// 메시지 말풍선 문구(순수 함수 — 헤드리스로 고정한다). 갈래 판정은 `OverlayMessageBubble` 이 하고
    /// 여기는 **기존 호출부가 쓰는 이름**만 남긴다(문구 규칙을 두 벌로 적으면 언젠가 한쪽만 바뀐다).
    ///
    /// ★ **여기는 글자만 들어가는 자리다**(v0.3.62). 캐릭터는 그림을 그릴 수 없으므로 아잉이 이모티콘 본문은
    ///   이름으로 읽힌다("아잉이 기쁨") — 날것 토큰(`[아잉:기쁨]`)을 그대로 말하면, 팝오버가 닫혀 있는 평시에
    ///   받는 사람이 보는 **유일한** 도착 신호가 대괄호 글자가 된다(팝오버 수신 줄 `PokeMessageReceiptStrip`
    ///   은 팝오버를 연 사람만 본다). 그래서 팝오버와 **같은 한 함수**(`AingStickerText.preview`)를 쓴다.
    ///
    ///   변환을 **호출부가 아니라 여기**에 두는 이유: 호출부에 두면 다음에 생기는 호출부가 빠뜨린다
    ///   (0.3.62 가 정확히 그렇게 갈렸다 — 팝오버 한 줄만 고쳐지고 캐릭터는 날것이었다).
    ///   평범한 본문은 `preview` 가 글자 하나도 바꾸지 않으므로 갈래 판정(폭·줄 수·CJK)은 그대로다.
    ///
    /// ★ 마크다운 기호도 여기서 벗긴다(대표 요청 2026-11-03 ③ — `**굵게**` 가 캐릭터 말풍선에 별표째 뜨지 않게).
    ///   `ChatMarkdown.plainPreview` 가 이모티콘 규칙을 **먼저** 거치고 기호를 벗긴다. 기호 없는 한 줄 본문은
    ///   글자 하나도 안 바뀐다(앞뒤 공백만 걷는다) — 폭 판정이 재는 글자도 화면에 그려지는 그 글자다.
    nonisolated static func messageBubbleText(name: String, body: String) -> String {
        OverlayMessageBubble.form(name: name, body: ChatMarkdown.plainPreview(body)).text
    }

    /// 글자수 기준 자르기 + 말줄임(순수 함수). 세는 단위가 `Character`(확장 자소 클러스터)라 이모지 가족·국기·
    /// 스킨톤이 쪼개지지 않는다 — 보내는 쪽 글자수 판정(`MessageBody.characterCount`)과 같은 눈금이어야
    /// "3글자를 보냈는데 잘려서 온다"가 없다.
    nonisolated static func clippedForBubble(_ text: String, limit: Int) -> String {
        guard limit > 0, text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }

    /// 큐 맨 앞 메시지 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true).
    ///
    /// **못 띄우면 큐를 건드리지 않는 것이 이 함수의 핵심이다.** take_pokes 는 서버에서 원자 소비라 여기서
    /// 흘린 글자는 영영 복구되지 않는다 — 그래서 "덮어쓸까 기다릴까"의 답은 언제나 **기다린다**이고,
    /// 펌프가 tick 마다 다시 물어본다(늦게 뜨는 것은 손실이 아니지만 안 뜨는 것은 손실이다).
    ///
    /// 물러나는 조건 셋(전부 기존 상태를 읽기만 한다 — 새 상태를 만들지 않는다):
    ///  · **울트라 격발 중** — 전체화면 발광 위에 작은 말풍선을 겹치지 않는다(handleReceivedPokes 와 같은 규약).
    ///  · **말풍선이 이미 떠 있다** — 자동 시작 안내(8초)·1등 출근(6초)·업데이트 안내(6초)를 덮지 않는다.
    ///    저 셋은 "왜 이런 일이 일어났는지"를 설명하는 문구라 지워지면 사용자가 상태를 이해할 길이 사라지고,
    ///    업데이트 안내는 **버전당 1회**라 덮어쓰면 그 버전에 대해 영영 안 뜬다. 반대로 메시지는 몇 초 뒤에
    ///    떠도 뜻이 그대로다 — 그래서 양보하는 쪽은 언제나 메시지다.
    ///  · **리액션 재생 중** — 이때 `request(.poked)` 는 동순위(3)에 막혀 거부될 수 있는데, peek 경로는 거부를
    ///    알 수단이 없어(beginPokePeek 이 반환값을 보지 않는다) 창만 떴다 지고 메시지는 소비된 뒤가 된다.
    ///    재생이 끝나길 기다리면 그 창 자체가 없다. (자는 중은 막지 않는다 — `.poked` 가 잠을 깨워 이어서
    ///    움찔+말풍선을 재생하는 것이 엔진의 기존 계약이고, 여기서 막으면 조는 5~10분 동안 메시지가 멎는다.)
    @discardableResult
    func showCurrentMessageBubble() -> Bool {
        guard let message = store.currentMessage else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.messageBubbleText(name: message.fromName, body: message.body)
        if shouldBeVisible && panel.isVisible {
            engine.request(.poked(bubbleText: text))
        } else {
            // 캐릭터를 꺼 둔 사용자·비근무 구간도 찔림과 **똑같이** 8초 peek 로 전달한다. 보낸 쪽은 이미
            // 하루 몫과 쿨타임을 태웠고 서버는 원자 소비를 끝냈으므로, 여기서 강등하면 그 글자는 영영 사라진다.
            //
            // peek 이 거부되면(엔진이 재생 중) **큐를 건드리지 않고 물러난다** — 위 세 가드가 이미 대부분을
            // 막지만, 막는 쪽과 소비하는 쪽이 다른 판정을 쓰면 언젠가 갈린다. 늦게 뜨는 것은 손실이 아니다.
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        store.consumeCurrentMessage()
        return true
    }

    /// 수신 메시지 큐를 한 건씩 말풍선으로 흘리는 펌프를 (없으면) 가동한다. 멱등이다.
    ///
    /// **마지막 1건만 띄우지 않고 큐로 도는 이유**: 찔림은 "누가 불렀다"가 전부라 배치를 한 문장으로 합쳐도
    /// 잃는 게 없지만(pokeBubbleText 의 "외 N명"), 메시지는 보낸 사람이 3글자를 골라 담은 **내용**이라
    /// 덮어쓰면 그 글자가 사라진다. 스토어도 같은 이유로 큐를 세웠고(receivedMessages) 미는 권한을 표시 쪽에
    /// 줬다(consumeCurrentMessage) — 말풍선이 몇 초 떠 있는지 아는 쪽이 여기이기 때문이다. 두 쪽이 갈리면
    /// 한 건이 뜨자마자 밀리거나 조용히 사라진다.
    ///
    /// 큐가 비면 루프가 끝나며 스스로 nil 로 돌아간다 — 메시지 0건인 평시에 남는 태스크는 없다.
    func drainMessagesIfNeeded() {
        guard messageDrainTask == nil, store.currentMessage != nil else { return }
        // 수면은 잠들기 **전에** 꺼내 둔다(armUltraRestore 와 같은 이유 — 자는 동안 컨트롤러를 붙들지 않게).
        let tick = messageBubbleSleep
        messageDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.store.currentMessage != nil else { break }
                self.showCurrentMessageBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            // 마지막 검사와 이 대입 사이에는 await 이 없다 = 메인 액터에서 끼어들 틈이 없다.
            // 그래서 "큐가 비었다고 판단한 뒤 새 메시지가 도착했는데 펌프는 이미 죽어 있다"는 창이 생기지 않는다.
            self?.messageDrainTask = nil
        }
    }

    /// 수신 메시지 큐를 뒤에서 관찰해 **도착만** 감지한다(표시 순서·건수는 큐가 정한다).
    ///
    /// 스토어에 콜백 구멍을 뚫지 않은 것은 스토어 쪽 판단을 그대로 따른 것이다 — 배치를 통째로 던지는
    /// 콜백(`onPokesReceived`)은 "한 번에 한 건" 규약을 우회한다. 큐는 `@Observable` 이라 배선이 값 하나만
    /// 뒤에서 추적할 수 있다(CheckApp 의 TodoDisableWatcher 와 같은 수법).
    ///
    /// **SwiftUI `.onChange` 로 잇지 않은 이유**: 루트 뷰 평가는 패널이 숨겨져 있을 때 보장되지 않는다
    /// (init 의 syncNudgeScheduler 주석 — 같은 종류의 가정이 MenuBarExtra 에서 이미 한 번 틀렸다).
    /// 그런데 캐릭터를 꺼 둔 사용자에게 메시지가 오는 경우가 정확히 그 상황이고, 그 사용자야말로 peek
    /// 하나로만 전달받는다.
    private func armMessageWatch() {
        withObservationTracking {
            _ = store.receivedMessages.count
        } onChange: { [weak self] in
            // onChange 는 값이 **바뀌기 직전**(willSet)에 온다 — 여기서 큐를 읽으면 방금 도착한 건이 안 보인다.
            // 그래서 한 틱 뒤 메인 액터에서 다시 읽는다(TodoDisableWatcher 와 같은 이유).
            Task { @MainActor in
                guard let self else { return }
                self.drainMessagesIfNeeded()
                self.armMessageWatch()   // 관찰은 1회성이라 매번 다시 건다(주인이 사라지면 여기서 스스로 풀린다).
            }
        }
    }

    // MARK: - 그룹 대화방 새 글 말풍선(그룹 개편 MS-06 '맥은 말풍선' — 메시지와 같은 채널 · 같은 양보 규칙)
    //
    // 새 말풍선 장치는 없다. 스토어가 세운 큐(`store.groupChat.bubbles` — 방마다 한 장, 같은 방에 연달아 온 글은 묶인다)의 맨 앞을
    // 메시지와 **같은** 경로(`.poked` 리액션, 숨김이면 peek)에 태운다. 끄는 조건(방 · 그룹 알림 끄기 · 그 방이 열려 있음 · 문 닫힘)과
    // 신선도(5분)는 스토어 한 곳(`nextGroupChatBubble`)이 판정한다 — 여기서 두 번째 판정을 만들지 않는다.
    // 양보 순서는 `showCurrentMessageBubble` 과 같다(울트라 격발 · 떠 있는 말풍선 · 재생 중이면 기다린다 — 큐를 건드리지 않는다).
    // 누르면 여는 자리는 아직 없다(배선은 다음 판) — 그래서 문구는 알림형(✉️ … 님 메시지 도착!) 꼴을 쓰지 않는다.

    /// 대화방 말풍선 문구(순수 함수). 두 줄 캡슐에 들어가는 첫 꼴을 쓴다 — 그룹 이름 · 보낸 사람 이름은 메시지 말풍선과 같은
    /// 폭 예산으로 자른다(`OverlayMessageBubble.clippedName`). 묶인 글이 둘 이상이면 이름 대신 수를 말한다.
    /// 줄바꿈은 낱말 사이에서만 — '새 글 · N개'와 '<보낸 사람> 새 글'은 붙는 빈칸(U+00A0)으로 묶어 한 줄에 둔다("새 / 글 7개"로 갈리지 않게).
    /// 나를 부른 글 말풍선(멘션 계약 §3 — "○○님이 나를 불렀어요"). 부른 사람을 모르면 '나를 부른 글이 있어요'. 캡슐에 들어가는 첫 꼴.
    nonisolated static func groupChatMentionBubbleText(groupName: String, calledBy: String?) -> String {
        let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = OverlayMessageBubble.clippedName(trimmedGroup.isEmpty ? "그룹" : trimmedGroup)
        let unknown = "나를 부른 글이 있어요"
        var forms: [String] = []
        if let calledBy, !calledBy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let called = GroupChatMentionText.calledMe(OverlayMessageBubble.clippedName(calledBy))
            forms.append("\(group) 대화방: \(called)")
            forms.append(called)
        }
        forms.append("\(group) 대화방: \(unknown)")
        forms.append(unknown)
        return forms.first(where: OverlayMessageBubble.fitsCapsule) ?? forms[forms.count - 1]
    }

    nonisolated static func groupChatBubbleText(groupName: String, senderName: String?, count: Int) -> String {
        let glue = "\u{00A0}"
        let newPost = "새\(glue)글"
        let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = OverlayMessageBubble.clippedName(trimmedGroup.isEmpty ? "그룹" : trimmedGroup)
        var forms: [String] = []
        if count > 1 {
            forms.append("\(group) 대화방: \(newPost)\(glue)\(count)개")
            forms.append("그룹 대화방: \(newPost)\(glue)\(count)개")
        } else {
            if let senderName, !senderName.isEmpty {
                let sender = OverlayMessageBubble.clippedName(senderName)
                forms.append("\(group) 대화방: \(sender)\(glue)\(newPost)")
            }
            forms.append("\(group) 대화방: \(newPost)")
            forms.append("그룹 대화방: \(newPost)")
        }
        return forms.first(where: OverlayMessageBubble.fitsCapsule) ?? forms[forms.count - 1]
    }

    /// 큐 맨 앞 대화방 말풍선 1장을 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다**(늦게 뜨는 것은 손실이 아니다).
    @discardableResult
    func showNextGroupChatBubble(now: Date = Date()) -> Bool {
        guard let bubble = store.nextGroupChatBubble(now: now) else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = bubble.callsMe
            ? Self.groupChatMentionBubbleText(groupName: bubble.groupName, calledBy: bubble.calledBy)
            : Self.groupChatBubbleText(groupName: bubble.groupName, senderName: bubble.senderName, count: bubble.count)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            // 캐릭터를 꺼 둔 사용자 · 비근무 구간도 1:1 메시지와 **똑같이** peek 로 전한다. 거부되면 큐를 건드리지 않는다.
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        store.consumeGroupChatBubble(bubble, now: now)
        return true
    }

    /// 대화방 말풍선 펌프를 (없으면) 가동한다. 멱등이다. 큐가 비면 스스로 끝난다(평시 남는 태스크 0).
    /// 같은 방 간격(`notBefore`)을 기다리는 장이 있으면 tick 마다 다시 묻는다 — 5분이 지나면 스토어가 버려 큐가 빈다.
    func drainGroupChatBubblesIfNeeded() {
        guard groupChatDrainTask == nil, store.hasPendingGroupChatBubbles else { return }
        let tick = messageBubbleSleep
        groupChatDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.store.hasPendingGroupChatBubbles else { break }
                self.showNextGroupChatBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            // 마지막 검사와 이 대입 사이에 await 이 없다 — "비었다고 본 뒤 새 장이 왔는데 펌프는 죽어 있다"가 생기지 않는다.
            self?.groupChatDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 대화방 말풍선 펌프가 돌고 있는가.
    var isDrainingGroupChatBubbles: Bool { groupChatDrainTask != nil }

    /// 대화방 말풍선 큐를 뒤에서 관찰해 **도착만** 감지한다(`armMessageWatch` 와 같은 수법 · 같은 이유 — 숨긴 패널에서도 돈다).
    private func armGroupChatBubbleWatch() {
        withObservationTracking {
            _ = store.groupChat.bubbles.count
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.drainGroupChatBubblesIfNeeded()
                self.armGroupChatBubbleWatch()
            }
        }
    }

    // MARK: - 오목 대결 신청 말풍선(v0.3.27 — 메시지와 같은 채널 · 같은 양보 규칙)
    //
    // 새 말풍선 장치는 없다. 문구를 만들어 메시지와 **같은** 경로(`.poked` 리액션, 숨김이면 peek)에 태운다.
    // 신청은 서버에 pending 으로 60초 남고 팝오버 배너·대결 창 로비에서도 다시 보이지만, 그래도 **띄우지 못한 건을
    // 소비하지 않는다** — 팝오버를 안 여는 사람에게 캐릭터가 '방금 누가 불렀다'를 알리는 유일한 표면이라, 흘리면
    // 신청이 조용히 만료된다. 양보 순서는 `showCurrentMessageBubble` 과 같다(울트라 격발 · 떠 있는 말풍선 · 재생 중).

    /// 신청 말풍선 문구(순수 함수). 두 줄 캡슐에 들어가면 판돈까지 다 싣고, 안 들어가면 짧은 꼴로 접는다
    /// (말풍선은 두 줄 넘치면 꼬리가 잘린다 — 잘리는 쪽이 판돈이면 문구가 약속을 못 한다).
    /// v0.3.64: 판돈 단위는 **"루비 N" 글자**다(체스 · 테트리스 말풍선도 같다). 이 문장은 말풍선 · 숨김 때의 peek 로 가는 **순수
    /// 문자열**이라 분홍 루비 그림을 넣을 수 없고, 예전의 파란 💎 글자는 앱의 루비 그림과 다른 것이었다(사용자 2026-10-22 "루비 아이콘 통일").
    nonisolated static func gomokuInviteBubbleText(name: String, stake: Int) -> String {
        let shortName = OverlayMessageBubble.clippedName(name)
        let full = "\(shortName)님이 오목 대결을 신청했어요 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 오목 신청 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        // 이름이 폭을 다 먹는 극단(넓은 글자로만 된 이름). 누가 보냈는지는 배너·로비가 말한다 — 판돈은 잘리지 않게 남긴다.
        return "오목 대결 신청 · \(DuelGroupText.rubyStake(stake))"
    }

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 대국 id 는 한 번만). `GomokuStore.onInviteArrived` 가 부른다.
    func enqueueGomokuInvite(_ invite: GomokuInvite) {
        guard !gomokuInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        gomokuInviteQueue.append(invite)
        drainGomokuInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환 — 앞 계정에 온 신청을 다음 사람의 캐릭터가 말하지 않게).
    /// 펌프는 끊지 않는다 — 큐가 비었으니 다음 tick 에 스스로 끝난다(끊으면 새 펌프와 옛 펌프의 정리 순서가 엉킨다).
    func clearGomokuInvites() {
        gomokuInviteQueue.removeAll()
        shownGomokuInvite = nil
        pendingGomokuAttention = nil
        shownGomokuAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 이미 끝난 신청은 여기서 버린다 — 만료됐거나, 기다리는 사이 팝오버 배너로 수락·거절했거나 신청자가 취소해
    /// 스토어의 받은 신청에서 사라진 건이다. 대국을 두는 중에 옛 신청 말풍선이 뒤늦게 뜨면 안 된다.
    @discardableResult
    func showNextGomokuInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.gomoku.incoming.map(\.id))
        gomokuInviteQueue.removeAll { $0.expiresAt <= now || !alive.contains($0.id) }
        guard let invite = gomokuInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.gomokuInviteBubbleText(name: invite.peer.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            // 메시지 경로와 달리 반환값을 본다 — 거부됐는데 소비하면 그 신청은 말풍선 없이 사라진다.
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownGomokuInvite = (text, invite.id)
        gomokuInviteQueue.removeFirst()
        return true
    }

    /// 신청 큐 펌프를 (없으면) 가동한다. 멱등이다. 큐가 비면 스스로 끝난다(평시 남는 태스크 0).
    func drainGomokuInvitesIfNeeded() {
        guard gomokuDrainTask == nil, !gomokuInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        gomokuDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.gomokuInviteQueue.isEmpty else { break }
                self.showNextGomokuInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            // 마지막 검사와 이 대입 사이에 await 이 없다 — "비었다고 본 뒤 새 신청이 왔는데 펌프는 죽어 있다"가 생기지 않는다.
            self?.gomokuDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 신청 펌프가 돌고 있는가.
    var isDrainingGomokuInvites: Bool { gomokuDrainTask != nil }

    /// 지금 **누를 수 있는** 오목 말풍선(신청·차례)의 화면 사각형(아니면 nil). 열 곳이 배선돼 있고, 격발 중이 아니고,
    /// 떠 있는 문구가 우리가 띄운 그 문구일 때만이다. 자리는 메시지 말풍선과 같은 footprint 다.
    func gomokuInviteBubbleScreenRect() -> NSRect? {
        guard gomokuBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 오목 말풍선이 열 대국 id. 문구와 id 를 **함께** 본다 — 말풍선이 다른 문구로 바뀐 뒤 옛 id 로 열지 않게.
    func gomokuBubbleMatchID() -> String? {
        guard onOpenGomoku != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownGomokuAttention, shown.text == text { return shown.matchID }
        if let shown = shownGomokuInvite, shown.text == text { return shown.matchID }
        return nil
    }

    // MARK: 차례 말풍선

    /// 차례 말풍선 문구(순수 함수). 이름이 캡슐에 안 들어가면 이름 없이 접는다.
    nonisolated static func gomokuAttentionBubbleText(_ attention: GomokuAttention) -> String {
        switch attention.kind {
        case .matchStarted:
            return "대국이 시작됐어요 · 내 차례예요"
        case .myTurn:
            let name = OverlayMessageBubble.clippedName(attention.opponentName)
            if !name.isEmpty {
                let full = "\(name)님이 뒀어요 · 내 차례예요"
                if OverlayMessageBubble.fitsCapsule(full) { return full }
            }
            return "상대가 뒀어요 · 내 차례예요"
        }
    }

    /// 차례 알림을 넣고 펌프를 돌린다(기다리던 옛 알림은 새 것으로 바뀐다). `GomokuStore.onAttention` 이 부른다.
    func enqueueGomokuAttention(_ attention: GomokuAttention) {
        pendingGomokuAttention = attention
        drainGomokuAttentionIfNeeded()
    }

    /// 기다리는 차례 알림을 말풍선으로 띄운다(띄웠으면 true). 판이 이미 넘어갔거나(내 차례가 아님 · 기록 수가 다름 ·
    /// 끝남) 사용자가 창을 열었으면 버린다. 양보 규칙은 신청 말풍선과 같고, 못 띄우면 소비하지 않는다.
    @discardableResult
    func showPendingGomokuAttentionBubble() -> Bool {
        guard let attention = pendingGomokuAttention else { return false }
        guard Self.gomokuAttentionIsCurrent(attention, in: store.gomoku) else {
            pendingGomokuAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.gomokuAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownGomokuAttention = (text, attention.matchID)
        pendingGomokuAttention = nil
        return true
    }

    /// 차례 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다).
    /// 열린 채 가려진 창(다른 전체 화면 앱 · 다른 스페이스)은 말하지 못하므로 사실로 남긴다 — 스토어 말풍선 문과 같은 기준.
    static func gomokuAttentionIsCurrent(_ attention: GomokuAttention, in gomoku: GomokuStore) -> Bool {
        guard !gomoku.isWindowVisible || gomoku.isWindowOccluded, let match = gomoku.match else { return false }
        return match.id == attention.matchID && !match.isFinished && match.turn == match.myColor
            && match.moveCount == attention.moveCount
    }

    /// 차례 알림 펌프를 (없으면) 가동한다. 멱등이고, 기다리는 알림이 없으면 스스로 끝난다.
    func drainGomokuAttentionIfNeeded() {
        guard gomokuAttentionTask == nil, pendingGomokuAttention != nil else { return }
        let tick = messageBubbleSleep
        gomokuAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingGomokuAttention != nil else { break }
                self.showPendingGomokuAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.gomokuAttentionTask = nil
        }
    }

    // MARK: - 1:1 체스 말풍선 (v0.3.44 — 오목 네 묶음의 형제)
    //
    // ★ **이 네 묶음이 없으면 체스 창 밖에서 체스를 아는 길이 0 이다.** 체스 폴링은 `isWindowVisible` 을
    //   요구하고(규약 ③) 창을 여는 길은 미니게임 머리글 하나뿐이다. 받은 신청의 TTL 은 60초이고, 서버는
    //   `chess_invite` 푸시를 '맥에서 근무 중'(열린 세션 + 2분 내 입력)이면 **suppressed** 로 적는다 —
    //   즉 근무 중 맥을 쓰는 사람에게 온 신청은 폰 푸시가 눌리고 맥은 아무것도 안 보여 아무 데도 전달되지
    //   않은 채 만료되고, 신청자는 "상대가 응답하지 않았어요" 를 본다.

    /// 체스 신청 말풍선 문구(순수). 오목 문구와 **같은 접기 규칙**이고 게임 이름만 다르다.
    nonisolated static func chessInviteBubbleText(name: String, stake: Int) -> String {
        let shortName = OverlayMessageBubble.clippedName(name)
        let full = "\(shortName)님이 체스 대결을 신청했어요 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 체스 신청 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "체스 대결 신청 · \(DuelGroupText.rubyStake(stake))"
    }

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 대국 id 는 한 번만). `ChessStore.onInviteArrived` 가 부른다.
    func enqueueChessInvite(_ invite: ChessInvite) {
        guard !chessInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        chessInviteQueue.append(invite)
        drainChessInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearChessInvites() {
        chessInviteQueue.removeAll()
        shownChessInvite = nil
        pendingChessAttention = nil
        shownChessAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 체스는 받은 신청이 **한 건뿐**이라(서버가 하나만 말해 준다) 살아 있음 판정도 그 한 칸을 본다.
    @discardableResult
    func showNextChessInviteBubble(now: Date = Date()) -> Bool {
        let alive = store.chess.visibleIncoming?.id
        chessInviteQueue.removeAll { $0.expiresAt <= now || $0.id != alive }
        guard let invite = chessInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.chessInviteBubbleText(name: invite.peer.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownChessInvite = (text, invite.id)
        chessInviteQueue.removeFirst()
        return true
    }

    func drainChessInvitesIfNeeded() {
        guard chessDrainTask == nil, !chessInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        chessDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.chessInviteQueue.isEmpty else { break }
                self.showNextChessInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.chessDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 체스 신청 펌프가 돌고 있는가.
    var isDrainingChessInvites: Bool { chessDrainTask != nil }

    /// 지금 **누를 수 있는** 체스 말풍선(신청·차례)의 화면 사각형(아니면 nil).
    func chessInviteBubbleScreenRect() -> NSRect? {
        guard chessBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 체스 말풍선이 열 대국 id. 문구와 id 를 **함께** 본다.
    func chessBubbleMatchID() -> String? {
        guard onOpenChess != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownChessAttention, shown.text == text { return shown.matchID }
        if let shown = shownChessInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// 체스 차례 말풍선 문구(순수).
    nonisolated static func chessAttentionBubbleText(_ attention: ChessAttention) -> String {
        switch attention.kind {
        case .matchStarted:
            return "체스 대국이 시작됐어요 · 내 차례예요"
        case .myTurn:
            let name = OverlayMessageBubble.clippedName(attention.opponentName)
            if !name.isEmpty {
                let full = "\(name)님이 뒀어요 · 체스 내 차례예요"
                if OverlayMessageBubble.fitsCapsule(full) { return full }
            }
            return "상대가 뒀어요 · 체스 내 차례예요"
        }
    }

    /// 차례 알림을 넣고 펌프를 돌린다. `ChessStore.onAttention` 이 부른다.
    func enqueueChessAttention(_ attention: ChessAttention) {
        pendingChessAttention = attention
        drainChessAttentionIfNeeded()
    }

    @discardableResult
    func showPendingChessAttentionBubble() -> Bool {
        guard let attention = pendingChessAttention else { return false }
        guard Self.chessAttentionIsCurrent(attention, in: store.chess) else {
            pendingChessAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.chessAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownChessAttention = (text, attention.matchID)
        pendingChessAttention = nil
        return true
    }

    /// 차례 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다).
    /// 열린 채 가려진 창은 말하지 못하므로 사실로 남긴다 — 스토어 말풍선 문과 같은 기준.
    static func chessAttentionIsCurrent(_ attention: ChessAttention, in chess: ChessStore) -> Bool {
        guard !chess.isWindowVisible || chess.isWindowOccluded, let match = chess.match else { return false }
        return match.id == attention.matchID && !match.isFinished && match.turn == match.myColor
            && match.plyCount == attention.plyCount
    }

    func drainChessAttentionIfNeeded() {
        guard chessAttentionTask == nil, pendingChessAttention != nil else { return }
        let tick = messageBubbleSleep
        chessAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingChessAttention != nil else { break }
                self.showPendingChessAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.chessAttentionTask = nil
        }
    }

    // MARK: - 1:1 테트리스 말풍선 (v0.3.60 — 체스 네 묶음의 형제)
    //
    // ★ 테트리스 폴링도 `isWindowVisible` 을 요구하고 창을 여는 길은 미니게임 머리글 하나뿐이다. 받은 신청의 TTL 은 60초이고
    //   이번 버전은 푸시가 없다(설계 D8) — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청을 아는 세 표면이다.

    /// 테트리스 신청 말풍선 문구(순수). 체스 문구와 **같은 접기 규칙**이고 게임 이름만 다르다.
    nonisolated static func tetrisInviteBubbleText(name: String, stake: Int) -> String {
        let shortName = OverlayMessageBubble.clippedName(name)
        let full = "\(shortName)님이 테트리스 대결을 신청했어요 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 테트리스 신청 · \(DuelGroupText.rubyStake(stake))"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "테트리스 대결 신청 · \(DuelGroupText.rubyStake(stake))"
    }

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `TetrisDuelStore.onInviteArrived` 가 부른다.
    func enqueueTetrisInvite(_ invite: TetrisDuelInvite) {
        guard !tetrisInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        tetrisInviteQueue.append(invite)
        drainTetrisInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearTetrisInvites() {
        tetrisInviteQueue.removeAll()
        shownTetrisInvite = nil
        pendingTetrisAttention = nil
        shownTetrisAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 테트리스는 받은 신청이 **여럿**일 수 있다(서버 배열) — 살아 있음은 스토어가 화면에 보이는 받은 신청 전부로 판정한다.
    @discardableResult
    func showNextTetrisInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.tetris.visibleIncomingInvites.map(\.id))
        tetrisInviteQueue.removeAll { $0.expiresAt <= now || !alive.contains($0.id) }
        guard let invite = tetrisInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.tetrisInviteBubbleText(name: invite.peer.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownTetrisInvite = (text, invite.id)
        tetrisInviteQueue.removeFirst()
        return true
    }

    func drainTetrisInvitesIfNeeded() {
        guard tetrisDrainTask == nil, !tetrisInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        tetrisDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.tetrisInviteQueue.isEmpty else { break }
                self.showNextTetrisInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.tetrisDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 테트리스 신청 펌프가 돌고 있는가.
    var isDrainingTetrisInvites: Bool { tetrisDrainTask != nil }

    /// 지금 **누를 수 있는** 테트리스 말풍선(신청·시작)의 화면 사각형(아니면 nil).
    func tetrisInviteBubbleScreenRect() -> NSRect? {
        guard tetrisBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 테트리스 말풍선이 열 판 id. 문구와 id 를 **함께** 본다.
    func tetrisBubbleMatchID() -> String? {
        guard onOpenTetrisDuel != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownTetrisAttention, shown.text == text { return shown.matchID }
        if let shown = shownTetrisInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// "대결이 시작됐어요" 말풍선 문구(순수). 차례가 없는 게임이라 알림은 이 하나뿐이다.
    nonisolated static func tetrisAttentionBubbleText(_ attention: TetrisDuelAttention) -> String {
        switch attention.kind {
        case .matchStarted:
            let name = OverlayMessageBubble.clippedName(attention.opponentName)
            if !name.isEmpty {
                let full = "\(name)님과 테트리스 대결이 시작됐어요"
                if OverlayMessageBubble.fitsCapsule(full) { return full }
            }
            return "테트리스 대결이 시작됐어요"
        }
    }

    /// 시작 알림을 넣고 펌프를 돌린다. `TetrisDuelStore.onAttention` 이 부른다.
    func enqueueTetrisAttention(_ attention: TetrisDuelAttention) {
        pendingTetrisAttention = attention
        drainTetrisAttentionIfNeeded()
    }

    @discardableResult
    func showPendingTetrisAttentionBubble() -> Bool {
        guard let attention = pendingTetrisAttention else { return false }
        guard Self.tetrisAttentionIsCurrent(attention, in: store.tetris) else {
            pendingTetrisAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.tetrisAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownTetrisAttention = (text, attention.matchID)
        pendingTetrisAttention = nil
        return true
    }

    /// 시작 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다).
    /// 열린 채 가려진 창은 말하지 못하므로 사실로 남긴다 — 스토어 말풍선 문과 같은 기준.
    static func tetrisAttentionIsCurrent(_ attention: TetrisDuelAttention, in tetris: TetrisDuelStore) -> Bool {
        guard !tetris.isWindowVisible || tetris.isWindowOccluded, let match = tetris.match else { return false }
        return match.id == attention.matchID && !match.isFinished
    }

    func drainTetrisAttentionIfNeeded() {
        guard tetrisAttentionTask == nil, pendingTetrisAttention != nil else { return }
        let tick = messageBubbleSleep
        tetrisAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingTetrisAttention != nil else { break }
                self.showPendingTetrisAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.tetrisAttentionTask = nil
        }
    }

    // MARK: - 아잉 큐브 말풍선 (v0.3.69 — 테트리스 네 묶음의 형제)
    //
    // ★ 아잉 큐브 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 머리글 하나뿐이다. 초대는 방 TTL(10분) 안에서만 살고
    //   이번 버전은 푸시가 없다(설계 §0) — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 초대를 아는 세 표면이다.

    /// 아잉 큐브 초대 말풍선 문구(순수). 문구 정본은 `RummyInviteText` 한 곳이다(배너와 같은 말).
    nonisolated static func rummyInviteBubbleText(name: String?, stake: Int) -> String {
        RummyInviteText.bubbleText(name: name, stake: stake)
    }

    /// 새 받은 초대를 큐에 넣고 펌프를 돌린다(같은 방 id 는 한 번만). `RummyStore.onInviteArrived` 가 부른다.
    func enqueueRummyInvite(_ room: RummyRoom) {
        guard !rummyInviteQueue.contains(where: { $0.id == room.id }) else { return }
        rummyInviteQueue.append(room)
        drainRummyInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearRummyInvites() {
        rummyInviteQueue.removeAll()
        shownRummyInvite = nil
        pendingRummyAttention = nil
        shownRummyAttention = nil
    }

    /// 큐 맨 앞 초대 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 살아 있음은 스토어가 화면에 보이는 받은 초대 전부(`incomingInvites` — 차단·만료를 이미 걷은 목록)로 판정한다.
    @discardableResult
    func showNextRummyInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.rummy.incomingInvites.map(\.id))
        let nowMs = now.timeIntervalSince1970 * 1000
        rummyInviteQueue.removeAll { room in
            !alive.contains(room.id) || (room.expiresAtMs.map { $0 <= nowMs } ?? false)
        }
        guard let room = rummyInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.rummyInviteBubbleText(name: room.host?.displayName, stake: room.stake ?? 0)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownRummyInvite = (text, room.id)
        rummyInviteQueue.removeFirst()
        return true
    }

    func drainRummyInvitesIfNeeded() {
        guard rummyDrainTask == nil, !rummyInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        rummyDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.rummyInviteQueue.isEmpty else { break }
                self.showNextRummyInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.rummyDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 아잉 큐브 초대 펌프가 돌고 있는가.
    var isDrainingRummyInvites: Bool { rummyDrainTask != nil }

    /// 지금 **누를 수 있는** 아잉 큐브 말풍선(초대·내 차례)의 화면 사각형(아니면 nil).
    func rummyInviteBubbleScreenRect() -> NSRect? {
        guard rummyBubbleTarget() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 누를 수 있는 아잉 큐브 말풍선이 열 곳. `matchID` 가 nil 이면 창만 연다(내 차례 알림이 판 id 를 모를 때).
    struct RummyBubbleTarget: Equatable {
        let matchID: UUID?
    }

    /// 지금 떠 있는 아잉 큐브 말풍선이 열 방·판. 문구와 id 를 **함께** 본다(같은 문구의 다른 말풍선을 누르지 않게).
    func rummyBubbleTarget() -> RummyBubbleTarget? {
        guard onOpenRummy != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownRummyAttention, shown.text == text { return RummyBubbleTarget(matchID: shown.matchID) }
        if let shown = shownRummyInvite, shown.text == text { return RummyBubbleTarget(matchID: shown.matchID) }
        return nil
    }

    /// 내 차례 알림을 넣고 펌프를 돌린다. `RummyStore.onAttention` 이 부른다(문구는 스토어가 짓는다 — 설계 §5
    /// "아잉 큐브 — 내 차례예요"). 같은 알림이 다시 오면 마지막 것 하나만 남는다(차례는 한 번에 하나다).
    func enqueueRummyAttention(_ text: String) {
        pendingRummyAttention = text
        drainRummyAttentionIfNeeded()
    }

    @discardableResult
    func showPendingRummyAttentionBubble() -> Bool {
        guard let text = pendingRummyAttention else { return false }
        guard Self.rummyAttentionIsCurrent(in: store.rummy) else {
            pendingRummyAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownRummyAttention = (text, store.rummy.match?.id)
        pendingRummyAttention = nil
        return true
    }

    /// 알림이 아직 사실인가(순수 판정 — 스토어 공개 표면만 읽는다). 판이 끝났거나 로비로 돌아갔으면 거짓이다.
    /// 창이 보이는지는 스토어가 알림을 낼 때 이미 걸렀다(설계 §5 "창이 안 보이면").
    static func rummyAttentionIsCurrent(in rummy: RummyStore) -> Bool {
        rummy.phase == .playing && rummy.match != nil
    }

    func drainRummyAttentionIfNeeded() {
        guard rummyAttentionTask == nil, pendingRummyAttention != nil else { return }
        let tick = messageBubbleSleep
        rummyAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingRummyAttention != nil else { break }
                self.showPendingRummyAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.rummyAttentionTask = nil
        }
    }

    // MARK: - 아잉 뒤집기 말풍선 (1:1 리버시 — 체스 네 묶음의 형제)
    //
    // ★ 아잉 뒤집기 폴링도 `isWindowVisible` 을 요구하고 창을 여는 길은 미니게임 창 사이드바 하나뿐이다. 받은 신청의 TTL 은 60초이고
    //   푸시가 없다(DECISIONS) — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청을 아는 세 표면이다. 한 수 30초라 차례 말풍선이 없으면
    //   창을 닫아 둔 사람은 자동 착수 3번으로 판돈을 잃는다.
    // 문구 글자는 여기 쓰지 않는다 — 맥 문구 집 `ReversiText`(ReversiPanelBanner.swift) 한 곳이다(같은 사실은 한 문구).

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `ReversiStore.onInviteArrived` 가 부른다.
    func enqueueReversiInvite(_ invite: ReversiInvite) {
        guard !reversiInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        reversiInviteQueue.append(invite)
        drainReversiInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearReversiInvites() {
        reversiInviteQueue.removeAll()
        shownReversiInvite = nil
        pendingReversiAttention = nil
        shownReversiAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 살아 있음은 **목록 전체**로 본다(테트리스형) — 받은 신청이 여러 건일 수 있어서, 체스처럼 첫 건 하나와만 대조하면
    /// 둘째 신청부터 큐에서 조용히 지워진다.
    @discardableResult
    func showNextReversiInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.reversi.visibleIncomingInvites.map(\.id))
        reversiInviteQueue.removeAll { $0.expiresAt <= now || !alive.contains($0.id) }
        guard let invite = reversiInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = ReversiText.bubbleText(name: invite.peer.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownReversiInvite = (text, invite.id)
        reversiInviteQueue.removeFirst()
        return true
    }

    func drainReversiInvitesIfNeeded() {
        guard reversiDrainTask == nil, !reversiInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        reversiDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.reversiInviteQueue.isEmpty else { break }
                self.showNextReversiInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.reversiDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 아잉 뒤집기 신청 펌프가 돌고 있는가.
    var isDrainingReversiInvites: Bool { reversiDrainTask != nil }

    /// 지금 **누를 수 있는** 아잉 뒤집기 말풍선(신청·차례)의 화면 사각형(아니면 nil).
    func reversiInviteBubbleScreenRect() -> NSRect? {
        guard reversiBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 아잉 뒤집기 말풍선이 열 판 id. 문구와 id 를 **함께** 본다.
    func reversiBubbleMatchID() -> String? {
        guard onOpenReversi != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownReversiAttention, shown.text == text { return shown.matchID }
        if let shown = shownReversiInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// 차례 알림을 넣고 펌프를 돌린다. `ReversiStore.onAttention` 이 부른다.
    func enqueueReversiAttention(_ attention: ReversiAttention) {
        pendingReversiAttention = attention
        drainReversiAttentionIfNeeded()
    }

    @discardableResult
    func showPendingReversiAttentionBubble() -> Bool {
        guard let attention = pendingReversiAttention else { return false }
        guard Self.reversiAttentionIsCurrent(attention, in: store.reversi) else {
            pendingReversiAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = ReversiText.attentionText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownReversiAttention = (text, attention.matchID)
        pendingReversiAttention = nil
        return true
    }

    /// 차례 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 떠 있으면 거짓이다(화면이 이미 말한다).
    /// 수 번호(`moveCount`)까지 같아야 한다 — 두 수 전의 "내 차례예요"는 거짓이다.
    static func reversiAttentionIsCurrent(_ attention: ReversiAttention, in reversi: ReversiStore) -> Bool {
        guard !reversi.isWindowVisible || reversi.isWindowOccluded, let match = reversi.match else { return false }
        return match.id == attention.matchID && match.isMyTurn && attention.moveCount == match.moveCount
    }

    func drainReversiAttentionIfNeeded() {
        guard reversiAttentionTask == nil, pendingReversiAttention != nil else { return }
        let tick = messageBubbleSleep
        reversiAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingReversiAttention != nil else { break }
                self.showPendingReversiAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.reversiAttentionTask = nil
        }
    }

    // MARK: - 마작 말풍선 (아잉 마작 4인 — 아잉 큐브·아잉 뒤집기 묶음의 형제)
    //
    // ★ 아잉 마작 폴링도 창이 탁자를 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바·팝오버 배너뿐이다. 받은 초대는 방 TTL(10분)
    //   안에서만 살고 푸시가 없다 — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 초대를 아는 세 표면이다. 차례는 5+20초라 창을 닫아 둔 사람에게
    //   국마다 첫 차례 말풍선이 없으면 자동 쯔모기리로 국을 흘린다. 장부 가드(이 기기가 연 판)는 스토어가 건다(MJ/SPEC.md §4.7).
    // 문구 글자는 여기 쓰지 않는다 — 맥 문구 집 `MahjongInviteText`(MahjongInviteBanner.swift)와 코어 `MahjongNoticeText` 한 곳이다.

    /// 새 받은 초대를 큐에 넣고 펌프를 돌린다(같은 방 id 는 한 번만). `MahjongStore.onInviteArrived` 가 부른다.
    func enqueueMahjongInvite(_ room: MahjongRoom) {
        guard !mahjongInviteQueue.contains(where: { $0.id == room.id }) else { return }
        mahjongInviteQueue.append(room)
        drainMahjongInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearMahjongInvites() {
        mahjongInviteQueue.removeAll()
        shownMahjongInvite = nil
        pendingMahjongAttention = nil
        shownMahjongAttention = nil
    }

    /// 큐 맨 앞 초대 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 살아 있음은 **큐브형** — 스토어가 지금 보이는 초대 목록 전체(`visibleInvites`, 만료·차단·참가한 방은 이미 빠짐)로 본다.
    @discardableResult
    func showNextMahjongInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.mahjong.visibleInvites.map(\.id))
        let nowMs = now.timeIntervalSince1970 * 1_000
        mahjongInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.id) }
        guard let room = mahjongInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = MahjongInviteText.bubbleText(name: room.host?.displayName, stake: room.stake ?? 0)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownMahjongInvite = (text, room.id.uuidString.lowercased())
        mahjongInviteQueue.removeFirst()
        return true
    }

    func drainMahjongInvitesIfNeeded() {
        guard mahjongDrainTask == nil, !mahjongInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        mahjongDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.mahjongInviteQueue.isEmpty else { break }
                self.showNextMahjongInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.mahjongDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 아잉 마작 초대 펌프가 돌고 있는가.
    var isDrainingMahjongInvites: Bool { mahjongDrainTask != nil }

    /// 지금 **누를 수 있는** 아잉 마작 말풍선(초대·알림)의 화면 사각형(아니면 nil).
    func mahjongInviteBubbleScreenRect() -> NSRect? {
        guard mahjongBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 아잉 마작 말풍선이 열 방·판 id. 문구와 id 를 **함께** 본다.
    func mahjongBubbleMatchID() -> String? {
        guard onOpenMahjong != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownMahjongAttention, shown.text == text { return shown.matchID }
        if let shown = shownMahjongInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// 알림 한 건을 넣고 펌프를 돌린다(같은 열쇠가 다시 오면 글자만 갈아 끼운다). `MahjongStore.onAttention` 이 부른다.
    func enqueueMahjongAttention(_ attention: MahjongAttention) {
        pendingMahjongAttention = attention
        drainMahjongAttentionIfNeeded()
    }

    @discardableResult
    func showPendingMahjongAttentionBubble() -> Bool {
        guard let attention = pendingMahjongAttention else { return false }
        guard Self.mahjongAttentionIsCurrent(attention, in: store.mahjong) else {
            pendingMahjongAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = attention.kind == .away ? MahjongInviteText.awayBubbleText() : MahjongNoticeText.attention(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownMahjongAttention = (text, attention.matchID)
        pendingMahjongAttention = nil
        return true
    }

    /// 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 탁자를 보이고 있으면 거짓이다(화면이 이미 말한다 — 가려진 창은
    /// 보이는 것으로 치지 않는다, 리버시 수리 `!isWindowVisible || isWindowOccluded` 와 같은 뜻). 열쇠의 판·국이 지금과 같아야 한다.
    static func mahjongAttentionIsCurrent(_ attention: MahjongAttention, in mahjong: MahjongStore) -> Bool {
        guard !mahjong.isWindowShowingTable, let payload = mahjong.match, let match = payload.match,
              match.id == attention.matchID, match.matchStatus == .active else { return false }
        switch attention.kind {
        case .matchStarted, .closedWhilePlaying:
            return true
        case .myTurn:
            return match.handIndex == attention.handIndex && payload.myDecision != nil
        case .away:
            return payload.myAway != nil
        }
    }

    func drainMahjongAttentionIfNeeded() {
        guard mahjongAttentionTask == nil, pendingMahjongAttention != nil else { return }
        let tick = messageBubbleSleep
        mahjongAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingMahjongAttention != nil else { break }
                self.showPendingMahjongAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.mahjongAttentionTask = nil
        }
    }

    // MARK: - 1:1 길건너 말풍선 (테트리스 네 묶음의 형제 — CD/SPEC.md §9.5 #16)
    //
    // ★ 1:1 길건너 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 문 하나뿐이다. 받은 신청은 TTL 이 짧고
    //   이번 버전은 푸시가 없다 — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청을 아는 세 표면이다.

    /// 1:1 길건너 신청 말풍선 문구(순수). 테트리스 문구와 **같은 접기 규칙**이고, 글자는 화면 문구 한 곳(`CrossyDuelText`)에서 받는다.
    nonisolated static func crossyDuelInviteBubbleText(name: String, stake: Int) -> String {
        CrossyDuelText.inviteBubbleText(name: name, stake: stake)
    }

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `CrossyDuelStore.onInviteArrived` 가 부른다.
    func enqueueCrossyDuelInvite(_ invite: CrossyDuelInvite) {
        guard !crossyDuelInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        crossyDuelInviteQueue.append(invite)
        drainCrossyDuelInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearCrossyDuelInvites() {
        crossyDuelInviteQueue.removeAll()
        shownCrossyDuelInvite = nil
        pendingCrossyDuelAttention = nil
        shownCrossyDuelAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 받은 신청은 **여럿**일 수 있다 — 살아 있음은 스토어가 화면에 보이는 받은 신청 전부로 판정한다(테트리스형).
    @discardableResult
    func showNextCrossyDuelInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.crossyDuel.visibleIncomingInvites.map(\.id))
        crossyDuelInviteQueue.removeAll { $0.expiresAt <= now || !alive.contains($0.id) }
        guard let invite = crossyDuelInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.crossyDuelInviteBubbleText(name: invite.peer.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownCrossyDuelInvite = (text, invite.id)
        crossyDuelInviteQueue.removeFirst()
        return true
    }

    func drainCrossyDuelInvitesIfNeeded() {
        guard crossyDuelDrainTask == nil, !crossyDuelInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        crossyDuelDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.crossyDuelInviteQueue.isEmpty else { break }
                self.showNextCrossyDuelInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.crossyDuelDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 1:1 길건너 신청 펌프가 돌고 있는가.
    var isDrainingCrossyDuelInvites: Bool { crossyDuelDrainTask != nil }

    /// 지금 **누를 수 있는** 1:1 길건너 말풍선(신청·시작)의 화면 사각형(아니면 nil).
    func crossyDuelInviteBubbleScreenRect() -> NSRect? {
        guard crossyDuelBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 1:1 길건너 말풍선이 열 판 id. 문구와 id 를 **함께** 본다.
    func crossyDuelBubbleMatchID() -> String? {
        guard onOpenCrossyDuel != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownCrossyDuelAttention, shown.text == text { return shown.matchID }
        if let shown = shownCrossyDuelInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// "대결이 시작됐어요" 말풍선 문구(순수). 차례가 없는 게임이라 알림은 이 하나뿐이다.
    nonisolated static func crossyDuelAttentionBubbleText(_ attention: CrossyDuelAttention) -> String {
        switch attention.kind {
        case .matchStarted:
            let name = OverlayMessageBubble.clippedName(attention.opponentName)
            if !name.isEmpty {
                let full = "\(name)님과 \(CrossyDuelText.gameName) 대결이 시작됐어요"
                if OverlayMessageBubble.fitsCapsule(full) { return full }
            }
            return CrossyDuelText.matchStarted
        }
    }

    /// 시작 알림을 넣고 펌프를 돌린다. `CrossyDuelStore.onAttention` 이 부른다.
    func enqueueCrossyDuelAttention(_ attention: CrossyDuelAttention) {
        pendingCrossyDuelAttention = attention
        drainCrossyDuelAttentionIfNeeded()
    }

    @discardableResult
    func showPendingCrossyDuelAttentionBubble() -> Bool {
        guard let attention = pendingCrossyDuelAttention else { return false }
        guard Self.crossyDuelAttentionIsCurrent(attention, in: store.crossyDuel) else {
            pendingCrossyDuelAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.crossyDuelAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownCrossyDuelAttention = (text, attention.matchID)
        pendingCrossyDuelAttention = nil
        return true
    }

    /// 시작 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다).
    /// 열린 채 가려진 창은 말하지 못하므로 사실로 남긴다 — 스토어 말풍선 문과 같은 기준(`!visible || occluded`).
    static func crossyDuelAttentionIsCurrent(_ attention: CrossyDuelAttention, in crossyDuel: CrossyDuelStore) -> Bool {
        guard !crossyDuel.isWindowVisible || crossyDuel.isWindowOccluded, let match = crossyDuel.match else { return false }
        return match.id == attention.matchID && !match.isFinished
    }

    func drainCrossyDuelAttentionIfNeeded() {
        guard crossyDuelAttentionTask == nil, pendingCrossyDuelAttention != nil else { return }
        let tick = messageBubbleSleep
        crossyDuelAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingCrossyDuelAttention != nil else { break }
                self.showPendingCrossyDuelAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.crossyDuelAttentionTask = nil
        }
    }

    // MARK: - 박치기 축구 1:1 말풍선 (언덕 1:1 말풍선의 형제)
    //
    // ★ 박치기 축구 1:1 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 · 팝오버 배너 · 이 말풍선뿐이다. 받은 신청은
    //   1분 안에서만 살고 푸시가 없다. 시작 주의는 창이 안 보이거나 가려졌을 때만 온다(스토어 규칙 1). 준비 보고는 창이 보일 때만
    //   나가므로 창을 안 열면 30초 뒤 무효(no_show)다. 문구 글자는 `BumpSoccerInviteText` · 코어 `BumpSoccerDuelText` 한 곳이다.

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `BumpSoccerDuelStore.onInviteArrived` 가 부른다.
    func enqueueBumpSoccerInvite(_ room: BumpSoccerDuelInviteRow) {
        guard !bumpSoccerInviteQueue.contains(where: { $0.matchId == room.matchId }) else { return }
        bumpSoccerInviteQueue.append(room)
        drainBumpSoccerInvitesIfNeeded()
    }

    /// 큐 · 주의 · 떠 있는 기록을 비운다(로그아웃 · 계정 전환).
    func clearBumpSoccerBubbles() {
        bumpSoccerInviteQueue.removeAll()
        shownBumpSoccerBubble = nil
        pendingBumpSoccerAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    @discardableResult
    func showNextBumpSoccerInviteBubble() -> Bool {
        let duel = store.bumpSoccerDuel
        let alive = Set(duel.visibleInvites.map(\.matchId))
        let nowMs = duel.estimatedServerNowMs
        bumpSoccerInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.matchId) }
        guard let room = bumpSoccerInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = BumpSoccerInviteText.bubbleText(name: room.from?.displayName)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownBumpSoccerBubble = (text, room.matchId)
        bumpSoccerInviteQueue.removeFirst()
        return true
    }

    func drainBumpSoccerInvitesIfNeeded() {
        guard bumpSoccerDrainTask == nil, !bumpSoccerInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        bumpSoccerDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.bumpSoccerInviteQueue.isEmpty else { break }
                self.showNextBumpSoccerInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.bumpSoccerDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 박치기 축구 1:1 신청 펌프가 돌고 있는가.
    var isDrainingBumpSoccerInvites: Bool { bumpSoccerDrainTask != nil }

    /// 시작 주의를 넣고 펌프를 돌린다. `BumpSoccerDuelStore.onAttention` 이 부른다.
    func enqueueBumpSoccerAttention(_ attention: BumpSoccerDuelAttention) {
        pendingBumpSoccerAttention = attention
        drainBumpSoccerAttentionIfNeeded()
    }

    /// 주의가 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓 · 같은 판이 진행 중이어야 한다.
    static func bumpSoccerAttentionIsCurrent(_ attention: BumpSoccerDuelAttention, in duel: BumpSoccerDuelStore) -> Bool {
        guard !duel.isWindowVisible || duel.isWindowOccluded, let match = duel.match, !match.isFinished else { return false }
        switch attention {
        case .matchStarted(let matchID, _): return match.id == matchID
        }
    }

    @discardableResult
    func showPendingBumpSoccerAttentionBubble() -> Bool {
        guard let attention = pendingBumpSoccerAttention else { return false }
        guard Self.bumpSoccerAttentionIsCurrent(attention, in: store.bumpSoccerDuel) else {
            pendingBumpSoccerAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        guard case .matchStarted(let matchID, let name) = attention else { return false }
        let text = BumpSoccerInviteText.startBubbleText(name: name)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownBumpSoccerBubble = (text, matchID)
        pendingBumpSoccerAttention = nil
        return true
    }

    func drainBumpSoccerAttentionIfNeeded() {
        guard bumpSoccerAttentionTask == nil, pendingBumpSoccerAttention != nil else { return }
        let tick = messageBubbleSleep
        bumpSoccerAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingBumpSoccerAttention != nil else { break }
                self.showPendingBumpSoccerAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.bumpSoccerAttentionTask = nil
        }
    }

    /// 지금 **누를 수 있는** 박치기 축구 1:1 말풍선의 화면 사각형(아니면 nil).
    func bumpSoccerBubbleScreenRect() -> NSRect? {
        guard bumpSoccerBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 박치기 축구 1:1 말풍선이 열 판 id. 문구와 id 를 **함께** 본다(같은 글자의 다른 말풍선을 이 문으로 열지 않게).
    func bumpSoccerBubbleMatchID() -> String? {
        guard onOpenBumpSoccer != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownBumpSoccerBubble, shown.text == text { return shown.matchID }
        return nil
    }

    // MARK: - 탱크 1:1 말풍선 (언덕 1:1 말풍선의 형제)
    //
    // ★ 탱크 1:1 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 · 팝오버 배너 · 이 말풍선뿐이다. 받은 신청은
    //   1분 안에서만 살고 푸시가 없다. 시작 주의는 창이 안 보이거나 가려졌을 때만 온다(스토어 규칙 1). 준비 보고는 창이 보일 때만
    //   나가므로 창을 안 열면 30초 뒤 무효(no_show)다. 문구 글자는 `TankDuelInviteText` · 코어 `TankDuelText` 한 곳이다.

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `TankDuelStore.onInviteArrived` 가 부른다.
    func enqueueTankDuelInvite(_ room: TankDuelInviteRow) {
        guard !tankDuelInviteQueue.contains(where: { $0.matchId == room.matchId }) else { return }
        tankDuelInviteQueue.append(room)
        drainTankDuelInvitesIfNeeded()
    }

    /// 큐 · 주의 · 떠 있는 기록을 비운다(로그아웃 · 계정 전환).
    func clearTankDuelBubbles() {
        tankDuelInviteQueue.removeAll()
        shownTankDuelBubble = nil
        pendingTankDuelAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    @discardableResult
    func showNextTankDuelInviteBubble() -> Bool {
        let duel = store.tankDuel
        let alive = Set(duel.visibleInvites.map(\.matchId))
        let nowMs = duel.estimatedServerNowMs
        tankDuelInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.matchId) }
        guard let room = tankDuelInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = TankDuelInviteText.bubbleText(name: room.from?.displayName)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownTankDuelBubble = (text, room.matchId)
        tankDuelInviteQueue.removeFirst()
        return true
    }

    func drainTankDuelInvitesIfNeeded() {
        guard tankDuelDrainTask == nil, !tankDuelInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        tankDuelDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.tankDuelInviteQueue.isEmpty else { break }
                self.showNextTankDuelInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.tankDuelDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 탱크 1:1 신청 펌프가 돌고 있는가.
    var isDrainingTankDuelInvites: Bool { tankDuelDrainTask != nil }

    /// 시작 주의를 넣고 펌프를 돌린다. `TankDuelStore.onAttention` 이 부른다.
    func enqueueTankDuelAttention(_ attention: TankDuelAttention) {
        pendingTankDuelAttention = attention
        drainTankDuelAttentionIfNeeded()
    }

    /// 주의가 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓 · 같은 판이 진행 중이어야 한다.
    static func tankDuelAttentionIsCurrent(_ attention: TankDuelAttention, in duel: TankDuelStore) -> Bool {
        guard !duel.isWindowVisible || duel.isWindowOccluded, let match = duel.match, !match.isFinished else { return false }
        switch attention {
        case .matchStarted(let matchID, _): return match.id == matchID
        }
    }

    @discardableResult
    func showPendingTankDuelAttentionBubble() -> Bool {
        guard let attention = pendingTankDuelAttention else { return false }
        guard Self.tankDuelAttentionIsCurrent(attention, in: store.tankDuel) else {
            pendingTankDuelAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        guard case .matchStarted(let matchID, let name) = attention else { return false }
        let text = TankDuelInviteText.startBubbleText(name: name)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownTankDuelBubble = (text, matchID)
        pendingTankDuelAttention = nil
        return true
    }

    func drainTankDuelAttentionIfNeeded() {
        guard tankDuelAttentionTask == nil, pendingTankDuelAttention != nil else { return }
        let tick = messageBubbleSleep
        tankDuelAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingTankDuelAttention != nil else { break }
                self.showPendingTankDuelAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.tankDuelAttentionTask = nil
        }
    }

    /// 지금 **누를 수 있는** 탱크 1:1 말풍선의 화면 사각형(아니면 nil).
    func tankDuelBubbleScreenRect() -> NSRect? {
        guard tankDuelBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 탱크 1:1 말풍선이 열 판 id. 문구와 id 를 **함께** 본다(같은 글자의 다른 말풍선을 이 문으로 열지 않게).
    func tankDuelBubbleMatchID() -> String? {
        guard onOpenTankDuel != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownTankDuelBubble, shown.text == text { return shown.matchID }
        return nil
    }

    // MARK: - 1:1 알까기 말풍선 (길건너 묶음의 형제 — alkkagi/v2 SPEC §6 #2)
    //
    // ★ 1:1 알까기 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 문 하나뿐이다. 받은 신청의 TTL 은 60초이고
    //   푸시가 없다 — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청을 아는 세 표면이다. 한 수 30초라 차례 말풍선이 없으면 창을 닫아 둔
    //   사람은 세 번 넘겨 판돈을 잃는다.
    // 문구 글자는 여기 쓰지 않는다 — 맥 문구 집 `AlkkagiText`(AlkkagiInviteBanner.swift) 한 곳이다. 판돈은 늘 "루비 N"(💎 금지 — VC-7).

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `AlkkagiOnlineStore.onInviteArrived` 가 부른다.
    func enqueueAlkkagiInvite(_ invite: AlkkagiInvite) {
        guard !alkkagiInviteQueue.contains(where: { $0.id == invite.id }) else { return }
        alkkagiInviteQueue.append(invite)
        drainAlkkagiInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃·계정 전환).
    func clearAlkkagiInvites() {
        alkkagiInviteQueue.removeAll()
        shownAlkkagiInvite = nil
        pendingAlkkagiAttention = nil
        shownAlkkagiAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 받은 신청은 **여럿**일 수 있다 — 살아 있음은 스토어가 화면에 보이는 받은 신청 전부로 판정한다(테트리스형).
    /// 만료는 서버 시각(`expires_at_ms`)과 이 기기 시계로 본다 — 스토어 타이머가 목록에서 걷기 전의 틈만 메운다.
    @discardableResult
    func showNextAlkkagiInviteBubble(now: Date = Date()) -> Bool {
        let alive = Set(store.alkkagi.visibleIncomingInvites.map(\.id))
        let nowMs = now.timeIntervalSince1970 * 1_000
        alkkagiInviteQueue.removeAll { $0.expiresAtMs <= nowMs || !alive.contains($0.id) }
        guard let invite = alkkagiInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = AlkkagiText.inviteBubbleText(name: invite.opponent.displayName, stake: invite.stake)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownAlkkagiInvite = (text, invite.id)
        alkkagiInviteQueue.removeFirst()
        return true
    }

    func drainAlkkagiInvitesIfNeeded() {
        guard alkkagiDrainTask == nil, !alkkagiInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        alkkagiDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.alkkagiInviteQueue.isEmpty else { break }
                self.showNextAlkkagiInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.alkkagiDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 1:1 알까기 신청 펌프가 돌고 있는가.
    var isDrainingAlkkagiInvites: Bool { alkkagiDrainTask != nil }

    /// 지금 **누를 수 있는** 1:1 알까기 말풍선(신청·시작·차례)의 화면 사각형(아니면 nil).
    func alkkagiInviteBubbleScreenRect() -> NSRect? {
        guard alkkagiBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 1:1 알까기 말풍선이 열 판 id. 문구와 id 를 **함께** 본다.
    func alkkagiBubbleMatchID() -> String? {
        guard onOpenAlkkagi != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownAlkkagiAttention, shown.text == text { return shown.matchID }
        if let shown = shownAlkkagiInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// 시작 · 내 차례 말풍선 문구(순수). 글자는 맥 문구 집 `AlkkagiText` 한 곳이다 — 차례 말풍선은 상대가 쏴서 넘어왔을 때만
    /// 이름을 싣는다(스토어가 그 밖은 빈 이름으로 보낸다 — VC-20).
    nonisolated static func alkkagiAttentionBubbleText(_ attention: AlkkagiAttention) -> String {
        switch attention.kind {
        case .matchStarted: return AlkkagiText.matchStartedText(name: attention.opponentName)
        case .myTurn: return AlkkagiText.myTurnText(shooterName: attention.opponentName)
        }
    }

    /// 시작 · 차례 알림을 넣고 펌프를 돌린다. `AlkkagiOnlineStore.onAttention` 이 부른다.
    func enqueueAlkkagiAttention(_ attention: AlkkagiAttention) {
        pendingAlkkagiAttention = attention
        drainAlkkagiAttentionIfNeeded()
    }

    @discardableResult
    func showPendingAlkkagiAttentionBubble() -> Bool {
        guard let attention = pendingAlkkagiAttention else { return false }
        guard Self.alkkagiAttentionIsCurrent(attention, in: store.alkkagi) else {
            pendingAlkkagiAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.alkkagiAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownAlkkagiAttention = (text, attention.matchID)
        pendingAlkkagiAttention = nil
        return true
    }

    /// 알림이 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다 — 열린 채 가려진
    /// 창은 말하지 못하므로 사실로 남긴다, 스토어 말풍선 문과 같은 기준 `!visible || occluded`). 같은 판이 진행 중이어야 하고, 차례
    /// 알림은 아직 '조준 · 내 차례'여야 한다 — **넘어온 원인은 묻지 않는다**(상대 쏘기 · 상대 시간 넘김 · 배치 끝, VC-20).
    static func alkkagiAttentionIsCurrent(_ attention: AlkkagiAttention, in alkkagi: AlkkagiOnlineStore) -> Bool {
        guard !alkkagi.isWindowVisible || alkkagi.isWindowOccluded, let match = alkkagi.match,
              match.id == attention.matchID, match.phase != .finished else { return false }
        switch attention.kind {
        case .matchStarted: return true
        case .myTurn: return AlkkagiOnlineStore.isMyAim(match)
        }
    }

    func drainAlkkagiAttentionIfNeeded() {
        guard alkkagiAttentionTask == nil, pendingAlkkagiAttention != nil else { return }
        let tick = messageBubbleSleep
        alkkagiAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingAlkkagiAttention != nil else { break }
                self.showPendingAlkkagiAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.alkkagiAttentionTask = nil
        }
    }

    // MARK: - 아잉 윷놀이 말풍선 (마작 초대 말풍선의 형제)
    //
    // ★ 아잉 윷놀이 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 · 팝오버 배너 · 이 말풍선뿐이다. 받은 초대는 방 TTL(10분)
    //   안에서만 살고 푸시가 없다 — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 초대를 아는 세 표면이다.
    // 문구 글자는 여기 쓰지 않는다 — 맥 문구 집 `YutInviteText`(YutInviteBanner.swift)와 코어 `YutNoticeText` 한 곳이다.

    /// 새 받은 초대를 큐에 넣고 펌프를 돌린다(같은 방 id 는 한 번만). `YutStore.onInviteArrived` 가 부른다.
    func enqueueYutInvite(_ room: YutRoom) {
        guard !yutInviteQueue.contains(where: { $0.id == room.id }) else { return }
        yutInviteQueue.append(room)
        drainYutInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃 · 계정 전환).
    func clearYutInvites() {
        yutInviteQueue.removeAll()
        shownYutInvite = nil
        pendingYutAttention = nil
        shownYutAttention = nil
    }

    /// 큐 맨 앞 초대 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 살아 있음은 마작형 — 스토어가 지금 보이는 초대 목록 전체(`visibleInvites`, 만료 · 내가 앉은 방은 이미 빠짐)로 본다. 만료는 서버 시각
    /// (`expires_at_ms`)과 스토어 시계 추정으로도 본다 — 스토어 타이머가 목록에서 걷기 전의 틈만 메운다.
    @discardableResult
    func showNextYutInviteBubble() -> Bool {
        let yut = store.yut
        let alive = Set(yut.visibleInvites.map(\.id))
        let nowMs = yut.estimatedServerNowMs
        yutInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.id) }
        guard let room = yutInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = YutInviteText.bubbleText(name: room.host?.name)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownYutInvite = (text, room.id)
        yutInviteQueue.removeFirst()
        return true
    }

    func drainYutInvitesIfNeeded() {
        guard yutDrainTask == nil, !yutInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        yutDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.yutInviteQueue.isEmpty else { break }
                self.showNextYutInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.yutDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 아잉 윷놀이 초대 펌프가 돌고 있는가.
    var isDrainingYutInvites: Bool { yutDrainTask != nil }

    /// 지금 **누를 수 있는** 아잉 윷놀이 초대 말풍선의 화면 사각형(아니면 nil).
    func yutInviteBubbleScreenRect() -> NSRect? {
        guard yutBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 아잉 윷놀이 말풍선이 열 방 id. 문구와 id 를 **함께** 본다(같은 글자의 다른 말풍선을 이 문으로 열지 않게).
    func yutBubbleMatchID() -> String? {
        guard onOpenYut != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownYutAttention, shown.text == text { return shown.matchID }
        if let shown = shownYutInvite, shown.text == text { return shown.matchID }
        return nil
    }

    /// 시작 · 내 차례 말풍선 문구(순수). 글자는 맥 문구 집 `YutInviteText` 한 곳이다.
    nonisolated static func yutAttentionBubbleText(_ attention: YutAttention) -> String {
        switch attention.kind {
        case .matchStarted: return YutInviteText.matchStartedText(name: attention.opponentName)
        case .myTurn: return YutInviteText.myTurnText(name: attention.opponentName)
        }
    }

    /// 시작 · 차례 알림을 넣고 펌프를 돌린다(가장 최근 것 하나만 — 두 수 전의 "내 차례"는 거짓이다). `YutStore.onAttention` 이 부른다.
    func enqueueYutAttention(_ attention: YutAttention) {
        pendingYutAttention = attention
        drainYutAttentionIfNeeded()
    }

    /// 기다리는 알림을 띄운다(띄웠으면 true). 띄우기 직전에 스토어로 아직 사실인지 다시 본다 — 아니면 버린다.
    @discardableResult
    func showPendingYutAttentionBubble() -> Bool {
        guard let attention = pendingYutAttention else { return false }
        guard store.yut.attentionIsCurrent(attention) else {
            pendingYutAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = Self.yutAttentionBubbleText(attention)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownYutAttention = (text, attention.matchID)
        pendingYutAttention = nil
        return true
    }

    func drainYutAttentionIfNeeded() {
        guard yutAttentionTask == nil, pendingYutAttention != nil else { return }
        let tick = messageBubbleSleep
        yutAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingYutAttention != nil else { break }
                self.showPendingYutAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.yutAttentionTask = nil
        }
    }

    // MARK: - 아잉 줄다리기 말풍선 (윷 초대 말풍선의 형제)
    //
    // ★ 아잉 줄다리기 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 · 팝오버 배너 · 이 말풍선뿐이다. 받은 신청는 신청 유효(1분)
    //   안에서만 살고 푸시가 없다 — 이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청을 아는 세 표면이다.
    // 문구 글자는 여기 쓰지 않는다 — 맥 문구 집 `TugInviteText`(TugInviteBanner.swift)와 코어 `TugNoticeText` 한 곳이다.

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `TugStore.onInviteArrived` 가 부른다.
    func enqueueTugInvite(_ room: TugInviteRow) {
        guard !tugInviteQueue.contains(where: { $0.matchId == room.matchId }) else { return }
        tugInviteQueue.append(room)
        drainTugInvitesIfNeeded()
    }

    /// 큐를 비운다(로그아웃 · 계정 전환).
    func clearTugInvites() {
        tugInviteQueue.removeAll()
        shownTugInvite = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    /// 살아 있음은 윷 꼴 — 스토어가 지금 보이는 신청 목록 전체(`visibleInvites`, 만료 · 차단 · 내 판은 이미 빠짐)로 본다. 만료는 서버 시각
    /// (`expires_at_ms`)과 스토어 시계 추정으로도 본다 — 스토어 타이머가 목록에서 걷기 전의 틈만 메운다.
    @discardableResult
    func showNextTugInviteBubble() -> Bool {
        let tug = store.tug
        let alive = Set(tug.visibleInvites.map(\.matchId))
        let nowMs = tug.estimatedServerNowMs
        tugInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.matchId) }
        guard let room = tugInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = TugInviteText.bubbleText(name: room.from?.displayName)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownTugInvite = (text, room.matchId)
        tugInviteQueue.removeFirst()
        return true
    }

    func drainTugInvitesIfNeeded() {
        guard tugDrainTask == nil, !tugInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        tugDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.tugInviteQueue.isEmpty else { break }
                self.showNextTugInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.tugDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 아잉 줄다리기 신청 펌프가 돌고 있는가.
    var isDrainingTugInvites: Bool { tugDrainTask != nil }

    /// 지금 **누를 수 있는** 아잉 줄다리기 신청 말풍선의 화면 사각형(아니면 nil).
    func tugInviteBubbleScreenRect() -> NSRect? {
        guard tugBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 아잉 줄다리기 말풍선이 열 판 id. 문구와 id 를 **함께** 본다(같은 글자의 다른 말풍선을 이 문으로 열지 않게).
    func tugBubbleMatchID() -> String? {
        guard onOpenTug != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownTugInvite, shown.text == text { return shown.matchID }
        return nil
    }

    // MARK: - 언덕 드라이브 1:1 말풍선 (줄다리기 신청 말풍선 · 알까기 시작 주의의 형제)
    //
    // ★ 언덕 드라이브 1:1 폴링도 창이 보일 때만 돌고 창을 여는 길은 미니게임 창 사이드바 · 팝오버 배너 · 이 말풍선뿐이다. 받은 신청은
    //   1분 안에서만 살고 푸시가 없다. 시작 주의는 창이 안 보이거나 가려졌을 때만 온다(스토어 규칙 1 — 열린 채 가려진 창은 폴링이 멈춰
    //   이 말풍선이 유일한 신호다). 문구 글자는 맥 문구 집 `HillDuelInviteText` 와 코어 `HillDuelNoticeText` 한 곳이다.

    /// 새 받은 신청을 큐에 넣고 펌프를 돌린다(같은 판 id 는 한 번만). `HillDuelStore.onInviteArrived` 가 부른다.
    func enqueueHillDuelInvite(_ room: HillDuelInviteRow) {
        guard !hillDuelInviteQueue.contains(where: { $0.matchId == room.matchId }) else { return }
        hillDuelInviteQueue.append(room)
        drainHillDuelInvitesIfNeeded()
    }

    /// 큐 · 주의 · 떠 있는 기록을 비운다(로그아웃 · 계정 전환).
    func clearHillDuelBubbles() {
        hillDuelInviteQueue.removeAll()
        shownHillDuelBubble = nil
        pendingHillDuelAttention = nil
    }

    /// 큐 맨 앞 신청 1건을 말풍선으로 띄우고 큐에서 뺀다(띄웠으면 true). **못 띄우면 큐를 건드리지 않는다.**
    @discardableResult
    func showNextHillDuelInviteBubble() -> Bool {
        let hill = store.hillDuel
        let alive = Set(hill.visibleInvites.map(\.matchId))
        let nowMs = hill.estimatedServerNowMs
        hillDuelInviteQueue.removeAll { ($0.expiresAtMs.map { $0 <= nowMs } ?? false) || !alive.contains($0.matchId) }
        guard let room = hillDuelInviteQueue.first else { return false }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        let text = HillDuelInviteText.bubbleText(name: room.from?.displayName)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownHillDuelBubble = (text, room.matchId)
        hillDuelInviteQueue.removeFirst()
        return true
    }

    func drainHillDuelInvitesIfNeeded() {
        guard hillDuelDrainTask == nil, !hillDuelInviteQueue.isEmpty else { return }
        let tick = messageBubbleSleep
        hillDuelDrainTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, !self.hillDuelInviteQueue.isEmpty else { break }
                self.showNextHillDuelInviteBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.hillDuelDrainTask = nil
        }
    }

    /// 헤드리스 검증 지점: 언덕 드라이브 1:1 신청 펌프가 돌고 있는가.
    var isDrainingHillDuelInvites: Bool { hillDuelDrainTask != nil }

    /// 시작 주의를 넣고 펌프를 돌린다. `HillDuelStore.onAttention` 이 부른다.
    func enqueueHillDuelAttention(_ attention: HillDuelAttention) {
        pendingHillDuelAttention = attention
        drainHillDuelAttentionIfNeeded()
    }

    /// 주의가 아직 사실인가(순수 판정 — 스토어 상태만 읽는다). 창이 보이고 안 가려졌으면 거짓이다(화면이 이미 말한다 — 열린 채 가려진
    /// 창은 말하지 못하므로 사실로 남긴다, 스토어 말풍선 문과 같은 기준 `!visible || occluded`). 같은 판이 진행 중이어야 한다.
    static func hillDuelAttentionIsCurrent(_ attention: HillDuelAttention, in hill: HillDuelStore) -> Bool {
        guard !hill.isWindowVisible || hill.isWindowOccluded, let match = hill.match, !match.isFinished else { return false }
        switch attention {
        case .matchStarted(let matchID, _): return match.id == matchID
        }
    }

    @discardableResult
    func showPendingHillDuelAttentionBubble() -> Bool {
        guard let attention = pendingHillDuelAttention else { return false }
        guard Self.hillDuelAttentionIsCurrent(attention, in: store.hillDuel) else {
            pendingHillDuelAttention = nil
            return false
        }
        guard !isUltraActive, engine.greetingText == nil else { return false }
        if case .playing = engine.state { return false }
        guard case .matchStarted(let matchID, let name) = attention else { return false }
        let text = HillDuelInviteText.startBubbleText(name: name)
        if shouldBeVisible && panel.isVisible {
            guard engine.request(.poked(bubbleText: text)) else { return false }
        } else {
            guard beginPeek(.poked(bubbleText: text)) else { return false }
        }
        shownHillDuelBubble = (text, matchID)
        pendingHillDuelAttention = nil
        return true
    }

    func drainHillDuelAttentionIfNeeded() {
        guard hillDuelAttentionTask == nil, pendingHillDuelAttention != nil else { return }
        let tick = messageBubbleSleep
        hillDuelAttentionTask = Task { @MainActor [weak self] in
            while true {
                guard let self, !Task.isCancelled, self.pendingHillDuelAttention != nil else { break }
                self.showPendingHillDuelAttentionBubble()
                await tick(Self.messageBubbleTickSeconds)
            }
            self?.hillDuelAttentionTask = nil
        }
    }

    /// 지금 **누를 수 있는** 언덕 드라이브 1:1 말풍선의 화면 사각형(아니면 nil).
    func hillDuelBubbleScreenRect() -> NSRect? {
        guard hillDuelBubbleMatchID() != nil else { return nil }
        return OverlayMessageBubble.screenRect(inPanelFrame: panel.frame)
    }

    /// 지금 떠 있는 언덕 드라이브 1:1 말풍선이 열 판 id. 문구와 id 를 **함께** 본다(같은 글자의 다른 말풍선을 이 문으로 열지 않게).
    func hillDuelBubbleMatchID() -> String? {
        guard onOpenHillDuel != nil, !isUltraActive, let text = engine.greetingText else { return nil }
        if let shown = shownHillDuelBubble, shown.text == text { return shown.matchID }
        return nil
    }

    // MARK: - 울트라 찌르기 수신(전체화면 격발 5초)

    /// 울트라 말풍선 문구(순수 함수). 같은 배치에 일반 찔림이 섞여 있으면 인원수만 덧붙인다.
    nonisolated static func ultraBubbleText(name: String, otherCount: Int) -> String {
        otherCount > 0 ? "\(name)님의 울트라 찌르기! (외 \(otherCount)명)" : "\(name)님의 울트라 찌르기!"
    }

    /// 울트라가 덮을 패널 프레임(순수 함수). **visibleFrame 이 아니라 frame 이다** — 요구는 "화면 정중앙을
    /// 싹 덮는다"이고 visibleFrame 을 쓰면 메뉴바·독 자리만큼 중심이 밀려 정중앙에 안 선다.
    /// 메뉴바/독은 우리(.floating)보다 높은 레벨이라 frame 을 써도 그것들을 '가리는' 부작용은 없고,
    /// 오히려 메뉴바 아이콘이 살아 있어 클릭을 막는 5초 안에도 사용자의 탈출로가 남는다.
    nonisolated static func ultraPanelFrame(in screenFrame: NSRect) -> NSRect { screenFrame }

    /// 울트라 전 프레임으로 되돌릴 수 있는가(그 프레임이 아직 어떤 화면과 겹치는가). 5초 사이에 모니터를
    /// 뽑거나 해상도가 바뀌면 저장 프레임이 허공을 가리키므로, 겹침이 없으면 기본 재배치로 떨어진다.
    /// 이 판정이 없으면 캐릭터가 존재하지 않는 좌표로 복귀해 재실행 전까지 영영 안 보인다.
    nonisolated static func canRestore(frame: NSRect, screens: [NSRect]) -> Bool {
        screens.contains { $0.intersects(frame) }
    }

    /// 울트라 수신: 패널을 화면 전체로 넓히고 5초간 발광시킨 뒤 **정확히 원래대로** 되돌린다.
    /// 캐릭터 표시를 꺼 둔 사용자에게도 재생한다 — take_pokes 가 이미 원자 소비했고 보낸이는 하루치 몫을
    /// 태웠으므로 여기서 버리면 영영 사라진다(강등하지 않는다는 사용자 결정).
    /// `characterID` 는 **찌른 사람의 착용 캐릭터**다(없거나 모르는 ID 면 내 캐릭터 그대로 격발한다).
    /// 기본값 nil 이라 이 뜻을 모르는 기존 호출부는 한 글자도 안 바뀐다.
    private func beginUltraTakeover(text: String, characterID: String? = nil) {
        // 보드는 격발 시작과 함께 화면에서 비킨다(전체화면 연출 위에 겹칠 수 없다). 입력 중이던 글은
        // 보드 컨트롤러가 들고 있으므로 사라지지 않는다 — 그래서 여기서 닫아도 안전하다.
        onUltraBegan?()
        let isRefresh = isUltraActive
        ultraTask?.cancel()
        // peek 이 소유하던 지연 퇴장은 무효 — 울트라가 창 수명을 가져간다(안 끄면 8초 뒤 peek 의
        // orderOut 이 뒤늦게 끼어들어 격발 중인 전체화면을 지운다).
        pokePeekTask?.cancel(); pokePeekTask = nil
        // ★ farewell 워치독도 반드시 끈다. 직접 누른 근무 종료는 flushPokesOnWorkEnd 로 꼬리 찔림을 한 번 더
        //   회수하는데, 그 응답이 0.55초(farewellHideDeadline) 안에 오면 여기서 전체화면을 띄운 직후
        //   finishHide 가 orderOut 해 5초짜리 울트라가 0.5초 만에 지워진다 — 보낸 사람의 몫이 그대로 증발한다.
        farewellTask?.cancel(); farewellTask = nil
        // 드래그 중에 울트라가 오면 아래 removeMouseMoveMonitor 가 isDragCandidate 를 내려 handleMouseUp
        // 가드가 막히고 saveOffset 이 영영 안 불린다 → 방금 옮긴 자리가 영속되지 않아 다음 reposition 에서
        // 원위치로 튄다.
        if isDragCandidate && didDrag { saveOffset() }

        // ★ 마감의 기준 시각은 화면을 덮기 **직전**에 잡는다. 아래 `panel.setFrame` 은 3D 뷰가 한 번도
        //   마운트되지 않은 경로(캐릭터를 꺼 둔 사용자에게 울트라가 오는 배달 계약 — 바로 아래 doc 참고)에서
        //   USDZ 로드 + 감은눈 텍스처 생성을 **동기로** 돌려 메인 스레드를 멈춘다(같은 머신 실측:
        //   release 0.130s / debug 3.456s). 마감을 그 뒤에 잡으면 블로킹 시간만큼 상한이 통째로 밀려
        //   실측 총 8.68초 — "격발은 최대 ultraSeconds + grace" 라는 계약이 느린 기기에서만 조용히 깨진다.
        let takeoverStart = Date()

        // ★ 격발을 **세우는 동안** updateWorking 래치를 잡는다(저장·복원). 세우는 도중 AppKit·SwiftUI 가 밀린 `.onChange` 를
        //   동기로 흘리면(표시 직전 수리의 flush · 새로 만든 창의 첫 orderFront — OverlaySpaceRebuildTests RP1 실측) 그 호출이
        //   "격발 중 근무 전이"로 보고 반쯤 선 격발을 철거한 뒤, 이 함수가 남은 줄(덮은 뒤 갈아입기 · 울트라 동작)을 원복 상태 없이
        //   그대로 이어 갔다 — 보낸 사람 캐릭터가 원복되지 않는 등 반쪽 상태가 남는다. 삼킨 전이는 아래에서 **다 세운 뒤에**
        //   스토어와 맞춘다(삼킨 것이 있을 때만) — 그때는 격발을 정상 경로(endUltraTakeover)로 접는다(updateWorking 의 기존 계약).
        let outerLatch = isUpdatingWorking
        let swallowedBefore = reentrantUpdatesSwallowed
        if !isRefresh {
            isUpdatingWorking = true
            defer { isUpdatingWorking = outerLatch }
            // 걸린 채 남은 렌더 정지 사유를 걷는다(설계 §3.3) — 숨김 상태에서 받은 울트라는 깜빡임 tick 이 없다.
            // 아래 표시 직전 갱신보다 **앞**이다: 걸린 화면 슬립 사유가 남아 있으면 그 갱신이 '세션 못 씀'으로 건너뛴다.
            reconcileStaleRenderSuspension()
            // ★ 숨어 있던 창이 Space 소속을 잃었으면 **덮기 전에** 고친다(설계 §3.2). 크롬 전체 화면에서 받은 울트라가
            //   첫 프레임부터 보이게 하는 유일한 자리다 — 사후 감지로만 하면 격발 5초 중 1.5초 이상을 잃는다.
            //   갈아입기보다 앞인 이유: 재생성은 호스팅 뷰를 새 창으로 옮기는데, 옮긴 뒤에 갈아입어야 붙잡는 씬이 같다.
            // ★ 그리고 **원복 상태(`ultraRestoreState`)를 세우기 전**이다. 수리가 updateWorking 을 되부르면(1단 flush 가 흘린 SwiftUI
            //   onChange · 2단의 스토어 대조) 그 호출은 "격발 중 근무 전이"로 보고 반쯤 세운 격발을 철거한다 — 그 뒤 이 함수가 화면을
            //   덮으면 원복할 사람이 없는 전체 화면 창이 남았다(리뷰 재현). 갱신 자신도 래치를 잡지만, 격발이 아직 없는 세계에서
            //   고치면 어느 쪽이 뚫려도 격발은 그 뒤에 **최종 창과 프레임으로** 세워진다.
            let wasHidden = !panel.isVisible
            if wasHidden { refreshPanelBeforeShowingIfDegraded(.ultraStart) }
            ultraRestoreState = UltraRestoreState(
                frame: panel.frame,
                hadMouseMonitor: mouseMoveMonitor != nil,
                startedAt: takeoverStart
            )
            // A1 히트-스루 기계를 떼고(60Hz 토글 중단) 클릭 통과를 **true 로 못 박는다** = 가리되 막지 않는다.
            //
            // 한때 false(패널이 클릭을 먹어 화면을 실제로 막음)로 두었다가 되돌렸다. 실사용 확인 결과
            // 화면만 한 패널이 이벤트를 먹으면 **캐릭터 뒤만이 아니라 화면 전체**의 클릭과 **스크롤까지**
            // 5초 동안 죽는다 — 연출 하나가 남의 작업을 통째로 멈추는 것은 과하다는 판단.
            // 못 박기 자체는 그대로 필요하다: 화면을 덮은 거대 몸체 위에서 updateHitThrough 는 커서 위치마다
            // 값을 뒤집어 "막다 말다" 하는 최악을 만든다. 값만 반대로, 고정은 유지한다.
            removeMouseMoveMonitor()
            pinIgnoresMouseEvents(true)
            engine.invalidateBodyHitCache()   // 뷰 크기가 바뀌면 캐시된 투영 rect 는 옛 좌표계의 거짓말이다
            engine.isUltraActive = true
            engine.renderActive = true
            // ★ display: **false** 여야 한다. true 면 AppKit 이 여기서 표시 패스를 강제하고, 그 패스가
            //   SwiftUI 루트 뷰를 평가해 `.onChange(of: store.snapshot.isWorking, initial: true)` 를
            //   **이 함수 한복판에서 되부른다** → onWorkingChange → updateWorking → endUltraTakeover.
            //   즉 방금 세운 격발이 자기 자신의 그리기 때문에 즉시 철거되고(프레임·못박기·엔진 전부 원복),
            //   보낸 사람은 하루 몫을 태운 채 아무 일도 일어나지 않는다. 프레임 값은 이 줄에서 이미
            //   확정되고 다시 그리는 것만 다음 런루프로 밀리므로(한 프레임), 5초짜리 연출에는 무해하다.
            // ★ **갈아입기가 덮기보다 먼저다**(v0.3.21). 예전엔 아래 setFrame 으로 화면을 먼저 덮고 그 뒤에 갈아입었다 —
            //   setFrame 이 그 자리에서 SCNView 를 전체화면으로 키우므로, 교체가 끝날 때까지 **내 캐릭터가 전체화면으로**
            //   보였다(신고: "기존 아잉이가 0.5초 정도 떴다가 바꾼 캐릭터로 변경되어서 울트라찌르기 동작했어").
            //   캐릭터가 이미 서 있는 사용자(근무 중 흔한 경우)는 여기서 교체와 GPU 준비까지 끝낸 뒤 덮는다.
            //
            // ★ **nil 이어도 반드시 부른다.** `if let` 으로 감싸면 보낸 사람이 캐릭터를 안 고른 경우
            //   (= 캐릭터 이전 버전을 쓰는 사람 전부) 교체가 통째로 생략되어 **내 캐릭터가 나를 덮친다.**
            //   nil 은 "안 바꿈"이 아니라 "아잉"이다 — 판정은 applyUltraCharacter 안에 한 곳만 둔다.
            //   (Space 소속 표시 직전 갱신은 이 블록 맨 앞, 원복 상태보다 먼저 끝났다.)
            applyUltraCharacter(characterID)
            onUltraWillCoverScreen?()
            panel.setFrame(Self.ultraPanelFrame(in: ultraScreenFrame()), display: false)
            panel.orderFrontRegardless()
            if wasHidden { panelHasBeenOrderedIn = true }
            // ★ 그리고 **덮은 뒤에 한 번 더** 부른다. 캐릭터를 꺼 둔 사용자는 씬이 위 setFrame 안에서 처음 서므로
            //   (지연 마운트 — hasEverShown 래치) 첫 호출은 붙잡을 씬이 없어 조용히 실패했다. 이미 갈아입었으면 no-op 이다.
            //   리액션 요청보다는 **앞**이어야 한다: 재-attach 가 재생 중인 리액션을 처음부터 되재생하므로,
            //   아래 ultraPoked 를 먼저 걸면 그 5초짜리가 교체 직후 다시 시작된다.
            applyUltraCharacter(characterID)
        }
        engine.request(.ultraPoked(bubbleText: text))
        armUltraRestore(startedAt: takeoverStart)
        if !outerLatch && reentrantUpdatesSwallowed != swallowedBefore { scheduleDeferredVisibilityReconcile() }
        // 울트라를 받을 때마다 한 줄(반론 (c) 판별 로그): 그 순간 창이 지금 Space 에 있었는가. "울트라가 안 보였다"는 다음 신고를
        // 창 소속(이 로그가 no) · 렌더러(yes 인데 안 보임)로 바로 가른다. 재수신은 확인을 다시 걸지 않는다(창이 그대로다).
        logPanelPresence(isRefresh ? "ultra refresh" : "ultra received")
        if !isRefresh { scheduleSpaceCheck(.ultraStart) }
    }

    /// 격발 동안 발신자 캐릭터로 갈아입는다. **떼어낸 내 캐릭터 노드를 그대로 들고 있다가** 원복 때 도로 붙인다
    /// (다시 만들면 아잉은 USDZ 재로드 + 감은눈 굽기가 메인 스레드에서 또 돈다 — 5초 안에 두 번이다).
    ///
    /// 갈아입지 않는 갈래가 셋이고 **전부 조용하다**(throw 없음): 모르는 ID · 이미 그 캐릭터 · 씬을 못 잡음.
    /// 셋 다 "내 캐릭터로 격발"이라는 멀쩡한 결과로 떨어진다.
    /// 격발 5초 동안 **보낸 사람의** 캐릭터로 갈아입힌다.
    ///
    /// ★ `id` 가 nil 이거나 이 빌드가 모르는 값이면 **아잉**이다 — 내 캐릭터가 아니다.
    ///   · nil = 보낸 사람이 아직 안 골랐다. **캐릭터 이전 버전을 쓰는 사람이 전부 여기 해당한다.**
    ///   · 모르는 값 = 내가 구버전이고 상대가 새 캐릭터를 산 경우. 접는 규칙은 `CharacterSelection`
    ///     ("모르는 id 는 아잉으로 접는다")과 같아야 한다 — 두 곳이 갈리면 한쪽만 이상하게 보인다.
    ///   두 경우에 내 캐릭터를 그대로 두면 **남이 나를 찔렀는데 내 캐릭터가 나를 덮치는** 화면이 된다
    ///   (실사용 신고 2026-09-13: "캐릭터 출시 안 한 버전 쓰는 사람이 찔렀는데 내 캐릭터로 떴다").
    /// 격발에 세울 캐릭터를 고른다(**순수 함수** — 씬 없이 테스트한다).
    /// nil·모르는 id 는 전부 **아잉**이다. 판정이 여기 한 곳뿐이어야 호출부가 `if let` 으로 감싸
    /// 통째로 건너뛰는 사고가 안 난다(아래 applyUltraCharacter 주석의 그 신고).
    @MainActor
    static func ultraCharacter(for id: String?, catalog: CharacterCatalog) -> CharacterManifest {
        id.flatMap { catalog.manifest(id: $0) } ?? CharacterCatalog.builtInAing
    }

    private func applyUltraCharacter(_ id: String?) {
        let manifest = Self.ultraCharacter(for: id, catalog: CheckCharacter3DScene.catalog)
        // **지금 붙어 있는 씬**에 이미 그 캐릭터가 서 있으면 할 일이 없다. 두 경우가 여기로 온다: 내가 이미 그 캐릭터인
        // 흔한 경우(아잉 ↔ 아잉), 그리고 덮기 전에 이미 갈아입었고 씬이 그대로인 경우(덮은 뒤의 두 번째 호출).
        guard manifest.id != engine.currentCharacterID else { return }
        // 씬이 없으면(뷰 미마운트) 조용히 실패한다 — 덮은 뒤의 두 번째 호출이 방금 선 씬에서 다시 시도한다.
        guard let previous = engine.swapCharacter(to: manifest) else { return }
        // ★ 이미 떼어 둔 노드가 있는데 또 갈아입었다면 **씬이 그 사이 새로 섰다**(덮는 순간 뷰가 마운트돼 내 캐릭터로
        //   태어났다). 원복이 붙일 대상은 **지금 씬에서 방금 뗀 노드**다 — 옛 씬의 노드는 붙일 자리가 없다.
        //   예전의 `guard ultraStashedCharacter == nil` 은 여기서 교체를 막아, 새 씬에 내 캐릭터가 5초 내내 남았다
        //   (V0321 재수신 테스트가 잡았다). 재수신(5초 재시작)은 이 함수를 아예 부르지 않으므로
        //   "재수신은 첫 교체를 유지한다"는 그대로다.
        ultraStashedCharacter = previous
    }

    /// 정상 원복 타이머 + **독립 워치독**을 함께 건다(재수신이면 둘 다 리셋 = 5초 재시작).
    ///
    /// 두 태스크를 나누는 이유: 격발은 화면을 막으므로 원복 실패가 곧 "사용자가 화면을 잃는" 사고다.
    /// 한 태스크만 두면 그 태스크의 취소·유실이 곧 영구 차단이다. 워치독은 deadline 이라는 **값**을 보고
    /// 판정하므로(태스크 상태가 아니라), 늦게 깨어나도 반드시 걷어낸다.
    ///
    /// `start` 는 **격발이 시작된 시각**이다(이 함수가 불린 시각이 아니다 — beginUltraTakeover 주석 참고).
    ///
    /// 재수신마다 마감이 뒤로 밀리는 것에 **총 상한을 두지 않는다**(예: 최초 시작 + 15초). 근거 셋:
    ///  ① 격발은 가리기이지 막기가 아니다(클릭 통과를 true 로 못 박는다) — 오래 덮여도 사용자가 화면을
    ///     잃지 않는다. 즉 상한이 막아 줄 '치명 사고'가 없다.
    ///  ② 상한은 마지막 보낸이의 하루 몫을 0.x초로 잘라 **복구되지 않는 손실**을 만든다. 이 파일이
    ///     재통지·farewell 워치독·peek 퇴장을 하나씩 막아 온 이유가 전부 그 손실을 막기 위해서였다.
    ///  ③ 상한이 걷힌 직후 도착한 울트라는 **새 격발**을 시작하므로 릴레이 자체를 막지도 못한다 —
    ///     얻는 것은 짧은 '숨' 한 번뿐이다.
    /// 격발이 다시 클릭을 먹게 되면(=①이 무너지면) 그때는 총 상한을 반드시 둔다.
    private func armUltraRestore(startedAt start: Date) {
        ultraGeneration &+= 1
        let generation = ultraGeneration
        // 마감의 유일한 근거를 여기서 다시 찍는다(재수신이면 5초 재시작 = 마감도 그만큼 뒤로).
        // 값 자체는 원복 상태 안에 있으므로 "격발 중인데 마감이 없다"는 조합이 생기지 않는다.
        ultraRestoreState?.startedAt = start
        guard let deadline = ultraDeadline else { return }
        let duration = ultraDurationSeconds
        // 워치독은 고정 상수가 아니라 **마감까지 남은 시간**만 잔다. 고정 상수로 자면 마감을 앞당겨 잡아 봐야
        // 실제 원복은 (블로킹 시간 + 상수) 뒤라 상한이 그대로 밀린다 — 마감을 '기록'만 하고 '집행'하지 않는 꼴.
        // 마운트 블로킹이 이미 마감을 넘겼다면 0 이 되어 즉시 걷는다. 그 지경이면 앱이 이미 수 초 얼어 있었고,
        // "격발은 최대 6초"라는 계약이 연출보다 우선한다.
        let remaining = max(0, deadline.timeIntervalSinceNow)

        // 수면은 잠들기 **전에** 꺼내 둔다(자는 동안 컨트롤러를 붙들지 않게 — weak 로 끊는 이유가 사라진다).
        // 보드 컨트롤러의 undoTask 가 유예 값을 먼저 꺼내는 것과 같은 이유다.
        let sleep = ultraSleep
        let watchdogSleep = ultraWatchdogSleep

        ultraTask?.cancel()
        ultraTask = Task { @MainActor [weak self] in
            await sleep(duration)
            guard let self, !Task.isCancelled else { return }
            self.endUltraTakeover()
        }

        ultraWatchdogTask?.cancel()
        ultraWatchdogTask = Task { @MainActor [weak self] in
            await watchdogSleep(remaining)
            // 세대 검사가 취소 검사를 대신한다. 재수신으로 갈아탄 뒤 취소된 옛 워치독은 즉시 깨어나므로
            // Task.isCancelled 를 무시하면 방금 시작한 격발을 잘라먹는다 — 세대가 다르면 조용히 물러난다.
            guard let self, self.ultraGeneration == generation, self.isUltraActive else { return }
            // 이 세대의 지속+여유는 (연속 시계 기준) 확실히 지났다. 마감 시각 판정을 먼저 태우고,
            // 벽시계가 뒤로 조정된 극단에서 그 판정이 false 를 내더라도 **무조건** 걷어낸다 —
            // 여기서 물러나면 화면이 영영 덮인 채 남는다(이 기능의 유일한 치명 사고 모드다).
            if !self.enforceUltraDeadline(now: Date()) {
                self.endUltraTakeover()
            }
        }
    }

    /// 마감 시각이 지났으면 격발을 강제로 걷는다(멱등, 순수 판정). 워치독이 부르고, 테스트가 '정상 타이머가
    /// 죽은 세계'를 재현하려고 미래 시각으로 직접 부른다. 마감 전이면 아무것도 하지 않는다.
    @discardableResult
    func enforceUltraDeadline(now: Date) -> Bool {
        guard let deadline = ultraDeadline, isUltraActive, now >= deadline else { return false }
        endUltraTakeover()
        return true
    }

    /// 격발을 끝내고 엔진 → 프레임 → 클릭통과 → 마우스 모니터 → 표시 여부 순으로 되돌린다.
    /// **이 순서가 중요하다** — 프레임을 되돌리기 전에 모니터를 켜면 그 한 프레임 동안 거대 몸체 판정으로
    /// 클릭을 먹는다. restoresVisibility=false 는 updateWorking 전용이다(그 직후 호출자가 표시 여부를 정한다).
    func endUltraTakeover(restoresVisibility: Bool = true) {
        ultraTask?.cancel(); ultraTask = nil
        ultraWatchdogTask?.cancel(); ultraWatchdogTask = nil
        // ★ 세대를 올려 **취소된 워치독이 즉시 깨어나는** 이 저장소의 함정을 한 번 더 막는다
        //   (`try? await Task.sleep` + cancel 은 취소가 아니라 즉시 실행이다). 지금은 뒤따르는
        //   `isUltraActive` 가드가 막아 주지만, 그 가드는 "원복 상태가 이미 비었다"는 순서에 기대고 있다 —
        //   세대는 순서에 기대지 않는다.
        ultraGeneration &+= 1
        // ★ 안전밸브: 못 박기 해제는 **guard 보다 위**다. 못 박기만 걸린 채 복원 상태가 없어지는 경로가
        //   하나라도 생기면 화면이 영영 클릭을 먹는다 — 격발의 유일한 치명 사고 모드다. 못 박기가
        //   안 걸려 있으면 아무것도 하지 않는다(평시 히트-스루 값을 여기서 건드리면 커서가 몸체 위에
        //   있는 동안의 클릭 수신이 깨진다).
        if pinnedIgnoresMouseEvents != nil {
            pinIgnoresMouseEvents(nil)
            setIgnoresMouseEvents(true)
        }
        // ★ 캐릭터 원복도 **guard 보다 위**다. 아래 `guard let restore` 에는 조기 반환 경로가 있고(복원
        //   상태가 이미 비었는데 재진입), 그 뒤에 두면 내 화면에 남의 캐릭터가 영영 남는다. 이 블록이 하는 일은
        //   노드 조작뿐이라 throw 하지도 블로킹하지도 않는다 — 실패해도 위 못박기 해제와 아래 프레임 복구에
        //   아무 영향이 없다(원복 실패가 곧 사용자가 화면을 잃는 사고라는 이 함수의 전제를 지킨다).
        if let stashed = ultraStashedCharacter {
            ultraStashedCharacter = nil
            // 재-attach 전에 격발 리액션을 끊는다. 안 끊으면 attach 의 `.playing` 분기가 5초짜리 ultraPoked 를
            // **처음부터 다시** 재생한다(아래 원복 사슬이 같은 이유로 cancelActiveReaction 을 먼저 부른다).
            // 이 호출은 멱등이라 아래에서 한 번 더 불려도 아무 일도 하지 않는다.
            engine.cancelActiveReaction()
            engine.restoreCharacterNode(stashed)
        }
        guard let restore = ultraRestoreState else { return }
        ultraRestoreState = nil
        // 프레임을 줄이기 **전에** 엔진을 idle 로 못 박는다. 5초 Task 깨어남과 clock 만료(expireIfNeeded)는
        // 밀리초 차이라, 아직 .playing(.ultraPoked) 인 채로 뷰가 크기를 바꾸면 attach 의 .playing 분기가
        // 5초짜리 격발을 작은 패널에서 처음부터 다시 재생한다.
        // interruptCurrent 의 resetPose 가 포즈까지 identity 로 스냅해 잔상도 함께 지운다.
        engine.cancelActiveReaction()
        engine.isUltraActive = false
        engine.invalidateBodyHitCache()

        if Self.canRestore(frame: restore.frame, screens: NSScreen.screens.map(\.frame)) {
            // display: false 인 이유는 beginUltraTakeover 와 같다 — 표시 패스를 여기서 강제하면 SwiftUI
            // `.onChange` 가 원복 도중에 updateWorking 을 되불러, 방금 되돌린 프레임 위에 숨김 분기
            // (removeMouseMoveMonitor·orderOut)가 겹친다. 프레임 값은 이 줄에서 확정된다.
            panel.setFrame(restore.frame, display: false)
        } else {
            reposition()   // 5초 사이 모니터가 빠졌다 — 저장 오프셋으로 기본 위치 재계산.
        }
        guard restoresVisibility else {
            // 근무 종료 경로다. 캐릭터를 되살리지 않으므로 보드도 되살리지 않는다(호출자가 표시를 정한다).
            onUltraEnded?(false)
            return
        }
        if shouldBeVisible {
            panel.orderFrontRegardless()
            // 화면만 하던 프레임을 원래대로 줄인 직후다 — 그 전이가 소속을 건드리는지 진단 겸 확인한다(원인 후보 사건).
            scheduleSpaceCheck(.ultraEnd)
            if restore.hadMouseMonitor { installMouseMoveMonitor() }   // 때리기·드래그 복원
        } else {
            // 울트라 전에 숨김이었다(비근무 또는 캐릭터 표시 꺼짐) → 그대로 다시 숨긴다. peek 퇴장과 동일 계약.
            engine.greetingText = nil
            engine.renderActive = false
            panel.orderOut(nil)
        }
        // 복원 사슬의 **맨 끝**이다. 캐릭터 프레임이 제자리로 돌아온 뒤라야 보드가 그 옆 정확한 자리로 돌아간다.
        onUltraEnded?(true)
    }

    /// 울트라를 어느 화면에 띄울지. **패널이 지금 놓인 화면**이다 — 사용자가 캐릭터를 끌어다 둔 그 화면이
    /// 이 앱에 대한 시선의 기준점이고, NSScreen.main 은 키 윈도우가 없는 메뉴바 앱에서 무엇을 돌려줄지
    /// 계약이 불분명하다(reposition 이 그걸 쓰는 건 '기본 위치'라는 약한 요구라 문제가 없었을 뿐이다).
    private func ultraScreenFrame() -> NSRect {
        currentScreen(near: NSPoint(x: panel.frame.midX, y: panel.frame.midY))?.frame ?? panel.frame
    }

    /// 숨김 상태(비근무)에서 찔림을 잠깐 보여준다: 렌더를 켜고 우상단에 띄워 움찔+말풍선을 재생한 뒤,
    /// pokePeekSeconds 후 그 사이 정상 표시로 승격되지 않았으면 말풍선을 정리하고 다시 숨긴다.
    ///
    /// updateWorking 경로를 타지 않으므로 mouseMove 모니터/졸기·넛지 스케줄러가 켜지지 않는다 — peek 는 마우스를
    /// 받지 않는 순수 시각 토스트다. peek 도중 또 배치가 오면 기존 타이머를 리셋하고 새 움찔+문구로 갱신한다.
    /// engine 미-attach(12시간 미접속 후 실행 직후 등) 상태여도 request(.poked)→perform 이 말풍선은 띄우고
    /// 움찔(runReaction)만 자연 no-op 이 된다.
    ///
    /// 캐릭터 표시를 꺼 둔 사용자(isOverlayEnabled=false)에게도 peek 는 그대로 재생한다(v0.2.7 계약).
    /// take_pokes RPC 가 이미 원자적으로 소비한 찔림이라 여기서 버리면 영영 사라지고, 보낸 쪽은 성공 처리되어
    /// 쿨타임만 태운 채 수신자에게는 아무 일도 일어나지 않는다 — 그래서 표시 설정과 무관하게 8초만 보여 준다.
    ///
    /// **찔림 전용이 아니다.** 미션 보상 통지(`.ultraCharged`)도 같은 기계를 탄다 — peek 창(8초)·퇴장 규칙·
    /// 승격 처리를 두 벌로 두면 언젠가 한쪽만 어긋난다(메시지를 찔림 채널에 태운 것과 같은 판단).
    /// 그래서 문구가 아니라 **리액션 종류**를 받는다: 말풍선은 엔진의 `perform` 이 그 종류에서 만든다.
    ///
    /// ★ **엔진에 먼저 묻고, 수용됐을 때만 창을 띄운다.** 앞선 판은 `request` 의 반환값을 보지 않고 창부터
    ///   띄웠고, 그래서 재생 중이라 요청이 거부되면 **창만 떴다 지고 알맹이는 소비된 뒤**가 됐다
    ///   (showCurrentMessageBubble 주석 :946 이 그 손실을 기록해 두었다). 거부되면 여기서 아무것도 하지 않고
    ///   false 를 돌려주므로, 호출자가 "소비하지 않고 다음 기회를 기다린다"를 고를 수 있다.
    ///   진행 중이던 peek 의 퇴장 타이머도 **수용된 뒤에야** 리셋한다 — 거부됐는데 취소부터 하면
    ///   앞 peek 가 8초 뒤 스스로 물러나지 못해 창이 남는다.
    @discardableResult
    private func beginPeek(_ kind: ReactionKind) -> Bool {
        guard engine.request(kind) else { return false }
        pokePeekTask?.cancel()
        engine.renderActive = true
        reposition()
        let wasHidden = !panel.isVisible
        if wasHidden {
            // 표시 직전 두 가지(설계 §3.2·§3.3): 걸린 렌더 정지 사유 걷기, 소속을 잃은 숨은 창 고치기.
            // peek 는 깜빡임 tick 이 없는 경로라 여기서 안 하면 숨김 상태에서는 아무도 안 한다.
            reconcileStaleRenderSuspension()
            refreshPanelBeforeShowingIfDegraded(.peek)
        }
        panel.orderFrontRegardless()
        if wasHidden {
            notePanelShown(.peek)
        }
        // 근무 밖 메시지 말풍선은 누르면 그 대화가 열린다(맥 셋째 판 §3 h6 acct-3) — 이 8초 동안 말풍선 자리만 클릭을 받는다.
        armPeekBubbleClicks()
        pokePeekTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.pokePeekSeconds))
            guard let self, !Task.isCancelled else { return }
            self.pokePeekTask = nil
            self.disarmPeekBubbleClicks()
            // 그 사이 근무 시작 등으로 정상 표시가 됐으면 정상 경로가 창을 소유하므로 아무것도 하지 않는다.
            guard !self.shouldBeVisible else { return }
            self.engine.greetingText = nil
            self.engine.renderActive = false
            self.panel.orderOut(nil)
        }
        return true
    }

    /// 저장된 우상단 오프셋이 있으면 그 위치(클램프 보정)로, 없으면 메인 스크린 visibleFrame 우상단
    /// (여백 `edgeMargin`)으로 패널을 옮긴다.
    func reposition() {
        // ★ 격발 중에는 절대 140×170 으로 줄이지 않는다. 이 함수는 화면 구성 변경 통지(모니터 연결·해상도
        //   변경·독 자동숨김 토글)로도 불리는데, 그게 5초 안에 오면 패널만 구석으로 쪼그라들고
        //   isUltraActive 는 true 로 남아 **작은 창에 거대 레이아웃과 큰 말풍선이 갇힌다**(실측 재현).
        //   그냥 물러나지 않고 새 화면 기준으로 **다시 덮는** 이유: 모니터가 바뀌었다면 지금 캐릭터가 놓인
        //   그 화면을 덮는 것이 원래 의도이고(ultraScreenFrame 이 폴백 사슬을 다시 태워 사라진 화면도 흡수),
        //   물러나기만 하면 옛 화면 좌표에 걸친 프레임이 5초 내내 남는다.
        //   display:false 인 이유는 beginUltraTakeover 와 같다 — 표시 패스를 강제하면 SwiftUI 재통지가
        //   격발 한복판에서 updateWorking 을 되부른다.
        if isUltraActive {
            panel.setFrame(Self.ultraPanelFrame(in: ultraScreenFrame()), display: false)
            engine.invalidateBodyHitCache()   // 뷰 크기가 바뀌면 캐시된 투영 rect 는 옛 좌표계의 거짓말이다
            return
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = Self.overlayFrame(
            offset: loadOffset(),
            in: screen.visibleFrame,
            size: Self.panelSize,
            margin: Self.edgeMargin
        )
        panel.setFrame(frame, display: shouldBeVisible)
        // 캐릭터가 움직였으면 보드도 따라온다. 여기서 알리지 않으면 모니터를 바꾼 뒤 보드만 옛 좌표에 남는다.
        // 드래그 경로와 달리 **닫혀 있어도 부른다** — 60Hz 가 아니라 화면 구성 변경 때만 오는 통지이고,
        // 배선이 이 기회에 방향까지 다시 맞춘다(보드가 닫혀 있으면 정면).
        onCharacterFrameChanged?(frame, screen.visibleFrame)
    }

    // MARK: - 위치 영속 (우상단 앵커 오프셋)

    /// 현재 패널 위치를 '패널이 놓인 화면 visibleFrame 우상단으로부터의 오프셋'으로 저장한다.
    /// 우상단 기준이라 해상도·배열이 바뀌어도 '우상단 근처' 의미가 보존된다.
    private func saveOffset() {
        let frame = panel.frame
        let visible = currentVisibleFrame(near: NSPoint(x: frame.midX, y: frame.midY))
        let dx = Double(visible.maxX - frame.maxX)
        let dy = Double(visible.maxY - frame.maxY)
        defaults.set([dx, dy], forKey: Self.overlayOffsetKey)
    }

    /// 저장된 우상단 오프셋([dx, dy])을 읽는다. 없거나 형식이 어긋나면 nil(기본 위치로 폴백).
    private func loadOffset() -> [Double]? {
        guard let raw = defaults.array(forKey: Self.overlayOffsetKey) as? [Double], raw.count == 2 else {
            return nil
        }
        return raw
    }

    /// 커서(또는 패널)가 놓인 화면을 고른다. 커서가 어느 화면에도 없으면 패널과 가장 많이 겹치는 화면을,
    /// 그것도 없으면 메인 화면을 쓴다.
    ///
    /// 울트라가 '캐릭터가 있는 화면'을 찾을 때 같은 폴백 사슬을 쓰려고 `currentVisibleFrame` 에서 뽑아냈다.
    /// **사슬을 한 글자도 바꾸지 않는다** — 바꾸면 드래그 클램프가 조용히 달라진다.
    private func currentScreen(near point: NSPoint) -> NSScreen? {
        let screens = NSScreen.screens
        if let hit = screens.first(where: { $0.frame.contains(point) }) {
            return hit
        }
        let panelFrame = panel.frame
        var best: NSScreen?
        var bestArea: CGFloat = -1
        for screen in screens {
            let inter = screen.frame.intersection(panelFrame)
            let area = inter.isNull ? 0 : inter.width * inter.height
            if area > bestArea {
                bestArea = area
                best = screen
            }
        }
        return best ?? NSScreen.main ?? screens.first
    }

    /// 커서(또는 패널)가 놓인 화면의 visibleFrame. 화면을 못 찾으면 패널 프레임으로 떨어진다.
    private func currentVisibleFrame(near point: NSPoint) -> NSRect {
        currentScreen(near: point)?.visibleFrame ?? panel.frame
    }

    /// 화면 구성 변경(해상도·배열·메뉴바 높이 등) 시 우상단 위치를 다시 잡는다.
    private func observeScreenChanges() {
        let token = notificationCenter.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reposition()
                // 화면 구성 변경(외장 모니터 끔·켬 등)은 Space 재배정의 원인 후보다 — 진단 겸 소속을 다시 본다.
                self?.scheduleSpaceCheck(.screens)
            }
        }
        screenObserver = OverlayObserverToken(center: notificationCenter, raw: token)
    }

    /// Space 전환을 구독한다. 전환 0.75초 뒤 캐릭터 창이 새 Space 에 실제로 있는지 본다(놓치면 0.75초 뒤 한 번 더).
    private func observeActiveSpaceChanges(workspace: NotificationCenter?) {
        guard let workspace else { return }
        let token = workspace.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Self.onMain { self?.scheduleSpaceCheck(.spaceChanged) }
        }
        renderSuspendObservers.append(OverlayObserverToken(center: workspace, raw: token))
    }

    // MARK: - 렌더 정지(화면 슬립·잠금·세션 비활성) — 표시 의도(shouldBeVisible)와 절대 섞지 않는다

    /// 렌더 정지 사유의 출처를 구독한다. 각 노티는 사유 하나를 올리거나 내릴 뿐이고, 판정(하나라도 남았는가)은
    /// `setRenderSuspension` 한 곳이 한다. 표시 의도·패널·모니터·스케줄러는 **건드리지 않는다** — 깨어나는 순간
    /// 되살려야 할 것이 `engine.renderSuspended` 하나뿐이어야 1프레임 안에 재개된다.
    ///
    /// 핸들러는 게시 스레드에서 동기 실행된다(queue: nil). NSWorkspace·배포 센터 모두 메인에서 게시하므로 평소에는
    /// 메인 액터에 동기 진입해 그 자리에서 플래그를 내리고, 혹시 다른 스레드면 메인으로 한 번 건너뛴다.
    private func observeRenderSuspension(workspace: NotificationCenter?, distributed: NotificationCenter?) {
        // `spaceCheck` 이 있으면 해제 쪽 사건 뒤에 Space 소속도 다시 본다 — 잠금·해제·깨움은 소속을 빼앗는 원인 후보이고
        // (설계 §1.5), 잠금 중에는 판정하지 않으므로 해제 직후가 첫 기회다.
        func observe(
            _ center: NotificationCenter,
            _ name: Notification.Name,
            _ reason: RenderSuspendReason,
            suspends: Bool,
            spaceCheck: SpaceCheckEvent? = nil
        ) {
            let token = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                Self.onMain {
                    self?.setRenderSuspension(reason, suspended: suspends)
                    if let spaceCheck { self?.scheduleSpaceCheck(spaceCheck) }
                }
            }
            renderSuspendObservers.append(OverlayObserverToken(center: center, raw: token))
        }
        if let workspace {
            observe(workspace, NSWorkspace.screensDidSleepNotification, .screensAsleep, suspends: true)
            observe(workspace, NSWorkspace.screensDidWakeNotification, .screensAsleep, suspends: false, spaceCheck: .wake)
            observe(workspace, NSWorkspace.sessionDidResignActiveNotification, .sessionInactive, suspends: true)
            observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification, .sessionInactive, suspends: false,
                    spaceCheck: .sessionActive)
        }
        if let distributed {
            observe(distributed, Self.screenLockedNotification, .screenLocked, suspends: true)
            observe(distributed, Self.screenUnlockedNotification, .screenLocked, suspends: false, spaceCheck: .unlock)
        }
    }

    /// 사유 하나를 올리거나 내리고, 집합이 비었는지로 `engine.renderSuspended` 를 정한다.
    /// 같은 사유의 중복 게시(잠금 노티가 두 번 오는 경우 등)는 집합이라 자연히 멱등이다.
    private func setRenderSuspension(_ reason: RenderSuspendReason, suspended: Bool) {
        if suspended {
            renderSuspendReasons.insert(reason)
        } else {
            renderSuspendReasons.remove(reason)
        }
        let shouldSuspend = !renderSuspendReasons.isEmpty
        // 값이 같으면 대입하지 않는다 — @Observable 관찰자(SCNView 컨테이너)를 공연히 깨우지 않기 위해.
        if engine.renderSuspended != shouldSuspend {
            engine.renderSuspended = shouldSuspend
        }
    }

    /// 해제 노티 유실 안전밸브(v0.2.38). 잠금/세션 사유는 **비공개·비대칭** 출처라 "잠금은 왔는데 해제가 안 온" 상태가
    /// 생기면 근무 내내 캐릭터가 굳는다 — 사용자가 바로 체감하는 회귀다. 그래서 그 사유가 서 있는 동안만 콘솔 세션을
    /// 직접 물어(`CGSessionCopyCurrentDictionary`: 잠금 아님 + 온콘솔) 사용 가능하면 사유를 걷어낸다.
    ///
    /// **한 방향뿐이다.** 반대(판정은 잠금인데 사유가 없음)는 세우지 않는다 — 비공개 노티 밖의 근거로 렌더를 멈추면
    /// 원격 세션·CI 처럼 판정이 늘 '잠금'인 맥에서 캐릭터가 영영 안 움직인다(넛지가 같은 함정을 이미 겪었다).
    /// `.screensAsleep` 은 콘솔 세션 판정으로 걷지 않고 `displaysAwake() == true` 일 때만 걷는다(`staleReleasableReasons` 주석).
    /// 사유가 없으면 판정 호출 자체를 하지 않는다(평시 비용 0).
    ///
    /// 부르는 곳: 깜빡임 tick(표시 중), 그리고 **표시 전이 · peek · 울트라 시작**(2026-11-22 — 숨김 상태에서는 깜빡임 tick 이
    /// 없어 걸린 사유가 다음 표시까지 아무도 안 걷었고, 그사이 peek·울트라가 굳은 채 떴다). 테스트는 직접 부른다. 걷어낸 게 있으면 true.
    @discardableResult
    func reconcileStaleRenderSuspension() -> Bool {
        var released = false
        let stale = renderSuspendReasons.intersection(Self.staleReleasableReasons)
        if !stale.isEmpty, consoleSessionUsable() {
            for reason in stale {
                setRenderSuspension(reason, suspended: false)
            }
            released = true
        }
        if renderSuspendReasons.contains(.screensAsleep), displaysAwake() == true {
            setRenderSuspension(.screensAsleep, suspended: false)
            released = true
        }
        return released
    }

    /// 메인 스레드면 그 자리에서(동기), 아니면 메인 액터로 건너뛰어 실행한다. 노티 핸들러 전용.
    nonisolated private static func onMain(_ body: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { body() }
        } else {
            Task { @MainActor in body() }
        }
    }

    /// visibleFrame 우상단에 `size` 크기, 가장자리 `margin` 여백으로 놓일 프레임을 계산한다(순수 함수).
    ///
    /// 맥 좌표계는 아래가 minY라 상단 정렬은 `maxY`(메뉴바 바로 아래) 기준으로 잡는다.
    nonisolated static func overlayFrame(in visibleFrame: NSRect, size: NSSize, margin: CGFloat) -> NSRect {
        let x = visibleFrame.maxX - size.width - margin
        let y = visibleFrame.maxY - size.height - margin
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// 저장된 우상단 오프셋(`offset`=[dx, dy])이 있으면 visibleFrame 우상단에서 그만큼 안쪽에 놓고 클램프한다.
    /// 오프셋이 없거나 형식이 어긋나면 기본 우상단(여백 `margin`)으로 떨어진다(순수 함수).
    nonisolated static func overlayFrame(
        offset: [Double]?,
        in visibleFrame: NSRect,
        size: NSSize,
        margin: CGFloat
    ) -> NSRect {
        guard let offset, offset.count == 2 else {
            return overlayFrame(in: visibleFrame, size: size, margin: margin)
        }
        let x = visibleFrame.maxX - CGFloat(offset[0]) - size.width
        let y = visibleFrame.maxY - CGFloat(offset[1]) - size.height
        let origin = clampedOrigin(NSPoint(x: x, y: y), panelSize: size, in: visibleFrame)
        return NSRect(origin: origin, size: size)
    }

    /// `origin`(패널 좌하단)으로 놓인 패널 프레임 전체가 visibleFrame 안에 들도록 min/max 로 당긴 origin 을
    /// 돌려준다(순수 함수). 패널이 화면보다 큰 극단에서는 좌하단 정렬(minX/minY)을 우선한다.
    nonisolated static func clampedOrigin(_ origin: NSPoint, panelSize: NSSize, in visibleFrame: NSRect) -> NSPoint {
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - panelSize.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - panelSize.height)
        let x = min(max(origin.x, visibleFrame.minX), maxX)
        let y = min(max(origin.y, visibleFrame.minY), maxY)
        return NSPoint(x: x, y: y)
    }

    // MARK: - Space 소속 감시와 수리 (2026-11-22)
    //
    // 대표 맥 실측: 3.5일째 돌던 프로세스의 캐릭터 창이 Space 12개 중 2개에만 소속돼 있었다(설정이 같은 할 일 보드는 12개 전부).
    // 나머지 전체 화면 Space 에서는 창이 **통째로 없어서** [캐릭터 표시]·찌르기 peek·울트라가 전부 같은 창을 올리기만 하고 아무것도
    // 안 보였다. 내렸다 올리기로는 안 낫고(실측), 앱을 다시 켜야 나았다. 무엇이 소속을 빼앗는지는 아직 모른다 — 그래서
    //  ① 보여야 하는데 지금 Space 에 없으면(2회 연속) 고치고, ② 고장의 첫 전이와 직전 사건을 `.error` 로 남긴다(원인 규명).
    //
    // 수리 사다리(알파 0 프로브 실측, 2026-11-22 같은 맥):
    //  1단 `collectionBehavior` 를 [] → 원래 값(따로 커밋). 뷰 이동이 없어 SwiftUI 재통지(반론 R1)·Metal(R5) 위험이 없다.
    //     망가진 네 모양 전부 4/4 나았고, 내려 둔 창에서도 나았다.
    //  2단 창만 새로 만들고 **같은 호스팅 뷰**를 옮겨 싣는다(`rebuildPanel`). 4/4 나았고 SCNView·씬·장치가 그대로 이어 그렸다.
    //  (3단 비공개 쓰기는 넣지 않았다 — 2단이 안 나으면 `stage=rebuild healed=false` 로 구분해 남긴다.)

    /// 소속 확인을 부른 사건. 진단 로그의 `after=`(고장 직전 사건)·`via=`(그것을 잡은 확인)에 그대로 찍힌다.
    enum SpaceCheckEvent: String, Sendable {
        case launch, spaceChanged, shown, peek, ultraStart, ultraEnd, unlock, wake, sessionActive, screens, blinkTick
    }

    /// 수리 사다리의 단.
    enum PanelRepairRung: String, Sendable {
        case reapplyCollectionBehavior = "reapply"
        case rebuild
    }

    /// 확인을 건너뛴 까닭. 건너뛰면 연속 놓침 수가 0 으로 돌아간다("연속"은 판정할 수 있었던 확인끼리만 잇는다).
    enum SpaceCheckSkip: String, Equatable, Sendable {
        /// 보여야 할 의도가 없다(비근무·캐릭터 꺼짐이고 peek·울트라도 아님).
        case notIntendedVisible
        /// AppKit 이 창을 올려 두지 않았다.
        case notOrderedIn
        /// 잠금·빠른 사용자 전환·화면 꺼짐(렌더 정지 사유) 또는 콘솔 세션 판정이 '못 씀'.
        case sessionUnusable
        /// 다른 일 중이다(updateWorking 도중 · 근무 종료 인사 0.55초 · 드래그 중).
        case busy
        /// 질의가 모른다고 했다(심볼 없음·질의 실패·비공개와 공개 신호가 엇갈림).
        case unknown
        /// 상한에 걸렸다.
        case capped
    }

    enum SpaceCheckOutcome: Equatable, Sendable {
        case skipped(SpaceCheckSkip)
        case onCurrentSpace
        case miss(streak: Int)
        case repaired(PanelRepairRung)
    }

    /// 수리 0.75초 뒤 재확인 결과(healed nil = 모름 — 창이 내려갔거나 질의가 모른다).
    struct SpaceRepairVerdict: Equatable, Sendable {
        let rung: PanelRepairRung
        let healed: Bool?
    }

    /// 렌더러 박동 한 번(반론 (c)·D1 판별 로그). "캐릭터가 안 보였다"는 다음 신고를 셋으로 가른다:
    /// 창이 지금 Space 에 없음(H1 — 소속 줄의 onCurrentSpace=no) · 몸이 없음(H4 — `bodyMissing`) · 렌더 루프가 죽음(H3 — `rendererStalled`).
    struct RenderHeartbeat: Equatable, Sendable {
        let label: String
        /// 창(`renderHeartbeatSeconds`) 동안 그린 프레임 수.
        let frames: UInt64
        let renderActive: Bool
        let renderSuspended: Bool
        /// 호스팅 뷰 안에 SCNView 가 서 있는가(지연 마운트 래치가 섰는가).
        let viewMounted: Bool
        /// 엔진에 씬이 붙어 있는가(`engine.attachedScene != nil`).
        let sceneAttached: Bool
        /// 창이 실제로 화면에 보이는가(`occlusionState.contains(.visible)`). 다른 창에 다 가려진 창은 프레임을 안 받을 수 있다.
        let windowVisible: Bool

        /// 그려야 하는데(표시 의도 · 정지 사유 없음) 붙은 씬이 없다 — 창은 떠도 몸이 빈다(H4).
        var bodyMissing: Bool { renderActive && !renderSuspended && !sceneAttached }
        /// 그려야 하고 몸도 붙어 있고 창도 보이는데 프레임이 0 이다 — 렌더 루프가 죽었다(H3). 가려진 창은 판정하지 않는다(오탐 방지).
        var rendererStalled: Bool { renderActive && !renderSuspended && sceneAttached && windowVisible && frames == 0 }
    }

    /// 재생성 까닭(로그에 남는다).
    enum PanelRebuildReason: String, Sendable {
        /// 2회 연속 지금 Space 에 없었고, 이번 고장에서 1단을 이미 썼다.
        case missingCurrentSpace
        /// 1단 뒤 재확인에서도 없었다.
        case reapplyDidNotHeal
        /// 표시 직전 숨은 창에서 잡았고, 1단을 이미 썼다.
        case preShow
        /// 시험·수동.
        case manual
    }

    private static let spaceLogger = Logger(subsystem: "kingcheck", category: "overlay")

    /// 순수 판정 ① — 지금 확인해도 되는가(nil 이면 된다). 순서가 곧 우선순위다.
    static func spaceCheckGate(intendedVisible: Bool, orderedIn: Bool, sessionUsable: Bool, busy: Bool) -> SpaceCheckSkip? {
        if !intendedVisible { return .notIntendedVisible }
        if !orderedIn { return .notOrderedIn }
        if !sessionUsable { return .sessionUnusable }
        if busy { return .busy }
        return nil
    }

    /// 순수 판정 ② — 이번 소속으로 연속 놓침이 몇이 되고, 고칠 때인가. 재생성 근거는 "현재 Space 빠짐" 하나다(반론 D2).
    static func spaceMissVerdict(presence: OverlaySpacePresence, priorMissStreak: Int) -> (streak: Int, repair: Bool) {
        guard presence.isMissing else { return (0, false) }
        let streak = priorMissStreak + 1
        return (streak, streak >= spaceMissesToRepair)
    }

    /// 순수 판정 ③ — 1시간 슬라이딩 창에 자리가 남았는가.
    static func repairBudgetAllows(_ times: [Date], limit: Int, now: Date) -> Bool {
        times.filter { now.timeIntervalSince($0) < 3600 }.count < limit
    }

    /// 보여야 하는가: 근무 중 표시 · peek · 울트라. 캐릭터를 꺼 둔 비근무 상태는 고칠 대상이 아니다.
    private var spaceCheckIntendedVisible: Bool { shouldBeVisible || isUltraActive || isPeekArmed }

    /// 세션이 쓸 수 있는가. 잠금·빠른 사용자 전환·화면 꺼짐 동안에는 판정하지 않는다(넛지와 같은 콘솔 세션 판정 주입).
    private var spaceCheckSessionUsable: Bool {
        renderSuspendReasons.isDisjoint(with: [.screenLocked, .sessionInactive, .screensAsleep]) && consoleSessionUsable()
    }

    /// 다른 일 중인가. 드래그는 `isDragCandidate && didDrag` 로만 본다 — 트랙패드 세 손가락 드래그는 `pressedMouseButtons`
    /// 비트를 안 세울 수 있다(반론 D5).
    private var spaceCheckBusy: Bool { isUpdatingWorking || farewellTask != nil || (isDragCandidate && didDrag) }

    private func currentSpaceCheckSkip() -> SpaceCheckSkip? {
        let intended = spaceCheckIntendedVisible
        let orderedIn = panel.isVisible && panel.windowNumber > 0
        // 콘솔 세션 판정은 앞 두 관문을 지난 뒤에만 묻는다(평시 비용 0).
        guard intended, orderedIn else {
            return Self.spaceCheckGate(intendedVisible: intended, orderedIn: orderedIn, sessionUsable: true, busy: false)
        }
        return Self.spaceCheckGate(
            intendedVisible: true, orderedIn: true, sessionUsable: spaceCheckSessionUsable, busy: spaceCheckBusy)
    }

    /// 사건 뒤 0.75초에 확인을 예약한다(놓침 1회면 0.75초 뒤 한 번 더). 앞 예약은 취소하고 세대를 올린다.
    ///
    /// ★ 프로덕션 수면(`try? await Task.sleep`)은 취소되면 **즉시** 돌아온다 — 깨어난 쪽이 취소·세대를 안 보면 cancel() 이 곧
    ///   즉시 실행이다(이 파일 farewellTask 주석의 그 함정). 시험의 게이트 수면은 취소돼도 안 깨므로 세대 검사가 그쪽을 막는다.
    func scheduleSpaceCheck(_ event: SpaceCheckEvent) {
        lastSpaceEvent = event
        spaceCheckTask?.cancel()
        spaceCheckGeneration &+= 1
        let generation = spaceCheckGeneration
        let sleep = spaceCheckSleep
        let delay = Self.spaceCheckDelaySeconds
        let attempts = Self.spaceMissesToRepair
        spaceCheckTask = Task { @MainActor [weak self] in
            for _ in 0..<attempts {
                await sleep(delay)
                guard !Task.isCancelled, let self, self.spaceCheckGeneration == generation else { return }
                guard case .miss = self.runSpaceCheck(event: event) else { break }
            }
            guard let self, self.spaceCheckGeneration == generation else { return }
            self.spaceCheckTask = nil
        }
    }

    /// 한 번 확인한다(깜빡임 tick·예약 확인·시험이 부른다). 2회 연속 "지금 Space 에 없음"이면 사다리를 한 단 오른다.
    @discardableResult
    func runSpaceCheck(event: SpaceCheckEvent) -> SpaceCheckOutcome {
        if let skip = currentSpaceCheckSkip() {
            spaceMissStreak = 0
            return .skipped(skip)
        }
        guard let presence = spacePresence(panel) else {
            spaceMissStreak = 0
            return .skipped(.unknown)
        }
        noteMembership(presence, via: event)
        let verdict = Self.spaceMissVerdict(presence: presence, priorMissStreak: spaceMissStreak)
        spaceMissStreak = verdict.streak
        guard presence.isMissing else {
            // 지금 Space 에 있다 = 이번 고장은 끝났다(1단이 나았든 저절로 돌아왔든).
            spaceRepairStage = nil
            return .onCurrentSpace
        }
        guard verdict.repair else { return .miss(streak: verdict.streak) }
        spaceMissStreak = 0
        return repairPanelSpace(presence: presence, reason: .missingCurrentSpace)
    }

    /// 표시 직전 갱신(설계 §3.2): 숨어 있던 창을 **올리기 전에** 소속을 한 번 묻고, 지금 Space 가 빠졌으면 그 자리에서 고친다.
    /// 창이 아직 화면에 없으니 무엇을 해도 아무도 못 본다 — 대표님의 자연스러운 행동(표시 껐다 켜기)이 확실한 수리 버튼이 된다.
    ///
    /// 1회 판정이다(2회 규칙 없음). 오탐을 막는 것은 둘이다: ① 한 번도 올린 적 없는 창은 묻지 않는다(SkyLight 가 `[]` 를 준다),
    /// ② 프로덕션 판정은 비공개 "없음"과 공개 `!isOnActiveSpace` 가 **둘 다** 일 때만 없음이다(실측: 정상 숨은 창 true, 새 창 true).
    ///
    /// ★ **수리하는 동안 `updateWorking` 래치를 잡는다(저장·복원).** 이 함수는 beginPeek · beginUltraTakeover 한복판(울트라는 아직
    ///   반쯤 세운 상태)에서 불리는데, 수리가 그 자리에서 `updateWorking` 을 되부를 수 있다 — 1단의 `CATransaction.flush()` 는 밀린
    ///   SwiftUI `.onChange` 를 **동기로** 흘리고(시험 실측: 숨은 창에서 flush 직후 shouldBeVisible 이 바뀌었다), 2단은 스토어 대조를
    ///   한다. 스토어가 막 근무로 바뀐 순간이면 그 호출이 `endUltraTakeover(restoresVisibility:false)` 로 반쯤 세운 격발을 철거하고,
    ///   돌아온 beginUltraTakeover 가 원복 상태도 타이머도 없는 **화면만 한 창**을 남겼다(리뷰 재현 · OverlaySpaceRebuildTests RP1·RP2).
    ///   래치가 삼킨 진짜 전이는 같은 값으로 다시 오지 않으므로(SwiftUI 는 이미 흘렸다고 본다) 호출자가 끝난 **뒤에** 한 번 맞춘다
    ///   (삼킨 것이 있을 때만). 래치를 이미 쥔 쪽(updateWorking 의 표시 전이 · 울트라 세우기) 안에서 불렸으면 그쪽이 맞춘다.
    @discardableResult
    func refreshPanelBeforeShowingIfDegraded(_ event: SpaceCheckEvent) -> Bool {
        guard !panel.isVisible, panelHasBeenOrderedIn, panel.windowNumber > 0 else { return false }
        guard spaceCheckSessionUsable else { return false }
        guard let presence = spacePresence(panel), presence.isMissing else { return false }
        noteMembership(presence, via: event)
        let outerLatch = isUpdatingWorking
        let swallowedBefore = reentrantUpdatesSwallowed
        isUpdatingWorking = true
        let outcome = repairPanelSpace(presence: presence, reason: .preShow)
        isUpdatingWorking = outerLatch
        if !outerLatch && reentrantUpdatesSwallowed != swallowedBefore { scheduleDeferredVisibilityReconcile() }
        guard case .repaired = outcome else { return false }
        return true
    }

    /// 래치가 삼켰을지 모를 근무 전이를 **지금 진행 중인 호출(beginPeek · beginUltraTakeover)이 끝난 뒤** 맞춘다.
    /// 격발 중이면 그 전이가 격발을 정상 경로로 접는다 — 근무 상태가 격발 중 바뀌었을 때의 기존 계약과 같다(updateWorking 주석).
    private func scheduleDeferredVisibilityReconcile() {
        Task { @MainActor [weak self] in
            self?.reconcileIntendedVisibilityAfterRebuild()
        }
    }

    /// 사다리를 한 단 오른다. 이번 고장에서 아직 아무것도 안 했으면 1단, 1단을 이미 썼으면 2단(재생성).
    private func repairPanelSpace(presence: OverlaySpacePresence, reason: PanelRebuildReason) -> SpaceCheckOutcome {
        let now = panelRebuildClock()
        if spaceRepairStage == nil,
           Self.repairBudgetAllows(panelReapplyTimes, limit: Self.maxPanelReapplicationsPerHour, now: now) {
            panelReapplyTimes = panelReapplyTimes.filter { now.timeIntervalSince($0) < 3600 } + [now]
            spaceRepairStage = .reapplyCollectionBehavior
            panelSpaceRepair(panel)
            Self.spaceLogger.notice(
                "overlay panel repair step=1 reapply members=\(self.membershipText(presence), privacy: .public) n=\(self.panelReapplyTimes.count, privacy: .public)/h"
            )
            scheduleSpaceRepairVerify(.reapplyCollectionBehavior)
            return .repaired(.reapplyCollectionBehavior)
        }
        return rebuildPanel(reason: reason, now: now) ? .repaired(.rebuild) : .skipped(.capped)
    }

    /// 창만 새로 만들고 안의 화면(SwiftUI 루트·SCNView·씬·엔진 attach)은 **같은 호스팅 뷰째** 옮겨 싣는다(설계 §3.1).
    ///
    /// 잃는 것이 없다: 지연 마운트 래치(`hasEverShown`)·SCNView·씬·`engine.attachedView`·울트라에서 떼어 둔 노드는 호스팅 뷰
    /// 안이나 이 컨트롤러에 산다. 모델을 다시 읽지 않고 감은 눈도 다시 굽지 않는다. 늦게 도는 블록(peek 퇴장·인사 숨김·울트라 원복)은
    /// 전부 `self.panel` 을 그때 읽으므로 새 창에 작용한다. 옛 창은 내리기만 한다(`close()` 는 부르지 않는다 — 보드
    /// `rebuildStuckPanel` 과 같다).
    ///
    /// 상한은 **여기 한 곳**이다(1시간 3회, 주입 시계). 넘으면 `.error` 한 번만 남기고 false.
    @discardableResult
    func rebuildPanel(reason: PanelRebuildReason, now: Date? = nil) -> Bool {
        let now = now ?? panelRebuildClock()
        panelRebuildTimes = panelRebuildTimes.filter { now.timeIntervalSince($0) < 3600 }
        guard Self.repairBudgetAllows(panelRebuildTimes, limit: Self.maxPanelRebuildsPerHour, now: now) else {
            if !panelRepairCapLogged {
                panelRepairCapLogged = true
                Self.spaceLogger.error(
                    "overlay panel rebuild capped reason=\(reason.rawValue, privacy: .public) max=\(Self.maxPanelRebuildsPerHour, privacy: .public)/h total=\(self.panelRebuilds, privacy: .public)"
                )
            }
            return false
        }
        panelRepairCapLogged = false
        let priorLatch = isUpdatingWorking
        let identityBefore = currentViewIdentity()
        let wasOrderedIn = swapInFreshPanel()
        panelRebuildTimes.append(now)
        panelRebuilds += 1
        spaceMissStreak = 0
        spaceRepairStage = .rebuild
        panelHasBeenOrderedIn = wasOrderedIn
        spaceDegradationLogged = false
        rebuildViewIdentity = identityBefore
        rebuildRenotifyGraceUntil = now.addingTimeInterval(Self.rebuildRenotifyGraceSeconds)
        Self.spaceLogger.error(
            "overlay panel rebuilt reason=\(reason.rawValue, privacy: .public) n=\(self.panelRebuildTimes.count, privacy: .public)/h total=\(self.panelRebuilds, privacy: .public) orderedIn=\(wasOrderedIn, privacy: .public) ultra=\(self.isUltraActive, privacy: .public) peek=\(self.isPeekArmed, privacy: .public) after=\(self.lastSpaceEvent.rawValue, privacy: .public)"
        )
        scheduleSpaceRepairVerify(.rebuild)
        scheduleRenderHeartbeat("rebuild")   // 반론 R5: 옮겨 실은 SCNView 가 새 창에서 실제로 그리는가
        // 반론 R4: 옮기는 동안 래치가 동기 재통지를 삼켰다 — 그중 진짜 전이가 있었으면 여기서 한 번 맞춘다.
        // 래치 안(updateWorking 의 표시 전이 · 표시 직전 갱신)에서 불렸으면 래치를 쥔 쪽이 맞추므로 건드리지 않는다 — 특히 표시 직전
        // 갱신은 beginUltraTakeover 한복판이라 여기서 updateWorking 을 부르면 반쯤 세운 격발을 철거한다(refreshPanelBeforeShowingIfDegraded).
        if !priorLatch { reconcileIntendedVisibilityAfterRebuild() }
        return true
    }

    /// 새 창으로 갈아 끼운다(래치 안). 옛 창이 올라가 있었으면 true.
    private func swapInFreshPanel() -> Bool {
        let old = panel
        let frame = old.frame                                   // 울트라 중이면 전체 화면 프레임 그대로
        let wasOrderedIn = old.isVisible
        let intendedIgnores = old.ignoresMouseEvents             // CheckMousePanel: 테스트에선 의도값을 돌려준다
        let acceptsMoved = old.acceptsMouseMovedEvents
        let fresh = Self.makePanel(size: frame.size)              // 같은 설정(모든 Space·floating·캡처 제외·테스트 알파 0)
        // 이동 중 SwiftUI 가 `.onChange` 를 그 자리에서 되부르면 updateWorking 이 commuteStart 를 또 건다 → 래치로 삼킨다.
        // ★ 저장·복원이어야 한다: updateWorking 안(표시 직전 갱신)에서도 불리므로 false 로 내리면 바깥 래치가 깨진다.
        let priorLatch = isUpdatingWorking
        isUpdatingWorking = true
        defer { isUpdatingWorking = priorLatch }
        old.contentView = nil
        fresh.contentView = contentHostingView
        fresh.setFrame(frame, display: false)
        fresh.acceptsMouseMovedEvents = acceptsMoved
        fresh.ignoresMouseEvents = pinnedIgnoresMouseEvents ?? intendedIgnores   // 울트라 못 박기 유지
        panel = fresh
        if wasOrderedIn { fresh.orderFrontRegardless() }        // 새 창을 먼저 올리고
        old.orderOut(nil)                                        // 옛 창을 내린다
        return wasOrderedIn
    }

    /// 반론 R4 — 표시 의도(`shouldBeVisible`)가 스토어(근무 중 && 캐릭터 켬)와 어긋났거나, 마지막으로 본 근무 여부가 스토어와
    /// 다르면(캐릭터를 꺼 둔 사용자의 근무 전이 — 표시 의도는 그대로라 앞 조건만으로는 못 본다) 정상 경로로 한 번 맞춘다.
    private func reconcileIntendedVisibilityAfterRebuild() {
        let working = store.snapshot.isWorking
        if (working && store.isOverlayEnabled) != shouldBeVisible || working != wasWorkingAtLastUpdate {
            updateWorking(working)
        }
    }

    /// 수리 0.75초 뒤 재확인을 예약한다(사다리의 다음 단 판정).
    private func scheduleSpaceRepairVerify(_ rung: PanelRepairRung) {
        spaceRepairVerifyTask?.cancel()
        spaceRepairVerifyGeneration &+= 1
        spaceRepairFrameMark = engine.renderFrameCounter.count
        let generation = spaceRepairVerifyGeneration
        let sleep = spaceCheckSleep
        let delay = Self.spaceCheckDelaySeconds
        spaceRepairVerifyTask = Task { @MainActor [weak self] in
            await sleep(delay)
            guard !Task.isCancelled, let self, self.spaceRepairVerifyGeneration == generation else { return }
            self.spaceRepairVerifyTask = nil
            self.verifySpaceRepair(rung)
        }
    }

    /// 수리가 나았는지 본다. 1단이 안 나았으면 2단(재생성)으로 오르고, 2단이 안 나았으면 `.error` 로 구분해 남긴다(반론 R3).
    @discardableResult
    func verifySpaceRepair(_ rung: PanelRepairRung) -> Bool? {
        let orderedIn = panel.isVisible && panel.windowNumber > 0
        let presence = orderedIn ? spacePresence(panel) : nil
        let healed = presence.map { !$0.isMissing }
        lastSpaceRepairVerdict = SpaceRepairVerdict(rung: rung, healed: healed)
        let healedText = healed.map { $0 ? "true" : "false" } ?? (orderedIn ? "unknown" : "unknown-hidden")
        let identity = identityNote(for: rung)
        // 반론 R5: 수리 뒤 실제로 그렸는가(프레임 수)와 몸이 붙었는가를 같은 줄에 — healed=true 인데 프레임 0 이면 렌더러 쪽이다.
        let frames = engine.renderFrameCounter.count &- spaceRepairFrameMark
        lastSpaceRepairFrames = frames
        let sceneText = engine.attachedScene == nil ? "nil" : "ok"
        Self.spaceLogger.notice(
            "overlay panel repair verified step=\(rung == .rebuild ? 2 : 1, privacy: .public) \(rung.rawValue, privacy: .public) healed=\(healedText, privacy: .public) members=\(presence.map { self.membershipText($0) } ?? "?", privacy: .public) sticky=\(Self.stickyText(self.panel), privacy: .public)\(identity, privacy: .public) frames=\(frames, privacy: .public) scene=\(sceneText, privacy: .public) render=\(self.engine.renderActive && !self.engine.renderSuspended ? "active" : "idle", privacy: .public)"
        )
        switch healed {
        case .some(true):
            spaceRepairStage = nil
            spaceMissStreak = 0
        case .some(false):
            if rung == .reapplyCollectionBehavior {
                if currentSpaceCheckSkip() == nil { rebuildPanel(reason: .reapplyDidNotHeal) }
            } else {
                Self.spaceLogger.error(
                    "overlay panel rebuild did not heal stage=rebuild healed=false members=\(presence.map { self.membershipText($0) } ?? "?", privacy: .public) (no further rung)"
                )
            }
        case .none:
            break
        }
        return healed
    }

    /// 창이 올라간 직후(표시 전이·peek): 올린 적 있음 표시 → 한 줄 진단 → 0.75초 뒤 확인 예약.
    private func notePanelShown(_ event: SpaceCheckEvent) {
        panelHasBeenOrderedIn = true
        logPanelPresence(event == .peek ? "peek shown" : "shown")
        scheduleSpaceCheck(event)
    }

    /// 표시 전이·울트라 수신마다 한 줄(반론 (c) 판별 로그): 그 순간 창이 지금 Space 에 있었는가(yes/no/unknown).
    /// 그리고 2초 뒤 렌더러 박동 한 줄(그린 프레임 수 · 몸이 붙었는가) — 둘을 짝으로 읽으면 H1·H3·H4 가 갈린다.
    private func logPanelPresence(_ label: String) {
        let presence = spacePresence(panel)
        let onCurrent = presence.map { $0.isMissing ? "no" : "yes" } ?? "unknown"
        Self.spaceLogger.notice(
            "overlay \(label, privacy: .public) onCurrentSpace=\(onCurrent, privacy: .public) members=\(presence.map { self.membershipText($0) } ?? "?", privacy: .public)"
        )
        scheduleRenderHeartbeat(label)
    }

    /// `renderHeartbeatSeconds` 뒤 그 사이 그린 프레임 수와 몸 상태를 남긴다(반론 (c)·D1·R5). 취소하지 않는다 — 겹쳐도 각자 한 줄이다.
    func scheduleRenderHeartbeat(_ label: String) {
        let start = engine.renderFrameCounter.count
        let sleep = renderHeartbeatSleep
        Task { @MainActor [weak self] in
            await sleep(Self.renderHeartbeatSeconds)
            self?.recordRenderHeartbeat(label, since: start)
        }
    }

    /// 박동 한 줄을 남긴다(시험이 직접 부를 수 있다). 몸이 없거나 렌더 루프가 죽었으면 `.error`(며칠 남는다), 아니면 `.notice`.
    @discardableResult
    func recordRenderHeartbeat(_ label: String, since start: UInt64) -> RenderHeartbeat {
        let scn = contentHostingView.flatMap { Self.firstSCNView(in: $0) }
        let beat = RenderHeartbeat(
            label: label,
            frames: engine.renderFrameCounter.count &- start,
            renderActive: engine.renderActive,
            renderSuspended: engine.renderSuspended,
            viewMounted: scn != nil,
            sceneAttached: engine.attachedScene != nil,
            windowVisible: panel.isVisible && panel.occlusionState.contains(.visible)
        )
        lastRenderHeartbeat = beat
        let line = "overlay heartbeat \(label) frames\(Int(Self.renderHeartbeatSeconds))s=\(beat.frames) render=\(beat.renderActive ? "active" : "idle") suspended=\(beat.renderSuspended ? "yes" : "no") view=\(beat.viewMounted ? "ok" : "none") scene=\(beat.sceneAttached ? "ok" : "nil") window=\(beat.windowVisible ? "visible" : "hidden")"
        if beat.bodyMissing || beat.rendererStalled {
            let verdict = beat.bodyMissing ? "bodyMissing" : "rendererStalled"
            Self.spaceLogger.error("\(line, privacy: .public) \(verdict, privacy: .public)")
        } else {
            Self.spaceLogger.notice("\(line, privacy: .public)")
        }
        return beat
    }

    /// 소속 진단: "그 화면의 Space 전부"에서 줄어든 **첫 전이**를 `.error` 로 남긴다(원인 규명용 — 기본 수준 로그는 이 맥에서
    /// 19시간만 남지만 error 는 며칠 남는다). 일부만 빠졌어도(현재 Space 는 있음) 남긴다 — 고치지는 않는다(반론 D2).
    private func noteMembership(_ presence: OverlaySpacePresence, via event: SpaceCheckEvent) {
        let total = displaySpaceCount(for: presence)
        let members = presence.memberCount
        let partial: Bool = {
            guard let members, let total else { return false }
            return members < total
        }()
        if presence.isMissing || partial {
            guard !spaceDegradationLogged else { return }
            spaceDegradationLogged = true
            var spacesText = "?"
            var currentText = "?"
            if case .missingCurrentSpace(let spaces, let current) = presence {
                spacesText = spaces.map { "\($0)" } ?? "?"
                currentText = current.map(String.init) ?? "?"
            }
            Self.spaceLogger.error(
                "overlay sticky degraded \(members.map(String.init) ?? "?", privacy: .public)/\(total.map(String.init) ?? "?", privacy: .public) missingCurrent=\(presence.isMissing, privacy: .public) after=\(self.lastSpaceEvent.rawValue, privacy: .public) via=\(event.rawValue, privacy: .public) spaces=\(spacesText, privacy: .public) current=\(currentText, privacy: .public) sticky=\(Self.stickyText(self.panel), privacy: .public)"
            )
        } else if let members, let total, members >= total {
            spaceDegradationLogged = false
        }
    }

    private func displaySpaceCount(for presence: OverlaySpacePresence) -> Int? {
        if case .onCurrentSpace(_, let total) = presence, let total { return total }
        return OverlaySpaceProbe.displaySpaceCount(windowNumber: panel.windowNumber)
    }

    private func membershipText(_ presence: OverlaySpacePresence) -> String {
        presence.membershipText(displaySpaceCount: displaySpaceCount(for: presence))
    }

    private static func stickyText(_ window: NSWindow) -> String {
        OverlaySpaceProbe.stickyTag(windowNumber: window.windowNumber).map { $0 ? "on" : "off" } ?? "?"
    }

    /// 반론 R5 — 재생성 재확인 로그에 "SCNView·Metal 장치가 같은 것인가"를 적는다(1단은 뷰를 안 옮기므로 비운다).
    private func identityNote(for rung: PanelRepairRung) -> String {
        guard rung == .rebuild, let before = rebuildViewIdentity else { return "" }
        let now = currentViewIdentity()
        let sameView = before.view == nil ? "none" : (before.view == now.view ? "same" : "changed")
        let sameDevice = before.device == nil ? "none" : (before.device == now.device ? "same" : "changed")
        return " scnView=\(sameView) device=\(sameDevice)"
    }

    private func currentViewIdentity() -> (view: ObjectIdentifier?, device: UInt64?) {
        let scn = contentHostingView.flatMap { Self.firstSCNView(in: $0) }
        return (scn.map(ObjectIdentifier.init), scn?.device?.registryID)
    }

    private static func firstSCNView(in view: NSView) -> SCNView? {
        if let scn = view as? SCNView { return scn }
        for sub in view.subviews {
            if let found = firstSCNView(in: sub) { return found }
        }
        return nil
    }

    /// 클릭 통과·항상 위·전(全) Space/전체화면 유지·투명 배경으로 설정된 오버레이 패널을 만든다.
    static func makePanel(size: NSSize) -> NSPanel {
        // 바탕은 `CheckMousePanel` — 테스트가 띄운 투명 패널이 사용자 클릭을 먹지 않게 한다(그 타입 주석).
        let panel = CheckMousePanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        // 클릭 통과 — 작업 방해 금지의 핵심.
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        // Space 전환/전체화면 앱 위에서도 유지, 창 순환(⌘`)에서 제외.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // 화면 공유·녹화에서 제외한다. 울트라는 화면 전체를 5초 덮는데, 발표·화상회의 중 근무자라면 그 장면이
        // 상대(클라이언트 포함)에게 그대로 중계된다 — 수신자가 막을 수단이 없으므로 최소한 캡처에는 안 잡히게 한다.
        panel.sharingType = .none
        // 테스트 실행일 때만 알파 0(프로덕션은 1 그대로). 창을 만들지도 띄우지도 않는 길은 없다 —
        // 이 파일의 검증이 전부 진짜 창 기하와 실제 표시에 매달려 있기 때문이다(위 타입 주석 참고).
        CheckPanelVisibility.apply(to: panel)
        return panel
    }
}

/// 캐릭터 "몸체" 위 클릭만 우리 창이 소비하도록 gate 하고, 로컬 마우스 이벤트를 컨트롤러로 넘기는 NSHostingView
/// 서브클래스(A1).
///
/// - hitTest: 주입된 `bodyHitTest`(화면 좌표 → 몸체 여부)가 true 인 지점만 super.hitTest(뷰 반환)로 클릭을
///   받고, 밖이면 nil 을 돌려 뒤(작업 창)로 통과시킨다(테스트 결정성을 위해 판정은 주입 클로저). `bodyHitTest`
///   가 없으면(초기/미배선) 항상 통과 — SCNView 지연 마운트로 몸체 판정이 불가능한 동안 안전.
/// - 마우스 이벤트: mouseDown/Dragged/Up 은 스크린 좌표(NSEvent.mouseLocation) 기반 컨트롤러 핸들러로 넘긴다
///   (기존 드래그 임계·오프셋 로직 재사용). ignoresMouseEvents=false 인 동안엔 전역 모니터가 자기 창 위 이동을
///   못 보므로, NSTrackingArea 의 mouseMoved/mouseExited 로 몸체 이탈을 감지해 컨트롤러가 통과로 되돌리게 한다.
final class CharacterHitTestingView<Content: View>: NSHostingView<Content> {
    /// 화면 좌표가 캐릭터 몸체 위인지 판정하는 주입 클로저. nil 이면 항상 통과(클릭 소비 안 함).
    var bodyHitTest: ((NSPoint) -> Bool)?
    var onMouseDown: ((NSPoint) -> Void)?
    var onMouseDragged: ((NSPoint) -> Void)?
    var onMouseUp: ((NSPoint) -> Void)?
    /// 트래킹 영역 내 mouseMoved(스크린 좌표). ignoresMouseEvents=false 동안의 몸체 이탈 감지에 쓴다.
    var onMouseMovedInside: ((NSPoint) -> Void)?
    /// 커서가 뷰 밖으로 나감. 통과 복원에 쓴다.
    var onMouseExited: (() -> Void)?

    private var bodyTrackingArea: NSTrackingArea?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let bodyHitTest, let window else { return nil }
        // hitTest 의 point 는 window 콘텐츠(base) 좌표 — borderless 패널은 contentView 가 창을 꽉 채워 동일하다.
        let screenPoint = window.convertPoint(toScreen: point)
        return bodyHitTest(screenPoint) ? super.hitTest(point) : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let bodyTrackingArea {
            removeTrackingArea(bodyTrackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        bodyTrackingArea = area
    }

    override func mouseDown(with event: NSEvent) { onMouseDown?(NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { onMouseDragged?(NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { onMouseUp?(NSEvent.mouseLocation) }
    override func mouseMoved(with event: NSEvent) { onMouseMovedInside?(NSEvent.mouseLocation) }
    override func mouseExited(with event: NSEvent) { onMouseExited?() }

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// 드래그 수평 방향 판정(히스테리시스, 순수 로직). 직전 판정 지점 대비 누적 수평 이동이 `threshold` 를 넘을 때만
/// 방향을 갱신해 미세 떨림에 캐릭터가 홱홱 돌지 않게 한다. 컨트롤러가 이 판정을 엔진 setDragFacing 으로 잇는다.
struct DragFacingHysteresis {
    /// 방향을 바꾸는 최소 수평 이동(pt).
    static let threshold: CGFloat = 3

    private var referenceX: CGFloat?
    private(set) var direction = 0

    /// 드래그 시작 시 기준점을 다운 지점으로 잡는다(첫 수평 이동부터 방향 판정이 되도록). 방향은 정면.
    mutating func begin(at x: CGFloat) {
        referenceX = x
        direction = 0
    }

    /// 드래그 종료/숨김 시 초기화(기준점 비움 + 정면).
    mutating func reset() {
        referenceX = nil
        direction = 0
    }

    /// 현재 마우스 x 를 반영하고 방향(-1 왼쪽 / 0 정면 / +1 오른쪽)을 돌려준다. 기준점 대비 ±threshold 초과 시
    /// 그 부호로 방향을 바꾸고 기준점을 현재 x 로 옮긴다(다음 반전은 여기서 다시 threshold 만큼 필요 — 히스테리시스).
    mutating func update(x: CGFloat) -> Int {
        guard let ref = referenceX else {
            referenceX = x
            return direction
        }
        let dx = x - ref
        if dx > Self.threshold {
            direction = 1
            referenceX = x
        } else if dx < -Self.threshold {
            direction = -1
            referenceX = x
        }
        return direction
    }
}

// MARK: - 메시지 말풍선: 예산에 들어오면 캐릭터가 말하고, 넘치면 "도착"만 알린다

/// 수신 메시지를 캐릭터 머리 위 말풍선에 어떻게 실을지 정하는 규칙 모음(전부 순수 함수 — 헤드리스로 고정한다).
///
/// **왜 갈래가 둘인가.** 서버 본문 상한이 3자에서 200자로 열렸다. 말풍선은 캐릭터 머리 위 110pt 캡슐이고
/// `CheckGreetingBubble` 이 `lineLimit(2)` 라, 예산을 넘기는 순간 SwiftUI 가 **꼬리를 지운다** — 이 문구의
/// 꼬리는 정확히 본문이다. 200자를 그 자리에 우겨넣으면 "이유성님: 안녕하…" 만 남아 **내용이 사라진다**.
/// 그래서 예산 안에 들어오는 것만 캐릭터가 그대로 말하고, 넘치면 본문을 **한 자도 띄우지 않고** 도착만 알린다.
/// 앞부분만 미리보기로 흘리지 않는 이유: "말한다"와 "알린다"가 한 화면에서 섞이면 사용자는 지금 보이는 것이
/// 전부인지 일부인지 알 수 없고, 그 순간 두 규칙 다 못 믿게 된다.
///
/// ── 갈래를 **글자 수가 아니라 실제 폭**으로 가르는 이유 ──────────────────────
/// 처음엔 자소 수 하나로 갈랐다(본문 5자). 그 5는 **가장 넓은 문자(이모지 14.00pt)** 로 최악을 잡은 값이라,
/// 한글만 쓰는 팀에게는 같은 예산에 16자가 들어가는데도 5자에서 잘렸다 — "고생했어요"(5자)는 말하고
/// "오늘 고생했어요"(7자)는 알림으로 넘어갔다. **캐릭터가 말할 수 있는 것을 굳이 안 말하게 만드는 셈이다.**
/// 그래서 판정을 뒤집었다: 합성한 문구(`<이름>님: <본문>`)를 **그리는 것과 같은 조건으로 실제로 재서**
/// 두 줄 안에 들어오면 말하고, 넘치면 알린다. 문자 클래스별 임계는 이제 **자동으로** 갈린다
/// (이름 "이유성", 한 글자만 반복한 최악 기준 실측: 한글·한자 10자 · 라틴 W 9자 · 라틴 a 16자 ·
/// 라틴 i 33자 · 이모지/스킨톤/국기 9자 · 숫자 14자 · 마침표 24자). 띄어쓰기가 있는 **진짜 문장**은 더
/// 들어간다 — "회의 5분 뒤에 시작해요"(13자) · "Thanks for your help today"(26자)가 그대로 말풍선에 뜬다.
///
/// ── 재는 방법 ────────────────────────────────────────────────────────────
/// `Metrics` 가 캡슐을 그리는 쪽이 쓰는 값을 그대로 들고 있고(폰트 `.caption2` rounded semibold =10pt,
/// 캡슐 maxWidth 110, 좌우 패딩 8 → 텍스트 가용 폭 94pt, `lineLimit(2)`), `lineCount(_:)` 가
/// **NSLayoutManager 로 실제 줄 수를 센다**. 판정은 문자열 + `Metrics` 만의 함수다 — 뷰 상태도, 화면 배율도,
/// 지금 떠 있는 창도 보지 않는다. 그래서 같은 문자열이면 언제나 같은 답이고 테스트가 경계를 못 박을 수 있다.
/// 값이 두 벌이 되지 않도록 `Metrics` 는 **여기 한 곳**이고, 그리는 쪽(`CheckGreetingBubble`)이 같은 숫자를
/// 쓰고 있다는 사실은 소스 계약 테스트(`greetingBubbleCapsuleMatchesTheMeasuredMetrics`)가 지킨다.
/// 60Hz 경로가 아니라 **메시지가 도착할 때 한 번** 도는 자리라 정확성이 속도보다 앞서지만, 펌프가 tick 마다
/// 같은 메시지를 다시 물어보므로 판정 결과는 (이름, 본문) 키로 캐시한다.
///
/// ── 이름은 왜 여전히 6자에서 잘리나(그리고 왜 폭으로도 한 번 더 자르나) ────────
/// `nameLimit`(자소 6)은 앞선 실측이 고른 값 그대로다 — 서버 별명 상한 12를 그대로 쓰면 12자 이름만으로
/// 126.7pt 를 먹어 본문에 2~3자밖에 안 남고(= 200자 개방의 이득이 0), 도착 알림 문구가 3줄이 되어 스스로 잘린다.
/// 여기에 **폭 상한을 하나 더** 걸었다: 이름은 `nameWidthBudget`(= 한글 `nameLimit` 자 + 말줄임 = 오늘의
/// 가장 넓은 한글 이름) 보다 넓어질 수 없다. 그래서
///   · 한글 이름은 **한 글자도 안 달라진다**(6자 그대로 — 이 팀의 경우가 이것이다),
///   · 이모지처럼 넓은 글자로만 된 이름은 몇 자를 내주고 그만큼을 **본문이 가져간다**
///     (🎉×6 이름 → 🎉×3+… 로 줄고, 이모지 본문이 7자에서 8자가 된다).
/// 더 줄이지 않는 이유는 "누가 보냈나"가 이 기능의 절반이기 때문이다. 이름 폭이 묶여 있으므로 도착 알림
/// (`✉️ ○○님 메시지 도착!`)이 2줄 안에 든다는 것도 **구조로** 보장된다 — 테스트만 아는 사실이 아니다.
///
/// **세는 단위는 `Character`(확장 자소 클러스터)다.** 서버는 코드포인트로 200을 세지만 여기 기준은 화면 폭이고,
/// 사용자 눈에 이모지 가족·국기·스킨톤은 **한 칸**이다 — 코드포인트로 세면 자르는 순간 결합이 쪼개져
/// 깨진 글리프가 뜬다. 폭은 한 칸이 아니라 1.6칸이지만, 그 차이는 이제 폭 판정이 알아서 흡수한다.
enum OverlayMessageBubble {

    // MARK: - 캡슐 치수 — 그리는 쪽과 **한 벌**이어야 한다

    /// 말풍선을 그리는 코드가 쓰는 값. 판정은 여기서만 읽는다 — 두 벌로 적으면 폰트나 패딩을 고친 날
    /// 그림과 판정이 조용히 갈리고, 그 증상은 "긴 메시지가 잘려 나온다"로만 보인다.
    enum Metrics {
        /// `CheckGreetingBubble` / `CheckMessageArrivalBubble` 의 `.frame(maxWidth:)`.
        static let capsuleMaxWidth: CGFloat = 110
        /// `.padding(.horizontal, 8)`.
        static let horizontalPadding: CGFloat = 8
        /// `.padding(.vertical, 5)`.
        static let verticalPadding: CGFloat = 5
        /// `.lineLimit(2)` — 이 줄 수를 넘기는 순간 SwiftUI 가 꼬리를 지운다.
        static let lineLimit = 2

        /// 텍스트가 실제로 쓸 수 있는 폭(= 캡슐 − 좌우 패딩). 알림 캡슐은 화살표가 붙을 때 캡슐을 8pt
        /// **늘려** 이 값을 그대로 지킨다(`CheckMessageArrivalBubble.capsuleMaxWidth`).
        static let textWidth: CGFloat = capsuleMaxWidth - horizontalPadding * 2

        /// `.font(.system(.caption2, design: .rounded).weight(.semibold))` 의 AppKit 대역.
        /// SwiftUI 레이아웃을 헤드리스로 재는 가장 가까운 자리다.
        nonisolated(unsafe) static let font: NSFont = {
            let size = NSFont.preferredFont(forTextStyle: .caption2).pointSize
            let base = NSFont.systemFont(ofSize: size, weight: .semibold)
            guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
            return NSFont(descriptor: descriptor, size: size) ?? base
        }()

        /// 한 줄 높이(실측이 아니라 폰트에서 파생 — 폰트를 바꾸면 캡슐 높이도 따라온다).
        static let lineHeight: CGFloat = NSLayoutManager().defaultLineHeight(for: font)
    }

    // MARK: - 측정 (순수 함수 — 문자열과 Metrics 만 본다)

    /// AppKit 텍스트 레이아웃을 두 스레드에서 동시에 돌리지 않기 위한 자물쇠. 측정은 메시지 도착마다 한 번이라
    /// 직렬화 비용이 없고, 대신 테스트가 병렬로 스윕을 돌려도 흔들릴 자리가 사라진다.
    private static let layoutLock = NSLock()

    /// 이 문자열이 캡슐 안에서 차지하는 줄 수(순수 함수). `Metrics.textWidth` 로 감싸 실제로 줄바꿈시킨 뒤 센다 —
    /// 폭을 더해서 나누는 산식으로는 줄바꿈이 버리는 자투리를 못 본다.
    ///
    /// `strategy` 는 **줄바꿈 규칙**이다. 기본값(`[]`)은 "들어가는 데까지 채우고 아무 데서나 자른다",
    /// `.standard` 는 "낱말을 통째로 다음 줄로 민다". SwiftUI 가 실제로 어느 쪽으로 굴지는 글자에 따라 다르다
    /// (아래 `fitsCapsule` 주석 참조) — 그래서 판정은 둘 다 물어본다.
    nonisolated static func lineCount(
        _ text: String, strategy: NSParagraphStyle.LineBreakStrategy = []
    ) -> Int {
        layoutLock.lock()
        defer { layoutLock.unlock() }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakStrategy = strategy
        let storage = NSTextStorage(
            string: text, attributes: [.font: Metrics.font, .paragraphStyle: paragraph])
        let container = NSTextContainer(
            size: CGSize(width: Metrics.textWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        let layout = NSLayoutManager()
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        var lines = 0
        var index = 0
        while index < layout.numberOfGlyphs {
            var range = NSRange()
            _ = layout.lineFragmentRect(forGlyphAt: index, effectiveRange: &range)
            index = NSMaxRange(range)
            lines += 1
        }
        return lines
    }

    /// 줄바꿈 없이 한 줄로 폈을 때의 폭(순수 함수). 이름 자르기와 "그릴 게 있는가" 판정에 쓴다.
    nonisolated static func textWidth(_ text: String) -> CGFloat {
        layoutLock.lock()
        defer { layoutLock.unlock() }
        return (text as NSString).size(withAttributes: [.font: Metrics.font]).width
    }

    /// 이 문구가 캡슐 안에 **잘리지 않고** 들어가는가(순수 함수). 갈래 판정의 본 규칙이다.
    ///
    /// ── 왜 한 번만 재고 끝내지 않는가(실측으로 배운 것) ─────────────────────
    /// SwiftUI `Text` 의 줄바꿈은 TextKit 을 그대로 쓰지 않는다. 같은 폭(94pt)에서 실제로 그려 보고
    /// **꼬리가 그려졌는지 픽셀로** 확인하면, 폭이 똑같은(8.65pt) 한글끼리도 갈린다:
    ///   · "가가가…" → 낱말 안에서 잘라 붙인다(이름 "이유성" 기준 16자까지 2줄)
    ///   · "힣힣…" · "뷁뷁…" · "漢漢…" → **한 낱말로 보고 통째로 다음 줄로 민다**(10자에서 이미 3줄)
    /// 시스템이 한국어 낱말 사전을 보고 가르는 것이라 우리 쪽에서 재현할 수단이 없다. 그래서 판정은
    /// **세 가지를 모두** 통과할 때만 "들어간다"고 한다 — 어느 쪽으로 굴어도 안전한 답만 남긴다:
    ///   ① 아무 데서나 자르는 배치로 2줄 이내(`[]`)
    ///   ② 낱말을 통째로 미는 배치로도 2줄 이내(`.standard`)
    ///   ③ **CJK 가 섞인 낱말**은 그 하나가 한 줄 폭 안에 들어간다 — 통째로 밀렸을 때 한 줄을 넘으면
    ///      그 낱말 혼자 두 줄을 먹어 예산이 통째로 어긋난다(②는 한자 안에서는 잘라 버려 이걸 못 본다:
    ///      실측 "漢×18" 을 2줄이라고 하지만 화면에서는 10자에서 이미 잘린다).
    /// 대가는 **공백 없는 한글 11자 이상**이 알림형으로 가는 것이다(시스템이 잘라 주는 글자였다면 16자까지
    /// 됐다). 낱말 사전을 못 보는 이상 그쪽이 맞는 방향이다 — 잘못 말하면 본문이 잘리고, 잘못 알리면
    /// 메시지 창에서 볼 뿐이다. 그리고 띄어쓰기가 있는 실제 문장은 이 대가를 치르지 않는다
    /// ("회의 5분 뒤에 시작해요" 13자 인라인).
    nonisolated static func fitsCapsule(_ text: String) -> Bool {
        guard lineCount(text) <= Metrics.lineLimit else { return false }
        guard lineCount(text, strategy: .standard) <= Metrics.lineLimit else { return false }
        return cjkWordsFitOneLine(text)
    }

    /// CJK(한글·한자·가나)가 섞인 낱말이 저마다 한 줄 폭 안에 드는가(순수 함수).
    nonisolated static func cjkWordsFitOneLine(_ text: String) -> Bool {
        for word in text.split(whereSeparator: { $0.isWhitespace }) where word.contains(where: isCJK) {
            if textWidth(String(word)) > Metrics.textWidth { return false }
        }
        return true
    }

    /// 줄바꿈을 안에서 허락하지 않을 수 있는 글자인가(순수 함수). 한글(음절·자모)·한자·가나가 그렇다.
    nonisolated static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x1100...0x11FF, 0x3130...0x318F, 0xA960...0xA97F,   // 한글 자모
                 0xAC00...0xD7A3, 0xD7B0...0xD7FF:                    // 한글 음절
                return true
            case 0x3040...0x30FF, 0x31F0...0x31FF:                    // 가나
                return true
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF:   // 한자
                return true
            default:
                return false
            }
        }
    }

    // MARK: - 상수

    /// 말풍선이 이름에 내주는 최대 자소 수. 넘치면 `…` 로 자른다.
    static let nameLimit = 6

    /// 이름이 차지할 수 있는 최대 폭 = **한글 `nameLimit` 자 + 말줄임**. 곧 "오늘 한글 이름이 갖는 최대 폭"이라
    /// 한글·라틴 이름은 종전 그림 그대로고, 그보다 넓은 글자(이모지)로 된 이름만 몇 자를 본문에 내준다.
    static let nameWidthBudget: CGFloat = textWidth(String(repeating: "가", count: nameLimit) + "…")

    /// **안전망**(폭 규칙이 못 보는 것을 막는다). 폭이 0에 가까운 글자(제로폭 공백·결합문자)로만 채우면
    /// 200자도 폭 판정을 통과해 "이유성님: " 만 남은 빈 캡슐이 된다. 실제 글자로는 이 그물이 물리지 않는다 —
    /// 폭이 허락하는 가장 긴 본문이 33자(라틴 `i`)라 언제나 폭 규칙이 먼저 발동한다(테스트가 못 박는다).
    static let inlineGraphemeCeiling = 40

    /// "이건 내용이 아니라 알림"이라는 시각 신호. 문구 **맨 앞**에 붙는다 — 렌더러(`CheckGreetingBubble`)는
    /// 순수 Text 라 아이콘을 따로 얹을 자리가 없고, 문구 안에 있어야 어느 렌더러를 타든 신호가 살아남는다.
    static let arrivalIcon = "✉️"

    /// 도착 알림의 고정 꼬리. 저장소 말투를 따랐다("○○님 출근!" · "○○님이 콕 찔렀어요!" 계열).
    static let arrivalSuffix = "님 메시지 도착!"

    /// 말풍선에 실린 갈래. `Equatable` 이라 테스트가 "무엇을 골랐는가"를 문자열 대조 없이 본다.
    enum Form: Equatable {
        /// 캐릭터가 본문을 그대로 말한다(종전 그림).
        case inline(String)
        /// 내용은 띄우지 않고 도착만 알린다.
        case arrival(String)

        var text: String {
            switch self {
            case .inline(let text), .arrival(let text): return text
            }
        }
    }

    // MARK: - 갈래 판정

    /// 갈래 판정 + 문구 생성(순수 함수, 결과 캐시).
    nonisolated static func form(name: String, body: String) -> Form {
        let key = "\(name)\u{0}\(body)"
        if let hit = formCache.value(for: key) { return hit }
        let value = measuredForm(name: name, body: body)
        formCache.store(value, for: key)
        return value
    }

    /// 캐시 없이 실제로 재는 판정(순수 함수). 순서가 곧 규칙이다.
    ///
    /// 본문이 **그릴 게 없으면**(빈 값·공백만·제로폭만) 알림형으로 보낸다 — 인라인으로 만들면 콜론만
    /// 덩그러니 남는다("이유성님: "). 스토어가 빈 본문을 이미 거르지만 그 계약에 기대어 깨진 문구를 만들
    /// 이유는 없고, 보낸이는 어떤 경우에도 남긴다(누가 불렀는지가 이 기능의 절반이다).
    nonisolated static func measuredForm(name: String, body: String) -> Form {
        let shortName = clippedName(name)
        let flat = flattened(body)
        let arrival = Form.arrival(arrivalText(clippedName: shortName))

        // ① 화면에 그릴 게 있는가(공백·제로폭은 폭이 0이라 여기서 걸린다).
        guard textWidth(inkOnly(flat)) > 0 else { return arrival }
        // ② 안전망 — 위 주석 참조. 실제 글자에는 물리지 않는다.
        guard flat.count <= inlineGraphemeCeiling else { return arrival }
        // ③ 본 규칙 — 그리는 것과 같은 조건으로 재서 두 줄 안에 들어오는가.
        let spoken = "\(shortName)님: \(flat)"
        guard fitsCapsule(spoken) else { return arrival }
        // ④ 합성 결과가 알림 판정(`isArrival`)을 통과해 버리는 극단(이름이 봉투로 시작하고 본문이 접미사와
        //    똑같은 경우)은 인라인으로 내보내지 않는다. 내보내면 렌더러가 이걸 알림 캡슐로 그리고 클릭 자리까지
        //    붙어 그림과 문구가 어긋난다. 알림으로 보내면 본문은 안 새고 그림도 문구와 일치한다.
        guard !isArrival(spoken) else { return arrival }
        return .inline(spoken)
    }

    /// 이름 자르기(순수 함수). 자소 상한(`nameLimit`)과 폭 상한(`nameWidthBudget`)을 **둘 다** 지키는
    /// 가장 긴 앞부분을 고른다. 말줄임(`…`)도 폭을 먹으므로 후보마다 붙여서 잰다.
    nonisolated static func clippedName(_ name: String) -> String {
        var limit = min(name.count, nameLimit)
        while limit > 0 {
            let candidate = CheckOverlayController.clippedForBubble(name, limit: limit)
            if textWidth(candidate) <= nameWidthBudget { return candidate }
            limit -= 1
        }
        return name.isEmpty ? name : "…"
    }

    /// 표시용 한 줄 접기(순수 함수). 줄바꿈이 하나만 섞여도 **폭 예산 계산이 통째로 어긋난다** —
    /// 줄바꿈은 글자 폭과 무관하게 두 줄 중 하나를 통째로 먹어, 예산 안의 짧은 본문도 3줄로 밀어낸다
    /// (= 꼬리인 본문이 잘린다). 스토어가 제어문자를 이미 걸러 보내지만(MessageBody.sanitized),
    /// 폭 예산을 지키는 일은 표시 쪽 몫이고 **남이 정하는 문자열**에 그 계약을 걸어 둘 이유가 없다.
    /// 판정도 접은 뒤에 한다 — 화면에 그려지는 것이 이 문자열이기 때문이다.
    nonisolated static func flattened(_ body: String) -> String {
        body.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    }

    /// 공백을 걷어낸 본문(순수 함수). "그릴 게 있는가"는 공백을 빼고 봐야 한다 — 공백은 폭이 있지만
    /// 줄 끝에서 사라지고, 200개를 넣어도 캡슐에는 아무것도 안 그려진다.
    nonisolated static func inkOnly(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace })
    }

    /// 도착 알림 문구(순수 함수). **본문은 한 조각도 들어가지 않는다** — 길어서 못 띄우는 것인데
    /// 앞부분만 보이면 두 규칙이 섞인다.
    nonisolated static func arrivalText(name: String) -> String {
        arrivalText(clippedName: clippedName(name))
    }

    /// 이미 자른 이름으로 알림 문구를 만든다(순수 함수). 문구 조립을 **한 자리**로 모아 둔 것이다 —
    /// `measuredForm` 과 여기가 각자 조립하면 언젠가 한쪽만 바뀌고, 그러면 렌더러의 `isArrival` 이
    /// 한쪽 문구를 못 알아본다.
    nonisolated static func arrivalText(clippedName name: String) -> String {
        "\(arrivalIcon) \(name)\(arrivalSuffix)"
    }

    /// 이 문구가 알림형인가(순수 함수). 렌더러가 **문구만 보고** 갈래를 되찾는 유일한 길이다 —
    /// 엔진의 말풍선 통로(`greetingText`)는 문자열 하나뿐이고, 거기에 스타일 필드를 덧대면
    /// 리액션 열거값(`.poked(bubbleText:)`)까지 넓혀야 해서 울트라·peek 경로가 통째로 흔들린다.
    ///
    /// **오탐이 없는 이유**: 예전엔 "본문이 접미사(9자)만큼 길 수 없다(임계 5)"가 근거였는데, 폭 판정은
    /// 한글 10자에 띄어쓰기 있는 문장이면 그 이상도 허락하므로 그 논증이 죽었다. 그래서 근거를 판정 쪽으로 옮겼다 —
    /// `measuredForm` ④ 가 이 판정을 통과하는 인라인 문구를 **애초에 만들지 않는다**.
    nonisolated static func isArrival(_ text: String) -> Bool {
        text.hasPrefix("\(arrivalIcon) ") && text.hasSuffix(arrivalSuffix)
    }

    // ── 판정 캐시 ────────────────────────────────────────────────────────
    // 펌프가 tick(1초)마다 같은 메시지를 다시 물어본다(`showCurrentMessageBubble`). 같은 문자열을 그때마다
    // 레이아웃에 돌릴 이유가 없다. 계산은 자물쇠 **밖**에서 한다 — 레이아웃은 자기 자물쇠(`layoutLock`)가
    // 따로 지키고, 여기서 겹쳐 잠그면 두 자물쇠가 중첩된다(같은 값을 두 번 계산해 봐야 결과가 같다).

    private static let formCache = FormCache()

    private final class FormCache: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String: Form] = [:]

        func value(for key: String) -> Form? {
            lock.lock()
            defer { lock.unlock() }
            return entries[key]
        }

        func store(_ value: Form, for key: String) {
            lock.lock()
            defer { lock.unlock() }
            // 상한을 넘으면 통째로 비운다. LRU 를 세울 만한 자리가 아니다 — 실사용 유입은 메시지 몇 건이고,
            // 전수 스윕을 도는 테스트만 상한에 닿는다.
            if entries.count >= 512 { entries.removeAll(keepingCapacity: true) }
            entries[key] = value
        }
    }

    // ── 알림 말풍선의 클릭 자리(패널 좌표) ──────────────────────────────────
    // 말풍선은 `CheckOverlayCharacterView` 가 ZStack(.topLeading) 에 `padding(.leading 4, .top 8)` 로 얹는다.

    /// 말풍선 왼쪽 위 여백(패널 좌상단 기준).
    static let inset = CGPoint(x: 4, y: 8)

    /// 말풍선이 차지할 수 있는 최대 크기(2줄 기준 — `Metrics` 에서 파생한다). 실제 캡슐은 이보다 작을 수 있다 —
    /// 클릭 자리를 최대 footprint 로 잡는 편이 안전하다(그 위쪽 여백은 원래 아무도 안 쓴다).
    static let maxSize = CGSize(
        width: Metrics.capsuleMaxWidth,
        height: CGFloat(Metrics.lineLimit) * Metrics.lineHeight + Metrics.verticalPadding * 2
    )

    /// 패널 프레임(스크린 좌표, 좌하단 원점) 안에서 말풍선이 차지하는 사각형(순수 함수).
    nonisolated static func screenRect(inPanelFrame frame: NSRect) -> NSRect {
        NSRect(
            x: frame.minX + inset.x,
            y: frame.maxY - inset.y - maxSize.height,
            width: maxSize.width,
            height: maxSize.height
        )
    }
}

/// 도착 알림 말풍선. **평상시(짧은 메시지) 말풍선과 시각 언어가 같다**(흰 캡슐 + 얇은 테두리 + 그림자,
/// `.caption2` rounded semibold) — 다른 창처럼 보이면 캐릭터가 말한 것과 알림이 서로 다른 기계에서 온 것처럼
/// 읽힌다. 다른 점은 둘뿐이다: 문구 맨 앞의 봉투(`OverlayMessageBubble.arrivalIcon`)와, 열 곳이 있을 때만
/// 붙는 작은 화살표.
///
/// **애니메이션을 스스로 만들지 않는다** → `reduceMotion` 갈래도 없다. 말풍선의 등장/퇴장은 얹는 쪽
/// (`CheckOverlayCharacterView` 의 `.animation(.easeInOut(0.25), value: greetingText)`)이 소유하고,
/// 여기서 또 붙이면 같은 전환에 두 개의 곡선이 겹친다.
///
/// **화면 공유·녹화 노출**은 이 뷰가 사는 패널(`makePanel` 의 `sharingType = .none`)이 이미 막는다 —
/// 여기서 따로 할 일도, 풀어도 되는 것도 없다.
struct CheckMessageArrivalBubble: View {
    /// 이미 완성된 알림 문구(`OverlayMessageBubble.arrivalText`). 본문은 들어 있지 않다.
    let text: String

    /// 누르면 메시지 창을 여는 클로저. **그 창은 아직 없어서 지금은 언제나 nil 이고**, nil 이면
    /// 화살표도 버튼 성격도 붙지 않는다(누를 수 없는 자리에 누르라는 표시를 두지 않는다). 배선은 통합 담당.
    var onOpenMessages: (() -> Void)?

    /// 열 곳이 있을 때만 캡슐을 넓힌다. 화살표(≈5pt)+간격(3pt)을 텍스트에서 빼면 가용 폭이 94 → 86pt 가 되어
    /// 실측 예산(2줄)이 깨진다 — 그래서 폭을 8pt **늘려** 텍스트 94pt 를 그대로 지킨다.
    /// (4 + 118 = 122pt 로 패널 140pt 안이다.)
    private var capsuleMaxWidth: CGFloat {
        onOpenMessages == nil ? OverlayMessageBubble.maxSize.width : OverlayMessageBubble.maxSize.width + 8
    }

    var body: some View {
        // 화살표는 **세로 가운데**다. firstTextBaseline 로 두면 두 줄짜리 알림에서 첫 줄 오른쪽에 붙어
        // "여기부터 접힌 내용이 있다"처럼 읽힌다 — 이건 펼침 표시가 아니라 창을 여는 표시다.
        HStack(alignment: .center, spacing: 3) {
            Text(text)
                .font(.system(.caption2, design: .rounded).weight(.semibold))
                .foregroundStyle(.black.opacity(0.85))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if onOpenMessages != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.black.opacity(0.45))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.black.opacity(0.10), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        .frame(maxWidth: capsuleMaxWidth, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        // 실사용 클릭은 패널이 먹는다(CharacterHitTestingView 가 mouseDown 을 컨트롤러로 넘기고 super 를
        // 부르지 않아 SwiftUI 까지 내려오지 않는다 — 컨트롤러의 handleClick 이 같은 클로저를 부른다).
        // 그래도 여기 붙여 두는 이유는 이 뷰만 떼어 써도(미리보기·테스트) 계약이 같기 때문이다.
        .onTapGesture { onOpenMessages?() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(onOpenMessages == nil ? text : "\(text) 눌러서 메시지 열기")
        .accessibilityAddTraits(onOpenMessages == nil ? [] : .isButton)
    }
}
