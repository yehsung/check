// 〔B5 · 새 디자인 동작 바뀜 — 대표 #d_UZXsEuAZkARC〕 가운데 확인 창(M3 AlertDialog)을 단계마다 아래 시트(C20)로 바꾼다.
// 이 시험은 '아직 남은 곳'을 정확히 적는다: 바꾼 화면에 가운데 창이 다시 생기면(되돌리면) 빨강 · 다음 단계에서 바꾸면 목록에서 뺀다.
package com.yehsung.aingcheck.ui.components.kit

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals

class CenterDialogsLeftStructureTest {
    private val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))

    private fun filesWithAlertDialog(root: String): Set<String> =
        File(mpRoot, root).walkTopDown()
            .filter { it.isFile && it.name.endsWith(".kt") }
            .filter { "AlertDialog(" in SwiftStyleComments.strip(it.readText()) }
            .map { it.relativeTo(mpRoot).invariantSeparatorsPath }
            .toSet()

    @Test
    fun onlyLaterStagesAndFrozenGamesKeepCenterDialogs() {
        val ui = "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/"
        val app = "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/"
        val left = setOf(
            // 3단계(대화 · 순위)
            "${ui}screens/messages/MessagesMegaphoneFeedPage.kt",
            // 4단계(설정 · 게임 안쪽)
            "${ui}screens/settingscommon/SignedInDevicesScreen.kt",
            "${ui}screens/settingscommon/BlockedPeopleScreen.kt",
            "${app}screens/settings/SettingsRouteScreen.kt",
            "${app}screens/settings/SignedInDevicesRouteScreen.kt",
            "${ui}games/rummy/GamesRummyExitDialog.kt",
            "${ui}games/hillduel/GamesHillDuelScreen.kt",
            "${ui}games/tetris/GamesTetrisDuelMatchView.kt",
            "${ui}games/alkkagi/GamesAlkkagiMatch.kt",
            "${ui}games/mahjong/GamesMahjongTable.kt",
            "${ui}games/crossy/GamesCrossyDuelScreen.kt",
            // 대표 12-09: 판 14 의 윷 · 줄다리기 코드는 손대지 않는다.
            "${ui}games/yut/GamesYutScreen.kt",
            "${ui}games/tug/GamesTugScreen.kt",
        )
        val found = filesWithAlertDialog("ui/src/commonMain") + filesWithAlertDialog("androidApp/src/main")
        assertEquals(left.sorted(), found.sorted(), "가운데 확인 창이 남은 곳 — 바꾼 화면(지금 탭 · 상점 · 교환 · 그룹 · 프로필)은 ConfirmSheet/AingSheet 여야 한다")
    }
}
