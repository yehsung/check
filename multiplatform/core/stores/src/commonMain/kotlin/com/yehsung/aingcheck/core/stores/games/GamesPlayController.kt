// 원본: Sources/CheckMobileKit/Games/GamesPlayController.swift @ 1b8260d
// 원본: Sources/CheckMobileKit/Games/GamesPlayController.swift:51·130·362-366·518-526 @ de5c153b (일시정지 — pauseState · 얼어 있으면 입력·프레임이 판에 안 닿는다)
package com.yehsung.aingcheck.core.stores.games

import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.minigame.FlappyGame
import com.yehsung.aingcheck.core.rules.minigame.FlappyPace
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.MiniGamePoint
import com.yehsung.aingcheck.core.rules.minigame.MiniGameSize
import com.yehsung.aingcheck.core.rules.minigame.TimingBarGame
import com.yehsung.aingcheck.core.rules.minigame.crossy.CrossyGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCourse
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntText
import com.yehsung.aingcheck.core.rules.tetris.TetrisGame
import com.yehsung.aingcheck.core.rules.tetris.TetrisLayout
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.math.roundToLong

/**
 * 미니게임 한 판을 **돌리는** 것(엔진 구동). 규칙은 코어 `TimingBarGame`·`FlappyGame`·`TetrisGame`(W1-a)이고, 이 타입은 맥 게임 잎 뷰가
 * 하던 일 — 탭 → 전이, 프레임 시각 → `step(dt)`, 시작·끝 알림 — 을 화면 밖으로 꺼냈다. 그래서 JVM 시험이 "탭 입력 → 상태 전이"를
 * 화면 없이 구동한다.
 *
 * 지키는 것(맥과 같다)
 * - **물리는 논리 좌표·시간 기준이다.** 화면 크기·주사율은 이 타입에 들어오지 않는다(dt 는 실제 경과).
 *   dt 는 엔진의 `maxStep` 으로 잘린다 — 앱이 멈췄다 돌아온 첫 프레임이 몇 초를 한꺼번에 흘리지 않는다.
 *   INV-GamesPlayController-ea27c41e 이식: 그 상한은 **게임마다 다르다**: 타이밍 바·플래피는 1/30초, 테트리스는 **1/20초**다
 *   (엔진 상수 `TetrisGame.maxStep` — 이 구동기는 dt 를 깎지 않고 엔진에 그대로 넘긴다. 24Hz·30Hz 화면이 판을 느리게 돌리지 않게).
 * - 시작 뒤 첫 프레임은 기준만 잡는다(정지해 있던 시간을 물려받지 않는다).
 * - 끝난 판은 **한 번만** 알린다([onFinished]). 타이밍 바는 10라운드 완주, 플래피는 결과 확정(게임오버 유예 뒤),
 *   테트리스는 `Result` 전이(탑아웃 유예 뒤 · `interrupt()` 포함).
 * - 폰 전용 출구가 **둘**이다. 뜻이 다르므로 함수도 둘이다:
 *   · [abandon] — 판을 **기록 없이 버린다**(로그아웃 · 화면 경합 정리). 알리지 않으므로 제출도 없다.
 *   · [endRound] — 판을 **끝낸다**([그만두기] · 뒤로가기 · 5분 상한). 타이밍 바·플래피는 버리는 것과 같고,
 *     **테트리스·길건너는 그 자리에서 점수를 확정해 알린다.**
 * - 안드로이드 폰에서 앱이 내려가는 것은 출구가 아니다 — 판을 **얼린다**([pauseState] · 허브 `phonePauseRules`). 얼어 있는 동안 입력과 프레임이 전부 먼저 막힌다.
 *   Windows 창은 정지를 자기 화면 상태로 들고 있어 [pauseState] 가 늘 None 이다(이 가드들이 할 일이 없다).
 *
 * 폰 테트리스·길건너 입력(끌기·탭)의 **판정도 여기 있다**([canvasDragChanged]·[canvasDragEnded]) — JVM 시험이 손가락 좌표부터 조각 위치까지
 * 화면 없이 구동한다.
 *
 * 길건너 아잉이(v0.3.67): 규칙은 코어 `CrossyGame` 하나이고 이 구동기는 맥 `CrossyGameView`(MiniGameCrossy.swift:43-110)와
 * iOS `GamesPlayController` 의 길건너 갈래를 옮겼다 — 탭·스페이스 = `action()`(앞으로 한 칸 · 시작/다시), 쓸기 = 트래커가 낸 방향 한 칸,
 * 데스크톱 방향키 = [hop](`input(direction)` — 결과 화면의 방향은 엔진이 버린다), 틱 = `step(dt)`, `Result` 전이 = 확정 한 번.
 * 출구([endRound])는 테트리스와 같은 **확정**이다(iOS 1.0.15 D4 — 차·기차가 움직이는 게임이라 background 를 무한 일시정지로 두면 마음대로 멈출 수 있다).
 *
 * 아잉 언덕 드라이브(2026-12-06): 규칙은 코어 `HillGame` 하나다. 폰 조작은 **누르고 있는 페달 둘**([setHillPedals] — 가속 · 브레이크)이고
 * 캔버스 탭은 시작 카드 · [다시](`action()`)다. 틱 = 프레임 시각 차를 1/120,000초 정수 단위로 바꿔 `advance(units)`(1/60 상수 없음),
 * `Result` 전이 = 확정 한 번, 출구([endRound])는 그때까지 간 거리로 **확정**이다(설계서 §2.8). 누르고 있던 페달은 **모든 출구에서 놓는다** —
 * 손 뗌 · 취소(화면 쪽) · 정지([applyPauseState]) · 그만두기 · 버림 · 결과(엔진이 Over/Result 에서 누름을 버린다). 안 놓으면 다음 판이 혼자 달린다.
 * 오늘의 코스(서울 날짜 씨앗)는 **출발하는 순간** [hillCourseSeed] 로 다시 묻는다(허브가 주입 시계로 건넨다 — 이 타입은 시계를 읽지 않는다).
 */
