// 원본: 없음 — 〔판 14 · F16〕 탈퇴한 사람 얼굴 = '탈' 이니셜 원(대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자").
//
// 부품 하나([DeletedPersonAvatar])가 아이폰 · 맥 · 마작 판과 같은 '탈' 이니셜 원을 그리는지 픽셀로 잰다(밝은 · 어두운 모드 둘 다 — 대표 상시 규칙 #r_HxsSbcUerv2o
// '두 모드는 색만 다르고 구성이 같다'). 세 자리(1:1 대화 목록 줄 · 1:1 대화 머리 · 그룹 대화방 보낸 사람)가 이 부품을 부르는지는
// WP11MessagesReachDesktopTest · TeamChatScreensDesktopTest 가 표식으로 잰다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessagesReachText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.screens.session.kit.InitialFace
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class F16DeletedFaceDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun face(dark: Boolean, content: @Composable () -> Unit): PixelImage = DesktopSnapshots.render(SIDE, SIDE) {
        ScreenScene(dark, art, Modifier.size(SIDE.dp)) { modifier ->
            Box(modifier.background(AingTheme.colors.background), contentAlignment = Alignment.Center) { content() }
        }
    }

    // 없으면: 탈퇴한 사람 얼굴이 '탈' 이니셜 원이 아니어도(회색 사람 기호 · 빈 원 · 다른 글자 · 다른 색 씨앗) 아이폰 · 맥 · 마작 판과 달라진 줄 모른다.
    @Test
    fun deletedFaceIsTheTalInitialCircleInBothModes() {
        for (dark in listOf(false, true)) {
            val deleted = face(dark) { DeletedPersonAvatar(40.dp) }
            val tal = face(dark) { InitialFace(MessagesReachText.deletedUser, 40.dp, colorSeed = MessagesReachText.deletedUser) }
            // 기준선은 다른 입력이다(기억 comparison-baseline-must-differ) — 다른 이름의 이니셜 원.
            val other = face(dark) { InitialFace("민트", 40.dp) }
            assertTrue(deleted.distinctColors() > 2, "dark=$dark: 얼굴이 그려지지 않았다")
            assertContentEquals(tal.argb, deleted.argb, "dark=$dark: 탈퇴 얼굴이 '탈퇴한 사용자' 이니셜 원과 다르다")
            assertFalse(other.argb.contentEquals(deleted.argb), "dark=$dark: 기준선(다른 이름)과 같다 — 시험이 아무것도 안 잰다")
        }
    }

    private companion object {
        const val SIDE = 56
    }
}
