// 계약: server-contract.md §13-6 H(배열 순위 함수는 모양 그대로 — global 은 내가 안 켰으면 빈 배열, need_opt_in 은 클라가 내 스위치로) ·
//       §13-7(my_account.rank.duel.{group,global}) (g1) · followups 'WP-10 합친 뒤'(대결 [전체] 스위치 꺼짐에서도 빈 배열 조회)
//
// 〔판 10 · WP-10 검토〕 조립 한 줄: 대결 순위 8종의 `DuelGroupState.globalRankOffKnown` 을 순위 탭 스토어의 스위치 한 벌 + 전체 순위 문에 잇는다.
// 빠지면 스토어 규칙(켜기 안내면 묻지 않는다)이 폰에서 한 번도 안 걸린다 — 값 시험은 초록인데 [전체] 가 빈 배열을 계속 두드린다.
// legacy(문 닫힘)는 스위치를 알아도 늘 false — 판 9 그대로.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.DuelGroupState
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneDuelRankOptInWiringTest {
    private val account =
        """{"status":"ok","rank":{"token":{"group":true,"global":true},"minigame":{"group":true,"global":true},"duel":{"group":true,"global":false}}}"""

    private fun route(r: RecordedRequest): Reply? = if (r.rpcName == "my_account") Reply.Json(account) else null

    private fun TestScope.rig(mode: TestServerMode): PhoneHarness {
        val h = PhoneHarness(this, appConfig = AppConfig(duelsEnabled = true)) { route(it) }
        h.serverMode = mode
        h.signIn()
        return h
    }

    private fun PhoneHarness.duelGroups(): List<DuelGroupState> = listOfNotNull(
        app.gomoku.duelGroup, app.chess.duelGroup, app.tetris.duelGroup, app.rummy.duelGroup,
        app.reversi?.duelGroup, app.crossyDuel?.duelGroup, app.alkkagi?.duelGroup, app.mahjong?.duelGroup,
    )

    @Test
    fun groupModeKnownOffSwitchStopsEveryDuelRankingFromAskingGlobal() = runTest {
        val h = rig(TestServerMode.group)
        val groups = h.duelGroups()
        assertEquals(8, groups.size, "대결 순위 8종(기본 조립은 떼어 낸 게임이 없다)")
        groups.forEach { it.setRankQuery(DuelRankQuery.global) }
        assertTrue(groups.none { it.rankNeedsOptIn }, "스위치를 아직 모르면 지어내지 않는다")
        h.app.rankings.switches.refresh()
        h.settle()
        assertEquals(8, groups.count { it.rankNeedsOptIn }, "8종 모두 순위 탭과 같은 스위치 한 벌을 본다")
        // 켜면(같은 한 벌) 곧바로 풀린다.
        h.app.rankings.switches.noteSaved("duel", "global", true)
        assertTrue(groups.none { it.rankNeedsOptIn })
    }

    @Test
    fun legacyNeverGatesEvenWhenTheSwitchIsKnownOff() = runTest {
        val h = rig(TestServerMode.legacy)
        val groups = h.duelGroups()
        h.app.rankings.switches.refresh()
        h.settle()
        assertTrue(h.app.rankings.switches.knowsGlobalOff("duel"), "기준선: 스위치는 꺼졌다고 안다")
        groups.forEach { it.setRankQuery(DuelRankQuery.global) }
        assertFalse(groups.any { it.rankNeedsOptIn }, "legacy(전체 순위 문 닫힘)는 판 9 그대로 묻는다")
    }
}
