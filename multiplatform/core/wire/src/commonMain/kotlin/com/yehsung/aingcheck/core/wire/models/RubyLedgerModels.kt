// 계약: .claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md (서버 안정화 12-06 · 결재 #d_KHHsREmO0EVL 추천 11 A02)
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.json.JsonObject

// 〔판 13 · A02〕 본인 루비 내역. 응답 칸은 전부 lossy, 줄의 필수는 id 하나(없으면 그 줄을 버린다 — 다음 쪽 커서라서).

/** `ruby_ledger_page` 본문. [pBeforeId] null = 첫 쪽(키째 빠진다 — 서버 기본값 null). [pLimit] 1..100(서버도 조인다). */
@Serializable
data class RubyLedgerPageRequest(
    @SerialName("p_before_id") val pBeforeId: Long?,
    @SerialName("p_limit") val pLimit: Int,
)

/** `ruby_ledger_page` 응답 — `ok` · `unauthorized`(그때 다른 칸 없음). [nextBeforeId] null = 끝. */
@Serializable(with = RubyLedgerPage.Serializer::class)
data class RubyLedgerPage(
    val status: String? = null,
    val balance: Long? = null,
    val items: List<RubyLedgerItem>? = null,
    val nextBeforeId: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<RubyLedgerPage>("RubyLedgerPage") {
        override fun deserialize(decoder: Decoder): RubyLedgerPage {
            val c = SwiftDecoding.keyed(decoder)
            return RubyLedgerPage(
                status = c.lossyString("status"),
                balance = c.lossyLong("balance"),
                items = c.lossyRows("items", RubyLedgerItem.serializer()),
                nextBeforeId = c.lossyBigint("next_before_id"),
            )
        }
    }
}

/**
 * 내역 한 줄. [label] 은 서버가 만든 한국어 한 줄(모르는 [kind] 도 이것만 그리면 된다). [delta] 부호가 받음(+)/씀(−).
 * [extra] 는 kind 마다 다른 안전한 칸(없을 수 있음 — 모르는 칸은 버린다).
 */
@Serializable(with = RubyLedgerItem.Serializer::class)
data class RubyLedgerItem(
    val id: Long,
    val at: String? = null,
    val kstDay: String? = null,
    val delta: Long? = null,
    val balanceAfter: Long? = null,
    val kind: String? = null,
    val game: String? = null,
    val label: String? = null,
    val extra: JsonObject? = null,
) {
    object Serializer : SwiftDecodableSerializer<RubyLedgerItem>("RubyLedgerItem") {
        override fun deserialize(decoder: Decoder): RubyLedgerItem {
            val c = SwiftDecoding.keyed(decoder)
            return RubyLedgerItem(
                id = c.requiredBigint("id"),
                at = c.lossyString("at"),
                kstDay = c.lossyString("kst_day"),
                delta = c.lossyLong("delta"),
                balanceAfter = c.lossyLong("balance_after"),
                kind = c.lossyString("kind"),
                game = c.lossyString("game"),
                label = c.lossyString("label"),
                extra = c.raw("extra") as? JsonObject,
            )
        }
    }
}
