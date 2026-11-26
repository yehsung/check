// 〔판 10 · WP-19〕 글자 규칙(대표 DV-09 #d_rqHKpxTJvoil): legacy(그룹 화면 문이 닫힌 동안)는 판 9 와 한 글자도 안 다르다.
//
// 주 화면(지금 · 나 · 순위 · 메시지 · 설정 · 탭 막대)의 legacy 스냅숏 골든은 판 9(53052003) 파일과 **바이트까지 같아야** 한다 — 스냅숏 시험(데스크톱 ·
// Android 호스트 · Robolectric)이 legacy 장면을 이 골든에 대 보므로, 골든이 판 9 그대로면 legacy 화면이 판 9 그대로다. 골든을 다시 찍어 legacy 글자가
// 바뀌면(예: '팀 리그' → '그룹 리그') 이 시험이 빨개진다. group 장면은 새 이름의 골든(…-group-… 등)이라 여기 없다.
//
// 뺀 것(판 9 골든 자체가 낡았던 18장 — 82c2b1f5 가 판 8 · 9 화면 바뀜으로 다시 찍음, 글자 '팀'과 무관): 메시지 목록 · 대화 · 집중 칩(android 15) ·
// 나 탭 근무 리듬 주 넘기기(android me-home 3).
package com.yehsung.aingcheck.android.wording