class GamesPlayController(val kind: MiniGameKind, seed: ULong) {
    /** [endRound] 가 무엇을 했는가. 허브가 이 값으로 안내 문구를 고른다. */
    sealed interface EndOutcome {
        /** 끝낼 판이 없었다(진행 중이 아니다 — 결과 카드는 그대로 둔다). */
        data object None : EndOutcome

        /** 기록 없이 끝냈다(타이밍 바·플래피). 알리지 않았으므로 제출도 없다. */
        data object Abandoned : EndOutcome

        /** 그 점수로 **확정**했다(테트리스 · 길건너). [onFinished] 는 이 함수 안에서 이미 불렸다. */
        data class Confirmed(val score: Int) : EndOutcome
    }

    var timing: TimingBarGame by mutableStateOf(TimingBarGame(seed))
        private set
    var flappy: FlappyGame by mutableStateOf(FlappyGame(seed))
        private set
    private var flappyPace: FlappyPace by mutableStateOf(FlappyPace())

    /** 캔버스가 그릴 플래피 — 빠른 화면에서는 엔진의 걸음 사이를 채운 그림이다(판정 · 점수는 [flappy]). */
    val flappyShown: FlappyGame get() = flappyPace.shown(flappy)
    var tetris: TetrisGame by mutableStateOf(TetrisGame(seed))
        private set
    var crossy: CrossyGame by mutableStateOf(CrossyGame(seed))
        private set
    var hill: HillGame by mutableStateOf(HillGame(seed, course = HillCourse.current))
        private set

    /**
     * 언덕 드라이브 오늘의 코스 씨앗(서울 날짜 yyyymmdd — `HillCourse.seedForEpochSeconds`). 허브가 주입 시계로 건넨다. 시작 전 화면을 열 때와
     * **출발하는 순간** 다시 묻는다(시작 카드를 띄워 둔 채 자정을 넘겨도 출발한 날의 코스다 — 판 중에는 엔진이 바꾸지 않는다). null 이면 처음 씨앗 그대로.
     */
    var hillCourseSeed: (() -> ULong)? = null
        set(value) {
            field = value
            refreshHillCourse()
        }

    /** 판이 시작될 때마다 +1. 화면이 "이 판을 시작할 때의 최고"를 붙잡는 열쇠다(결과 카드 "새 기록!" 판정 — 맥 `bestAtStart`). */
    var roundSerial: Int by mutableStateOf(0)
        private set

    /** 언덕: 커피를 주운 순간(사건 번호 · 그 걸음). 화면의 "커피 가득!" 팝과 가벼운 햅틱이 이 값을 본다. 새 판이면 비운다. */
    var hillCoffeePop: HillCoffeePop? by mutableStateOf(null)
        private set

    /** 언덕: 엔진 사건을 어디까지 읽었는가(사건 번호는 [다시]에도 이어 간다 — 엔진 eventCount). */
    private var hillEventsSeen: Int = 0

    /** 일시정지 상태(전이 규칙은 [MiniGamePauseState], 언제 바꾸는지는 허브). 얼어 있으면 입력도 프레임도 판에 닿지 않는다. */
    var pauseState: MiniGamePauseState by mutableStateOf(MiniGamePauseState.None)
        private set

    /** 탭이 판에 먹혔을 때마다 +1(가벼운 햅틱의 방아쇠). **판이 실제로 바뀌었을 때만** 올린다 — 소진된 홀드·못 도는 회전은 조용해야 한다. */
    var tapSerial: Int by mutableStateOf(0)
        private set

    /** 탭이 먹힌 **그 자리에서** 부른다(가벼운 햅틱). 값이 바뀐 것을 다음 장의 다시 조립에서 보고 울리면 손끝 느낌이 한 장 넘게 늦다. */
    var onTapLanded: (() -> Unit)? = null

    private fun noteTap() {
        tapSerial += 1
        onTapLanded?.invoke()
    }

    /** 게임오버·완주마다 +1(한 번짜리 햅틱의 방아쇠). */
    var gameOverSerial: Int by mutableStateOf(0)
        private set

    /** 하드드롭마다 +1(테트리스 — 단단한 햅틱). 이동·소프트드롭에는 **serial 이 없다**(초당 56~213회는 햅틱이 낼 수 있는 속도가 아니다). */
    var hardDropSerial: Int by mutableStateOf(0)
        private set

    /** 줄을 **실제로 지운** 배치마다 +1(테트리스 — 묵직한 햅틱). 소거 없는 배치는 올리지 않는다. */
    var lineClearSerial: Int by mutableStateOf(0)
        private set

    /** 판이 **시작됐다**(탭으로 ready/결과 → 진행). 허브가 라운드 토큰을 챙긴다. */
    var onStarted: (() -> Unit)? = null

    /** 유효하게 끝난 판의 점수. 판마다 한 번. */
    var onFinished: ((Int) -> Unit)? = null

    /**
     * 이 판의 **벽시계 상한**(초 · 폰 테트리스만 — 허브가 `beginRound` 에서 건넨다. 기존 두 게임은 null).
     * 상한을 지나면 [tick] 이 판을 끝낸다([endRound]). 사용자 스위치로 주지 않는다.
     *
     * INV-GamesPlayController-646dcd5c 이식: **절대 시각이 아니라 길이다.** 마감을 재는 [tick] 의 `now` 는 화면 프레임 시계가 주는
     * **실제 벽시계**다. 허브가 주입 시계로 찍은 절대 시각을 건네면 축이 둘로 섞여 시계를 주입한 빌드(데모·시험)에서 판이 첫 프레임에
     * 죽는다. 길이로 받으면 기준점을 [tick] 이 자기 축에서 잡으므로 축이 하나뿐이다.
     */
    var roundLimitSeconds: Double? = null

