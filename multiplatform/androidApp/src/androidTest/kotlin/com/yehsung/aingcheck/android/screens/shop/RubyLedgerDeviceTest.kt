// 〔판 13 · A02〕 본인 루비 내역(계약 A02-ruby-ledger-page-contract.md) — 에뮬레이터(창 없이) · 스텁 서버(운영 호출 없음).
//  ① 함수 있는 서버: 지금 잔액 · 날짜 머리(오늘 · 어제 · '12월 4일 금요일') · 받음(초록 +) / 씀(−) · 덧붙임 · 잔액 — 밝음 · 어두움
//  ② 함수 없는 서버(404 · PGRST202 — 옛 서버 · 되돌림 대비): '지금은 루비 내역을 볼 수 없어요' · 앱이 아는 잔액은 보인다
//  ③ 상점: 막대의 루비 칩 · 맨 위 '루비 내역 ›' 줄(누르면 내역)
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.shop

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.core.stores.me.MeContext
import com.yehsung.aingcheck.core.stores.me.MeLinks
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.RubyBalanceCell
import com.yehsung.aingcheck.core.stores.me.RubyLedgerText
import com.yehsung.aingcheck.core.stores.me.loadShop
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.MeShopScreen
import com.yehsung.aingcheck.ui.shop.RubyLedgerScreen
import com.yehsung.aingcheck.ui.shop.RubyLedgerTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.datetime.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class RubyLedgerDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private class Rig(val h: ScreenHarness, val scope: TestScope, val me: MeStore)

    /** [ledger] null = 함수 없음(404). */
    private fun rig(ledger: String?): Rig {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.overrideStatus = { r -> if (r.rpcName == "ruby_ledger_page" && ledger == null) 404 else null }
        h.override = { r ->
            when (r.rpcName) {
                "ruby_ledger_page" -> ledger ?: MISSING_FUNCTION
                "shop_state" -> SHOP
                else -> null
            }
        }
        instrumentation.runOnMainSync { h.signIn() }
        pump(scope)
        val me = MeStore(
            MeContext(h.context.sessionStore, AppConfig(), RubyBalanceCell(), MeLinks.None),
            h.storeScope,
            DrawableCharacterSource.of(listOf("aing", "fox", "squirrel", "ghost", "shiba", "jellyfish", "robot")),
        )
        return Rig(h, scope, me)
    }

    private fun showLedger(r: Rig, dark: Boolean) {
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        RubyLedgerScreen(r.me.rubyLedger, onBack = {}, nowEpochSeconds = { NOW }, zone = TimeZone.of("Asia/Seoul"), knownBalance = r.me.rubyBalance)
                    }
                }
            }
        }
        pump(r.scope)
    }

    @Test
    fun listShowsDaysAmountsAndDetails() {
        val r = rig(LEDGER)
        showLedger(r, dark = false)
        compose.waitUntil(10_000) { exists(RubyLedgerTags.row(305)) }
        assertTrue(texts("오늘") && texts("어제") && texts("12월 4일 금요일"))
        assertEquals(listOf("""{"p_limit":30}"""), r.h.requests.filter { it.rpcName == "ruby_ledger_page" }.map { it.bodyText })
        shot("ruby-ledger-1-list")
    }

    @Test
    fun listInDarkMode() {
        val r = rig(LEDGER)
        showLedger(r, dark = true)
        compose.waitUntil(10_000) { exists(RubyLedgerTags.row(305)) }
        shot("ruby-ledger-2-list-dark")
    }

    @Test
    fun soonBeforeTheServerHasTheFunction() {
        val r = rig(null)
        // 상점에서 들어온 길 그대로 — 앱이 아는 잔액(상점 읽기)이 잔액 칸을 채운다.
        instrumentation.runOnMainSync { r.h.storeScope.launch { r.me.loadShop() } }
        pump(r.scope)
        showLedger(r, dark = false)
        compose.waitUntil(10_000) { exists(RubyLedgerTags.UNAVAILABLE) }
        assertTrue(texts(RubyLedgerText.unavailable))
        shot("ruby-ledger-3-soon")
    }

    @Test
    fun shopHasBothDoors() {
        val r = rig(LEDGER)
        instrumentation.runOnMainSync { r.h.storeScope.launch { r.me.loadShop() } }
        pump(r.scope)
        var opened = 0
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        MeShopScreen(r.me, onBack = {}, onOpenMachine = {}, onOpenLedger = { opened++ })
                    }
                }
            }
        }
        pump(r.scope)
        compose.waitUntil(10_000) { exists(RubyLedgerTags.SHOP_ENTRY) }
        shot("ruby-ledger-4-shop")
        compose.onNodeWithTag(RubyLedgerTags.SHOP_ENTRY).performClick()
        compose.onNodeWithTag(RubyLedgerTags.SHOP_CHIP).performClick()
        compose.waitForIdle()
        assertEquals(2, opened)
    }

    // ---------------------------------------------------------------- 공용

    private fun texts(text: String) = compose.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(300)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        /** 2026-12-05 15:30 UTC = 12-06 00:30 서울. */
        const val NOW = 1_796_484_600.0
        const val MISSING_FUNCTION = """{"code":"PGRST202","message":"Could not find the function public.ruby_ledger_page(p_before_id, p_limit) in the schema cache"}"""

        val LEDGER = """{"status":"ok","balance":125,"items":[""" + listOf(
            """{"id":305,"at":"2026-12-05T15:20:00+00:00","kst_day":"2026-12-06","delta":-12,"balance_after":125,"kind":"ultra","game":null,"label":"울트라 사기","extra":{"count":3}}""",
            """{"id":304,"at":"2026-12-05T15:05:00+00:00","kst_day":"2026-12-06","delta":9,"balance_after":137,"kind":"duel_prize","game":"gomoku","label":"1:1 오목 상금","extra":{"stake":5,"gross":10,"fee":1}}""",
            """{"id":303,"at":"2026-12-05T12:40:00+00:00","kst_day":"2026-12-05","delta":-5,"balance_after":128,"kind":"duel_stake","game":"gomoku","label":"1:1 오목 판돈","extra":{"stake":5}}""",
            """{"id":302,"at":"2026-12-05T09:10:00+00:00","kst_day":"2026-12-05","delta":-50,"balance_after":133,"kind":"gacha","game":null,"label":"뽑기","extra":{"character":"robot","duplicate":false}}""",
            """{"id":301,"at":"2026-12-05T06:00:00+00:00","kst_day":"2026-12-05","delta":20,"balance_after":183,"kind":"work_mission","game":null,"label":"근무 3시간 미션","extra":{"hours":3,"lap":1}}""",
            """{"id":300,"at":"2026-12-04T11:30:00+00:00","kst_day":"2026-12-04","delta":-10,"balance_after":163,"kind":"megaphone","game":null,"label":"확성기","extra":{"recipients":12}}""",
            """{"id":299,"at":"2026-12-04T02:00:00+00:00","kst_day":"2026-12-04","delta":30,"balance_after":173,"kind":"minigame_prize","game":"flappy","label":"플래피 아잉 1등 상금","extra":{"rank":1,"day":"2026-12-03"}}""",
            """{"id":298,"at":"2026-12-03T01:00:00+00:00","kst_day":"2026-12-03","delta":100,"balance_after":143,"kind":"welcome","game":null,"label":"가입 선물"}""",
        ).joinToString(",") + """],"next_before_id":null}"""

        const val SHOP = """{"ruby_balance":125,"ultra_balance":2,"ultra_price":5,"ultra_buy_max":20,"characters":[""" +
            """{"id":"fox","price":60,"owned":true,"gacha_only":false,"gift_only":false},""" +
            """{"id":"squirrel","price":60,"owned":false,"gacha_only":false,"gift_only":false},""" +
            """{"id":"ghost","price":100,"owned":false,"gacha_only":false,"gift_only":false},""" +
            """{"id":"robot","price":200,"owned":false,"gacha_only":false,"gift_only":false}]}"""
    }
}
