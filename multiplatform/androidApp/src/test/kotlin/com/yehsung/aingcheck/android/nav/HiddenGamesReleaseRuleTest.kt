// 원본: 없음 — 숨겨 둔 두 게임(박치기 축구 · 혼자 하는 탱크)을 내는 앱에 안 싣는 배선.
//
//  ① R8 규칙이 부르는 이름이 실제 함수와 같다 — 어긋나면 R8 은 말없이 지나가고 두 게임이 통째로 실린다(다 만든 파일은 release_tool.py verify 가 잰다).
//  ② 그 모양에서 두 게임으로 가는 목적지 · 탭 막대 줄이 없다. 1:1 탱크와 다른 게임은 그대로다.
//  ③ 그림은 출시 스크립트가 켠 속성으로만 빠진다.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.push.NotificationSpecs
import com.yehsung.aingcheck.android.push.PushDecision
import com.yehsung.aingcheck.android.screens.games.hub.GamesRoutes
import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.foundation.ship.shipsSoloTank
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HiddenGamesReleaseRuleTest {
    private fun code(path: String): String =
        RepoFiles.readText(path).lineSequence().filterNot { it.trimStart().startsWith("#") || it.trimStart().startsWith("//") }.joinToString("\n")

    @Test
    fun theShrinkerRuleNamesTheRealFunctions() {
        val rules = code("multiplatform/androidApp/proguard-rules.pro")
        val rule = Regex("""-assumenosideeffects class (\S+ShippedGamesKt) \{([^}]*)\}""").find(rules)
        assertTrue("두 게임을 빼는 규칙이 없다", rule != null)
        val owner = Class.forName(rule!!.groupValues[1])
        val named = Regex("""public static boolean (\w+)\(\) return false;""").findAll(rule.groupValues[2]).map { it.groupValues[1] }.toSet()
        assertEquals(setOf("shipsBumpSoccer", "shipsSoloTank"), named)
        for (name in named) assertEquals(name, java.lang.Boolean.TYPE, owner.getMethod(name).returnType)
    }

    @Test
    fun theShippedAppHasNoWayToTheTwoGames() {
        assertTrue("개발판 · 시험은 두 게임을 싣는다", shipsBumpSoccer() && shipsSoloTank())
        assertEquals(Dest.BumpSoccer, GamesRoutes.destination(GamesDestination.BumpSoccer))
        assertEquals(Dest.Tank, GamesRoutes.destination(GamesDestination.Tank))
        val all = ShellTabBarRules.rows.map { it.route }.toSet() // 목록은 한 번 만든다 — 개발판 모양에서 먼저 읽는다.
        assertTrue(Dest.BumpSoccer::class in all && Dest.Tank::class in all)
        likeTheShippedApp {
            assertNull(GamesRoutes.destination(GamesDestination.BumpSoccer))
            assertNull(GamesRoutes.destination(GamesDestination.Tank))
            assertEquals(Dest.TankDuel, GamesRoutes.destination(GamesDestination.TankDuel))
        }
    }

    /** 축구 알림은 종류가 없다 — 와도 버린다(내는 앱에서도 꺼지지 않는다). */
    @Test
    fun aSoccerNotificationIsDropped() {
        val data = mapOf("type" to "bump_soccer_invite", "match_id" to "m-1", "title" to "신청", "body" to "신청")
        for (duels in listOf(false, true)) {
            assertTrue(NotificationSpecs.decide(data, viewing = null, duelsEnabled = duels) is PushDecision.Drop)
            likeTheShippedApp { assertTrue(NotificationSpecs.decide(data, viewing = null, duelsEnabled = duels) is PushDecision.Drop) }
        }
    }

    @Test
    fun onlyTheReleaseScriptLeavesThePictureOut() {
        val script = code("multiplatform/scripts/release-android.sh")
        val builds = script.lines().filter { it.contains("gradle_cmd=(") }
        assertEquals(2, builds.size)
        for (line in builds) assertTrue("그림을 빼지 않고 내는 앱을 만든다: $line", "-Paingcheck.leaveOutHiddenGames=true" in line)
        val helper = code("multiplatform/build-logic/src/main/kotlin/AingcheckHiddenGames.kt")
        assertTrue("기본은 싣는다", ".orElse(false)" in helper)
        assertTrue("\"hub-bump_soccer.webp\"" in helper)
        assertFalse("1:1 탱크가 쓰는 그림이다", "hub-tank" in helper)
        assertTrue("if (leavesOutHiddenGames.get()) exclude(AingcheckHiddenGames.artFiles)" in code("multiplatform/ui/build.gradle.kts"))
    }
}
