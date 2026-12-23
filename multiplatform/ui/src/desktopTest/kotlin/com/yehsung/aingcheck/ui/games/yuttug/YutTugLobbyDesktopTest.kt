// 〔윷놀이 · 줄다리기 새 로비 12-11 — 대표 결재 #d_SsvLtxgNl7Wz · 상시 #r_GE21jA0jrsU4(출시 전 실제 화면) · #r_HxsSbcUerv2o(두 모드 구성 하나)〕
// 아이폰 데모 픽스처(Demo/Fixtures/games/_games-tug · _games-yut · _games-yut-room — 지어낸 사람 · 서버 시각 고정)와 같은 값으로
// 안드로이드 로비 셋(줄다리기 · 윷놀이 · 윷 '내 방')을 세워 두 모드로 그린다. 그림 = ui/build/aingcheck-snapshots/desktop/yuttug-lobby-*.png.
package com.yehsung.aingcheck.ui.games.yuttug

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.stores.yut.YutScreen
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yuttug.YutTugLobbyText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.tug.GamesTugScreen
import com.yehsung.aingcheck.ui.games.yut.GamesYutScreen
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class YutTugLobbyDesktopTest {
    private class Rig(val board: BoardGameRig, val games: GamesStore, val tug: TugStore, val yut: YutStore)

    /** 픽스처 서버로 두 스토어를 세운다. [room] 이면 윷 로비가 '내 방'(방장 · 한 사람 부름)을 들고 온다. */
    private fun rig(room: Boolean = false): Rig {
        // 데모 계정 루비 42(아이폰 데모 · 맥 렌더와 같은 값 — 세 기기 그림이 같은 장면).
        val board = BoardGameRig(me = ME) {
            respondWith("tug_lobby") { _, _ -> TUG_LOBBY }
            respondWith("tug_ranking") { _, _ -> TUG_RANKING }
            respondWith("yut_lobby") { _, _ -> if (room) YUT_LOBBY_ROOM else YUT_LOBBY }
            respondWith("yut_ranking") { _, _ -> YUT_RANKING }
            respondWith("yut_state") { _, _ -> YUT_STATE }
        }
        val tug = TugStore(board.host, board.scope, board.clock).apply {
            loopStepSeconds = 3_600.0; outgoingPollSeconds = 3_600.0; lobbyPollSeconds = 3_600.0
        }
        val yut = YutStore(board.host, board.scope, board.clock).apply { lobbyPollSeconds = 3_600.0 }
        board.scope.launch { tug.refreshLobby(); tug.loadRanking(); yut.refreshAll(); yut.loadRanking() }
        board.testScope.testScheduler.advanceTimeBy(200)
        board.testScope.testScheduler.runCurrent()
        check(tug.lobby != null && yut.lobby != null) { "로비 픽스처가 서지 않았다" }
        board.sharedRuby = 42
        return Rig(board, GamesStore(board.context), tug, yut)
    }

    private fun render(what: String, dark: Boolean, height: Int = H): PixelImage {
        val r = rig(room = what == "yut-room")
        return DesktopSnapshots.render(W, height) {
            AingTheme(dark = dark) {
                when (what) {
                    "tug" -> GamesTugScreen(r.games, r.tug, myUserID = ME, refreshHz = 60, modifier = Modifier.size(W.dp, height.dp), onBack = {})
                    else -> GamesYutScreen(r.games, r.yut, myUserID = ME, modifier = Modifier.size(W.dp, height.dp), onBack = {})
                }
            }
        }
    }

    @Test
    fun lobbiesStandInBothModes() {
        val out = DesktopSnapshots.outDir()
        for ((what, height) in listOf("tug" to H, "tug" to TALL, "yut" to H, "yut-room" to H)) {
            val dark = render(what, true, height)
            val light = render(what, false, height)
            assertFalse(dark.argb.contentEquals(light.argb), "$what: 두 모드가 같은 픽셀")
            assertTrue(dark.distinctColors() >= 40 && light.distinctColors() >= 40, "$what: 로비가 그려지지 않았다")
            val name = if (height == TALL) "$what-full" else what
            DesktopSnapshots.writePng(dark, File(out, "yuttug-lobby-$name-dark.png"))
            DesktopSnapshots.writePng(light, File(out, "yuttug-lobby-$name-light.png"))
        }
    }

    /** 줄다리기 로비 틀: 그림 띠 하나 · 받은 신청 한 줄 · 연습 카드 · 순위 줄 셋 · 옛 '내 전적' 칸 없음. */
    @Test
    fun tugLobbyFrame() = runDesktopComposeUiTest(W, TALL) {
        mainClock.autoAdvance = false
        val r = rig()
        setContent { AingTheme(dark = true) { GamesTugScreen(r.games, r.tug, myUserID = ME, refreshHz = 60, onBack = {}) } }
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.INVITE_ROW).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.RANK_ROW).assertCountEquals(3)
        onAllNodesWithText(YutTugLobbyText.tugPracticeTitle).assertCountEquals(1)
        onAllNodesWithText("내 전적").assertCountEquals(0)
    }

    /** 윷 '내 방': 방장 한 자리 + 빈 자리 하나 · 부른 사람은 [부름]. */
    @Test
    fun yutRoomSeats() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val r = rig(room = true)
        assertEquals(YutScreen.room, r.yut.screen)
        setContent { AingTheme(dark = true) { GamesYutScreen(r.games, r.yut, myUserID = ME, onBack = {}) } }
        mainClock.advanceTimeBy(500)
        onAllNodesWithText(YutTugLobbyText.emptySeat).assertCountEquals(1)
        onAllNodesWithText(YutTugLobbyText.invitedButton, useUnmergedTree = true).assertCountEquals(1)
    }

    private companion object {
        const val W = 412
        const val H = 915
        const val TALL = 1500
        const val ME = "d0000000-0000-4000-8000-000000000001"
        const val NOW = 1800000000000L
        val TUG_LOBBY = """
            {"status":"ok","server_now_ms":$NOW,"stakes":[3,5,10],"beats":41,"line":15,"duration_ms":20000,
             "me":{"ruby_balance":42,"wins":3,"losses":3,"draws":0,"active_match_id":null,
              "incoming":[{"match_id":"7a1c0d2e-3f40-4a51-8b62-9c7d0e1f2a01","from":{"id":"b03bcc8f-508f-42f8-8b48-59fd9dd4c462","display_name":"솜사탕","character":"fox"},
                "to":{"id":"$ME","display_name":"지우","character":"aing"},"stake":5,"expires_at_ms":${NOW + 42_000}}],"outgoing":null},
             "users":[
              {"id":"b03bcc8f-508f-42f8-8b48-59fd9dd4c462","display_name":"솜사탕","character":"fox","is_working":true,"in_match":false,"capable":true},
              {"id":"c14cdd90-619f-43f9-9c59-6aeee0ee5d73","display_name":"구름빵","character":"squirrel","is_working":false,"in_match":false,"capable":true},
              {"id":"e25dee01-7a2b-4c3d-9e4f-5a6b7c8d9e01","display_name":"달토끼","character":"ghost","is_working":true,"in_match":true,"capable":true},
              {"id":"f36eff12-8b3c-4d4e-8f50-6b7c8d9e0f12","display_name":"옛폰","character":"jellyfish","is_working":false,"in_match":false,"capable":false}]}
        """.trimIndent()
        val TUG_RANKING = """
            {"status":"ok","server_now_ms":$NOW,"me":{"rank":2,"wins":3,"losses":3,"draws":0,"points":0},
             "rows":[{"rank":1,"id":"b03bcc8f-508f-42f8-8b48-59fd9dd4c462","display_name":"솜사탕","character":"fox","wins":6,"losses":2,"draws":1,"points":4},
                     {"rank":2,"id":"$ME","display_name":"지우","character":"aing","wins":3,"losses":3,"draws":0,"points":0},
                     {"rank":3,"id":"c14cdd90-619f-43f9-9c59-6aeee0ee5d73","display_name":"구름빵","character":"squirrel","wins":1,"losses":4,"draws":0,"points":-3}]}
        """.trimIndent()
        private fun person(id: String, name: String, ch: String) = """{"user_id":"$id","display_name":"$name","character":"$ch"}"""
        private val SOM = person("b03bcc8f-508f-42f8-8b48-59fd9dd4c462", "솜사탕", "fox")
        private val GU = person("c14cdd90-619f-43f9-9c59-6aeee0ee5d73", "구름빵", "squirrel")
        private val DAL = person("e25dee01-7a2b-4c3d-9e4f-5a6b7c8d9e01", "달토끼", "ghost")
        private val MIN = person("a47f0023-9c4d-4e5f-9061-7c8d9e0f1a23", "민수", "shiba")
        private val MEP = person(ME, "지우", "aing")
        private fun room(id: String, host: String, created: Long, public: Boolean = true) =
            """{"id":"$id","status":"forming","is_public":$public,"seats_max":2,"teams":false,"host":$host,"joined_count":1,"created_at_ms":$created,"expires_at_ms":${NOW + 600_000}}"""
        private val YUT_USERS = """[
            {"user_id":"b03bcc8f-508f-42f8-8b48-59fd9dd4c462","display_name":"솜사탕","character":"fox","is_working":true,"in_match":false,"capable":true},
            {"user_id":"c14cdd90-619f-43f9-9c59-6aeee0ee5d73","display_name":"구름빵","character":"squirrel","is_working":false,"in_match":false,"capable":true},
            {"user_id":"f36eff12-8b3c-4d4e-8f50-6b7c8d9e0f12","display_name":"옛폰","character":"jellyfish","is_working":false,"in_match":false,"capable":false}]"""
        private const val MY_ROOM = "9b2d1e3f-4a50-4b61-8c72-0d8e1f2a3bff"
        val YUT_LOBBY = """
            {"status":"ok","server_now_ms":$NOW,"room_ttl_seconds":600,"max_invites":5,"decision_ms":15000,"pieces_per_side":4,
             "me":{"record":{"games":3,"wins":2},"room":null,"active_match_id":null},
             "invites":[${room("9b2d1e3f-4a50-4b61-8c72-0d8e1f2a3b01", GU, NOW - 20_000, public = false)}],
             "public_rooms":[${room("9b2d1e3f-4a50-4b61-8c72-0d8e1f2a3b02", DAL, NOW - 125_000)},${room("9b2d1e3f-4a50-4b61-8c72-0d8e1f2a3b03", MIN, NOW - 15_000)}],
             "users":$YUT_USERS}
        """.trimIndent()
        val YUT_LOBBY_ROOM = """
            {"status":"ok","server_now_ms":$NOW,"room_ttl_seconds":600,"max_invites":5,"decision_ms":15000,"pieces_per_side":4,
             "me":{"record":{"games":3,"wins":2},"room":${room(MY_ROOM, MEP, NOW - 30_000)},"active_match_id":null},
             "invites":[],"public_rooms":[${room("9b2d1e3f-4a50-4b61-8c72-0d8e1f2a3b02", DAL, NOW - 125_000)}],"users":$YUT_USERS}
        """.trimIndent()
        val YUT_RANKING = """
            {"status":"ok","me":{"games":3,"wins":2,"rank":2},
             "rows":[{"rank":1,"user":$SOM,"wins":6,"games":8},{"rank":2,"user":$MEP,"wins":2,"games":3,"is_me":true},{"rank":3,"user":$DAL,"wins":1,"games":4}]}
        """.trimIndent()
        val YUT_STATE = """
            {"status":"ok","server_now_ms":$NOW,"state":{"id":"$MY_ROOM","status":"forming","is_public":true,"seats_max":2,"teams":false,
             "host":$MEP,"created_at_ms":${NOW - 30_000},"expires_at_ms":${NOW + 600_000},"seq":1,
             "members":[{"user":$MEP,"state":"joined","is_host":true},{"user":$GU,"state":"invited","is_host":false}]}}
        """.trimIndent()
    }
}
