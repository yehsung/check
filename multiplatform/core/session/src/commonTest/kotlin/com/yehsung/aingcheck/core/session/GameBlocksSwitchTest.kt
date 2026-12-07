// 〔판 14 · 그룹 게임 잠그기 CONTRACT-GGL §1〕 team_game_blocks 문 읽기 — chat_reactions 와 같은 규칙
// (이번 실행에 받은 이 계정의 app_bootstrap · group 모드 · boolean true 만).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class GameBlocksSwitchTest {
    private fun boot(mode: String, extra: String): AppBootstrap =
        SwiftJson.decode(AppBootstrap.serializer(), """{"status":"ok","mode":"$mode","features":{"groups_ui":true,"team_chat":true$extra}}""")

    // 없으면: 켜는 날(세 기기 새 판이 다 나온 날) 전에도 안드로이드만 자물쇠 · '막은 게임' 칸을 세운다 · 저장본으로 켜진다.
    @Test
    fun onlyThisRunsGroupBootstrapTurnsItOn() {
        for (value in listOf("", ""","team_game_blocks":false""", ""","team_game_blocks":"true"""", ""","team_game_blocks":1""")) {
            val gate = ServerGate(MemoryPrefs())
            gate.applyBootstrap("a", boot("group", value))
            assertFalse(gate.state.teamGameBlocksOn, "team_game_blocks$value 인데 켜졌다")
        }
        val on = ServerGate(MemoryPrefs())
        on.applyBootstrap("a", boot("group", ""","team_game_blocks":true"""))
        assertTrue(on.state.teamGameBlocksOn)
        assertFalse(on.state.teamChatHideOn, "다른 스위치와 섞이지 않는다")

        val legacy = ServerGate(MemoryPrefs())
        legacy.applyBootstrap("a", boot("legacy", ""","team_game_blocks":true"""))
        assertFalse(legacy.state.teamGameBlocksOn)

        val early = ServerGate(MemoryPrefs())
        early.applyRelease(
            SwiftJson.decode(ClientReleaseResponse.serializer(), """{"status":"ok","mode":"group","features":{"groups_ui":true,"team_game_blocks":true}}"""),
        )
        early.useAccount("a")
        assertFalse(early.state.teamGameBlocksOn, "app_bootstrap 받기 전")
    }
}