    /** 위 길이를 **tick 축**에서 절대 시각으로 굳힌 값. 판마다 첫 틱이 잡고, 새 판·출구가 비운다. */
    private var roundDeadline: SwiftDate? = null
    private var lastTick: SwiftDate? = null
    private var reportedFinish = false
    private var seedSource: ULong = seed

    // MARK: 끌기 제스처(폰 전용 · 화면 없이 구동된다)

    private val gesture = TetrisGestureTracker(TetrisGestureThresholds(cellWidth = TetrisLayout.cell))

    /** 길건너 쓸기 트래커. 테트리스 트래커(누적 소비량)를 못 쓰는 까닭은 [CrossyGestureTracker] 머리 주석 — 한 접촉 = 한 칸이고 떼기를 기다리지 않는다. */
    private val crossyGesture = CrossyGestureTracker()

    /** 지금 따라가는 접촉의 시작점·첫 프레임 시각. 시작점이 바뀌면 새 접촉이다(끌기 끝은 늘 오지 않는다). */
    private var gestureStartLocation: MiniGamePoint? = null
    private var gestureStartedAt: SwiftDate? = null

    // MARK: 읽기

    /**
     * 프레임 루프가 돌아야 하는가. **값이 바뀔 때만 알린다**(판 23 · 버벅임): 엔진 값을 그대로 읽게 두면 이 한 줄을 본 화면이 매 장 통째로
     * (머리 줄 · 정지 단추까지) 다시 조립된다. 판이 바뀐 바로 뒤에 읽어도 늘 지금 값이다.
     */
    val isPlaying: Boolean by derivedStateOf {
        when (kind) {
            MiniGameKind.timingBar -> timing.isPlaying
            MiniGameKind.flappy -> flappy.isPlaying
            MiniGameKind.tetris -> tetris.isPlaying
            MiniGameKind.crossy -> crossy.isPlaying
            MiniGameKind.hill -> hill.isPlaying
        }
    }

    /** 판이 얼어 있는가(정지 카드 · 3-2-1 둘 다 참이다). */
    val isFrozen: Boolean get() = pauseState.isFrozen

    /** 지금(또는 마지막) 판의 점수. */
    val score: Int
        get() = when (kind) {
            MiniGameKind.timingBar -> timing.total
            MiniGameKind.flappy -> flappy.score
            MiniGameKind.tetris -> tetris.score
            MiniGameKind.crossy -> crossy.score
            MiniGameKind.hill -> hill.score
        }

    // MARK: 입력

    /**
     * 캔버스 탭(맥의 클릭·스페이스와 같은 한 번의 행동).
     *
     * INV-GamesPlayController-2a73ec7c 이식: 테트리스만 뜻이 갈린다: 진행 중이면 **시계 회전**이다(반시계는 버튼, 하드드롭도 버튼 — 설계 G).
     * 맥처럼 `game.action()` 을 그대로 부르면 판 위 탭 한 번이 **하드드롭**이 되어, 조각을 돌리려던 손가락이 판을 끝낸다.
     * 시작 전·결과 카드에서만 `action()`(= 새 판)이다.
     */
    /**
     * 〔판 15 · 게임 끄고 켜기〕 거짓이면 판 밖 입력(시작 · 결과 카드 탭 · 언덕 시작 페달 · 길건너 첫 뛰기)이 새 판을 켜지 않는다 — 돌던 판은 끝까지.
     * 화면이 그 게임의 스위치로 맞춘다(아이폰 구동기 `newRoundsAllowed` 와 같은 뜻).
     */
    var newRoundsAllowed: Boolean = true

    fun tap(touchedAt: SwiftDate? = null) {
        if (isFrozen) return
        if (!newRoundsAllowed && !isPlaying) return
        val wasPlaying = isPlaying
        when (kind) {
            MiniGameKind.timingBar -> {
                val next = timing.copy()
                // 판정은 처리한 때가 아니라 **손가락이 닿은 때**의 자리로. 반 장을 빼는 것은 평균 판정 자리를 예전과 같게 두려는 것이다
                // (예전에는 마지막 장의 자리라 누른 때보다 평균 반 장 앞이었다) — 흔들림만 없앤다.
                val last = lastTick
                next.tap(if (touchedAt != null && last != null) touchedAt.timeIntervalSince(last) - TIMING_JUDGE_LEAD else 0.0)
                if (next != timing) {
                    timing = next
                    noteTap()
                }
            }
            MiniGameKind.flappy -> {
                val next = flappy.copy()
                val before = next.flapCount
                val beforePhase = next.phase
                if (beforePhase != FlappyGame.Phase.Running) flappyPace = FlappyPace()
                next.flap()
                flappy = next
                if (next.flapCount != before || next.phase != beforePhase) noteTap()
            }
            MiniGameKind.tetris -> {
                if (tetris.isPlaying) {
                    rotate(clockwise = true)
                } else {
                    val next = tetris.copy()
                    next.action()
                    if (next != tetris) {
                        tetris = next
                        noteTap()
                    }
                }
            }
            // 길건너: 맥 `input.actionCount → action()` — 시작 전·결과면 새 판 + 앞으로 한 칸, 진행 중이면 앞으로 한 칸, 죽음 연출 중엔 무시.
            MiniGameKind.crossy -> {
                val next = crossy.copy()
                next.action()
                if (next != crossy) {
                    crossy = next
                    noteTap()
                }
            }
            // 언덕: 시작 카드 누름 = 출발, 결과 카드 누름 = 같은 코스로 시작 전(맥 [다시]). 달리는 중 캔버스 탭은 아무 일 없다 — 조작은 페달이다.
            MiniGameKind.hill -> {
                val next = hill.copy()
                if (next.phase == HillGame.Phase.Ready) hillCourseSeed?.let { next.setCourseSeed(it()) }
                val before = next.phase
                next.action()
                if (next.phase != before) {
                    hill = next
                    noteTap()
                }
            }
        }
        noteStarted(wasPlaying)
    }

