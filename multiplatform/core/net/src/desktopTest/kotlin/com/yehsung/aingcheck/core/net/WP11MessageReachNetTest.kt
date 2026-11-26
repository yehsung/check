// 계약: server-contract.md §13-7('1:1 can_send 를 싣는 함수' — message_history · _with_reads · _with_pokes · message_page) · §13-6 I (g1)
// 〔판 10 · WP-11〕 행 → 표시 옮김이 can_send · from_deleted 를 잃지 않는다(디코드 줄만 더하고 옮김 줄을 빼면 값은 영원히 null 이다 — INV-27bf4155 의 짝).
// 기준선: 같은 줄에서 두 칸만 뺀 판 9 서버 응답 — 표시 값은 null · false.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogKind
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WP11MessageReachNetTest {
    private object Plain : WireTextRules {
        override fun sanitized(raw: String): String = raw.trim()
        override fun hasVisibleContent(text: String): Boolean = text.any { !it.isWhitespace() }
        override fun statusMessageSanitized(raw: String): String = raw.trim()
    }

    private val me = "11111111-1111-4111-8111-111111111111"
    private val peer = "22222222-2222-4222-8222-222222222222"

    private fun service(reply: String): SupabaseWorkService {
        val engine = MockEngine { respond(reply, HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json")) }
        val client = HttpClient(engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", "k", client, { SwiftDate(1_789_621_500.0) }, Plain) { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    /** 이력 한 줄(평평한 옛 모양). [tail] = 판 10 두 칸(없으면 판 9 서버). 탈퇴한 상대가 보낸 줄은 from_user · 이름 · 사진이 null(§13-6 I). */
    private fun historyRow(id: String, mine: Boolean, at: Long, kind: String? = null, tail: String = "", deletedSender: Boolean = false): String {
        val from = if (mine) "\"$me\"" else if (deletedSender) "null" else "\"$peer\""
        val to = if (mine) "\"$peer\"" else "\"$me\""
        val name = if (deletedSender) "null" else "\"민트\""
        val k = kind?.let { ""","kind":"$it"""" } ?: ""
        return """{"id":"$id","from_user":$from,"to_user":$to,"body":"말 $id","created_at":null,"is_mine":$mine,"peer_user_id":"$peer",""" +
            """"peer_display_name":$name,"peer_avatar_url":null,"created_epoch":$at,"read_by_peer":null,"unread":${if (mine) "null" else "true"}$k$tail}"""
    }

    private val g05 = ""","can_send":false,"from_deleted":true"""

    @Test
    fun historyWithPokesMovesBothColumnsOntoMessagesAndPokes(): Unit = runBlocking {
        val svc = service(
            "[" + listOf(
                historyRow("m-1", mine = false, at = 100, kind = "message", tail = g05, deletedSender = true),
                historyRow("k-1", mine = false, at = 101, kind = "poke", tail = g05, deletedSender = true),
                historyRow("m-2", mine = true, at = 102, kind = "message", tail = ""","can_send":false,"from_deleted":false"""),
            ).joinToString(",") + "]",
        )
        val loaded = svc.fetchMessageHistoryWithPokes("tok", 24, 200)
        val received = loaded.messages.first { it.id == "m-1" }
        assertEquals(false, received.canSend)
        assertEquals(true, received.fromDeleted)
        assertEquals(peer, received.peerUserID, "탈퇴한 상대의 peer_user_id 는 남는다(§13-7) — 줄을 버리지 않는다")
        assertEquals("사용자", received.peerName, "이름 칸은 키 그대로 값만 null — 옮김은 지금 폴백(판정은 스토어)")
        val mine = loaded.messages.first { it.id == "m-2" }
        assertEquals(false, mine.canSend)
        assertEquals(false, mine.fromDeleted)
        val poke = loaded.pokes.single()
        assertEquals(MessagePokeLogKind.poke, poke.kind)
        assertEquals(false, poke.canSend)
        assertEquals(true, poke.fromDeleted)
    }

    @Test
    fun legacyRowsLeaveTheColumnsUnknown(): Unit = runBlocking {
        val svc = service("[" + historyRow("m-1", mine = false, at = 100, kind = "message") + "," + historyRow("k-1", mine = false, at = 101, kind = "poke") + "]")
        val loaded = svc.fetchMessageHistoryWithPokes("tok", 24, 200)
        assertNull(loaded.messages.single().canSend, "칸 없음은 모름(null) — 보낼 수 있음으로 읽는 것은 스토어 몫")
        assertNull(loaded.messages.single().fromDeleted, "〔WP-20〕 Swift `MessageHistoryEntry` 와 같은 꼴 — 칸 없음은 null(= 탈퇴 아님)")
        assertNull(loaded.pokes.single().canSend)
        assertNull(loaded.pokes.single().fromDeleted, "〔골든 3부〕 Swift `MessagePokeLogEntry.fromDeleted: Bool?`(0966faf9)와 같은 꼴 — 칸 없음은 null")
        assertNull(loaded.pokes.single().peerDeleted, "〔골든 3부〕 같은 꼴(칸 없음 = null)")
    }

    /**
     * 〔골든 3부〕 찌르기 줄도 세 칸을 행 그대로 옮긴다(Swift `pokeLogEntry(from:kind:)` 0966faf9 와 같다) — 값이 있으면 그 값, legacy 중립값 false 는 false.
     * 기준선 = 위 시험의 칸 없는 찌르기 줄(null).
     */
    @Test
    fun pokeRowsCarryTheThreeColumnsAsTheyCame(): Unit = runBlocking {
        val svc = service(
            "[" + listOf(
                historyRow("k-1", mine = true, at = 100, kind = "poke", tail = ""","can_send":false,"from_deleted":false,"peer_deleted":true"""),
                historyRow("k-2", mine = false, at = 101, kind = "ultra", tail = ""","can_send":true,"from_deleted":false,"peer_deleted":false"""),
            ).joinToString(",") + "]",
        )
        val pokes = svc.fetchMessageHistoryWithPokes("tok", 24, 200).pokes.associateBy { it.id }
        assertEquals(Triple(false, false, true), pokes.getValue("k-1").let { Triple(it.canSend, it.fromDeleted, it.peerDeleted) })
        assertEquals(Triple(true, false, false), pokes.getValue("k-2").let { Triple(it.canSend, it.fromDeleted, it.peerDeleted) })
    }

    @Test
    fun readsAndPlainHistoryFallbacksCarryTheColumnsToo(): Unit = runBlocking {
        val reads = service("[" + historyRow("m-1", mine = false, at = 100, tail = g05, deletedSender = true) + "]").fetchMessageHistoryWithReads("tok", 24, 200).single()
        assertEquals(false, reads.canSend)
        assertEquals(true, reads.fromDeleted)
        val plain = service("[" + historyRow("m-1", mine = false, at = 100, tail = g05, deletedSender = true) + "]").fetchMessageHistory("tok", 24, 200).single()
        assertEquals(false, plain.canSend)
        assertEquals(true, plain.fromDeleted)
        val legacy = service("[" + historyRow("m-1", mine = false, at = 100) + "]").fetchMessageHistory("tok", 24, 200).single()
        assertNull(legacy.canSend)
        assertNull(legacy.fromDeleted, "칸 없음 = null(Swift 와 같은 꼴)")
    }

    @Test
    fun messagePageCarriesTheColumnsAndKeepsADeletedSendersRow() {
        val svc = service("[]")
        fun row(id: String, us: Long, tail: String) =
            """{"id":"$id","from_user":null,"to_user":"$me","body":"지난 말","caption":"지난 말","photo_path":null,"photo_width":null,"photo_height":null,""" +
                """"is_megaphone":false,"is_mine":false,"created_epoch_ms":${us / 1000},"created_epoch_us":$us,"read_by_peer":null,"unread_for_me":false$tail}"""
        val page = svc.messagePage("[" + row("g-2", 2_000_000L, g05) + "," + row("g-1", 1_000_000L, "") + "]", peer, me, limit = 50)
        assertEquals(listOf("g-1", "g-2"), page.entries.map { it.id }, "보낸 사람 칸이 null(탈퇴)이어도 is_mine 으로 줄이 산다")
        val deleted = page.entries.first { it.id == "g-2" }
        assertEquals(false, deleted.canSend)
        assertEquals(true, deleted.fromDeleted)
        val legacy = page.entries.first { it.id == "g-1" }
        assertNull(legacy.canSend)
        assertNull(legacy.fromDeleted, "칸 없음 = null(Swift 와 같은 꼴)")
    }
}
