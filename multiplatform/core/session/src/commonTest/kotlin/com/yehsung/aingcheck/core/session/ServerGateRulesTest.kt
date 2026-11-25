// 계약: server-contract.md §0-2·§3-1 · checkcore-group-layer.md §1-2·§2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.net.UpdateRequiredLatch
import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.app.UpdateBlock
import com.yehsung.aingcheck.core.session.app.UpdateBlockReason
import com.yehsung.aingcheck.core.session.app.UpdateGate
import com.yehsung.aingcheck.core.session.app.UpdateGateDecision
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.models.Suspension
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 막기 판정 표(§2-3 ①~④ · 막지 않는 줄)와 문 판정(§1-2 — 모르는 모드 = legacy, 없는 키 = 꺼짐)을 순수 함수로 잰다. */
class ServerGateRulesTest {
    private val latch = UpdateRequiredLatch.Snapshot("거절 문구", SwiftDate(0.0))
    private fun release(status: String = "ok", min: Long? = null) = ClientReleaseResponse(status = status, platform = "android", minBuild = min)
    private fun boot(min: Long?) = AppBootstrap(release = AppBootstrap.Release(minBuild = min))

    @Test
    fun updateGateDecisionTable() {
        val open = UpdateGateDecision.Open
        // ① 걸쇠 — 빌드를 몰라도 막는다. 아는 최소 빌드 중 내 빌드보다 큰 것만 줄에 보인다.
        assertEquals(UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.serverRefused, null, "거절 문구")), UpdateGate.decide(null, null, null, latch))
        assertEquals(UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.serverRefused, null, "거절 문구")), UpdateGate.decide(10, release(min = 10), null, latch))
        assertEquals(UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.serverRefused, 12, "거절 문구")), UpdateGate.decide(10, release(min = 11), boot(12), latch))
        // ② 빌드 모름 — 판 비교로는 막지 않는다.
        assertEquals(open, UpdateGate.decide(null, release(min = 99), boot(99), null))
        // ③ client_release ok ∧ min > build.
        assertEquals(UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.belowMinimumBuild, 11)), UpdateGate.decide(10, release(min = 11), null, null))
        assertEquals(open, UpdateGate.decide(10, release(min = 10), null, null), "같으면 통과")
        assertEquals(open, UpdateGate.decide(10, release(status = "unknown_platform", min = 99), null, null), "ok 가 아니면 min 이 실려도 막지 않는다")
        // ④ app_bootstrap.release.min_build > build.
        assertEquals(UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.belowMinimumBuild, 11)), UpdateGate.decide(10, release(min = 1), boot(11), null))
        // 막지 않는 줄: 응답 없음 · 함수 없음(legacyFallback) · 칸 없음.
        assertEquals(open, UpdateGate.decide(10, null, null, null))
        assertEquals(open, UpdateGate.decide(10, null, AppBootstrap.legacyFallback, null))
        assertEquals(open, UpdateGate.decide(10, release(min = null), AppBootstrap(), null))
    }

    @Test
    fun contractAheadOnlyAboveOne() {
        assertFalse(UpdateGate.contractAhead(null, null))
        assertFalse(UpdateGate.contractAhead(ClientReleaseResponse(contract = 1), null))
        assertTrue(UpdateGate.contractAhead(ClientReleaseResponse(contract = 2), null))
        assertTrue(UpdateGate.contractAhead(null, AppBootstrap(contract = 2)))
    }

    @Test
    fun groupGatesUnknownIsLegacyMissingKeysAreOff() {
        assertEquals(GroupGates("legacy", false, false, false, false, false, false, false), GroupGates.legacyFallback)
        assertEquals("legacy", GroupGates.from("groups_v2", AppBootstrap.Features(groupsUi = true)).mode, "모르는 모드 = legacy")
        val g = GroupGates.from("group", AppBootstrap.Features(groupsUi = true))
        assertTrue(g.isGroupMode)
        assertTrue(g.groupsUI)
        assertFalse(g.teamChat, "없는 키 = 꺼짐")
        assertTrue(g.personWorkKeys, "person_work 칸이 없으면 group 모드일 때 사람 키")
        assertFalse(GroupGates.from("group", AppBootstrap.Features(personWork = false)).personWorkKeys)
        assertFalse(GroupGates.from("legacy", null).personWorkKeys)
        assertTrue(GroupGates.from("legacy", AppBootstrap.Features(personWork = true, avatarFolder = true)).avatarFolder, "◇41 문은 모드와 무관")
        assertFalse(GroupGates.from("group", AppBootstrap.Features()).avatarFolder, "avatar_folder 없음 = 지금 경로")
    }

    @Test
    fun stateDerivesDoorsFromModeAndFeatures() {
        val legacyRelease = ClientReleaseResponse(status = "ok", mode = "legacy", gate = "probe", features = AppBootstrap.Features(socialLogin = true))
        val signedOut = ServerGateState(release = legacyRelease)
        assertEquals("legacy", signedOut.mode)
        assertEquals("off", signedOut.gate, "probe = off(◇42)")
        assertTrue(signedOut.socialLoginOpen, "로그인 전 소셜 단추는 client_release.features 쪽 칸(◇42)")
        assertFalse(signedOut.groupsOpen)
        // 최상위 social_login 은 features 칸이 없을 때만 읽는 예비.
        assertTrue(ServerGateState(release = ClientReleaseResponse(socialLogin = true)).socialLoginOpen)
        assertFalse(ServerGateState(release = ClientReleaseResponse(socialLogin = true, features = AppBootstrap.Features(socialLogin = false))).socialLoginOpen)

        val features = AppBootstrap.Features(groupsUi = true, teamChat = true, globalRank = false, stakeFree = true)
        // groups_ui 가 열려도 legacy 면 그룹 화면은 닫힌다(켜는 날까지).
        val legacyOpenFlag = ServerGateState(release = legacyRelease, bootstrap = AppBootstrap(mode = "legacy", features = features), accountID = "u")
        assertFalse(legacyOpenFlag.groupsOpen)
        assertFalse(legacyOpenFlag.chatOpen)

        val group = ServerGateState(
            release = legacyRelease,
            bootstrap = AppBootstrap(mode = "group", gate = "block", serverBundle = 2, features = features, me = AppBootstrap.Me(suspended = Suspension(null, "spam"))),
            accountID = "u",
        )
        assertEquals("group", group.mode, "로그인 뒤에는 app_bootstrap.mode 가 이긴다(숨김 계정)")
        assertTrue(group.groupsOpen)
        assertTrue(group.chatOpen)
        assertFalse(group.globalRankOpen)
        assertTrue(group.stakeFreeOpen)
        assertEquals(Suspension(null, "spam"), group.suspended)
        assertEquals("block", group.gate, "로그인 뒤에는 app_bootstrap 값이 이긴다(◇42)")
        assertEquals(2L, group.serverBundle)
        assertFalse(group.socialLoginOpen, "로그인 뒤 문은 app_bootstrap.features(social_login 없음 = 꺼짐)")
        assertNull(group.freshBootstrap, "저장본(이번 실행에 받지 않음)은 막기 판정에 쓰지 않는다")

        // 로그인했는데 아직 bootstrap 을 못 받았으면 일반 쪽 모드(client_release)로 — 문(features)은 닫힌 채.
        val pending = ServerGateState(release = ClientReleaseResponse(mode = "group"), accountID = "u")
        assertEquals("group", pending.mode)
        assertFalse(pending.groupsOpen)
    }

    @Test
    fun cachedBootstrapIsPerAccount() {
        val prefs = MemoryPrefs()
        val gate = ServerGate(prefs)
        gate.applyBootstrap("a", AppBootstrap(mode = "group", features = AppBootstrap.Features(groupsUi = true)))
        assertTrue(gate.groupsOpen)
        assertTrue(gate.state.bootstrapIsFresh)
        val next = ServerGate(prefs)
        next.useAccount("b")
        assertEquals("legacy", next.mode, "다른 계정은 저장본을 쓰지 않는다")
        val same = ServerGate(prefs)
        same.useAccount("a")
        assertEquals("group", same.mode)
        assertFalse(same.state.bootstrapIsFresh)
        same.signedOut()
        assertEquals("legacy", same.mode)
        prefs.values[ServerGate.STORE_KEY] = "깨진 글자"
        val broken = ServerGate(prefs)
        broken.useAccount("a")
        assertEquals("legacy", broken.mode, "깨진 저장본 = 모름")
    }

    /** 정지 칸이 계정별 저장본을 왕복한다(계약 층 Suspension 의 쓰기 길) — 무기한(until null)과 기한 있는 정지 둘 다, 저장 글자 꼴도 그대로 읽는다. */
    @Test
    fun cachedSuspensionRoundTrips() {
        val prefs = MemoryPrefs()
        val gate = ServerGate(prefs)
        val forever = Suspension(until = null, reason = "spam")
        gate.applyBootstrap("a", AppBootstrap(mode = "group", me = AppBootstrap.Me(suspended = forever)))
        assertEquals(
            """{"user_id":"a","bootstrap":{"mode":"group","me":{"suspended":{"reason":"spam"}}}}""",
            prefs.values[ServerGate.STORE_KEY],
            "값이 있는 칸만 싣는다",
        )
        val reloaded = ServerGate(prefs)
        reloaded.useAccount("a")
        assertEquals(forever, reloaded.state.suspended)
        assertFalse(reloaded.state.bootstrapIsFresh)

        prefs.values[ServerGate.STORE_KEY] =
            """{"user_id":"a","bootstrap":{"mode":"group","me":{"suspended":{"until":"2026-12-08T00:00:00+00:00","reason":"spam"}}}}"""
        val dated = ServerGate(prefs)
        dated.useAccount("a")
        assertEquals(Suspension("2026-12-08T00:00:00+00:00", "spam"), dated.state.suspended)
        assertEquals("group", dated.mode)
    }
}
