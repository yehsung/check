// 원본: Tests/CheckMobileKitTests/V1019MegaphoneFeedTests.swift(wiring) @ 94975fa8
package com.yehsung.aingcheck.ui.screens.messages

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** 판 9 — 지난 확성기 배선(판 15: 작성 시트의 문은 걷고 그룹 설정 '확성기 내리기'만): 페이지가 서면 open · 떠나면 close · 작성기 열기에 rearm · 실시간 신호는 열린 페이지만. 주석을 걷고 본다. */
class V9MegaphoneFeedWiringTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private fun code(rel: String) = SwiftStyleComments.strip(File(mp, rel).readText()).filter { !it.isWhitespace() }

    @Test
    fun entryPageAndRealtimeAreWired() {
        val sheet = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/MessagesSheets.kt")
        // 〔판 15 · 대표 결재 #d_UMZl7FceLmbN〕 작성 시트에는 지난 확성기 문 · 시트 안 페이지 · rearm 이 없다(아이폰 V1019 계약 뒤집기와 같다).
        assertFalse(sheet.contains("showsMegaphoneFeedEntry"), "작성 시트에 지난 확성기 문이 남았다")
        assertFalse(sheet.contains("MegaphoneFeedText.entryLink"), "작성 시트에 지난 확성기 글이 남았다")
        assertFalse(sheet.contains("megaphoneFeed.rearm()"), "작성기 열기가 아직 문을 다시 세운다")
        assertFalse(sheet.contains("MessagesMegaphoneFeedPage("), "작성 시트가 아직 지난 확성기 페이지로 넘어간다")
        // 〔판 15 · 짝 시험 — SPEC §8 · §9〕 문만 빠진 판은 내보내지 않는다: 받은 배너 ··· 로 신고 시트 · 차단 확인이 뜬다(셸 뿌리).
        val host = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/shell/MegaphoneBannerActionHost.kt")
        assertTrue(host.contains("MessagesReportSheet("), "배너 ··· 의 신고 시트가 없다 — 문만 빠지면 받은 확성기를 신고할 길이 없다")
        assertTrue(host.contains("MessagesBlockConfirmSheet("), "배너 ··· 의 차단 확인이 없다")
        val overlay = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/shell/MegaphoneBannerOverlay.kt")
        assertTrue(overlay.contains("MegaphoneBannerActions.items(banner,me)"), "배너에 ··· 메뉴가 없다")
        val shell = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/shell/AingShell.kt")
        assertTrue(shell.contains("onAction=bannerActions::pick"), "셸이 배너 ··· 를 켜지 않는다")
        assertTrue(shell.contains("MegaphoneBannerActionHost(bannerActions"), "셸 뿌리가 배너 ··· 의 시트를 띄우지 않는다")
        // 그룹장 · 부그룹장의 '확성기 내리기'는 그대로 같은 페이지를 연다.
        val manage = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/groups/GroupManageEntries.kt")
        assertTrue(manage.contains("MessagesMegaphoneFeedPage("), "그룹 설정의 확성기 내리기가 페이지를 열지 않는다")
        val page = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/MessagesMegaphoneFeedPage.kt")
        assertTrue(page.contains("DisposableEffect(feed){feed.open()onDispose{feed.close()}}"), "페이지가 서고 떠날 때 열고 닫지 않는다")
        assertTrue(page.contains("valitems=store.visibleMegaphoneFeed"), "차단한 사람 글을 거르지 않은 목록을 그린다")
        val app = code("feature/phone/src/commonMain/kotlin/com/yehsung/aingcheck/feature/phone/app/PhoneAppModel.kt")
        assertTrue(app.contains("if(messages.megaphoneFeed.isOpen)messages.megaphoneFeed.refresh()"), "실시간 신호가 열린 페이지를 다시 읽지 않는다")
    }

    // 〔판 15 · 대표 #d_okUkxdWNd3VK "안드로이드 쓰기 창도 이번에 아래에서 올라오는 창으로 맞추기"〕
    // 없으면: 쓰기 창이 다시 내비 dialog(가운데 네모 창)로 뜨거나 · 목록의 확성기 단추가 아래 시트를 띄우지 않는다.
    @Test
    fun composerOpensAsABottomSheetFromTheList() {
        val entries = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/messages/MessagesEntries.kt")
        assertTrue(entries.contains("onMegaphone={showsMegaphone=true}"), "목록의 확성기 단추가 아래 시트를 켜지 않는다")
        assertTrue(entries.contains("if(showsMegaphone)MegaphoneSheetHost(store,rubyBalance(),"), "목록이 쓰기 시트를 띄우지 않는다")
        assertTrue(entries.contains("ModalBottomSheet(") && entries.contains("MessagesMegaphoneSheet(store,rubyBalance,"), "쓰기 시트 그릇이 아래 시트가 아니다")
        val nav = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/nav/NavGraph.kt")
        assertFalse(nav.contains("MegaphoneSheetEntry("), "내비가 아직 쓰기 창을 가운데 dialog 로 띄운다")
        assertTrue(nav.contains("rubyBalance={screens.rubyBalance()}"), "목록에 루비 미러를 넘기지 않는다(쓰기 시트 머리 루비가 빈다)")
    }
}
