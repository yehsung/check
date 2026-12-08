// 원본: 없음 — 〔판 14 · A45 · #d_hcXXBBWI5Dn7 · 운영 #d_z4QSuTzlzLFN〕 설정 > '로그인한 기기' 스토어(안드로이드가 먼저 — 아이폰 · 맥이 같은 갈래를 옮긴다).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class A45SignedInDevicesStoreTest {
    private val install = "11111111-2222-4333-8444-555555555555"
    private val phone = "a0000000-0000-4000-8000-0000000000a1"
    private val mac = "a0000000-0000-4000-8000-0000000000a2"
    private val tablet = "a0000000-0000-4000-8000-0000000000a3"

    private fun row(id: String, platform: String, current: Boolean, name: String? = null) =
        """{"device_id":"$id","platform":"$platform","device_name":${name?.let { "\"$it\"" } ?: "null"},"device_model":null,"os_version":null,
           "app_version":"1.0.0","app_build":14,"last_seen_at":"2026-09-17T04:00:00+00:00","registered_at":"2026-09-01T00:00:00+00:00",
           "is_current":$current,"push_on":$current,"login":"active"}"""

    private fun list(vararg rows: String) = """{"status":"ok","devices":[${rows.joinToString(",")}]}"""

    private fun harness(scope: TestScope, devices: () -> MeReply, remove: (String) -> MeReply = { MeReply.Json("""{"status":"ok","sign_out":"ended"}""") }) =
        MeHarness(scope) { r ->
            when (r.rpcName) {
                "my_devices" -> devices()
                "device_remove" -> remove(r.bodyText)
                // 설정을 열면 함께 부르는 셋(이 시험은 보지 않는다).
                "my_team_invite_code" -> MeReply.Json("""[{"invite_code":"ABCD1234"}]""")
                else -> if (r.path == "/rest/v1/profiles") MeReply.Json("""[{"token_usage_public":true,"token_usage_collect":true,"minigame_public":true}]""") else null
            }
        }

    /** 설정을 열면 my_devices(이 기기 설치 id) 한 번 → 메뉴가 서고 개수가 보인다. 받기 전에는 메뉴가 없다. */
    @Test
    fun settingsLoadsListAndShowsMenuWithCount() = runTest {
        val h = harness(this, { MeReply.Json(list(row(mac, "macos", false), row(phone, "android", true, "내 폰"))) })
        h.signIn()
        assertFalse(h.store.showsSignedInDevicesMenu, "받기 전엔 숨김")
        h.store.settingsDidAppear()
        advanceUntilIdle()
        assertEquals(listOf("""{"p_installation_id":"$install"}"""), h.server.bodies("my_devices"))
        assertTrue(h.store.showsSignedInDevicesMenu)
        assertEquals("2대", h.store.signedInDeviceCountText)
        assertEquals(listOf(phone, mac), h.store.orderedSignedInDevices.map { it.deviceID }, "이 기기가 맨 앞")
        h.assertClean()
    }

    /** 되돌린 서버(404 · PGRST202)면 메뉴를 숨긴다. 망 실패는 처음이면 숨김, 받은 뒤면 목록을 둔다. */
    @Test
    fun missingServerHidesMenuAndFailureKeepsHeldList() = runTest {
        val missing = harness(this, { MeReply.missingFunction })
        missing.signIn()
        missing.store.settingsDidAppear()
        advanceUntilIdle()
        assertFalse(missing.store.showsSignedInDevicesMenu)
        assertTrue(missing.store.signedInDevicesMissing)

        var down = false
        val h = harness(this, { if (down) MeReply.serverDown else MeReply.Json(list(row(phone, "android", true))) })
        h.signIn()
        h.store.settingsDidAppear()
        advanceUntilIdle()
        assertTrue(h.store.showsSignedInDevicesMenu)
        down = true
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        assertTrue(h.store.showsSignedInDevicesMenu, "받은 목록은 둔다")
        assertTrue(h.store.signedInDevicesLoadFailed)
        assertEquals(1, h.store.signedInDevices!!.size)
    }

    /** 빼기 ok(ended) → 그 줄을 걷고 안내 · 목록 다시 읽기. 본문은 줄 id + 이 기기 설치 id. */
    @Test
    fun removeOkDropsRowShowsLineAndReloads() = runTest {
        var rows = listOf(row(phone, "android", true), row(mac, "macos", false), row(tablet, "ios", false))
        val h = harness(this, { MeReply.Json(list(*rows.toTypedArray())) }, remove = { MeReply.Json("""{"status":"ok","device_id":"$mac","push_stopped":true,"sign_out":"ended"}""") })
        h.signIn()
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        rows = listOf(row(phone, "android", true), row(tablet, "ios", false))
        h.store.removeSignedInDevice(mac)
        advanceUntilIdle()
        assertEquals(listOf("""{"p_device_id":"$mac","p_installation_id":"$install"}"""), h.server.bodies("device_remove"))
        assertEquals(listOf(phone, tablet), h.store.orderedSignedInDevices.map { it.deviceID })
        assertEquals(SignedInDevicesNotice(SignedInDeviceText.removedEnded, isError = false), h.store.signedInDevicesNotice)
        assertEquals(2, h.server.count("my_devices"), "빼고 나서 다시 읽는다")
        assertNull(h.store.signedInDeviceRemoving)
        h.assertClean()
    }

    /** 빼기 ok 면 다시 읽기를 기다리지 않고 그 줄을 바로 걷는다(다시 읽기가 늦어도 뺀 기기가 화면에 남지 않는다). */
    @Test
    fun removedRowGoesBeforeTheReloadAnswers() = runTest {
        var reloadGate: CompletableDeferred<Unit>? = null
        val rows = list(row(phone, "android", true), row(mac, "macos", false))
        val h = harness(this, { reloadGate?.let { MeReply.Gate(it, MeReply.Json(list(row(phone, "android", true)))) } ?: MeReply.Json(rows) })
        h.signIn()
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        assertEquals(listOf(phone, mac), h.store.orderedSignedInDevices.map { it.deviceID })
        val gate = CompletableDeferred<Unit>()
        reloadGate = gate
        // 문이 닫힌 동안 가상 시계를 넘기지 않는다(runCurrent — 넘기면 HTTP 상한이 먼저 터진다).
        h.store.removeSignedInDevice(mac)
        runCurrent()
        assertEquals(2, h.server.count("my_devices"), "다시 읽기는 나갔고 아직 답이 없다")
        assertEquals(listOf(phone), h.store.orderedSignedInDevices.map { it.deviceID }, "뺀 줄은 바로 사라진다")
        gate.complete(Unit)
        runCurrent()
        advanceUntilIdle()
        assertEquals(listOf(phone), h.store.orderedSignedInDevices.map { it.deviceID })
        h.assertClean()
    }

    /** sign_out 값마다 안내가 다르다 — 모르는 값은 on_next_open 처럼. */
    @Test
    fun signOutValuesPickTheirLines() = runTest {
        for ((raw, expected) in listOf(
            "already" to SignedInDeviceText.removedAlready,
            "on_next_open" to SignedInDeviceText.removedOnNextOpen,
            "brand_new" to SignedInDeviceText.removedOnNextOpen,
        )) {
            val h = harness(this, { MeReply.Json(list(row(phone, "android", true), row(mac, "macos", false))) }, remove = {
                MeReply.Json("""{"status":"ok","sign_out":"$raw"}""")
            })
            h.signIn()
            h.store.signedInDevicesDidAppear()
            advanceUntilIdle()
            h.store.removeSignedInDevice(mac)
            advanceUntilIdle()
            assertEquals(expected, h.store.signedInDevicesNotice?.text, raw)
        }
    }

    /** not_found → 안내 · 다시 읽기. 망 실패 · invalid → 빨간 안내 · 줄은 그대로. */
    @Test
    fun notFoundReloadsAndFailureKeepsRow() = runTest {
        var reply: MeReply = MeReply.Json("""{"status":"not_found"}""")
        val h = harness(this, { MeReply.Json(list(row(phone, "android", true), row(mac, "macos", false))) }, remove = { reply })
        h.signIn()
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        h.store.removeSignedInDevice(mac)
        advanceUntilIdle()
        assertEquals(SignedInDevicesNotice(SignedInDeviceText.notFound, isError = false), h.store.signedInDevicesNotice)
        assertEquals(2, h.server.count("my_devices"))

        for (failure in listOf(MeReply.serverDown, MeReply.Json("""{"status":"invalid"}"""), MeReply.Offline)) {
            reply = failure
            h.store.removeSignedInDevice(mac)
            advanceUntilIdle()
            assertEquals(SignedInDevicesNotice(SignedInDeviceText.removeFailed, isError = true), h.store.signedInDevicesNotice, "$failure")
            assertTrue(h.store.signedInDevices!!.any { it.deviceID == mac }, "실패면 줄을 그대로 둔다")
        }
    }

    /** 빼는 중엔 두 번째 빼기를 받지 않는다(한 번에 하나). */
    @Test
    fun oneRemovalAtATime() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = harness(this, { MeReply.Json(list(row(phone, "android", true), row(mac, "macos", false), row(tablet, "ios", false))) }, remove = {
            MeReply.Gate(gate, MeReply.Json("""{"status":"ok","sign_out":"ended"}"""))
        })
        h.signIn()
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        // 문이 닫힌 동안 가상 시계를 넘기지 않는다(runCurrent — 넘기면 HTTP 상한이 먼저 터진다).
        h.store.removeSignedInDevice(mac)
        runCurrent()
        assertEquals(mac, h.store.signedInDeviceRemoving)
        h.store.removeSignedInDevice(tablet)
        runCurrent()
        assertEquals(1, h.server.count("device_remove"))
        gate.complete(Unit)
        runCurrent()
        advanceUntilIdle()
        assertNull(h.store.signedInDeviceRemoving)
    }

    /** 이 기기의 로그인이 끝났다(목록 · 빼기의 session_ended) → 보통 로그아웃 길 + 한 줄. */
    @Test
    fun sessionEndedSignsOutThroughTheLedger() = runTest {
        val listEnded = harness(this, { MeReply.Json("""{"status":"session_ended"}""") })
        listEnded.signIn()
        listEnded.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, listEnded.sessionStore.phase)
        assertEquals(SessionText.sessionEnded, listEnded.sessionStore.notice)
        assertEquals(1, listEnded.server.count("unregister_device"), "장부 — 이 기기 줄 지우기")
        assertNull(listEnded.store.signedInDevices, "로그아웃 리셋")

        val removeEnded = harness(this, { MeReply.Json(list(row(phone, "android", true), row(mac, "macos", false))) }, remove = {
            MeReply.Json("""{"status":"session_ended"}""")
        })
        removeEnded.signIn()
        removeEnded.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        removeEnded.store.removeSignedInDevice(mac)
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, removeEnded.sessionStore.phase)
        assertEquals(SessionText.sessionEnded, removeEnded.sessionStore.notice)
    }

    /** 로그아웃(스토어 reset)은 목록 · 안내 · 빼는 중을 비운다. */
    @Test
    fun resetClearsEverything() = runTest {
        val h = harness(this, { MeReply.Json(list(row(phone, "android", true), row(mac, "macos", false))) }, remove = { MeReply.Json("""{"status":"invalid"}""") })
        h.signIn()
        h.store.signedInDevicesDidAppear()
        advanceUntilIdle()
        h.store.removeSignedInDevice(mac)
        advanceUntilIdle()
        assertTrue(h.store.signedInDevicesNotice != null)
        h.store.reset()
        assertNull(h.store.signedInDevices)
        assertNull(h.store.signedInDevicesNotice)
        assertFalse(h.store.signedInDevicesMissing)
        assertFalse(h.store.signedInDevicesLoadFailed)
        assertFalse(h.store.showsSignedInDevicesMenu)
    }
}
