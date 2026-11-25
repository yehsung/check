// 계약: server-contract.md §3-9 `duel_quick_phrases()` · §13-6 A(legacy 에서도 ok) · §13-1 #17(판 안 글은 빠른 문구만 — DU-06)
//       · 서버 초안 duel/server-drafts/20261127100551_g1_05b_duel_quick_phrases.sql · 맥 restructure/duel-1126 DuelQuickPhrases.swift
package com.yehsung.aingcheck.core.wire.games

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import com.yehsung.aingcheck.core.wire.models.lossyRows
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

// 판 안 빠른 문구(서버 정본 표 `duel_quick_phrases` 의 켜진 줄, sort 순). 오목은 `kind:'quick'` + **id** 를 보내고(서버 표 CHECK 가 코드만 받는다),
// 알까기는 본문 하나뿐인 채팅이라 **글**을 보낸다(서버는 id·글 둘 다 받아 글로 저장). id 는 오목 코드 여덟(hi·gg·nice·hurry·sorry·think·oops·rematch)
// 안에서만 생긴다(초안 CHECK `duel_quick_phrases_id_gomoku`) — 받는 쪽이 모르는 코드는 지금처럼 한 줄로 접는다.

/** 빠른 문구 한 줄(`{id, text}`). 둘 다 빈 글이 아니어야 한 줄이다. */
@Serializable(with = DuelQuickPhrase.Serializer::class)
data class DuelQuickPhrase(val id: String, val text: String) {
    object Serializer : SwiftDecodableSerializer<DuelQuickPhrase>("DuelQuickPhrase") {
        override fun deserialize(decoder: Decoder): DuelQuickPhrase {
            val c = SwiftDecoding.keyed(decoder)
            return DuelQuickPhrase(id = c.string("id"), text = c.string("text"))
        }
    }
}

/**
 * `duel_quick_phrases()` 응답 `{status, items:[{id, text}]}`. 줄 하나가 깨져도(키 없음 · 글자 아님 · 빈 글) 나머지는 산다.
 * status 는 열린 낱말(String) — `ok` · `unauthorized`. 칸이 없으면 null.
 */
@Serializable(with = DuelQuickPhrasesResponse.Serializer::class)
data class DuelQuickPhrasesResponse(val status: String? = null, val items: List<DuelQuickPhrase> = emptyList()) {
    object Serializer : SwiftDecodableSerializer<DuelQuickPhrasesResponse>("DuelQuickPhrasesResponse") {
        override fun deserialize(decoder: Decoder): DuelQuickPhrasesResponse {
            val c = SwiftDecoding.keyed(decoder)
            val rows = c.lossyRows("items", DuelQuickPhrase.Serializer) ?: emptyList()
            return DuelQuickPhrasesResponse(
                status = c.lossyString("status"),
                items = rows.filter { it.id.isNotEmpty() && it.text.isNotEmpty() },
            )
        }
    }
}
