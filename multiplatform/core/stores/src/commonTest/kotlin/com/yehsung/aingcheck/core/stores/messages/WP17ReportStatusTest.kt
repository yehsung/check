// 〔판 10 · WP-17〕 신고 응답 읽기 · 신고 시트 대상 넓히기 · 정지면 제보 탭(계약 §3-11 · §13-6 J · §13-7 '신고는 차단보다 먼저' · 가정 A-25).
//  ① 회귀(판 9 결함): report_content 가 `rate_limit` 을 돌려주면 '신고를 접수했어요'가 **뜨지 않고** 시트에 '오늘은 더 신고할 수 없어요' · 숨기지 않는다.
//  ② ok → 접수 문구 · invalid → '이미 사라진 글이에요'(메시지) / 사람 문구 · 본문을 못 읽는 2xx 는 성공(판 9 와 같은 관용).
//  ③ 넓힌 대상(route): group 이면 report_target(p_kind · p_target_user · p_ref · p_reason) · 차단은 신고가 받아들여진 뒤 block_user 따로 ·
//     legacy 면 report_content 그대로 · 함수 없는 서버면 report_content 로 한 번 접는다 · 거절이면 차단하지 않는다.
//  ④ 정지된 계정은 보내지 않는다(시트는 제보 탭 안내).
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.games.DuelReportTarget
import com.yehsung.aingcheck.core.stores.games.submitDuelReport
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP17ReportStatusTest {
    private val peer = "peer-a"
    private val match = "AAAAAAAA-0000-4000-8000-0000000000D1"

    private suspend fun TestScope.make(
        mode: TestServerMode = TestServerMode.legacy,
        reportContent: Reply = Reply.Json("""{"status":"ok","report_id":"r-1","blocked":true,"message_attached":true}"""),
        reportTarget: Reply? = Reply.Json("""{"status":"ok","report_id":"r-2"}"""),
        suspended: Boolean = false,
        block: Reply = Reply.Json("null"),
    ): Pair<StoreHarness, MessagesStore> {
        val server = MessagesServer().apply {
            received("a1", peer, 0, unread = false, name = "소라")
            reportReply = reportContent
            blockReply = block
        }
        val h = StoreHarness(this) { r ->
            when {
                r.rpcName == "report_target" -> reportTarget
                suspended && r.rpcName == "app_bootstrap" -> Reply.Json(suspendedBootstrap(mode))
                else -> server.route(r)
            }
        }
        h.serverMode = mode
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        return h to store
    }

    /** 정지된 계정의 서버 문(app_bootstrap.me.suspended — 그 모드의 기본 본문에서 정지 칸만 바꾼다). */
    private fun suspendedBootstrap(mode: TestServerMode): String =
        ServerModeFixtures.appBootstrap(mode).replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"욕설\"}")
            .also { check(it.contains("욕설")) { "픽스처 모양이 바뀌었다" } }

    private fun body(h: StoreHarness, rpc: String): JsonObject = Json.parseToJsonElement(h.storeRequests.last { it.rpcName == rpc }.bodyText).jsonObject
    private fun reports(h: StoreHarness): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == "report_content" || it.rpcName == "report_target" }

    // ---------------------------------------------------------------- ① rate_limit 회귀

    @Test
    fun rateLimitNeverShowsTheSuccessLine(): Unit = runTest {
        val (h, store) = make(reportContent = Reply.Json("""{"status":"rate_limit","code":"REPORT_RATE_LIMIT","retry_after_seconds":86400}"""))
        val sent = store.submitReport(peer, ContentReportReason.spam, "", "a1", alsoBlock = true)
        advanceUntilIdle()
        assertFalse(sent, "rate_limit 인데 시트를 닫았다")
        assertEquals(1, h.count("report_content"))
        assertEquals("오늘은 더 신고할 수 없어요", store.reportNotice)
        assertNotEquals(BlockReportText.reportSentNotice, store.blockNotice, "rate_limit 인데 '신고를 접수했어요'가 떴다(판 9 결함)")
        assertNull(store.blockNotice)
        assertFalse(store.isHiddenByBlock(peer), "거절된 신고인데 대화를 숨겼다(서버는 차단하지 않았다)")
        assertFalse(store.isSendingReport)
    }

    @Test
    fun okAndUnreadableBodiesAreSentAndInvalidSaysGone(): Unit = runTest {
        // 기준선: 같은 신고가 ok 면 접수 문구 · 숨김.
        for (reply in listOf(Reply.Json("""{"status":"ok","report_id":"r-1","blocked":true}"""), Reply.Json("null"), Reply.Json("{}"), Reply.Json("[]"))) {
            val (_, store) = make(reportContent = reply)
            assertTrue(store.submitReport(peer, ContentReportReason.harassment, "욕을 했어요", "a1", alsoBlock = true), "$reply")
            advanceUntilIdle()
            assertEquals(BlockReportText.reportSentNotice, store.blockNotice, "$reply")
            assertNull(store.reportNotice)
            assertTrue(store.isHiddenByBlock(peer))
        }
        val (_, message) = make(reportContent = Reply.Json("""{"status":"invalid"}"""))
        assertFalse(message.submitReport(peer, ContentReportReason.spam, "", "a1", alsoBlock = false))
        assertEquals("이미 사라진 글이에요", message.reportNotice)
        val (_, person) = make(reportContent = Reply.Json("""{"status":"invalid"}"""))
        assertFalse(person.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = false))
        assertEquals(BlockReportText.reportPersonGone, person.reportNotice)
        val (_, unknown) = make(reportContent = Reply.Json("""{"status":"brand_new_word"}"""))
        assertFalse(unknown.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = false))
        assertTrue(unknown.reportNotice!!.contains("신고를 보내지 못했어요"), "모르는 낱말을 일반 실패로 접지 않았다: ${unknown.reportNotice}")
    }

    /**
     * 〔WP-17 검토〕 report_content 가 ok 인데 `blocked:false`(서버가 차단하지 않았다고 말함)면 숨긴 척하지 않고 block_user 를 따로 부른다.
     * 기준선: `blocked:true` 면 block_user 0회(서버가 같은 트랜잭션에서 차단했다) · 따로 부른 차단이 실패하면 숨김이 되돌아온다.
     */
    @Test
    fun okWithBlockedFalseBlocksSeparatelyInsteadOfPretending(): Unit = runTest {
        val (served, done) = make(reportContent = Reply.Json("""{"status":"ok","report_id":"r-1","blocked":true}"""))
        assertTrue(done.submitReport(peer, ContentReportReason.spam, "", "a1", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(0, served.count("block_user"), "서버가 이미 차단했는데 또 불렀다")
        assertTrue(done.isHiddenByBlock(peer))

        val (h, store) = make(reportContent = Reply.Json("""{"status":"ok","report_id":"r-1","blocked":false}"""))
        assertTrue(store.submitReport(peer, ContentReportReason.spam, "", "a1", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(listOf("report_content", "block_user"), h.storeRequests.mapNotNull { it.rpcName }.filter { it == "report_content" || it == "block_user" })
        assertTrue(store.isHiddenByBlock(peer))
        assertEquals(BlockReportText.reportSentNotice, store.blockNotice)

        // 따로 부른 차단이 실패하면 — 숨김을 되돌리고 차단 실패 한 줄(신고는 이미 접수됐다 — 시트는 닫힌다).
        val (h2, failing) = make(
            reportContent = Reply.Json("""{"status":"ok","report_id":"r-1","blocked":false}"""),
            block = Reply.Json("""{"message":"boom"}""", 500),
        )
        assertTrue(failing.submitReport(peer, ContentReportReason.spam, "", "a1", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(1, h2.count("block_user"))
        assertFalse(failing.isHiddenByBlock(peer), "차단이 실패했는데 대화를 숨긴 채 두었다")
        assertTrue(failing.blockNoticeIsError)
        assertNotEquals(BlockReportText.reportSentNotice, failing.blockNotice)
    }

    @Test
    fun statusWordsMapToSheetLines() {
        assertNull(MessagesReportRules.notice("ok", carriesSubject = true))
        assertNull(MessagesReportRules.notice(null, carriesSubject = true), "본문을 못 읽는 2xx 는 성공")
        assertEquals(BlockReportText.reportRateLimited, MessagesReportRules.notice("rate_limit", carriesSubject = false))
        assertEquals(BlockReportText.reportTargetGone, MessagesReportRules.notice("invalid", carriesSubject = true))
        assertEquals(BlockReportText.reportPersonGone, MessagesReportRules.notice("invalid", carriesSubject = false))
        assertEquals(BlockReportText.reportReasonRequired, MessagesReportRules.notice("invalid_reason", carriesSubject = false))
        assertTrue(MessagesReportRules.notice("too_long", carriesSubject = false)!!.contains("200자"))
        assertEquals(MessagesReportRules.notice("unauthorized", false), MessagesReportRules.notice("brand_new_word", false))
        assertTrue(MessagesReportRules.usesReportTarget(isGroupMode = true, route = ReportRoute.duelMatch(match)))
        assertFalse(MessagesReportRules.usesReportTarget(isGroupMode = false, route = ReportRoute.duelMatch(match)))
        assertFalse(MessagesReportRules.usesReportTarget(isGroupMode = true, route = null))
    }

    // ---------------------------------------------------------------- ③ 넓힌 대상

    @Test
    fun groupRouteSendsReportTargetThenBlocksSeparately(): Unit = runTest {
        val (h, store) = make(mode = TestServerMode.group)
        val sent = store.submitReport(peer, ContentReportReason.harassment, "", null, alsoBlock = true, route = ReportRoute.duelMatch(match))
        advanceUntilIdle()
        assertTrue(sent)
        assertEquals(0, h.count("report_content"), "group + 넓힌 대상인데 사람 신고로 보냈다")
        val b = body(h, "report_target")
        assertEquals(ReportTargetKind.duelMatch, b["p_kind"]!!.jsonPrimitive.content)
        assertEquals(peer, b["p_target_user"]!!.jsonPrimitive.content)
        assertEquals(match.lowercase(), b["p_ref"]!!.jsonPrimitive.content)
        assertEquals("harassment", b["p_reason"]!!.jsonPrimitive.content)
        assertFalse("p_team_id" in b, "그룹 id 를 지어 실었다")
        assertFalse("p_detail" in b, "빈 상세인데 키를 실었다(§13-6 J)")
        assertFalse("p_block" in b, "report_target 에는 차단 칸이 없다")
        // 신고 → 차단 순서(§13-7 — 차단한 뒤에는 profile 신고가 invalid).
        val order = h.storeRequests.mapNotNull { it.rpcName }.filter { it == "report_target" || it == "block_user" }
        assertEquals(listOf("report_target", "block_user"), order)
        assertTrue(store.isHiddenByBlock(peer))
        // 〔다듬기 3〕 report_target 길은 그룹 길 신고 표('신고를 받았어요 · 운영자가 확인해요') — 1:1 접수 문구가 아니다.
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.blockNotice)
        assertNotEquals(BlockReportText.reportSentNotice, store.blockNotice)
    }

    @Test
    fun groupRouteRefusalNeitherBlocksNorShowsSuccess(): Unit = runTest {
        val (h, store) = make(mode = TestServerMode.group, reportTarget = Reply.Json("""{"status":"rate_limit"}"""))
        assertFalse(store.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = true, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals(BlockReportText.reportRateLimited, store.reportNotice)
        assertEquals(0, h.count("block_user"), "거절된 신고인데 차단했다")
        assertNull(store.blockNotice)
        val (_, gone) = make(mode = TestServerMode.group, reportTarget = Reply.Json("""{"status":"invalid"}"""))
        assertFalse(gone.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        // 〔다듬기 3〕 그룹 길 invalid = '지금은 할 수 없어요'(아이폰 1.0.20 · read-spec §1-4) · 그 밖은 '잠시 뒤 다시 시도해 주세요'.
        assertEquals("지금은 할 수 없어요", gone.reportNotice)
        val (_, unknown) = make(mode = TestServerMode.group, reportTarget = Reply.Json("""{"status":"too_long"}"""))
        assertFalse(unknown.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        assertEquals("잠시 뒤 다시 시도해 주세요", unknown.reportNotice)
    }

    /** 〔다듬기 3〕 group 길은 '기타'일 때만 직접 적기를 싣고 · 넘치면 보내지 않는다. 기준선: legacy 길(report_content)은 판 9 처럼 어떤 이유든 싣는다. */
    @Test
    fun groupRouteCarriesDetailOnlyForOtherAndNeverTruncates(): Unit = runTest {
        val (h, store) = make(mode = TestServerMode.group)
        assertTrue(store.submitReport(peer, ContentReportReason.spam, "숨은 글", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertFalse("p_detail" in body(h, "report_target"), "'기타'가 아닌데 직접 적기를 실었다")
        val (h2, other) = make(mode = TestServerMode.group)
        assertTrue(other.submitReport(peer, ContentReportReason.other, "  판에서 욕을 했어요 ", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals("판에서 욕을 했어요", body(h2, "report_target")["p_detail"]!!.jsonPrimitive.content)
        val (h3, over) = make(mode = TestServerMode.group)
        assertFalse(over.submitReport(peer, ContentReportReason.other, "가".repeat(201), null, alsoBlock = true, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals(0, reports(h3).size, "200자를 넘긴 글을 보냈다(잘라서라도)")
        assertEquals(0, h3.count("block_user"))
        assertEquals("자세한 내용은 200자까지예요", over.reportNotice)
        // 기준선: legacy 는 판 9 — 이유와 상관없이 상세를 싣는다(report_content).
        val (legacy, plain) = make(mode = TestServerMode.legacy)
        assertTrue(plain.submitReport(peer, ContentReportReason.spam, "상세", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals("상세", body(legacy, "report_content")["p_detail"]!!.jsonPrimitive.content)
        assertEquals(BlockReportText.reportSentNotice, plain.blockNotice, "legacy 접수 문구가 바뀌었다(판 9)")
    }

    @Test
    fun legacyRouteAndMissingFunctionFallBackToReportContent(): Unit = runTest {
        // legacy: 넓힌 대상이 있어도 report_content 하나(가정 A-25) — 차단은 서버가 같은 트랜잭션에서.
        val (legacy, store) = make(mode = TestServerMode.legacy)
        assertTrue(store.submitReport(peer, ContentReportReason.other, "", null, alsoBlock = true, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals(1, legacy.count("report_content"))
        assertEquals(0, legacy.count("report_target"))
        assertEquals("true", body(legacy, "report_content")["p_block"]!!.jsonPrimitive.content)
        assertEquals(0, legacy.count("block_user"))
        // group 인데 함수가 없다(PGRST202) — 사람 신고로 한 번 접는다.
        val (missing, folded) = make(mode = TestServerMode.group, reportTarget = Reply.missingFunction)
        assertTrue(folded.submitReport(peer, ContentReportReason.other, "", null, alsoBlock = false, route = ReportRoute.duelMatch(match)))
        advanceUntilIdle()
        assertEquals(listOf("report_target", "report_content"), reports(missing).map { it.rpcName })
        // 기준선: 넓힌 대상이 없으면 group 이어도 report_content(사람 · 메시지 신고는 두 모드 그대로).
        val (plain, person) = make(mode = TestServerMode.group)
        assertTrue(person.submitReport(peer, ContentReportReason.other, "", "a1", alsoBlock = false))
        advanceUntilIdle()
        assertEquals(listOf("report_content"), reports(plain).map { it.rpcName })
    }

    // ---------------------------------------------------------------- ④ 정지

    @Test
    fun suspendedAccountSendsNothingAndPointsToFeedback(): Unit = runTest {
        val (h, store) = make(mode = TestServerMode.group, suspended = true)
        assertTrue(h.context.serverGate.isSuspended, "시험 조립: 정지여야 한다")
        assertTrue(store.reportOpensFeedbackInstead)
        assertFalse(store.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = true))
        assertFalse(store.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = true, route = ReportRoute.duelMatch(match)))
        // 〔WP-17 검토〕 대결 신고(group 길 — report_target)도 스토어에서 막는다(시트 판정과 짝).
        assertFalse(store.submitDuelReport(DuelReportTarget.match(peer, "소라", match), ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(emptyList(), reports(h).map { it.rpcName }, "정지된 계정이 신고를 보냈다")
        assertEquals(0, h.count("block_user"))
        assertEquals(BlockReportText.reportSuspended, store.reportNotice)
        // 기준선: 정지가 아니면 보낸다.
        val (ok, open) = make(mode = TestServerMode.group)
        assertFalse(open.reportOpensFeedbackInstead)
        assertTrue(open.submitReport(peer, ContentReportReason.spam, "", null, alsoBlock = false))
        advanceUntilIdle()
        assertEquals(1, reports(ok).size)
    }
}
