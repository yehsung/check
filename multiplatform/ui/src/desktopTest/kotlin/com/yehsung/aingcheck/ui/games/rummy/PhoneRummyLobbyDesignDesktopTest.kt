package com.yehsung.aingcheck.ui.games.rummy

// 〔새 디자인 4단계 · 로비 틀 §6-2〕 큐브 로비 — 옛 '전적 · 내 루비' 두 칸 → 게임 그림 띠(같은 두 값을 그림 위 딱지로).
// 기준 그림 = ui/snapshots/games/rummy/desktop/phone-rummy-lobby-{dark,light}.png. 기준선은 내 루비 딱지 숫자 하나(더 많은 쪽 — 적으면 판돈 막힘으로 단추가 흐려져 여러 군데가 바뀐다).

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.rummy.RummySeatFace
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.rummy.applyLobby
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.RummyLobby
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.games.minigame.UiFixtures
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneRummyLobbyDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun room(id: String, host: String, hostName: String, stake: Int): String =
        """{"id":"$id","host":{"id":"$host","display_name":"$hostName"},"stake":$stake,"is_public":true,"expires_at_ms":${NOW_MS + 600_000},"max_seats":4,""" +
            """"seats":[{"user_id":"$host","display_name":"$hostName","state":"joined","seat_no":0}]}"""

    private fun lobbyJson(ruby: Long): String =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"me":{"ruby_balance":$ruby,"games":4,"wins":1},""" +
            """"invites":[${room("7e7e0000-0000-4000-8000-000000000071", "7e7e0000-0000-4000-8000-0000000000b1", "구름빵", 5)}],""" +
            """"public_rooms":[${room("7e7e0000-0000-4000-8000-000000000072", "7e7e0000-0000-4000-8000-0000000000b2", "솜사탕", 10)}],"users":[""" +
            """{"id":"7e7e0000-0000-4000-8000-0000000000a1","display_name":"가은","capable":true,"is_working":true},""" +
            """{"id":"7e7e0000-0000-4000-8000-0000000000a2","display_name":"나래","capable":true,"in_match":true},""" +
            """{"id":"7e7e0000-0000-4000-8000-0000000000a3","display_name":"다솜","capable":true,"focus_mode":true},""" +
            """{"id":"7e7e0000-0000-4000-8000-0000000000a4","display_name":"라온","capable":false}]}"""

    private class Rig(val rummy: RummyStore, val games: GamesStore)

    private fun rig(ruby: Long): Rig {
        val scope = TestScope()
        val config = AppConfig(duelsEnabled = true)
        val h = UiGamesHarness(scope, config) { null }
        val rummy = RummyStore(h.storeScope, UiRummyHost(h.sessionStore, config) { NOW }).also {
            it.clock = { NOW }
            it.pollStepSeconds = Double.POSITIVE_INFINITY
            it.heartbeatEnabled = false
            it.deadlineWakeEnabled = false
            it.rankingEnabled = false
        }
        h.rummy = rummy
        runBlocking { rummy.applyLobby(SwiftJson.decode(RummyLobby.serializer(), lobbyJson(ruby))) }
        return Rig(rummy, GamesStore(h.context))
    }

    private fun scene(dark: Boolean, ruby: Long = 120): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { rig(ruby) })
        return {
            val x = remember { pool.removeFirst() }
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalGamesPhoneDesign provides true) {
                    // 로비 뷰는 바탕을 칠하지 않는다(앱은 GamesRummyScreen 이 칠한다) — 그림이 투명 바탕이 되지 않게 여기서 칠한다.
                    GamesRummyLobbyView(x.games, x.rummy, UiFixtures.USER, ME, onRules = {}, onBack = {}, now = { NOW },
                        modifier = Modifier.size(W.dp, H.dp).background(AingTheme.colors.background))
                }
            }
        }
    }

    @Test fun lobbyDark() = W4cDesktopSnapshots.check("games/rummy", "phone-rummy-lobby-dark", W, H, scene(true), scene(true, ruby = 999))
    @Test fun lobbyLight() = W4cDesktopSnapshots.check("games/rummy", "phone-rummy-lobby-light", W, H, scene(false), scene(false, ruby = 999))

    /** 띠 하나 · 옛 두 칸 없음 — 전적 딱지 · 루비 딱지가 선다. */
    @Test
    fun heroCarriesRecordAndRuby() = runDesktopComposeUiTest(W, H) {
        val x = rig(120)
        setContent { AingTheme(dark = false) { GamesRummyLobbyView(x.games, x.rummy, UiFixtures.USER, ME, onRules = {}, onBack = {}, now = { NOW }) } }
        waitForIdle()
        onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.HERO_RECORD, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.HERO_RUBY, useUnmergedTree = true).assertCountEquals(1)
    }

    private companion object {
        const val W = 390
        const val H = 1300
        const val POOL = 6
        const val NOW_MS = 1_800_000_000_000L
        val NOW = SwiftDate(1_800_000_000.0)
        val ME = RummySeatFace("나", null, null)
    }
}
