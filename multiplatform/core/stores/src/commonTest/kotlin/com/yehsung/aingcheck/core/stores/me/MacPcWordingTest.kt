// 원본: Tests/CheckMobileKitTests/V0347AILimitClearedRowTests.swift(옛 문구 회귀 금지 몫) — 공용 패치 21 의 맥·PC 문구 세 줄
package com.yehsung.aingcheck.core.stores.me

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * 폰(Android)·PC 판이 생겼으니 "맥 앱에서"·"고른 맥" 만으로는 틀린 말이 된다. 사용자가 고른 글자 그대로인지,
 * 옛 맥 전용 문구로 되돌아가지 않았는지를 잰다. 가운뎃점은 U+00B7(·) 하나뿐이다(닮은 글자 U+30FB·U+2022 가 아니다).
 */
class MacPcWordingTest {
    private val inviteSecondLine = MeText.inviteShareMessage("아잉팀", "ABC123").lines()[1]

    private val all get() = listOf(
        AILimitSurfaceText.noVisibleProviders,
        AILimitSurfaceText.substitutedMainDevice,
        inviteSecondLine,
    )

    @Test
    fun threeLinesAreExactlyTheChosenWording() {
        assertEquals("맥·PC 앱에서 AI 도구에 로그인하고 리밋 보기를 켜면 보여요", AILimitSurfaceText.noVisibleProviders)
        assertEquals("고른 기기는 지금 보여 줄 숫자가 없어서 다른 기기를 보여 주고 있어요", AILimitSurfaceText.substitutedMainDevice)
        assertEquals("맥·PC 앱에서 가입할 때 이 코드를 입력하면 같은 팀이 돼요.", inviteSecondLine)
        assertEquals(
            "맥·PC 앱에서 가입할 때 이 코드를 입력하면 같은 팀이 돼요.",
            MeText.inviteShareMessage(null, "ABC123").lines()[1],
            "팀 이름이 없어도 둘째 줄은 같다",
        )
        // 폰 카드가 보는 별칭도 같은 상수다(한쪽만 고쳐지는 날을 막는다).
        assertEquals(AILimitSurfaceText.noVisibleProviders, MeAILimitsText.aiLimitsNoProviders)
        assertEquals(AILimitSurfaceText.substitutedMainDevice, MeAILimitsText.aiLimitsSubstitutedDevice)
    }

    /** 폰 1.0.16 문구(main 6ed85edf)와 같은 글자 — 사용자 답 "맞추되 vc5·Windows v1 에". */
    @Test
    fun phone1016LinesMatch() {
        assertEquals("맥·PC 오버레이, 맥 메뉴바와 울트라 찌르기에 나오는 내 캐릭터예요.", MeText.pickerCaption)
        assertEquals("지금·나 탭, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.", MeText.characterRoleNoteText(group = false))
        assertEquals("이 폰에서만 로그아웃돼요. 맥·PC 앱은 그대로예요.", MeText.signOutConfirmMessage)
        assertEquals("되돌릴 수 없어요. 맥·PC 앱도 같이 로그아웃돼요.", MeText.deleteAccountIrreversible)
    }

    /** 12-06 얼굴 규칙(#d_ZyQZSTg31DEm) 문구 — 아이폰 인계(.claude/face-rule-1206/handoff-ios.md)와 같은 글자. 두 폰이 같은 말을 한다. */
    @Test
    fun faceRuleLinesMatchTheIPhone() {
        assertEquals("사진과 별명은 목록·순위·대화에 나와요. 사진이 없거나 같은 그룹이 아닌 사람에게는 착용 캐릭터가 대신 보여요.", MeText.avatarRoleNoteText(group = true))
        assertEquals("크게 보이는 자리에는 캐릭터가 나와요", MeText.characterRoleTitleText(group = true))
        assertEquals("지금 탭 카드·나 탭·프로필 위·게임 판, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.", MeText.characterRoleNoteText(group = true))
    }

    /** Windows 판 두 줄(사용자 답 "Windows 전용 문구 두기") — 자기 화면에서 맥을 말하지 않는다. */
    @Test
    fun desktopLinesMatch() {
        assertEquals("오버레이와 울트라 찌르기에 나오는 내 캐릭터예요.", MeText.pickerCaptionDesktop)
        assertEquals("내 기록과 오버레이에서 착용 캐릭터가 나를 대신해요.", MeText.characterRoleNoteDesktop)
    }

    @Test
    fun middleDotIsU00B7() {
        for (s in listOf(AILimitSurfaceText.noVisibleProviders, inviteSecondLine)) {
            assertTrue(s.startsWith("맥·PC 앱에서"), "가운뎃점이 U+00B7 이 아니다: $s")
            assertFalse(s.contains('・') || s.contains('•'), "닮은 가운뎃점이 섞였다: $s")
        }
    }

    @Test
    fun noLineFallsBackToMacOnlyWording() {
        for (s in all) {
            assertFalse(s.startsWith("맥 앱에서"), "옛 맥 전용 문구로 돌아갔다: $s")
            assertFalse("고른 맥" in s, "옛 '고른 맥' 문구로 돌아갔다: $s")
        }
    }
}
