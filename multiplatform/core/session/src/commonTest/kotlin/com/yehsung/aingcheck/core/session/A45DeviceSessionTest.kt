// 〔판 14 · A45〕 계약 A45-signed-in-devices-contract.md '앱 몫 2 · 4 · 6' — 세션 층.
//  · 등록 `unauthorized` + reason(device_removed · session_ended) → 보통 로그아웃 길(unregister_device → logout?scope=local) + 로그인 화면 한 줄.
//  · reason 이 없거나 모르는 값이면 지금처럼 조용히(옛 판과 같은 갈래).
//  · 등록 `ok` 뒤 device_describe — 값이 바뀌었을 때만. 못 얻은 칸은 키째 빠진다(서버 기본값 null). session_ended 면 로그아웃.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.auth
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.DeviceDescription
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class A45DeviceSessionTest {
    private fun routes(
        register: (RecordedRequest) -> Reply = { registerOK },
        describe: (RecordedRequest) -> Reply = { Reply.Json("""{"status":"ok","device_name":"x","device_model":"y","os_version":"z"}""") },
    ): (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> register(r)
            r.rpcName == "device_describe" -> describe(r)
            r.rpcName == "unregister_device" -> SessionFixtures.unregistered
            r.path == "/rest/v1/memberships" -> membershipOK
            r.path == "/auth/v1/token" -> auth("access-1", "r1")
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            else -> null
        }
    }

    private fun bodyOf(r: RecordedRequest): JsonObject = SwiftJson.parse(r.bodyText) as JsonObject
    private fun named(h: SessionHarness, name: String) = h.server.requests.filter { it.rpcName == name }

    private suspend fun TestScope.signedInViaForm(h: SessionHarness) {
        h.store.signIn("a@b.co", "pw")
        advanceUntilIdle()
    }

    private fun unauthorized(reason: String?): Reply =
        Reply.Json(if (reason == null) """{"status":"unauthorized"}""" else """{"status":"unauthorized","reason":"$reason"}""")

    /** 다른 기기에서 이 기기를 뺐다 → 보통 로그아웃 길(장부 — unregister_device → logout) · "다른 기기에서 이 기기를 뺐어요". */
    @Test
    fun registerDeviceRemovedSignsOutThroughTheLedger() = runTest {
        var removed = false
        val h = SessionHarness(this, route = routes(register = { if (removed) unauthorized("device_removed") else registerOK }))
        signedInViaForm(h)
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        removed = true
        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase, "로그아웃")
        assertEquals(SessionText.deviceRemovedElsewhere, h.store.notice)
        // 포그라운드는 서버 문(app_bootstrap)도 다시 묻는다 — 기기 · 로그아웃 요청만 본다.
        val tail = h.server.requests.map { it.rpcName?.let { n -> "rpc/$n" } ?: it.path }
            .filter { it in setOf("rpc/register_device_fcm", "rpc/unregister_device", "/auth/v1/logout") }.takeLast(3)
        assertEquals(listOf("rpc/register_device_fcm", "rpc/unregister_device", "/auth/v1/logout"), tail, "등록 거절 → 보통 로그아웃 장부(줄 지우기 → 서버 로그아웃)")
        assertTrue(!h.store.hasPendingSignOutCleanup, "장부가 갚아졌다")
        h.assertClean()
    }

    /** 이 로그인이 이미 끝났다(session_ended) → 같은 길 · "로그인이 끝났어요. 다시 로그인해 주세요." */
    @Test
    fun registerSessionEndedSignsOutWithItsOwnLine() = runTest {
        var ended = false
        val h = SessionHarness(this, route = routes(register = { if (ended) unauthorized("session_ended") else registerOK }))
        signedInViaForm(h)
        ended = true
        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        assertEquals(SessionText.sessionEnded, h.store.notice)
        assertEquals(1, named(h, "unregister_device").size)
        h.assertClean()
    }

    /** 서버가 '끝났다'고 한 응답이 늦게 와도, 그 사이 로그아웃 → 다시 로그인했으면(세대가 바뀜) 새 로그인을 끝내지 않는다. */
    @Test
    fun lateServerEndDoesNotEndANewerLogin() = runTest {
        val h = SessionHarness(this, route = routes())
        signedInViaForm(h)
        val oldGeneration = h.store.generation
        h.store.signOut()
        advanceUntilIdle()
        signedInViaForm(h)
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        h.store.endSessionByServer(removedElsewhere = true, expectedGeneration = oldGeneration)
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase, "옛 세대의 응답은 새 로그인을 끝내지 않는다")
        assertNull(h.store.notice)
        // 대조: 지금 세대면 끝낸다.
        h.store.endSessionByServer(removedElsewhere = true, expectedGeneration = h.store.generation)
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        assertEquals(SessionText.deviceRemovedElsewhere, h.store.notice)
    }

    /** reason 이 없거나 모르는 값이면 옛 판과 같다 — 조용히 버리고 로그인 유지(다음 포그라운드가 다시). */
    @Test
    fun unauthorizedWithoutKnownReasonStaysSignedIn() = runTest {
        for (reason in listOf(null, "something_new")) {
            var refuse = false
            val h = SessionHarness(this, route = routes(register = { if (refuse) unauthorized(reason) else registerOK }))
            signedInViaForm(h)
            refuse = true
            advanceTimeBy(3_600_001)
            h.store.appDidBecomeActive()
            advanceUntilIdle()
            assertEquals(SessionPhase.SignedIn, h.store.phase, "reason=$reason → 로그인 유지")
            assertEquals(0, named(h, "unregister_device").size)
        }
    }

    /** 등록 ok 뒤 한 번 — 세 키(못 얻은 칸은 키째 빠짐). 같은 값이면 다시 안 부르고, 바뀌면 다시. */
    @Test
    fun describeAfterRegisterOnlyWhenValuesChange() = runTest {
        val h = SessionHarness(this, route = routes())
        var description = DeviceDescription(name = "  예성의 갤럭시\n", model = "SM-S918N", osVersion = null)
        h.store.deviceDescriber = { description }
        signedInViaForm(h)
        val first = named(h, "device_describe").single()
        assertEquals(setOf("p_installation_id", "p_device_name", "p_device_model"), bodyOf(first).keys, "못 얻은 판은 키째 빠진다(서버 기본 null)")
        assertEquals(SessionFixtures.INSTALLATION, bodyOf(first)["p_installation_id"]!!.jsonPrimitive.content)
        assertEquals("예성의 갤럭시", bodyOf(first)["p_device_name"]!!.jsonPrimitive.content, "앞뒤 공백 · 제어 글자를 걷는다")
        assertEquals("Bearer access-1", first.authorization)
        val order = h.server.requests.mapNotNull { it.rpcName }.filter { it == "register_device_fcm" || it == "device_describe" }
        assertEquals(listOf("register_device_fcm", "device_describe"), order, "등록 ok 뒤에")

        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, named(h, "register_device_fcm").size)
        assertEquals(1, named(h, "device_describe").size, "같은 값이면 다시 안 보낸다")

        description = description.copy(osVersion = "15")
        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, named(h, "device_describe").size, "값이 바뀌면 다시")
        assertEquals("15", bodyOf(named(h, "device_describe").last())["p_os_version"]!!.jsonPrimitive.content)
        h.assertClean()
    }

    /** describer 가 없으면(윈도우 · 시험 기본) 부르지 않는다. not_found 면 서명을 안 남겨 다음 등록 뒤 다시. */
    @Test
    fun describeSkippedWithoutDescriberAndRetriedAfterNotFound() = runTest {
        val none = SessionHarness(this, route = routes())
        signedInViaForm(none)
        assertEquals(0, named(none, "device_describe").size)

        var notFound = true
        val h = SessionHarness(this, route = routes(describe = {
            if (notFound) Reply.Json("""{"status":"not_found"}""") else Reply.Json("""{"status":"ok"}""")
        }))
        h.store.deviceDescriber = { DeviceDescription("폰", "Pixel 9", "16") }
        signedInViaForm(h)
        assertEquals(1, named(h, "device_describe").size)
        notFound = false
        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, named(h, "device_describe").size, "not_found 면 다음 등록 뒤 다시")
        advanceTimeBy(3_600_001)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, named(h, "device_describe").size, "ok 뒤로는 같은 값이면 안 보낸다")
    }

    /** 이름 적기가 session_ended → 보통 로그아웃 길. */
    @Test
    fun describeSessionEndedSignsOut() = runTest {
        val h = SessionHarness(this, route = routes(describe = { Reply.Json("""{"status":"session_ended"}""") }))
        h.store.deviceDescriber = { DeviceDescription(null, "Pixel 9", "16") }
        signedInViaForm(h)
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        assertEquals(SessionText.sessionEnded, h.store.notice)
        assertEquals(1, named(h, "unregister_device").size)
        assertNull(h.store.session)
        h.assertClean()
    }
}
