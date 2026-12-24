// 원본: Sources/CheckMobileKit/Components/MobileComponentModels.swift:445-477(TabBarPolicy — 숨기는 화면 목록) @ 3bd04bd
//
// 판 중 라우트 목록은 한 자리(ShellTabBarRules)다 — iOS 가 탭 막대를 숨기는 화면 전부가 Android 목적지에 걸려 있는지,
// 판 중(오목·체스·1:1 테트리스·미니게임·1:1 언덕)엔 숨고 로비·관전·목록 화면엔 보이는지 잰다. 7차 e2e: 1:1 테트리스 판에서만 탭 막대가 보였다.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.core.stores.rankings.TabBarPolicy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShellTabBarRulesTest {
    private val idle = ShellTabBarRules.Play()
    private val inPlay = ShellTabBarRules.Play(tetrisMatch = true, boardScreenHides = true, hillDuelMatch = true)

    @Test
    fun everyScreenIosHidesHasAnAndroidRoute() {
        val covered = ShellTabBarRules.rows.mapNotNull { it.screen }.toSet()
        assertEquals("iOS 가 탭 막대를 숨기는데 Android 목적지가 없는 화면", emptySet<TabBarPolicy.Screen>(), TabBarPolicy.Screen.entries.toSet() - covered)
        val routes = ShellTabBarRules.rows.map { it.route }
        assertEquals("같은 목적지가 표에 두 번", routes.size, routes.toSet().size)
    }

    @Test
    fun inPlayRoutesHideTheTabBar() {
        for (route in listOf(Dest.Gomoku::class, Dest.Chess::class, Dest.Reversi::class, Dest.TetrisDuel::class, Dest.MiniGame::class, Dest.HillDuel::class, Dest.BumpSoccer::class, Dest.Tank::class)) {
            assertTrue("$route: 판 중인데 탭 막대가 보인다", ShellTabBarRules.hidesTabBar(route, inPlay))
        }
        // 1:1 언덕 드라이브 — 판(결과 포함)을 들고 있으면 숨는다(iOS 판 화면 `.hidesTabBar(for: .miniGamePlay)`). 다른 판 깃발로는 안 숨는다.
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.HillDuel::class, ShellTabBarRules.Play(hillDuelMatch = true)))
        assertFalse(ShellTabBarRules.hidesTabBar(Dest.HillDuel::class, ShellTabBarRules.Play(tetrisMatch = true, boardScreenHides = true, rummyMatch = true)))
        // 1:1 테트리스 — 판만 들고 있으면 숨는다(오목·체스 화면 알림과 무관).
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.TetrisDuel::class, ShellTabBarRules.Play(tetrisMatch = true)))
        // 아잉 큐브 — 판·결과면 숨는다.
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.Rummy::class, ShellTabBarRules.Play(rummyMatch = true)))
    }

    /** 〔판 20〕 판 도중 아래 탭이 남던 다섯 — 저마다 자기 판일 때만 숨고, 다른 게임의 판 때문에 로비에서 숨지는 않는다. */
    @Test
    fun fiveDuelsThatKeptTheTabBarNowHideItOnlyInTheirOwnMatch() {
        val own = mapOf(
            Dest.Tug::class to ShellTabBarRules.Play(tugMatch = true),
            Dest.Alkkagi::class to ShellTabBarRules.Play(alkkagiMatch = true),
            Dest.Yut::class to ShellTabBarRules.Play(yutMatch = true),
            Dest.Mahjong::class to ShellTabBarRules.Play(mahjongMatch = true),
            Dest.CrossyDuel::class to ShellTabBarRules.Play(crossyMatch = true),
        )
        for ((route, _) in own) for ((other, play) in own) {
            assertEquals("$route · 판은 $other", route == other, ShellTabBarRules.hidesTabBar(route, play))
        }
        for (route in own.keys) assertFalse("$route: 로비인데 탭 막대가 숨었다", ShellTabBarRules.hidesTabBar(route, idle))
        // 알까기 연습 판은 스토어가 몰라 화면이 알린다.
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.Alkkagi::class, ShellTabBarRules.Play(boardScreenHides = true)))
    }

    @Test
    fun lobbyAndSpectatingKeepTheTabBar() {
        // 오목·체스 로비·관전은 화면이 숨김을 알리지 않는다(iOS: 로비·관전 화면엔 `.hidesTabBar` 가 없다). 테트리스 로비도 보인다.
        // 박치기 축구 로비도 보인다(연습 판일 때만 화면이 숨김을 알린다 — 아이폰 연습 판 `.hidesTabBar(for: .miniGamePlay)`).
        // 아잉 탱크 시작 · 결과 카드도 보인다(판이 돌 때만 화면이 숨김을 알린다 — TankRoute).
        for (route in listOf(Dest.Gomoku::class, Dest.Chess::class, Dest.Reversi::class, Dest.TetrisDuel::class, Dest.Rummy::class, Dest.HillDuel::class, Dest.BumpSoccer::class, Dest.Tank::class)) {
            assertFalse("$route: 로비·관전인데 탭 막대가 숨었다", ShellTabBarRules.hidesTabBar(route, idle))
        }
    }

    @Test
    fun screensWithTheirOwnBottomChromeAlwaysHide() {
        for (route in listOf(Dest.Conversation::class, Dest.Shop::class, Dest.GrassDetail::class, Dest.GachaMachine::class, Dest.MiniGame::class)) {
            assertTrue("$route: 탭 막대가 보인다", ShellTabBarRules.hidesTabBar(route, idle))
        }
    }

    /** 〔판 10 · WP-03〕 그룹 대화방은 1:1 대화처럼 늘 탭 막대를 숨긴다(아래 입력칸). 그룹 목록 · 상세 · 관리 화면은 탭 막대가 보인다. */
    @Test
    fun teamChatHidesTheTabBarLikeConversationButGroupScreensKeepIt() {
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.TeamChat::class, idle))
        assertTrue(ShellTabBarRules.hidesTabBar(Dest.TeamChat::class, inPlay))
        val groupScreens = listOf(
            Dest.Groups::class, Dest.GroupCreate::class, Dest.GroupFind::class, Dest.GroupJoin::class,
            Dest.GroupDetail::class, Dest.GroupSettings::class, Dest.GroupRequests::class, Dest.GroupMembers::class,
        )
        for (route in groupScreens) assertFalse("$route: 그룹 화면에서 탭 막대가 숨었다", ShellTabBarRules.hidesTabBar(route, inPlay))
    }

    @Test
    fun listScreensKeepTheTabBarEvenDuringPlay() {
        val lists = listOf(
            Dest.NowHome::class, Dest.MessagesList::class, Dest.RankingsHome::class, Dest.GamesHome::class,
            Dest.MeHome::class, Dest.Settings::class, Dest.Missions::class, Dest.Profile::class, Dest.TeamRoster::class,
        )
        for (route in lists) assertFalse("$route: 목록 화면에서 탭 막대가 숨었다", ShellTabBarRules.hidesTabBar(route, inPlay))
        assertFalse("목적지를 모르면 숨기지 않는다", ShellTabBarRules.hidesTabBar(null as kotlin.reflect.KClass<*>?, inPlay))
    }
}
