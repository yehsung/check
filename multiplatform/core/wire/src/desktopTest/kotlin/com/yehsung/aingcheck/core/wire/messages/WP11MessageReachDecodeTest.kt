// 계약: server-contract.md §13-7('1:1 can_send 를 싣는 함수') · §13-6 I · §3-5(app_user_directory team_ids · send_message 상태값) · G05 초안 반환 칸 (g1)
//   픽스처: 합성 JSON — 칸 이름은 G05 초안(20261127100500_g1_05_social_rpc.sql) RETURNS TABLE 그대로(can_send · from_deleted · team_ids).
// 〔판 10 · WP-11〕 디코드: 칸이 있음 / 없음(판 9 서버 = 지금 바이트) / 깨짐(lossy 칸은 그 칸만 null) — 비교 기준선은 언제나 다른 입력이다.
package com.yehsung.aingcheck.core.wire.messages

import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.MessageHistoryReadsRow
import com.yehsung.aingcheck.core.wire.models.MessageHistoryRow
import com.yehsung.aingcheck.core.wire.models.MessageHistoryWithPokesRow
import com.yehsung.aingcheck.core.wire.models.MessageSendOutcome
import com.yehsung.aingcheck.core.wire.models.MessageUnreadSummaryResponse
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryRow
import com.yehsung.aingcheck.core.wire.models.PokeSendResponse
import com.yehsung.aingcheck.core.wire.models.toPokeDirectoryEntries
import kotlinx.serialization.builtins.ListSerializer
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WP11MessageReachDecodeTest {
    private object Plain : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }

    private fun directoryRow(teamIds: String?): String {
        val tail = if (teamIds == null) "" else ""","team_ids":$teamIds"""
        return """{"user_id":"u-1","display_name":"민트","avatar_url":null,"is_working":true,"message_capable":true,"center":null,""" +
            """"status_message":null,"focus_mode":false$tail}"""
    }

    private fun directory(teamIds: String?) = SwiftJson.decode(ListSerializer(PokeDirectoryRow.serializer()), "[${directoryRow(teamIds)}]").single()

    // ---------------------------------------------------------------- app_user_directory team_ids

    @Test
    fun directoryTeamIdsAreReadLowercasedAndEmptyWhenUnknown() {
        val withIds = directory("""["AAAA-1","bbbb-2"]""")
        assertEquals(listOf("AAAA-1", "bbbb-2"), withIds.teamIds)
        assertEquals(listOf("aaaa-1", "bbbb-2"), listOf(withIds).toPokeDirectoryEntries(Plain).single().teamIDs, "소문자로 맞춰 그룹 id 와 견준다")
        // 기준선: 키가 없는 판 9 서버 — null · 표시는 빈 목록(같은 사람 · 같은 칸).
        val legacy = directory(null)
        assertNull(legacy.teamIds)
        assertEquals(emptyList(), listOf(legacy).toPokeDirectoryEntries(Plain).single().teamIDs)
        assertEquals(withIds.copy(teamIds = null), legacy, "team_ids 말고는 같은 줄이어야 한다")
        // legacy 서버(G05 뒤) — 빈 배열.
        assertEquals(emptyList(), directory("[]").teamIds)
    }

    @Test
    fun directoryTeamIdsAreLossy() {
        // 배열이 아니면 칸만 null — 줄은 산다.
        val notArray = directory("\"g-1\"")
        assertNull(notArray.teamIds)
        assertEquals("u-1", notArray.userId)
        assertNull(directory("null").teamIds)
        // 글자가 아닌 원소는 버린다 · 빈 글자는 표시에서 뺀다.
        val mixed = directory("""["g-1",7,null,"",{"x":1},"G-2"]""")
        assertEquals(listOf("g-1", "", "G-2"), mixed.teamIds)
        assertEquals(listOf("g-1", "g-2"), listOf(mixed).toPokeDirectoryEntries(Plain).single().teamIDs)
    }

    // ---------------------------------------------------------------- 1:1 이력 줄 can_send · from_deleted

    private val pokesRowBase =
        """"id":"m-1","from_user":null,"to_user":"me","body":"안녕","created_at":null,"is_mine":false,"peer_user_id":"p-1",""" +
            """"peer_display_name":null,"peer_avatar_url":null,"created_epoch":1789621000,"read_by_peer":null,"unread":true,"kind":"message""""

    @Test
    fun historyWithPokesRowCarriesCanSendAndFromDeletedLossily() {
        val rows = SwiftJson.decode(
            ListSerializer(MessageHistoryWithPokesRow.serializer()),
            "[{$pokesRowBase,\"can_send\":false,\"from_deleted\":true},{$pokesRowBase},{$pokesRowBase,\"can_send\":\"yes\",\"from_deleted\":3}]",
        )
        assertEquals(false, rows[0].canSend)
        assertEquals(true, rows[0].fromDeleted)
        // 기준선: 판 9 서버(칸 없음) — 둘 다 null.
        assertNull(rows[1].canSend)
        assertNull(rows[1].fromDeleted)
        // 깨진 칸은 그 칸만 null(줄은 산다 — 다른 칸 그대로).
        assertNull(rows[2].canSend)
        assertNull(rows[2].fromDeleted)
        assertEquals("p-1", rows[2].peerUserId)
        // 탈퇴한 상대: 평평한 옛 칸은 키 그대로 · 값만 null(§13-6 I) — peer_user_id 는 남는다(§13-7).
        assertNull(rows[0].peerDisplayName)
        assertEquals("p-1", rows[0].peerUserId)
    }

    @Test
    fun readsRowHistoryRowAndPageRowCarryTheTwoColumns() {
        val reads = SwiftJson.decode(
            ListSerializer(MessageHistoryReadsRow.serializer()),
            """[{"id":"r-1","peer_user_id":"p-1","body":"a","created_epoch":1,"is_mine":true,"can_send":false,"from_deleted":false},""" +
                """{"id":"r-2","peer_user_id":"p-1","body":"a","created_epoch":1,"is_mine":true}]""",
        )
        assertEquals(false, reads[0].canSend)
        assertEquals(false, reads[0].fromDeleted)
        assertNull(reads[1].canSend)
        assertNull(reads[1].fromDeleted)
        val history = SwiftJson.decode(
            ListSerializer(MessageHistoryRow.serializer()),
            """[{"id":"h-1","peer_user_id":"p-1","body":"a","created_epoch":1,"can_send":true,"from_deleted":true},{"id":"h-2","peer_user_id":"p-1","body":"a"}]""",
        )
        assertEquals(true, history[0].canSend)
        assertEquals(true, history[0].fromDeleted)
        assertNull(history[1].canSend)
        assertNull(history[1].fromDeleted)
        val page = SwiftJson.decode(
            ListSerializer(MessagePageRow.serializer()),
            """[{"id":"g-1","from_user":null,"to_user":"me","body":"x","is_mine":false,"created_epoch_us":"5","can_send":false,"from_deleted":true},""" +
                """{"id":"g-2","from_user":"p","to_user":"me","body":"x","is_mine":false,"created_epoch_us":"4"},""" +
                """{"id":"g-3","from_user":"p","to_user":"me","body":"x","is_mine":false,"created_epoch_us":"3","can_send":[1],"from_deleted":"no"}]""",
        )
        assertEquals(false, page[0].canSend)
        assertEquals(true, page[0].fromDeleted)
        assertNull(page[1].canSend)
        assertNull(page[1].fromDeleted)
        assertNull(page[2].canSend, "깨진 칸은 그 칸만 null")
        assertNull(page[2].fromDeleted)
        assertEquals(MessagePageCursor(3, "g-3"), page[2].cursor, "깨진 칸이 커서를 죽이면 안 된다")
    }

    @Test
    fun unreadSummaryPeersCarryCanSendOnlyWhenSent() {
        val group = SwiftJson.decode(
            MessageUnreadSummaryResponse.serializer(),
            """{"status":"ok","total":3,"peers":[{"peer_user_id":"p-1","count":2,"last_epoch_ms":1000,"can_send":false,"from_deleted":true},""" +
                """{"peer_user_id":"p-2","count":1,"last_epoch_ms":2000}]}""",
        ).summary!!
        assertEquals(false, group.peers[0].canSend)
        assertTrue(group.peers[0].fromDeleted)
        // 기준선: legacy 요약(칸 없음) — 모름(null) · 탈퇴 아님.
        assertNull(group.peers[1].canSend)
        assertEquals(false, group.peers[1].fromDeleted)
        assertEquals(3L, group.total)
    }

    // ---------------------------------------------------------------- 〔WP-19〕 peer_deleted(계약 §13-7 G05 — 그 줄의 상대가 탈퇴, 내가 보낸 줄에도)

    @Test
    fun everyOneToOneRowCarriesPeerDeletedLossily() {
        val pokes = SwiftJson.decode(
            ListSerializer(MessageHistoryWithPokesRow.serializer()),
            "[{$pokesRowBase,\"peer_deleted\":true},{$pokesRowBase,\"peer_deleted\":false},{$pokesRowBase},{$pokesRowBase,\"peer_deleted\":\"yes\"}]",
        )
        assertEquals(listOf(true, false, null, null), pokes.map { it.peerDeleted }, "있음 · legacy 중립값 false · 칸 없음(판 9) · 깨짐(그 칸만 null)")
        assertEquals("p-1", pokes[3].peerUserId, "깨진 칸이 줄을 죽이면 안 된다")
        val reads = SwiftJson.decode(
            ListSerializer(MessageHistoryReadsRow.serializer()),
            """[{"id":"r-1","peer_user_id":"p-1","body":"a","created_epoch":1,"is_mine":true,"peer_deleted":true},{"id":"r-2","peer_user_id":"p-1","body":"a"}]""",
        )
        assertEquals(listOf(true, null), reads.map { it.peerDeleted })
        val history = SwiftJson.decode(
            ListSerializer(MessageHistoryRow.serializer()),
            """[{"id":"h-1","peer_user_id":"p-1","body":"a","is_mine":true,"peer_deleted":true},{"id":"h-2","peer_user_id":"p-1","body":"a"}]""",
        )
        assertEquals(listOf(true, null), history.map { it.peerDeleted })
        val page = SwiftJson.decode(
            ListSerializer(MessagePageRow.serializer()),
            """[{"id":"g-1","from_user":"me","to_user":null,"body":"x","is_mine":true,"created_epoch_us":"5","peer_deleted":true},""" +
                """{"id":"g-2","from_user":"me","to_user":"p","body":"x","is_mine":true,"created_epoch_us":"4"}]""",
        )
        assertEquals(listOf(true, null), page.map { it.peerDeleted })
        val summary = SwiftJson.decode(
            MessageUnreadSummaryResponse.serializer(),
            """{"status":"ok","total":2,"peers":[{"peer_user_id":"p-1","count":1,"last_epoch_ms":1000,"from_deleted":false,"peer_deleted":true},""" +
                """{"peer_user_id":"p-2","count":1,"last_epoch_ms":2000}]}""",
        ).summary!!
        assertTrue(summary.peers[0].peerDeleted)
        assertEquals(false, summary.peers[0].fromDeleted)
        assertEquals(false, summary.peers[1].peerDeleted, "칸 없음 = 탈퇴 아님")
    }

    // ---------------------------------------------------------------- send_message 새 상태값

    @Test
    fun sendOutcomeLearnsSuspendedAndForbiddenWord() {
        fun outcome(status: String) = MessageSendOutcome.of(PokeSendResponse(status = status))
        assertEquals(MessageSendOutcome.Suspended, outcome("suspended"))
        assertEquals(MessageSendOutcome.ForbiddenWord, outcome("forbidden_word"))
        // 기준선: 모르는 낱말 · 대상 없음은 지금처럼 Invalid.
        assertEquals(MessageSendOutcome.Invalid, outcome("invalid"))
        assertEquals(MessageSendOutcome.Invalid, outcome("not_member"))
        // 사진 보내기도 같은 갈래로 접힌다.
        val photo = SwiftJson.decode(SendPhotoMessageResponse.serializer(), """{"status":"suspended"}""")
        assertEquals(MessagePhotoSendOutcome.message(MessageSendOutcome.Suspended), MessagePhotoSendOutcome.of(photo))
        val word = SwiftJson.decode(SendPhotoMessageResponse.serializer(), """{"status":"forbidden_word"}""")
        assertEquals(MessagePhotoSendOutcome.message(MessageSendOutcome.ForbiddenWord), MessagePhotoSendOutcome.of(word))
    }
}
