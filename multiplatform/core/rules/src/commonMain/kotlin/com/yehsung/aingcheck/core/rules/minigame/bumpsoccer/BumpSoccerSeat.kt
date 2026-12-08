// 원본: Sources/CheckCore/BumpSoccerSeat.swift @ fbf6b878 · BumpSoccerNoticeText.swift 의 BumpSoccerOutcome
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

/*
 * 자리 · 좌우 뒤집기 · 하늘 고르기 · 걸음 구동(화면 쪽 한 겹). 엔진은 늘 자리(L/R) 기준이다. 각자 화면에서 '나'는 늘 왼쪽 · 연보라이므로,
 * 내가 R 이면 그리기(모든 x → 292 − x, 틱 사이 보간을 한 뒤에)와 입력(← → 를 엔진 → ←)을 뒤집는다(RULES §2.3).
 * 이 파일은 엔진이 아니다 — 화면용 실수(pt)를 다룬다. 엔진 판단에는 아무것도 돌려주지 않는다.
 */

enum class BumpSoccerOutcome(val rawValue: String) { win("win"), loss("loss"), draw("draw") }

/** 엔진 자리. 1:1 은 서버 동전(`left_user`)이 정한다. */
enum class BumpSoccerSeat(val rawValue: String) {
    left("left"), right("right");

    /** 엔진 자리 번호(0 L · 1 R). */
    val side: Int get() = if (this == left) 0 else 1
    val other: BumpSoccerSeat get() = if (this == left) right else left

    fun screenX(units: Long): Long = if (this == left) units else BumpSoccerConst.fieldW - units
    fun screenVX(units: Long): Long = if (this == left) units else -units

    /** 보간이 끝난 엔진 x(pt) → 내 화면 x(pt). 보간 뒤에 부른다. */
    fun screenXPoints(x: Double): Double = if (this == left) x else 292.0 - x

    val screenLeftSide: Int get() = side
    val screenRightSide: Int get() = 1 - side

    /** 화면 방향 누름 → 엔진 입력. 점프 · 차기는 그대로. */
    fun engineInput(screenLeft: Boolean, screenRight: Boolean, jump: Boolean, kick: Boolean): BumpSoccerInput =
        if (this == left) {
            BumpSoccerInput(left = screenLeft, right = screenRight, jump = jump, kick = kick)
        } else {
            BumpSoccerInput(left = screenRight, right = screenLeft, jump = jump, kick = kick)
        }

    fun myGoals(game: BumpSoccerGame): Long = if (this == left) game.goalsL else game.goalsR
    fun theirGoals(game: BumpSoccerGame): Long = if (this == left) game.goalsR else game.goalsL

    /** 엔진 끝 → 내 결과. 진행 중이면 null. */
    fun outcome(winner: BumpSoccerWinner?): BumpSoccerOutcome? = when (winner) {
        null -> null
        BumpSoccerWinner.draw -> BumpSoccerOutcome.draw
        BumpSoccerWinner.left -> if (this == left) BumpSoccerOutcome.win else BumpSoccerOutcome.loss
        BumpSoccerWinner.right -> if (this == right) BumpSoccerOutcome.win else BumpSoccerOutcome.loss
    }

    /** 이번 골이 내 골인가. 골이 아니면 null. */
    fun scoredByMe(events: Int): Boolean? {
        if (events and BumpSoccerEvents.goalL != 0) return this == left
        if (events and BumpSoccerEvents.goalR != 0) return this == right
        return null
    }

    companion object {
        /** state 의 `left_user` 와 내 id → 내 자리. */
        fun of(leftUser: String, me: String): BumpSoccerSeat = if (leftUser.lowercase() == me.lowercase()) left else right
    }
}

/** 하늘 그림(시안 `bg_prac_*`). 연습은 세기 색, 1:1 은 해질녘 · 밤 둘 중 판 씨앗으로(두 기기 같게). */
enum class BumpSoccerBackdrop(val rawValue: String) {
    /** 아침(쉬움). */
    morning("bg_prac_easy"),
    /** 해질녘(보통 · 1:1). */
    dusk("bg_prac_normal"),
    /** 밤(어려움 · 1:1). */
    night("bg_prac_hard");

