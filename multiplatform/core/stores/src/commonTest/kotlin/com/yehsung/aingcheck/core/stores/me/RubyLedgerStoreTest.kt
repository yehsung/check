// 〔판 13 · A02〕 본인 루비 내역 스토어(계약 A02-ruby-ledger-page-contract.md · 결재 #d_KHHsREmO0EVL 추천 11 A02).
//  ① 함수 없는 서버(404 · PGRST202 — 옛 서버 · 되돌림 대비) → '볼 수 없어요'(오류 아님) · 다음 열기에서 다시 묻는다.
//  ② 첫 쪽 → 잔액 · 줄 · 다음 커서. 다음 쪽은 받은 next_before_id 그대로, null 이면 더 묻지 않는다. 같은 id 는 한 번만.
//  ③ 다음 쪽 실패는 저절로 다시 묻지 않는다([다시 시도]만). 첫 쪽 실패는 '못 불러왔어요', 받아 둔 줄이 있으면 그대로 둔다.
//  ④ 겹쳐 열어도 왕복은 하나. ⑤ 로그아웃 · reset 에 비우고 늦은 답은 버린다.
// 기준선은 늘 다르게(memory comparison-baseline-must-differ): 함수 있음/없음 · 커서 있음/없음 · ok/실패.
package com.yehsung.aingcheck.core.stores.me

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
class RubyLedgerStoreTest {
    private val rpc = "ruby_ledger_page"

    private class Replies {
        val queue = ArrayDeque<MeReply>()
        var fallback: MeReply = MeReply.missingFunction
        fun next(): MeReply = queue.removeFirstOrNull() ?: fallback
    }

    private fun TestScope.rig(replies: Replies): MeHarness {
        val h = MeHarness(this) { r -> if (r.rpcName == "ruby_ledger_page") replies.next() else null }
        h.signIn()
        return h
    }

    private fun page(ids: LongRange, next: Long?, balance: Long = 125, day: String = "2026-12-06"): MeReply =
        MeReply.Json(
            """{"status":"ok","balance":$balance,"items":[""" +
                ids.reversed().joinToString(",") { """{"id":$it,"kst_day":"$day","delta":${if (it % 2 == 0L) 5 else -3},"kind":"ultra","label":"줄 $it"}""" } +
                """],"next_before_id":${next ?: "null"}}""",
        )

    @Test
    fun aServerWithoutTheFunctionSaysSoonNotFailedAndAsksAgainNextTime() = runTest {
        val replies = Replies()
        val h = rig(replies)
        val ledger = h.store.rubyLedger
        assertEquals(RubyLedgerPhase.idle, ledger.phase)
        ledger.open()
        assertEquals(RubyLedgerPhase.loading, ledger.phase)
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.unavailable, ledger.phase)
        assertEquals(emptyList(), ledger.items)
        assertEquals(1, h.server.count(rpc))
        assertEquals(listOf("""{"p_limit":30}"""), h.server.bodies(rpc), "첫 쪽은 커서를 싣지 않는다")

