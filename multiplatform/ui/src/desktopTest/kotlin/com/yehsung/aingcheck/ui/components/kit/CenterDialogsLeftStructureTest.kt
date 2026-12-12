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
            // 〔새 디자인 4단계 · §10 C20〕 폰은 아래 시트 · Windows(v1 동결) 길만 옛 가운데 창을 쥔다 — 확성기 가리기 · 1:1 테트리스 기권.
            "${ui}screens/messages/MessagesMegaphoneFeedPage.kt",
            "${ui}games/tetris/GamesTetrisDuelMatchView.kt",
            // 차단 해제 확인도 폰은 시트 · Windows 길만 옛 창.
            "${ui}screens/settingscommon/BlockedPeopleScreen.kt",
            // 언덕 1:1 기권 확인은 판 14 대표 고칠 점 ①(기권 창은 가운데 상자)로 M3 알림창에서 판 게임 가운데 상자(GameConfirmBox)로 옮겼다 — 목록에서 뺀다.
            // 대표 12-09: 판 14 의 윷 · 줄다리기 코드는 손대지 않는다.
            "${ui}games/yut/GamesYutScreen.kt",
            "${ui}games/tug/GamesTugScreen.kt",
        )
        val found = filesWithAlertDialog("ui/src/commonMain") + filesWithAlertDialog("androidApp/src/main")
        assertEquals(left.sorted(), found.sorted(), "가운데 확인 창이 남은 곳 — 바꾼 화면(지금 탭 · 상점 · 교환 · 그룹 · 프로필)은 ConfirmSheet/AingSheet 여야 한다")
    }
}
