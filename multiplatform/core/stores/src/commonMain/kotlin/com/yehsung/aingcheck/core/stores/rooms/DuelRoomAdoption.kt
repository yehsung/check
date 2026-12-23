// 원본: Sources/CheckCore/DuelRoomAdoption.swift @ main 341eb4e3 — 판 9 1:1 대기방
//
// 방에서 선 판을 **이 기기가 연 판**으로 받는다(게임 스토어마다 한 줄). 방 참가는 서버가 그 게임의 신청(방장) + 수락(참가자)을 한 트랜잭션으로
// 부르므로 방장 기기는 신청 응답을 받은 적이 없다. 방 숨이 '시작됨 + 판 id' 를 돌려주면(방장) · 참가가 ok 면(참가자) 장부가 있는 게임은 장부에
// 적고 그 판을 다시 읽는다 — 다음은 게임마다 원래 길(진행 중 판으로 넘어가면 판 화면)이 그대로 한다. 알까기는 로비를 다시 읽는다.
package com.yehsung.aingcheck.core.stores.rooms

import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.crossy.noteOwnsMatch
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.noteOwnsMatch

suspend fun GomokuStore.adoptRoomMatch(matchID: String) = refreshMatch(matchID.lowercase())

suspend fun ChessStore.adoptRoomMatch(matchID: String) = refreshMatch(matchID.lowercase())

suspend fun TetrisDuelStore.adoptRoomMatch(matchID: String) {
    noteOwnsMatch(matchID.lowercase())
    refreshMatch(matchID.lowercase())
}

suspend fun ReversiStore.adoptRoomMatch(matchID: String) = refreshMatch(matchID.lowercase())

suspend fun CrossyDuelStore.adoptRoomMatch(matchID: String) {
    noteOwnsMatch(matchID.lowercase())
    refreshMatch(matchID.lowercase())
}

@Suppress("UNUSED_PARAMETER")
suspend fun AlkkagiOnlineStore.adoptRoomMatch(matchID: String) = refreshLobby()

/** 언덕 1:1 — 장부가 없다(서버 `my_device` 가 한 판 한 기기를 말한다). 그 판을 다시 읽으면 진행 판으로 넘어가며 화면이 열린다(코어 `onMatchStarted`). */
suspend fun HillDuelStore.adoptRoomMatch(matchID: String) = refreshState(matchID.lowercase())
/** 방에서 선 박치기 축구 판(아이폰 `BumpSoccerDuelStore.adoptRoomMatch`) — 판을 읽고(진행 중 판으로 처음 넘어가면 코어 `onMatchStarted` 가 화면을 연다) 로비를 가볍게 다시 읽는다. */
suspend fun BumpSoccerDuelStore.adoptRoomMatch(matchID: String) {
    refreshState(matchID.lowercase())
    loadLobby(users = false)
}

/** 방에서 선 탱크 1:1 판(12-18 — 아이폰 `TankDuelStore.adoptRoomMatch`) — 축구와 같은 길(판을 읽고 로비를 가볍게 다시 읽는다). */
suspend fun TankDuelStore.adoptRoomMatch(matchID: String) {
    refreshState(matchID.lowercase())
    loadLobby(users = false)
}
