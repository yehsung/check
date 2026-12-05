// 〔다음 판 12-05〕 지난 대화 저절로 더 받기 — 대표 "애초에 지난 대화 더보기 버튼을 없애고 자동으로 최근 일정 대화 수 까지만 처음 불러오고
// 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩 하고 이런식으로 방식좀 바꾸자".
// 스토어 몫: 열 때 최근 한 쪽(50) · 위 끝 근처의 다음 쪽은 커서로만 뒤로 · 겹쳐 부르지 않음 · 겹쳐 붙이지 않음 · 끝이면 멈춤. 화면 몫(위 끝 근처 판정)은 순수 규칙으로 잰다.
// 비교 기준선은 언제나 다른 입력이다(memory comparison-baseline-must-differ): 꽉 찬 쪽/모자란 쪽 · 위 끝까지 5줄/6줄 · 받는 중/쉬는 중.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class NextMessageAutoLoadTest {
    private val peer = "11111111-aaaa-4aaa-8aaa-0000000000aa"

    @Test
    fun nearTopCountsRowsLeftToTheTopOfAReversedList() {
        // 뒤집힌 목록: 줄 번호 0 이 맨 아래. 전체 20줄에서 보이는 가장 위 줄이 14면 위로 5줄 남았다 → 부른다. 13이면 6줄 → 아직.
        assertEquals(5, MessagesOlderAutoLoad.prefetchRows)
        assertTrue(MessagesOlderAutoLoad.nearTop(totalItems = 20, topVisibleIndex = 14))
        assertFalse(MessagesOlderAutoLoad.nearTop(totalItems = 20, topVisibleIndex = 13))
        assertTrue(MessagesOlderAutoLoad.nearTop(totalItems = 3, topVisibleIndex = 2), "짧은 대화(화면에 다 보인다)는 바로 다음 쪽을 묻는다")
        assertFalse(MessagesOlderAutoLoad.nearTop(totalItems = 20, topVisibleIndex = null), "아직 그리지 않았는데 불렀다")
        assertFalse(MessagesOlderAutoLoad.nearTop(totalItems = 0, topVisibleIndex = 0))
    }

    @Test
    fun emptyConversationSaysLoadingWhileTheFirstPageIsOnItsWay() {
        assertEquals("불러오는 중…", MessagesConversationRules.emptyState(loaded = true, failed = false, olderLoading = true).title)
        assertEquals("아직 주고받은 메시지가 없어요", MessagesConversationRules.emptyState(loaded = true, failed = false, olderLoading = false).title)
    }

    @Test
    fun nearTopKeyChangesWhenANewPageLandsWhileStillNearTheTop() {
        // 화면은 값이 바뀌어 null 이 아닐 때마다 그때의 autoLoads 를 보고 한 번 부른다 — 같은 값이면 또 안 부르고, 쪽이 붙어 줄 수가 늘면 다시 본다.
        assertEquals(20, MessagesOlderAutoLoad.nearTopKey(totalItems = 20, topVisibleIndex = 15))
        assertEquals(null, MessagesOlderAutoLoad.nearTopKey(totalItems = 20, topVisibleIndex = 10), "위 끝에서 먼데 부를 값이 섰다")
        assertEquals(23, MessagesOlderAutoLoad.nearTopKey(totalItems = 23, topVisibleIndex = 18), "쪽이 붙고도 위 끝 근처인데 다시 볼 값이 안 바뀌었다")
    }

    @Test
    fun shouldLoadWaitsForTheListToCatchUpWithTheData() {
        assertTrue(MessagesOlderAutoLoad.shouldLoad(nearTopTotal = 52, autoLoads = true, rowCount = 50))
        assertFalse(MessagesOlderAutoLoad.shouldLoad(nearTopTotal = 2, autoLoads = true, rowCount = 50), "첫 쪽이 막 도착해 목록이 아직 옛 그림(두 줄)인데 둘째 쪽을 불렀다")
        assertFalse(MessagesOlderAutoLoad.shouldLoad(nearTopTotal = null, autoLoads = true, rowCount = 50), "위 끝에서 먼데 부른다")
        assertFalse(MessagesOlderAutoLoad.shouldLoad(nearTopTotal = 52, autoLoads = false, rowCount = 50), "받는 중 · 끝 · 실패인데 부른다")
        assertTrue(MessagesOlderAutoLoad.shouldLoad(nearTopTotal = 5, autoLoads = true, rowCount = 3), "짧은 대화(다 보인다)는 곧바로 묻는다")
    }

    @Test
    fun openingFetchesTheFirstPageOnlyWhenTheLastDayHoldsLessThanAPage() {
        // 아이폰 1.0.23 `ChatAutoLoadRules.loadsFirstPageOnOpen`(0ab82e31)과 같은 규칙 — 49 / 50 이 갈림.
        assertTrue(MessagesOlderAutoLoad.loadsFirstPageOnOpen(headCount = 0, alreadyPaged = false), "30일 줄에서 연 대화가 빈 채로 선다")
        assertTrue(MessagesOlderAutoLoad.loadsFirstPageOnOpen(headCount = 49, alreadyPaged = false))
        assertFalse(MessagesOlderAutoLoad.loadsFirstPageOnOpen(headCount = 50, alreadyPaged = false), "머리가 이미 한 쪽인데 열 때 또 받는다")
        assertFalse(MessagesOlderAutoLoad.loadsFirstPageOnOpen(headCount = 3, alreadyPaged = true), "이미 받은 대화를 열 때마다 다시 묻는다")
    }

    @Test
    fun aDayWithAFullPageOpensWithoutAskingForOlder() = runTest {
        val server = MessagesServer()
        repeat(50) { i -> server.received("full-%02d".format(i), peer, at = 10L + i) }
        val h = StoreHarness(this) { r -> server.route(r) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        assertEquals(50, store.conversationMessages(peer).size, "기준선: 24시간 머리에 50줄이 서야 한다")
        store.conversationDidAppear(peer, "t1")
        advanceUntilIdle()
        assertEquals(0, h.count("message_page"), "24시간 머리가 이미 한 쪽인데 열 때 지난 쪽을 받았다")
        assertEquals(MessagesOlderRowState.button, store.olderRowState(peer), "위로 올리면 저절로 부를 수 있어야 한다")
    }

    @Test
    fun onlyAnIdleRowWithMoreAutoLoads() {
        assertTrue(MessagesOlderRowState.button.autoLoads)
        assertFalse(MessagesOlderRowState.loading.autoLoads, "받는 중에 또 부른다")
        assertFalse(MessagesOlderRowState.failed.autoLoads, "실패를 저절로 되풀이한다(눌러서 다시여야 한다)")
        assertFalse(MessagesOlderRowState.end.autoLoads, "끝인데 또 부른다")
    }

    private fun row(id: String, epochSeconds: Long, offsetUs: Long = 0): String =
        """{"id":"$id","from_user":"$peer","to_user":"${StoreHarness.ME}","body":"말 $id","is_megaphone":false,"is_mine":false,""" +
            """"created_epoch_ms":${epochSeconds * 1000},"created_epoch_us":${epochSeconds * 1_000_000 + offsetUs},"read_by_peer":null,"unread_for_me":false}"""

    private fun field(bodyText: String, key: String): String? =
        (SwiftJson.parse(bodyText) as? JsonObject)?.get(key)?.let { if (it is JsonNull) null else it.jsonPrimitive.content }

    @Test
    fun scrollingUpPagesBackwardWithoutOverlapUntilTheEnd() = runTest {
        val server = MessagesServer()
        server.received("head-1", peer, at = 10)
        val oldBase = server.base - 2 * 86_400
        // 첫 쪽(커서 없음): 꽉 찬 50줄(최신부터) — 맨 앞 줄은 24시간 머리와 겹친다(머리가 이긴다).
        val first = listOf(row("head-1", server.base + 10)) + (1..49).map { i -> row("a-%02d".format(i), oldBase - i * 60L) }
        // 둘째 쪽(첫 쪽 가장 옛 줄 뒤): 20줄 — 상한보다 적으니 끝.
        val second = (1..20).map { i -> row("b-%02d".format(i), oldBase - 49 * 60L - i * 60L) }
        val cursors = mutableListOf<Pair<String?, String?>>()
        val h = StoreHarness(this) { r ->
            if (r.rpcName == "message_page") {
                val before = field(r.bodyText, "p_before_us")
                cursors += before to field(r.bodyText, "p_before_id")
                assertEquals("${MessageNoticeText.olderPageLimit}", field(r.bodyText, "p_limit"), "한 번에 받는 수가 50이 아니다")
                Reply.Json("[" + (if (before == null) first else second).joinToString(",") + "]")
            } else {
                server.route(r)
            }
        }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()

        store.conversationDidAppear(peer, "t1")
        advanceUntilIdle()
        assertEquals(1, h.count("message_page"), "열 때 최근 한 쪽만 받아야 한다")
        assertEquals(MessagesOlderRowState.button, store.olderRowState(peer), "꽉 찬 쪽이 왔는데 '끝'이다")
        assertEquals(50, store.conversationMessages(peer).size, "첫 쪽(겹친 한 줄은 머리)이 다 붙지 않았다")

        // 위 끝 근처 — 화면이 부른다. 커서는 첫 쪽의 가장 옛 줄(a-49).
        store.loadOlderMessages(peer)
        advanceUntilIdle()
        assertEquals(2, h.count("message_page"))
        assertEquals("${(oldBase - 49 * 60L) * 1_000_000}" to "a-49", cursors[1], "다음 쪽 커서가 가장 옛 줄이 아니다")
        val ids = store.conversationMessages(peer).map { it.id }
        assertEquals(70, ids.size)
        assertEquals(ids.size, ids.toSet().size, "같은 말이 두 번 붙었다")
        assertEquals("b-20", ids.first(), "가장 옛 말이 맨 위가 아니다")
        assertEquals("head-1", ids.last(), "새 말이 맨 아래가 아니다")
        assertEquals(MessagesOlderRowState.end, store.olderRowState(peer))

        // 끝 — 더 부르지 않는다.
        store.loadOlderMessages(peer)
        advanceUntilIdle()
        assertEquals(2, h.count("message_page"), "끝에 닿았는데 또 불렀다")
        h.assertClean()
    }

    @Test
    fun overlappingTriggersWhileLoadingSendOneRequest() = runTest {
        val server = MessagesServer()
        server.received("head-1", peer, at = 10)
        val gate = CompletableDeferred<Unit>()
        val h = StoreHarness(this) { r ->
            if (r.rpcName == "message_page") Reply.Gate(gate, Reply.Json("[" + row("o-1", server.base - 90_000) + "]"))
            else server.route(r)
        }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.conversationDidAppear(peer, "t1")
        // 화면이 첫 그림에서 바로 위 끝 근처라 부른다(열기의 부르기가 아직 돌기 전) — 둘이 겹쳐도 한 번만.
        repeat(2) { store.loadOlderMessages(peer) }
        runCurrent()
        assertEquals(MessagesOlderRowState.loading, store.olderRowState(peer))
        // 스크롤이 위 끝 근처를 여러 번 지나며 부른다 — 받는 중이면 아무것도 안 한다.
        repeat(3) { store.loadOlderMessages(peer) }
        runCurrent()
        assertEquals(1, h.count("message_page"), "받는 중에 겹쳐 불렀다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(1, h.count("message_page"))
        assertEquals(listOf("o-1", "head-1"), store.conversationMessages(peer).map { it.id })
    }
}
