// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §4-2 — 거절 이름 둘(세 기기 같은 글자).
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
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
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class GameBlockRefusalTextTest {
    private val mine = GameBlockText.blockedFallback
    private val target = GameBlockText.targetBlocked

    // 없으면: 새 거절 이름이 '잠시 후 다시 해 주세요'(모르는 값)로 접혀 다시 눌러 보게 한다 · 상대 막힘에 내 그룹 글이 붙는다.
    @Test
    fun allEightGamesAndRoomsSayTheTwoRefusals() {
        assertEquals(GomokuRPCStatus.gameBlocked, SwiftJson.decode(GomokuRPCStatus.serializer(), "\"game_blocked\""))
        assertEquals(TetrisRPCStatus.targetGameBlocked, SwiftJson.decode(TetrisRPCStatus.serializer(), "\"target_game_blocked\""))
        assertEquals(MahjongRPCStatus.gameBlocked, MahjongRPCStatus.of("game_blocked"))
        assertEquals(DuelRoomStatus.gameBlocked, DuelRoomStatus.of("game_blocked"))

        assertEquals(mine, GomokuNoticeText.challenge(GomokuRPCStatus.gameBlocked))
        assertEquals(target, GomokuNoticeText.challenge(GomokuRPCStatus.targetGameBlocked))
        assertEquals(mine, GomokuNoticeText.respond(true, GomokuRPCStatus.gameBlocked))
        assertEquals(target, GomokuNoticeText.respond(true, GomokuRPCStatus.targetGameBlocked))
        assertEquals(mine, ChessNoticeText.challenge(ChessRPCStatus.gameBlocked))
        assertEquals(target, ChessNoticeText.respond(true, ChessRPCStatus.targetGameBlocked))
        assertEquals(mine, ReversiNoticeText.challenge(ReversiRPCStatus.gameBlocked))
        assertEquals(target, ReversiNoticeText.respond(true, ReversiRPCStatus.targetGameBlocked))
        assertEquals(mine, TetrisDuelNoticeText.common(TetrisRPCStatus.gameBlocked))
        assertEquals(target, TetrisDuelNoticeText.common(TetrisRPCStatus.targetGameBlocked))
        assertEquals(mine, CrossyDuelNoticeText.common(CrossyDuelRPCStatus.gameBlocked))
        assertEquals(target, CrossyDuelNoticeText.common(CrossyDuelRPCStatus.targetGameBlocked))
        assertEquals(mine, AlkkagiNoticeText.common(AlkkagiRPCStatus.gameBlocked))
        assertEquals(target, AlkkagiNoticeText.common(AlkkagiRPCStatus.targetGameBlocked))
        assertEquals(mine, RummyNoticeText.status(RummyRPCStatus.gameBlocked, RummyNoticeText.Action.join))
        assertEquals(target, RummyNoticeText.status(RummyRPCStatus.targetGameBlocked, RummyNoticeText.Action.invite))
        assertEquals(mine, MahjongNoticeText.status(MahjongRPCStatus.gameBlocked, MahjongNoticeText.Action.create))
        assertEquals(target, MahjongNoticeText.status(MahjongRPCStatus.targetGameBlocked, MahjongNoticeText.Action.invite))
        assertEquals(mine, DuelRoomText.notice(DuelRoomStatus.gameBlocked))
        assertEquals(mine, DuelRoomText.gameBlocked, "선 모듈의 두 벌이 같은 글")
    }

    private class Hook(private val named: String?) : GameBlockHook {
        var refusals = 0
        override fun reason(key: String): String? = named
        override fun serverRefused() { refusals += 1 }
    }

    // 없으면: 다른 안내까지 막힘 다시 읽기를 부르거나(망 낭비) · 이름을 알아도 이름 없는 한 줄이 남는다.
    @Test
    fun theOneDoorOnlyTouchesTheRefusalLine() {
        val hook = Hook("우리 그룹이 막아 둔 게임이에요")
        assertEquals("우리 그룹이 막아 둔 게임이에요", hook.resolveNotice("chess", mine))
        assertEquals(1, hook.refusals)
        assertEquals("신청을 보냈어요", hook.resolveNotice("chess", "신청을 보냈어요"))
        assertEquals(target, hook.resolveNotice("chess", target))
        assertNull(hook.resolveNotice("chess", null))
        assertEquals(1, hook.refusals)
        val unknown = Hook(null)
        assertEquals(mine, unknown.resolveNotice("chess", mine), "이름을 아직 모르면 이름 없는 한 줄")
        assertEquals(1, unknown.refusals)
        assertEquals(mine, (null as GameBlockHook?).resolveNotice("chess", mine))
        assertNull((null as GameBlockHook?).localBlock("chess"))
        assertEquals("우리 그룹이 막아 둔 게임이에요", hook.localBlock("chess"))
    }
}
