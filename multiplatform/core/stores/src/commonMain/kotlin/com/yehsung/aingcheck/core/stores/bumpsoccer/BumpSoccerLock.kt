// 계약: .claude/minigames-1206/GROUP-GAME-BLOCK.md · .claude/group-game-limit-1207/CONTRACT-GGL.md §3-3 · android-ggl-done.md 글자 표
//
// 그룹 게임 잠금 — 박치기 축구 키 `bump_soccer`. 연습은 서버가 없으니 기기가 `team_mine().blocked_games` 를 보고 막는다(스위치
// `team_game_blocks_on` 이 참일 때만). 글은 판 14 안드로이드 `GameBlockText.reason`(xplat/c-v14-next c93dc5b5) 그대로 옮긴 것이다 —
// 이 가지 바탕(판 12)에는 그 파일이 없어서 한 벌을 여기 둔다. 판 14 와 합칠 때 [BumpSoccerLock.reason] 을 `GameBlocks.reason(key)` 로 바꾼다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

/** 내게 걸린 막힘 한 줄(`blocked_games` 의 한 원소). [teamNames] null = 운영자가 이름을 가린 그룹. */
data class BumpSoccerBlockedGame(val key: String, val teamNames: List<String?>, val teamCount: Int = teamNames.size)

object BumpSoccerLock {
    /** 게임 키(영문 고정 — CONTRACT-GGL §2). */
    const val key = "bump_soccer"

    /** 자물쇠 곁 짧은 표. */
    const val badge = "잠김"

    /** 스위치 ∧ 내 막힘 목록 → 까닭 한 줄(막히지 않았으면 null). 서버가 `all` 을 키마다 펼쳐 싣는다(§3-3) — 여기서 따로 풀지 않는다. */
    fun reason(switchOn: Boolean, blocked: List<BumpSoccerBlockedGame>): String? {
        if (!switchOn) return null
        val row = blocked.firstOrNull { it.key == key } ?: return null
        return text(row.teamNames, row.teamCount)
    }

    /** GameBlockText.reason 그대로: 한 그룹 · 외 N곳 · 이름 모름. */
    fun text(teamNames: List<String?>, groupCount: Int = teamNames.size): String {
        val count = maxOf(groupCount, teamNames.size, 1)
        val first = teamNames.firstNotNullOfOrNull { it?.trim()?.takeIf { n -> n.isNotEmpty() } }
            ?: return if (count == 1) "내 그룹이 막아 둔 게임이에요" else "내 그룹 ${count}곳이 막아 둔 게임이에요"
        val subject = if (first.endsWith("그룹")) first else "$first 그룹"
        return if (count == 1) "${subject}이 막아 둔 게임이에요" else "$subject 외 ${count - 1}곳이 막아 둔 게임이에요"
    }
}
