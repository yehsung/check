package com.yehsung.aingcheck.ui.games.mahjong

// 〔새 디자인 4단계 · 로비 틀 §6-2〕 마작 로비 — 옛 머리 카드(전적 · [혼자 연습] · [규칙]) → 그림 띠 · 연습 상대 카드(사람 위) · 머리 책.
// 받은 초대 · 공개 방은 한 카드 안 줄. 기준 그림 = ui/snapshots/games/mahjong/desktop/phone-mahjong-lobby-{dark,light}.png(기준선 = 내 루비 딱지 숫자 · 더 많은 쪽 — 적으면 [참가]가 흐려진다).
// 픽스처(mahjong_lobby__invites)의 이름은 서버 시험 계정 id 라 그림이 읽히지 않는다 — 같은 꼴로 이름만 사람 이름을 쓴다.

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.mahjong.applyLobby
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.stores.mahjong.MahjongLobbyResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneMahjongLobbyDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun person(id: String, name: String, character: String? = null) =
        """{"id":"$id","character":${character?.let { "\"$it\"" } ?: "null"},"avatar_url":null,"display_name":"$name"}"""

    private fun room(id: String, host: String, hostName: String, others: List<Pair<String, String>>, stake: Int, format: String, public: Boolean, invited: String? = null): String {
        val seats = (listOf(host to hostName) + others).joinToString(",") { (i, n) -> """{"user":${person(i, n)},"state":"joined"}""" } +
            (invited?.let { """,{"user":${person(ME, "나")},"state":"invited"}""" } ?: "")
        return """{"id":"$id","host":${person(host, hostName)},"seats":[$seats],"stake":$stake,"format":"$format","is_public":$public,"max_seats":4,"expires_at_ms":${NOW_MS + 600_000}}"""
    }

    private fun lobbyJson(ruby: Long): String {
        val invite = room("46e50796-140c-433d-9de6-6271c3cc8f85", A, "구름빵", listOf(B to "솜사탕"), 5, "tonpuu", false, invited = ME)
        val public1 = room("1ec0724f-9880-48c1-a1ca-4af78210d6e4", C, "달토끼", listOf(D to "호두과자"), 3, "hanchan", true)
        val public2 = room("2ec0724f-9880-48c1-a1ca-4af78210d6e5", E, "보리차", emptyList(), 10, "tonpuu", true)
        val users = listOf(
            """{"id":"$A","display_name":"구름빵","capable":true,"in_match":false,"is_working":true,"focus_mode":false,"character":"fox","avatar_url":null}""",
            """{"id":"$F","display_name":"민트별","capable":true,"in_match":false,"is_working":false,"focus_mode":false,"character":null,"avatar_url":null}""",
            """{"id":"$C","display_name":"달토끼","capable":true,"in_match":true,"is_working":true,"focus_mode":false,"character":"shiba","avatar_url":null}""",
        ).joinToString(",")
        return """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"formats":["tonpuu","hanchan"],"bank_ms":20000,"base_ms":5000,"max_invites":6,"room_ttl_seconds":600,""" +
            """"me":{"room":null,"record":{"games":6,"firsts":2,"seconds":1,"thirds":2,"fourths":1,"avg_rank":2.3},"ruby_balance":$ruby,"active_match_id":null},""" +
            """"invites":[$invite],"public_rooms":[$public1,$public2],"users":[$users]}"""
    }

    private class Rig(val h: UiGamesHarness, val mahjong: MahjongStore, val games: GamesStore)

    private fun rig(ruby: Long): Rig {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val mahjong = MahjongStore(null, h.storeScope, clock = { NOW }, botContext = h.storeScope.coroutineContext.minusKey(Job))
        mahjong.timersEnabled = false
        h.mahjong = mahjong
        mahjong.applyLobby(SwiftJson.decode(MahjongLobbyResponse.Serializer, lobbyJson(ruby)))
        h.tetris.rubyBalance = ruby
        return Rig(h, mahjong, GamesStore(h.context))
    }

    private fun scene(dark: Boolean, ruby: Long = 100): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { rig(ruby) })
        return {
            val x = remember { pool.removeFirst() }
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalGamesPhoneDesign provides true) {
                    GamesMahjongScreen(x.games, x.mahjong, "나", null, modifier = Modifier.size(W.dp, H.dp))
                }
            }
        }
    }

    @Test fun lobbyDark() = W4cDesktopSnapshots.check("games/mahjong", "phone-mahjong-lobby-dark", W, H, scene(true), scene(true, ruby = 999))
    @Test fun lobbyLight() = W4cDesktopSnapshots.check("games/mahjong", "phone-mahjong-lobby-light", W, H, scene(false), scene(false, ruby = 999))

    /** 띠 하나 · 연습 상대 카드 하나(옛 [혼자 연습] 꼬리표) · 머리 책(옛 [규칙] 꼬리표) → 규칙 시트. */
    @Test
    fun lobbyFrameKeepsPracticeAndRulesEntrances() = runDesktopComposeUiTest(W, H) {
        val x = rig(100)
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = false) { GamesMahjongScreen(x.games, x.mahjong, "나", null) } }
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(1)
        onAllNodesWithTag(MahjongLobbyTags.PRACTICE).assertCountEquals(1)
        onAllNodesWithTag(MahjongLobbyTags.RULES).assertCountEquals(1)
        onNodeWithTag(MahjongLobbyTags.RULES).performClick()
        mainClock.advanceTimeBy(800)
        onAllNodesWithText(GamesMahjongText.rules, substring = true).fetchSemanticsNodes().let { check(it.isNotEmpty()) { "규칙 시트가 서지 않았다" } }
    }

    private companion object {
        const val W = 390
        const val H = 1500
        const val POOL = 6
        const val NOW_MS = 1_793_699_161_571L
        val NOW = SwiftDate(NOW_MS / 1000.0)
        const val ME = "e0278372-6aa1-4b32-affe-64cc84e1f5ce"
        const val A = "0e57a3c9-f9a2-4f0c-b585-d78604e285e5"
        const val B = "102fac6b-377f-4d6e-9e9f-e1fb5991b46d"
        const val C = "5e1d6a06-098d-4804-9ae1-8689fbb9517d"
        const val D = "03a713f2-1d88-49bb-abc3-7fe29b4d1dde"
        const val E = "13b80d6b-7d47-4aa6-b86e-629488587a43"
        const val F = "176572e1-04d3-4e3d-8b38-b00783dc21df"
    }
}
