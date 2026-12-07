// 〔판 13 · 반응 · 가리기 REACTIONS-HIDE-contract §0〕 chat_reactions · team_chat_hide 문 읽기 — chat_group_format 과 같은 규칙
// (이번 실행에 받은 이 계정의 app_bootstrap · group 모드 · boolean true 만).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class ChatReactionsSwitchTest {
    private fun boot(mode: String, extra: String): AppBootstrap =
        SwiftJson.decode(AppBootstrap.serializer(), """{"status":"ok","mode":"$mode","features":{"groups_ui":true,"team_chat":true$extra}}""")

    // 없으면: 운영 스위치를 끈 날(세 기기 새 판 전)에도 안드로이드만 반응 입구 · 가리기 메뉴를 세운다 · 지난 실행 저장본으로 켜진다.
    @Test
    fun onlyThisRunsGroupBootstrapTurnsThemOn() {
        for (value in listOf("", ""","chat_reactions":false""", ""","chat_reactions":"true"""", ""","chat_reactions":1""")) {
            val gate = ServerGate(MemoryPrefs())
            gate.applyBootstrap("a", boot("group", value))
            assertFalse(gate.state.chatReactionsOn, "chat_reactions$value 인데 켜졌다")
            assertFalse(gate.state.teamChatHideOn)
        }
        val on = ServerGate(MemoryPrefs())
        on.applyBootstrap("a", boot("group", ""","chat_reactions":true,"team_chat_hide":true"""))
        assertTrue(on.state.chatReactionsOn)
        assertTrue(on.state.teamChatHideOn)
        assertFalse(on.state.chatGroupFormatOn, "다른 스위치와 섞이지 않는다")

        val legacy = ServerGate(MemoryPrefs())
        legacy.applyBootstrap("a", boot("legacy", ""","chat_reactions":true,"team_chat_hide":true"""))
        assertFalse(legacy.state.chatReactionsOn)
        assertFalse(legacy.state.teamChatHideOn)

        val early = ServerGate(MemoryPrefs())
        early.applyRelease(
            SwiftJson.decode(
                ClientReleaseResponse.serializer(),
                """{"status":"ok","mode":"group","features":{"groups_ui":true,"team_chat":true,"chat_reactions":true,"team_chat_hide":true}}""",
            ),
        )
        early.useAccount("a")
        assertFalse(early.state.chatReactionsOn, "app_bootstrap 받기 전")
        assertFalse(early.state.teamChatHideOn)
    }
}
