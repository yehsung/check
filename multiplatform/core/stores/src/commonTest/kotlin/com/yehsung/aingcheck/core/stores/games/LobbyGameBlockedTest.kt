// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §6-1 — 로비 `users[].game_blocked`: 목록에서 빼지 않고 '이 게임 못 함' · 신청 단추를 막는다(그룹 이름 없음).
// 〔판 14 · 그룹 게임 잠그기〕 여덟 로비가 서버 칸 → 화면 값 → 신청 판정 · 줄 글자를 한 줄로 잇는지.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiLobbyUser
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.chess.GamesChessText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhoneText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.mahjong.MahjongLobbyUser
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyLobbyPlan
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyPersonStatus
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisPhoneText
import com.yehsung.aingcheck.core.wire.games.AlkkagiLobbyUserWire
import com.yehsung.aingcheck.core.wire.games.ChessUserRow
import com.yehsung.aingcheck.core.wire.games.CrossyDuelUserRow
import com.yehsung.aingcheck.core.wire.games.GomokuUserRow
import com.yehsung.aingcheck.core.wire.games.ReversiLobbyUserRow
import com.yehsung.aingcheck.core.wire.games.RummyLobbyUser
import com.yehsung.aingcheck.core.wire.games.TetrisUserRow
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LobbyGameBlockedTest {
    private val uuid = "0f8fad5b-d9cb-469f-a165-70867728950e"

    /** 신청할 수 있는 사람(근무 · 가능 · 한가)에 [blocked] 만 다르게. */
    private fun json(idKey: String, blocked: Boolean?, extra: String = ""): String =
        """{"$idKey":"$uuid","display_name":"가나","is_working":true,"in_match":false,"capable":true,"focus_mode":false$extra""" +
            (if (blocked != null) ""","game_blocked":$blocked""" else "") + "}"

    // 없으면: 그 게임을 못 하는 사람에게 [신청]이 서서 누르면 그제서야 '상대가 이 게임을 할 수 없어요'가 뜬다 · 목록 맨 위에 선다.
    @Test
    fun everyLobbyReadsTheFieldAndClosesTheButton() {
        for (blocked in listOf(true, false, null)) {
            val on = blocked == true
            val gomoku = GomokuStore.user(SwiftJson.decode(GomokuUserRow.serializer(), json("user_id", blocked)))!!
            assertEquals(on, gomoku.isGameBlocked, "오목 $blocked")
            val chess = ChessStore.user(SwiftJson.decode(ChessUserRow.serializer(), json("user_id", blocked)))!!
            assertEquals(on, chess.isGameBlocked, "체스 $blocked")
            assertEquals(if (on) GameBlockText.lobbyUserBlocked else GamesChessText.challenge, GamesChessText.opponentRow(chess).buttonTitle)
            val tetris = TetrisDuelStore.user(SwiftJson.decode(TetrisUserRow.serializer(), json("id", blocked)))!!
            assertEquals(!on, tetris.canBeChallenged, "테트리스 $blocked")
            assertEquals(if (on) GameBlockText.lobbyUserBlocked else TetrisPhoneText.challenge, TetrisPhoneText.opponentRow(tetris).buttonTitle)
            val reversi = ReversiStore.user(SwiftJson.decode(ReversiLobbyUserRow.serializer(), json("id", blocked)))!!
            assertEquals(on, ReversiPhoneText.Lock.gameBlocked in ReversiPhoneText.locks(reversi), "뒤집기 $blocked")
            assertEquals(if (on) GameBlockText.lobbyUserBlocked else ReversiPhoneText.challenge, ReversiPhoneText.opponentRow(reversi).buttonTitle)
            val crossy = CrossyDuelStore.user(SwiftJson.decode(CrossyDuelUserRow.serializer(), json("id", blocked)))!!
            assertEquals(!on, CrossyDuelPhoneText.userStatus(crossy).canChallenge, "길건너 $blocked")
            val alkkagi = AlkkagiLobbyUser.of(SwiftJson.decode(AlkkagiLobbyUserWire.serializer(), json("id", blocked)))
            assertEquals(!on, AlkkagiPhoneText.userStatus(alkkagi).canChallenge, "알까기 $blocked")
            if (on) assertEquals(GameBlockText.lobbyUserBlocked, AlkkagiPhoneText.userStatus(alkkagi).subtitle)
            val rummy = SwiftJson.decode(RummyLobbyUser.serializer(), json("id", blocked))
            assertEquals(if (on) GamesRummyPersonStatus.gameBlocked else GamesRummyPersonStatus.working, GamesRummyLobbyPlan.status(rummy), "큐브 $blocked")
            val people = GamesRummyLobbyPlan.people(listOf(rummy))
            assertEquals(if (on) 0 else 1, people.ready.size, "큐브: 막힌 사람은 바쁜 무리(흐리게)")
            assertEquals(if (on) 1 else 0, people.busy.size)
            val mahjong = SwiftJson.decode(MahjongLobbyUser.Serializer, json("id", blocked))
            assertEquals(on, mahjong.gameBlocked == true, "마작 $blocked")
        }
    }

    // 없으면: 막힌 사람이 '신청할 수 있는 사람' 무리 앞에 서서 맨 위 줄이 회색 단추가 된다.
    @Test
    fun blockedPeopleSortBelowTheReadyOnes() {
        val ready = GomokuStore.user(SwiftJson.decode(GomokuUserRow.serializer(), json("user_id", false).replace(uuid, "00000000-0000-0000-0000-00000000000b")))!!
        val blocked = GomokuStore.user(SwiftJson.decode(GomokuUserRow.serializer(), json("user_id", true)))!!
        assertEquals(listOf(ready.id, blocked.id), GomokuStore.sortedForLobby(listOf(blocked, ready)).map { it.id })
        val chessReady = ChessStore.user(SwiftJson.decode(ChessUserRow.serializer(), json("user_id", false).replace(uuid, "00000000-0000-0000-0000-00000000000b")))!!
        val chessBlocked = ChessStore.user(SwiftJson.decode(ChessUserRow.serializer(), json("user_id", true)))!!
        assertEquals(listOf(chessReady.id, chessBlocked.id), ChessStore.sortedForLobby(listOf(chessBlocked, chessReady)).map { it.id })
        assertFalse(GamesChessChallengeGate.isEnabled(true, false, object : GamesChessGateFacts {
            override val hasOutgoing = false
            override val hasMatch = false
            override val isBusy = false
        }, null, duelsEnabled = true, userGameBlocked = true))
        assertTrue(ReversiPhoneText.lockLegend(ReversiPhoneText.Lock.gameBlocked).startsWith(GameBlockText.lobbyUserBlocked))
    }
}
