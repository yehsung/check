// 〔판 10 · WP-05〕 판돈 없이(0) — 회귀 그물 · 열거 왕복 · 칩 규칙 · 문구 · 다시 신청(계약 §1-10 · §3-9 · DU-04 · WBS §1-2 '판돈 없이' 문).
//  ① '지금 대결 중' 해석기 셋(오목 · 체스 · 테트리스)이 판돈 0 줄을 카드로 남긴다(전에는 열거 3·5·10 밖이라 줄째 버렸다 — group 모드의 판돈 없는 판이
//     관전 목록에서 사라질 뻔했다). 모르는 값(7)은 여전히 버린다(기준선 — 아래 단언이 늘 참이 되지 않게).
//  ② 열거 일곱이 0 을 왕복한다(rawValue → 열거 → rawValue).
//  ③ '판돈 없이' 칩 = 서버 `stakes` 에 0 ∧ `features.stake_free`. 둘 중 하나라도 없으면 칩 없음(legacy 서버는 0 을 안 내린다).
//  ④ 판돈 0 의 글자에 '+0' · '−0' · '0 걸고' · '판돈 0' · '루비 0' 이 없다(게임 여덟 · 대기방).
//  ⑤ 다시 신청은 0 을 지킨다(p_stake 0). 정지(suspended)는 게임마다 정한 한 줄.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiStake
import com.yehsung.aingcheck.core.stores.chess.ChessPhoneText
import com.yehsung.aingcheck.core.stores.chess.ChessStake
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhoneText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStake
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStake
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.gomoku.HAND_ME
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.decodeJson
import com.yehsung.aingcheck.core.stores.gomoku.handPayload
import com.yehsung.aingcheck.core.stores.gomoku.handState
import com.yehsung.aingcheck.core.stores.gomoku.jsonReply
import com.yehsung.aingcheck.core.stores.gomoku.loadRanking
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStake
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.reversi.ReversiStake
import com.yehsung.aingcheck.core.stores.rummy.RummyLobbyPhoneText
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuNoticeText
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStake
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisPhoneText
import com.yehsung.aingcheck.core.wire.games.ChessLobbyMatchRow
import com.yehsung.aingcheck.core.wire.games.GomokuLobbyMatchRow
import com.yehsung.aingcheck.core.wire.games.GomokuLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TetrisLobbyMatchRow
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomText
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.long
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP05DuelStakeFreeTest {
    private val a = "00000000-0000-4000-8000-0000000000a1"
    private val b = "00000000-0000-4000-8000-0000000000b2"

    private fun row(stake: Long, idKey: String = "match_id", startedKey: String = "started_ms", userKey: String = "user_id"): JsonObject = Json.parseToJsonElement(
        """{"$idKey":"AAAAAAAA-0000-4000-8000-0000000000D1","a":{"$userKey":"$a","display_name":"달토끼","avatar_url":null,"character":"aing"},""" +
            """"b":{"$userKey":"$b","display_name":"민트별","avatar_url":null,"character":null},"stake":$stake,"$startedKey":1800000000000,"watchers":2}""",
    ).jsonObject

    // MARK: ① 해석기 셋

    @Test
    fun gomokuLiveParserKeepsStakeZeroRow(): Unit = runTest {
        val store = GomokuStore(storeScope())
        assertEquals(GomokuStake.zero, assertNotNull(store.liveMatch(decodeJson(row(0), GomokuLobbyMatchRow.serializer())), "판돈 0 판을 관전 목록에서 버렸다").stake)
        assertEquals(GomokuStake.five, assertNotNull(store.liveMatch(decodeJson(row(5), GomokuLobbyMatchRow.serializer()))).stake)
        assertNull(store.liveMatch(decodeJson(row(7), GomokuLobbyMatchRow.serializer())), "기준선: 모르는 판돈은 여전히 카드를 만들지 않는다")
    }

    @Test
    fun chessLiveParserKeepsStakeZeroRow(): Unit = runTest {
        val store = ChessStore(storeScope())
        assertEquals(ChessStake.zero, assertNotNull(store.liveMatch(decodeJson(row(0), ChessLobbyMatchRow.serializer())), "판돈 0 판을 관전 목록에서 버렸다").stake)
        assertEquals(ChessStake.ten, assertNotNull(store.liveMatch(decodeJson(row(10), ChessLobbyMatchRow.serializer()))).stake)
        assertNull(store.liveMatch(decodeJson(row(7), ChessLobbyMatchRow.serializer())))
    }

    @Test
    fun tetrisLiveParserKeepsStakeZeroRow(): Unit = runTest {
        val store = TetrisDuelStore(host = null, scope = storeScope(), clock = { contractClock })
        val zero = decodeJson(row(0, idKey = "id", startedKey = "started_at_ms", userKey = "id"), TetrisLobbyMatchRow.serializer())
        assertEquals(TetrisDuelStake.zero, assertNotNull(store.liveMatch(zero), "판돈 0 판을 관전 목록에서 버렸다").stake)
        val three = decodeJson(row(3, idKey = "id", startedKey = "started_at_ms", userKey = "id"), TetrisLobbyMatchRow.serializer())
        assertEquals(TetrisDuelStake.three, assertNotNull(store.liveMatch(three)).stake)
        assertNull(store.liveMatch(decodeJson(row(7, idKey = "id", startedKey = "started_at_ms", userKey = "id"), TetrisLobbyMatchRow.serializer())))
    }

    // MARK: ② 열거 왕복

    @Test
    fun allSevenStakeEnumsRoundTripZero() {
        val wire = listOf(0L, 3L, 5L, 10L)
        assertEquals(wire, GomokuStake.entries.map { it.rawValue })
        for (v in wire) assertEquals(v, GomokuStake.fromRawValue(v)!!.rawValue)
        assertEquals(wire, ChessStake.entries.map { it.rawValue })
        for (v in wire) assertEquals(v, ChessStake.fromRawValue(v)!!.rawValue)
        for (v in wire) assertEquals(v.toInt(), TetrisDuelStake.fromRawValue(v.toInt())!!.rawValue)
        for (v in wire) assertEquals(v.toInt(), ReversiStake.of(v.toInt())!!.rawValue)
        for (v in wire) assertEquals(v.toInt(), CrossyDuelStake.of(v.toInt())!!.rawValue)
        for (v in wire) assertEquals(v.toInt(), AlkkagiStake.of(v.toInt())!!.rawValue)
        for (v in wire) assertEquals(v.toInt(), MahjongStake.of(v.toInt())!!.rawValue)
        // 0 이 열거 맨 앞이다(서버 `stakes` 오름차순과 같은 차례 — 칩이 맨 앞에 선다).
        assertEquals(listOf(GomokuStake.zero, ChessStake.zero, TetrisDuelStake.zero, ReversiStake.zero, CrossyDuelStake.zero, AlkkagiStake.zero, MahjongStake.zero).map { it.name }.toSet(), setOf("zero"))
        assertNull(GomokuStake.fromRawValue(7), "기준선: 모르는 값은 열거가 아니다")
    }

    // MARK: ③ 칩 규칙

    @Test
    fun freeChipNeedsBothServerZeroAndTheGate() {
        val group = listOf(0L, 3L, 5L, 10L)
        val legacy = listOf(3L, 5L, 10L)
        assertEquals(listOf(0L, 3L, 5L, 10L), DuelStakes.offered(group, stakeFreeOpen = true))
        assertEquals(legacy, DuelStakes.offered(group, stakeFreeOpen = false), "문이 닫혔는데 칩을 그렸다")
        assertEquals(legacy, DuelStakes.offered(legacy, stakeFreeOpen = true), "서버가 0 을 안 줬는데 칩을 지어냈다(legacy)")
        assertEquals(legacy, DuelStakes.offered(null, stakeFreeOpen = true), "서버 목록이 없으면 지금 단추(3·5·10)")
        assertEquals(legacy, DuelStakes.offered(emptyList(), stakeFreeOpen = true))
        // 열거 꼴 — 서버 순서가 아니라 열거 차례, 서버 밖 값은 고를 수 없다.
        val raw: (GomokuStake) -> Long = { it.rawValue }
        assertEquals(listOf(GomokuStake.zero, GomokuStake.three, GomokuStake.five, GomokuStake.ten), DuelStakes.offered(GomokuStake.entries, raw, group, true))
        assertEquals(listOf(GomokuStake.three, GomokuStake.five, GomokuStake.ten), DuelStakes.offered(GomokuStake.entries, raw, group, false))
        assertEquals(listOf(GomokuStake.three, GomokuStake.five, GomokuStake.ten), DuelStakes.offered(GomokuStake.entries, raw, legacy, true))
        assertEquals(listOf(GomokuStake.five), DuelStakes.offered(GomokuStake.entries, raw, listOf(5L), true), "서버가 준 판돈만 그린다")
        assertEquals(listOf(GomokuStake.zero, GomokuStake.three, GomokuStake.five, GomokuStake.ten), DuelStakes.offered(GomokuStake.entries, raw, listOf(0L, 7L), true),
            "모르는 값만 있으면 양수 전부 + 0")
        // 잔액 판정: 0 은 언제나 통과, 잔액을 모르면 막지 않는다.
        assertTrue(DuelStakes.affordable(0, 0))
        assertTrue(DuelStakes.affordable(0, -5))
        assertFalse(DuelStakes.affordable(10, 7))
        assertTrue(DuelStakes.affordable(10, null))
        assertEquals(GomokuStake.three, DuelStakes.keepVisible(GomokuStake.zero, listOf(GomokuStake.three, GomokuStake.five), raw), "안 보이는 0 을 들고 있다")
        assertEquals(GomokuStake.zero, DuelStakes.keepVisible(GomokuStake.zero, listOf(GomokuStake.zero, GomokuStake.three), raw))
    }

    /** 스토어가 로비 `stakes` 와 호스트 문으로 칩을 정한다(오목 — 다른 게임도 같은 [DuelStakes] 한 곳). */
    @Test
    fun gomokuStoreOffersFreeChipOnlyWithServerZeroAndGate(): Unit = runTest {
        val server = DuelStubServer(this)
        val base = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
        val gated = GatedHost(base, GroupGates.from("group", com.yehsung.aingcheck.core.wire.models.AppBootstrap.Features(stakeFree = true)))
        val closed = GatedHost(base, GroupGates.from("group", com.yehsung.aingcheck.core.wire.models.AppBootstrap.Features(stakeFree = false)))
        fun lobby(stakes: String): GomokuLobbyResponse = decodeJson(Json.parseToJsonElement("""{"status":"ok","server_now_ms":1800000000000,"stakes":$stakes,"users":[]}""").jsonObject, GomokuLobbyResponse.serializer())

        val open = GomokuStore(storeScope(), gated)
        open.applyLobby(lobby("[3,5,10]"))
        assertEquals(listOf(GomokuStake.three, GomokuStake.five, GomokuStake.ten), open.offeredStakes, "legacy 서버(0 없음)에서 칩을 그렸다")
        open.applyLobby(lobby("[0,3,5,10]"))
        assertEquals(GomokuStake.zero, open.offeredStakes.first(), "group 서버 + 문 열림인데 칩이 없다")
        assertTrue(open.stakeFreeOpen)

        val shut = GomokuStore(storeScope(), closed)
        shut.applyLobby(lobby("[0,3,5,10]"))
        assertFalse(GomokuStake.zero in shut.offeredStakes, "features.stake_free 가 꺼졌는데 칩을 그렸다")

        val noHost = GomokuStore(storeScope())
        noHost.applyLobby(lobby("[0,3,5,10]"))
        assertFalse(GomokuStake.zero in noHost.offeredStakes, "호스트 없는 미리보기에서 칩을 그렸다(기본 legacy)")
        // 로그아웃은 서버 목록을 버린다.
        open.reset()
        assertNull(open.duelGroup.serverStakes)
    }

    // MARK: ⑤ 다시 신청 · 정지

    @Test
    fun rematchKeepsStakeZero(): Unit = runTest {
        val server = DuelStubServer(this).queue("gomoku_challenge", jsonReply("status" to "ok", "server_now_ms" to 1_800_000_000_000.0))
        val host = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
        val store = GomokuStore(storeScope(), host)
        store.clock = { contractClock }
        val finished = handState(finished = true)
        val match = finished["match"]!!.jsonObject
        store.applyState(handPayload(JsonObject(finished + ("match" to JsonObject(match + ("stake" to JsonPrimitive(0)))))))
        assertEquals(0L, assertNotNull(store.match).stake)
        store.rematch()
        advanceUntilIdle()
        assertEquals(1, server.count("gomoku_challenge"))
        assertEquals(0L, server.lastBody("gomoku_challenge")["p_stake"]!!.jsonPrimitive.long, "다시 신청이 판돈 0 을 3 으로 바꿨다")
        assertEquals(GomokuStake.zero, store.selectedStake)
    }

    @Test
    fun suspendedStatusReadsOneKoreanLinePerGame() {
        val line = DuelGroupText.suspended
        assertTrue(line.contains("정지"))
        assertEquals(line, GomokuNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.GomokuRPCStatus.suspended))
        assertEquals(line, com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.common(com.yehsung.aingcheck.core.wire.games.TetrisRPCStatus.suspended))
        assertEquals(line, com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText.common(com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus.suspended))
        assertEquals(line, com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.common(com.yehsung.aingcheck.core.wire.games.CrossyDuelRPCStatus.suspended))
        assertEquals(line, com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.status(com.yehsung.aingcheck.core.wire.games.RummyRPCStatus.suspended, com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.Action.create))
        assertEquals(line, com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText.status(com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.suspended, com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText.Action.create))
        assertEquals(DuelRoomText.suspended, DuelRoomText.notice(com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus.suspended))
        assertEquals(line, DuelRoomText.suspended, "대기방과 게임이 다른 말을 한다")
        // 기준선: 모르는 낱말은 여전히 '잠시 뒤에 다시' 쪽이다(정지 문구로 새지 않는다).
        assertFalse(com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.common(com.yehsung.aingcheck.core.wire.games.TetrisRPCStatus.unknown) == line)
        // 와이어: 'suspended' 글자를 열거로 읽는다(옛 판은 unknown 으로 접었다).
        assertEquals(com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus.suspended, com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus.of("suspended"))
        assertEquals(com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.suspended, com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.of("suspended"))
    }

    // MARK: ④ 0 의 글자

    @Test
    fun stakeZeroNeverSaysPlusZeroRubyOrZeroStake() {
        val banned = listOf("+0", "−0", "-0", "±0", "0 걸고", "판돈 0", "루비 0", "판돈 루비 0", "0 ·")
        val zeroTexts = mapOf(
            "오목 stakeLine" to GomokuPhoneText.stakeLine(0),
            "오목 stakePromptChosen" to GomokuPhoneText.stakePromptChosen(0),
            "오목 challengeWithStake" to GomokuPhoneText.challengeWithStake(0),
            "오목 stakeGain" to GomokuPhoneText.stakeGain(0),
            "오목 stakeGainSuffix" to GomokuPhoneText.stakeGainSuffix(0),
            "체스 stakeLine" to ChessPhoneText.stakeLine(0),
            "체스 stakePromptChosen" to ChessPhoneText.stakePromptChosen(0),
            "체스 challengeWithStake" to ChessPhoneText.challengeWithStake(0),
            "체스 stakeGain" to ChessPhoneText.stakeGain(0),
            "체스 drawRefund" to ChessPhoneText.drawRefund(0),
            "체스 접근성" to ChessPhoneText.stakeOptionAccessibility(0),
            "테트리스 stakeLine" to TetrisPhoneText.stakeLine(0),
            "테트리스 challengeWithStake" to TetrisPhoneText.challengeWithStake(0),
            "테트리스 stakeGain" to TetrisPhoneText.stakeGain(0),
            "테트리스 stakePromptChosen" to TetrisPhoneText.stakePromptChosen(0),
            "테트리스 접근성" to TetrisPhoneText.stakeOptionAccessibility(0),
            "뒤집기 stakeLine" to ReversiPhoneText.stakeLine(0),
            "뒤집기 stakeGain" to ReversiPhoneText.stakeGain(0),
            "뒤집기 challengeWithStake" to ReversiPhoneText.challengeWithStake(0),
            "뒤집기 drawRefund" to ReversiPhoneText.drawRefund(0),
            "뒤집기 접근성" to ReversiPhoneText.stakeOptionAccessibility(0),
            "길건너 stakeLine" to CrossyDuelPhoneText.stakeLine(0),
            "길건너 stakeGain" to CrossyDuelPhoneText.stakeGain(0),
            "길건너 challengeWithStake" to CrossyDuelPhoneText.challengeWithStake(0),
            "알까기 stakeLine" to AlkkagiPhoneText.stakeLine(0),
            "알까기 stakeGain" to AlkkagiPhoneText.stakeGain(0),
            "알까기 challengeWithStake" to AlkkagiPhoneText.challengeWithStake(0),
            "알까기 기권" to AlkkagiPhoneText.resignWarning(0),
            "큐브 stake" to RummyPhoneText.stake(0),
            "큐브 stakeCaption" to RummyPhoneText.stakeCaption(0),
            "큐브 matchPot" to RummyPhoneText.matchPot(0, 3),
            "큐브 openAndCall" to RummyLobbyPhoneText.openAndCall(0),
            "마작 stake" to GamesMahjongText.stake(0),
            "마작 stakeChoice" to GamesMahjongText.stakeChoice(0),
            "마작 split" to GamesMahjongText.split(0),
            "대기방 stakeLine" to DuelRoomText.stakeLine(0),
            "대기방 roomLine" to DuelRoomText.roomLine(0, 5),
        )
        for ((name, text) in zeroTexts) {
            for (word in banned) assertFalse(text.contains(word), "$name 이 '$word' 를 말한다: \"$text\"")
        }
        // 낱말이 정한 그대로다.
        assertEquals(DuelGroupText.stakeFree, GomokuPhoneText.stakeLine(0))
        assertEquals(DuelGroupText.stakeFreeSub, GomokuPhoneText.stakeGain(0))
        assertEquals("판돈 없이 도전하기", GomokuPhoneText.challengeWithStake(0))
        assertEquals("판돈 없이 신청하기", TetrisPhoneText.challengeWithStake(0))
        assertEquals("", GomokuPhoneText.stakeGainSuffix(0))
        assertEquals("판돈 없이 · 방금", DuelRoomText.roomLine(0, 5))
        // 기준선: 양수는 지금 글자 그대로(문구를 통째로 바꾸지 않았다).
        assertEquals("5 · 이기면 +5", GomokuPhoneText.stakeLine(5))
        assertEquals("5 걸고 도전하기", ChessPhoneText.challengeWithStake(5))
        assertEquals("10 걸고 신청하기", TetrisPhoneText.challengeWithStake(10))
        assertEquals("판돈 3", RummyPhoneText.stake(3))
        assertEquals(listOf(3L, 5L, 10L), ChessPhoneText.stakes, "판돈 셋 목록에 0 이 섞였다(0 은 서버 목록 · 문이 정한다)")
        assertEquals(listOf(3, 5, 10), TetrisPhoneText.stakes)
        // 도박 낱말 금지.
        for (text in zeroTexts.values + listOf(DuelGroupText.stakeFreeMatch, DuelGroupText.resignFree, DuelGroupText.lobbyGroupEmpty)) {
            assertFalse(text.contains("도박") || text.contains("베팅"), text)
        }
    }

    /**
     * 검토에서 찾은 0 의 글자 자리(초대 말풍선 · 관전 줄 · 탁자 상금 · 돌려받기 사유). 판돈 0 이면 '판돈 0' · '1등 0' · '판돈을 돌려받았어요' 를 내지 않는다.
     * 기준선: 판돈이 있는 판과 판돈을 모르는 옛 판(null)은 지금 글자 그대로다.
     */
    @Test
    fun reviewFoundZeroStakeTextsStaySilentAboutRuby() {
        val id = com.yehsung.aingcheck.core.wire.SwiftUUID.parse("00000000-0000-4000-8000-000000000001")!!
        val host = com.yehsung.aingcheck.core.wire.games.RummyPeer(id = id, displayName = "영식")
        val room0 = com.yehsung.aingcheck.core.wire.games.RummyRoom(id = id, host = host, stake = 0)
        val room5 = com.yehsung.aingcheck.core.wire.games.RummyRoom(id = id, host = host, stake = 5)
        val peer = com.yehsung.aingcheck.core.wire.games.AlkkagiPeer(a, "달토끼")
        val live0 = com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiLiveMatch("m", peer, peer, stake = 0, shotCount = 3)
        val alkVoid = com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiEndReason.void
        val crossyNoShow = com.yehsung.aingcheck.core.stores.crossy.CrossyDuelEndReason.noShow
        val crossyVoid = com.yehsung.aingcheck.core.stores.crossy.CrossyDuelEndReason.void
        val tetrisTimeCap = com.yehsung.aingcheck.core.stores.tetris.TetrisDuelEndReason.timeCap
        val tetrisNoShow = com.yehsung.aingcheck.core.stores.tetris.TetrisDuelEndReason.noShow
        val zero = mapOf(
            "큐브 초대" to com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.invitation(room0),
            "큐브 상금식" to com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.potFormula(room0),
            "알까기 관전 줄" to AlkkagiPhoneText.liveDetail(live0),
            "알까기 무효" to com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText.endReason(alkVoid, null, stake = 0),
            "길건너 시작 못 함(나만 준비)" to com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyNoShow, null, meReady = true, opponentReady = false, stake = 0),
            "길건너 시작 못 함(상대만 준비)" to com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyNoShow, null, meReady = false, opponentReady = true, stake = 0),
            "길건너 무효" to com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyVoid, null, stake = 0),
            "테트리스 시간 초과" to com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.endReason(tetrisTimeCap, null, stake = 0),
            "테트리스 시작 못 함" to com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.endReason(tetrisNoShow, null, stake = 0),
        )
        for ((name, text) in zero) {
            for (word in listOf("판돈 0", "루비 0", "돌려받", "+0", "−0", " 0 ·")) assertFalse(text.contains(word), "$name 이 '$word' 를 말한다: \"$text\"")
        }
        assertEquals("영식님이 아잉 큐브에 초대했어요 · 판돈 없이", zero["큐브 초대"])
        assertEquals("판돈 없이 · 3수", zero["알까기 관전 줄"])
        // 돌려받기가 든 사유는 판돈 0 이면 그 일만 말한다(돌려받기 말 · '판돈 없는 판이에요'를 사유 자리에 끼우지 않는다).
        assertEquals("판이 무효가 됐어요", zero["알까기 무효"])
        assertEquals("상대가 준비하지 않아 판이 열리지 않았어요", zero["길건너 시작 못 함(나만 준비)"])
        assertEquals("준비하지 않아 판이 열리지 않았어요", zero["길건너 시작 못 함(상대만 준비)"])
        assertEquals("둘 다 준비하지 않아 판이 열리지 않았어요",
            com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyNoShow, null, meReady = false, opponentReady = false, stake = 0))
        assertEquals("판이 무효가 됐어요", zero["길건너 무효"])
        assertEquals("시간 초과로 끝났어요", zero["테트리스 시간 초과"])
        assertEquals("대결이 시작되지 않았어요", zero["테트리스 시작 못 함"])
        for (key in listOf("알까기 무효", "길건너 시작 못 함(나만 준비)", "길건너 시작 못 함(상대만 준비)", "길건너 무효", "테트리스 시간 초과", "테트리스 시작 못 함")) {
            assertFalse(zero.getValue(key).contains(DuelGroupText.stakeFreeMatch), "$key 사유에 '판돈 없는 판이에요' 를 끼웠다")
        }
        assertTrue(com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.splitLines(room0).isEmpty(), "판돈 없는 탁자가 '1등 0 · 2등 0' 을 그린다")
        assertTrue(com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.isStakeFree(room0))
        // 기준선: 판돈이 있는 판 · 판돈을 모르는 옛 판은 지금 글자 그대로.
        assertEquals("영식님이 아잉 큐브에 초대했어요 · 판돈 5", com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.invitation(room5))
        assertEquals("판돈 5 × 2명", com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.potFormula(room5))
        assertEquals(listOf("1등 +5", "2등 −5"), com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.splitLines(room5))
        assertFalse(com.yehsung.aingcheck.core.stores.rummy.GamesRummyRoomPlan.isStakeFree(com.yehsung.aingcheck.core.wire.games.RummyRoom(id = id, host = host)))
        assertEquals("판돈 5 · 3수", AlkkagiPhoneText.liveDetail(live0.copy(stake = 5)))
        assertEquals("판이 무효가 되어 판돈을 돌려받았어요", com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText.endReason(alkVoid, null, stake = 5))
        assertEquals("판이 무효가 되어 판돈을 돌려받았어요", com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText.endReason(alkVoid, null))
        assertEquals("준비하지 않아 판이 열리지 않았어요 · 판돈은 돌려받았어요",
            com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyNoShow, null, meReady = false, opponentReady = true, stake = 3))
        assertEquals("시간 초과 — 판돈을 돌려받았어요", com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.endReason(tetrisTimeCap, null, stake = 10))
        assertEquals("상대가 준비하지 않아 판돈을 돌려받았어요",
            com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.endReason(crossyNoShow, null, meReady = true, opponentReady = false))
        assertEquals("free", DuelGroupText.refundReason(0, paid = "paid", free = "free"))
        assertEquals("paid", DuelGroupText.refundReason(null, paid = "paid", free = "free"))
        assertEquals("paid", DuelGroupText.refundReason(3, paid = "paid", free = "free"))
    }

    /**
     * 신청 · 초대가 '대상 없음'(invalid)이면 group 모드는 같은 그룹 안내(맥 `challengeInvalid` · `inviteInvalid`), legacy 는 지금 문구 그대로 — 여덟 게임.
     */
    @Test
    fun invalidChallengeSaysSameGroupOnlyInGroupModeOnly() {
        val sameGroup = DuelGroupText.challengeSameGroupOnly
        val legacy = "신청할 수 없는 상대예요"
        val challenges: List<Pair<String, (Boolean) -> String>> = listOf(
            "오목" to { g -> GomokuNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.GomokuRPCStatus.invalid, groupMode = g) },
            "체스" to { g -> com.yehsung.aingcheck.core.stores.chess.ChessNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.ChessRPCStatus.invalid, groupMode = g) },
            "테트리스" to { g -> com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.TetrisRPCStatus.invalid, groupMode = g) },
            "뒤집기" to { g -> com.yehsung.aingcheck.core.stores.reversi.ReversiNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.ReversiRPCStatus.invalid, groupMode = g) },
            "길건너" to { g -> com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.CrossyDuelRPCStatus.invalid, groupMode = g) },
            "알까기" to { g -> com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText.challenge(com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus.invalid, groupMode = g) },
        )
        for ((name, text) in challenges) {
            assertEquals(sameGroup, text(true), "$name group 모드 invalid 문구")
            assertEquals(legacy, text(false), "$name legacy invalid 문구가 바뀌었다")
        }
        val rummyInvite = com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.Action.invite
        assertEquals(DuelGroupText.inviteSameGroupOnly, com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.status(com.yehsung.aingcheck.core.wire.games.RummyRPCStatus.invalid, rummyInvite, groupMode = true))
        assertEquals("초대할 수 없는 사람이에요", com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.status(com.yehsung.aingcheck.core.wire.games.RummyRPCStatus.invalid, rummyInvite))
        val mahjongInvite = com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText.Action.invite
        assertEquals(DuelGroupText.inviteSameGroupOnly, com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText.status(com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.invalid, mahjongInvite, groupMode = true))
        assertEquals("초대할 수 없는 사람이에요", com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText.status(com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.invalid, mahjongInvite))
        // 다른 동작의 invalid 는 group 모드여도 지금 글자(만들기 = 판돈 · 들어가기 = 방).
        assertEquals("고를 수 없는 판돈이에요", com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.status(com.yehsung.aingcheck.core.wire.games.RummyRPCStatus.invalid, com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText.Action.create, groupMode = true))
    }

    /** 스토어가 신청 거절(invalid)을 받으면 그때 모드로 문구를 고른다(오목 — 다른 게임도 같은 `groupMode = isGroupMode` 한 줄). */
    @Test
    fun storeChallengeInvalidUsesTheModeAtThatMoment(): Unit = runTest {
        for ((gates, expected) in listOf(
            GroupGates.from("group", com.yehsung.aingcheck.core.wire.models.AppBootstrap.Features(stakeFree = true)) to DuelGroupText.challengeSameGroupOnly,
            GroupGates.legacyFallback to "신청할 수 없는 상대예요",
        )) {
            val server = DuelStubServer(this).queue("gomoku_challenge", jsonReply("status" to "invalid", "server_now_ms" to 1_800_000_000_000.0))
            val base = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
            val store = GomokuStore(storeScope(), GatedHost(base, gates))
            store.clock = { contractClock }
            store.challenge("00000000-0000-4000-8000-0000000000b2")
            advanceUntilIdle()
            assertEquals(1, server.count("gomoku_challenge"), gates.mode)
            assertEquals(expected, store.notice, "${gates.mode} 모드 신청 거절 문구")
        }
    }

    /** 순위 범위: legacy 질의 = 지금 본문 글자 그대로, 범위는 값이 있을 때만 키(§13-6 G). */
    @Test
    fun rankingBodyCarriesScopeOnlyWhenPresent() {
        val json = com.yehsung.aingcheck.core.wire.json.SwiftJson
        val ser = com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.serializer()
        val q = com.yehsung.aingcheck.core.wire.games.DuelRankQuery
        assertEquals("""{"p_protocol":2}""", json.encode(ser, com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.of(2, q.legacy)))
        assertEquals(
            json.encode(com.yehsung.aingcheck.core.wire.games.GomokuRankingRequest.serializer(), com.yehsung.aingcheck.core.wire.games.GomokuRankingRequest()),
            json.encode(ser, com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.of(com.yehsung.aingcheck.core.wire.games.GomokuWire.protocolVersion, q.legacy)),
            "legacy 본문이 옛 오목 순위 본문과 다르다",
        )
        assertEquals("""{"p_protocol":1,"p_scope":"group"}""", json.encode(ser, com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.of(1, q.group())))
        assertEquals("""{"p_protocol":1,"p_scope":"group","p_team_id":"abcd"}""", json.encode(ser, com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.of(1, q.group("ABCD"))))
        assertEquals("""{"p_protocol":1,"p_scope":"global"}""", json.encode(ser, com.yehsung.aingcheck.core.wire.games.DuelRankingRequest.of(1, com.yehsung.aingcheck.core.wire.games.DuelRankQuery("global", "abcd"))),
            "전체 범위에 그룹 id 를 실었다")
        assertTrue(q.legacy.isLegacy)
        assertFalse(q.global.isLegacy)
        // 알까기는 한 본문 모양(AlkkagiParameters)이라 범위 칸도 값이 있을 때만.
        val alk = com.yehsung.aingcheck.core.wire.games.AlkkagiParameters.serializer()
        assertEquals("""{"p_protocol":2}""", json.encode(alk, com.yehsung.aingcheck.core.wire.games.AlkkagiCall.Ranking.parameters))
        assertEquals("""{"p_protocol":2,"p_scope":"group"}""", json.encode(alk, com.yehsung.aingcheck.core.wire.games.AlkkagiCall.ScopedRanking("group", null).parameters))
        assertEquals("alkkagi_ranking", com.yehsung.aingcheck.core.wire.games.AlkkagiCall.ScopedRanking("global", null).rpcName)
    }

    /** 순위 범위가 실제 요청에 닿는다(오목 — 스토어가 [DuelGroupState.rankQuery] 를 싣는다). */
    @Test
    fun storeRankingRequestUsesTheHeldQuery(): Unit = runTest {
        val board = """{"status":"ok","rows":[],"me":null,"server_now_ms":1800000000000}"""
        val server = DuelStubServer(this).queue("gomoku_ranking", com.yehsung.aingcheck.core.stores.gomoku.StubReply.Json(board), com.yehsung.aingcheck.core.stores.gomoku.StubReply.Json(board))
        val host = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
        val store = GomokuStore(storeScope(), host)
        store.clock = { contractClock }
        store.spectatorFeaturesEnabled = true
        store.loadRanking()
        advanceUntilIdle()
        assertEquals("""{"p_protocol":2}""", server.bodies("gomoku_ranking").last().toString(), "기본(legacy) 순위 본문이 바뀌었다")
        assertTrue(store.duelGroup.setRankQuery(com.yehsung.aingcheck.core.wire.games.DuelRankQuery.global))
        store.loadRanking()
        advanceUntilIdle()
        assertEquals("global", server.bodies("gomoku_ranking").last()["p_scope"]!!.jsonPrimitive.content)
    }
}

/** 시험용 — 같은 호스트에 서버 문만 바꿔 끼운다. */
class GatedHost(private val base: GomokuStoreHost, override val groupGates: GroupGates) : GomokuStoreHost by base
