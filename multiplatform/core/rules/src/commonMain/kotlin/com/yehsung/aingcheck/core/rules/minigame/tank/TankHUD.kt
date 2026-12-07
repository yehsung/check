// 원본: Sources/CheckCore/TankHUD.swift @ c486406c(feat/tank-1206) · 키 하나는 GroupGameBlockTank.swift
package com.yehsung.aingcheck.core.rules.minigame.tank

/*
 * 아잉 탱크 — 상태 칸(HUD) 한 장 · 시작 카드 고르기 · 결과 글자(화면 공용). 설계서 v0.2 §0 · v0.1 §6.
 * 엔진 상태에서 **화면에 보이는 값만** 뽑은 값이다. 같으면 같은 그림이라 화면은 이 값이 바뀔 때만 상태 칸을 다시 그린다
 * (판 시간은 0.1초 단위 — 6틱마다 바뀐다).
 */

/** 상태 칸 한 장(N번째 판 · 할 일 한 줄 · 남은 동료 · 목숨 · 포탄 · 지뢰 · 이 판 시간). */
data class TankHUD(
    val phase: TankPhase,
    val stage: Int,
    /** 판 시작 화면의 할 일 한 줄(지도 정의 그대로). */
    val line: String,
    /** 지도에 처음부터 있던 동료(부하 빼고) — 살아 있으면 참. 순서 = 적 번호. */
    val mates: List<Boolean>,
    val lives: Int,
    /** 지금 더 쏠 수 있는 포탄 수(동시 4 − 살아 있는 내 포탄). */
    val shellsLeft: Int,
    val mine: Mine,
    /** 이 판 시간(0.1초). 판 소개 동안은 0. */
    val stageDeciseconds: Int,
    /** 시간 끝 30초 전(150초)부터 참. */
    val timeWarning: Boolean,
    /** 지금까지 깬 판(점수의 앞자리). */
    val cleared: Int,
    val score: Int,
) {
    /** 지뢰 칸의 모습. */
    sealed interface Mine {
        /** 놓을 수 있다. */
        data object Ready : Mine

        /** 째깍 중 — 남은 틱(마지막 1초면 빨리 깜빡). */
        data class Ticking(val left: Int) : Mine
    }

    /** 판이 도는 중인가(시작 카드 · 결과 카드가 아니다 — 판 소개 · 판 깸 · 맞음 · 끝 연출 포함). */
    val isRunning: Boolean get() = phase != TankPhase.READY && phase != TankPhase.RESULT

    /** 남은 동료 수. */
    val matesLeft: Int get() = mates.count { it }

    companion object {
        fun of(e: TankEngine): TankHUD {
            if (e.phase == TankPhase.READY || e.tanks.isEmpty()) {
                // 시작 카드: 판을 아직 안 깔았다 — 고른 시작 판의 지도에서 동료 수를 센다.
                val def = e.stageDef(e.stage)
                return TankHUD(
                    phase = e.phase, stage = e.stage, line = def.line,
                    mates = List(def.parse()?.enemies?.size ?: 0) { true }, lives = e.lives,
                    shellsLeft = TankConst.meMaxShells, mine = Mine.Ready, stageDeciseconds = 0, timeWarning = false,
                    cleared = e.cleared, score = e.score,
                )
            }
            val live = e.shells.count { !it.dead && it.owner == 0 }
            val m = e.mines.firstOrNull { !it.dead && it.owner == 0 }
            return TankHUD(
                phase = e.phase, stage = e.stage, line = e.stageDef(e.stage).line,
                mates = e.tanks.drop(1).filter { !it.minion }.map { it.alive }, lives = e.lives,
                shellsLeft = maxOf(0, TankConst.meMaxShells - live),
                mine = if (m != null) Mine.Ticking(maxOf(0, m.fuse)) else Mine.Ready,
                stageDeciseconds = if (e.phase == TankPhase.INTRO) 0 else e.stageTick / 6,
                timeWarning = e.phase == TankPhase.PLAYING && e.stageTick >= TankConst.timeWarnFrom,
                cleared = e.cleared, score = e.score,
            )
        }

        /** 아직 시작 안 한 놀이 한 장(시작 판 [stage]). */
        fun ready(stage: Int): TankHUD = of(TankEngine(0uL, stage))
    }
}

