// 끊긴 구매 확인(캐릭터 · 오목알) — 맥 `Tests/checkTests/ShopPurchaseCheckTests.swift` 와 같은 규칙. 폰은 다시 누르면 먼저 읽는 것까지.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.achievements.OmokStoneSkin
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MePurchaseCheckTest {
    private val checking = "샀는지 확인하고 있어요"
    private val unverified = "확인 못 했어요. 다시 눌러 주세요"
    private val failed = "구매 실패"

    /** 가짜 서버의 상점 — 가진 것과 루비는 여기서만 바뀐다. */
    private class FakeShop {
        var ruby = 420L
        var price = 60L
        var foxOwned = false
        var catOwned = false
        var equipped: String? = null

        /** 사기 요청이 닿으면 파는가. */
        var sells = true

        /** 사기의 답을 갈아 끼운다(null = 서버 답 그대로). 파는 것과는 따로다 — 팔고도 답이 끊길 수 있다. */
        var buyAnswer: MeReply? = null

        /** 읽기의 답을 차례로 갈아 끼운다(받는 값 = 요청이 닿은 때의 서버 값). 비면 그대로 준다. */
        val readAnswers = ArrayDeque<(MeReply) -> MeReply>()

        fun route(r: RecordedRequest): MeReply? = when (r.rpcName) {
            "shop_state" -> read(
                """{"ruby_balance":$ruby,"characters":[{"id":"fox","price":$price,"owned":$foxOwned},{"id":"ghost","price":100,"owned":false}]}""",
            )
            "omok_skins_state" -> read(
                """{"status":"ok","ruby_balance":$ruby,"equipped":${equipped?.let { "\"$it\"" }},"skins":[
                    {"id":"dice","name":"주사위","price":100,"owned":false,"equipped":false},
                    {"id":"cat","name":"고양이","price":$price,"owned":$catOwned,"equipped":${equipped == "cat"}}]}""",
            )
            "buy_character" -> buy(foxOwned) { foxOwned = true }
            "buy_omok_skin" -> buy(catOwned) {
                catOwned = true
                equipped = "cat"
            }
            "set_omok_skin" -> {
                equipped = "cat"
                MeReply.Json("""{"status":"ok","equipped":"cat"}""")
            }
            else -> null
        }

        private fun read(now: String): MeReply {
            val answer = MeReply.Json(now)
            return readAnswers.removeFirstOrNull()?.invoke(answer) ?: answer
        }

        private fun buy(alreadyOwned: Boolean, give: () -> Unit): MeReply {
            val status = when {
                alreadyOwned -> "already_owned"
                !sells -> "refused"
                else -> {
                    give()
                    ruby -= price
                    "ok"
                }
            }
            return buyAnswer ?: MeReply.Json("""{"status":"$status","ruby_balance":$ruby,"equipped":${equipped?.let { "\"$it\"" }}}""")
        }
    }

    /** 사는 것 한 가지 — 캐릭터와 오목알이 같은 시험을 지난다. */
    private class Goods(
        val label: String,
        val buyRpc: String,
        val readRpc: String,
        val boughtText: String,
        /** [구매하기]를 누른다. */
        val press: (MeStore) -> Unit,
        /** 읽기를 하나 띄운다. */
        val load: (MeStore) -> Unit,
        val notice: (MeStore) -> String?,
        val isOwned: (MeStore) -> Boolean,
        /** 사는 요청은 끝났는데 아직 누를 수 없는가. */
        val isLocked: (MeStore) -> Boolean,
    )

    private val fox = Goods(
        "캐릭터", "buy_character", "shop_state", "샀어요!",
        press = { store ->
            if (store.shopSelection != "fox") store.selectShopItem("fox")
            store.confirmPurchase()
        },
        load = { store -> store.launch { store.loadShop() } },
        notice = { it.shopNotice },
        isOwned = { it.isOwned("fox") },
        isLocked = { it.purchasingID == null && !it.canConfirmPurchase },
    )
    private val cat = Goods(
        "오목알", "buy_omok_skin", "omok_skins_state", "샀어요! 이제 내 돌은 고양이",
        press = { it.buyOmokSkin(OmokStoneSkin.cat) },
        load = { store -> store.launch { store.loadOmokSkins() } },
        notice = { it.omokSkinNotice },
        isOwned = { it.isOmokSkinOwned(OmokStoneSkin.cat) },
        isLocked = { it.omokSkinBusy == null && it.isOmokSkinLocked },
    )
    private val both = listOf(fox, cat)

    /** 로그인하고 상점을 한 번 읽은 벌. */
    private fun TestScope.openShop(server: FakeShop): MeHarness {
        val h = MeHarness(this) { server.route(it) }
        h.signIn()
        fox.load(h.store)
        cat.load(h.store)
        advanceUntilIdle()
        assertEquals(server.ruby, h.ruby.rubyBalance, "시작 조건: 루비를 안다")
        return h
    }

    /** 이 물건의 사기 · 읽기 요청 차례. */
    private fun MeHarness.calls(goods: Goods): List<String> =
        meRequests.mapNotNull { it.rpcName }.filter { it == goods.buyRpc || it == goods.readRpc }

    /** 답이 끊긴 구매를 하고, 다시 읽기도 실패한 자리까지 간다. */
    private fun TestScope.openUnverified(goods: Goods, server: FakeShop, sold: Boolean): MeHarness {
        val h = openShop(server)
        server.sells = sold
        server.buyAnswer = MeReply.Offline
        server.readAnswers.addLast { MeReply.serverDown }
        goods.press(h.store)
        advanceUntilIdle()
        assertEquals(unverified, goods.notice(h.store), "${goods.label}: 다시 읽기도 실패했다")
        assertEquals(1, h.server.count(goods.buyRpc))
        server.sells = true
        server.buyAnswer = null
        return h
    }

    @Test
    fun aDroppedPurchaseThatWentThroughIsSaidAsBoughtAndIsNeverSentAgain() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openShop(server)
            val gate = CompletableDeferred<Unit>()
            server.buyAnswer = MeReply.Offline
            server.readAnswers.addLast { MeReply.Gate(gate, it) }
            goods.press(h.store)
            runCurrent()
            assertEquals(checking, goods.notice(h.store), goods.label)
            assertTrue(goods.isLocked(h.store), "${goods.label}: 확인하는 동안 사기가 잠긴다")

            goods.press(h.store)
            goods.press(h.store)
            runCurrent()
            assertEquals(listOf(goods.readRpc, goods.buyRpc, goods.readRpc), h.calls(goods), "${goods.label}: 확인하는 동안 누른 것은 아무것도 보내지 않는다")

            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(goods.boughtText, goods.notice(h.store), goods.label)
            assertTrue(goods.isOwned(h.store), "${goods.label}: 상점 칸이 가진 것으로 선다")
            assertEquals(360L, h.ruby.rubyBalance, "${goods.label}: 빠진 루비가 보인다")

            goods.press(h.store)
            advanceUntilIdle()
            assertEquals("이미 갖고 있어요", goods.notice(h.store), goods.label)
            assertEquals(1, h.server.count(goods.buyRpc), "${goods.label}: 가진 것을 또 사지 않는다")
            if (goods === fox) assertNull(h.store.shopSelection) else assertEquals(OmokStoneSkin.cat, h.store.equippedOmokSkin, "산 돌이 끼워진다")
            h.assertClean()
        }
    }

    @Test
    fun aDroppedPurchaseThatDidNotHappenIsAFailureAndTheNextPressBuysOnce() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openShop(server)
            server.sells = false
            server.buyAnswer = MeReply.Offline
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(failed, goods.notice(h.store), goods.label)
            assertFalse(goods.isOwned(h.store) || goods.isLocked(h.store), goods.label)
            assertEquals(420L, h.ruby.rubyBalance)

            server.sells = true
            server.buyAnswer = null
            goods.press(h.store)
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(goods.boughtText, goods.notice(h.store), goods.label)
            assertEquals(listOf(goods.readRpc, goods.buyRpc, goods.readRpc, goods.buyRpc), h.calls(goods).take(4), "${goods.label}: 안 가진 것을 알았으니 바로 산다")
            assertEquals(2, h.server.count(goods.buyRpc), goods.label)
            assertTrue(goods.isOwned(h.store) && h.ruby.rubyBalance == 360L, goods.label)
            h.assertClean()
        }
    }

    @Test
    fun whenTheRereadFailsTheNextPressReadsBeforeItBuys() = runTest {
        for (goods in both) for (sold in listOf(true, false)) {
            val label = "${goods.label} · 서버는 ${if (sold) "팔았다" else "안 팔았다"}"
            val server = FakeShop()
            val h = openUnverified(goods, server, sold)
            assertFalse(goods.isLocked(h.store), "$label: 다시 누를 수 있다")

            server.readAnswers.addLast { MeReply.Offline }
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(unverified, goods.notice(h.store), label)
            assertEquals(1, h.server.count(goods.buyRpc), "$label: 모르는 채로는 사지 않는다")

            val before = h.calls(goods).size
            goods.press(h.store)
            goods.press(h.store)
            advanceUntilIdle()
            val expected = if (sold) listOf(goods.readRpc) else listOf(goods.readRpc, goods.buyRpc)
            assertEquals(expected, h.calls(goods).drop(before).take(2), "$label: 먼저 읽고, 안 가진 것이 확실할 때만 산다")
            assertEquals(if (sold) 1 else 2, h.server.count(goods.buyRpc), label)
            assertEquals(goods.boughtText, goods.notice(h.store), label)
            assertTrue(goods.isOwned(h.store), label)
            assertEquals(360L, h.ruby.rubyBalance, "$label: 루비는 한 번만 빠졌다")
            h.assertClean()
        }
    }

    @Test
    fun aRefusalFromTheServerIsAFailureWithoutAReread() = runTest {
        val refusals = listOf(400, 403, 429).map { MeReply.Json("""{"message":"no"}""", it) }
        val unclear = listOf(MeReply.Offline, MeReply.serverDown, MeReply.Json("", 504), MeReply.Json("{잘린 답"))
        for (goods in both) for (answer in refusals + unclear) {
            val server = FakeShop()
            val h = openShop(server)
            server.sells = false
            server.buyAnswer = answer
            goods.press(h.store)
            advanceUntilIdle()
            val label = "${goods.label} · $answer"
            assertEquals(failed, goods.notice(h.store), label)
            val rereads = if (answer in refusals) emptyList() else listOf(goods.readRpc)
            assertEquals(listOf(goods.readRpc, goods.buyRpc) + rereads, h.calls(goods), label)
        }
    }

    @Test
    fun theNextAccountIsNotTouchedByTheFormerOnesPurchase() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openShop(server)
            val gate = CompletableDeferred<Unit>()
            server.buyAnswer = MeReply.Offline
            server.readAnswers.addLast { MeReply.Gate(gate, it) }
            goods.press(h.store)
            runCurrent()
            assertEquals(checking, goods.notice(h.store), goods.label)

            val writes = h.ruby.rubyWriteSerial
            h.sessionStore.signOut()
            gate.complete(Unit)
            runCurrent()
            assertEquals(writes, h.ruby.rubyWriteSerial, "${goods.label}: 앞 사람의 루비를 적지 않는다")
            assertFalse(goods.isOwned(h.store), "${goods.label}: 앞 사람이 산 것을 옮기지 않는다")
            h.store.reset() // 앱 모델이 세대가 오른 뒤 부르는 자리

            server.foxOwned = false
            server.catOwned = false
            server.equipped = null
            server.ruby = 500
            server.buyAnswer = null
            h.signIn("user-2")
            fox.load(h.store)
            cat.load(h.store)
            advanceUntilIdle()
            assertNull(goods.notice(h.store), goods.label)
            val before = h.calls(goods).size
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(goods.buyRpc, h.calls(goods)[before], "${goods.label}: 다음 사람은 잠기지도, 앞 사람 것을 확인하지도 않는다")
            assertEquals(goods.boughtText, goods.notice(h.store), goods.label)
            assertEquals(440L, h.ruby.rubyBalance, goods.label)
            h.assertClean()
        }
    }

    @Test
    fun aReadThatLeftBeforeThePurchaseDoesNotEndTheCheck() = runTest {
        for (goods in both) for (earlyFails in listOf(false, true)) {
            val label = "${goods.label} · 먼저 떠난 읽기 = ${if (earlyFails) "실패" else "안 가진 때의 답"}"
            val server = FakeShop()
            val h = openShop(server)
            val earlyGate = CompletableDeferred<Unit>()
            val lateGate = CompletableDeferred<Unit>()
            server.readAnswers.addLast { MeReply.Gate(earlyGate, if (earlyFails) MeReply.serverDown else it) }
            goods.load(h.store)
            runCurrent()
            server.buyAnswer = MeReply.Offline
            server.readAnswers.addLast { MeReply.Gate(lateGate, it) }
            goods.press(h.store)
            runCurrent()

            earlyGate.complete(Unit)
            runCurrent()
            assertEquals(checking, goods.notice(h.store), "$label: 옛 답으로 확인을 끝내지 않는다")
            assertTrue(goods.isLocked(h.store), label)

            lateGate.complete(Unit)
            advanceUntilIdle()
            assertEquals(goods.boughtText, goods.notice(h.store), label)
            assertTrue(goods.isOwned(h.store) && h.ruby.rubyBalance == 360L, label)
            h.assertClean()
        }
    }

    @Test
    fun anOldRubyBalanceDoesNotHideTheRubyThatWasSpent() = runTest {
        val server = FakeShop()
        val h = openShop(server)
        val shopGate = CompletableDeferred<Unit>()
        val stoneGate = CompletableDeferred<Unit>()
        server.readAnswers.addLast { MeReply.Gate(shopGate, it) } // 돌을 사기 전에 떠난 상점 읽기(루비 420)
        fox.load(h.store)
        runCurrent()
        server.buyAnswer = MeReply.Offline
        server.readAnswers.addLast { MeReply.Gate(stoneGate, it) }
        cat.press(h.store)
        runCurrent()
        shopGate.complete(Unit)
        runCurrent()
        stoneGate.complete(Unit)
        advanceUntilIdle()
        assertEquals(cat.boughtText, h.store.omokSkinNotice)
        assertEquals(360L, h.ruby.rubyBalance, "옛 상점의 420 이 남지 않는다")
        h.assertClean()
    }

    @Test
    fun aStoneReadThatLeftBeforeBuyingOrWearingDoesNotUndoIt() = runTest {
        for (wears in listOf(false, true)) {
            val label = if (wears) "끼기" else "사기"
            val server = FakeShop().apply { catOwned = wears }
            val h = openShop(server)
            val earlyGate = CompletableDeferred<Unit>()
            val lateGate = CompletableDeferred<Unit>()
            server.readAnswers.addLast { MeReply.Gate(earlyGate, it) }
            cat.load(h.store)
            runCurrent()
            server.readAnswers.addLast { MeReply.Gate(lateGate, it) }
            if (wears) h.store.equipOmokSkin(OmokStoneSkin.cat) else h.store.buyOmokSkin(OmokStoneSkin.cat)
            runCurrent()
            earlyGate.complete(Unit)
            runCurrent()
            assertTrue(cat.isOwned(h.store), "$label: 산 돌이 안 산 것으로 돌아가지 않는다")
            assertEquals(OmokStoneSkin.cat, h.store.equippedOmokSkin, "$label: 낀 돌이 빠지지 않는다")
            assertEquals(3, h.server.count("omok_skins_state"), "$label: 버린 읽기 대신 한 번 더 읽는다")
            lateGate.complete(Unit)
            advanceUntilIdle()
            assertEquals(OmokStoneSkin.cat, h.store.equippedOmokSkin, label)
            h.assertClean()
        }
    }

    @Test
    fun leavingTheShopWhileCheckingLeavesNoWordsAndTheResultStillArrives() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openShop(server)
            val gate = CompletableDeferred<Unit>()
            server.buyAnswer = MeReply.Offline
            server.readAnswers.addLast { MeReply.Gate(gate, it) }
            goods.press(h.store)
            runCurrent()
            h.store.shopDidDisappear()
            assertNull(goods.notice(h.store), goods.label)
            gate.complete(Unit)
            advanceUntilIdle()
            assertNull(goods.notice(h.store), "${goods.label}: 떠난 화면에 글을 남기지 않는다")
            assertTrue(goods.isOwned(h.store) && h.ruby.rubyBalance == 360L, goods.label)
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(1, h.server.count(goods.buyRpc), goods.label)
            h.assertClean()
        }
    }

    @Test
    fun comingBackBeforeTheAnswerReadsAgainInsteadOfBuying() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openShop(server)
            val gate = CompletableDeferred<Unit>()
            server.buyAnswer = MeReply.Offline
            server.readAnswers.addLast { MeReply.Gate(gate, it) }
            goods.press(h.store)
            runCurrent()
            h.store.shopDidDisappear()
            goods.press(h.store)
            runCurrent()
            assertEquals(listOf(goods.readRpc, goods.buyRpc, goods.readRpc, goods.readRpc), h.calls(goods), "${goods.label}: 잠금은 풀렸지만 먼저 읽는다")
            assertEquals(goods.boughtText, goods.notice(h.store), goods.label)
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(goods.boughtText, goods.notice(h.store), goods.label)
            h.assertClean()
        }
    }

    @Test
    fun nothingIsBoughtForSomeoneWhoLeftWhileTheRetryWasReading() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openUnverified(goods, server, sold = false)
            val gate = CompletableDeferred<Unit>()
            server.readAnswers.addLast { MeReply.Gate(gate, it) }
            goods.press(h.store)
            runCurrent()
            h.store.shopDidDisappear()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(1, h.server.count(goods.buyRpc), "${goods.label}: 떠난 사람 대신 사지 않는다")
            assertNull(goods.notice(h.store), goods.label)
            assertEquals(420L, h.ruby.rubyBalance, goods.label)
            h.assertClean()
        }
    }

    @Test
    fun aLaterReadAnswersWhatWasLeftUnknown() = runTest {
        for (goods in both) for (sold in listOf(true, false)) {
            val server = FakeShop()
            val h = openUnverified(goods, server, sold)
            goods.load(h.store) // 앱이 다시 앞에 와서 읽었다
            advanceUntilIdle()
            assertEquals(if (sold) goods.boughtText else failed, goods.notice(h.store), goods.label)
            assertEquals(sold, goods.isOwned(h.store), goods.label)
            assertEquals(if (sold) 360L else 420L, h.ruby.rubyBalance, goods.label)
            assertEquals(1, h.server.count(goods.buyRpc), "${goods.label}: 읽었다고 스스로 사지 않는다")
            h.assertClean()
        }
    }

    @Test
    fun aRetryDoesNotBuyAtAPriceThePersonDidNotSee() = runTest {
        for (goods in both) {
            val server = FakeShop()
            val h = openUnverified(goods, server, sold = false)
            server.price = 70
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(failed, goods.notice(h.store), goods.label)
            assertEquals(1, h.server.count(goods.buyRpc), "${goods.label}: 값이 달라졌으면 이어서 사지 않는다")
            goods.press(h.store)
            advanceUntilIdle()
            assertEquals(2, h.server.count(goods.buyRpc), goods.label)
            assertEquals(350L, h.ruby.rubyBalance, goods.label)
            h.assertClean()
        }
    }

    @Test
    fun theCheckKeepsItsWordsForTheSamePickAndDoesNotCoverAnother() = runTest {
        val server = FakeShop()
        val h = openShop(server)
        val gate = CompletableDeferred<Unit>()
        server.buyAnswer = MeReply.Offline
        server.readAnswers.addLast { MeReply.Gate(gate, it) }
        fox.press(h.store)
        runCurrent()
        h.store.selectShopItem("fox") // 풀기
        assertNull(h.store.shopNotice)
        h.store.selectShopItem("fox")
        assertEquals(checking, h.store.shopNotice, "다시 골라도 왜 잠겼는지 말한다")
        h.store.selectShopItem("ghost")
        assertNull(h.store.shopNotice)
        assertFalse(h.store.canConfirmPurchase, "확인하는 동안은 다른 것도 사지 않는다")

        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals("ghost", h.store.shopSelection)
        assertNull(h.store.shopNotice, "다른 것을 고른 자리의 글을 덮지 않는다")
        assertTrue(h.store.isOwned("fox") && h.store.canConfirmPurchase)
        assertEquals(360L, h.ruby.rubyBalance)
        h.assertClean()
    }

    @Test
    fun lookingAtAnotherPickDuringTheRetryCancelsTheBuyingPart() = runTest {
        val server = FakeShop()
        val h = openUnverified(fox, server, sold = false)
        val gate = CompletableDeferred<Unit>()
        server.readAnswers.addLast { MeReply.Gate(gate, it) }
        fox.press(h.store)
        runCurrent()
        h.store.selectShopItem("ghost")
        h.store.selectShopItem("fox")
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(failed, h.store.shopNotice)
        assertEquals(1, h.server.count("buy_character"))
        h.assertClean()
    }

    @Test
    fun anAnswerWithoutTheListIsUnknownAndCanBePressedEvenWhenRubyLooksShort() = runTest {
        val server = FakeShop().apply { price = 400 }
        val h = openShop(server)
        server.buyAnswer = MeReply.Offline
        server.readAnswers.addLast { MeReply.Json("""{"ruby_balance":20}""") }
        fox.press(h.store)
        advanceUntilIdle()
        assertEquals(unverified, h.store.shopNotice)
        assertEquals(20L, h.ruby.rubyBalance)
        assertTrue(h.store.canConfirmPurchase, "'다시 눌러 주세요'라고 했으니 눌려야 한다")
        fox.press(h.store)
        advanceUntilIdle()
        assertEquals("샀어요!", h.store.shopNotice)
        assertEquals(1, h.server.count("buy_character"))
        h.assertClean()
    }
}