    /**
     * 언덕 페달(폰 — 누르고 있는 동안 참). **누름은 얼어 있지 않을 때만**, 뗌은 언제나 받는다(멱등 — 눌린 채 남지 않게). 시작 전이면 어느 쪽이든
     * 누르는 순간 출발하고(오늘의 코스를 그 순간 다시 묻는다), 결과·끝 연출에선 엔진이 누름을 버린다. 언덕이 아니면 아무 일 없다.
     */
    fun setHillPedals(gas: Boolean, brake: Boolean) {
        if (kind != MiniGameKind.hill) return
        val g = gas && !isFrozen
        val b = brake && !isFrozen
        if (g == hill.gasHeld && b == hill.brakeHeld) return
        // 〔판 15 · 게임 스위치〕 쉬는 중이면 시작 전 페달이 새 판을 켜지 않는다(놓기는 받는다).
        if (!newRoundsAllowed && !isPlaying && (g || b)) return
        val wasPlaying = isPlaying
        val next = hill.copy()
        if (next.phase == HillGame.Phase.Ready && (g || b)) hillCourseSeed?.let { next.setCourseSeed(it()) }
        next.setControls(g, b)
        hill = next
        noteStarted(wasPlaying)
    }

    /** 언덕 페달 둘을 놓는다(멱등). 판 상태와 상관없이 받는다. */
    fun releaseHillPedals() {
        if (kind != MiniGameKind.hill || (!hill.gasHeld && !hill.brakeHeld)) return
        val next = hill.copy()
        next.releaseControls()
        hill = next
    }

    /** 시작 전이면 오늘의 코스로 맞춘다(판 중 · 결과에선 엔진이 무시한다). */
    fun refreshHillCourse() {
        if (kind != MiniGameKind.hill) return
        val seed = hillCourseSeed?.invoke() ?: return
        if (hill.phase != HillGame.Phase.Ready || hill.seed == seed) return
        val next = hill.copy()
        next.setCourseSeed(seed)
        hill = next
    }

    /**
     * 길건너 뛰기 한 번(데스크톱 방향키 ↑↓←→·WASD — 맥 `input.hops(since:)` → `input(direction)`, MiniGameCrossy.swift:59-61). 폰 쓸기는 이 문이 아니다([hopWhilePlaying]).
     * 누른 순서 그대로 엔진에 넣는다 — 뛰는 중 둘째는 엔진이 한 칸 줄 세우고 셋째부터 버린다(그것은 규칙이다 — 여기서 미리 거르지 않는다).
     * 시작 전이면 판을 열고 그 방향으로 뛴다. 결과 화면·죽음 연출의 방향은 엔진이 버린다. 길건너가 아니면 아무 일 없다.
     */
    fun hop(direction: CrossyGame.Direction) {
        if (kind != MiniGameKind.crossy || isFrozen) return
        if (!newRoundsAllowed && !isPlaying) return
        val wasPlaying = isPlaying
        val next = crossy.copy()
        next.input(direction)
        if (next != crossy) {
            crossy = next
            noteTap()
        }
        noteStarted(wasPlaying)
    }

    /**
     * 폰 쓸기 한 칸(Swift `hopCrossy`). **진행 중일 때만** — 판을 켜는 것은 화면의 시작 래치(`tap()`)뿐이다. 쓸기가 판을 켜면 라운드 토큰 뒷정리를 못 지나
     * 점수가 조용히 사라진다. 뛰는 중 입력은 엔진이 한 칸 줄 세우고 그 뒤는 버린다(그건 규칙이다 — 여기서 미리 거르지 않는다).
     */
    private fun hopWhilePlaying(direction: CrossyGame.Direction) {
        if (kind != MiniGameKind.crossy || !crossy.isPlaying || isFrozen) return
        val next = crossy.copy()
        next.input(direction)
        if (next != crossy) {
            crossy = next
            noteTap()
        }
    }

    /** 판이 방금 켜졌으면(진행 아님 → 진행) 새 판 준비를 하고 [onStarted] 를 한 번 부른다. 탭·뛰기가 같은 한 벌을 쓴다. */
    private fun noteStarted(wasPlaying: Boolean) {
        if (isPlaying && !wasPlaying) {
            reportedFinish = false
            lastTick = null
            // 새 판의 상한 기준점은 **이 판의 첫 틱**이 다시 잡는다 — 앞 판의 기준점을 물려받으면 즉사한다.
            roundDeadline = null
            roundSerial += 1
            hillCoffeePop = null
            // INV-GamesPlayController-8b96b90c 이식: **이 줄을 지우지 마라.** 앞 끌기의 축 잠금·소비량이 남은 채 새 판이 켜지면 손도 안 댄 첫 조각이 곧장 옆으로 가거나
            //    바닥까지 소프트드롭된다. 화면 쪽 방어(접촉 소진 표시)와 **짝**이다.
            resetGesture()
            onStarted?.invoke()
        }
    }

    /** 회전. 캔버스 탭이 시계, 버튼이 반시계다(설계 G — 버튼도 시계면 자리 하나를 버리고 반시계가 폰에서 사라진다). */
    fun rotate(clockwise: Boolean) {
        if (kind != MiniGameKind.tetris || isFrozen) return
        val next = tetris.copy()
        val before = next.active
        next.rotate(clockwise)
        tetris = next
        if (next.active != before) noteTap()
    }