/** 시작 · 다시 카드의 고르기(설계서 §6 — [처음부터] [N번째 판부터], 열린 자리가 있을 때만 둘째, 기본은 이어하기). */
object TankStartChoice {
    /** 카드 단추. */
    enum class Button { FROM_START, FROM_CHECKPOINT }

    /** 열린 이어하기 자리(1 · 6 · 11 · 16)를 저장값에서 읽는다 — 모르는 값은 1(처음부터). */
    fun checkpoint(stored: Int): Int = if (stored in TankStages.checkpoints) stored else 1

    /** 다음 판을 어디서 시작하나. 누름이 카드의 단추 칸에 들었으면 그 단추, 아니면 **기본 = 이어하기**. */
    fun startStage(hit: Button?, checkpoint: Int): Int {
        val open = checkpoint(checkpoint)
        return when (hit) {
            Button.FROM_START -> 1
            Button.FROM_CHECKPOINT -> open
            null -> open
        }
    }

    /** 단추 글자. */
    const val fromStartTitle: String = "처음부터"
    fun checkpointTitle(stage: Int): String = "${stage}번째 판부터"
}

/** 결과 카드 글자(설계서 §6 — '13번째 판까지' · '11~13번째 1:23.4 · 신기록!' · '20번째 판까지 · 다 깼어요!'). */
object TankResultText {
    /** 제목. 0 판이면 '깬 판 없음'. */
    fun title(score: Int): String {
        val d = TankConst.decode(score)
        if (d.stage <= 0) return "깬 판 없음"
        return "${d.stage}번째 판까지"
    }

    /** 묶음 글자 — '11~13번째 1:23.4'(묶음 첫 판만 깼으면 '11번째 0:41.2'). */
    fun groupLine(score: Int): String? {
        val d = TankConst.decode(score)
        if (d.stage <= 0) return null
        val first = ((d.stage - 1) / 5) * 5 + 1
        val range = if (first == d.stage) "${d.stage}번째" else "$first~${d.stage}번째"
        return range + " " + TankScoreText.clock(d.deciseconds)
    }

    /** 부제 — 묶음 글자 + (다 깸 · 신기록 · 최고). [bestAtStart] = 이 놀이를 시작할 때의 최고. */
    fun subtitle(score: Int, bestAtStart: Int): String {
        val group = groupLine(score)
            ?: return if (bestAtStart > 0) "최고 " + TankScoreText.score(bestAtStart) else "포탄은 벽에 한 번 튕겨요"
        if (TankConst.decode(score).stage >= TankConst.lastStage) return "$group · 다 깼어요!"
        if (score > bestAtStart) return "$group · 신기록!"
        return group + " · 최고 " + TankScoreText.stageName(TankConst.decode(bestAtStart).stage)
    }

    /** 신기록인가(부제 강조색). */
    fun isRecord(score: Int, bestAtStart: Int): Boolean = score > 0 && score > bestAtStart
}

/** 그룹 게임 막기 — 아잉 탱크 몫(Swift GroupGameBlockTank.swift 의 키 · 글자만. 막기 배선은 그룹 게임 막기 갈래 몫). */
object TankGroupBlock {
    /** 아잉 탱크 키(영문 고정 — 계약 GGL §2 · 서버 `team_game_block_keys()` 의 'tank'). */
    const val key: String = "tank"

    /** 자물쇠 칸의 보이스오버 꼬리('아잉 탱크 — 그룹이 막아 둔 게임'). */
    const val lockedAccessibility: String = "그룹이 막아 둔 게임"
}
