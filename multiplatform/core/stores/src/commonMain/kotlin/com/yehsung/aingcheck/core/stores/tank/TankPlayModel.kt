// 원본: Sources/check/MiniGameTank.swift(TankGameView 의 입력 · 프레임 · 알림 나르기) · Sources/check/WorkTimerStoreTank.swift(이어하기 자리) @ feat/tank-1206 c486406c
//   · 설계서 tank/SPEC-v0.1.md §6 · §7.2~7.3 · §8.1~8.4 · v2/SPEC-v0.2-DELTA.md
//
// 아잉 탱크 폰(안드로이드) 혼자 판의 모델. 규칙은 전부 core/rules [TankScreen](화면 상태 기계)이 쥐고, 여기는 폰만 아는 것을 잇는다:
//   · 조작 띠(§7.2): 이동 막대(8방향 · 30% 안 멈춤) · 겨눔 막대(25% 밖이면 그 쪽 · 떼면 발사 · 톡 = 지금 포탑으로 발사 · 밖으로 끌었다 가운데로
//     돌아와 떼면 취소) · 지뢰 단추(누르는 순간). **판을 켜는 길은 판 톡 · 카드 단추뿐** — 막대 · 지뢰 단추로는 켜지 않는다.
//   · 정지(앱 내림 · 창 초점 잃음 · 머리 단추) — 누르고 있던 이동 · 겨눔을 놓는다. 이어하기는 3-2-1 뒤.
//   · 그만두기 · 뒤로 = 그때까지 깬 판으로 결과(quittingKeepsTheScore = true).
//   · 이어하기 자리(6 · 11 · 16) 저장 `aing.minigame.tank.checkpoint.<uid>` · 내 최고 `aing.minigame.tank.best.<uid>` — 로그아웃 때 지운다.
//   · 그룹 잠금(`tank`) — 조립이 [lockReason] 을 판 14 GameBlocks 의 `tank` 키에 잇는다(스위치 꺼짐이면 늘 열림). 도는 판은 끝까지([entryLock]).
package com.yehsung.aingcheck.core.stores.tank

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBoardGeometry
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEvents
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreen
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreenNote
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStages
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import kotlin.random.Random

/**
 * 폰 글. **글 · 배치 기준은 아이폰**(가지 ios-tank-1206 a81c8074 `GamesTankText` · `GamesMiniGameText` — v0.2 낱말 '판 · 포탄 · 지뢰').
 * 아이폰과 같은 화면을 그리는 공용 글(정지 카드 · 순위 · 최고 줄)은 [com.yehsung.aingcheck.core.stores.games.GamesMiniGameText] 를 그대로 쓴다.
 */
object TankPhoneText {
    const val title = "아잉 탱크"
    const val howToPlay = "벽에 튕기는 포탄으로 동료 탱크를 모두 맞혀 · 한 방이면 목숨 하나"
    const val cardSubtitle = "혼자 20판 깨기 · 벽에 튕기는 포탄"
    const val cardOpenHint = "아잉 탱크를 열어요"
    const val pause = "일시정지"
    const val resume = "이어하기"
    const val quit = "그만두기"
    /** 정지 카드(아이폰 `GamesMiniGameText.pauseTitle` · `pauseSubtitle(.tank)`). */
    const val pauseTitle = "일시정지"
    const val pauseSubtitle = "그만두면 여기까지 깬 판이 기록돼요"
    /** 시작 · 결과 카드 단추 하나(열린 자리가 없을 때) · 막혔을 때(아이폰 `GamesTankText`). */
    const val startAction = "톡 해서 시작"
    const val againAction = "톡 해서 다시"
    const val blockedAction = "지금은 할 수 없어요"
    const val introStamp = "판 깸"
    const val allClearStamp = "다 깸"
    const val allClearLine = "20판을 다 깼어요!"
    const val overTitle = "목숨을 다 썼어요"
    const val timeWarning = "30초 남았어요"
    /** 조작 띠 글(막대 안 아래 · 지뢰 단추 아래). */
    const val moveStick = "이동"
    const val aimStick = "겨눔"
    const val mineButton = "지뢰"
    const val mineTicking = "째깍"
    /** 조작 띠 한 줄 안내(아이폰 `GamesTankText.controlHint`). */
    const val controlHint = "왼쪽 막대로 이동 · 오른쪽 막대를 끌어 겨누고 떼면 발사 · 지뢰 단추"
    const val controlsHint = "이 게임은 화면을 보며 해요"
}