        // 기준선: 서버가 올라온 뒤 다시 열면 선다.
        replies.queue += page(91L..100L, next = 91)
        ledger.open()
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.loaded, ledger.phase)
        assertEquals(2, h.server.count(rpc), "닫았다 열면 다시 묻는다")
        assertEquals(125L, ledger.balance)
        assertEquals((100L downTo 91L).toList(), ledger.items.map { it.id })
        assertTrue(ledger.hasMore)
        h.assertClean()
    }

    @Test
    fun nextPagesFollowTheServerCursorUntilItSaysTheEnd() = runTest {
        val replies = Replies()
        replies.queue += page(91L..100L, next = 91)
        // 서버가 경계 줄을 한 번 더 줘도(91) 한 번만 보인다.
        replies.queue += page(81L..91L, next = 81)
        replies.queue += page(75L..81L, next = null)
        val h = rig(replies)
        val ledger = h.store.rubyLedger
        ledger.open()
        advanceUntilIdle()

        ledger.loadMore()
        assertTrue(ledger.isLoadingMore)
        ledger.loadMore() // 날아가는 동안 겹쳐 부르지 않는다
        advanceUntilIdle()
        ledger.loadMore()
        advanceUntilIdle()
        assertEquals(
            listOf("""{"p_limit":30}""", """{"p_before_id":91,"p_limit":30}""", """{"p_before_id":81,"p_limit":30}"""),
            h.server.bodies(rpc),
        )
        assertEquals((100L downTo 75L).toList(), ledger.items.map { it.id }, "같은 id 는 한 번만, 순서는 서버 그대로")
        assertFalse(ledger.hasMore)

        // 끝 — 더 묻지 않는다.
        ledger.loadMore()
        advanceUntilIdle()
        assertEquals(3, h.server.count(rpc))
        h.assertClean()
    }

    @Test
    fun aFailedNextPageWaitsForRetryAndAFailedFirstPageKeepsWhatWasShown() = runTest {
        val replies = Replies()
        replies.queue += MeReply.serverDown
        replies.queue += page(91L..100L, next = 91)
        replies.queue += MeReply.Offline
        replies.queue += page(81L..90L, next = null)
        val h = rig(replies)
        val ledger = h.store.rubyLedger

        ledger.open()
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.failed, ledger.phase, "첫 쪽 실패는 '못 불러왔어요'('볼 수 없어요'가 아니다)")
        ledger.open() // [다시 시도]
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.loaded, ledger.phase)

        ledger.loadMore()
        advanceUntilIdle()
        assertTrue(ledger.moreFailed)
        assertEquals(10, ledger.items.size, "실패가 받아 둔 줄을 지우지 않는다")
        ledger.loadMore() // 화면이 끝 근처라고 또 불러도 저절로 다시 묻지 않는다
        advanceUntilIdle()
        assertEquals(3, h.server.count(rpc))
        ledger.retryMore()
        advanceUntilIdle()
        assertFalse(ledger.moreFailed)
        assertEquals(4, h.server.count(rpc))
        assertEquals(20, ledger.items.size)

        // 다시 열었는데 실패 — 받아 둔 줄은 그대로(빈 화면으로 떨어지지 않는다).
        replies.queue += MeReply.serverDown
        ledger.open()
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.loaded, ledger.phase)
        assertEquals(20, ledger.items.size)
        h.assertClean()
    }

    @Test
    fun openingTwiceWhileLoadingAsksOnce() = runTest {
        val gate = CompletableDeferred<Unit>()
        val replies = Replies()
        replies.queue += MeReply.Gate(gate, page(91L..100L, next = null))
        val h = rig(replies)
        val ledger = h.store.rubyLedger
        ledger.open()
        runCurrent()
        ledger.open()
        runCurrent()
        assertEquals(1, h.server.count(rpc))
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.loaded, ledger.phase)
        h.assertClean()
    }

    @Test
    fun signOutDropsALateAnswerAndResetEmptiesTheList() = runTest {
        val gate = CompletableDeferred<Unit>()
        val replies = Replies()
        replies.queue += page(91L..100L, next = 91)
        replies.queue += MeReply.Gate(gate, page(81L..90L, next = null, balance = 999))
        val h = rig(replies)
        val ledger = h.store.rubyLedger
        ledger.open()
        advanceUntilIdle()
        ledger.loadMore()
        runCurrent()
        assertTrue(ledger.isLoadingMore)

        h.sessionStore.signOut()
        h.store.reset() // 앱 모델이 세대가 오른 뒤 부르는 자리
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(RubyLedgerPhase.idle, ledger.phase)
        assertEquals(emptyList(), ledger.items, "앞 계정의 내역이 남지 않는다")
        assertNull(ledger.balance)
        assertFalse(ledger.hasMore)
        assertFalse(ledger.isLoadingMore)

        // 로그아웃 상태에서는 묻지 않는다.
        ledger.open()
        advanceUntilIdle()
        assertEquals(2, h.server.count(rpc))
        h.assertClean()
    }
}
