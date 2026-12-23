// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 번호 13 · 원격 그림 받기 판정(세 기기가 같은 표로 옮긴다 — android-v14-a13-done.md).
package com.yehsung.aingcheck.core.rules.character

import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import com.yehsung.aingcheck.core.wire.character.RemoteArtCharacters
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SnowmanRemoteArtRulesTest {
    /** 판 13 Android 그림(번호 12) — 판 9 집합 + 순록. */
    private val v13 = setOf(
        "aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "fox", "ghost", "jellyfish", "robot", "shiba", "squirrel",
        "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
    )

    @Test
    fun thirteenMeansReindeerAndEverythingBeforeItPlusTheSnowman() {
        assertEquals(13, ShopWire.snowmanProtocol)
        assertEquals(listOf("aing_snowman"), ShopWire.snowmanCharacterIDs)
        assertEquals(listOf("aing_snowman"), ShopWire.remoteArtCharacterIDs, "원격 그림 목록 = 눈사람 하나(Storage 폴더 snowman 과 짝)")
        assertEquals(12, ShopWire.protocolVersion(v13), "판 13 그림 = 12")
        // 〔판 16〕 이 빌드는 눈사람 잠긴 칸 글자도 알아 13 자리에서 14 를 말한다(눈사람 행은 min_protocol 14 — 13 판은 '뽑기 전용'으로 잘못 그린다).
        assertEquals(14, ShopWire.snowmanShowcaseProtocol)
        assertEquals(14, ShopWire.protocolVersion(v13 + "aing_snowman"), "번들 ∪ 원격 눈사람 = 14(판 16 — 판 14 · 15 는 13)")
        assertEquals(ShopWire.santaProtocol, ShopWire.protocolVersion(v13 - "aing_reindeer" + "aing_snowman"), "누적 — 순록이 없으면 눈사람이 있어도 11")
        assertEquals(ShopWire.legacyProtocol, ShopWire.protocolVersion(setOf("aing_snowman")), "눈사람 하나만으로는 아무 번호에도 닿지 않는다")
    }

    @Test
    fun theStorageObjectsAreNeutralAndNegativeUnderTheSnowmanFolder() {
        val snowman = RemoteArtCharacters.snowman
        assertEquals("aing_snowman", snowman.id)
        assertEquals("눈사람 아잉이", snowman.displayName)
        assertEquals(listOf("neutral", "negative"), RemoteArtCharacters.pictureNames, "순록 번들 이름의 mood 둘과 같다")
        assertEquals(
            listOf("game-art/snowman/neutral.png", "game-art/snowman/negative.png"),
            RemoteArtCharacters.pictureNames.map { RemoteArtCharacters.publicObjectPath(snowman, it) },
        )
        assertEquals(snowman, RemoteArtCharacters.entry("aing_snowman"))
        assertNull(RemoteArtCharacters.entry(" aing_snowman"), "공백 · 대소문자를 봐주지 않는다")
        assertNull(RemoteArtCharacters.entry("AING_SNOWMAN"))
        assertNull(RemoteArtCharacters.entry("aing_reindeer"), "순록은 번들 그림이다")
    }

    @Test
    fun onlyAUsable200ReplacesTheCacheAnd404KeepsIt() {
        val keep = RemoteCharacterArtOutcome.keep
        val replace = RemoteCharacterArtOutcome.replace
        assertEquals(replace, RemoteCharacterArtRules.outcome(200, 300_000, 512 to 512), "512 정사각")
        assertEquals(replace, RemoteCharacterArtRules.outcome(200, 40_000, 192 to 192), "앱 초상 최소 192")
        assertEquals(keep, RemoteCharacterArtRules.outcome(200, 40_000, 191 to 191), "192 미만")
        assertEquals(keep, RemoteCharacterArtRules.outcome(200, 300_000, 512 to 400), "정사각이 아니다")
        assertEquals(keep, RemoteCharacterArtRules.outcome(200, 300_000, null), "깨진 그림")
        assertEquals(keep, RemoteCharacterArtRules.outcome(200, 0, 512 to 512), "빈 본문")
        assertEquals(keep, RemoteCharacterArtRules.outcome(200, RemoteCharacterArtRules.maxBytes + 1, 512 to 512), "너무 크다")
        assertEquals(keep, RemoteCharacterArtRules.outcome(304, 0, null), "그대로")
        assertEquals(keep, RemoteCharacterArtRules.outcome(404, 120, null), "404 에도 받아 둔 그림을 지우지 않는다(아잉 큐브 그림과 다르다)")
        assertEquals(keep, RemoteCharacterArtRules.outcome(404, 300_000, 512 to 512), "읽히는 그림이 실린 404(앞단 오류 그림)도 바꾸지 않는다 — 200 만")
        assertEquals(keep, RemoteCharacterArtRules.outcome(206, 300_000, 512 to 512), "일부 응답")
        assertEquals(keep, RemoteCharacterArtRules.outcome(500, 0, null))
        assertEquals(keep, RemoteCharacterArtRules.outcome(403, 0, null))
    }
}
