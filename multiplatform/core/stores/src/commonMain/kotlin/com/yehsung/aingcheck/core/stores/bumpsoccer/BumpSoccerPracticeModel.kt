// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerPractice.swift(ios-soccer-1206 작업 중) · 맥 BumpSoccerPanel.swift `BumpSoccerPracticeModel` 꼴
//
// 폰 연습(컴퓨터 살구 아잉 · 서버 없음 · RULES §3)의 화면 쪽 한 겹. 판 구동은 [BumpSoccerPracticeRun] 그대로다.
// 이 모델이 더하는 것: 세기 기억(기기에 남는 값은 이것 하나 — 맥 · 아이폰과 같은 열쇠) · 손가락 단추 → 누름 · 앱 내림 → 정지 ·
// 결과 단추 1초 잠금 · 골 햅틱 번호 · 그룹 게임 잠금(잠겼으면 시작하지 않는다).
package com.yehsung.aingcheck.core.stores.bumpsoccer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import kotlin.random.Random

/** 판 아래 단추 넷. ◀ ▶ 는 누르고 있기, 점프 · 차기는 닿는 순간 한 번. */
enum class BumpSoccerButton { left, right, jump, kick;

    val isHold: Boolean get() = this == left || this == right
}

class BumpSoccerPracticeModel(
    private val prefs: KeyValueStore? = null,
    /** 판 씨앗(시험이 고정한다). */
    var makeSeed: () -> ULong = { Random.nextLong().toULong() or 1uL },
) {
    enum class Phase { playing, paused, countdown, finished }

    var level: BumpSoccerPracticeLevel by mutableStateOf(BumpSoccerPracticeLevel.of(prefs?.getString(LEVEL_KEY)) ?: BumpSoccerPracticeLevel.normal)
        private set

    var run: BumpSoccerPracticeRun? by mutableStateOf(null)
        private set

    /** 판이 바뀔 때마다 1 씩(구동은 Compose 상태가 아니다 — 그리는 쪽이 이 값을 읽어 다시 그린다). */
    var version: Long by mutableLongStateOf(0)
        private set

    /** 결과가 뜬 뒤 1초가 지났나(RULES §2.7 — 그 전 누름은 버린다). */
    var resultUnlocked: Boolean by mutableStateOf(false)
        private set

    /** 골이 날 때마다 1 씩(햅틱 방아쇠). */
    var goalSerial: Long by mutableLongStateOf(0)
        private set

    /** 그룹 게임 잠금 까닭(null = 열림). 조립이 판 14 GameBlocks 의 `bump_soccer` 키(GamesStore.groupLockReason)에 잇는다 — 새 판 시작만 막는다. */
    var lockReason: () -> String? = { null }

    private var lastFrameNanos: Long? = null
    private var lastGoalTick: Long? = null
    private val held = mutableSetOf<BumpSoccerButton>()

    val isActive: Boolean get() = run != null

    val phase: Phase
        get() = when (val stage = run?.stage) {
            BumpSoccerPracticeStage.Paused -> Phase.paused
            is BumpSoccerPracticeStage.Resuming -> Phase.countdown
            BumpSoccerPracticeStage.Finished -> Phase.finished
            BumpSoccerPracticeStage.Playing, null -> Phase.playing
        }

    val runsFrameLoop: Boolean get() = run?.runsFrameLoop ?: false

    // MARK: 흐름

    /** 세기를 고르고 기억한다(시작은 [start]). */
    fun choose(chosen: BumpSoccerPracticeLevel) {
        if (level != chosen) level = chosen
        prefs?.putString(LEVEL_KEY, chosen.rawValue)
    }

    /** 고른 세기로 바로 한 경기. 잠겼으면 아무것도 안 한다(반환 false). */
    fun start(chosen: BumpSoccerPracticeLevel? = null): Boolean {
        if (lockReason() != null) return false
        choose(chosen ?: level)
        run = BumpSoccerPracticeRun(level, makeSeed())
        lastFrameNanos = null
        lastGoalTick = null
        resultUnlocked = false
        held.clear()
        version += 1
        return true
    }

    /** 프레임 하나(화면 프레임 시계 나노초). 첫 프레임은 0초. */
    fun frame(frameNanos: Long): Int {
        val last = lastFrameNanos
        lastFrameNanos = frameNanos
        val gap = if (last == null) 0 else minOf(maxOf(frameNanos - last, 0), FRAME_GAP_CAP_NANOS)
        return advance(gap)
    }

    /** 흐른 나노초만큼 판을 민다(시험이 직접 부른다). 반환 = 돈 걸음 수. */
    fun advance(nanoseconds: Long): Int {
        val current = run ?: return 0
        current.setHeld(BumpSoccerButton.left in held, BumpSoccerButton.right in held)
        val steps = current.advance(nanoseconds)
        val goal = current.goalTick
        if (goal != null && goal != lastGoalTick) {
            lastGoalTick = goal
            goalSerial += 1
        }
        version += 1
        return steps
    }

    /** 손가락 단추 하나(누름 · 놓음). 점프 · 차기는 누름만 쓴다. */
    fun setButton(button: BumpSoccerButton, pressed: Boolean) {
        val current = run ?: return
        if (button.isHold) {
            if (pressed) held += button else held -= button
            return
        }
        if (!pressed) return
        if (button == BumpSoccerButton.jump) current.pressJump() else current.pressKick()
    }

    fun releaseButtons() {
        held.clear()
        run?.releaseAll()
    }

    fun togglePause() {
        if (phase == Phase.paused) resume() else pause()
    }

    /** 정지(판 · 3-2-1 에서만). 앱 내림 · 화면 떠남이 부른다. */
    fun pause() {
        held.clear()
        if (run?.pause() == true) version += 1
    }

    /**
     * 앱 내림 · 창 초점 잃음 · 화면 떠남(아이폰 `scenePhase != .active` · `bumpSoccerScreenDidDisappear` 와 같은 뜻) — 쥔 단추를 놓고 판을 정지한다.
     * 놓기 소식이 안 올 수 있는 길이라(전화 · 알림 창 · 앱 전환기) 누름을 남기지 않는다. 로비 · 결과 · 이미 정지면 판은 그대로다.
     */
    fun sceneWillResignActive() {
        releaseButtons()
        pause()
    }

    /** [이어하기] → 3-2-1. */
    fun resume() {
        lastFrameNanos = null
        held.clear()
        if (run?.resume() == true) version += 1
    }

    /** [그만하기] — 묻지 않고 로비로(잃을 것이 없다). */
    fun quit() {
        if (run == null) return
        run = null
        lastFrameNanos = null
        resultUnlocked = false
        held.clear()
        version += 1
    }

    /** 결과가 뜬 뒤 1초 — 화면이 기다렸다 부른다. */
    fun unlockResult() {
        if (phase == Phase.finished) resultUnlocked = true
    }

    /** 결과 [다시 하기](같은 세기). 1초 안이면 버린다. */
    fun again(): Boolean {
        if (phase != Phase.finished || !resultUnlocked) return false
        return start(level)
    }

    /** 결과 [로비로]. 1초 안이면 버린다. */
    fun toLobby(): Boolean {
        if (phase != Phase.finished || !resultUnlocked) return false
        quit()
        return true
    }

    companion object {
        /** 마지막 세기(맥 · 아이폰과 같은 열쇠). */
        const val LEVEL_KEY = "bumpSoccer.practiceLevel"

        /** 결과 단추 잠금(밀리초). */
        const val RESULT_LOCK_MILLIS: Long = 1_000

        /** 프레임 한 번에 넘기는 시간 상한(구동이 다시 1/30초로 자른다). */
        const val FRAME_GAP_CAP_NANOS: Long = 1_000_000_000
    }
}