    /**
     * 홀드(조각당 1회). 소진됐으면 엔진이 no-op 이고 **serial 도 안 올린다** — 눌러도 조용하다.
     * 갈아탄 조각이 스폰 자리에서 막히면 **그 자리에서 판이 끝난다** — 그 전이는 프레임 루프 **밖**이라 여기서 직접 센다.
     */
    fun hold() {
        if (kind != MiniGameKind.tetris || isFrozen) return
        val next = tetris.copy()
        val before = next.holdUsed
        val beforePiece = next.active
        val mark = tetrisHapticMark(next)
        next.holdCurrentPiece()
        tetris = next
        if (next.holdUsed != before || next.active != beforePiece) noteTap()
        noteTetrisHaptics(next, mark)
    }

    /**
     * [즉시 내리기] 버튼. **진행 중일 때만** — 시작·다시는 캔버스가 한다(버튼이 판을 켜면 켜자마자 한 조각이 떨어진다).
     * 하드드롭은 락딜레이를 안 기다리고 **그 자리에서** 굳혀 줄을 지운다 — 프레임 루프 밖이라 여기서 소거 햅틱을 센다.
     */
    fun hardDrop() {
        if (kind != MiniGameKind.tetris || tetris.phase != TetrisGame.Phase.Running || isFrozen) return
        val next = tetris.copy()
        val mark = tetrisHapticMark(next)
        next.action()
        tetris = next
        hardDropSerial += 1
        noteTetrisHaptics(next, mark)
    }

    /** 엔진을 **프레임 루프 밖에서** 건드리기 직전의 햅틱 기준점(마지막 소거 시각 · 이미 끝난 판인가). */
    private fun tetrisHapticMark(game: TetrisGame): Pair<Double?, Boolean> = game.lastClear?.at to (game.phase is TetrisGame.Phase.Over)

    /**
     * 기준점 뒤에 **새로 생긴** 소거·게임오버를 센다. [tick] 의 테트리스 갈래와 **같은 판정 한 벌**이다.
     * (`lastClear` 는 소거가 0줄인 배치에도 적힌다 — 그래서 `lines > 0` 이 있어야 한다.)
     */
    private fun noteTetrisHaptics(game: TetrisGame, mark: Pair<Double?, Boolean>) {
        val clear = game.lastClear
        if (clear != null && clear.lines > 0 && clear.at != mark.first) lineClearSerial += 1
        if (!mark.second && game.phase is TetrisGame.Phase.Over) gameOverSerial += 1
    }

    /**
     * 가로 한 칸 — **엔진 무수정**이다. 누름과 뗌을 **같은 호출 안에서 연달아** 준다: 누름이 이동을 즉시 하고 뗌은 이동을 안 주므로,
     * 쌍 사이에 시간이 안 흘러 DAS(0.167초)가 만기될 수 없고 쌍이 끝나면 반복 상태가 완전히 원상복구된다.
     * INV-GamesPlayController-c440648d 이식: **쌍 사이에 `step(dt)` 을 끼우지 마라** — 그 순간 자동 반복이 살아나 한 번의 걸음이 여러 칸이 된다.
     * INV-GamesPlayController-65adb64e 이식: 엔진을 직접 부르는 시험(W1-a 엔진 계약)은 이 [feed] 를 한 번도 안 지난다 — 뗌을 지워도 초록이었다.
     *   그래서 이 배선은 **이 함수를 실제로 지나는** 시험(`GamesPlayControllerTest.oneCellStepsAreSymmetricAndLeaveNoRepeat`)이 못 박는다.
     *   엔진 계약과 이 배선은 서로를 대신하지 못한다 — 둘 다 있어야 한다.
     */
    fun moveLeftOneCell() = feed(TetrisGestureStep.moveLeft)
    fun moveRightOneCell() = feed(TetrisGestureStep.moveRight)

    /**
     * 키보드 누름/뗌(데스크톱 — 맥 `MiniGameTetris.syncHeldKeys` 와 같은 엔진 문). 테트리스일 때 엔진의 같은 이름에 넘기고, 다른 게임은 아무 일 없다.
     * 대결 쪽(`TetrisDuelSession.setLeftHeld` — 스토어 `TetrisDuelStore.setLeftHeld` 가 감싼다)과 같은 규칙이다:
     * **누름은 판이 살아 있을 때만**(진행 중이고 게임오버 전 — 시작 전·게임오버·결과 카드에서는 버린다), **뗌은 언제나** 받는다(멱등 — 눌린 채 남지 않게).
     * 판을 켜는 것은 여전히 [tap] 이다(누름이 판을 켜지 않는다). DAS·ARR 자동 반복은 엔진이 [tick] 안에서 돈다 —
     * 그래서 멈춤(틱 없음) 동안은 움직이지 않고, 멈춤·창 숨김·포커스 상실 때는 화면 쪽이 [releaseAllKeys] 를 부른다.
     */
    fun setLeftHeld(held: Boolean) = feedHeld(held) { it.setLeftHeld(held) }
    fun setRightHeld(held: Boolean) = feedHeld(held) { it.setRightHeld(held) }
    fun setSoftDropHeld(held: Boolean) = feedHeld(held) { it.setSoftDropHeld(held) }

    /** 눌린 키를 모두 놓는다(멱등). 판 상태와 상관없이 받는다(뗌과 같다). 언덕은 페달 둘을 놓는다. 그 밖의 게임은 아무 일 없다. */
    fun releaseAllKeys() {
        if (kind == MiniGameKind.hill) {
            releaseHillPedals()
            return
        }
        if (kind != MiniGameKind.tetris) return
        val next = tetris.copy()
        next.releaseAllKeys()
        tetris = next
    }

    private inline fun feedHeld(held: Boolean, apply: (TetrisGame) -> Unit) {
        if (kind != MiniGameKind.tetris) return
        if (held && (isFrozen || !(tetris.isPlaying && !tetris.isGameOver))) return
        val next = tetris.copy()
        apply(next)
        tetris = next
    }

