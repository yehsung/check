// 원본: Sources/CheckMobileKit/Games/GamesFlappyPace.swift
package com.yehsung.aingcheck.core.rules.minigame

/**
 * 플래피를 빠른 화면(90 · 120장)에서 그리는 걸음. **판정과 점수는 60장일 때와 같은 판이다** — 엔진은 늘 1/60초씩만 가고,
 * 그 사이의 장은 엔진 사본을 조금 앞당겨 그림만 낸다([shown]).
 *
 * 엔진을 1/120초씩 밀면 안 되는 까닭(12-25 실측): 길은 맞춰도 부딪혔는지를 두 배 자주 봐서, 60장이면 살 아슬아슬한 순간에 판이 끝난다 —
 * 같은 손으로 화면 빠르기에 따라 점수가 갈린다.
 */
data class FlappyPace(
    /** 엔진이 아직 안 간 시간(0 ..< 1/60초, 흔들림만큼은 음수일 수 있다). */
    private val ahead: Double = 0.0,
) {
    /** [game] 을 밀고 다음 걸음을 돌려준다. */
    fun step(game: FlappyGame, dt: Double): FlappyPace {
        // 60장(또는 더 느린) 화면은 예전 그대로 지난 시간만큼 민다.
        if (game.phase != FlappyGame.Phase.Running || (ahead == 0.0 && dt >= BEAT - SLACK)) {
            game.step(dt)
            return FlappyPace()
        }
        var left = ahead + minOf(maxOf(0.0, dt), FlappyGame.maxStep)
        while (left >= BEAT - SLACK && game.phase == FlappyGame.Phase.Running) {
            game.step(BEAT)
            left -= BEAT
        }
        return FlappyPace(left)
    }

    /** 화면에 그릴 판. 앞당긴 사본이 부딪혔으면 아직 정해진 일이 아니다 — 엔진의 판을 그대로 그린다. */
    fun shown(game: FlappyGame): FlappyGame {
        if (ahead <= SLACK || game.phase != FlappyGame.Phase.Running) return game
        val next = game.copy()
        next.step(ahead, onSixtyPath = true)
        return if (next.phase == FlappyGame.Phase.Running) next else game
    }

    companion object {
        const val BEAT: Double = 1.0 / 60

        /** 화면 주기의 흔들림을 받아 주는 폭. */
        private const val SLACK: Double = 0.0005
    }
}
