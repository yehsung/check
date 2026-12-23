// 〔판 16 · 12-18 기능 조사 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기"〕 서버 그대로 · 세 기기 앱만 · 하루 한 번.
// 새 오늘 최고점을 올린 뒤 오늘 순위를 견줘 앞지른 사람이 있을 때만 결과 칸에 한 줄 + [자랑하기] → 정해 둔 한마디를 지금 있는 1:1 메시지로 보낸다.
// 글 · 규칙은 맥(맥 화면 개선) · 아이폰(모바일 개발)과 같다 — .claude/feature-survey-1218/android/HANDOFF-android-13-16-17.md '16번'.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry

/** 결과 칸의 자랑하기 한 줄. [peerID] 는 소문자 사용자 id. */
data class MiniGameBrag(val kind: MiniGameKind, val day: String, val peerID: String, val peerName: String, val state: State, val failure: String? = null) {
    enum class State { ready, sending, sent, failed }
}

object MiniGameBragText {
    /** 결과 칸 한 줄. */
    fun line(name: String): String = "오늘 순위에서 ${name}님을 앞질렀어요"
    const val button = "자랑하기"
    const val sent = "보냈어요"
    const val retry = "다시 보내기"
    /** 보내는 한마디. */
    fun message(kind: MiniGameKind, name: String): String = "[${kind.title}] 오늘 순위에서 ${name}님을 앞질렀어요! 🏆"
}

object MiniGameBragRules {
    /**
     * 앞지른 사람 — 제출 뒤 오늘 순위에서 나보다 아래인 사람 가운데 제출 전에는 나보다 위였던 사람, 그중 지금 가장 높은 사람(= 앞지른 사람 중
     * 가장 높던 사람). 나 · [isExcluded](내가 차단한 사람)는 건너뛴다. 제출 전 순위가 없거나(못 읽음) 앞지른 사람이 없으면 null.
     * 제출 전에 순위표에 없었으면 맨 아래(모두의 아래)였던 것으로 본다.
     */
    fun overtaken(before: List<MiniGameBoardEntry>?, after: List<MiniGameBoardEntry>, me: String, isExcluded: (String) -> Boolean): MiniGameBoardEntry? {
        before ?: return null
        val beforeIndex = before.withIndex().associate { (i, e) -> e.userID.lowercase() to i }
        val myBefore = beforeIndex[me] ?: before.size
        val myAfter = after.indexOfFirst { it.userID.lowercase() == me }
        if (myAfter < 0) return null
        return after.drop(myAfter + 1).firstOrNull { e ->
            val id = e.userID.lowercase()
            val was = beforeIndex[id] ?: return@firstOrNull false
            id != me && was < myBefore && !isExcluded(id)
        }
    }

    /** 하루 한 번 열쇠(내 id + 게임 + KST 날짜). 보내기에 성공했을 때만 쓴다. */
    fun sentKey(me: String, kind: MiniGameKind, day: String): String = "aing.minigame.brag.$me.${kind.rawValue}.$day"
}
