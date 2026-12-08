// 〔판 10 · WP-19〕 글자 규칙(대표 DV-09 #d_rqHKpxTJvoil): legacy(그룹 화면 문이 닫힌 동안)는 판 9 와 한 글자도 안 다르다.
//
// 〔판 14 · 12-08 새 디자인〕 대표 #d_4ipI2nzxoLHP "이번 판에 새 디자인 전체를 넣기" 로 화면 색 · 모양이 단계마다 바뀐다. 그래서 이 표는 이제
// '판 9 파일'이 아니라 **마지막으로 눈으로 확인하고 다시 찍은 골든**을 못 박는다. 골든은 `design:` 커밋에서만 다시 찍고, 그 커밋에서 이 표의
// 블롭 id 를 함께 바꾼다(글자를 바꾸는 커밋이면 design 이 아니다 — 판 9 글자 그대로인지는 그 커밋의 문자열 변경 0 으로 확인한다).
// 0단계 토큰 커밋(색만 — 문자열 변경 없음)에서 다시 찍었다. 판 9 id 는 git 이력(53052003)에 남는다.
//
// 주 화면(지금 · 나 · 순위 · 메시지 · 설정 · 탭 막대)의 legacy 스냅숏 골든은 판 9(53052003) 파일과 **바이트까지 같아야** 한다 — 스냅숏 시험(데스크톱 ·
// Android 호스트 · Robolectric)이 legacy 장면을 이 골든에 대 보므로, 골든이 판 9 그대로면 legacy 화면이 판 9 그대로다. 골든을 다시 찍어 legacy 글자가
// 바뀌면(예: '팀 리그' → '그룹 리그') 이 시험이 빨개진다. group 장면은 새 이름의 골든(…-group-… 등)이라 여기 없다.
//
// 뺀 것(판 9 골든 자체가 낡았던 18장 — 82c2b1f5 가 판 8 · 9 화면 바뀜으로 다시 찍음, 글자 '팀'과 무관): 메시지 목록 · 대화 · 집중 칩(android 15) ·
// 나 탭 근무 리듬 주 넘기기(android me-home 3).
// 12-06 뺀 것(대표 얼굴 규칙 #d_ZyQZSTg31DEm — 모드와 상관없이 순위 내 줄도 공용 얼굴 · 링 없음, 글자는 그대로): 순위 토큰 · 미니게임 판 넷
// (android rankings-tokens-light · rankings-minigame-dark, desktop rankings-minigame-alltime-light · dark). legacy 순위 글자는 WP19WordingTest 가 리터럴로 잰다.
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
    fun legacyMainScreenGoldensAreTheReviewedOnes() {
        val drifted = REVIEWED.mapNotNull { (path, id) ->
            val file = File(mpRoot, path)
            when {
                !file.isFile -> "$path: 없음"
                blobID(file) != id -> "$path: 확인한 골든과 다름"
                else -> null
            }
        }
        assertEquals(emptyList(), drifted, "legacy 골든이 확인한 판과 다르다(DV-09) — design: 커밋에서 다시 찍었다면 이 표도 함께 바꾸고, 아니면 legacy 글자 · 그림이 바뀐 것")
    }

    @Test
    fun coversEveryMainScreen() {
        for (area in listOf("screens/now/golden/", "screens/me/", "screens/rankings/", "screens/messages/", "screens/settingscommon/", "snapshots/shell/")) {
            assertTrue(REVIEWED.keys.any { area in it }, "$area 골든이 목록에 있어야 한다")
        }
        assertTrue(REVIEWED.keys.any { "rankings-league-light" in it }, "순위 리그(legacy '팀 리그' · '우리 팀') 골든")
    }

    private companion object {
        /** 마지막으로 확인한 골든의 블롭 id — `git hash-object multiplatform/<경로>`(12-08 새 디자인 0단계 · 지금 탭 now-* 일곱 장은 2단계. 그 전은 판 9 53052003). */
        val REVIEWED: Map<String, String> = mapOf(
        "androidApp/snapshots/shell/tab-bar-dark-badges.png" to "8b9d6347b7550848433b87c55c176544c8463f81",
        "androidApp/snapshots/shell/tab-bar-dark-plain.png" to "62727f1edee4b18728a3988d543e5abc112601bc",
        "androidApp/snapshots/shell/tab-bar-light-badges.png" to "380b158bb7a265b43c7a05222c7c29f3c15448a7",
        "androidApp/snapshots/shell/tab-bar-light-plain.png" to "864afbba2f276fdca4323fb0f2cab7fd2fa0e53b",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-dark.png" to "cc6569c0cdf506aa96467ec713c36ad44086abfb",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-light.png" to "f47f329c8209c51e5d5bc96f1761df5863cd92c9",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-dark.png" to "d8a14690fb283633c7e09d21957649f484ab9a16",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-light.png" to "5d2f1fe73efdad64fe5a0c34ae53b514a07b9f6b",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-sw600dp-light.png" to "b59fa98bb0caf695256cd983bf0f8577478f4e97",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-dark.png" to "9abdb7764da074f6fb537864c616ab41fa498558",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-light.png" to "e03bc18162226efd1e184286802088bdf6841b97",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-dark.png" to "8558d0889fd9edc1894cbe00137ad56bf3325558",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-font-130.png" to "3fa4f0811c413b1ec55b0efd284d3d37f780f128",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-large-font.png" to "0f182c1b755f86fc4c219f4df74bf202eff5a33f",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-light.png" to "2fbf6e5dd293e0bf4d0d681728b7a8893568e2c6",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-dark.png" to "59321ea1b30ac1795241e8e288d29008cc73ead9",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-light.png" to "15f3f36ac9d2037d129aa9b9125f093ae8baf90c",
        "ui/snapshots/screens/me/android/me-ailimits-absent-dark.png" to "08cf8ad5bc93112cdd1b459004fe14c2cc7a4ce0",
        "ui/snapshots/screens/me/android/me-ailimits-absent-light.png" to "b680d98bc47b6c65fa8e819b91ec4c3fc574a738",
        "ui/snapshots/screens/me/android/me-ailimits-twin-long-names-dark.png" to "c9811da3c4ce4fa93203b0c5ce1f988c29f20193",
        "ui/snapshots/screens/me/android/me-ailimits-two-devices-light.png" to "308cb5763f0a037845df5d19a3141bedffcbd191",
        "ui/snapshots/screens/me/android/me-character-picker-dark.png" to "6515aa540237bfcbee09b8b14c27953376ade44d",
        "ui/snapshots/screens/me/android/me-feedback-light.png" to "76f957f8aa1d38c623a9e16797d322abcb3a84ff",
        "ui/snapshots/screens/me/android/me-grass-detail-light.png" to "564536663e5808f4042bc659d9d0bc7271e558a3",
        "ui/snapshots/screens/me/android/me-profile-avatar-removal-light.png" to "61b4f9aa376703a53ebef39faac3d45395e1701a",
        "ui/snapshots/screens/me/android/me-profile-light.png" to "12ecf4e96f88dc7888c82755a07ffaabd7eb3ffc",
        "ui/snapshots/screens/me/desktop/me-character-picker-light.png" to "2b3f4457b593f08af9008b652d8e41db0076de6f",
        "ui/snapshots/screens/me/desktop/me-feedback-light.png" to "7d60c1e82166b3719fa3e44f24cd3e855be0d608",
        "ui/snapshots/screens/me/desktop/me-grass-detail-light.png" to "4ee552abafb39813407219565cc7932d2b68ee73",
        "ui/snapshots/screens/me/desktop/me-home-dark.png" to "3acc28e41bcf53f1f8c2f688685ee112b300b20d",
        "ui/snapshots/screens/me/desktop/me-home-light.png" to "a2ad837cc1343b345f78271ba84cf964f269d880",
        "ui/snapshots/screens/me/desktop/me-profile-light.png" to "a233af9ce44546b2b02e55a54957ebf421bf1061",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-dark.png" to "0ab991e3e5ff0596fd4df108225839d701f025f1",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-large-font.png" to "07e107a1029d95417c10c5f11be9f96df7950bbd",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-light.png" to "648caf434d2ed7d584225517abe44e4f5cb8dafe",
        "ui/snapshots/screens/messages/android/conversation-selecting-phone-light.png" to "55da63b895b521e3ec241f6886f0d3cf78ebfc8c",
        "ui/snapshots/screens/rankings/android/rankings-league-dark.png" to "ceec72ed814b0d3d46bbe3dd43b54f1e48167230",
        "ui/snapshots/screens/rankings/android/rankings-league-light.png" to "a3c5f8ae5ad769dceff310688296d8d6a508169e",
        "ui/snapshots/screens/rankings/android/rankings-league-sw600dp-light.png" to "01f5bb647f79e15e63984c5c72f3ebbed5a9e6e7",
        "ui/snapshots/screens/rankings/desktop/rankings-league-dark.png" to "59edd3b0bdfe0d6b02c7341620d867cd85c0039e",
        "ui/snapshots/screens/rankings/desktop/rankings-league-light.png" to "a84efd9fb6572367490e2137d6d6552e0b49b905",
        "ui/snapshots/screens/session/android/login-phone-dark.png" to "e79665c357dcec8e4b458ff3b10e64fb66fd06b3",
        "ui/snapshots/screens/session/android/login-phone-light.png" to "b5a4cc543a5931af41fc6e9256f0d11dd11cb9d4",
        "ui/snapshots/screens/session/android/login-sw600dp-light.png" to "df4dd62aef8472522270f55f37d31d81d78c82da",
        "ui/snapshots/screens/settingscommon/android/account-deletion-light.png" to "b56387ff1d1cdfad2aafa55bef278336d1daa3f8",
        "ui/snapshots/screens/settingscommon/android/blocked-people-dark.png" to "3ca7e1e9146946da494ad0ab1c493255fd42e64d",
        "ui/snapshots/screens/settingscommon/android/notification-primer-dark.png" to "1a00e4c68be4d49771697aa50db23bae70314f45",
        "ui/snapshots/screens/settingscommon/android/settings-android-rows-light.png" to "a71387c412f2f4772d92ffea27dbc17b89491fc1",
        "ui/snapshots/screens/settingscommon/android/settings-dark.png" to "3094a0bab0352c69bda081544f71a19a559c3214",
        "ui/snapshots/screens/settingscommon/android/settings-light.png" to "84f99f717f93569612cea6522c99c17343bf067a",
        "ui/snapshots/screens/settingscommon/android/settings-sw600dp-light.png" to "6c29ac0b906040cc9f4b771be9beeb7c452e3a02",
        "ui/snapshots/screens/settingscommon/desktop/blocked-people-light.png" to "9cbdf0f8858bbf4fd8a8afc2eb386e74eda29fdc",
        "ui/snapshots/screens/settingscommon/desktop/notification-primer-light.png" to "e34a3cbf12a08114c1481045d298df06804de1ae",
        "ui/snapshots/screens/settingscommon/desktop/settings-dark.png" to "345edb999d051cde6ec9fcbbdf3b97923d5eefe4",
        "ui/snapshots/screens/settingscommon/desktop/settings-light.png" to "793d086b92ef19b7989ab6133daff1dbdead22fb",
        )
    }
}