    /** 세로 한 칸(엔진 `softDropOneCell` — 한 칸 · 1점 · 접지 리셋 예산 안 씀 · 중력 되감기). */
    fun softDropOneCell() = feed(TetrisGestureStep.softDrop)

    private fun feed(step: TetrisGestureStep) {
        if (kind != MiniGameKind.tetris || tetris.phase != TetrisGame.Phase.Running || isFrozen) return
        val next = tetris.copy()
        when (step) {
            TetrisGestureStep.moveLeft -> {
                next.setLeftHeld(true)
                next.setLeftHeld(false)
            }
            TetrisGestureStep.moveRight -> {
                next.setRightHeld(true)
                next.setRightHeld(false)
            }
            TetrisGestureStep.softDrop -> next.softDropOneCell()
        }
        tetris = next
    }

    // MARK: 끌기 제스처

    /** 화면 배율이 정해졌다(또는 바뀌었다) — 한 칸 문턱은 **화면 셀 폭**이다(논리 13 × 배율). */
    fun updateCellWidth(width: Double) {
        gesture.updateCellWidth(width)
    }

    /**
     * 끌기 변화 — 시작점부터의 누적 이동을 그대로 넘기면 새로 생긴 걸음이 엔진에 먹는다. 시각은 **탭 판정용**이다.
     * 길건너 쓸기는 **떼기를 기다리지 않는다** — 문턱을 넘는 그 순간 방향 하나가 엔진에 들어간다.
     */
    fun canvasDragChanged(startLocation: MiniGamePoint, translation: MiniGameSize, time: SwiftDate) {
        if (!kind.usesCanvasDragTracker || isFrozen) return
        if (gestureStartLocation != startLocation) {
            gestureStartLocation = startLocation
            gestureStartedAt = time
        }
        when (kind) {
            MiniGameKind.tetris -> for (step in gesture.drag(startLocation, translation)) feed(step)
            MiniGameKind.crossy -> crossyGesture.drag(startLocation, translation)?.let { hopWhilePlaying(it) }
            MiniGameKind.timingBar, MiniGameKind.flappy, MiniGameKind.hill -> Unit
        }
    }

    /**
     * 끌기 끝 — 탭(8pt 미만 · 0.25초 안)이면 **테트리스는 시계 회전, 길건너는 앞으로 한 칸**이다(길건너의 '시작 전·결과면 새 판'은 화면의 시작 래치가
     * `tap()` 으로 받는다 — 이 길은 진행 중에만 온다). @return 이 끌기가 탭이었는가(그 동작을 시도했는가).
     */
    fun canvasDragEnded(translation: MiniGameSize, time: SwiftDate): Boolean {
        if (!kind.usesCanvasDragTracker || isFrozen) return false
        val elapsed = gestureStartedAt?.let { maxOf(0.0, time.timeIntervalSince(it)) } ?: 0.0
        gestureStartLocation = null
        gestureStartedAt = null
        return when (kind) {
            MiniGameKind.tetris -> gesture.end(translation, elapsed).also { if (it) rotate(clockwise = true) }
            MiniGameKind.crossy -> crossyGesture.end(translation, elapsed).also { if (it) tap() }
            MiniGameKind.timingBar, MiniGameKind.flappy, MiniGameKind.hill -> false
        }
    }

    /** 새 판·출구에서 트래커를 비운다. 안 비우면 앞 끌기의 축 잠금·소비량이 다음 판으로 샌다. */
    private fun resetGesture() {
        gesture.end(MiniGameSize(0.0, 0.0), 0.0)
        crossyGesture.end(MiniGameSize(0.0, 0.0), 0.0)
        gestureStartLocation = null
        gestureStartedAt = null
    }

    // MARK: 프레임

