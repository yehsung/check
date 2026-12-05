// 〔판 13 · A02〕 본인 루비 내역 화면(계약 A02-ruby-ledger-page-contract.md) — 데스크톱 오프스크린.
//  ① 함수 없는 서버(404 · PGRST202 — 옛 서버 · 되돌림 대비)는 '지금은 루비 내역을 볼 수 없어요'(실패 줄 아님). 기준선: 함수 있는 서버는 줄이 선다.
//  ② 날짜 머리(서울 날짜) · 금액 부호(+ 받음 · − 씀) · 덧붙임 · 잔액.
//  ③ 끝까지 내리면 다음 쪽을 받은 커서로 부르고, 끝이면 '처음 내역까지 다 봤어요'. 위에 있을 때는 다음 쪽을 부르지 않는다.
//  ④ 상점: 문(막대 루비 칩 · '루비 내역 ›' 줄)은 onOpenLedger 를 줄 때만 선다(Windows 동결 조립은 주지 않는다).
package com.yehsung.aingcheck.ui.shop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.RubyLedgerStore
import com.yehsung.aingcheck.core.stores.me.RubyLedgerText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.datetime.TimeZone
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class RubyLedgerScreenDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private class Rig(val h: ScreenHarness, val store: RubyLedgerStore) {
        fun pages(): List<RecordedRequest> = h.requests.filter { it.rpcName == "ruby_ledger_page" }
    }

    /**
     * [pages] null = 함수 없음(404). 아니면 첫 쪽(본문에 p_before_id 없음) = pages[0], 다음 쪽 = pages[1].
     * 요청 수로 고르지 않는다 — 하네스가 한 요청에 override 를 두 번 부른다.
     */
    private fun TestScope.rig(pages: List<String>?): Rig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.overrideStatus = { r -> if (r.rpcName == "ruby_ledger_page" && pages == null) 404 else null }
        h.override = { r ->
            if (r.rpcName == "ruby_ledger_page") {
                if (pages == null) MISSING_FUNCTION else pages[if ("p_before_id" in r.bodyText) minOf(1, pages.lastIndex) else 0]
            } else {
                null
            }
        }
        h.signIn()
        advanceUntilIdle()
        return Rig(h, RubyLedgerStore(h.context, h.storeScope))
    }

    @Composable
    private fun Screen(store: RubyLedgerStore, knownBalance: Long? = null) =
        RubyLedgerScreen(store, onBack = {}, nowEpochSeconds = { NOW }, zone = TimeZone.of("Asia/Seoul"), knownBalance = knownBalance)

    @Test
    fun soonBeforeTheServerHasTheFunctionAndRowsOnceItDoes() = runTest {
        val missing = rig(pages = null)
        runComposeUiTest {
            setContent { frame { Screen(missing.store) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(RubyLedgerText.unavailable).assertExists()
            onNodeWithTag(RubyLedgerTags.FAILED).assertDoesNotExist()
            // 잔액을 모르면 칸을 뺀다(– 를 지어 보이지 않는다).
            onNodeWithTag(RubyLedgerTags.BALANCE).assertDoesNotExist()
        }
        assertEquals(1, missing.pages().size)
        // 앱이 아는 잔액이 있으면 '볼 수 없어요'에서도 잔액 칸이 선다.
        val known = rig(pages = null)
        runComposeUiTest {
            setContent { frame { Screen(known.store, knownBalance = 77) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(RubyLedgerTags.BALANCE).assertExists()
            onNodeWithText(RubyLedgerText.unavailable).assertExists()
        }

        // 기준선: 함수 있는 서버 — 날짜 머리 · 금액 · 덧붙임 · 잔액.
        val ready = rig(pages = listOf(FIRST_END))
        runComposeUiTest {
            setContent { frame { Screen(ready.store) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(RubyLedgerText.unavailable).assertDoesNotExist()
            onNodeWithTag(RubyLedgerTags.day("2026-12-06")).assertExists()
            onNodeWithText("오늘").assertExists()
            onNodeWithText("어제").assertExists()
            onNodeWithTag(RubyLedgerTags.row(203)).assertContentDescriptionEquals("울트라 사기, 3개, 12 루비 씀, 잔액 125, 10:54")
            onNodeWithTag(RubyLedgerTags.row(202)).assertContentDescriptionEquals("1:1 오목 상금, 판돈 5 · 수수료 1, 9 루비 받음, 잔액 137, 09:00")
            onNodeWithTag(RubyLedgerTags.END).assertExists()
        }
        assertEquals(listOf("""{"p_limit":30}"""), ready.pages().map { it.bodyText })
    }

    @Test
    fun scrollingToTheEndAsksForTheNextPageWithTheServerCursor() = runTest {
        val r = rig(pages = listOf(longPage(ids = 300L downTo 271L, next = 271), longPage(ids = 270L downTo 260L, next = null)))
        runComposeUiTest {
            setContent { frame { Screen(r.store) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 위에 있을 때는 첫 쪽만 — 첫 쪽이 붙은 뒤 화면이 띄운 일까지 다 돌려 보고 잰다(한 바퀴만 돌리면 날아갈 요청이 아직 안 나간다).
            repeat(2) {
                testScheduler.advanceUntilIdle()
                waitForIdle()
            }
            assertEquals(1, r.pages().size, "화면이 위에 있는데 다음 쪽을 불렀다")
            onNodeWithTag(RubyLedgerTags.LIST).performScrollToNode(hasTestTag(RubyLedgerTags.row(275)))
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(RubyLedgerTags.LIST).performScrollToNode(hasTestTag(RubyLedgerTags.END))
            onNodeWithTag(RubyLedgerTags.END).assertExists()
        }
        assertEquals(listOf("""{"p_limit":30}""", """{"p_before_id":271,"p_limit":30}"""), r.pages().map { it.bodyText })
        assertEquals(41, r.store.items.size)
    }

    @Test
    fun shortPagesKeepLoadingUntilTheScreenIsFullOrTheListEnds() = runTest {
        // 쪽마다 세 줄 — 화면이 안 차서 끝 칸이 계속 보인다. 새 쪽이 붙을 때마다 다시 재서 끝(null)까지 잇는다.
        val r = rig(pages = listOf(longPage(ids = 300L downTo 298L, next = 298)))
        r.h.override = { req ->
            when {
                req.rpcName != "ruby_ledger_page" -> null
                "\"p_before_id\":298" in req.bodyText -> longPage(ids = 297L downTo 295L, next = 295)
                "\"p_before_id\":295" in req.bodyText -> longPage(ids = 294L downTo 292L, next = null)
                else -> longPage(ids = 300L downTo 298L, next = 298)
            }
        }
        runComposeUiTest {
            setContent { frame { Screen(r.store) }() }
            repeat(4) {
                waitForIdle()
                testScheduler.advanceUntilIdle()
            }
            waitForIdle()
            assertEquals(
                listOf("""{"p_limit":30}""", """{"p_before_id":298,"p_limit":30}""", """{"p_before_id":295,"p_limit":30}"""),
                r.pages().map { it.bodyText },
                "items=${r.store.items.map { it.id }} more=${r.store.hasMore} loading=${r.store.isLoadingMore} failed=${r.store.moreFailed}",
            )
            // 아홉 줄이면 화면이 넘친다 — 끝 글은 내려서 본다.
            onNodeWithTag(RubyLedgerTags.LIST).performScrollToNode(hasTestTag(RubyLedgerTags.END))
            onNodeWithTag(RubyLedgerTags.END).assertExists()
        }
        assertEquals(9, r.store.items.size)
    }

    @Test
    fun shopShowsBothDoorsOnlyWhenTheAppGivesALedgerRoute() {
        val store = loadedMeStore(MeScene())
        var opened = 0
        runComposeUiTest {
            setContent {
                frame { MeShopScreen(store, onBack = {}, onOpenMachine = {}, onOpenLedger = { opened++ }) }()
            }
            waitForIdle()
            onNodeWithTag(RubyLedgerTags.SHOP_ENTRY).performClick()
            val chip = onNodeWithTag(RubyLedgerTags.SHOP_CHIP).fetchSemanticsNode()
            assertEquals(RubyLedgerText.open, chip.config.getOrNull(SemanticsActions.OnClick)?.label, "TalkBack 이 누름 뜻을 읽지 못한다")
            onNodeWithTag(RubyLedgerTags.SHOP_CHIP).performClick()
        }
        assertEquals(2, opened)

        // 기준선: 길을 주지 않는 조립(Windows 동결) — 줄이 없고 칩은 누를 수 없다.
        runComposeUiTest {
            setContent { frame { MeShopScreen(store, onBack = {}, onOpenMachine = {}) }() }
            waitForIdle()
            onNodeWithTag(RubyLedgerTags.SHOP_ENTRY).assertDoesNotExist()
            val chip = onNodeWithTag(RubyLedgerTags.SHOP_CHIP).fetchSemanticsNode()
            assertNull(chip.config.getOrNull(SemanticsActions.OnClick))
            assertNotNull(chip.config.getOrNull(SemanticsProperties.TestTag))
        }
    }

    private companion object {
        const val MISSING_FUNCTION = """{"code":"PGRST202","message":"Could not find the function public.ruby_ledger_page(p_before_id, p_limit) in the schema cache"}"""
        /** 2026-12-05 15:30 UTC = 12-06 00:30 서울. */
        const val NOW = 1_796_484_600.0
        const val W = 380
        const val H = 640

        const val FIRST_END = """{"status":"ok","balance":125,"items":[""" +
            """{"id":203,"at":"2026-12-06T01:54:42.123+00:00","kst_day":"2026-12-06","delta":-12,"balance_after":125,"kind":"ultra","game":null,"label":"울트라 사기","extra":{"count":3}},""" +
            """{"id":202,"at":"2026-12-06T00:00:00+00:00","kst_day":"2026-12-06","delta":9,"balance_after":137,"kind":"duel_prize","game":"gomoku","label":"1:1 오목 상금","extra":{"stake":5,"gross":10,"fee":1}},""" +
            """{"id":201,"at":"2026-12-05T03:00:00+00:00","kst_day":"2026-12-05","delta":20,"balance_after":128,"kind":"welcome","game":null,"label":"가입 선물"}""" +
            """],"next_before_id":null}"""

        fun longPage(ids: LongProgression, next: Long?): String =
            """{"status":"ok","balance":125,"items":[""" +
                ids.joinToString(",") { """{"id":$it,"at":"2026-12-06T01:00:00+00:00","kst_day":"2026-12-06","delta":-1,"balance_after":125,"kind":"ultra","label":"줄 $it"}""" } +
                """],"next_before_id":${next ?: "null"}}"""
    }
}
