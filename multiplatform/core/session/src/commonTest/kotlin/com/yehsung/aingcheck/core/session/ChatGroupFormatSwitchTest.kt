// 〔판 13 · 대표 #d_CJxxRfAyalfw "세 기기 새 판이 다 나온 날 한꺼번에 켜기" · 계약 MARKDOWN-SWITCH §2 · §4〕 그룹 대화방 굵게 · 제목 스위치 읽기.
// 참이 되는 때: 이번 실행에 받은 이 계정의 app_bootstrap 이 group 모드이고 features.chat_group_format 이 boolean true. 그 밖은 모두 꺼짐.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ChatGroupFormatSwitchTest {
    private fun boot(mode: String, format: String?): AppBootstrap {
        val features = buildString {
            append("""{"groups_ui":true,"team_chat":true""")
            if (format != null) append(""","chat_group_format":$format""")
            append("}")
        }
        return SwiftJson.decode(AppBootstrap.serializer(), """{"status":"ok","mode":"$mode","features":$features}""")
    }

    // 없으면(판 13 첫 커밋 — 스위치 없음): 서버가 끈 채여도 안드로이드만 굵게 · 제목을 그린다.
    @Test
    fun onlyABooleanTrueFromThisRunTurnsItOn() {
        // 키 없음(칸 넣기 전 · 옛 서버) · false · boolean 아님 → 꺼짐.
        for (value in listOf(null, "false", "\"true\"", "1", "null")) {
            val gate = ServerGate(MemoryPrefs())
            gate.applyBootstrap("a", boot("group", value))
            assertTrue(gate.chatOpen, "대화방 문은 열려 있어야 한다($value)")
            assertFalse(gate.state.chatGroupFormatOn, "chat_group_format=$value 인데 켜졌다")
        }
        val gate = ServerGate(MemoryPrefs())
        gate.applyBootstrap("a", boot("group", "true"))
        assertTrue(gate.state.chatGroupFormatOn)
        assertEquals("""true""", gate.state.bootstrap?.features?.toJson()?.get("chat_group_format").toString(), "저장본에도 같은 칸 이름으로 남는다")

        // 옛(legacy) 모드면 늘 거짓.
        val legacy = ServerGate(MemoryPrefs())
        legacy.applyBootstrap("a", boot("legacy", "true"))
        assertFalse(legacy.state.chatGroupFormatOn)
    }

    @Test
    fun neverFromDiskOrBeforeSignInButKeptAcrossALaterFailure() {
        val prefs = MemoryPrefs()
        val gate = ServerGate(prefs)
        // 받기 전(로그인 전 · 첫 app_bootstrap 실패) — client_release 에 같은 칸이 있어도 꺼짐.
        gate.applyRelease(SwiftJson.decode(ClientReleaseResponse.serializer(), """{"status":"ok","mode":"group","features":{"groups_ui":true,"team_chat":true,"chat_group_format":true}}"""))
        assertFalse(gate.state.chatGroupFormatOn, "로그인 전 · app_bootstrap 받기 전에 켜졌다")
        gate.useAccount("a")
        assertFalse(gate.state.chatGroupFormatOn)

        gate.applyBootstrap("a", boot("group", "true"))
        assertTrue(gate.state.chatGroupFormatOn)
        // 뒤 읽기가 실패하면 ServerGate 는 아무것도 바꾸지 않는다 → 켬 유지(같은 실행 안).
        assertTrue(gate.state.chatGroupFormatOn)

        // 앱을 다시 시작 — 지난 실행 저장본(켬)은 쓰지 않는다. 다시 읽기 전까지 꺼짐(§2-2 · §4-5).
        val restarted = ServerGate(prefs)
        restarted.useAccount("a")
        assertTrue(restarted.groupsOpen, "그룹 화면 문은 저장본으로 연다(예전 그대로)")
        assertFalse(restarted.state.chatGroupFormatOn, "지난 실행 저장본으로 굵게를 켰다")
        assertNull(restarted.state.freshBootstrap)

        // 서버가 다시 끄면 다음 성공에서 꺼진다(되돌리기 §5).
        restarted.applyBootstrap("a", boot("group", "true"))
        assertTrue(restarted.state.chatGroupFormatOn)
        restarted.applyBootstrap("a", boot("group", "false"))
        assertFalse(restarted.state.chatGroupFormatOn)

        // 로그아웃 · 다른 계정.
        restarted.applyBootstrap("a", boot("group", "true"))
        restarted.useAccount("b")
        assertFalse(restarted.state.chatGroupFormatOn, "다른 계정에 앞 계정의 '켬'이 남았다")
        restarted.applyBootstrap("a", boot("group", "true"))
        restarted.signedOut()
        assertFalse(restarted.state.chatGroupFormatOn)
        assertFalse(ServerGateState().chatGroupFormatOn)
    }
}
