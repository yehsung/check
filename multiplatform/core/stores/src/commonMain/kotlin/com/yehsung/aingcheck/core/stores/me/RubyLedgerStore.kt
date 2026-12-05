// 〔판 13 · A02〕 본인 루비 내역 — 결재 #d_KHHsREmO0EVL 추천 11 A02 · 계약 .claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md
//
// 지키는 다섯:
//  ① 서버를 부르는 자리는 셋 — 화면이 설 때 첫 쪽([open]) · 끝에 가까워질 때 다음 쪽([loadMore]) · [다시 시도]. 폴링 없음.
//  ② 다시 열면 첫 쪽부터 다시 받는다(그 사이 생긴 줄이 위에 붙게). 받는 동안 앞서 받은 줄은 그대로 보인다.
//  ③ 함수 없는 서버(옛 서버 · 되돌림 대비 404 · PGRST202 — 운영은 12-06 02:38 적용) → '볼 수 없어요'(오류가 아니다). 다음 열기에서 다시 묻는다.
//  ④ 다음 쪽은 받은 next_before_id 그대로 — null 이면 끝. 같은 id 는 한 번만.
//  ⑤ 계정에 묶인다 — 로그아웃 · 계정 바꾸기([reset])에 비우고 날아가던 답은 버린다.
package com.yehsung.aingcheck.core.stores.me

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.fetchRubyLedgerPage
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RubyLedgerItem
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 첫 쪽의 상태. */
enum class RubyLedgerPhase { idle, loading, loaded, failed, unavailable }

class RubyLedgerStore(
    private val context: SessionContext,
    private val scope: CoroutineScope,
    /** 한 쪽 줄 수(서버 기본 30 · 1..100). */
    val pageSize: Int = 30,
) {
    var phase: RubyLedgerPhase by mutableStateOf(RubyLedgerPhase.idle)
        private set

    /** 최신부터(서버 순서). */
    var items: List<RubyLedgerItem> by mutableStateOf(emptyList())
        private set

    /** 첫 쪽이 말한 지금 잔액. */
    var balance: Long? by mutableStateOf(null)
        private set

    /** 다음 쪽 커서(null = 끝 또는 아직 모름 — [hasMore] 로 가른다). */
    var nextBeforeID: Long? by mutableStateOf(null)
        private set

    var hasMore: Boolean by mutableStateOf(false)
        private set

    var isLoadingMore: Boolean by mutableStateOf(false)
        private set

    var moreFailed: Boolean by mutableStateOf(false)
        private set

    /** 첫 쪽을 다시 받는 중(앞서 받은 줄은 그대로 보인다). */
    var isRefreshing: Boolean by mutableStateOf(false)
        private set

    private class Epoch
    private var epoch = Epoch()

    /** 화면이 섰다 · [다시 시도] — 첫 쪽부터 받는다. 이미 받는 중이면 겹쳐 띄우지 않는다. */
    fun open() {
        if (!context.sessionStore.isSignedIn || isRefreshing) return
        // 다음 쪽이 날아가는 중이면 그 답은 버린다(첫 쪽이 목록을 새로 세운다).
        epoch = Epoch()
        isLoadingMore = false
        moreFailed = false
        isRefreshing = true
        if (phase != RubyLedgerPhase.loaded) phase = RubyLedgerPhase.loading
        val owner = epoch
        val generation = context.generation
        val service = context.service
        scope.launch {
            val page = try {
                context.withSessionRetry { s -> service.fetchRubyLedgerPage(s.accessToken, null, pageSize) }
            } catch (_: Throwable) {
                if (owner !== epoch || generation != context.generation) return@launch
                isRefreshing = false
                if (phase != RubyLedgerPhase.loaded) phase = RubyLedgerPhase.failed
                return@launch
            }
            if (owner !== epoch || generation != context.generation) return@launch
            isRefreshing = false
            when {
                page == null -> {
                    items = emptyList()
                    balance = null
                    hasMore = false
                    nextBeforeID = null
                    phase = RubyLedgerPhase.unavailable
                }
                RPCStatus.isOK(page.status) -> {
                    items = distinct(page.items.orEmpty())
                    balance = page.balance
                    nextBeforeID = page.nextBeforeId
                    hasMore = page.nextBeforeId != null
                    phase = RubyLedgerPhase.loaded
                }
                else -> if (phase != RubyLedgerPhase.loaded) phase = RubyLedgerPhase.failed
            }
        }
    }

    /** 목록 끝에 가까워졌다 — 다음 쪽. 끝 · 받는 중 · 첫 쪽 전 · 실패 뒤(누를 때까지)는 부르지 않는다. */
    fun loadMore() {
        if (phase != RubyLedgerPhase.loaded || !hasMore || isLoadingMore || isRefreshing || moreFailed) return
        val cursor = nextBeforeID ?: return
        fetchMore(cursor)
    }

    /** 다음 쪽 실패 줄의 [다시 시도]. */
    fun retryMore() {
        if (!moreFailed) return
        moreFailed = false
        loadMore()
    }

    private fun fetchMore(cursor: Long) {
        isLoadingMore = true
        val owner = epoch
        val generation = context.generation
        val service = context.service
        scope.launch {
            val page = try {
                context.withSessionRetry { s -> service.fetchRubyLedgerPage(s.accessToken, cursor, pageSize) }
            } catch (_: Throwable) {
                if (owner !== epoch || generation != context.generation) return@launch
                isLoadingMore = false
                moreFailed = true
                return@launch
            }
            if (owner !== epoch || generation != context.generation) return@launch
            isLoadingMore = false
            when {
                page == null -> {
                    // 함수가 그 사이 없어졌다 — 받은 줄은 두고 더 묻지 않는다.
                    hasMore = false
                    nextBeforeID = null
                }
                RPCStatus.isOK(page.status) -> {
                    items = distinct(items + page.items.orEmpty())
                    nextBeforeID = page.nextBeforeId
                    hasMore = page.nextBeforeId != null
                }
                else -> moreFailed = true
            }
        }
    }

    fun reset() {
        epoch = Epoch()
        phase = RubyLedgerPhase.idle
        items = emptyList()
        balance = null
        nextBeforeID = null
        hasMore = false
        isLoadingMore = false
        moreFailed = false
        isRefreshing = false
    }

    private fun distinct(list: List<RubyLedgerItem>): List<RubyLedgerItem> {
        val seen = HashSet<Long>()
        return list.filter { seen.add(it.id) }
    }
}
