// 계약: server-contract.md §13-7(대결 05e — 부르는 사람이 정지면 정확히 {"status":"suspended"}, 두 모드 다) · 맥 f22b46e6 Tests/checkTests/DuelSuspendedStatusTests.swift
// 〔WP-20 다시 뽑기 3〕 공용 층 6물결(07020102 · f22b46e6)이 대결 8종 상태 열거에 suspended 를 더하고 `DuelGroupText.suspended` 한 줄로 말한다.
// 안드로이드는 판 10 WP-05 에서 같은 자리(각 게임 common · 마작/큐브 status · 대기방 notice)에 먼저 두었다 — 맥 시험과 같은 표로 잰다(WP05DuelStakeFreeTest 는 일부만).
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText
import com.yehsung.aingcheck.core.stores.chess.ChessNoticeText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuNoticeText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus
import com.yehsung.aingcheck.core.stores.reversi.ReversiNoticeText
import com.yehsung.aingcheck.core.stores.rummy.RummyNoticeText
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelNoticeText
import com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus
import com.yehsung.aingcheck.core.wire.games.ChessRPCStatus
import com.yehsung.aingcheck.core.wire.games.CrossyDuelRPCStatus
import com.yehsung.aingcheck.core.wire.games.GomokuRPCStatus
import com.yehsung.aingcheck.core.wire.games.ReversiRPCStatus
import com.yehsung.aingcheck.core.wire.games.RummyRPCStatus
import com.yehsung.aingcheck.core.wire.games.TetrisRPCStatus
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomText
import kotlinx.serialization.DeserializationStrategy
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals

class DuelSuspendedParityTest {
    private val text = DuelGroupText.suspended

    private fun <T> status(serializer: DeserializationStrategy<T>, raw: String): T = SwiftJson.decode(serializer, "\"$raw\"")

    // 없으면: 맥 · 아이폰과 다른 글자(같은 문구 한 곳이 아님)이거나 대기방 상수가 대결 상수와 갈린다.
    @Test
    fun oneSentenceForEveryDuel() {
        assertEquals("이용이 정지된 계정이라 지금은 대결할 수 없어요", text, "맥 DuelGroupText.suspended 글자 그대로")
        assertEquals(text, DuelRoomText.suspended, "core/wire 의 대기방 상수(모듈 경계라 따로 둔 한 벌)도 같은 글")
    }

    // 없으면: 'suspended' 를 모르는 값(unknown)으로 접어 '잠시 뒤에 다시' 류를 띄운다(옛 판). 모르는 값은 여전히 unknown.
    @Test
    fun everyDuelStatusDecodesSuspended() {
        assertEquals(GomokuRPCStatus.suspended, status(GomokuRPCStatus.Serializer, "suspended"))
        assertEquals(ChessRPCStatus.suspended, status(ChessRPCStatus.Serializer, "suspended"))
        assertEquals(TetrisRPCStatus.suspended, status(TetrisRPCStatus.Serializer, "suspended"))
        assertEquals(ReversiRPCStatus.suspended, status(ReversiRPCStatus.Serializer, "suspended"))
        assertEquals(CrossyDuelRPCStatus.suspended, status(CrossyDuelRPCStatus.Serializer, "suspended"))
        assertEquals(AlkkagiRPCStatus.suspended, status(AlkkagiRPCStatus.Serializer, "suspended"))
        assertEquals(RummyRPCStatus.suspended, status(RummyRPCStatus.Serializer, "suspended"))
        assertEquals(MahjongRPCStatus.suspended, MahjongRPCStatus.of("suspended"))
        assertEquals(DuelRoomStatus.suspended, DuelRoomStatus.of("suspended"))
        assertEquals(GomokuRPCStatus.unknown, status(GomokuRPCStatus.Serializer, "suspended_x"))
        assertEquals(MahjongRPCStatus.unknown, MahjongRPCStatus.of("suspended_x"))
    }

    // 없으면: 1:1 여섯 중 한 게임의 신청 · 수락이 정지 문구 대신 '잠시 뒤에 다시'를 띄운다.
    @Test
    fun oneOnOneChallengeAndAcceptSaySuspended() {
        assertEquals(text, GomokuNoticeText.challenge(GomokuRPCStatus.suspended))
        assertEquals(text, GomokuNoticeText.respond(accept = true, status = GomokuRPCStatus.suspended))
        assertEquals(text, ChessNoticeText.challenge(ChessRPCStatus.suspended))
        assertEquals(text, ChessNoticeText.respond(accept = true, status = ChessRPCStatus.suspended))
        assertEquals(text, TetrisDuelNoticeText.challenge(TetrisRPCStatus.suspended))
        assertEquals(text, TetrisDuelNoticeText.respond(accept = true, status = TetrisRPCStatus.suspended))
        assertEquals(text, ReversiNoticeText.challenge(ReversiRPCStatus.suspended))
        assertEquals(text, ReversiNoticeText.respond(accept = true, status = ReversiRPCStatus.suspended))
        assertEquals(text, CrossyDuelNoticeText.challenge(CrossyDuelRPCStatus.suspended))
        assertEquals(text, CrossyDuelNoticeText.respond(accept = true, status = CrossyDuelRPCStatus.suspended))
        assertEquals(text, AlkkagiNoticeText.challenge(AlkkagiRPCStatus.suspended))
        assertEquals(text, AlkkagiNoticeText.respond(accept = true, status = AlkkagiRPCStatus.suspended))
        assertEquals(text, GomokuNoticeText.challenge(GomokuRPCStatus.suspended, groupMode = true), "group 모드여도 같은 글(정지는 두 모드 다)")
        // 기준선: 옛 판이 접던 unknown 의 문구와 다르다.
        assertNotEquals(text, GomokuNoticeText.challenge(GomokuRPCStatus.unknown))
        assertNotEquals(text, AlkkagiNoticeText.challenge(AlkkagiRPCStatus.unknown))
    }

    // 없으면: 큐브 · 마작의 초대 · 만들기 · 들어가기 · 시작 중 한 자리가 정지를 일반 실패로 말한다.
    @Test
    fun roomGamesSaySuspended() {
        for (action in listOf(MahjongNoticeText.Action.invite, MahjongNoticeText.Action.create, MahjongNoticeText.Action.join, MahjongNoticeText.Action.start)) {
            assertEquals(text, MahjongNoticeText.status(MahjongRPCStatus.suspended, action), "마작 $action")
        }
        assertNotEquals(text, MahjongNoticeText.status(MahjongRPCStatus.unknown, MahjongNoticeText.Action.create), "기준선: 마작 unknown 문구와 다르다")
        for (action in listOf(RummyNoticeText.Action.invite, RummyNoticeText.Action.create, RummyNoticeText.Action.join, RummyNoticeText.Action.start)) {
            assertEquals(text, RummyNoticeText.status(RummyRPCStatus.suspended, action), "큐브 $action")
        }
    }

    // 없으면: 대기방 열기 · 들어가기가 정지를 '잠시 뒤에 다시'로 말한다(방장이 정지면 서버가 방을 닫아 room_gone).
    @Test
    fun duelRoomsSaySuspended() {
        assertEquals(text, DuelRoomText.notice(DuelRoomStatus.suspended))
        assertEquals("방이 닫혔어요", DuelRoomText.notice(DuelRoomStatus.roomGone))
        assertNotEquals(text, DuelRoomText.notice(DuelRoomStatus.unknown))
    }
}
