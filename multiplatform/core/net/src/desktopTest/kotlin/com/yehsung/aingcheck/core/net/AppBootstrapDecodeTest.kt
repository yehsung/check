// 계약: server-contract.md §3-1 · §13-2 ◇41·◇42 · §13-7 · checkcore-group-layer.md §2-3·§8 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.AppBootstrapRequest
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.models.GateMode
import com.yehsung.aingcheck.core.wire.models.ServerMode
import com.yehsung.aingcheck.core.wire.models.Suspension
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

/**
 * `app_bootstrap` 응답 읽기(계약 §3-1 예 JSON). 모든 칸이 옵셔널 · lossy — 칸이 빠지거나 모양이 틀려도 나머지를 읽고, 모르는 키는 버린다.
 * 함수가 없는 서버(PGRST202)는 얇은 함수가 null, 합본이 legacyFallback 이다. 픽스처는 전부 계약서 예를 옮긴 합성이다(Swift 골든 없음).
 */
class AppBootstrapDecodeTest {
    private fun decode(json: String): AppBootstrap = SwiftJson.decode(AppBootstrap.serializer(), json)

    // 〔판 13 · 그룹 사진〕 없으면: features.team_photo 를 버려 스위치를 켜도 사진 칸이 안 서거나, 형 틀린 값이 켜짐으로 읽힌다.
    @Test
    fun teamPhotoSwitchReadsTrueFalseMissingAndWrongShape() {
        fun features(extra: String) = decode("""{"status":"ok","mode":"group","features":{"groups_ui":true$extra}}""").features
        assertEquals(true, features(""","team_photo":true""")?.teamPhoto)
        assertEquals(false, features(""","team_photo":false""")?.teamPhoto)
        assertNull(features("")?.teamPhoto, "기준선: 칸 없음")
        assertNull(features(""","team_photo":"true"""")?.teamPhoto, "글자 \"true\" 는 켜짐이 아니다")
        assertEquals(true, features(""","team_photo":"true"""")?.groupsUi, "형 틀린 칸은 그 칸만")
    }

    /** 계약서 §3-1 예 그대로(legacy). */
    private val legacy = """{"status":"ok","contract":1,"mode":"legacy","gate":"off","switch_at":null,
 "release":{"min_build":0,"latest_build":142,"latest_version":"0.3.89","download_url":null},
 "features":{"groups_ui":false,"team_chat":false,"global_rank":false,"social_login":false,"stake_free":false},
 "me":{"can_create_team":true,"age_confirmed":false,"display_name_pending":false,
       "token_consent_needed":true,"suspended":null,"is_admin":false},
 "limits":{"teams_max":5,"team_member_cap_default":50}}"""

    private val group = """{"status":"ok","contract":1,"mode":"group","gate":"block","switch_at":"2026-12-01T03:00:00.123456+00:00","server_bundle":6,
 "release":{"min_build":10,"latest_build":11,"latest_version":"1.0.1","download_url":"https://play.google.com/store/apps/details?id=x","terms_version":"2026-12-01"},
 "features":{"groups_ui":true,"team_chat":true,"global_rank":true,"social_login":true,"stake_free":true,"person_work":true,"avatar_folder":true},
 "me":{"can_create_team":true,"age_confirmed":true,"display_name_pending":false,"token_consent_needed":false,
       "suspended":{"until":"2026-12-08T00:00:00+00:00","reason":"spam"},"is_admin":false,"terms_version":"2026-12-01"},
 "limits":{"teams_max":5,"team_member_cap_default":50},"new_top_level":{"x":1}}"""

    @Test
    fun legacyExampleFromTheContract() {
        val b = decode(legacy)
        assertEquals("ok", b.status)
        assertEquals(1L, b.contract)
        assertEquals("legacy", b.mode)
        assertEquals("off", b.gate)
        assertNull(b.switchAt)
        assertEquals(AppBootstrap.Release(minBuild = 0, latestBuild = 142, latestVersion = "0.3.89"), b.release)
        assertEquals(AppBootstrap.Features(false, false, false, false, false, null, null), b.features)
        assertNull(b.serverBundle, "계약서 §3-1 예에는 server_bundle 이 없다(◇41 은 고정 뒤 더함)")
        assertEquals(AppBootstrap.Me(true, false, false, true, null, false, null), b.me)
        assertEquals(AppBootstrap.Limits(5, 50), b.limits)
    }

    @Test
    fun groupExampleWithProposedFieldsAndUnknownKeys() {
        val b = decode(group)
        assertEquals("group", b.mode)
        assertEquals("block", b.gate)
        assertEquals("2026-12-01T03:00:00.123456+00:00", b.switchAt, "시각은 원문 글자")
        assertEquals("2026-12-01", b.release?.termsVersion)
        assertEquals(6L, b.serverBundle)
        assertEquals(true, b.features?.personWork)
        assertEquals(true, b.features?.avatarFolder)
        assertEquals(Suspension("2026-12-08T00:00:00+00:00", "spam"), b.me?.suspended)
        assertEquals("2026-12-01", b.me?.termsVersion, "내가 동의한 판(§13-7)")
        assertEquals("2026-12-01", b.release?.termsVersion, "지금 시행 판(§13-7)")
    }

    /** 칸 빠짐 · null · 모양이 틀린 칸 — 그 칸만 null 이고 나머지는 읽는다(엄하게 읽으면 응답 하나가 통째로 '모름'이 되어 문이 닫힌다). */
    @Test
    fun missingAndMalformedFieldsAreLossy() {
        assertEquals(AppBootstrap(), decode("{}"))
        val b = decode("""{"status":"ok","contract":"1","mode":7,"gate":null,"features":{"groups_ui":"yes","team_chat":true},"me":[],"release":{"min_build":"10","latest_build":11}}""")
        assertEquals("ok", b.status)
        assertNull(b.contract)
        assertNull(b.mode)
        assertNull(b.gate)
        assertEquals(AppBootstrap.Features(teamChat = true), b.features)
        assertNull(b.me)
        assertEquals(AppBootstrap.Release(latestBuild = 11), b.release)
        // 모르는 모드 낱말은 글자 그대로 들고, 판정에서 legacy 로 접는다.
        val future = decode("""{"mode":"groups_v2"}""")
        assertEquals("groups_v2", future.mode)
        assertEquals(ServerMode.legacy, ServerMode.resolve(future.mode))
        // 문지기 낱말: probe 는 off 로 본다(◇42) · 모르는 값도 off.
        assertEquals(GateMode.off, GateMode.normalized("probe"))
        assertEquals(GateMode.off, GateMode.normalized("drill"))
        assertEquals(GateMode.block, GateMode.normalized("block"))
    }

    /** 저장본 왕복(계정별 마지막 성공값): 값이 있는 칸만 싣고, 같은 직렬화기로 다시 읽으면 같다. */
    @Test
    fun encodeRoundTrip() {
        val b = decode(group)
        assertEquals(b, decode(SwiftJson.encode(AppBootstrap.serializer(), b)))
        assertEquals("{}", SwiftJson.encode(AppBootstrap.serializer(), AppBootstrap()))
        // 정지 칸(계약 층 Suspension 한 벌) — 값이 있는 칸만, 무기한(until null)도 왕복.
        val suspended = AppBootstrap(me = AppBootstrap.Me(suspended = Suspension(until = null, reason = "spam")))
        assertEquals("""{"me":{"suspended":{"reason":"spam"}}}""", SwiftJson.encode(AppBootstrap.serializer(), suspended))
        assertEquals(suspended, decode(SwiftJson.encode(AppBootstrap.serializer(), suspended)))
    }

    /**
     * client_release 새 칸(◇42 — contract int · mode · gate · server_bundle int 은 서버가 null 없이 준다 · features 는 app_bootstrap 과 같은 일곱 칸)
     * — lossy. 앞 칸(min_build)은 예전처럼 엄하다.
     */
    @Test
    fun clientReleaseNewFields() {
        fun release(json: String) = SwiftJson.decode(ClientReleaseResponse.serializer(), json)
        val r = release(
            """{"status":"ok","platform":"android","min_build":10,"latest_build":11,"contract":1,"mode":"legacy","gate":"probe","server_bundle":1,""" +
                """"features":{"groups_ui":false,"team_chat":false,"global_rank":false,"social_login":true,"stake_free":false,"person_work":false,"avatar_folder":false}}""",
        )
        assertEquals(ClientReleaseResponse("ok", "android", 10, 11, contract = 1, mode = "legacy", gate = "probe", serverBundle = 1,
            features = AppBootstrap.Features(false, false, false, true, false, false, false)), r)
        assertEquals(GateMode.off, GateMode.normalized(r.gate), "probe = off")
        // 새 칸 모양이 틀려도 min_build 판정 재료는 산다.
        val bent = release("""{"status":"ok","min_build":10,"contract":"x","mode":["group"],"features":7}""")
        assertEquals(10L, bent.minBuild)
        assertNull(bent.contract)
        assertNull(bent.mode)
        assertNull(bent.features)
        // 옛 칸은 예전처럼 엄하다(합성 직렬화기 그대로 — 글자 min_build 는 응답 전체 실패 = 막지 않음).
        assertFailsWith<kotlinx.serialization.SerializationException> { release("""{"status":"ok","min_build":"10"}""") }
    }

    // ---------------------------------------------------------------- 얇은 함수 · 합본

    private class OneReply(val status: Int, val body: String) {
        val bodies = mutableListOf<String>()
        val paths = mutableListOf<String>()
        val engine = MockEngine { request ->
            synchronized(this@OneReply) {
                paths += request.url.encodedPath
                bodies += (request.body as? OutgoingContent.ByteArrayContent)?.bytes()?.decodeToString() ?: ""
            }
            respond(body, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json"))
        }
    }

    private object NoText : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }

    private fun service(engine: MockEngine) = SupabaseWorkService(
        "https://golden.invalid", "anon", HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
        { SwiftDate(1_790_000_000.0) }, NoText, { "ABCDEF12-0000-4000-8000-000000000000" },
    )

    @Test
    fun requestShapeAndThinFunction(): Unit = runBlocking {
        val ok = OneReply(200, legacy)
        val got = service(ok.engine).fetchAppBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0"))
        assertEquals("legacy", got?.mode)
        assertEquals(listOf(appBootstrapPath), ok.paths)
        assertEquals("""{"p_platform":"android","p_build":10,"p_version":"1.0.0"}""", ok.bodies.single(), "세 키 언제나")
    }

    /** PGRST202(함수 없음 · Phase A 전 서버): 얇은 함수 null, 합본 legacyFallback. 그 밖 오류는 던진다(기준선 — 같은 404 라도 PGRST202 가 아니면 404 갈래). */
    @Test
    fun missingFunctionIsNotYet(): Unit = runBlocking {
        val missing = OneReply(404, """{"code":"PGRST202","message":"Could not find the function public.app_bootstrap(p_build, p_platform, p_version) in the schema cache"}""")
        assertNull(service(missing.engine).fetchAppBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0")))
        assertEquals(AppBootstrap.legacyFallback, service(missing.engine).loadBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0")))
        assertEquals(ServerMode.legacy, AppBootstrap.legacyFallback.mode)
        assertEquals(false, AppBootstrap.legacyFallback.features?.groupsUi)
        val down = OneReply(503, """{"message":"upstream"}""")
        assertFailsWith<SupabaseWorkServiceError.InvalidResponse> { service(down.engine).fetchAppBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0")) }
        val refused = OneReply(426, """{"code":"AING_UPDATE_REQUIRED","message":"업데이트"}""")
        assertFailsWith<SupabaseWorkServiceError.UpdateRequired> { service(refused.engine).fetchAppBootstrap("tok", AppBootstrapRequest("android", 10, "1.0.0")) }
    }
}
