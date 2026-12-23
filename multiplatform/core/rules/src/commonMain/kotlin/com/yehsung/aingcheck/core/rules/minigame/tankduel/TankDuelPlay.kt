// 원본: Sources/CheckCore/TankDuelPlay.swift · TankDuelTrial.swift(TankMoveLatch) @ games/tank-duel-3dev-1218
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.core.rules.minigame.tank.TankFx
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput

/*
 * 아잉 탱크 1:1 — 화면이 쓰는 작은 조각(결과 · 연출 · 입력 붙들기). 축구 1:1 의 BumpSoccerOutcome · BumpSoccerInputLatch 와 같은 자리.
 * 자리 돌리기(TankDuelSeat)는 core.rules.lockstep 에 있다 — 화면 방향으로 받고 걸음마다 엔진 방향으로 바꾼다.
 */

enum class TankDuelOutcome(val rawValue: String) { win("win"), loss("loss"), draw("draw") }

/** 가벼운 연출 하나(예측 걸음의 엔진 `fx` — 엔진 좌표 그대로, 그릴 때 자리로 돌린다). */
data class TankDuelEffect(val fx: TankFx, val tick: Long)

/** 이동 키 걸쇠(누름 · 뗌 → 엔진 이동 비트). */
class TankMoveLatch {
    /** 눌린 이동 비트를 누른 순서로(먼저 → 나중). */
    var held: List<Int> = emptyList()
        private set

    /** 누름(1 위 · 2 아래 · 4 왼 · 8 오른 가운데 하나). 이미 눌렸으면 '나중 누름'으로 옮긴다. */
    fun press(bit: Int) {
        if (bit != TankInput.up && bit != TankInput.down && bit != TankInput.left && bit != TankInput.right) return
        held = held.filter { it != bit } + bit
    }

    /** 뗌(여러 비트 — 15 = 넷 다). 멱등. */
    fun release(bits: Int) {
        held = held.filter { it and bits == 0 }
    }

    fun releaseAll() {
        held = emptyList()
    }

    /** 안전망: 지금 실제로 눌린 비트와 맞춘다 — 안 눌린 비트는 놓는다. 새로 누르지는 않는다. */
    fun sync(physicallyDown: Int) {
        held = held.filter { it and physicallyDown != 0 }
    }

    /** 엔진에 넣을 비트 — 반대끼리가 둘 다 눌렸으면 나중에 누른 쪽만. */
    val bits: Int
        get() {
            var v = 0
            for (b in held) v = v or b
            val vertical = TankInput.up or TankInput.down
            val horizontal = TankInput.left or TankInput.right
            if (v and vertical == vertical) held.lastOrNull { it and vertical != 0 }?.let { v = (v and vertical.inv()) or it }
            if (v and horizontal == horizontal) held.lastOrNull { it and horizontal != 0 }?.let { v = (v and horizontal.inv()) or it }
            return v
        }
}

/**
 * 1:1 화면 입력 붙들기(폰 막대 · 키). 화면 방향으로 받고, 걸음마다 자리로 엔진 방향을 만든다.
 * 이동은 누르고 있기(갈래 0 · D), 발사 · 지뢰는 새 누름(갈래 1 · De — 걸음 하나에 하나씩).
 */
class TankDuelInputLatch {
    val move = TankMoveLatch()

    /** 화면 판 위 한 점(u) 겨눔 — 맥 마우스(폰은 안 씀). */
    var aimScreenX: Int? = null
        private set
    var aimScreenY: Int? = null
        private set

    /** 화면 방향 번호 겨눔 — 폰 막대(null = 지금 포탑 그대로). */
    var aimScreenDirection: Int? = null
        private set
    var pendingFire: Int = 0
        private set
    var pendingMine: Int = 0
        private set

    fun key(bit: Int, down: Boolean) {
        if (down) move.press(bit) else move.release(bit)
    }

    fun syncKeys(physicallyDown: Int) = move.sync(physicallyDown)

    fun aim(screenX: Int, screenY: Int) {
        aimScreenX = screenX
        aimScreenY = screenY
        aimScreenDirection = null
    }

    fun aim(screenDirection: Int?) {
        aimScreenDirection = screenDirection?.let { ((it % 256) + 256) % 256 }
        aimScreenX = null
        aimScreenY = null
    }

    fun pressFire() {
        pendingFire = minOf(pendingFire + 1, 2)
    }

    fun pressMine() {
        pendingMine = minOf(pendingMine + 1, 1)
    }

    /** 모두 놓기(창이 가려짐 · 판 끝). */
    fun releaseAll() {
        move.releaseAll()
        dropPresses()
    }

    /** 한 걸음이 새 누름을 하나씩 썼다(`next` 가 부른다). */
    fun consumePresses(fire: Boolean, mine: Boolean) {
        if (fire && pendingFire > 0) pendingFire -= 1
        if (mine && pendingMine > 0) pendingMine -= 1
    }

    /** 보이는 멈춤 중 누른 발사 · 지뢰를 버린다(축구 L1 과 같은 규칙). 이동 · 겨눔은 그대로. */
    fun dropPresses() {
        pendingFire = 0
        pendingMine = 0
    }
}
