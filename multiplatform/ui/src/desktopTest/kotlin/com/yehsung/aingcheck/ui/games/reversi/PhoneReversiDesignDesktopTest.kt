// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 bbb81c71f · 뒤집기) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 뒤집기〕 폰 그림(LocalGamesPhoneDesign = true) — 선수 띠 · 시계 글자 · 판 위 결과 덮개(점수 굵은 줄) · 아래 막대 · 관전 띠를
// 두 모드로 그려 기준 그림과 대조한다. 장면은 ReversiScenes 그대로(감싸개만 폰 스위치를 켠다). Windows 길은 reversi-* 옛 기준 그림이 지킨다.
// 기준 그림 = ui/snapshots/games/reversi/desktop/phone-reversi-{match,result,result-draw,ai,watch,lobby}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.reversi

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.games.gomoku.BoardScene
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.BeforeTest
import kotlin.test.Test

class PhoneReversiDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** 장면이 고른 모드 대신 [dark] 로 그린다(한 장면을 두 모드로) · 폰 스위치를 켠다. */
    private fun phone(dark: Boolean): @Composable (Boolean, @Composable () -> Unit) -> Unit = { _, body ->
        BoardTestTheme(dark) { CompositionLocalProvider(LocalGamesPhoneDesign provides true) { body() } }
    }

    private fun shot(name: String, dark: Boolean, scene: BoardScene, baseline: BoardScene) = W4cDesktopSnapshots.check(
        ReversiScenes.GROUP, "phone-reversi-$name-${if (dark) "dark" else "light"}", scene.widthDp, scene.heightDp,
        { scene.content(phone(dark)) }, { baseline.content(phone(dark)) },
    )

    @Test fun matchDark() = shot("match", true, ReversiScenes.match(true), ReversiScenes.match(true, meName = "나검정둘"))
    @Test fun matchLight() = shot("match", false, ReversiScenes.match(false), ReversiScenes.match(false, meName = "나검정둘"))
    @Test fun resultDark() = shot("result", true, ReversiScenes.result(), ReversiScenes.result(meName = "나검정둘"))
    @Test fun resultLight() = shot("result", false, ReversiScenes.result(), ReversiScenes.result(meName = "나검정둘"))
    @Test fun resultDrawDark() = shot("result-draw", true, ReversiScenes.resultDraw(), ReversiScenes.resultDraw(meName = "나검정둘"))
    @Test fun resultDrawLight() = shot("result-draw", false, ReversiScenes.resultDraw(), ReversiScenes.resultDraw(meName = "나검정둘"))
    @Test fun aiDark() = shot("ai", true, ReversiScenes.ai(), ReversiScenes.ai(meName = "나검정둘"))
    @Test fun aiLight() = shot("ai", false, ReversiScenes.ai(), ReversiScenes.ai(meName = "나검정둘"))
    @Test fun watchDark() = shot("watch", true, ReversiScenes.watch(), ReversiScenes.watch(blackName = "달토끼둘"))
    @Test fun watchLight() = shot("watch", false, ReversiScenes.watch(), ReversiScenes.watch(blackName = "달토끼둘"))
    // 〔새 디자인 4단계 · 로비 틀 §6-2〕 그림 띠 → 받은 신청 한 카드 안 줄 → … → 연습 상대 카드. 기준선은 내 루비 딱지 숫자 하나.
    @Test fun lobbyDark() = shot("lobby", true, ReversiScenes.lobby(true), ReversiScenes.lobby(true, ruby = 7))
    @Test fun lobbyLight() = shot("lobby", false, ReversiScenes.lobby(false), ReversiScenes.lobby(false, ruby = 7))
}
