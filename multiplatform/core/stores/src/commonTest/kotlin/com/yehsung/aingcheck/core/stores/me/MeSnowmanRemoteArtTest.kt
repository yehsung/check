// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 안드로이드가 먼저(아이폰 · 맥이 같은 시험을 옮긴다 — android-v14-a13-done.md).
// 계약: A13-snowman-winter-event-contract.md '지금 앱 몫' 1 · 3 · 4번 — 앱 혼자 눈사람 칸을 세우지 않는다 · 번호 13 · 시험은 가짜 shop_state 로(칸 있을 때 · 없을 때).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeSnowmanRemoteArtTest {
    private val snowman = "aing_snowman"

    /** 판 13 Android 그림(번호 12) — 판 9 집합 + 순록. */
    private val v13 = MeFixtures.allPortraits + setOf(
        "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
    )

    /** 판 14 Android = 판 13 번들 ∪ 원격 그림 캐릭터(눈사람 — 그리는 코드가 있다는 선언). */
    private val v14 = v13 + ShopWire.remoteArtCharacterIDs

    private fun protocolOf(body: String): Long? = Json.parseToJsonElement(body).jsonObject["p_protocol"]?.jsonPrimitive?.content?.toLong()

    /** 12-08 운영 서버의 꼴 — 눈사람 칸이 없다(명단 · 가격표에 없다). */
    private val todayShop = """{"ruby_balance":30,"characters":[""" +
        """{"id":"fox","price":60,"owned":false,"gacha_only":false,"gift_only":false},""" +
        """{"id":"aing_reindeer","price":2008,"owned":false,"gacha_only":true,"gift_only":false}]}"""

    /** 행사를 연 뒤의 꼴(계약 '앱이 받는 것' 3) — `characters` 맨 끝에 눈사람 칸. */
    private fun eventShop(owned: Boolean) = """{"ruby_balance":30,"characters":[""" +
        """{"id":"fox","price":60,"owned":false,"gacha_only":false,"gift_only":false},""" +
        """{"id":"aing_reindeer","price":2008,"owned":false,"gacha_only":true,"gift_only":false},""" +
        """{"id":"$snowman","price":2009,"owned":$owned,"gacha_only":true,"gift_only":false}]}"""

    private fun harness(scope: TestScope, drawable: Set<String>, shop: String) = MeHarness(scope, drawable = drawable) { r ->
        when (r.rpcName) {
            "shop_state" -> MeReply.Json(shop)
            "character_gift_pending" -> MeReply.Json("""{"status":"ok","gift":null}""")
            else -> null
        }
    }

    @Test
    fun theBuildWithTheRemoteSnowmanSaysThirteenAndWithoutItTwelve() = runTest {
        for ((drawable, expected) in listOf(v14 to 13L, v13 to 12L, v14 - "aing_reindeer" to 11L)) {
            val h = harness(this, drawable, todayShop)
            h.signIn()
            h.store.launch { h.store.loadShop() }
            advanceUntilIdle()
            assertEquals(expected, protocolOf(h.server.bodies("shop_state").first()), "그림 ${drawable.size}: 번호는 누적(순록이 빠지면 눈사람이 있어도 11)")
            h.assertClean()
        }
    }

    @Test
    fun todaysServerAnswerChangesNothingOnScreen() = runTest {
        // 같은 지금 서버 응답(눈사람 칸 없음)에서 판 13 과 판 14 의 상점 · 고르기 목록이 똑같다 — 서버를 읽기 전 자리표시도 같다(앱 혼자 칸을 세우지 않는다).
        val old = harness(this, v13, todayShop)
        val new = harness(this, v14, todayShop)
        assertEquals(old.store.shopRows.map { it.id }, new.store.shopRows.map { it.id }, "읽기 전 상점 자리표시")
        assertEquals(old.store.pickerIDs, new.store.pickerIDs, "읽기 전 고르기 목록")
        assertFalse(snowman in new.store.shopRows.map { it.id })
        assertFalse(snowman in new.store.pickerIDs)
        for (h in listOf(old, new)) {
            h.signIn()
            h.store.launch { h.store.loadShop() }
        }
        advanceUntilIdle()
        assertEquals(old.store.shopRows, new.store.shopRows, "읽은 뒤 상점")
        assertEquals(old.store.pickerIDs, new.store.pickerIDs, "읽은 뒤 고르기")
        assertFalse(snowman in new.store.pickerIDs)
        assertFalse(new.store.isOwned(snowman))
        old.assertClean()
        new.assertClean()
    }

    @Test
    fun aCellTheServerSendsStandsLockedWithTheSnowmansName() = runTest {
        val h = harness(this, v14, eventShop(owned = false))
        h.signIn()
        h.store.launch { h.store.loadShop() }
        advanceUntilIdle()
        assertEquals(snowman, h.store.shopRows.last().id, "칸은 서버가 실어 줄 때만 — 맨 끝")
        assertEquals("눈사람 아잉이", MeCharacterCards.displayName(snowman), "이름은 id 날것이 아니다")
        assertNull(h.store.price(snowman), "살 수 없는 칸(gacha_only — 판매가 아니다)")
        assertFalse(h.store.isUnlocked(snowman), "잠긴 칸")
        assertTrue(snowman in h.store.pickerIDs, "고르기에도 잠긴 칸으로 선다(서버가 준 칸)")
        assertFalse(snowman in MeCharacterCards.knownIDs(true), "자리표시 재료에는 여전히 없다")
        h.assertClean()
    }

    @Test
    fun anOwnerWearsTheSnowmanOnAndroidButWindowsFoldsItToAing() = runTest {
        val h = harness(this, v14, eventShop(owned = true))
        h.signIn()
        h.store.launch { h.store.loadShop() }
        advanceUntilIdle()
        assertTrue(h.store.isOwned(snowman))
        assertTrue(h.store.isUnlocked(snowman))
        assertEquals(snowman, MeCharacterCards.equippedID(snowman, takesDrinkGift = true), "Android(번호 13) — 접지 않는다")
        assertEquals(MeCharacterCards.aingID, MeCharacterCards.equippedID(snowman, takesDrinkGift = false), "Windows v1(번호 4) — 0.3.73 처럼 아잉으로 접는다")
        h.assertClean()
    }
}
