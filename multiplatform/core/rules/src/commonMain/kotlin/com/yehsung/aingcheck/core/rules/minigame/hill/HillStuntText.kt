package com.yehsung.aingcheck.core.rules.minigame.hill

// 언덕 묘기 코스(12-18) 글 — 맥 · 아이폰 `HillStuntText.swift` 와 같은 글.
object HillStuntText {
    /** 끝 연출(over) 동안 차 위에 뜨는 말. 고전 코스는 까닭이 없어 맥 0.4.6 글 그대로("앗!" · 커피 · 코스 끝). */
    fun endBubble(game: HillGame): String? {
        if (game.phase !is HillGame.Phase.Over) return null
        return when (game.endReason) {
            HillGame.EndReason.crashed -> if (game.crashCause == HillStuntCause.loop) "고리에서 떨어졌어요" else "앗!"
            HillGame.EndReason.pit -> when (game.crashCause) {
                HillStuntCause.gap -> "으악, 떨어졌어요"
                HillStuntCause.loop -> "고리에서 떨어졌어요"
                HillStuntCause.short -> "못 넘었어요"
                else -> "풍덩!"
            }
            HillGame.EndReason.outOfCoffee -> "커피가 떨어졌어요"
            HillGame.EndReason.courseEnd -> "코스 끝까지 왔어요!"
            HillGame.EndReason.goal, HillGame.EndReason.timeUp, HillGame.EndReason.quit, null -> null
        }
    }

    /** 크게 외치는 말인가(짧은 감탄 — "앗!" · "풍덩!"). */
    fun isShout(game: HillGame): Boolean = endBubble(game).let { it == "앗!" || it == "풍덩!" }

    /** 시작 카드 둘째 줄(묘기 코스 — 시험판 그대로). 고전 코스면 null(앱의 원래 설명 줄). */
    fun startLine(course: HillGame.Course): String? =
        if (course == HillGame.Course.stunt) "공중에서 한 바퀴 돌면 커피 +20%" else null

    /** 판 위에 잠깐 뜨는 말(1.2초). 한 바퀴 · 느려서 튕김. */
    fun pop(kind: HillGame.Event.Kind): String? = when (kind) {
        is HillGame.Event.Kind.Flip -> (if (kind.turns >= 2) "두 바퀴!" else "한 바퀴!") + " 커피 +${20 * kind.turns}%"
        HillGame.Event.Kind.LoopSlow -> "더 빨리!"
        else -> null
    }
}
