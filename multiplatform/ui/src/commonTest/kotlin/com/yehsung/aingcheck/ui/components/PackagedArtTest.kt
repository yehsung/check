// 원본: 없음 — 〔판 14 · #d_5JD3HtxWKRDU〕 출시 판 그림 이름 고르기(PNG 이름 → 없으면 같은 자리 .webp).
package com.yehsung.aingcheck.ui.components

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class PackagedArtTest {
    // 없으면: 출시 판(그림이 .webp 로만 실림)에서 캐릭터 · 이모티콘 · 뽑기 · 후광이 모두 빈칸으로 떨어지거나 · 개발 판(PNG)에서 WebP 를 먼저 찾느라 헛돈다.
    @Test
    fun pngNameFirstThenWebpSibling() {
        assertEquals(listOf("files/art/ruby.png", "files/art/ruby.webp"), PackagedArt.candidates("files/art/ruby.png"))
        assertEquals(listOf("files/characters/portraits.txt"), PackagedArt.candidates("files/characters/portraits.txt"))
        assertEquals(listOf("aing-bake/aing-gold/S-rest-0.webp"), PackagedArt.candidates("aing-bake/aing-gold/S-rest-0.webp"))

        val shipped = mapOf("files/art/ruby.webp" to "W")
        assertEquals("W", PackagedArt.firstOrNull("files/art/ruby.png") { shipped[it] }, "출시 판: PNG 가 없으면 WebP")
        val dev = mapOf("files/art/ruby.png" to "P", "files/art/ruby.webp" to "W")
        assertEquals("P", PackagedArt.firstOrNull("files/art/ruby.png") { dev[it] }, "둘 다 있으면 PNG 이름이 먼저")
        assertNull(PackagedArt.firstOrNull("files/art/none.png") { dev[it] })
    }
}