    /** 프레임 시각 한 번(화면의 프레임 시계가 날짜가 바뀔 때 부른다). */
    fun tick(now: SwiftDate) {
        if (!isPlaying) {
            lastTick = null
            return
        }
        // 얼어 있으면 판에 시간이 안 흐른다. 기준점을 비워 **풀린 뒤 첫 프레임은 기준만 잡는다** — 멈춘 시간을 dt 로 물려받지 않는다.
        if (isFrozen) {
            lastTick = null
            return
        }
        // 판 상한은 **가드 뒤 · dt 계산 앞**이다: 첫 프레임(기준만 잡는 프레임)에서도 걸려야 앱이 오래 멈춰 있다 돌아온 그 순간에 판이 끝난다.
        // 기준점도 **여기서** 잡는다 — 그래야 마감과 그걸 재는 `now` 가 같은 축에 있다([roundLimitSeconds] 주석).
        // ⚠️ **정지 시간을 빼지 않는다.** 이 상한은 게임 시간이 아니라 토큰 예산이고(12 + 15 + 1 = 28 < 서버 TTL 30분), 서버는 정지를 모른다.
        //    빼 주면 고의로 늘인 판 + 정지 5분이 33분이 되어 판이 통째로 거절된다. 정직한 판은 최장 8.7분 + 정지 5분 = 13.7분이라 안 걸린다.
        val limit = roundLimitSeconds
        if (kind == MiniGameKind.tetris && limit != null) {
            val deadline = roundDeadline ?: now.addingTimeInterval(limit)
            roundDeadline = deadline
            if (now >= deadline) {
                endRound()
                return
            }
        }
        val last = lastTick
        lastTick = now
        if (last == null) return
        val dt = now.timeIntervalSince(last)
        when (kind) {
            MiniGameKind.timingBar -> {
                val next = timing.copy()
                next.step(dt)
                timing = next
                val phase = next.phase
                if (phase is TimingBarGame.Phase.Finished && !reportedFinish) {
                    reportedFinish = true
                    gameOverSerial += 1
                    onFinished?.invoke(phase.total)
                }
            }
            MiniGameKind.flappy -> {
                val next = flappy.copy()
                val wasRunning = next.phase == FlappyGame.Phase.Running
                flappyPace = flappyPace.step(next, dt)
                flappy = next
                if (wasRunning && next.phase is FlappyGame.Phase.Over) gameOverSerial += 1
                if (next.phase == FlappyGame.Phase.Result && !reportedFinish) {
                    reportedFinish = true
                    onFinished?.invoke(next.score)
                }
            }
            MiniGameKind.tetris -> {
                // 소거·게임오버 햅틱 판정은 버튼 경로(`hardDrop()`·`hold()`)와 **한 벌**이다.
                val next = tetris.copy()
                val mark = tetrisHapticMark(next)
                next.step(dt)
                tetris = next
                noteTetrisHaptics(next, mark)
                // 맥 잎 뷰의 `onChange(of: game.phase)` 와 같은 자리 — `Result` 로 들어간 순간이 확정이다.
                if (next.phase == TetrisGame.Phase.Result && !reportedFinish) {
                    reportedFinish = true
                    onFinished?.invoke(next.score)
                }
            }
            MiniGameKind.crossy -> {
                // 맥 `onChange(of: game.phase)` — running/over → result 전이가 확정이다(완주 상한 maxScore 는 Over 없이 바로 Result).
                val next = crossy.copy()
                val wasRunning = next.phase == CrossyGame.Phase.Running
                next.step(dt)
                crossy = next
                if (wasRunning && next.phase != CrossyGame.Phase.Running) gameOverSerial += 1
                if (next.phase == CrossyGame.Phase.Result && !reportedFinish) {
                    reportedFinish = true
                    onFinished?.invoke(next.score)
                }
            }
            MiniGameKind.hill -> {
                // 프레임 시각 차 → 1/120,000초 정수 단위(엔진이 한 프레임 4,000 단위로 자른다 — 앱이 멈췄다 돌아온 첫 프레임이 몇 초를 흘리지 않는다).
                val next = hill.copy()
                val wasRunning = next.phase == HillGame.Phase.Running
                next.advance(HillGame.units((maxOf(0.0, dt) * 1_000_000_000.0).roundToLong()))
                hill = next
                noteHillEvents(next)
                if (wasRunning && next.phase != HillGame.Phase.Running) gameOverSerial += 1
                // 맥 `onChange(of: game.phase)` — over → result 전이가 확정이다(점수는 over 에 들어갈 때 이미 굳었다).
                if (next.phase == HillGame.Phase.Result && !reportedFinish) {
                    reportedFinish = true
                    onFinished?.invoke(next.score)
                }
            }
        }
    }

    /** 새 사건 중 커피 줍기를 팝으로 옮긴다(가벼운 햅틱 한 번 — [tapSerial]). 사건 번호는 엔진이 [다시]에도 이어 가므로 되감기지 않는다. */
    private fun noteHillEvents(game: HillGame) {
        for (event in game.events(after = hillEventsSeen)) {
            if (event.kind is HillGame.Event.Kind.Coffee) {
                hillCoffeePop = HillCoffeePop(event.seq, event.tick)
                noteTap()
            } else {
                // 묘기 코스: "한 바퀴! 커피 +20%"(초록) · "더 빨리!"(흰색) — 같은 팝 자리.
                val line = HillStuntText.pop(event.kind)
                if (line != null) {
                    val tint = if (event.kind is HillGame.Event.Kind.Flip) HillCoffeePop.Tint.fuel else HillCoffeePop.Tint.white
                    hillCoffeePop = HillCoffeePop(event.seq, event.tick, line, tint)
                }
            }
        }
        hillEventsSeen = maxOf(hillEventsSeen, game.eventCount)
    }

    // MARK: 출구

    /**
     * 판을 **기록 없이** 버린다(로그아웃 · 화면 경합 정리). 시작 전 화면으로 돌아간다.
     * 진행 중이 아니면 아무것도 하지 않는다(결과 카드는 그대로 둔다). 끝났다고 알리지 않는다 — 그래서 제출도 없다.
     *
     * INV-GamesPlayController-15344b76 이식: **뒤로가기·background 는 여기가 아니라 [endRound] 다.** 로그아웃은 남의 계정에 점수를 올리면 안 되고, 화면 경합 정리는
     * 아직 시작도 안 한 판을 치우는 것이고, 뒤로가기·background 는 사람이 **실제로 쌓아 올린 판**이다.
     * @return 진행 중인 판을 실제로 끝냈는가.
     */
    fun abandon(): Boolean {
        if (!isPlaying) return false
        pauseState = MiniGamePauseState.None
        reportedFinish = true
        lastTick = null
        // 상한은 **길이와 기준점 둘 다** 비운다 — 다음 판의 길이는 허브가 `beginRound` 에서 다시 건네고, 기준점은 그 판의 첫 틱이 잡는다.
        roundLimitSeconds = null
        roundDeadline = null
        resetGesture()
        when (kind) {
            MiniGameKind.timingBar -> {
                val next = timing.copy()
                next.invalidate()
                timing = next
            }
            MiniGameKind.flappy -> {
                // 플래피 규칙에는 '무효'가 없다(interrupt 는 그 점수로 결과를 확정한다) — 새 판(시작 전)으로 갈아 끼운다.
                seedSource += 0x9E37_79B9u
                flappy = FlappyGame(seedSource)
            }
            MiniGameKind.tetris -> {
                // 테트리스도 같다(`interrupt()` 는 확정이다) — 버리려면 새 판으로 갈아 끼워야 한다.
                seedSource += 0x9E37_79B9u
                tetris = TetrisGame(seedSource)
            }
            MiniGameKind.crossy -> {
                // 길건너도 같다(`interrupt()` 는 그 점수로 확정이다) — 버리려면 새 판으로 갈아 끼운다.
                seedSource += 0x9E37_79B9u
                crossy = CrossyGame(seedSource)
            }
            MiniGameKind.hill -> {
                // 언덕도 같다(`interrupt()` 는 그 거리로 확정이다) — 버리려면 같은 코스의 시작 전 새 판으로 갈아 끼운다(누름은 놓은 채).
                val fresh = HillGame(hillCourseSeed?.invoke() ?: hill.seed, course = HillCourse.current)
                hillEventsSeen = 0
                hillCoffeePop = null
                hill = fresh
            }
        }
        return true
    }

