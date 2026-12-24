// 원본: Tests/CheckMobileKitTests/V1032RematchTests.swift(화면 몫) @ f3c16f68b
package com.yehsung.aingcheck.ui.games

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.games.DuelRematchInvite
import com.yehsung.aingcheck.core.stores.games.DuelRematchOffer
import com.yehsung.aingcheck.core.stores.games.DuelRematching
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlin.test.Test
import kotlin.test.assertEquals

private const val PEER = "00000000-0000-4000-8000-0000000000b2"

/** 〔판 22 · 대표 #d_TmoiTK7DxlUL〕 결과 아래 [로비로][다시 신청]과 받은 신청 띠(이름은 지어낸 값). */
@OptIn(ExperimentalTestApi::class)
class GamesRematchDesktopTest {
    private class Fake : DuelRematching {
        override val scope = CoroutineScope(Dispatchers.Unconfined)
        override var finishedMatchID: String? by mutableStateOf("m1")
        override var rematchOffer: DuelRematchOffer? by mutableStateOf(DuelRematchOffer(PEER, "구름빵", 5))
        override var rematchInvites: List<DuelRematchInvite> by mutableStateOf(emptyList())
        override var isRematchBusy: Boolean by mutableStateOf(false)
        override var isRematchBusyAnswering: Boolean by mutableStateOf(false)
        override var rematchLockMillis: Long = 1_000
        override var rematchNotice: String? by mutableStateOf("앞에서 남은 안내")
        val done = mutableListOf<String>()
        override suspend fun sendRematch(offer: DuelRematchOffer) { done += "send ${offer.stake}" }
        override suspend fun answerRematch(inviteID: String, accept: Boolean) { done += "answer $inviteID $accept" }
    }

    @Test
    fun theButtonWakesAfterOneSecondAndSendsOnce() = runComposeUiTest {
        val duel = Fake()
        mainClock.autoAdvance = false
        setContent { BoardTestTheme { GamesRematchBar(duel, isBlocked = false, balance = 30, onLobby = {}, showsNotice = true) } }
        mainClock.advanceTimeByFrame()
        onNodeWithText("같은 판돈으로 다시 신청").assertExists()
        onNodeWithTag(GamesRematchTags.AGAIN).assertIsNotEnabled()
        onAllNodesWithTag(GamesRematchTags.NOTICE).assertCountEquals(0) // 누르기 전에는 앞에서 남은 안내를 안 보인다
        duel.rematchLockMillis = 0
        mainClock.advanceTimeBy(1_100)
        onNodeWithTag(GamesRematchTags.AGAIN).assertIsEnabled().performTouchInput { click() }
        mainClock.advanceTimeBy(200)
        assertEquals(listOf("send 5"), duel.done)
        onAllNodesWithTag(GamesRematchTags.NOTICE).assertCountEquals(1)
    }

    @Test
    fun aWaitingInviteStandsAboveTheButtonsAndCanBeAnswered() = runComposeUiTest {
        val duel = Fake().apply { rematchLockMillis = 0 }
        var blocked by mutableStateOf(false)
        mainClock.autoAdvance = false
        setContent { BoardTestTheme { GamesRematchBar(duel, isBlocked = blocked, balance = 30, onLobby = {}) } }
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesRematchTags.INVITE).assertCountEquals(0)
        duel.rematchInvites = listOf(DuelRematchInvite("i1", PEER, "구름빵", 10, 47.2))
        mainClock.advanceTimeBy(100)
        onNodeWithText("구름빵님이 다시 하자고 해요 · 판돈 10 · 48초").assertExists()
        // 판돈이 다른 신청 — [다시 신청]은 아무것도 보내지 않는다.
        onNodeWithTag(GamesRematchTags.AGAIN).performTouchInput { click() }
        mainClock.advanceTimeBy(100)
        assertEquals(emptyList(), duel.done)
        blocked = true
        mainClock.advanceTimeBy(100)
        onNodeWithTag(GamesRematchTags.ACCEPT).assertIsNotEnabled()
        onNodeWithTag(GamesRematchTags.DECLINE).assertIsEnabled() // 거절은 늘 된다
        blocked = false
        mainClock.advanceTimeBy(100)
        onNodeWithTag(GamesRematchTags.ACCEPT).performTouchInput { click() }
        mainClock.advanceTimeBy(100)
        assertEquals(listOf("answer i1 true"), duel.done)
    }

    /** 꺼진 게임 · 상대를 모르는 판: [로비로]만. */
    @Test
    fun noButtonWhenTheGameIsOffOrThereIsNoOffer() = runComposeUiTest {
        val duel = Fake().apply { rematchInvites = listOf(DuelRematchInvite("i1", PEER, "구름빵", 5, 40.0)) }
        var off by mutableStateOf(true)
        mainClock.autoAdvance = false
        setContent { BoardTestTheme { GamesNewRoundsGate(off) { GamesRematchBar(duel, isBlocked = false, balance = null, onLobby = {}) } } }
        mainClock.advanceTimeByFrame()
        onNodeWithTag(GamesFrameTags.LOBBY).assertExists()
        onAllNodesWithTag(GamesRematchTags.AGAIN).assertCountEquals(0)
        onAllNodesWithTag(GamesRematchTags.INVITE).assertCountEquals(0)
        off = false
        duel.rematchInvites = emptyList()
        duel.rematchOffer = null
        mainClock.advanceTimeBy(100)
        onAllNodesWithTag(GamesRematchTags.AGAIN).assertCountEquals(0)
    }
}
