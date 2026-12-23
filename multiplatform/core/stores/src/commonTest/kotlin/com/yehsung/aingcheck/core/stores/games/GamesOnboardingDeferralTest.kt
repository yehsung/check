// 계약: 인계 android-social-login-handoff.md §5(대결 중이면 한 번 확인을 판이 끝난 뒤로) · WBS WP-16 (Kotlin 전용)
// 〔판 10 WP-16〕 온보딩 미룸 판정: 사람과의 판이 흐르는 동안 · 대결 화면이 떠 있는 동안만 참. AI 판(화면 밖) · 끝난 판은 미루지 않는다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.AppConfig
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GamesOnboardingDeferralTest {
    @Test
    fun defersWhileAHumanMatchFlowsOrAMatchScreenIsUp() = runTest {
        val h = StoreHarness(this, AppConfig(duelsEnabled = true)) { r ->
            when {
                r.path == "/rest/v1/profiles" -> Reply.Json("""[{"minigame_public":true}]""")
                r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
                else -> null
            }
        }
        h.signIn()
        val games = GamesStore(h.context)
        assertFalse(games.defersOnboardingPrompt, "판 없음")
        h.chess.holdMatch(ai = true)
        assertFalse(games.defersOnboardingPrompt, "화면 밖 로봇 판은 미루지 않는다")
        h.chess.holdMatch()
        assertTrue(games.defersOnboardingPrompt, "1:1 체스가 흐른다(다른 탭에 있어도)")
        h.chess.holdMatch(finished = true)
        assertFalse(games.defersOnboardingPrompt, "끝난 판")
        h.gomoku.activeMatchID = "g-1"
        assertTrue(games.defersOnboardingPrompt, "서버가 말한 진행 판(같은 계정 다른 기기 포함)")
        h.gomoku.activeMatchID = null
        games.gomokuScreenDidAppear()
        assertTrue(games.defersOnboardingPrompt, "오목 화면(로비 · 판 · 결과)이 떠 있다")
        games.gomokuScreenDidDisappear()
        assertFalse(games.defersOnboardingPrompt)
    }

    /** 〔12-22 입력 연결 검토 AND-F1〕 산타 보스전 판 화면도 대결 화면과 같은 대접 — 배너 · 선물 시트 · 한 번 확인이 판 위로 내려오지 않는다. */
    @Test
    fun santaBossScreenDefersLikeAMatchScreen() = runTest {
        val h = StoreHarness(this, AppConfig(duelsEnabled = true)) { r ->
            when {
                r.path == "/rest/v1/profiles" -> Reply.Json("""[{"minigame_public":true}]""")
                r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
                else -> null
            }
        }
        h.signIn()
        val games = GamesStore(h.context)
        assertFalse(games.isAnyMatchScreenVisible, "기준선: 판 화면 없음")
        assertFalse(games.defersOnboardingPrompt)
        games.isSantaBossScreenVisible = true
        assertTrue(games.isAnyMatchScreenVisible, "산타 판 화면 — 확성기 · 새 글 배너 · 생일 선물 시트가 이 값을 본다")
        assertTrue(games.defersOnboardingPrompt, "산타 판 화면 위에 한 번 확인(나이 · 약관)을 덮지 않는다")
        games.isSantaBossScreenVisible = false
        assertFalse(games.isAnyMatchScreenVisible, "화면이 닫히면 다시 띄운다")
    }
}
