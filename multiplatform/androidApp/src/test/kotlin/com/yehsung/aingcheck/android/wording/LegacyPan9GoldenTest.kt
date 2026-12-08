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
        /** 마지막으로 확인한 골든의 블롭 id — `git hash-object multiplatform/<경로>`(12-08 새 디자인 0단계. 그 전은 판 9 53052003). */
        val REVIEWED: Map<String, String> = mapOf(
        "androidApp/snapshots/shell/tab-bar-dark-badges.png" to "b493217b564a5d2196ad9f122417f9f12a93a942",
        "androidApp/snapshots/shell/tab-bar-dark-plain.png" to "07352f73ee3c26e3fa0c7743189e621d62b16d52",
        "androidApp/snapshots/shell/tab-bar-light-badges.png" to "c0632c9a95467da5e478cc2755558d22e5b569cc",
        "androidApp/snapshots/shell/tab-bar-light-plain.png" to "a1a215cc0903161efc2a82504636e213592d6048",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-dark.png" to "d12333dccdc5436b6b643896dbce5e07736a32ae",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-phone-light.png" to "c0a2f54033471ae4ab12fd3b2741e5d8e8d90138",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-dark.png" to "0fac5a9b1eeb53c442c83679211ca9ea04b8df4d",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-streak-phone-light.png" to "491b5538b00992dc450d27fab477044708b08431",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-sw600dp-light.png" to "812f4f372f8c7ddf3628f6e5d2ca70b386f0aae3",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-dark.png" to "9af9408202e9b251f78f04f2972501889c629ad9",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-update-notice-light.png" to "0655e294175eb25fe6b46a34a4fd1070b7729698",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-dark.png" to "8e5f49c5d2427eac97e5ef3d995b3c655e989bb5",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-font-130.png" to "899a2542df1d60c7c2f05f0eddc6b0a36a226ed2",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-large-font.png" to "f01480d2cc922dfd2753f055f0e95d9865d585d4",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/now-working-focus-phone-light.png" to "ca486d9bb45ddf31deefb03881b6d25f4ae090cc",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-dark.png" to "a67e70ebf8b55feb2eb2975ea4fc2c5dde5f97ef",
        "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/team-roster-phone-light.png" to "42263f2fc1cd1b1bdfae8d16db1b4e6cdd792238",
        "ui/snapshots/screens/me/android/me-ailimits-absent-dark.png" to "2914724964471f9cbc5f8a64289f220a6010b752",
        "ui/snapshots/screens/me/android/me-ailimits-absent-light.png" to "bc400b72e009c2551a74eeea64fded1ddd492046",
        "ui/snapshots/screens/me/android/me-ailimits-twin-long-names-dark.png" to "be7ffc3668dfe055de0ba1b95cc4052c0e032f88",
        "ui/snapshots/screens/me/android/me-ailimits-two-devices-light.png" to "92f039c83843a6636505aad083f399b7c3ea7894",
        "ui/snapshots/screens/me/android/me-character-picker-dark.png" to "9d7c8fddd576e04e6413376e4c4bde368570ee54",
        "ui/snapshots/screens/me/android/me-feedback-light.png" to "80d673a3137621d6118e297fbd4aeb9d974d6823",
        "ui/snapshots/screens/me/android/me-grass-detail-light.png" to "ae6ccc3dfe9bbab6d974b340cc520a040b0eb157",
        "ui/snapshots/screens/me/android/me-profile-avatar-removal-light.png" to "bed5e2f2430af17a49f5710987465a2a6a90193d",
        "ui/snapshots/screens/me/android/me-profile-light.png" to "d11bc3df7a4a3e4713df3f4c2204699f161f1543",
        "ui/snapshots/screens/me/desktop/me-character-picker-light.png" to "77b03501f5c7f2d26c497b97378c6d7fbf7a6022",
        "ui/snapshots/screens/me/desktop/me-feedback-light.png" to "635b2b19d55bdb25f211759a2a6d8f84ea4bf6fb",
        "ui/snapshots/screens/me/desktop/me-grass-detail-light.png" to "9bf88df26536157a9f3d12378799744ca71031de",
        "ui/snapshots/screens/me/desktop/me-home-dark.png" to "9e8cfd7a0501a6c6d505bba3e66c48acaca1a163",
        "ui/snapshots/screens/me/desktop/me-home-light.png" to "85490a1b4da1d458a4dd866467ab429f212ce6ed",
        "ui/snapshots/screens/me/desktop/me-profile-light.png" to "3b17edf906bd1bf75b6323e2f6646ceea4103113",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-dark.png" to "53f86946b2530a5d02b73d78931ea8e3d3b251ce",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-large-font.png" to "9fbf3c1f35db2ed7fedeab8cf397282264e6ebe5",
        "ui/snapshots/screens/messages/android/conversation-markdown-phone-light.png" to "1a5e3b5ff1eacd3757313446a80c68f9e93003c6",
        "ui/snapshots/screens/messages/android/conversation-selecting-phone-light.png" to "c33af1a0e4c8935d7ca266f7fff80821ce18d208",
        "ui/snapshots/screens/rankings/android/rankings-league-dark.png" to "9e36e7d29eb170048d679d1965d77957107ae9b1",
        "ui/snapshots/screens/rankings/android/rankings-league-light.png" to "c70eb5ec93373cb3ba5222833953e180562638bc",
        "ui/snapshots/screens/rankings/android/rankings-league-sw600dp-light.png" to "4a0341b332b23f09df33da9c0fec3c21b92cb326",
        "ui/snapshots/screens/rankings/desktop/rankings-league-dark.png" to "3e05bed053d74369278f4899019cf721e1065a44",
        "ui/snapshots/screens/rankings/desktop/rankings-league-light.png" to "b26b6bbdce251191ea073ccb9c80e85307e92c11",
        "ui/snapshots/screens/session/android/login-phone-dark.png" to "9a7aae925b05d29edd59c5709085d19a5ff57519",
        "ui/snapshots/screens/session/android/login-phone-light.png" to "25732696890517aae72b06f545cf8eb6c59beaee",
        "ui/snapshots/screens/session/android/login-sw600dp-light.png" to "d2f4ede3309e41e155902f2ff9f178f2b0e2e96a",
        "ui/snapshots/screens/settingscommon/android/account-deletion-light.png" to "0eddad6f73f045a1af7c133b00879bf0ac2bcbf5",
        "ui/snapshots/screens/settingscommon/android/blocked-people-dark.png" to "ee2ae9d62b0d5f7fc2f2376c217342d41fd476ab",
        "ui/snapshots/screens/settingscommon/android/notification-primer-dark.png" to "5db7a1c1b4ff92383cf07ed95183430f44039627",
        "ui/snapshots/screens/settingscommon/android/settings-android-rows-light.png" to "b1f2147bce3f6addf2b16dc3c6775220a9bf5b17",
        "ui/snapshots/screens/settingscommon/android/settings-dark.png" to "5e032ed0fac902ef6185976bebee383e24350bce",
        "ui/snapshots/screens/settingscommon/android/settings-light.png" to "d20f4b8924390385dac4fb8ea73ea11f1cfe5734",
        "ui/snapshots/screens/settingscommon/android/settings-sw600dp-light.png" to "ee914047fdcab229cdde37271008c26fe78c6209",
        "ui/snapshots/screens/settingscommon/desktop/blocked-people-light.png" to "086d17e85c047e98c3e431203f27e48af8ded2e4",
        "ui/snapshots/screens/settingscommon/desktop/notification-primer-light.png" to "897362e22c1dda3eabb2f3e856aa5b189e870a78",
        "ui/snapshots/screens/settingscommon/desktop/settings-dark.png" to "af0d7a5cea57f475331f68a56ef752384c7a9f75",
        "ui/snapshots/screens/settingscommon/desktop/settings-light.png" to "69afceffc48a3f7a251f2b96b63e2b0aea9999ce",
        )
    }
}
