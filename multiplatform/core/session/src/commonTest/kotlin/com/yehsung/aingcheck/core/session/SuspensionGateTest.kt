// 계약: server-contract.md §3 공통 상태값 suspended(group·legacy 모두) · §3-1 app_bootstrap.me.suspended{until, reason} · WBS §1-2 정지 줄 · WP-04
// (Kotlin 전용) 정지 깃발 셋 — 뒤 WP(그룹 입구 · 보내기 입구)가 읽는 값. 제보는 이 깃발과 무관(정지돼도 연다).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.Suspension
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SuspensionGateTest {
    private val suspendedMe = "\"suspended\":{\"until\":\"2026-12-03T05:00:00+00:00\",\"reason\":\"욕설\"}"

    private fun gate(bootstrap: String): ServerGate = ServerGate(MemoryPrefs()).also {
        it.applyBootstrap("u", SwiftJson.decode(AppBootstrap.serializer(), bootstrap))
    }

    @Test
    fun groupSuspendedClosesGroupAndSendEntriesButKeepsGroupScreens() {
        val g = gate(ServerModeFixtures.appBootstrapGroup.replace("\"suspended\":null", suspendedMe))
        assertTrue(g.isSuspended)
        assertEquals(Suspension("2026-12-03T05:00:00+00:00", "욕설"), g.state.suspended)
        assertTrue(g.groupsOpen, "정지돼도 내 그룹 화면은 본다")
        assertFalse(g.groupEntriesOpen, "그룹 입구(만들기 · 들어가기 · 초대)는 끈다")
        assertFalse(g.sendEntriesOpen, "보내기 입구는 끈다")
    }

    /** legacy 에서도 정지는 정지다(계약 §3 — suspended 는 두 모드 모두). 그룹 입구는 legacy 라 어차피 닫혀 있다. */
    @Test
    fun legacySuspendedStillClosesSend() {
        val g = gate(ServerModeFixtures.appBootstrapLegacy.replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":null}"))
        assertTrue(g.isSuspended)
        assertFalse(g.sendEntriesOpen)
        assertFalse(g.groupEntriesOpen)
    }

    @Test
    fun notSuspendedOpensBoth() {
        val g = gate(ServerModeFixtures.appBootstrapGroup)
        assertFalse(g.isSuspended)
        assertNull(g.state.suspended)
        assertTrue(g.groupEntriesOpen)
        assertTrue(g.sendEntriesOpen)
        val signedOut = ServerGate(MemoryPrefs())
        assertFalse(signedOut.isSuspended, "로그아웃 · 받은 적 없음 = 정지 아님")
        assertTrue(signedOut.sendEntriesOpen)
        assertFalse(signedOut.groupEntriesOpen, "legacy 모름 = 그룹 입구 닫힘")
    }
}
