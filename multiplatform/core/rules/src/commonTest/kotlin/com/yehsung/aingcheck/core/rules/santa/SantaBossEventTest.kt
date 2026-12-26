// 원본: Tests/checkTests/SantaBossEventTests.swift @ bdf194765(맥 — 같은 값을 잰다)
package com.yehsung.aingcheck.core.rules.santa

import com.yehsung.aingcheck.core.rules.character.CharacterCatalog
import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 산타 보스전(12-21 · 대표 #d_DsRR0MIxBrlY) 공용 규칙 — 서버 읽기 · 입구 판정 · 다리 글 · 기간 글 · 능력 번호 15 · 산타 잠긴 칸.
 *
 * 없으면 어떤 결함이 초록으로 지나가는가:
 *  · 서버가 꺼 둔(off) · 업데이트 필요 · 기간 밖 행사에 입구가 선다 → `entryRule`.
 *  · 시작 표가 없거나 모르는 실패 낱말을 웹이 못 그린다 → `startStatusFolds`.
 *  · 첫 잡기 답이 유실된 재시도(bad_token + owned)를 웹에 그대로 못 넘긴다 → `parsesClearAfterLostReply`.
 *  · '1월 5일 00:00' 끝을 '1월 5일까지'로 말한다(하루 더 남은 줄 안다) → `untilLabel`.
 *  · 보스전 화면이 없는 조립이 15 를 말해 산타 칸이 '잡으면 받아요'로 선다 → `protocolFifteen`.
 *  · 맥과 다른 글자 · 키 · 본문을 서버 · 웹에 보낸다 → `bridge` · `requestBodies` · `sameCopyAsMac`.
 */
class SantaBossEventTest {
    @Test
    fun parsesState() {
        val r = assertNotNull(
            SantaBossWire.parse(
                """{"status":"ok","key":"xmas2026_santa","state":"open","off":false,"character_id":"aing_santa",
                   "starts_at":"2026-12-22T18:00:00+09:00","ends_at":"2027-01-05T00:00:00+09:00","owned":false,"tries":3,
                   "needs_update":false,"min_protocol":15,"server_now":"2026-12-23T10:11:12.345+09:00"}""",
            ),
        )
        assertTrue(r.status == "ok" && r.state.phase == SantaBossState.Phase.open && !r.state.off && r.state.tries == 3 && !r.state.owned)
        assertTrue(r.state.characterID == "aing_santa" && r.state.startsAt != null && r.state.endsAt != null && r.state.serverNow != null)
        val empty = assertNotNull(SantaBossWire.parse("{}"))
        assertTrue(empty.state.phase == SantaBossState.Phase.none && !empty.state.isOpen && empty.token == null && empty.state.characterID == SantaBoss.characterID)
        assertNull(SantaBossWire.parse("[1,2]"))
        assertNull(SantaBossWire.parse("not json"))
        // 숫자 글자도 수로 · 불은 수가 아니다 · 모르는 단계는 none.
        val loose = assertNotNull(SantaBossWire.parse("""{"tries":"7","owned":"true","off":1,"state":"weird"}"""))
        assertEquals(7, loose.state.tries)
        assertFalse(loose.state.owned, "글자 'true' 는 불이 아니다(맥 as? Bool 과 같다)")
        assertFalse(loose.state.off)
        assertEquals(SantaBossState.Phase.none, loose.state.phase)
    }

    @Test
    fun entryRule() {
        val open = SantaBossState(SantaBossState.Phase.open)
        assertTrue(open.isEntryOpen { false })
        assertFalse(open.isEntryOpen { it == GameSwitchKeys.santaBoss })
        assertTrue(open.isEntryOpen { it == GameSwitchKeys.hill || it == GameSwitchKeys.tank })
        for (phase in listOf(SantaBossState.Phase.none, SantaBossState.Phase.soon, SantaBossState.Phase.ended)) {
            assertFalse(SantaBossState(phase).isEntryOpen { false }, phase.name)
        }
        assertFalse(SantaBossState(SantaBossState.Phase.open, off = true).isEntryOpen { false })
        assertFalse(SantaBossState(SantaBossState.Phase.open, needsUpdate = true).isEntryOpen { false })
    }

    @Test
    fun startStatusFolds() {
        val ok = assertNotNull(SantaBossWire.parse("""{"status":"ok","state":"open","token":"t-1","expires_at":"2026-12-23T10:41:12+09:00","tries":4,"owned":true}"""))
        assertTrue(ok.token == "t-1" && ok.state.tries == 4 && ok.state.owned)
        for (s in listOf("not_open", "closed", "game_off", "needs_update")) assertEquals(s, SantaBossWire.startFailureStatus(s))
        for (s in listOf("", "hidden", "weird", "ok")) assertEquals("net", SantaBossWire.startFailureStatus(s))
    }

    @Test
    fun parsesClearAfterLostReply() {
        for (s in listOf("ok", "already", "bad_token", "too_fast", "expired", "closed", "hidden", "not_open", "needs_update")) {
            assertEquals(s, SantaBossWire.clearStatus(s))
        }
        assertEquals("net", SantaBossWire.clearStatus(""))
        assertEquals("net", SantaBossWire.clearStatus("boom"))
        val lost = assertNotNull(SantaBossWire.parse("""{"status":"bad_token","state":"open","owned":true,"claimed_now":[]}"""))
        assertTrue(lost.status == "bad_token" && lost.state.owned)
        val got = assertNotNull(SantaBossWire.parse("""{"status":"ok","state":"open","owned":true,"claimed_now":[{"key":"xmas2026_santa","character_id":"aing_santa"}]}"""))
        assertEquals(listOf("aing_santa"), got.claimedCharacterIDs)
    }

    @Test
    fun untilLabel() {
        assertEquals("1월 4일까지", SantaBossWire.untilLabel(SantaBossWire.date("2027-01-05T00:00:00+09:00")))
        assertEquals("1월 5일까지", SantaBossWire.untilLabel(SantaBossWire.date("2027-01-05T18:00:00+09:00")))
        assertEquals("1월 4일까지", SantaBossWire.untilLabel(SantaBossWire.date("2027-01-04T15:00:00Z")), "= 1월 5일 00:00 KST")
        assertEquals("12월 31일까지", SantaBossWire.untilLabel(SantaBossWire.date("2027-01-01T00:00:00+09:00")), "해 넘김")
        assertEquals("2월 29일까지", SantaBossWire.untilLabel(SantaBossWire.date("2028-02-29T12:00:00+09:00")), "윤일")
        assertEquals("1월 4일까지", SantaBossWire.untilLabel(SantaBossWire.date("2027-01-05T00:00:00.500+09:00")), "소수초는 보지 않는다(맥 dateComponents 초 단위와 같다)")
        assertEquals("", SantaBossWire.untilLabel(null))
    }

    @Test
    fun bridge() {
        assertEquals(SantaBossBridge.Inbound.Ready, SantaBossBridge.parse("""{"t":"ready"}"""))
        assertEquals(SantaBossBridge.Inbound.Close, SantaBossBridge.parse("""{"t":"close"}"""))
        assertEquals(SantaBossBridge.Inbound.Start(7), SantaBossBridge.parse("""{"t":"start","req":7}"""))
        assertEquals(
            SantaBossBridge.Inbound.Clear(mapOf("hits" to 61, "shots" to 80, "hearts" to 3, "client_ms" to 41230)),
            SantaBossBridge.parse("""{"t":"clear","stats":{"hits":61,"shots":80,"hearts":3,"client_ms":41230,"evil":9,"neg":-1}}"""),
        )
        assertEquals(SantaBossBridge.Inbound.Clear(mapOf("hits" to 0)), SantaBossBridge.parse("""{"t":"clear","stats":{"hits":-5}}"""))
        assertNull(SantaBossBridge.parse("""{"t":"hack"}"""))
        assertNull(SantaBossBridge.parse("{bad"))
        val boot = Json.parseToJsonElement(SantaBossBridge.boot(platform = "android", touch = true, owned = true, tries = 2, until = "1월 4일까지")).jsonObject
        assertEquals("boot", boot["t"]!!.jsonPrimitive.content)
        assertEquals("android", boot["platform"]!!.jsonPrimitive.content)
        assertEquals("true", boot["touch"]!!.jsonPrimitive.content)
        assertEquals("true", boot["owned"]!!.jsonPrimitive.content)
        assertEquals("2", boot["tries"]!!.jsonPrimitive.content)
        assertEquals("1월 4일까지", boot["until"]!!.jsonPrimitive.content)
        val fail = SantaBossBridge.started(req = 3, ok = false, status = "game_off", tries = null, owned = null)
        assertEquals("""{"ok":false,"req":3,"status":"game_off","t":"started"}""", fail)
        assertEquals("""{"ok":true,"owned":false,"req":4,"t":"started","tries":5}""", SantaBossBridge.started(req = 4, ok = true, status = "ok", tries = 5, owned = false))
        assertEquals("""{"owned":true,"status":"ok","t":"cleared"}""", SantaBossBridge.cleared(status = "ok", owned = true))
        assertEquals("""window.SantaBoss&&window.SantaBoss.onHost({"t":"pause"});""", SantaBossBridge.script(SantaBossBridge.pause))
    }

    @Test
    fun requestBodies() {
        assertEquals("""{"p_key":"xmas2026_santa","p_protocol":15}""", SantaBossWire.requestBody(15).toString())
        assertEquals(
            """{"p_key":"xmas2026_santa","p_protocol":15,"p_stats":{"client_ms":1,"hits":2},"p_token":"t"}""",
            SantaBossWire.clearBody("t", 15, mapOf("hits" to 2, "client_ms" to 1)).toString(),
        )
    }

    @Test
    fun protocolFifteen() {
        assertEquals(ShopWire.snowmanShowcaseProtocol + 1, ShopWire.santaBossProtocol)
        val all = (CharacterCatalog.builtIns.map { it.id } + ShopWire.remoteArtCharacterIDs + ShopWire.robotCharacterID).toSet()
        val base = ShopWire.protocolVersion(all)
        assertEquals(ShopWire.snowmanShowcaseProtocol, base, "판 16 이후 모든 그림 = 14")
        assertEquals(15, ShopWire.protocolVersion(all, santaBossScreen = true))
        assertEquals(base, ShopWire.protocolVersion(all, santaBossScreen = false))
        assertTrue(ShopWire.protocolVersion(listOf("robot"), santaBossScreen = true) < 15, "건너뛰기 없음")
    }

    @Test
    fun santaIsBossRewardLockedCard() {
        assertTrue(CharacterCatalog.isMissionRewardBuiltIn("aing_santa"))
        assertTrue(CharacterCatalog.isSantaBossReward("aing_santa"))
        assertFalse(CharacterCatalog.isSantaBossReward("aing_reindeer"))
        assertEquals("산타 보스전", CharacterCatalog.missionRewardLockedCaption("aing_santa"))
        assertTrue(SantaBossCopy.lockedHint in CharacterCatalog.missionRewardLockedHints)
        assertEquals(GameSwitchKeys.santaBoss, GameSwitchKeys.all[20], "서버 game_switch_keys() 21번째")
    }

    /**
     * 행사가 끝나면(2027-01-07 00:00 KST) 잠긴 산타 칸이 '잡으면 받아요'라고 하지 않는다 — 이제 얻는 길이 없다(두 폰 같은 글 · 같은 순간).
     * 빨강 만들기: `CharacterCatalog.missionRewardLockedHint` 의 산타 줄을 `SantaBossCopy.lockedHint` 로 되돌린다.
     */
    @Test
    fun lockedSantaStopsPromisingWhenTheEventIsOver() {
        assertEquals(1_799_247_600.0, SantaBoss.endsAt.timeIntervalSince1970)
        assertEquals(SantaBossWire.date("2027-01-07T00:00:00+09:00"), SantaBoss.endsAt)
        val last = SantaBoss.endsAt.addingTimeInterval(-1.0)
        assertEquals("산타 보스를 잡으면 받아요", CharacterCatalog.missionRewardLockedHint("aing_santa", last), "1월 6일 밤까지는 지금 글")
        assertEquals("2026 크리스마스 이벤트 보상이에요", CharacterCatalog.missionRewardLockedHint("aing_santa", SantaBoss.endsAt), "1월 7일 00:00 부터")
        assertTrue(SantaBossCopy.lockedHintAfter in CharacterCatalog.missionRewardLockedHints)
    }

    @Test
    fun sameCopyAsMac() {
        assertEquals("산타 보스전", SantaBossCopy.title)
        assertEquals("잡으면 내 캐릭터가 돼요", SantaBossCopy.subtitle)
        assertEquals("이미 잡았어요", SantaBossCopy.subtitleOwned)
        assertEquals("도전", SantaBossCopy.play)
        assertEquals("산타 보스를 잡으면 받아요", SantaBossCopy.lockedHint)
        assertEquals("xmas2026_santa", SantaBoss.eventKey)
        assertEquals("aing_santa", SantaBoss.characterID)
        assertEquals("santa_boss", GameSwitchKeys.santaBoss)
        assertEquals(listOf(1_000L, 3_000L), SantaBoss.clearRetryDelaysMs)
    }
}