/** 손떨림 채널(§7.2 — 기존 네 채널 재사용). */
enum class TankHaptic { fire, hit, clear, over }

class TankPlayModel(
    private val prefs: KeyValueStore? = null,
    private val userID: () -> String? = { null },
    private val seed: () -> ULong = { Random.nextLong().toULong() or 1uL },
    /** 그룹 잠금 까닭(null = 열림). 조립이 `tank` 키의 실제 막힘(GamesStore.groupLockReason)에 잇는다 — 새 판 시작만 막는다. */
    val lockReason: () -> String? = { null },
) {
    enum class Phase { ready, playing, paused, countdown, result }

    /**
     * 서버 점수 올리기 고리(조립이 [TankRoundRecorder] 에 잇는다 — 아이폰 허브 `onStarted → beginRound` · `onFinished → recordScore` 와 같은 자리).
     * 판이 켜질 때 한 번 · 결과가 날 때 한 번(목숨 다 씀 · 다 깸 · 그만두기 · 뒤로 — 판마다 한 번). 로그아웃으로 접힌 판은 결과가 없다(기록 없이 접는다).
     */
    var onRoundStarted: () -> Unit = {}
    var onRoundFinished: (score: Int) -> Unit = {}

    /** 〔판 14 · CONTRACT-GGL §4-3〕 게임 탭 카드 잠금 — 도는 판(판 · 정지 · 3-2-1)이 있으면 열어 둔다(하던 판은 끝까지), 아니면 [lockReason]. */
    val entryLock: String? get() = if (phase == Phase.ready || phase == Phase.result) lockReason() else null

    /** 지금 읽고 쓰는 계정(이어하기 · 최고 저장 칸의 꼬리). 로그아웃 때 이 계정의 칸을 지운다. */
    private var boundUser: String? = userID()

    var checkpoint: Int by mutableIntStateOf(loadCheckpoint(boundUser))
        private set
    var best: Int by mutableIntStateOf(loadBest(boundUser))
        private set

    /** 화면 상태 기계(엔진 한 판). 바뀔 때마다 [revision] 이 올라 그림이 다시 그려진다. */
    var screen: TankScreen = TankScreen.ready(checkpoint)
        private set

    /** 그림 다시 그리기 표(엔진은 Compose 상태가 아니다). */
    var revision: Long by mutableLongStateOf(0L)
        private set

    var paused: Boolean by mutableStateOf(false)
        private set

    /** 이어하기 3-2-1 남은 초(0 = 없음). */
    var countdownLeft: Double by mutableDoubleStateOf(0.0)
        private set

    /** 마지막 손떨림(번호가 오를 때마다 한 번). */
    var haptic: TankHaptic? by mutableStateOf(null)
        private set
    var hapticSerial: Long by mutableLongStateOf(0L)
        private set

    /** 이동 막대 비트(누르고 있는 동안). */
    var moveBits: Int by mutableIntStateOf(0)
        private set

    /** 겨눔 막대가 지금 25% 밖인가(밖 → 놓으면 발사 · 안 → 놓으면 취소 또는 톡 발사). */
    var aimOut: Boolean by mutableStateOf(false)
        private set
    private var aimArmed = false
    private var aimTouching = false

    val phase: Phase
        get() {
            revision
            return when {
                !screen.isRunning && screen.phase == com.yehsung.aingcheck.core.rules.minigame.tank.TankPhase.READY -> Phase.ready
                !screen.isRunning -> Phase.result
                paused -> Phase.paused
                countdownLeft > 0 -> Phase.countdown
                else -> Phase.playing
            }
        }

    /** 판이 도는 중(정지 · 3-2-1 포함) — 탭 막대 숨김 · 시스템 뒤로 가로채기. */
    val isActive: Boolean get() = phase == Phase.playing || phase == Phase.paused || phase == Phase.countdown

    private val frozen: Boolean get() = paused || countdownLeft > 0

    // MARK: 계정 · 저장

    /** 화면이 열릴 때 — 계정이 바뀌었으면 그 계정의 이어하기 · 최고로 갈아 끼운다(돌던 판은 그대로). */
    fun refreshAccount() {
        val now = userID()
        if (now == boundUser) return
        boundUser = now
        checkpoint = loadCheckpoint(now)
        best = loadBest(now)
        if (!screen.isRunning) screen.showReady(checkpoint)
        touch()
    }

    /** 로그아웃 사슬 — 돌던 판을 기록 없이 접고, 앞 계정의 이어하기 · 최고를 기기에서 지운다. */
    fun sessionDidSignOut() {
        val gone = boundUser
        prefs?.remove(checkpointKey(gone))
        prefs?.remove(bestKey(gone))
        boundUser = userID()
        releaseInputs()
        paused = false
        countdownLeft = 0.0
        checkpoint = loadCheckpoint(boundUser)
        best = loadBest(boundUser)
        screen = TankScreen.ready(checkpoint)
        touch()
    }

    private fun loadCheckpoint(user: String?): Int = TankStartChoice.checkpoint((prefs?.getLong(checkpointKey(user)) ?: 1L).toInt())

    private fun loadBest(user: String?): Int = (prefs?.getLong(bestKey(user)) ?: 0L).toInt().coerceIn(0, com.yehsung.aingcheck.core.rules.minigame.tank.TankConst.maxScore)

    // MARK: 시작 · 정지 · 끝

    /** 카드 단추(처음부터 · N번째 판부터) 또는 판 톡(null = 기본 이어하기). 돌고 있거나 막혔으면 아무것도 안 한다. */
    fun start(button: TankStartChoice.Button? = null) {
        if (screen.isRunning || lockReason() != null) return
        releaseInputs()
        paused = false
        countdownLeft = 0.0
        dispatch(screen.start(TankStartChoice.startStage(button, checkpoint), seed(), best))
        touch()
        onRoundStarted()
    }

    /** 판 톡 — 시작 · 결과 카드에서만 시작(놀이 중에는 아무것도 안 함). */
    fun tapBoard() {
        if (screen.isRunning) return
        start(null)
    }

    fun pause() {
        if (!screen.isRunning || paused) return
        releaseInputs()
        paused = true
        countdownLeft = 0.0
        touch()
    }

    /** 이어하기 → 3-2-1 뒤 다시 흐른다. */
    fun resume() {
        if (!paused) return
        paused = false
        countdownLeft = COUNTDOWN_SECONDS
        touch()
    }

    fun togglePause() = if (paused) resume() else pause()

    /** 그만두기 · 뒤로 — 그때까지 깬 판으로 결과(quittingKeepsTheScore). 돌지 않으면 아무것도 안 한다. */
    fun quit() {
        if (!screen.isRunning) return
        releaseInputs()
        paused = false
        countdownLeft = 0.0
        dispatch(screen.interrupt())
        touch()
    }

    /** 앱 내림 · 창 초점 잃음 · 화면 떠남 — 쥔 막대를 놓고 정지(놓기 소식이 안 올 수 있는 길이라 누름을 남기지 않는다). */
    fun sceneWillResignActive() {
        releaseInputs()
        pause()
    }

    // MARK: 조작 띠

    /** 이동 막대(가운데에서 민 거리 · 막대 반지름). 판이 돌고 얼지 않았을 때만 비트가 선다. */
    fun moveStick(dx: Double, dy: Double, radius: Double) {
        moveBits = if (screen.isRunning && !frozen) TankBoardGeometry.stickMoveBits(dx, dy, radius) else 0
    }

    fun moveStickEnd() {
        moveBits = 0
    }

    /** 겨눔 막대 끌기 — 25% 밖이면 포탑이 그 쪽(내 탱크에서 먼 점을 가리킨다 — 탱크가 움직여도 방향이 거의 안 변한다). */
    fun aimStick(dx: Double, dy: Double, radius: Double) {
        if (!screen.isRunning || frozen) {
            aimOut = false
            return
        }
        aimTouching = true
        val out = TankBoardGeometry.stickAim(dx, dy, radius) != null
        aimOut = out
        if (out) {
            aimArmed = true
            val p = farPoint(dx, dy, radius) ?: return
            screen.hover(p.first, p.second, frozen = false)
        }
    }

    /** 겨눔 막대 뗌 — 밖이면 그 쪽으로 발사 · 끌지 않은 톡이면 지금 포탑으로 발사 · 밖에 나갔다 가운데로 돌아왔으면 취소. */
    fun aimStickEnd(dx: Double, dy: Double, radius: Double) {
        val armed = aimArmed
        val touching = aimTouching
        aimArmed = false
        aimTouching = false
        aimOut = false
        if (!touching || !screen.isRunning || frozen) return
        val out = TankBoardGeometry.stickAim(dx, dy, radius) != null
        when {
            out -> {
                val p = farPoint(dx, dy, radius) ?: return
                dispatch(screen.click(p.first, p.second, null, checkpoint, frozen = false, seed = 0uL, best = best, blocked = true))
            }
            !armed -> screen.game.pressFire()
            else -> Unit
        }
        touch()
    }

    /** 지뢰 단추(누르는 순간). 판이 돌 때만 — 시작 · 결과 카드에서는 판을 켜지 않는다. */
    fun mineButton() {
        if (!screen.isRunning || frozen) return
        dispatch(screen.keys(moveBits, 1, checkpoint, frozen = false, seed = 0uL, best = best, blocked = true))
        touch()
    }

    private fun farPoint(dx: Double, dy: Double, radius: Double): Pair<Int, Int>? {
        val tanks = screen.engine.tanks
        if (tanks.isEmpty() || radius <= 0) return null
        val me = tanks[0]
        return Pair(
            me.x + TankBoardGeometry.clampedInt(dx / radius * FAR_UNITS),
            me.y + TankBoardGeometry.clampedInt(dy / radius * FAR_UNITS),
        )
    }

    private fun releaseInputs() {
        moveBits = 0
        aimOut = false
        aimArmed = false
        aimTouching = false
        screen.releaseAll()
    }

    // MARK: 시간

    /** 프레임 하나(초). 3-2-1 동안은 시계만 줄고 판은 얼어 있다. */
    fun frame(dt: Double) {
        if (!screen.isRunning) return
        val d = if (dt.isFinite()) dt.coerceIn(0.0, 0.25) else 0.0
        if (!paused && countdownLeft > 0) {
            countdownLeft = maxOf(0.0, countdownLeft - d)
            touch()
            return
        }
        screen.keys(moveBits, 0, checkpoint, frozen, 0uL, best, blocked = true)
        val notes = screen.frame(d, frozen)
        noteHaptics(screen.game.frameEvents)
        dispatch(notes)
        touch()
    }

    private fun noteHaptics(events: Int) {
        val h = when {
            TankEvents.has(events, TankEvents.meHit) || TankEvents.has(events, TankEvents.gameOver) -> TankHaptic.over
            TankEvents.has(events, TankEvents.stageClear) || TankEvents.has(events, TankEvents.allClear) -> TankHaptic.clear
            TankEvents.has(events, TankEvents.enemyDown) || TankEvents.has(events, TankEvents.bossHit) -> TankHaptic.hit
            TankEvents.has(events, TankEvents.fire) -> TankHaptic.fire
            else -> null
        } ?: return
        haptic = h
        hapticSerial += 1
    }

    /** 화면 상태 기계의 알림을 받는다(시험은 이어하기 · 결과 알림을 직접 넣는다). */
    internal fun dispatch(notes: List<TankScreenNote>) {
        for (note in notes) {
            when (note) {
                is TankScreenNote.Checkpoint -> noteCheckpoint(note.stage)
                is TankScreenNote.Finished -> {
                    noteFinished(note.score)
                    onRoundFinished(note.score)
                }
                is TankScreenNote.Score, is TankScreenNote.Playing -> Unit
            }
        }
    }

    private fun noteCheckpoint(stage: Int) {
        if (stage !in TankStages.checkpoints || stage <= checkpoint) return
        checkpoint = stage
        prefs?.putLong(checkpointKey(boundUser), stage.toLong())
    }

    private fun noteFinished(score: Int) {
        if (score <= best) return
        best = score
        prefs?.putLong(bestKey(boundUser), score.toLong())
    }

    private fun touch() {
        revision += 1
    }

    companion object {
        const val COUNTDOWN_SECONDS: Double = 3.0

        /** 겨눔 막대가 가리키는 먼 점(u — 판 16칸 남짓). 방향만 쓴다. */
        const val FAR_UNITS: Double = 16_384.0

        fun checkpointKey(userID: String?): String = "aing.minigame.tank.checkpoint.${userID ?: "signed-out"}"

        fun bestKey(userID: String?): String = "aing.minigame.tank.best.${userID ?: "signed-out"}"
    }
}