    /**
     * 판을 **끝낸다**([그만두기] · 화면을 떠남 · 5분 상한). 타이밍 바·플래피는 [abandon] 과 같고, **테트리스·길건너는 그 자리에서 점수를 확정해 알린다.**
     *
     * 플래피는 맥과 다르다: 맥은 접어도 그 점수가 남지만 폰은 **버린다**(2026-11-01 사용자 답 "지금처럼 버림").
     * **안드로이드 폰에서 앱이 내려가는 것은 여기로 오지 않는다** — 판을 얼리고 돌아와서 이어 한다(허브 `appDidEnterBackground`). Windows 창은 정지 상한이 여기로 온다.
     * INV-GamesPlayController-e5a30ec5 이식: `interrupt()` 뒤에는 **tick 이 다시 오지 않는다** — 여기서 직접 [onFinished] 를 부르지 않으면 **점수가 조용히 사라진다.**
     */
    fun endRound(): EndOutcome {
        if (!isPlaying) return EndOutcome.None
        pauseState = MiniGamePauseState.None
        return when (kind) {
            MiniGameKind.timingBar, MiniGameKind.flappy -> if (abandon()) EndOutcome.Abandoned else EndOutcome.None
            MiniGameKind.tetris -> {
                reportedFinish = true
                lastTick = null
                roundLimitSeconds = null
                roundDeadline = null
                resetGesture()
                val next = tetris.copy()
                next.interrupt()
                next.releaseAllKeys()
                tetris = next
                val score = next.score
                onFinished?.invoke(score)
                EndOutcome.Confirmed(score)
            }
            MiniGameKind.crossy -> {
                reportedFinish = true
                lastTick = null
                roundLimitSeconds = null
                roundDeadline = null
                resetGesture()
                val next = crossy.copy()
                next.interrupt()
                crossy = next
                val score = next.score
                onFinished?.invoke(score)
                EndOutcome.Confirmed(score)
            }
            // 언덕: 그때까지 간 거리로 확정(설계서 §2.8). `interrupt()` 가 끝 연출 없이 결과로 가고 페달 둘을 놓는다.
            MiniGameKind.hill -> {
                reportedFinish = true
                lastTick = null
                roundLimitSeconds = null
                roundDeadline = null
                val next = hill.copy()
                next.interrupt()
                next.releaseControls()
                hill = next
                val score = next.score
                onFinished?.invoke(score)
                EndOutcome.Confirmed(score)
            }
        }
    }

    // MARK: 일시정지

    /**
     * 허브가 정한 상태를 판에 옮긴다. 얼리는 순간 눌린 키와 끌기를 놓는다 — 안 놓으면 "← 를 누른 채 정지 → 손을 뗌 → 재개"에서
     * 엔진이 아직 ← 를 눌린 것으로 알고 판이 왼쪽으로 붙는다(맥 `applyPause` 의 출구 ⑦과 같다).
     */
    fun applyPauseState(next: MiniGamePauseState) {
        if (next == pauseState) return
        pauseState = next
        lastTick = null
        if (!next.isFrozen) return
        resetGesture()
        releaseAllKeys()
    }

    /** 시험·데모 전용: 임의 상태에서 시작한다(Swift `#if DEBUG replaceForTesting`). */
    fun replaceForTesting(
        timing: TimingBarGame? = null,
        flappy: FlappyGame? = null,
        tetris: TetrisGame? = null,
        crossy: CrossyGame? = null,
        hill: HillGame? = null,
        hillPop: HillCoffeePop? = null,
    ) {
        if (timing != null) this.timing = timing
        if (flappy != null) {
            this.flappy = flappy
            flappyPace = FlappyPace()
        }
        if (tetris != null) this.tetris = tetris
        if (crossy != null) this.crossy = crossy
        if (hill != null) {
            this.hill = hill
            hillEventsSeen = hill.eventCount
        }
        if (hillPop != null) hillCoffeePop = hillPop
        lastTick = null
        reportedFinish = !isPlaying
    }
}

/** 타이밍 바 판정에서 빼는 반 장(60장 기준 · 초) — [GamesPlayController.tap]. */
private const val TIMING_JUDGE_LEAD: Double = 0.5 / 60.0

/** 언덕 드라이브 "커피 가득!" 팝 하나(엔진 사건 번호 · 주운 걸음). 화면은 그 걸음부터 [VISIBLE_TICKS] 동안 띄운다(설계서 §2.4 — 0.8초). */
data class HillCoffeePop(val serial: Int, val tick: Int, val text: String = TEXT, val tint: Tint = Tint.light) {
    /** 뜨는 색: 커피 줍기 노랑 · 묘기 코스 한 바퀴 초록 · "더 빨리!" 흰색. */
    enum class Tint { light, fuel, white }

    /** 달리는 동안만 — 끝나면 걸음이 멈춰 저절로 안 내려가고 같은 자리의 끝 글('머리가 닿았어요')을 덮는다. */
    fun isVisible(game: HillGame): Boolean = game.phase == HillGame.Phase.Running && game.tick >= tick && game.tick - tick < VISIBLE_TICKS

    companion object {
        /** 맥 `HillOverlay.coffeePopTicks`(96걸음 = 0.8초). */
        const val VISIBLE_TICKS: Int = 96
        const val TEXT: String = "커피 가득!"
    }
}
