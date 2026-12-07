// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §5 · 인계 §4 '컴퓨터 상대'
// 〔판 14 · 그룹 게임 잠그기〕 게임 스토어 여덟 · 대기방이 조립(폰)에 닿는 한 자리. 게임 스토어는 그룹 소속을 모른다(의존 방향) — 조립이 채운다.
// 없으면(Windows 조립 · 시험) 판 13 그대로: 컴퓨터 상대를 막지 않고, 서버 거절은 이름 없는 한 줄.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText

interface GameBlockHook {
    /** 지금 아는 그 게임의 막힘 까닭("○○ 그룹이 막아 둔 게임이에요") — 하던 판과 상관없는 날값. 막히지 않았거나 스위치가 꺼졌으면 null. */
    fun reason(key: String): String?

    /** 서버가 `game_blocked` 로 거절했다(§5 — 화면이 옛 값을 보고 있었다) → 막힘을 곧바로 다시 읽는다. */
    fun serverRefused()
}

/**
 * 스토어의 안내 한 줄 문(setNotice)이 부른다: 서버 거절 글([GameBlockText.blockedFallback])이면 막힘을 다시 읽게 하고, 아는 까닭(그룹 이름)으로 바꾼다.
 * 그 밖의 글은 그대로. 이름을 아직 모르면(처음 막힘 — 다시 읽기 전) 이름 없는 한 줄이 남는다.
 */
fun GameBlockHook?.resolveNotice(key: String, text: String?): String? {
    if (text != GameBlockText.blockedFallback) return text
    val hook = this ?: return text
    hook.serverRefused()
    return hook.reason(key) ?: text
}

/** 컴퓨터 상대 · 연습판 가드(서버를 안 거치는 판 — 화면에서 막는다, 인계 §4). 막혔으면 까닭, 아니면 null. */
fun GameBlockHook?.localBlock(key: String): String? = this?.reason(key)
