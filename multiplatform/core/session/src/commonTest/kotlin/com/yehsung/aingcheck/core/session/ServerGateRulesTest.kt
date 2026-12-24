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

    // 〔판 13 · 그룹 사진〕 없으면: 스위치가 꺼진 서버에서도 사진 칸 · 고르기가 서서 그룹장이 not_enabled 오류를 본다(#d_7oTkpPLM8cQ6).
    @Test
    fun teamPhotoGateNeedsTheSwitchAndTheGroupDoor() {
        assertTrue(GroupGates.from("group", AppBootstrap.Features(groupsUi = true, teamPhoto = true)).teamPhoto)
        assertFalse(GroupGates.from("group", AppBootstrap.Features(groupsUi = true, teamPhoto = false)).teamPhoto)
        assertFalse(GroupGates.from("group", AppBootstrap.Features(groupsUi = true)).teamPhoto, "칸 없음 = 꺼짐")
        assertFalse(GroupGates.from("group", null).teamPhoto)
        assertFalse(GroupGates.legacyFallback.teamPhoto)
        val on = ServerGateState(bootstrap = AppBootstrap(mode = "group", features = AppBootstrap.Features(groupsUi = true, teamPhoto = true)), accountID = "u")
        assertTrue(on.teamPhotoOpen, "기준선: 그룹 문 + 사진 스위치")
        val groupsClosed = ServerGateState(bootstrap = AppBootstrap(mode = "group", features = AppBootstrap.Features(groupsUi = false, teamPhoto = true)), accountID = "u")
        assertFalse(groupsClosed.teamPhotoOpen, "그룹 문이 닫히면 사진 스위치가 켜져도 닫힘")
        val legacy = ServerGateState(bootstrap = AppBootstrap(mode = "legacy", features = AppBootstrap.Features(groupsUi = true, teamPhoto = true)), accountID = "u")
        assertFalse(legacy.teamPhotoOpen, "legacy 는 그룹 화면이 없다")
    }

    // 〔판 13 · 아이폰 1.0.24 · 맥 0.4.4 맞춤〕 없으면: 서버가 사진 함수를 닫아도(`not_enabled`) 다음 부트까지 그룹장이 누를 때마다 같은 실패를 본다 —
    // 또는 닫힌 값이 다음 계정 · 다음 로그인에 새서 켜진 서버에서도 입구가 안 선다.
    @Test
    fun serverClosedPhotoDoorLastsThisLoginOnly() {
        val photoOn = AppBootstrap(mode = "group", features = AppBootstrap.Features(groupsUi = true, teamPhoto = true))
        val gate = ServerGate(MemoryPrefs())
        gate.applyBootstrap("u", photoOn)
        assertTrue(gate.teamPhotoOpen, "기준선: 켜짐")
        gate.closeTeamPhoto()
        assertFalse(gate.teamPhotoOpen, "서버가 닫았다 — 이번 로그인 동안 닫힘")
        assertTrue(gate.groupsOpen, "그룹 문은 그대로(사진 입구만)")
        gate.applyBootstrap("u", photoOn)
        assertFalse(gate.teamPhotoOpen, "새 부트스트랩이 다시 켜짐을 줘도 이번 로그인 동안은 닫힘")
        gate.useAccount("u")
        assertFalse(gate.teamPhotoOpen, "같은 계정 다시 쥠 = 그대로")
        gate.useAccount("v")
        gate.applyBootstrap("v", photoOn)
        assertTrue(gate.teamPhotoOpen, "다른 계정은 닫힘을 물려받지 않는다")
        gate.closeTeamPhoto()
        gate.signedOut()
        assertFalse(gate.state.teamPhotoServerClosed, "로그아웃이 닫힘을 지운다(다음 로그인 길이 어느 쪽이든)")
        gate.useAccount("v")
        gate.applyBootstrap("v", photoOn)
        assertTrue(gate.teamPhotoOpen, "로그아웃 뒤 다시 로그인하면 다시 연다")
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

    /** 〔판 20 · 대표 #d_uDZi9Cee5swo〕 두 단추를 숨기는 것은 서버가 '닫힘'이라고 **분명히 답했을 때만** — 답이 없거나 칸이 없으면 닫힘이 아니다. */
    @Test
    fun socialLoginIsClosedOnlyWhenTheServerSaysSo() {
        assertFalse(ServerGateState().socialLoginClosed, "답 없음")
        assertFalse(ServerGateState(release = ClientReleaseResponse(status = "ok")).socialLoginClosed, "칸 없음")
        assertFalse(ServerGateState(release = ClientReleaseResponse(features = AppBootstrap.Features(socialLogin = true))).socialLoginClosed)
        assertTrue(ServerGateState(release = ClientReleaseResponse(features = AppBootstrap.Features(socialLogin = false))).socialLoginClosed)
        assertTrue(ServerGateState(release = ClientReleaseResponse(socialLogin = false)).socialLoginClosed, "features 칸이 없을 때의 예비")
        assertFalse(ServerGateState(release = ClientReleaseResponse(socialLogin = false, features = AppBootstrap.Features(socialLogin = true))).socialLoginClosed)
    }
}
