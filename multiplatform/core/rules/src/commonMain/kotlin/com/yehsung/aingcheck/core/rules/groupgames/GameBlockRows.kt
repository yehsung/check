// 그룹 설정 '막은 게임'에 설 줄 — 이 앱에 없는 게임도 이미 막아 둔 그룹에서는 풀 수 있어야 한다(두 폰 같은 규칙).
package com.yehsung.aingcheck.core.rules.groupgames

/**
 * 이 앱에서 함께 할 판이 없는 게임은 **저장된 값이 이미 막아 둔 때만** 줄 · 이름 · 개수가 선다. 풀어서 저장하면 사라지고, 새로 막는 줄은 없다.
 * 게임 고르기 칸 · 신청 · 가입 전 한 줄은 그대로 [GamesTakedown] 이 숨긴다.
 */
object GameBlockRows {
    /** 이미 막아 둔 때만 줄이 서는 게임인가. */
    fun onlyWhenBlocked(key: String): Boolean = GamesTakedown.hides(key)

    /** 줄 이름 — 이 앱에 없는 게임의 이름은 여기에만 있다. 모르는 키는 null. */
    fun name(key: String): String? = GameBlockKeys.name(key) ?: when (key) {
        GameBlockKeys.bumpSoccer -> "박치기 축구"
        else -> null
    }

    /** 고르는 줄(키 · 이름, 정해진 차례). [saved] = 서버에 저장된 값 — 고르는 중인 값이 아니라서, 체크를 빼도 저장하기 전에는 줄이 그대로 있다. */
    fun rows(saved: List<String>): List<Pair<String, String>> =
        GameBlockKeys.ordered.map { it.first }.filter { !onlyWhenBlocked(it) || it in saved }.mapNotNull { key -> name(key)?.let { key to it } }
}
