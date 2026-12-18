import CheckCore
import CoreGraphics
import Foundation
import Observation

/// 미니게임 한 판을 **돌리는** 것(엔진 구동). 규칙은 코어 `TimingBarGame`·`FlappyGame`·`TetrisGame`·`CrossyGame`·`HillGame` 이고,
/// 이 타입은 맥 게임 잎 뷰(`TimingBarGameView`·`FlappyGameView`·`TetrisGameView`·`CrossyGameView`)가 `@State` 로 하던
/// 일 — 탭 → 전이, 프레임 시각 → `step(dt:)`, 시작·끝 알림 — 을 뷰 밖으로 꺼냈다. 그래서 macOS `swift test` 가
/// "탭 입력 → 상태 전이"를 화면 없이 구동한다.
///
/// 지키는 것(맥과 같다)
/// - **물리는 논리 좌표·시간 기준이다.** 화면 크기·주사율은 이 타입에 들어오지 않는다(등비 확대는 뷰의 일, dt 는 실제 경과).
///   dt 는 엔진의 `maxStep` 으로 잘린다 — 앱이 멈췄다 돌아온 첫 프레임이 몇 초를 한꺼번에 흘리지 않는다.
///   ⚠️ 그 상한은 **게임마다 다르다**: 타이밍 바·플래피는 1/30초, 테트리스는 **1/20초**다. 24Hz·30Hz 화면의 프레임 간격이
///   1/30 과 같거나 커서, 1/30 을 쓰면 매 프레임이 깎여 판이 실시간보다 느리게 돈다(근거표는 `TetrisGame.maxStep`).
/// - 시작 뒤 첫 프레임은 기준만 잡는다(정지해 있던 시간을 물려받지 않는다).
/// - 끝난 판은 **한 번만** 알린다(`onFinished`). 타이밍 바는 10라운드 완주, 플래피는 결과 확정(게임오버 유예 뒤),
///   테트리스는 `.result` 전이(탑아웃 유예 뒤 · `interrupt()` 포함 — 맥 잎 뷰의 `onChange(of: game.phase)` 와 같은 자리).
/// - 폰 전용 출구가 **둘**이다. 뜻이 다르므로 함수도 둘이다:
///   · `abandon()` — 판을 **기록 없이 버린다**(로그아웃 · 화면 경합 정리). 알리지 않으므로 제출도 없다.
///   · `endRound()` — 판을 **끝낸다**([그만두기] · 뒤로가기 · 5분 상한). 타이밍 바·플래피는 버리는 것과 같고,
///     **테트리스·길건너는 그 자리에서 점수를 확정해 알린다.**
/// - 앱이 내려가는 것은 출구가 아니다(폰 1.0.16) — 판을 **얼린다**(`pauseState`). 얼어 있는 동안 입력과 프레임이 전부 먼저 막힌다.
///
/// 폰 테트리스·길건너 입력(끌기·쓸기·탭)의 **판정도 여기 있다**(`canvasDragChanged`·`canvasDragEnded`).
/// 트래커를 뷰 `@State` 에 두지 않은 이유가 셋이다:
/// ① `DragGesture.Value` 에는 **시작 시각이 없다**(`time`·`location`·`startLocation`·`translation`·`velocity`·
///    `predictedEnd*` 뿐) — 탭 판정의 elapsed 를 내려면 누군가 첫 `time` 을 기억해야 한다.
/// ② 트래커는 값 타입이고 `drag(...)` 이 소비량을 쓴다 — 뷰 `@State` 에 두면 **터치 이벤트마다 body 가 재평가된다**(120Hz).
/// ③ 이 파일과 `GamesTetrisGesture.swift`·`GamesCrossyGesture.swift` 에는 `#if os(iOS)` 가 **없다** — 여기 두면
///    macOS `swift test` 가 손가락 좌표부터 조각 위치·아잉이 칸까지 화면 없이 구동한다.
@MainActor
@Observable
package final class GamesPlayController {
    /// `endRound()` 가 무엇을 했는가. 허브가 이 값으로 안내 문구를 고른다.
    package enum EndOutcome: Equatable, Sendable {
        /// 끝낼 판이 없었다(진행 중이 아니다 — 결과 카드는 그대로 둔다).
        case none
        /// 기록 없이 끝냈다(타이밍 바·플래피). 알리지 않았으므로 제출도 없다.
        case abandoned
        /// 그 점수로 **확정**했다(테트리스 · 길건너). `onFinished` 는 이 함수 안에서 이미 불렸다.
        case confirmed(Int)
    }

    package let kind: MiniGameKind
    package private(set) var timing: TimingBarGame
    package private(set) var flappy: FlappyGame
    package private(set) var tetris: TetrisGame
    package private(set) var crossy: CrossyGame
    /// 아잉 언덕 드라이브(2026-12-06 · 폰 1.0.24 후보). 코스는 **서울 날짜**다(`HillCourse.seed(for:)` — 설계서 §2.6) — 구동기의
    /// 씨앗(`seed`)은 쓰지 않는다. 출발하는 순간 `courseDate()` 의 날짜로 한 번 더 맞춘다(화면을 자정 전에 열어 둔 경우).
    package private(set) var hill: HillGame
    /// 아잉 탱크(폰 1.0.24) — 코어 화면 모형 한 벌(맥 잎 뷰와 같은 `TankScreen` · 조작은 `GamesTankStage` 의 조작 띠가 부른다).
    package private(set) var tank: TankScreen
    /// 탱크 시작 카드가 읽는 값(이어하기 자리 · 시작 때 최고 · 그룹이 막았나). 허브가 건다(`GamesMiniGameHub.wireTank`).
    @ObservationIgnored package var tankStart: (@MainActor () -> GamesTankStart)?
    /// 탱크가 6 · 11 · 16번째 판에 들어섰다(이어하기 자리 저장 — 허브가 건다).
    @ObservationIgnored package var onTankCheckpoint: (@MainActor (Int) -> Void)?
    /// 적을 맞혀 쓰러뜨렸을 때마다 +1(탱크 — 중간 햅틱).
    package private(set) var enemyHitSerial = 0
    /// 일시정지 상태(폰 1.0.16 · 전이 규칙은 코어 `MiniGamePauseState`, 언제 바꾸는지는 허브). 얼어 있으면 입력도 프레임도 판에 닿지 않는다.
    package private(set) var pauseState: MiniGamePauseState = .none
    /// 탭이 판에 먹혔을 때마다 +1(가벼운 햅틱의 방아쇠). **판이 실제로 바뀌었을 때만** 올린다 —
    /// 소진된 홀드·못 도는 회전은 조용해야 한다.
    package private(set) var tapSerial = 0
    /// 게임오버·완주마다 +1(한 번짜리 햅틱의 방아쇠).
    package private(set) var gameOverSerial = 0
    /// 하드드롭마다 +1(테트리스 — 단단한 햅틱). 이동·소프트드롭에는 **serial 이 없다**:
    /// 소프트드롭은 L1 에서 초당 56회, L5 에서 213회라 탭틱 엔진이 낼 수 있는 속도가 아니다.
    package private(set) var hardDropSerial = 0
    /// 줄을 **실제로 지운** 배치마다 +1(테트리스 — 묵직한 햅틱). 소거 없는 배치는 올리지 않는다.
    package private(set) var lineClearSerial = 0
    /// 커피를 **주운** 걸음마다 +1(언덕 — `.light` 햅틱 한 번, 설계서 §5.3). 페달을 누르고 있는 동안에는 햅틱이 없다 —
    /// 연속 입력이라 시끄럽다. 그래서 페달 누름은 `tapSerial` 도 안 올린다(`setHillPedal`).
    package private(set) var coffeeSerial = 0
    /// "커피 가득!" 팝(언덕 — 줍는 걸음의 사건 번호 · 걸음). 그림이 `GamesHillCoffeePop.ticksVisible` 동안 띄운다. 새 판이 켜지면 비운다.
    package private(set) var hillCoffeePop: GamesHillCoffeePop?

    /// 〔게임 스위치 12-12〕 새 판(시작 · 다시)을 켜도 되는가 — 허브가 건다(서버가 이 게임을 껐으면 거짓). 돌고 있는 판의 입력은 보지 않는다.
    @ObservationIgnored package var newRoundsAllowed: @MainActor () -> Bool = { true }
    /// 판이 **시작됐다**(탭으로 ready/결과 → 진행). 허브가 라운드 토큰을 챙긴다.
    @ObservationIgnored package var onStarted: (@MainActor () -> Void)?
    /// 유효하게 끝난 판의 점수. 판마다 한 번.
    @ObservationIgnored package var onFinished: (@MainActor (Int) -> Void)?
    /// 판이 도는 동안 `keepAliveInterval` 마다 한 번(길건너의 판 도중 토큰 감시 — 허브가 건다. 나머지 게임은 nil).
    /// 맥은 뷰의 Task 로 돌리지만(`CheckMiniGameWindowView` 의 토큰 감시) 폰은 프레임 루프에 얹었다: 판이 돌 때만 돌고,
    /// 판이 끝나거나 얼면 저절로 멈추며(정지 중에는 허브의 감시가 대신한다), 화면 없이 시험할 수 있다. 간격은 **tick 축**으로만 잰다 — 토큰의 나이는 허브가 자기 시계로 잰다.
    @ObservationIgnored package var onRoundKeepAlive: (@MainActor () -> Void)?
    /// 감시 간격(초 · 맥 `tokenKeeperInterval` 과 같다).
    package nonisolated static let keepAliveInterval: TimeInterval = 30
    @ObservationIgnored private var lastKeepAliveAt: Date?

    /// 이 판의 **벽시계 상한**(초 · 폰 테트리스만 — 허브가 `beginRound` 에서 건넨다. 기존 두 게임은 nil).
    /// 상한을 지나면 `tick(at:)` 이 판을 끝낸다(`endRound()`). 사용자 스위치로 주지 않는다.
    ///
    /// ⚠️ **절대 시각이 아니라 길이다.** 예전에는 허브가 `context.clock.now() + 15분` 으로 찍은 `Date` 를 건넸는데,
    /// 그 마감을 재는 `tick(at:)` 의 `now` 는 `TimelineView` 가 주는 **실제 벽시계**다. 축이 둘로 섞여 있어서
    /// 시계를 주입한 빌드(데모·테스트)에서는 마감이 **이미 지난 과거**로 찍혀 판이 첫 프레임에 죽었다.
    /// 길이로 받으면 기준점을 `tick` 이 자기 축에서 잡으므로 축이 하나뿐이고, 어느 시계를 주입하든 판은 15분을 산다.
    ///
    /// 반대쪽(주입 시계)으로 통일하지 않은 이유: `tick` 의 `now` 는 화면(`TimelineView`)이 주는 값이라 구동기가
    /// 바꿀 자리가 없다. 바꿀 수 있는 쪽 하나를 그 축으로 옮기는 것이 **유일한** 한 축 통일이다.
    @ObservationIgnored package var roundLimitSeconds: TimeInterval?

    /// 위 길이를 **tick 축**에서 절대 시각으로 굳힌 값. 판마다 첫 틱이 잡고, 새 판·출구가 비운다.
    @ObservationIgnored private var roundDeadline: Date?

    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var reportedFinish = false
    @ObservationIgnored private var seedSource: UInt64
    /// 언덕: 마지막으로 꺼낸 엔진 사건 번호. 엔진의 번호는 [다시] · 코스 바꾸기에도 이어 가므로(`HillGame.restart`) 되돌리지 않고,
    /// 엔진을 **갈아 끼울 때만**(`abandon` · 시험 주입) 새 엔진의 값으로 맞춘다.
    @ObservationIgnored private var hillEventSeq = 0
    /// 언덕 코스의 날짜(서울 날짜 씨앗의 재료). 허브가 주입 시계(`context.clock`)를 건넨다 — 시험 · 데모가 날짜를 고정할 수 있게.
    @ObservationIgnored package var courseDate: @MainActor () -> Date = { Date() }

    // MARK: 캔버스 제스처(폰 전용 · 화면 없이 구동된다)

    @ObservationIgnored private var gesture = TetrisGestureTracker(
        thresholds: TetrisGestureThresholds(cellWidth: TetrisLayout.cell))
    /// 길건너 트래커. 테트리스 것과 **따로** 두는 까닭은 규약이 다르기 때문이다 — 저쪽은 누적 소비량으로 여러 칸,
    /// 이쪽은 한 접촉 = 한 칸이고 떼기를 기다리지 않는다(`CrossyGestureTracker` 머리 주석).
    @ObservationIgnored private var crossyGesture = CrossyGestureTracker()
    /// 지금 따라가는 접촉의 시작점·첫 프레임 시각. 시작점이 바뀌면 새 접촉이다(`onEnded` 는 늘 오지 않는다).
    /// 두 게임이 **같은 칸**을 쓴다 — 구동기 하나는 게임 하나를 돌리므로 섞일 일이 없다.
    @ObservationIgnored private var gestureStartLocation: CGPoint?
    @ObservationIgnored private var gestureStartedAt: Date?

    /// - Parameter today: 언덕 시작 전 화면에 깔 코스의 날짜(서울). 허브는 주입 시계의 지금을 준다.
    package init(kind: MiniGameKind, seed: UInt64, today: Date = Date()) {
        self.kind = kind
        seedSource = seed
        timing = TimingBarGame(seed: seed)
        flappy = FlappyGame(seed: seed)
        tetris = TetrisGame(seed: seed)
        crossy = CrossyGame(seed: seed)
        hill = HillGame(seed: HillCourse.seed(for: today), course: HillCourse.current)
        tank = TankScreen(readyAt: 1)
        // 저장 속성을 다 채운 뒤에 읽는다(`hill` 을 읽는 것은 self 접근이다 — 탱크 칸이 더해져 순서가 바뀌었다).
        hillEventSeq = hill.eventCount
    }

    // MARK: 읽기

    /// 프레임 루프가 돌아야 하는가.
    package var isPlaying: Bool {
        switch kind {
        case .timingBar: return timing.isPlaying
        case .flappy: return flappy.isPlaying
        case .tetris: return tetris.isPlaying
        // 길건너는 죽음 연출(`.over`)까지 '돌고 있다'다 — 차·통나무가 계속 흘러야 화면이 안 얼어 보인다
        // (`CrossyGame.isPlaying` 이 그렇게 쓰여 있다). 그래서 프레임 루프도 그때까지 돈다.
        case .crossy: return crossy.isPlaying
        // 언덕도 끝 연출(`.over` — 넘어져 구르는 1.5초)까지 '돌고 있다'다(`HillGame.isPlaying`). 물리가 입력 없이 계속 돈다.
        case .hill: return hill.isPlaying
        // 아잉 탱크 — 판 소개 · 놀이 · 판 깸 · 맞음 · 끝 연출 모두 '돈다'(코어 `TankScreen.isRunning`).
        case .tank: return tank.isRunning
        }
    }

    /// 판이 얼어 있는가(정지 카드 · 3-2-1 둘 다 참이다).
    package var isFrozen: Bool { pauseState.isFrozen }

    /// 지금(또는 마지막) 판의 점수.
    package var score: Int {
        switch kind {
        case .timingBar: return timing.total
        case .flappy: return flappy.score
        case .tetris: return tetris.score
        case .crossy: return crossy.score
        case .hill: return hill.score
        case .tank: return tank.engine.score
        }
    }

    // MARK: 입력

    /// 캔버스 탭(맥의 클릭·스페이스와 같은 한 번의 행동).
    ///
    /// ⚠️ 테트리스만 뜻이 갈린다: 진행 중이면 **시계 회전**이다(반시계는 버튼, 하드드롭도 버튼 — 설계 G).
    /// 맥처럼 `game.action()` 을 그대로 부르면 판 위 탭 한 번이 **하드드롭**이 되어, 조각을 돌리려던 손가락이
    /// 판을 끝낸다. 시작 전·결과 카드에서만 `action()`(= 새 판)이다.
    package func tap(tankHit: TankStartChoice.Button? = nil) {
        guard !isFrozen else { return }
        // 〔게임 스위치〕 판 밖의 탭은 새 판(시작 · 다시 · 언덕 결과 → 시작 전)이다 — 꺼진 게임이면 듣지 않는다.
        guard isPlaying || newRoundsAllowed() else { return }
        let wasPlaying = isPlaying
        switch kind {
        case .timingBar:
            let before = timing
            timing.tap()
            if timing != before { tapSerial &+= 1 }
        case .flappy:
            let before = flappy.flapCount
            let beforePhase = flappy.phase
            flappy.flap()
            if flappy.flapCount != before || flappy.phase != beforePhase { tapSerial &+= 1 }
        case .tetris:
            if tetris.isPlaying {
                rotate(clockwise: true)
            } else {
                let before = tetris
                tetris.action()
                if tetris != before { tapSerial &+= 1 }
            }
        case .crossy:
            // 길건너는 탭의 뜻이 둘이다(설계 D3): 진행 중이면 **앞으로 한 칸**(맥의 마우스 다운과 같은 뜻),
            // 시작 전·결과면 `action()`(새 판 + 그 판의 첫 한 칸). 죽음 연출 중엔 엔진이 양쪽 다 무시한다.
            let before = crossy
            if crossy.isPlaying {
                crossy.input(.forward)
            } else {
                crossy.action()
            }
            if crossy != before { tapSerial &+= 1 }
        case .hill:
            // 언덕의 캔버스 탭은 **카드에서만** 뜻이 있다(설계서 §2.1): 시작 카드 = 출발, 결과 카드 = 같은 코스로 시작 전 화면.
            // 달리는 중 · 끝 연출 중의 탭은 아무것도 안 한다 — 조작은 페달 둘이다(엔진 `action()` 이 그 둘을 무시한다).
            let before = hill.phase
            if hill.phase == .ready { hill.setCourseSeed(HillCourse.seed(for: courseDate())) }
            hill.action()
            if hill.phase != before { tapSerial &+= 1 }
        case .tank:
            // 탱크는 판 위 톡이 **시작 · 다시**뿐이다(설계서 §7.2 — 놀이 중에는 아무것도 안 한다). 막대 · 단추는 판을 켜지 않는다.
            guard !tank.isRunning else { break }
            let start = tankStart?() ?? GamesTankStart()
            seedSource &+= 0x9E37_79B9
            _ = tank.start(stage: TankStartChoice.startStage(hit: tankHit, checkpoint: start.checkpoint),
                           seed: seedSource == 0 ? 1 : seedSource, best: start.best)
            if tank.isRunning { tapSerial &+= 1 }
        }
        noteRoundStartIfNeeded(wasPlaying: wasPlaying)
    }

    /// 판이 **새로 켜진 순간**의 뒷정리 한 벌(라운드 토큰 요청 · 틱 기준점 · 상한 기준점 · 트래커 비우기).
    ///
    /// 판을 켜는 길이 둘이다: 캔버스 탭(`tap()` — 네 게임 전부)과 **언덕 페달**(`setHillPedal` — 시작 카드에서 페달을 밟으면 출발,
    /// 설계서 §2.1). ⚠️ 둘 다 **이 함수를 지나야 한다** — 길건너 쓸기가 판을 켜던 때처럼 이 뒷정리를 건너뛴 길이 하나라도 있으면
    /// 그 판은 토큰 없이 돌고 **점수가 조용히 사라진다**(`hopCrossy` 주석).
    private func noteRoundStartIfNeeded(wasPlaying: Bool) {
        if isPlaying, !wasPlaying {
            reportedFinish = false
            lastTick = nil
            lastKeepAliveAt = nil
            // 새 판의 상한 기준점은 **이 판의 첫 틱**이 다시 잡는다 — 앞 판의 기준점을 물려받으면 즉사한다.
            roundDeadline = nil
            // ⚠️ **이 줄을 지우지 마라.** 앞 끌기의 축 잠금·소비량이 남은 채 새 판이 켜지면, 다음 `onChanged` 의
            //    `translation` 은 0 부터인데 `consumed` 는 옛 값이라 `pending = 0 − consumed` 가 큰 반대 부호가 된다 —
            //    **손도 안 댄 첫 조각이 곧장 옆으로 가거나 바닥까지 소프트드롭된다.** 화면 쪽 방어
            //    (`GamesMiniGameScreen` 의 접촉 소진 표시)와 **짝**이다: 저쪽은 같은 손가락을 막고, 여기는
            //    어느 경로로 새 판이 켜지든 트래커를 비운다.
            resetGesture()
            // 언덕: 지난 판의 "커피 가득!" 팝을 버린다 — 걸음 수는 판마다 0 부터라 남겨 두면 새 판의 같은 걸음에서 다시 뜬다(맥과 같은 처리).
            hillCoffeePop = nil
            onStarted?()
        }
    }

    // MARK: 언덕 페달(폰 · 누르고 있기)

    /// 페달 하나가 눌리거나 떼어졌다(화면 페달의 `@GestureState` 가 바뀔 때 · 보이스오버 길게 누름 통과).
    ///
    /// - 시작 전이면 어느 쪽이든 **누르는 순간 출발**한다(엔진 `setControls` · 설계서 §2.1). 그 직전에 오늘 코스로 맞춘다.
    /// - 얼어 있으면 **놓는 쪽만** 듣는다. 정지 · 3-2-1 동안 스크림 뒤에서 차가 움직이면 정지가 아니고, 얼 때 이미 둘 다 놓았다
    ///   (`setPauseState`). 그래서 손가락을 댄 채 재개하면 **다시 밟아야** 간다 — 맥 키 래치 ③(정지가 눌림을 비운다)과 같은 뜻이다.
    /// - 끝 연출 · 결과에서는 엔진이 저장하지 않는다(죽는 순간 누르고 있던 손가락이 다음 판에 남지 않게).
    /// - 페달 누름은 **햅틱을 내지 않는다**(`tapSerial` 을 안 올린다 — 연속 입력이라 시끄럽다, 설계서 §5.3).
    package func setHillPedal(_ pedal: GamesHillPedal, pressed: Bool) {
        guard kind == .hill else { return }
        var gas = hill.gasHeld
        var brake = hill.brakeHeld
        switch pedal {
        case .gas: gas = pressed
        case .brake: brake = pressed
        }
        guard gas != hill.gasHeld || brake != hill.brakeHeld else { return }
        if isFrozen {
            guard !pressed else { return }
            hill.setControls(gas: gas, brake: brake)
            return
        }
        let wasPlaying = isPlaying
        // 〔게임 스위치〕 시작 카드에서 페달을 밟으면 출발이다 — 꺼진 게임이면 듣지 않는다(놓는 쪽은 그대로).
        if !wasPlaying, gas || brake, !newRoundsAllowed() { return }
        if hill.phase == .ready { hill.setCourseSeed(HillCourse.seed(for: courseDate())) }
        hill.setControls(gas: gas, brake: brake)
        noteRoundStartIfNeeded(wasPlaying: wasPlaying)
    }

    /// 누르고 있던 페달 둘을 놓는다(화면이 사라질 때 · 페달 줄이 죽을 때 — 출구가 어디든 같은 한 줄).
    package func releaseHillPedals() {
        guard kind == .hill, hill.gasHeld || hill.brakeHeld else { return }
        hill.releaseControls()
    }

    /// 엔진 사건을 꺼내 화면 효과로 옮긴다(커피 → 팝 + `.light` 햅틱 한 번). "앗!" · 끝 말풍선은 사건이 아니라 상태
    /// (`phase` · `endReason`)에서 그림이 바로 그린다 — 사건은 놓쳐도(정지 중 · 다른 판) 상태는 안 놓친다.
    private func drainHillEvents() {
        let fresh = hill.events(after: hillEventSeq)
        guard let newest = fresh.last else { return }
        for event in fresh {
            if case .coffee = event.kind {
                coffeeSerial &+= 1
                hillCoffeePop = GamesHillCoffeePop(serial: event.seq, tick: event.tick)
            } else if let line = HillStuntText.pop(event.kind) {
                // 묘기 코스: "한 바퀴! 커피 +20%"(초록) · "더 빨리!"(흰색) — 같은 팝 자리.
                let flip: Bool
                if case .flip = event.kind { flip = true } else { flip = false }
                hillCoffeePop = GamesHillCoffeePop(serial: event.seq, tick: event.tick, text: line, tint: flip ? .fuel : .white)
            }
        }
        hillEventSeq = newest.seq
    }

    /// 회전. 캔버스 탭이 시계, 버튼이 반시계다(설계 G — 버튼도 시계면 자리 하나를 버리고 반시계가 폰에서 사라진다).
    package func rotate(clockwise: Bool) {
        guard kind == .tetris, !isFrozen else { return }
        let before = tetris.active
        tetris.rotate(clockwise: clockwise)
        if tetris.active != before { tapSerial &+= 1 }
    }

    /// 길건너 방향 한 칸(캔버스 쓸기). 막힌 칸이면 엔진이 제자리 통통으로 받는다 — 화면이 미리 거르지 않는다.
    ///
    /// ⚠️ **진행 중일 때만**이다. 시작 전 보드에서도 `input(_:)` 은 엔진이 새 판을 여는데, 이 길은 `tap()` 의
    ///    뒷정리(라운드 토큰 요청 · 틱 기준점 · 트래커 비우기)를 하나도 안 지난다 — 쓸기로 켜진 판이 토큰 없이
    ///    돌면 **점수가 조용히 사라진다.** 시작 전 첫 접촉은 화면의 시작 래치가 `tap()` 으로 받는다.
    ///
    /// 죽음 연출(`.over`) 중에는 엔진이 스스로 무시한다 — 여기서 또 거르지 않는다.
    package func hopCrossy(_ direction: CrossyGame.Direction) {
        guard kind == .crossy, crossy.isPlaying, !isFrozen else { return }
        let before = crossy
        crossy.input(direction)
        if crossy != before { tapSerial &+= 1 }
    }

    /// 홀드(조각당 1회). 소진됐으면 엔진이 no-op 이고 **serial 도 안 올린다** — 눌러도 조용하다.
    ///
    /// 갈아탄 조각이 스폰 자리에서 막히면 **그 자리에서 판이 끝난다**(`spawn(fromHold:)` 의 블록아웃).
    /// 그 전이는 프레임 루프 **밖**에서 일어나므로 `tick` 의 게임오버 판정이 못 본다 — 다음 틱은 `step` 전에
    /// 이미 `.over` 를 읽어 `wasOver` 로 접는다. 그래서 여기서 직접 센다(안 그러면 이 경로에서만 `.error` 햅틱이 빠진다).
    package func hold() {
        guard kind == .tetris, !isFrozen else { return }
        let before = tetris.holdUsed
        let beforePiece = tetris.active
        let mark = tetrisHapticMark()
        tetris.holdCurrentPiece()
        if tetris.holdUsed != before || tetris.active != beforePiece { tapSerial &+= 1 }
        noteTetrisHaptics(since: mark)
    }

    /// [즉시 내리기] 버튼. **진행 중일 때만** — 시작·다시는 캔버스가 한다(버튼이 판을 켜면 켜자마자 한 조각이 떨어진다).
    ///
    /// 하드드롭은 락딜레이를 안 기다리고 **그 자리에서** 굳혀 줄을 지운다 — 프레임 루프 밖이라 `tick` 의 소거
    /// 판정이 못 본다(다음 틱은 `step` 직전 값을 기준으로 삼으므로 이미 오른 소거가 기준값에 들어간다).
    /// 여기서 안 세면 설계 K 의 묵직한 햅틱이 **테트리스에서 제일 잦은 소거 경로**에서 통째로 빠진다.
    package func hardDrop() {
        guard kind == .tetris, tetris.phase == .running, !isFrozen else { return }
        let mark = tetrisHapticMark()
        tetris.action()
        hardDropSerial &+= 1
        noteTetrisHaptics(since: mark)
    }

    /// 엔진을 **프레임 루프 밖에서** 건드리기 직전의 햅틱 기준점(마지막 소거 시각 · 이미 끝난 판인가).
    private func tetrisHapticMark() -> (clearedAt: TimeInterval?, wasOver: Bool) {
        var wasOver = false
        if case .over = tetris.phase { wasOver = true }
        return (tetris.lastClear?.at, wasOver)
    }

    /// 기준점 뒤에 **새로 생긴** 소거·게임오버를 센다. `tick(at:)` 의 테트리스 갈래와 **같은 판정 한 벌**이다 —
    /// 버튼·탭은 프레임 루프를 안 지나므로 여기서 세지 않으면 그 경로의 햅틱이 없다.
    /// 두 번 세지 않는다: `tick` 은 자기 `step(dt:)` **직전** 값을 기준으로 잡으므로 여기서 이미 오른 것은 그 기준에 든다.
    /// (`lastClear` 는 소거가 0줄인 배치에도 적힌다 — 그래서 `lines > 0` 이 있어야 한다.)
    private func noteTetrisHaptics(since mark: (clearedAt: TimeInterval?, wasOver: Bool)) {
        if let clear = tetris.lastClear, clear.lines > 0, clear.at != mark.clearedAt { lineClearSerial &+= 1 }
        if !mark.wasOver, case .over = tetris.phase { gameOverSerial &+= 1 }
    }

    /// 가로 한 칸 — **엔진 무수정**이다. 누름과 뗌을 **같은 호출 안에서 연달아** 준다:
    /// `updateRepeat(pressed:)` 가 `shift(by:)` 를 즉시 하고 뗌은 이동을 안 주므로, 쌍 사이에 시간이 안 흘러
    /// DAS(0.167초)가 만기될 수 없고 쌍이 끝나면 반복 상태가 완전히 원상복구된다.
    /// ⚠️ **쌍 사이에 `step(dt:)` 을 끼우지 마라** — 그 순간 자동 반복이 살아나 한 번의 걸음이 여러 칸이 된다.
    ///
    /// 이 배선은 엔진 내부 구현에 기대므로 계약 테스트가 못 박는다 —
    /// **이 함수를 실제로 지나는** `theSidewaysStepIsSymmetricAndLeavesNoRepeat`(`GamesTetrisWiringTests`)이다.
    /// ⚠️ 엔진을 직접 부르는 쪽(`aPressReleasePairMovesExactlyOneCellAndArmsNoRepeat` · 맥 타깃)은 `feed` 를
    /// **한 번도 안 지난다**: 뗌을 지워도, `.moveRight` 갈래를 통째로 `break` 로 무력화해도 초록이었다(뮤테이션 실측).
    /// 엔진 계약과 이 배선은 서로를 대신하지 못한다 — 둘 다 있어야 한다.
    package func moveLeftOneCell() { feed(.moveLeft) }
    package func moveRightOneCell() { feed(.moveRight) }
    /// 세로 한 칸(엔진 `softDropOneCell` — 한 칸 · 1점 · 접지 리셋 예산 안 씀 · 중력 되감기).
    package func softDropOneCell() { feed(.softDrop) }

    private func feed(_ step: TetrisGestureStep) {
        guard kind == .tetris, tetris.phase == .running, !isFrozen else { return }
        switch step {
        case .moveLeft:
            tetris.setLeftHeld(true)
            tetris.setLeftHeld(false)
        case .moveRight:
            tetris.setRightHeld(true)
            tetris.setRightHeld(false)
        case .softDrop:
            tetris.softDropOneCell()
        }
    }

    // MARK: 캔버스 끌기 판정(테트리스 걸음 · 길건너 쓸기)

    /// 화면 배율이 정해졌다(또는 바뀌었다) — 한 칸 문턱은 **화면 셀 폭**이다(논리 13 × 배율).
    package func updateCellWidth(_ width: CGFloat) {
        gesture.updateCellWidth(width)
    }

    /// `DragGesture.onChanged` — 시작점부터의 누적 이동을 그대로 넘기면 새로 생긴 걸음이 엔진에 먹는다.
    /// 시각(`value.time`)은 **탭 판정용**이다: 첫 프레임의 시각을 기억해 뒀다가 `canvasDragEnded` 에서 elapsed 를 낸다.
    package func canvasDragChanged(startLocation: CGPoint, translation: CGSize, at time: Date) {
        guard kind.usesCanvasDragTracker, !isFrozen else { return }
        if gestureStartLocation != startLocation {
            gestureStartLocation = startLocation
            gestureStartedAt = time
        }
        switch kind {
        case .tetris:
            for step in gesture.drag(startLocation: startLocation, translation: translation) { feed(step) }
        case .crossy:
            // 쓸기는 **떼기를 기다리지 않는다**(설계 D3) — 문턱을 넘는 그 순간 방향 하나가 엔진에 들어간다.
            // 엔진이 뛰는 중 입력을 한 칸만 줄 세우므로 화면이 미리 거를 것은 없다(그건 규칙이다).
            guard let direction = crossyGesture.drag(startLocation: startLocation, translation: translation) else { return }
            hopCrossy(direction)
        case .timingBar, .flappy, .hill, .tank:
            return
        }
    }

    /// `DragGesture.onEnded` — 탭(8pt 미만 · 0.25초 안)이면 **테트리스는 시계 회전, 길건너는 앞으로 한 칸**이다
    /// (길건너의 '시작 전·결과면 새 판'은 화면의 시작 래치가 `tap()` 으로 받는다 — 이 길은 진행 중에만 온다).
    /// - Returns: 이 끌기가 탭이었는가(그 동작을 시도했는가).
    @discardableResult
    package func canvasDragEnded(translation: CGSize, at time: Date) -> Bool {
        guard kind.usesCanvasDragTracker, !isFrozen else { return false }
        let elapsed = gestureStartedAt.map { max(0, time.timeIntervalSince($0)) } ?? 0
        gestureStartLocation = nil
        gestureStartedAt = nil
        switch kind {
        case .tetris:
            guard gesture.end(translation: translation, elapsed: elapsed) else { return false }
            rotate(clockwise: true)
            return true
        case .crossy:
            guard crossyGesture.end(translation: translation, elapsed: elapsed) else { return false }
            tap()
            return true
        case .timingBar, .flappy, .hill, .tank:
            return false
        }
    }

    /// 새 판·출구에서 트래커를 비운다. 안 비우면 앞 끌기의 축 잠금·소비량이 다음 판으로 샌다.
    private func resetGesture() {
        _ = gesture.end(translation: .zero, elapsed: 0)
        _ = crossyGesture.end(translation: .zero, elapsed: 0)
        gestureStartLocation = nil
        gestureStartedAt = nil
    }

    // MARK: 프레임

    /// 프레임 시각 한 번(뷰의 TimelineView 가 날짜가 바뀔 때 부른다).
    package func tick(at now: Date) {
        guard isPlaying else {
            lastTick = nil
            lastKeepAliveAt = nil
            return
        }
        // 얼어 있으면 판에 시간이 안 흐른다. 기준점을 비워 **풀린 뒤 첫 프레임은 기준만 잡는다** — 멈춘 시간을 dt 로 물려받지 않는다.
        // 판 도중 토큰 감시도 여기서 안 돈다: 정지 중에는 허브의 감시가 대신한다(`pauseWatchTick`).
        guard !isFrozen else {
            lastTick = nil
            return
        }
        if let keepAlive = onRoundKeepAlive {
            if let last = lastKeepAliveAt {
                if now.timeIntervalSince(last) >= Self.keepAliveInterval {
                    lastKeepAliveAt = now
                    keepAlive()
                }
            } else {
                lastKeepAliveAt = now
            }
        }
        // 판 상한은 **가드 뒤 · dt 계산 앞**이다: 첫 프레임(기준만 잡는 프레임)에서도 걸려야
        // 앱이 오래 멈춰 있다 돌아온 그 순간에 판이 끝난다.
        // 기준점도 **여기서** 잡는다 — 그래야 마감과 그걸 재는 `now` 가 같은 축에 있다(`roundLimitSeconds` 주석).
        // ⚠️ **정지 시간을 빼지 않는다.** 이 상한은 게임 시간이 아니라 토큰 예산이고(12 + 15 + 1 = 28 < 서버 TTL 30분), 서버는 정지를 모른다.
        //    빼 주면 고의로 늘인 판 + 정지 5분이 33분이 되어 판이 통째로 거절된다. 정직한 판은 최장 8.7분 + 정지 5분 = 13.7분이라 안 걸린다.
        //    얼어 있는 동안은 이 줄에 닿지 않으므로, 고의로 늘인 판이 마감을 걸쳐 얼면 최악 12 + 15 + 5 = 32분까지 간다 — 그 판은 인편이 토큰만 버리고
        //    새 토큰으로 올린다(12-18 · 코어 `ageOut` — 예전에는 `submitTokenDead` 로 버렸다).
        if kind == .tetris, let limit = roundLimitSeconds {
            let deadline = roundDeadline ?? now.addingTimeInterval(limit)
            roundDeadline = deadline
            if now >= deadline {
                endRound()
                return
            }
        }
        defer { lastTick = now }
        guard let last = lastTick else { return }
        let dt = now.timeIntervalSince(last)
        switch kind {
        case .timingBar:
            timing.step(dt: dt)
            if case .finished(let total) = timing.phase, !reportedFinish {
                reportedFinish = true
                gameOverSerial &+= 1
                onFinished?(total)
            }
        case .flappy:
            let wasRunning = flappy.phase == .running
            flappy.step(dt: dt)
            if wasRunning, case .over = flappy.phase { gameOverSerial &+= 1 }
            if flappy.phase == .result, !reportedFinish {
                reportedFinish = true
                onFinished?(flappy.score)
            }
        case .tetris:
            // 소거·게임오버 햅틱 판정은 버튼 경로(`hardDrop()`·`hold()`)와 **한 벌**이다.
            let mark = tetrisHapticMark()
            tetris.step(dt: dt)
            noteTetrisHaptics(since: mark)
            // 맥 잎 뷰의 `onChange(of: game.phase)` 와 같은 자리 — `.result` 로 들어간 순간이 확정이다.
            if tetris.phase == .result, !reportedFinish {
                reportedFinish = true
                onFinished?(tetris.score)
            }
        case .crossy:
            // 게임오버 햅틱은 running → over 전이에서(플래피와 같은 자리), 확정은 `.result` 로 들어간 순간이다.
            let wasRunning = crossy.phase == .running
            crossy.step(dt: dt)
            if wasRunning, case .over = crossy.phase { gameOverSerial &+= 1 }
            if crossy.phase == .result, !reportedFinish {
                reportedFinish = true
                onFinished?(crossy.score)
            }
        case .hill:
            // 시간은 **정수 단위로만** 엔진에 들어간다(설계서 §3.1): 프레임 사이 나노초 → 1/120,000초 단위 → 1,000 단위마다
            // 1/120초 한 걸음(한 프레임 상한 4걸음). 세 기기가 같은 걸음을 밟는 자리라 `step(dt:)` 같은 실수 시간이 없다.
            let wasRunning = hill.phase == .running
            hill.advance(units: HillGame.units(nanoseconds: Int64((dt * 1_000_000_000).rounded())))
            drainHillEvents()
            // 게임오버 햅틱은 running → over 전이에서(머리 닿음 · 커피 떨어짐 · 코스 끝), 확정은 `.result` 로 들어간 순간이다.
            // 페달은 엔진이 끝나는 걸음에 이미 놓았다(`HillGame.end` → `releaseControls`).
            if wasRunning, case .over = hill.phase { gameOverSerial &+= 1 }
            if hill.phase == .result, !reportedFinish {
                reportedFinish = true
                onFinished?(hill.score)
            }
        case .tank:
            let notes = tank.frame(dt: dt, frozen: false)
            noteTankHaptics(tank.game.frameEvents)
            for note in notes {
                switch note {
                case .checkpoint(let stage): onTankCheckpoint?(stage)
                case .finished(let score):
                    guard !reportedFinish else { break }
                    reportedFinish = true
                    onFinished?(score)
                case .playing, .score: break
                }
            }
        }
    }

    // MARK: 출구

    /// 판을 **기록 없이** 버린다(로그아웃 · 화면 경합 정리). 시작 전 화면으로 돌아간다.
    /// 진행 중이 아니면 아무것도 하지 않는다(결과 카드는 그대로 둔다). 끝났다고 알리지 않는다 — 그래서 제출도 없다.
    ///
    /// ⚠️ **[그만두기]·뒤로가기는 여기가 아니라 `endRound()` 다.** 셋의 의도가 다르다: 로그아웃은 남의 계정에
    /// 점수를 올리면 안 되고, 화면 경합 정리는 아직 시작도 안 한 판을 치우는 것이고, [그만두기]·뒤로가기는
    /// 사람이 **실제로 쌓아 올린 판**이다. 여기에 테트리스 제출을 넣으면 그 셋이 한꺼번에 제출 쪽으로 넘어간다.
    /// - Returns: 진행 중인 판을 실제로 끝냈는가.
    @discardableResult
    package func abandon() -> Bool {
        guard isPlaying else { return false }
        pauseState = .none
        reportedFinish = true
        lastTick = nil
        lastKeepAliveAt = nil
        // 상한은 **길이와 기준점 둘 다** 비운다 — 다음 판의 길이는 허브가 `beginRound` 에서 다시 건네고,
        // 기준점은 그 판의 첫 틱이 다시 잡는다.
        roundLimitSeconds = nil
        roundDeadline = nil
        resetGesture()
        switch kind {
        case .timingBar:
            timing.invalidate()
        case .flappy:
            // 플래피 규칙에는 '무효'가 없다(interrupt 는 그 점수로 결과를 확정한다) — 새 판(시작 전)으로 갈아 끼운다.
            seedSource &+= 0x9E37_79B9
            flappy = FlappyGame(seed: seedSource)
        case .tetris:
            // 테트리스도 같다(`interrupt()` 는 확정이다) — 버리려면 새 판으로 갈아 끼워야 한다.
            seedSource &+= 0x9E37_79B9
            tetris = TetrisGame(seed: seedSource)
        case .crossy:
            // 길건너도 같다 — `CrossyGame.interrupt()` 는 **그 점수로 결과를 확정**한다(그래서 버릴 때 쓰면 안 된다).
            seedSource &+= 0x9E37_79B9
            crossy = CrossyGame(seed: seedSource)
        case .hill:
            // 언덕도 같다 — `HillGame.interrupt()` 는 **그때까지 거리로 확정**이다. 버리려면 오늘 코스의 시작 전 판으로 갈아 끼운다
            // (페달 눌림도 같이 사라진다). 새 엔진은 사건 번호가 0 부터라 들고 있던 번호를 그 값에 맞춘다.
            hill = HillGame(seed: HillCourse.seed(for: courseDate()), course: HillCourse.current)
            hillEventSeq = hill.eventCount
            hillCoffeePop = nil
        case .tank:
            // `TankScreen.interrupt()` 는 **그 점수로 결과를 확정**한다 — 버릴 때는 새 시작 카드로 갈아 끼운다.
            tank = TankScreen(readyAt: tankStart?().checkpoint ?? 1)
        }
        return true
    }

    /// 판을 **끝낸다**([그만두기] · 뒤로가기 · 5분 상한). 타이밍 바·플래피는 `abandon()` 과 같고,
    /// **테트리스·길건너는 그 자리에서 점수를 확정해 알린다.**
    ///
    /// 플래피는 맥과 다르다: 맥은 접어도 그 점수가 남지만 폰은 **버린다**(2026-11-01 사용자 답 "지금처럼 버림").
    ///
    /// **앱이 내려가는 것은 여기로 오지 않는다**(폰 1.0.16) — 판을 얼리고 돌아와서 이어 한다(`GamesMiniGameHub.appDidEnterBackground`).
    /// 스크림 + 3-2-1 + 5분 상한이 "내려 놓고 생각하기"를 막는다. iOS 가 앱을 죽이는 경우는 허브의 임시 항목이 그 점수를 건진다.
    ///
    /// ⚠️ `interrupt()` 뒤에는 **tick 이 다시 오지 않는다**: phase 가 `.result` → `isPlaying` false →
    /// `TimelineView(paused:)` 가 멈춘다. 맥은 `.onChange(of: game.phase)` 가 알리지만 폰 구동기에는 그 관찰자가
    /// 없다 — 여기서 직접 `onFinished` 를 부르지 않으면 **점수가 조용히 사라진다.**
    @discardableResult
    package func endRound() -> EndOutcome {
        guard isPlaying else { return .none }
        pauseState = .none
        switch kind {
        case .timingBar, .flappy:
            return abandon() ? .abandoned : .none
        case .tank:
            // 맥과 같다 — [그만두기] · 뒤로 · 5분 상한 = 그때까지 깬 판으로 확정(설계서 §8.2 `quittingKeepsTheScore`).
            reportedFinish = true
            lastTick = nil
            lastKeepAliveAt = nil
            roundLimitSeconds = nil
            roundDeadline = nil
            resetGesture()
            _ = tank.interrupt()
            let score = tank.engine.score
            onFinished?(score)
            return .confirmed(score)
        case .tetris:
            reportedFinish = true
            lastTick = nil
            lastKeepAliveAt = nil
            roundLimitSeconds = nil
            roundDeadline = nil
            resetGesture()
            tetris.interrupt()
            tetris.releaseAllKeys()
            let score = tetris.score
            onFinished?(score)
            return .confirmed(score)
        case .crossy:
            reportedFinish = true
            lastTick = nil
            lastKeepAliveAt = nil
            roundLimitSeconds = nil
            roundDeadline = nil
            resetGesture()
            crossy.interrupt()
            let score = crossy.score
            onFinished?(score)
            return .confirmed(score)
        case .hill:
            // 언덕은 테트리스 · 길건너 줄이다(설계서 §2.8 — 그때까지 간 거리로 확정). `interrupt()` 가 끝 연출 없이 결과로 넘기며
            // 페달 둘을 놓는다. 그 뒤엔 tick 이 안 오므로(결과 = 판 없음) 여기서 직접 알린다.
            reportedFinish = true
            lastTick = nil
            lastKeepAliveAt = nil
            roundLimitSeconds = nil
            roundDeadline = nil
            resetGesture()
            hill.interrupt()
            let score = hill.score
            onFinished?(score)
            return .confirmed(score)
        }
    }

    // MARK: 일시정지

    /// 허브가 정한 상태를 판에 옮긴다. 얼리는 순간 눌린 키와 끌기를 놓는다 — 안 놓으면 "← 를 누른 채 정지 → 손을 뗌 → 재개"에서
    /// 엔진이 아직 ← 를 눌린 것으로 알고 판이 왼쪽으로 붙는다(맥 `applyPause` 의 출구 ⑦과 같다).
    package func setPauseState(_ next: MiniGamePauseState) {
        guard next != pauseState else { return }
        pauseState = next
        lastTick = nil
        guard next.isFrozen else { return }
        resetGesture()
        tetris.releaseAllKeys()
        // 언덕 페달도 같다(설계서 §2.8 "모든 출구에서 가속 · 브레이크를 놓는다"). 페달 뷰의 `onEnded` 는 정지 · 전화 수신에서 안 올 수
        // 있다 — 여기서 놓지 않으면 "가속을 밟은 채 정지 → 손을 뗌 → 재개"에서 손 뗀 차가 혼자 달린다.
        releaseHillPedals()
        // 탱크: 정지 순간 이동 · 겨눔을 놓는다(설계서 §7.2 — 손가락이 화면에서 떨어진 걸 못 들어도 굳지 않게).
        tank.releaseAll()
    }

    // MARK: 아잉 탱크 조작 띠(폰 — 설계서 §7.2 · 화면 없이 구동된다)

    /// 이동 막대 → 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른, 0 = 멈춤). 도는 판이고 얼지 않았을 때만 판에 닿는다.
    package func tankMove(bits: Int) {
        guard kind == .tank else { return }
        _ = tank.keys(moveBits: isFrozen ? 0 : bits, mineDelta: 0, checkpoint: 1, frozen: isFrozen, seed: 0, best: 0, blocked: true)
    }

    /// 겨눔 막대가 든 방향(nil = 가운데 25% 안 — 포탑은 그대로).
    package func tankAim(_ index: Int?) {
        guard kind == .tank, !isFrozen else { return }
        tank.aimStick(index, frozen: isFrozen)
    }

    /// 겨눔 막대 뗌 · 톡 = 발사 한 번(가벼운 햅틱).
    package func tankFire() {
        guard kind == .tank, !isFrozen, tank.isRunning else { return }
        tank.fireStick(frozen: false)
        tapSerial &+= 1
    }

    /// 지뢰 단추(누르는 순간). **판을 켜지 않는다** — 판을 켜는 길은 `tap()` 하나다(토큰 뒷정리 불변식).
    package func tankMine() {
        guard kind == .tank, !isFrozen, tank.isRunning else { return }
        _ = tank.keys(moveBits: tank.game.moveBits, mineDelta: 1, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: true)
    }

    /// 탱크 사건 → 햅틱(기존 네 채널 재사용 — 적 맞힘 = 중간 · 판 깸 = 줄소거 채널 · 내가 맞음/끝 = 게임오버 채널).
    private func noteTankHaptics(_ events: TankEvents) {
        if events.contains(.enemyDown) || events.contains(.bossHit) { enemyHitSerial &+= 1 }
        if events.contains(.stageClear) { lineClearSerial &+= 1 }
        if events.contains(.meHit) || events.contains(.gameOver) || events.contains(.timeUp) { gameOverSerial &+= 1 }
    }

    #if DEBUG
    /// 테스트·데모 전용: 임의 상태에서 시작한다.
    package func replaceForTesting(timing: TimingBarGame? = nil, flappy: FlappyGame? = nil, tetris: TetrisGame? = nil,
                                   crossy: CrossyGame? = nil, hill: HillGame? = nil, tank: TankScreen? = nil) {
        if let timing { self.timing = timing }
        if let flappy { self.flappy = flappy }
        if let tetris { self.tetris = tetris }
        if let crossy { self.crossy = crossy }
        if let hill {
            self.hill = hill
            hillEventSeq = hill.eventCount
        }
        if let tank { self.tank = tank }
        lastTick = nil
        reportedFinish = !isPlaying
    }
    #endif
}