import java.io.File
import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LegacyPan9GoldenTest {
    private val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))

    /** git 블롭 id(`git hash-object` 와 같은 셈 — SHA-1("blob <크기>\u0000" + 내용)). */
    private fun blobID(file: File): String {
        val bytes = file.readBytes()
        val digest = MessageDigest.getInstance("SHA-1")
        digest.update("blob ${bytes.size}\u0000".toByteArray(Charsets.US_ASCII))
        digest.update(bytes)
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    @Test
    fun legacyMainScreenGoldensAreByteIdenticalToPan9() {
        val drifted = PAN9.mapNotNull { (path, id) ->
            val file = File(mpRoot, path)
            when {
                !file.isFile -> "$path: 없음"
                blobID(file) != id -> "$path: 판 9 와 다름"
                else -> null
            }
        }
        assertEquals(emptyList(), drifted, "legacy 골든은 판 9 그대로여야 한다(DV-09) — 다시 찍었다면 legacy 글자 · 그림이 바뀐 것")
    }

    @Test
    fun coversEveryMainScreen() {
        for (area in listOf("screens/now/golden/", "screens/me/", "screens/rankings/", "screens/messages/", "screens/settingscommon/", "snapshots/shell/")) {
            assertTrue(PAN9.keys.any { area in it }, "$area 골든이 목록에 있어야 한다")
        }
        assertTrue(PAN9.keys.any { "rankings-league-light" in it }, "순위 리그(legacy '팀 리그' · '우리 팀') 골든")
    }

    private companion object {
        /** 판 9(53052003)의 블롭 id — `git rev-parse 53052003:multiplatform/<경로>`. */
        val PAN9: Map<String, String> = mapOf(
        "androidApp/snapshots/shell/tab-bar-dark-badges.png" to "bcf6f4d510527ac86ca310941774d986f321635f",
        "androidApp/snapshots/shell/tab-bar-dark-plain.png" to "7e0da32c359e551a3d47f718974e42f75205ef31",
        "androidApp/snapshots/shell/tab-bar-light-badges.png" to "8f3555ed39a07374d6fcb416cede7bed6a51bf8e",
        "androidApp/snapshots/shell/tab-bar-light-plain.png" to "ae5640e1a5cfe29569f154d48d84789d974f6bc8",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-dark.png" to "a035c1aec1a9227c5a10c8b77f5852a5e11a1e44",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-light.png" to "e8b9e2d33d78f9c8b7ddde749c33acebec899f0a",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-dark.png" to "85b7eb6038230349422aec7887332cf058cfdbe2",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-light.png" to "a39a91ec7f93d8b8b2e92b93e9fb82edeb65c689",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-sw600dp-light.png" to "4d3d72743813b40c98f276962a5f523a9a008bf3",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-dark.png" to "a406650687ccc1c285846ae5479e2bb87539ff78",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-light.png" to "c8b656e27f4f04260248a1ea82ea41d74317efe3",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-dark.png" to "690432a350bdbe7c9224e55ebbd193c739f92014",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-font-130.png" to "0c0d560cc74348c849e8ef971f72353fcfb8bb53",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-large-font.png" to "86eb58e862cd2519d2aa7b3a71f6eef90fc1c205",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-light.png" to "e3efecca9e6d45e2d66c5766331d2d395de4c0d3",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-dark.png" to "24bcf741c426408c59f7ba46be70a134be0a1587",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-light.png" to "8e7718680081efab0a9953917466e1d8bf7a66c8",
        "ui/snapshots/screens/me/android/me-ailimits-absent-dark.png" to "be2b0e3f4bc3f1af5a86fb1fddb191c304869ebe",
        "ui/snapshots/screens/me/android/me-ailimits-absent-light.png" to "2047f671e9f862c5ba21429a59a257e6600679c3",
        "ui/snapshots/screens/me/android/me-ailimits-twin-long-names-dark.png" to "15a746f3e5fd89e7acf9634f7e59ec91947ed092",
        "ui/snapshots/screens/me/android/me-ailimits-two-devices-light.png" to "d80418d23931a725125102dc8acd9b7d20d0baf1",
        "ui/snapshots/screens/me/android/me-character-picker-dark.png" to "9905debdf760c10a0206cb894bc996d8540be1dd",
        "ui/snapshots/screens/me/android/me-feedback-light.png" to "71bd9d78f4bba5cfe56a23cbb577b9c7930d2d8d",
        "ui/snapshots/screens/me/android/me-grass-detail-light.png" to "a23f680dc5811769284b7fddc0f46334ba97f08d",
        "ui/snapshots/screens/me/android/me-profile-avatar-removal-light.png" to "b0a4e2e50b02c11cb74e60c8a7b6b36888db79aa",
        "ui/snapshots/screens/me/android/me-profile-light.png" to "5533da7fb8bf9b6c4ffbb54d7038ab1cfb1f907c",
        "ui/snapshots/screens/me/desktop/me-character-picker-light.png" to "399c221b8f00e2cb638f95f2af4074155cabea80",
        "ui/snapshots/screens/me/desktop/me-feedback-light.png" to "bb152c86b0cd148ed05ec54be1e37ce174534eed",
        "ui/snapshots/screens/me/desktop/me-grass-detail-light.png" to "1b17f45c54f1f42167cd8216fdf01080e95247cb",
        "ui/snapshots/screens/me/desktop/me-home-dark.png" to "00c49e3a0cbd06f4fa9edbec2ecfd06a40b7e75d",
        "ui/snapshots/screens/me/desktop/me-home-light.png" to "07b110a65068073cb48c54176358fee6f572fb82",
        "ui/snapshots/screens/me/desktop/me-profile-light.png" to "6ee38d5d817dd19ccf1900a6702de0190460d225",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-dark.png" to "1ab43634eb52e2b6a16270c65a6f9306d28fde12",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-large-font.png" to "1651d306c1027a81b240f7451347ec2d8e648312",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-light.png" to "34ad82eafdbc11f6416ae86cac35ad325fa1f656",
        "ui/snapshots/screens/messages/android/conversation-selecting-phone-light.png" to "6b68c8211365d486e381a49d03e677286d4fe1ff",
        "ui/snapshots/screens/rankings/android/rankings-league-dark.png" to "b51577598d0f4de1d7671c9b17f9c84c59b48615",
        "ui/snapshots/screens/rankings/android/rankings-league-light.png" to "718ea979bd41f80b0acd5d8cbd4863d58a19f121",
        "ui/snapshots/screens/rankings/android/rankings-league-sw600dp-light.png" to "f3ad8b90e94d10d73cc823b21396482e44fdd376",
        "ui/snapshots/screens/rankings/android/rankings-minigame-dark.png" to "6610a4ab4cdfae338b0b695ff45ceb35323ccea3",
        "ui/snapshots/screens/rankings/android/rankings-tokens-light.png" to "ae2df526c2082cfc3f37962a290fc429892bfb52",
        "ui/snapshots/screens/rankings/desktop/rankings-league-dark.png" to "1fe0806625835aae1951cdc7f55d12a56167ed22",
        "ui/snapshots/screens/rankings/desktop/rankings-league-light.png" to "6b9c451fb354cac9beff1d6b4ae56e6e117f211d",
        "ui/snapshots/screens/rankings/desktop/rankings-minigame-alltime-dark.png" to "ef8b00d3bf90168aa9ab41d91b435b00b3328a6c",
        "ui/snapshots/screens/rankings/desktop/rankings-minigame-alltime-light.png" to "763f3b05aa1fc26b47f9823e1c4471ba1994ec86",
        "ui/snapshots/screens/session/android/login-phone-dark.png" to "9dd38dcb30db9ab7ad437c61b53e49d062024234",
        "ui/snapshots/screens/session/android/login-phone-light.png" to "ed1138929d8064ca23b82f71065c612241c355cd",
        "ui/snapshots/screens/session/android/login-sw600dp-light.png" to "188cc7919681baf472111f411aa7c666df5e8c64",
        "ui/snapshots/screens/settingscommon/android/account-deletion-light.png" to "5ff20087191d8de28496da68cf1c8a3557458f60",
        "ui/snapshots/screens/settingscommon/android/blocked-people-dark.png" to "4fcd9941b36998744ee914a4325a25a54100db04",
        "ui/snapshots/screens/settingscommon/android/notification-primer-dark.png" to "f93e8d82d0852dd45023c23bfc65bf6b49b44b6d",
        "ui/snapshots/screens/settingscommon/android/settings-android-rows-light.png" to "4c1c8c7ee6f9b51944c1276d62f78e508e2c4fdf",
        "ui/snapshots/screens/settingscommon/android/settings-dark.png" to "d88b38daea1b4c6bd2436f27c4dbd96913b06f4a",
        "ui/snapshots/screens/settingscommon/android/settings-light.png" to "a559ce9bb7466ad2faaa68a523bb90d53d7245d6",
        "ui/snapshots/screens/settingscommon/android/settings-sw600dp-light.png" to "e06b1c97bf4117314ccb9c0b7f021e3ab54cd239",
        "ui/snapshots/screens/settingscommon/desktop/blocked-people-light.png" to "6e961e0c577e21828a919c0bead7381fc797d1c4",
        "ui/snapshots/screens/settingscommon/desktop/notification-primer-light.png" to "257d394ccc6b9460e6d6333a6e3626e23c813885",
        "ui/snapshots/screens/settingscommon/desktop/settings-dark.png" to "21cc373f2b969cf279a8722b2c819f901247116d",
        "ui/snapshots/screens/settingscommon/desktop/settings-light.png" to "61968053811206bf605f62b1ab242b813e866017",
        )
    }
}
