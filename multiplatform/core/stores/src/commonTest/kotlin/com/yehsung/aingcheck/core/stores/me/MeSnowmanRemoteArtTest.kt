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
    fun theBuildWithTheRemoteSnowmanSaysFourteenAndWithoutItTwelve() = runTest {
        // 〔판 16〕 눈사람 잠긴 칸 글자를 알아 14(판 14 · 15 는 13). 눈사람 행은 서버에서 min_protocol 14 — 13 판에는 칸이 안 온다.
        for ((drawable, expected) in listOf(v14 to 14L, v13 to 12L, v14 - "aing_reindeer" to 11L)) {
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
        assertEquals(snowman, MeCharacterCards.equippedID(snowman, takesDrinkGift = true), "Android(번호 13 이상) — 접지 않는다")
        assertEquals(MeCharacterCards.aingID, MeCharacterCards.equippedID(snowman, takesDrinkGift = false), "Windows v1(번호 4) — 0.3.73 처럼 아잉으로 접는다")
        h.assertClean()
    }

    // MARK: 〔판 16 · #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자"〕 잠긴 칸 '1월 공개 예정'

    private val showcaseRow = """{"id":"$snowman","price":2009,"owned":false,"gacha_only":true,"gift_only":false}"""
    private val p14Shop = """{"ruby_balance":5000,"characters":[""" +
        """{"id":"fox","price":60,"owned":false,"gacha_only":false,"gift_only":false},""" +
        """{"id":"aing_reindeer","price":2008,"owned":false,"gacha_only":true,"gift_only":false},$showcaseRow]}"""

    private fun eventStatus(subtitle: String): String {
        val base = Json.parseToJsonElement(MeFixtures.fixture("_me/rpc.achievements_status.json")).jsonObject.toMutableMap()
        base["event_missions"] = Json.parseToJsonElement(
            """[{"key":"winter2027_work30","character_id":"$snowman","title":"겨울 근무 미션","subtitle":"$subtitle",""" +
                """"target_seconds":108000,"progress_seconds":3600,"starts_at":"2027-01-11T00:00:00+09:00","ends_at":"2027-01-25T00:00:00+09:00",""" +
                """"claim_until":"2027-02-01T00:00:00+09:00","state":"open","achieved":false,"claimed":false,"sort":10}]""",
        )
        return kotlinx.serialization.json.JsonObject(base).toString()
    }

    private fun showcaseHarness(scope: TestScope, status: String? = null) = MeHarness(scope, drawable = v14) { r ->
        when (r.rpcName) {
            "shop_state" -> MeReply.Json(p14Shop)
            "character_gift_pending" -> MeReply.Json("""{"status":"ok","gift":null}""")
            "achievements_status" -> status?.let { MeReply.Json(it) }
            else -> null
        }
    }

    @Test
    fun theSnowmanCellIsLockedUntilJanuaryWithNoWayToBuyOrDraw() = runTest {
        val h = showcaseHarness(this)
        h.signIn()
        h.store.launch { h.store.loadShop() }
        advanceUntilIdle()
        assertTrue(snowman in h.store.shopRows.map { it.id }, "p14 응답의 칸은 선다")
        assertTrue(h.store.isMissionLocked(snowman), "판매 아님 갈래")
        assertFalse(h.store.isGachaOnly(snowman), "'뽑기 전용'이 아니다(서버 gacha_only 는 판매를 막는 표식일 뿐)")
        assertFalse(h.store.isShardOnly(snowman), "조각 교환이 아니다")
        assertFalse(h.store.isGiftOnly(snowman))
        assertNull(h.store.price(snowman), "[구매하기]가 서지 않는다 — 루비가 넉넉해도")
        val status = h.store.missionLockedStatus(snowman)
        assertEquals(MeCharacterTileStatus.MissionLocked("1월 공개 예정", "얻는 방법은 1월에 공개돼요"), status)
        assertEquals(MeCharacterTileStatus.Content.Locked("1월 공개 예정"), status.content, "자물쇠 옆 한 줄 — 루비 값 · 반짝임 없음")
        // 누르면 얻는 길만 말한다 — 고르지도(사기 막대) 기계를 열지도 않는다.
        h.store.selectShopItem(snowman)
        assertNull(h.store.shopSelection)
        assertEquals("얻는 방법은 1월에 공개돼요", h.store.shopNotice)
        advanceUntilIdle()
        assertEquals(emptyList(), h.server.bodies("buy_character"), "사기 요청이 나가지 않는다")
        h.assertClean()
    }

    @Test
    fun aWinterEventRowRewritesTheCellWithoutAnAppUpdate() = runTest {
        val h = showcaseHarness(this, eventStatus("1/11~1/24 근무 30시간이면 받아요"))
        h.signIn()
        h.store.launch { h.store.loadShop() }
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(listOf(snowman), h.store.eventMissionRows.map { it.characterID }, "원격 그림이라 그릴 수 있는 줄")
        assertEquals(MeCharacterTileStatus.MissionLocked("겨울 이벤트", "1/11~1/24 근무 30시간이면 받아요"), h.store.missionLockedStatus(snowman))
        assertEquals("크리스마스 이벤트", h.store.missionLockedStatus("aing_reindeer").caption, "순록 잠긴 칸 글자는 그대로")
        h.assertClean()
    }
}
