// 〔판 10 · WP-17〕 운영자 공지 카드(계약 §3-12 · §13-7 `app_notice_feed(p_platform)` · §13-6 A 두 모드 · NT-03 · 가정 A-09).
//  ① 로그인 토큰으로 `{"p_platform":"android"}` · 로그인 뒤 첫 활성화는 곧바로 · 앞으로 올 때 5분 스로틀 · app_config 는 스로틀 없이.
//  ② 닫은 id 는 계정별로 기억(새 스토어 · 다시 로그인해도) · 새 id 는 다시 뜬다 · 다른 계정에는 뜬다.
//  ③ 실패 · 함수 없음 · 모양 오류(status · 칸 · JSON) → 카드 없음(앞에 받은 카드도 내린다).  ④ team_ids 는 내 그룹과 겹칠 때만(모르면 안 그림).
//  ⑤ NowStore 는 폰 조립(noticePlatform)일 때만 묻는다 — 기본 조립은 요청 0.
// 기준선은 언제나 다르게: 닫음/안 닫음 · 같은 id/새 id · 계정 둘 · 내 그룹 겹침/안 겹침 · 스로틀 안/밖.
package com.yehsung.aingcheck.core.stores.notice

import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.stores.now.InMemoryTodoFileSystem
import com.yehsung.aingcheck.core.stores.now.ManualScheduler
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowStubServer
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.wire.models.AppNoticeFeed
import com.yehsung.aingcheck.core.wire.models.AppNoticeItem
import com.yehsung.aingcheck.core.wire.models.NoticePlatform
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP17AppNoticeStoreTest {
    private val other = "00000000-0000-4000-8000-0000000000aa"

    private fun item(id: String, title: String = "점검 안내", body: String = "오늘 밤 11시에 잠깐 멈춰요", teams: String = "null", link: String = "null", label: String = "null") =
        """{"v":1,"id":"$id","title":"$title","body":"$body","link_url":$link,"link_label":$label,"team_ids":$teams}"""

    private fun feed(vararg items: String) = Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}]}""")

    private class Rig(val h: StoreHarness, var store: AppNoticeStore) {
        var reply: Reply = Reply.Json("""{"status":"ok","items":[]}""")
        fun fetches(): Int = h.storeRequests.count { it.rpcName == "app_notice_feed" }
    }

    private suspend fun TestScope.rig(mode: TestServerMode = TestServerMode.legacy): Rig {
        lateinit var rig: Rig
        val h = StoreHarness(this) { r -> if (r.rpcName == "app_notice_feed") rig.reply else null }
        h.serverMode = mode
        h.signIn()
        rig = Rig(h, AppNoticeStore(h.context, h.storeScope, NoticePlatform.android))
        return rig
    }

    // ---------------------------------------------------------------- ① 요청 · 때

    @Test
    fun fetchesWithTheLoginTokenAndAndroidPlatformInBothModes(): Unit = runTest {
        for (mode in listOf(TestServerMode.legacy, TestServerMode.group)) {
            val r = rig(mode)
            r.reply = feed(item("n1"))
            r.store.appDidBecomeActive()
            advanceUntilIdle()
            val request = r.h.storeRequests.single { it.rpcName == "app_notice_feed" }
            assertEquals("""{"p_platform":"android"}""", request.bodyText)
            val auth = request.headers.entries.firstOrNull { it.key.equals("Authorization", ignoreCase = true) }?.value?.firstOrNull()
            assertNotNull(auth)
            assertTrue(auth.startsWith("Bearer hdr."), "로그인 토큰이 아니다($mode): $auth")
            assertEquals("n1", r.store.visibleNotice(emptySet())?.id, "$mode")
        }
    }

    @Test
    fun foregroundIsThrottledButAppConfigAndNextSignInAreNot(): Unit = runTest {
        val r = rig()
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, r.fetches())
        r.h.clockShift = 60.0
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, r.fetches(), "5분 안에 앞으로 와서 다시 물었다")
        r.h.clockShift = 301.0
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, r.fetches(), "5분이 지났는데 묻지 않았다")
        r.store.serverConfigDidChange()
        advanceUntilIdle()
        assertEquals(3, r.fetches(), "app_config 는 스로틀 없이 묻는다")
        // 로그아웃(reset) 뒤 첫 활성화는 곧바로 묻는다.
        r.store.reset()
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(4, r.fetches())
    }

    // ---------------------------------------------------------------- ② 닫기

    @Test
    fun dismissIsRememberedPerAccountAndANewIdShowsAgain(): Unit = runTest {
        val r = rig()
        r.reply = feed(item("n1"))
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals("n1", r.store.visibleNotice(null)?.id)
        r.store.dismiss("n1")
        assertNull(r.store.visibleNotice(null), "닫았는데 남았다")
        // 앱을 다시 켜도(새 스토어 · 같은 기기 저장소) 같은 id 는 안 뜬다.
        r.store = AppNoticeStore(r.h.context, r.h.storeScope, NoticePlatform.android)
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertNull(r.store.visibleNotice(null), "다시 켜니 닫은 공지가 돌아왔다")
        // 새 id 가 오면 다시 뜬다(닫은 것은 계속 빠진다 — 한 장만).
        r.reply = feed(item("n1"), item("n2", title = "새 소식"))
        r.store.serverConfigDidChange()
        advanceUntilIdle()
        assertEquals("n2", r.store.visibleNotice(null)?.id)
        // 다른 계정은 앞 계정이 닫은 n1 을 본다(계정별 기억).
        r.store.reset()
        r.h.signInAs(other)
        r.reply = feed(item("n1"))
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals("n1", r.store.visibleNotice(null)?.id, "다른 계정에 앞 계정의 닫음이 샜다")
        assertEquals(listOf("n1"), AppNoticeRules.decodeDismissed(r.h.prefs.getString(AppNoticeRules.dismissedKey(StoreHarness.ME))))
        assertNull(r.h.prefs.getString(AppNoticeRules.dismissedKey(other)))
    }

    // ---------------------------------------------------------------- ③ 실패 · 모양 오류

    @Test
    fun failureMissingFunctionOrMalformedShowsNoCard(): Unit = runTest {
        val bad = listOf(
            Reply.serverDown,
            Reply.Offline,
            Reply.missingFunction,
            Reply.Json("not json"),
            Reply.Json("[]"),
            Reply.Json("""{"status":"not_enabled","items":[${item("n9")}]}"""),
            Reply.Json("""{"items":[${item("n9")}]}"""),
            Reply.Json("""{"status":"ok","items":[{"id":"n9","title":"  ","body":"본문"}]}"""),
            Reply.Json("""{"status":"ok","items":[{"id":"","title":"제목","body":"본문"}]}"""),
            Reply.Json("""{"status":"ok","items":"nope"}"""),
        )
        for (reply in bad) {
            val r = rig()
            // 기준선: 먼저 좋은 카드를 받아 둔다 — 실패가 그것을 내려야 한다.
            r.reply = feed(item("n1"))
            r.store.appDidBecomeActive()
            advanceUntilIdle()
            assertNotNull(r.store.visibleNotice(null))
            r.reply = reply
            r.store.serverConfigDidChange()
            advanceUntilIdle()
            assertNull(r.store.visibleNotice(null), "실패 · 모양 오류인데 카드가 남았다: $reply")
            assertEquals(emptyList(), r.store.cards)
        }
    }

    // ---------------------------------------------------------------- ④ 그룹 대상

    @Test
    fun groupTargetedNoticeShowsOnlyToMembers(): Unit = runTest {
        val r = rig(TestServerMode.group)
        r.reply = feed(item("g", teams = """["g-1"]"""))
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertNull(r.store.visibleNotice(null), "내 그룹을 모르는데 그룹 공지를 그렸다")
        assertNull(r.store.visibleNotice(setOf("g-2")), "남의 그룹 공지를 그렸다")
        assertEquals("g", r.store.visibleNotice(setOf("g-2", "g-1"))?.id)
        // 기준선: 모두에게(team_ids null · 빈 배열)는 소속과 무관.
        r.reply = feed(item("all", teams = "[]"))
        r.store.serverConfigDidChange()
        advanceUntilIdle()
        assertEquals("all", r.store.visibleNotice(null)?.id)
    }

    // ---------------------------------------------------------------- 규칙

    @Test
    fun rulesTrimFieldsAndOnlyKeepWebLinks() {
        val cards = AppNoticeRules.cards(
            AppNoticeFeed(
                "ok",
                listOf(
                    AppNoticeItem(1, " n1 ", " 제목 ", "\n본문\n", " https://aing-check.vercel.app/notice ", " 보러 가기 ", null),
                    AppNoticeItem(1, "n2", "제목", "본문", "intent://evil#Intent;end", "열기", listOf("g-1", "")),
                    AppNoticeItem(1, "n3", "제목", "본문", "https://x.example", "  ", null),
                    AppNoticeItem(1, "n4", null, "본문", null, null, null),
                ),
            ),
        )
        assertEquals(listOf("n1", "n2", "n3"), cards.map { it.id })
        assertEquals("제목", cards[0].title)
        assertEquals("본문", cards[0].body)
        assertEquals("https://aing-check.vercel.app/notice", cards[0].linkURL)
        assertEquals("보러 가기", AppNoticeRules.linkTitle(cards[0]))
        assertNull(cards[1].linkURL, "intent: 주소를 링크로 남겼다")
        assertNull(cards[1].linkLabel, "링크가 없으면 단추 글자도 없다")
        assertEquals(listOf("g-1"), cards[1].teamIDs)
        assertEquals(AppNoticeText.defaultLinkTitle, AppNoticeRules.linkTitle(cards[2]))
        assertFalse(AppNoticeRules.isWebLink("javascript:alert(1)"))
        assertFalse(AppNoticeRules.isWebLink("https://"))
        assertTrue(AppNoticeRules.isWebLink("HTTPS://aing-check.vercel.app"))
        // 〔WP-17 검토〕 채팅 링크와 같은 문(ChatMarkdown.openableLink): 사용자 정보 · 호스트 % · 공백 · 비ASCII · 다른 스킴은 링크가 아니다.
        assertFalse(AppNoticeRules.isWebLink("https://aing-check.vercel.app@evil.example/x"), "사용자 정보로 다른 호스트를 숨긴 주소를 열었다")
        assertFalse(AppNoticeRules.isWebLink("https://n%D0%B0ver.com"), "호스트 퍼센트 인코딩(키릴 문자 호스트)을 열었다")
        assertFalse(AppNoticeRules.isWebLink("https://aing check.app"))
        assertFalse(AppNoticeRules.isWebLink("file:///etc/passwd"))
        assertFalse(AppNoticeRules.isWebLink("content://x/y"))
        val tricky = AppNoticeRules.cards(
            AppNoticeFeed("ok", listOf(AppNoticeItem(1, "n9", "제목", "본문", "https://you@evil.example", "열기", null))),
        )
        assertNull(tricky.single().linkURL, "사용자 정보가 든 주소를 단추로 세웠다")
        assertNull(tricky.single().linkLabel)
        assertEquals(emptyList(), AppNoticeRules.cards(AppNoticeFeed("ok", null)))
        assertEquals(emptyList(), AppNoticeRules.decodeDismissed("{broken"))
        val many = (1..60).map { "n$it" }
        assertEquals(many.takeLast(AppNoticeRules.dismissedLimit), AppNoticeRules.decodeDismissed(AppNoticeRules.encodeDismissed(many)))
    }

    // ---------------------------------------------------------------- ⑤ NowStore 배선

    @Test
    fun nowStoreAsksOnlyInThePhoneAssembly(): Unit = runTest {
        for (platform in listOf<String?>(NoticePlatform.android, null)) {
            val nowServer = NowStubServer()
            val h = StoreHarness(this) { r -> if (r.rpcName == "app_notice_feed") feed(item("n1")) else nowServer.route(r) }
            h.signIn()
            val now = NowStore(
                h.context, h.storeScope, NowTodoStorage("/mem/wp17-$platform", InMemoryTodoFileSystem()), runsPeriodicRefresh = false,
                timers = ManualScheduler(), noticePlatform = platform,
            )
            now.appDidBecomeActive()
            advanceUntilIdle()
            val fetches = h.storeRequests.count { it.rpcName == "app_notice_feed" }
            if (platform == null) {
                assertNull(now.appNotice)
                assertEquals(0, fetches, "기본 조립이 공지를 물었다")
            } else {
                assertEquals(1, fetches)
                assertEquals("n1", now.appNotice?.visibleNotice(null)?.id)
                now.reset()
                assertNull(now.appNotice?.visibleNotice(null), "로그아웃(reset) 뒤에 앞 계정 카드가 남았다")
            }
        }
    }
}
