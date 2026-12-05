// 〔판 10 · 다듬기 3〕 사람 신고(report_target 'profile' — 그룹 사람별 순위 줄의 사람 시트 · 아이폰 1.0.20 맞춤):
//  ① 본문 키는 정확히 p_kind · p_reason · p_target_user (+ '기타'면 p_detail) — p_ref · p_team_id 는 없다(초안 profile 갈래).
//  ② [신고하고 차단]: 신고가 ok 로 돌아온 뒤에만 block_user(§13-7 '신고는 차단보다 먼저') · 거절 · 실패면 차단하지 않는다.
//  ③ 결과 문구 표(ok · rate_limit · invalid · 그 밖) · 200자 넘침은 보내지 않는다 · 정지면 보내지 않는다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.profile.PersonProfileActions
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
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
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupProfileReportTest {
    private val peer = "peer-a"

    private suspend fun TestScope.make(
        reportTarget: Reply? = Reply.Json("""{"status":"ok","report_id":"r-9"}"""),
        suspended: Boolean = false,
        block: Reply = Reply.Json("null"),
    ): Pair<StoreHarness, MessagesStore> {
        val server = MessagesServer().apply {
            received("a1", peer, 0, unread = false, name = "구름")
            blockReply = block
        }
        val h = StoreHarness(this) { r ->
            when {
                r.rpcName == "report_target" -> reportTarget
                suspended && r.rpcName == "app_bootstrap" ->
                    Reply.Json(ServerModeFixtures.appBootstrap(TestServerMode.group).replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"욕설\"}"))
                else -> server.route(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        return h to store
    }

    private fun body(h: StoreHarness): JsonObject = Json.parseToJsonElement(h.storeRequests.last { it.rpcName == "report_target" }.bodyText).jsonObject
    private fun order(h: StoreHarness): List<String> =
        h.storeRequests.mapNotNull { it.rpcName }.filter { it == "report_target" || it == "block_user" || it == "report_content" }

    // 없으면: 사람 신고에 그룹 id · 글 id 를 지어 싣거나(서버는 모른다), 1:1 report_content 로 보낸다.
    @Test
    fun profileBodyKeysAreExact(): Unit = runTest {
        val (h, store) = make()
        assertTrue(store.submitProfileReport(peer, ContentReportReason.harassment, "숨은 글", alsoBlock = false))
        advanceUntilIdle()
        val b = body(h)
        assertEquals(setOf("p_kind", "p_reason", "p_target_user"), b.keys, "'기타'가 아니면 p_detail 도 없다")
        assertEquals("profile", b["p_kind"]!!.jsonPrimitive.content)
        assertEquals("harassment", b["p_reason"]!!.jsonPrimitive.content)
        assertEquals(peer, b["p_target_user"]!!.jsonPrimitive.content)
        assertEquals(listOf("report_target"), order(h), "차단을 고르지 않았는데 차단했다 · 또는 report_content 로 보냈다")
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.blockNotice)
        assertNull(store.reportNotice)

        // '기타' + 직접 적기 → p_detail 하나만 더해진다(앞뒤 공백 자름). 빈 '기타'는 키가 없다.
        val (h2, other) = make()
        assertTrue(other.submitProfileReport(peer, ContentReportReason.other, "  계속 따라와요 ", alsoBlock = false))
        advanceUntilIdle()
        assertEquals(setOf("p_kind", "p_reason", "p_target_user", "p_detail"), body(h2).keys)
        assertEquals("계속 따라와요", body(h2)["p_detail"]!!.jsonPrimitive.content)
        val (h3, empty) = make()
        assertTrue(empty.submitProfileReport(peer, ContentReportReason.other, "   ", alsoBlock = false))
        advanceUntilIdle()
        assertEquals(setOf("p_kind", "p_reason", "p_target_user"), body(h3).keys)
    }

    // 없으면: 차단을 먼저 보내 서버가 '닿을 수 없는 사람'으로 신고를 invalid 로 버린다(§13-7).
    @Test
    fun reportAndBlockBlocksOnlyAfterOk(): Unit = runTest {
        val (h, store) = make()
        assertTrue(store.submitProfileReport(peer, ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(listOf("report_target", "block_user"), order(h))
        assertTrue(store.isHiddenByBlock(peer))
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.blockNotice)
    }

    @Test
    fun refusedOrFailedReportNeverBlocks(): Unit = runTest {
        val table = listOf(
            """{"status":"rate_limit","code":"REPORT_RATE_LIMIT"}""" to "오늘은 더 신고할 수 없어요",
            """{"status":"invalid"}""" to "지금은 할 수 없어요",
            """{"status":"invalid_reason"}""" to "잠시 뒤 다시 시도해 주세요",
            """{"status":"too_long","max_length":200}""" to "잠시 뒤 다시 시도해 주세요",
            """{"status":"unauthorized"}""" to "잠시 뒤 다시 시도해 주세요",
            """{"status":"brand_new_word"}""" to "잠시 뒤 다시 시도해 주세요",
            """{}""" to "잠시 뒤 다시 시도해 주세요",
        )
        for ((reply, line) in table) {
            val (h, store) = make(reportTarget = Reply.Json(reply))
            assertFalse(store.submitProfileReport(peer, ContentReportReason.spam, "", alsoBlock = true), reply)
            advanceUntilIdle()
            assertEquals(line, store.reportNotice, reply)
            assertEquals(listOf("report_target"), order(h), "거절된 신고인데 차단했다: $reply")
            assertFalse(store.isHiddenByBlock(peer), reply)
            assertNull(store.blockNotice, reply)
            assertFalse(store.isSendingReport)
        }
        // 왕복 실패(5xx)도 차단하지 않는다.
        val (h, store) = make(reportTarget = Reply.Json("""{"message":"boom"}""", 500))
        assertFalse(store.submitProfileReport(peer, ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(0, h.count("block_user"))
        assertFalse(store.isHiddenByBlock(peer))
        // 함수가 없는 서버: 보내지 않은 것으로(옛 길로 접지 않는다 — 사람 시트는 group 화면에만) · 차단 없음.
        val (missing, folded) = make(reportTarget = Reply.missingFunction)
        assertFalse(folded.submitProfileReport(peer, ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(listOf("report_target"), order(missing))
        assertEquals("잠시 뒤 다시 시도해 주세요", folded.reportNotice)
    }

    // 없으면: 200자를 넘긴 글이 잘려 나가거나 서버 too_long 뒤에야 안다 — 그리고 [신고하고 차단]이면 차단만 남는다.
    @Test
    fun overflowIsNotSentAndNotTruncated(): Unit = runTest {
        val (h, store) = make()
        assertFalse(store.submitProfileReport(peer, ContentReportReason.other, "가".repeat(201), alsoBlock = true))
        advanceUntilIdle()
        assertEquals(emptyList(), order(h))
        assertEquals("자세한 내용은 200자까지예요", store.reportNotice)
        // 기준선: 200자는 그대로 실린다.
        assertTrue(store.submitProfileReport(peer, ContentReportReason.other, "가".repeat(200), alsoBlock = false))
        advanceUntilIdle()
        assertEquals("가".repeat(200), body(h)["p_detail"]!!.jsonPrimitive.content)
    }

    @Test
    fun suspendedSendsNothingAndSelfIsRefused(): Unit = runTest {
        val (h, store) = make(suspended = true)
        assertTrue(store.reportOpensFeedbackInstead, "시험 조립: 정지여야 한다")
        assertFalse(store.submitProfileReport(peer, ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(emptyList(), order(h))
        assertEquals(BlockReportText.reportSuspended, store.reportNotice)
        // 나 자신은 신고하지 않는다(사람 시트는 내 줄에 서지 않는다 — 스토어도 거른다).
        val (h2, me) = make()
        val myID = requireNotNull(h2.context.sessionStore.userID)
        assertFalse(me.submitProfileReport(myID.uppercase(), ContentReportReason.spam, "", alsoBlock = true))
        advanceUntilIdle()
        assertEquals(emptyList(), order(h2))
    }

    // ---------------------------------------------------------------- 〔다음 판 · 프로필 12-05〕 프로필 시트(PersonProfileActions)

    // 없으면: 프로필 시트가 다른 길로 신고해 순서(신고 ok 뒤 차단)가 어긋나거나, 연 자리마다 다른 알림(인계 §4 표)이 틀린다.
    @Test
    fun profileSheetUsesTheSameReportPath(): Unit = runTest {
        val (h, store) = make()
        val members = PersonProfileActions.report(store, null, PersonProfileOrigin.Members, "g-1", peer, "구름", ContentReportReason.spam, "", andBlock = true)
        advanceUntilIdle()
        assertEquals(PersonProfileActions.Close("신고를 받았어요 · 운영자가 확인해요"), members, "그룹원 · 지금 · 명단 · 순위는 연 화면에 한 줄")
        assertEquals(listOf("report_target", "block_user"), order(h))
        assertTrue(store.isHiddenByBlock(peer))

        // 1:1 머리: 한 줄 없이(대화 화면이 이미 그린다) · 차단이면 목록으로 나간다 · 신고만이면 머문다.
        val (_, dm) = make()
        assertEquals(PersonProfileActions.Close(null, leave = true),
            PersonProfileActions.report(dm, null, PersonProfileOrigin.Conversation, null, peer, "구름", ContentReportReason.spam, "", andBlock = true))
        val (_, dmOnly) = make()
        assertEquals(PersonProfileActions.Close(null, leave = false),
            PersonProfileActions.report(dmOnly, null, PersonProfileOrigin.Conversation, null, peer, "구름", ContentReportReason.spam, "", andBlock = false))

        // 거절된 신고: 시트에 남고(null) 차단하지 않는다.
        val (h3, refused) = make(reportTarget = Reply.Json("""{"status":"rate_limit","code":"REPORT_RATE_LIMIT"}"""))
        assertNull(PersonProfileActions.report(refused, null, PersonProfileOrigin.Members, "g-1", peer, "구름", ContentReportReason.spam, "", andBlock = true))
        advanceUntilIdle()
        assertEquals(listOf("report_target"), order(h3))
        assertFalse(refused.isHiddenByBlock(peer))

        // 차단만(확인 시트 뒤): 그룹원 길은 한 줄 없음 · 1:1 머리는 목록으로.
        val (h4, blockOnly) = make()
        assertEquals(PersonProfileActions.Close(null), PersonProfileActions.block(blockOnly, null, PersonProfileOrigin.Roster, "g-1", peer, "구름"))
        advanceUntilIdle()
        assertEquals(listOf("block_user"), order(h4))
        val (_, dmBlock) = make()
        assertEquals(PersonProfileActions.Close(null, leave = true), PersonProfileActions.block(dmBlock, null, PersonProfileOrigin.Conversation, null, peer, "구름"))
    }

    // 없으면: 대화방에서 [신고하고 차단]이 신고 결과를 기다리지 않고 방 차단을 보내거나(서버가 신고를 버린다), 거절된 신고 뒤에도 방에서 그 사람을 걷는다.
    @Test
    fun roomProfileReportBlocksThroughTheRoomOnlyAfterOk(): Unit = runTest {
        for (ok in listOf(true, false)) {
            val (h, store) = make(reportTarget = Reply.Json(if (ok) """{"status":"ok","report_id":"r-9"}""" else """{"status":"invalid"}"""))
            advanceUntilIdle()
            val groups = GroupsStore(h.context, h.storeScope)
            val room = TeamChatStore(h.context, groups, h.storeScope)
            assertTrue(room.gateOpen, "시험 조립: 대화방 문이 열려 있어야 한다")
            val close = PersonProfileActions.report(store, room, PersonProfileOrigin.TeamChat, "g-1", peer, "구름", ContentReportReason.spam, "", andBlock = true)
            advanceUntilIdle()
            if (ok) {
                assertEquals(PersonProfileActions.Close(null), close, "방 차단은 방 알림 한 줄만(시트 쪽 한 줄 없음)")
                assertEquals(listOf("report_target", "block_user"), order(h))
                assertEquals("구름 님을 차단했어요", room.notice, "방 알림 한 줄")
            } else {
                assertNull(close)
                assertEquals(listOf("report_target"), order(h), "거절된 신고 뒤에 방 차단을 보냈다")
                assertNull(room.notice)
            }
        }
        // 신고만(차단 없음)은 방에서도 '신고를 받았어요' 한 줄.
        val (h, store) = make()
        advanceUntilIdle()
        val room = TeamChatStore(h.context, GroupsStore(h.context, h.storeScope), h.storeScope)
        assertEquals(PersonProfileActions.Close("신고를 받았어요 · 운영자가 확인해요"),
            PersonProfileActions.report(store, room, PersonProfileOrigin.TeamChat, "g-1", peer, "구름", ContentReportReason.spam, "", andBlock = false))
        advanceUntilIdle()
        assertEquals(listOf("report_target"), order(h))
    }

    /**
     * 〔검토 C-4 · D〕 대화방에서 연 프로필의 [차단]만: 방 차단 길(block_user 한 번 · 방 알림 '○○ 님을 차단했어요' · 시트 쪽 한 줄 없음).
     * 방 차단이 서지 못하면(다른 차단이 도는 중) 1:1 차단 길로 넘긴다 — 말없이 아무것도 안 하고 닫히지 않는다.
     */
    @Test
    fun roomProfileBlockGoesThroughTheRoomAndFallsBackWhenBusy(): Unit = runTest {
        val (h, store) = make()
        advanceUntilIdle()
        val room = TeamChatStore(h.context, GroupsStore(h.context, h.storeScope), h.storeScope)
        assertTrue(room.gateOpen, "시험 조립: 대화방 문이 열려 있어야 한다")
        val close = PersonProfileActions.block(store, room, PersonProfileOrigin.TeamChat, "g-1", peer, "구름")
        advanceUntilIdle()
        assertEquals(PersonProfileActions.Close(null), close)
        assertEquals(listOf("block_user"), order(h))
        assertEquals("구름 님을 차단했어요", room.notice, "방 알림 한 줄")

        // 다른 차단이 도는 중이라 방 차단이 서지 못하는 순간 → 1:1 차단으로 넘겨 이 사람도 막는다.
        val (h2, store2) = make()
        advanceUntilIdle()
        val room2 = TeamChatStore(h2.context, GroupsStore(h2.context, h2.storeScope), h2.storeScope)
        assertTrue(room2.block("g-1", "peer-busy", "바쁨"), "시험 조립: 앞 차단이 돌고 있어야 한다")
        assertEquals(PersonProfileActions.Close(null), PersonProfileActions.block(store2, room2, PersonProfileOrigin.TeamChat, "g-1", peer, "구름"))
        advanceUntilIdle()
        val blocks = h2.storeRequests.filter { it.rpcName == "block_user" }
        assertEquals(2, blocks.size, "앞 차단 + 넘긴 1:1 차단")
        assertTrue(blocks.any { it.bodyText.contains(peer) }, "넘긴 차단이 이 사람을 막는다")
    }
}
