// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md(v2 · 12-11) · 인계 CHANGE-1211-같은-그룹끼리만.md §5 · §6
// 〔판 14 · GGL v2〕 게임 스토어 여덟 · 대기방이 조립(폰)에 닿는 한 자리. 게임 스토어는 그룹 소속을 모른다(의존 방향) — 조립이 채운다.
// v2 는 혼자 · 컴퓨터 상대 · 연습판을 막지 않는다 — 앱이 미리 잠그는 문은 없다(v1 localBlock 은 늘 null). 서버 거절 글에 어느 그룹인지 붙이고
// 그룹 목록을 다시 읽게 할 뿐이다. 없으면(Windows 조립 · 시험) 서버 거절은 이름 없는 한 줄.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText

interface GameBlockHook {
    /**
     * 이 게임이 같은 그룹 사람끼리 막혔을 때의 까닭 한 줄("○○ 그룹 사람끼리는 할 수 없는 게임이에요") — 그 키를 막은 **내** 그룹이 하나일 때만 이름을 붙인다.
     * 막은 내 그룹을 모르면(없음 · 둘 이상 · 스위치 꺼짐) null — 부르는 쪽이 이름 없는 글([GameBlockText.blockedFallback])을 쓴다.
     */
    fun reason(key: String): String?

    /** 서버가 `game_blocked` 로 거절했다 → 그룹 목록(`team_mine`)을 곧바로 다시 읽는다(그사이 그룹장이 막았으면 그룹 이름을 알게 된다). */
    fun serverRefused()

    /**
     * 〔판 15 · 게임 끄고 켜기〕 서버가 `game_off` 로 거절했다(안내 한 줄이 [com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off]) →
     * 스위치를 곧바로 다시 읽는다(조립이 [GameSwitchStore.refresh] force 를 꽂는다 — 받으면 그 게임 칸이 숨는다). 기본은 아무것도 안 함(시험 · Windows).
     */
    fun switchedOff() {}
}

/**
 * 스토어의 안내 한 줄 문(setNotice)이 부른다: 서버 거절 글([GameBlockText.blockedFallback])이면 그룹 목록을 다시 읽게 하고, 아는 그룹 이름을 붙인다.
 * 그 밖의 글은 그대로. 이름을 모르면(그 키를 막은 내 그룹이 없음 · 둘 이상) 이름 없는 한 줄이 남는다.
 */
fun GameBlockHook?.resolveNotice(key: String, text: String?): String? {
    if (text == com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off) {
        this?.switchedOff()
        return text
    }
    if (text != GameBlockText.blockedFallback) return text
    val hook = this ?: return text
    hook.serverRefused()
    return hook.reason(key) ?: text
}

/**
 * v1 의 컴퓨터 상대 · 연습판 가드 — **v2 에선 늘 null**(혼자 · 컴퓨터 상대는 막지 않는다, CHANGE-1211 §5 '지운다').
 * 윷 · 줄다리기 스토어는 판 14 에서 손대지 않기로 해서(대표 12-09) 부르는 줄이 남아 있다 — 이 함수가 늘 null 이라 막지 않는다. 새 코드는 부르지 않는다.
 */
@Suppress("UNUSED_PARAMETER", "unused")
fun GameBlockHook?.localBlock(key: String): String? = null