    companion object {
        const val duelSalt: ULong = 0x626F6F6D5F736B79uL

        fun practice(level: BumpSoccerPracticeLevel): BumpSoccerBackdrop = when (level) {
            BumpSoccerPracticeLevel.easy -> morning
            BumpSoccerPracticeLevel.normal -> dusk
            BumpSoccerPracticeLevel.hard -> night
        }

        /** 1:1: 판 행 `seed`(bigint) → 해질녘 · 밤. z = mix64(seed as ULong xor salt) — z shr 63 == 0 이면 dusk(K3 — 코어 SplitMix 식이 정본). */
        fun duel(seed: Long): BumpSoccerBackdrop {
            var z = seed.toULong() xor duelSalt
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            z = z xor (z shr 31)
            return if (z shr 63 == 0uL) dusk else night
        }
    }
}

/**
 * 연습 화면의 걸음 구동: dt 를 1/30초로 자르고 정수 누산기(1걸음 = 1000)에 쌓아 한 프레임 최대 4걸음.
 * 실수는 '언제 걸음이 도는지'만 정하고 걸음의 결과는 바꾸지 않는다. 1:1 은 이것 대신 되감기 세션이 시간을 맞춘다.
 */
class BumpSoccerPacer {
    /** 쌓인 걸음 조각(0 … 999). */
    var accumulator: Long = 0
        private set

    /** 이번 프레임에 돌릴 걸음 수(0…4). */
    fun advance(seconds: Double): Int {
        val clamped = if (seconds.isFinite()) minOf(maxOf(seconds, 0.0), MAX_FRAME_SECONDS) else 0.0
        accumulator += (clamped * 120_000).toLong()
        var n = 0
        while (accumulator >= 1_000 && n < MAX_TICKS_PER_FRAME) {
            accumulator -= 1_000
            n += 1
        }
        if (accumulator >= 1_000) accumulator = 999
        return n
    }

    /** 직전 걸음과 이번 걸음 사이 섞음 비율(그리기 보간 전용). */
    val interpolation: Double get() = accumulator.toDouble() / 1_000

    fun reset() {
        accumulator = 0
    }

    companion object {
        const val MAX_TICKS_PER_FRAME: Int = 4
        const val MAX_FRAME_SECONDS: Double = 1.0 / 30.0
    }
}

/**
 * 누르고 있기(좌 · 우)와 새 누름(점프 · 차기)을 걸음 입력으로. 한 프레임에 걸음이 여럿이면 첫 걸음에만 새 누름을 준다.
 * 걸음이 0개인 프레임의 새 누름은 다음 걸음까지 남는다.
 */
class BumpSoccerInputLatch {
    var heldLeft: Boolean = false
    var heldRight: Boolean = false
    var pendingJump: Boolean = false
        private set
    var pendingKick: Boolean = false
        private set

    fun pressJump() {
        pendingJump = true
    }

    fun pressKick() {
        pendingKick = true
    }

    /** 창 키 잃음 · 정지 · 그만두기: 눌림을 모두 놓는다. */
    fun releaseAll() {
        heldLeft = false
        heldRight = false
        pendingJump = false
        pendingKick = false
    }

    /** 새 누름(점프 · 차기)만 버린다 — 누르고 있기는 둔다(1:1 보이는 멈춤 L1). */
    fun dropPresses() {
        pendingJump = false
        pendingKick = false
    }

    /** 다음 걸음 입력(화면 방향). 새 누름은 여기서 한 번 쓰고 지운다. 비트: 1 왼 · 2 오 · 4 점프 · 8 차기. */
    fun next(): Int {
        val out = (if (heldLeft) 1 else 0) or (if (heldRight) 2 else 0) or (if (pendingJump) 4 else 0) or (if (pendingKick) 8 else 0)
        pendingJump = false
        pendingKick = false
        return out
    }
}
