// 〔판 10 · WP-05〕 대결 신고 입구의 보내는 길(계약 §3-11 · §13-6 A·J · 가정 A-25 · SF-11).
//  ① legacy — 지금처럼 report_content 하나(차단은 서버가 같은 트랜잭션에서), report_target 0.
//  ② group — report_target(p_kind duel_match · duel_room, p_target_user, p_ref, p_reason)·'신고하면서 차단'이면 block_user 따로, report_content 0.
//     기본값 있는 넷은 값이 있을 때만 키(상세가 비면 p_detail 키 없음).
//  ③ group 인데 함수가 없으면(PGRST202) 사람 신고(report_content)로 한 번 접는다 · 거절 낱말은 시트 한 줄로.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.messages.MessagesServer
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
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
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP05DuelReportTest {
    private val peer = "3E240C02-8972-478E-A674-014F498A641B"
    private val peerLower = peer.lowercase()
    private val match = "AAAAAAAA-0000-4000-8000-0000000000D1"

    private suspend fun TestScope.make(mode: TestServerMode, reportTarget: Reply? = Reply.Json("""{"status":"ok","report_id":"r-1"}""")): Pair<StoreHarness, MessagesStore> {
        val server = MessagesServer().apply { blockReply = Reply.Json("null") }
        val h = StoreHarness(this) { r -> if (r.rpcName == "report_target") reportTarget else server.route(r) }
        h.serverMode = mode
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        return h to store
    }

    private fun body(h: StoreHarness, rpc: String): JsonObject = Json.parseToJsonElement(h.storeRequests.last { it.rpcName == rpc }.bodyText).jsonObject

    @Test
    fun legacySendsReportContentOnlyLikeToday(): Unit = runTest {
        val (h, store) = make(TestServerMode.legacy)
        assertFalse(h.context.serverGate.state.isGroupMode, "시험 조립: legacy 여야 한다")
        val sent = store.submitDuelReport(DuelReportTarget.match(peer, "소라", match), ContentReportReason.harassment, "", alsoBlock = true)
        advanceUntilIdle()
        assertTrue(sent)
        assertEquals(1, h.count("report_content"))
        assertEquals(0, h.count("report_target"), "legacy 인데 report_target 을 불렀다(가정 A-25)")
        val b = body(h, "report_content")
        assertEquals(peerLower, b["p_target"]!!.jsonPrimitive.content)
        assertEquals("true", b["p_block"]!!.jsonPrimitive.content, "legacy 차단은 report_content 의 p_block 으로 함께 간다")
        assertEquals(0, h.count("block_user"))
        assertEquals(BlockReportText.reportSentNotice, store.blockNotice)
    }

    @Test
    fun groupSendsReportTargetWithMatchRefAndBlocksSeparately(): Unit = runTest {
        val (h, store) = make(TestServerMode.group)
        assertTrue(h.context.serverGate.state.isGroupMode, "시험 조립: group 이어야 한다")
        val sent = store.submitDuelReport(DuelReportTarget.match(peer, "소라", match), ContentReportReason.harassment, "", alsoBlock = true)
        advanceUntilIdle()
        assertTrue(sent)
        assertEquals(0, h.count("report_content"), "group 인데 사람 신고로 보냈다")
        assertEquals(1, h.count("report_target"))
        val b = body(h, "report_target")
        assertEquals(ReportTargetKind.duelMatch, b["p_kind"]!!.jsonPrimitive.content)
        assertEquals(peerLower, b["p_target_user"]!!.jsonPrimitive.content)
        assertEquals(match.lowercase(), b["p_ref"]!!.jsonPrimitive.content)
        assertEquals("harassment", b["p_reason"]!!.jsonPrimitive.content)
        assertFalse("p_detail" in b, "빈 상세인데 p_detail 키를 실었다(§13-6 J — 값 있을 때만)")
        assertFalse("p_team_id" in b, "대결 신고에 그룹 id 를 지어 실었다")
        // report_target 에는 차단 칸이 없다 — '신고하면서 차단'은 차단 문을 따로 부른다.
        assertEquals(1, h.count("block_user"))
        assertTrue(store.isHiddenByBlock(peerLower))
        // 〔다듬기 3〕 group 길(report_target)은 그룹 길 신고 표 — 1:1 접수 문구('신고를 접수했어요 …')가 아니다.
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.blockNotice)
        // 신고 → 차단 순서(§13-7).
        assertEquals(listOf("report_target", "block_user"), h.storeRequests.mapNotNull { it.rpcName }.filter { it == "report_target" || it == "block_user" })
    }

    @Test
    fun groupRoomReportCarriesRoomKindAndDetail(): Unit = runTest {
        val (h, store) = make(TestServerMode.group)
        // 〔다듬기 3〕 직접 적기는 '기타'일 때만 싣는다(그룹 길 신고 한 벌).
        val sent = store.submitDuelReport(DuelReportTarget.room(peer, "소라", "room-9"), ContentReportReason.other, "방 이름이 이상해요", alsoBlock = false)
        advanceUntilIdle()
        assertTrue(sent)
        val b = body(h, "report_target")
        assertEquals(ReportTargetKind.duelRoom, b["p_kind"]!!.jsonPrimitive.content)
        assertEquals("room-9", b["p_ref"]!!.jsonPrimitive.content)
        assertEquals("other", b["p_reason"]!!.jsonPrimitive.content)
        assertEquals("방 이름이 이상해요", b["p_detail"]!!.jsonPrimitive.content)
        assertEquals(0, h.count("block_user"), "차단을 고르지 않았는데 차단했다")
        // 기준선: '기타'가 아니면 같은 글이 있어도 p_detail 키가 없다.
        val (h2, spam) = make(TestServerMode.group)
        assertTrue(spam.submitDuelReport(DuelReportTarget.room(peer, "소라", "room-9"), ContentReportReason.spam, "방 이름이 이상해요", alsoBlock = false))
        advanceUntilIdle()
        assertFalse("p_detail" in body(h2, "report_target"), "'기타'가 아닌데 직접 적기를 실었다")
        // 200자 넘침: 보내지 않는다(자르지 않는다).
        val (h3, over) = make(TestServerMode.group)
        assertFalse(over.submitDuelReport(DuelReportTarget.room(peer, "소라", "room-9"), ContentReportReason.other, "가".repeat(201), alsoBlock = true))
        advanceUntilIdle()
        assertEquals(0, h3.count("report_target"))
        assertEquals(0, h3.count("block_user"))
        assertEquals("자세한 내용은 200자까지예요", over.reportNotice)
    }

    @Test
    fun groupFallsBackToReportContentWhenFunctionIsMissing(): Unit = runTest {
        val missing = Reply.Json("""{"code":"PGRST202","message":"Could not find the function public.report_target in the schema cache"}""", 404)
        val (h, store) = make(TestServerMode.group, reportTarget = missing)
        val sent = store.submitDuelReport(DuelReportTarget.match(peer, "소라", match), ContentReportReason.other, "", alsoBlock = false)
        advanceUntilIdle()
        assertTrue(sent, "함수가 없는 서버에서 신고가 사라졌다")
        assertEquals(1, h.count("report_target"))
        assertEquals(1, h.count("report_content"), "PGRST202 인데 사람 신고로 접지 않았다")
    }

    @Test
    fun refusedStatusKeepsTheSheetOpenWithOneLine(): Unit = runTest {
        val (h, store) = make(TestServerMode.group, reportTarget = Reply.Json("""{"status":"rate_limit"}"""))
        val sent = store.submitDuelReport(DuelReportTarget.match(peer, "소라", match), ContentReportReason.spam, "", alsoBlock = true)
        advanceUntilIdle()
        assertFalse(sent)
        // 〔WP-19〕 다른 신고와 같은 한 줄(글자 리터럴 — 상수 거울로 초록이 되지 않게).
        assertEquals("오늘은 더 신고할 수 없어요", store.reportNotice)
        assertEquals(BlockReportText.reportRateLimited, store.reportNotice)
        assertEquals(0, h.count("block_user"), "거절된 신고인데 차단했다")
        assertFalse(store.isSendingReport)
    }

    // 〔다듬기 3〕 group 길 결과 표(아이폰 1.0.20): rate_limit · invalid · 그 밖(invalid_reason · too_long · unauthorized · 모르는 낱말 · 본문 없음).
    @Test
    fun routeNoticesFoldUnknownWordsToGenericFailure() {
        assertNull(DuelReportRoute.notice("ok"))
        assertEquals("오늘은 더 신고할 수 없어요", DuelReportRoute.notice("rate_limit"))
        assertEquals("지금은 할 수 없어요", DuelReportRoute.notice("invalid"))
        for (status in listOf("invalid_reason", "too_long", "unauthorized", "brand_new_word", null)) {
            assertEquals("잠시 뒤 다시 시도해 주세요", DuelReportRoute.notice(status), "$status")
        }
        assertTrue(DuelReportRoute.usesReportTarget(isGroupMode = true))
        assertFalse(DuelReportRoute.usesReportTarget(isGroupMode = false))
    }
}
