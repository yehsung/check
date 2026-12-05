// 계약: .claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md (판 13 · A02 본인 루비 내역)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.RubyLedgerPage
import com.yehsung.aingcheck.core.wire.models.RubyLedgerPageRequest

const val RUBY_LEDGER_PAGE_PATH = "/rest/v1/rpc/ruby_ledger_page"

/**
 * 내역 한 쪽(최신부터 — id 내림차순). [beforeID] null = 첫 쪽, 아니면 받은 `next_before_id` 그대로. [limit] 은 1..100 으로 조인다.
 * 함수가 없는 서버(옛 서버 · 되돌림 대비 404 · PGRST202)면 **null**("볼 수 없어요"). 그 밖 오류는 던진다.
 */
suspend fun SupabaseWorkService.fetchRubyLedgerPage(accessToken: String, beforeID: Long?, limit: Int): RubyLedgerPage? =
    groupLayerRPC(
        RUBY_LEDGER_PAGE_PATH,
        encode(RubyLedgerPageRequest.serializer(), RubyLedgerPageRequest(beforeID, limit.coerceIn(1, 100))),
        accessToken, RubyLedgerPage.serializer(),
    )
