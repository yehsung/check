// 〔판 13 · B04〕 폰 조립이 주요 탭마다 당겨서 새로고침을 넘기고, 아이폰 `.refreshable` 과 같은 것을 다시 읽는다(소스 계약 — 주석은 걷고 잰다).
//   지금: 내 그룹(문이 열렸을 때) + NowStore.refreshNow · 메시지: 내 그룹 + MessagesStore.refreshNow · 순위: RankingsStore.refresh · 나: MeStore.refreshRoot.
// 공용 화면이 당김을 받는지는 ui 의 PullToRefreshTabsDesktopTest, 기기에서 정말 다시 읽는지는 PullRefreshTabsDeviceTest 가 잰다.
package com.yehsung.aingcheck.android.screens

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class PullRefreshHostsContractTest {
    private val main = File(requireNotNull(System.getProperty("aingcheck.mpRoot")), "androidApp/src/main/kotlin/com/yehsung/aingcheck/android")

    private fun code(path: String): String = stripComments(File(main, path).readText()).replace(Regex("\\s+"), " ")

    @Test
    fun nowTabPullsGroupsAndTheBoard() {
        val now = code("screens/now/NowScreen.kt")
        assertTrue("지금 탭이 당김 틀을 씌운다", now.contains("AingPullRefresh({"))
        val body = now.substringAfter("AingPullRefresh({").substringBefore("}, Modifier")
        assertTrue("문이 열렸으면 내 그룹을 다시 읽는다", body.contains("groups?.takeIf { it.isOpen }?.refresh()"))
        assertTrue("근무 현황을 끝까지 다시 읽는다", body.contains("store.refreshNow()"))
    }

    @Test
    fun messagesTabPullsGroupsAndTheList() {
        val entry = code("screens/messages/MessagesEntries.kt")
        val body = entry.substringAfter("onPullRefresh = {").substringBefore("}, )")
        assertTrue("메시지 탭이 당김을 넘긴다", entry.contains("onPullRefresh = {"))
        assertTrue("문이 열렸으면 내 그룹(대화방 묶음)을 다시 읽는다", body.contains("groups?.takeIf { it.isOpen }?.refresh()"))
        assertTrue("대화 목록을 끝까지 다시 읽는다", body.contains("store.refreshNow()"))
        assertTrue("조립이 그룹 스토어를 넘긴다", code("nav/NavGraph.kt").contains("MessagesListEntry(screens.messages, open, teamChat = groups.app?.phone?.teamChat, groups = groups.app?.groups,")) // 〔판 15〕 뒤에 루비 미러(쓰기 시트)
    }

    @Test
    fun rankingsAndMeTabsPullTheirStores() {
        assertTrue("순위 탭: 고른 판을 다시 읽는다", code("screens/rankings/RankingsRouteScreen.kt").contains("onPullRefresh = { store.refresh() }"))
        assertTrue("나 탭: 루트를 통째로 다시 읽는다", code("screens/me/MeHomeRouteScreen.kt").contains("onPullRefresh = { store.refreshRoot() }"))
    }

    /** 주석 걷기(글자 안의 `//` 는 남긴다). */
    private fun stripComments(src: String): String {
        val out = StringBuilder()
        var i = 0
        var inString = false
        while (i < src.length) {
            val c = src[i]
            if (inString) {
                out.append(c)
                if (c == '\\' && i + 1 < src.length) { out.append(src[i + 1]); i += 2; continue }
                if (c == '"') inString = false
                i++
                continue
            }
            if (c == '"') { inString = true; out.append(c); i++; continue }
            if (src.startsWith("//", i)) { while (i < src.length && src[i] != '\n') i++; continue }
            if (src.startsWith("/*", i)) { val end = src.indexOf("*/", i + 2); i = if (end < 0) src.length else end + 2; continue }
            out.append(c)
            i++
        }
        return out.toString()
    }
}
