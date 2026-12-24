package com.yehsung.aingcheck.android.screens.settings

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 〔판 20〕 설정과 그 안쪽 화면에 제목 · 뒤로가 없던 고장 — 모든 화면이 하위 머리줄(MeSubpageFrame)을 쓰고 셸이 '뒤로'를 넘긴다.
 * 설정 자체는 기기 시험(PhoneBugsDeviceTest)이 진짜 단추를 눌러 본다.
 */
class SettingsHeadersContractTest {
    private fun code(path: String): String = RepoFiles.readText("multiplatform/androidApp/src/main/kotlin/com/yehsung/aingcheck/android/$path")
        .lineSequence().filterNot { it.trimStart().startsWith("//") }.joinToString("\n")

    @Test
    fun settingsAndItsSubpagesHaveATitleAndABackButton() {
        for ((file, title) in listOf(
            "SettingsRouteScreen" to "MeText.settingsTitle",
            "BlockedPeopleRouteScreen" to "BlockReportText.blockedListTitle",
            "SignedInDevicesRouteScreen" to "SignedInDeviceText.screenTitle",
        )) assertTrue(file, code("screens/settings/$file.kt").contains("MeSubpageFrame($title, onBack, modifier)"))
        // 〔판 22〕 안쪽 화면 셋은 설정과 같은 파일.
        val settings = code("screens/settings/SettingsRouteScreen.kt")
        for (title in listOf("MeText.pushSection", "MeText.rankSection", "AppearanceText.section")) assertTrue(title, settings.contains("MeSubpageFrame($title, onBack, modifier)"))
        val graph = code("nav/NavGraph.kt")
        fun entry(dest: String) = graph.substringAfterLast("shellScreen<Dest.$dest>").substringBefore("shellScreen<")
        assertTrue("설정", entry("Settings").contains("onBack = back"))
        for (dest in listOf("NotificationSettings", "RankVisibility", "AppearanceSettings")) assertTrue(dest, entry(dest).contains("onBack = back"))
        assertTrue("차단한 사람", entry("BlockedPeople").contains("back"))
        assertTrue("로그인한 기기", entry("SignedInDevices").contains("back"))
        assertTrue("내 주간 목표", entry("WeeklyGoal").contains("MeSubpageFrame(WeeklyGoalText.rowTitle, back)"))
        assertTrue("시간 정해 두기", entry("FocusSchedule").contains("MeSubpageFrame(FocusScheduleText.row, back)"))
    }
}
