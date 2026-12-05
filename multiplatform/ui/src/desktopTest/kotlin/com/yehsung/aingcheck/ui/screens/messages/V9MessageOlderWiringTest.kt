// 원본: Tests/CheckMobileKitTests/V1019MessageOlderTests.swift(wiring) @ 7142916e
package com.yehsung.aingcheck.ui.screens.messages

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertTrue

/** 판 9 — 대화 화면이 맨 위 줄 · 30일 문장 · 붙인 뒤 제자리 맞추기를 스토어 값으로만 그린다. 주석을 걷고 본다. */
class V9MessageOlderWiringTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private fun code(rel: String) = SwiftStyleComments.strip(File(mp, rel).readText()).filter { !it.isWhitespace() }

    @Test
    fun conversationDrawsOlderRowAndExpiryFromTheStore() {
        val view = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/ConversationScreen.kt")
        assertTrue(view.contains("expiryText=store.expiryNotice"))
        assertTrue(view.contains("olderRow=store.olderRowState(peerID)"))
        assertTrue(view.contains("onOlder={store.loadOlderMessages(peerID)}"))
        // 〔다음 판 12-05〕 단추 대신 위 끝 근처에서 저절로 — 쉬는 줄일 때만 재고, 보이는 가장 위 줄로 판정한다. 붙인 뒤 제자리 맞추기 스크롤은 걷었다.
        assertTrue(view.contains("rememberUpdatedState(olderRow?.autoLoads==true)"))
        assertTrue(view.contains("MessagesOlderAutoLoad.nearTopKey(info.totalItemsCount,info.visibleItemsInfo.lastOrNull()?.index)"))
        assertTrue(view.contains(".collect{if(MessagesOlderAutoLoad.shouldLoad(it,autoLoads,rowCount))loadOlder()}"), "한 번 부르고 끝나는 꼴로 돌아갔거나 스토어 값을 지켜보는 값에 섞었다")
        assertTrue(view.contains("rememberUpdatedState(items.size)"))
        for (key in listOf("item(\"empty\")", "item(\"block-notice\")", "item(\"older\")", "item(\"expiry\")"))
            assertTrue(!view.contains(key), "1:1 대화 말 아닌 줄에 키가 돌아왔다: $key")
        assertTrue(!view.contains("olderAnchor"), "붙인 뒤 제자리 맞추기 스크롤이 남았다(저절로 받을 때 자리가 뛴다)")
        assertTrue(view.contains("olderLoading=store.olderLoading"), "열 때 받는 동안 빈 대화 문장을 먼저 보인다")
        val room = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/groupchat/TeamChatRoomScreen.kt")
        assertTrue(room.contains("valautoLoads=store.olderRowState?.autoLoads==true"))
        // 〔아이폰 1.0.23 0ab82e31 과 맞춤〕 맨 위 줄은 1:1 과 같은 부품 · 같은 글 — 실패는 누를 때만 다시, 끝은 '더 이전 대화가 없어요'.
        assertTrue(room.contains("MessagesOlderRow(older,onTap={store.loadOlder(teamID)}"), "그룹 방 맨 위 줄이 1:1 부품이 아니다")
        assertTrue(!room.contains("TeamChatText.olderLoading") && !room.contains("TeamChatText.olderFailed"), "그룹 방이 따로 글을 쓴다(아이폰 · 1:1 과 달라진다)")
        assertTrue(room.contains("MessagesOlderAutoLoad.nearTopKey(info.totalItemsCount,info.visibleItemsInfo.lastOrNull()?.index)"))
        assertTrue(room.contains("if(MessagesOlderAutoLoad.shouldLoad(it,autoLoads,store.rows(teamID).size))store.loadOlder(teamID)"),
            "'부를 수 있음'과 '줄 수'를 같은 순간 스토어에서 읽지 않는다(지난 그림의 줄 수와 섞이면 열자마자 둘째 쪽을 부른다)")
        assertTrue(!room.contains("TeamChatText.olderButton"), "그룹 대화방에 [이전 글 더 보기] 단추가 남았다")
        // 말 아닌 줄에 키가 있으면 첫 쪽이 올 때 목록이 그 줄을 붙잡아 맨 위로 뛰고 곧바로 둘째 쪽을 불렀다(12-05 에뮬레이터).
        for (key in listOf("item(\"empty\")", "item(\"loading\")", "item(\"older\")", "item(\"info\")"))
            assertTrue(!room.contains(key), "그룹 방 말 아닌 줄에 키가 돌아왔다: $key")
        val store = code("core/stores/src/commonMain/kotlin/com/yehsung/aingcheck/core/stores/messages/MessagesStore.kt")
        assertTrue(store.contains("messages=conversationMessages(peerID)"), "대화 줄이 지난 쪽을 안 잇는다")
        assertTrue(store.contains("carryOlderMessagesAcrossHeadSlide(threads.flatMap{it.messages}.map{it.wire},sorted.map{it.wire})"))
    }
}
