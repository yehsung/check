// 〔판 14 · 대표 고칠 점 ③〕 대화방 강조색(어두운 모드만 판 13 파랑)을 결과로 잰다:
//  ① 어두운 모드 대화방 안 = 판 13 파랑(채움 #2A74DE · 위 글 흰색 · 글 #54ABFF) ② 밝은 모드 · 끈 자리(Windows 옛 1:1) = 라벤더 그대로
//  ③ 모드를 바꿔도 방 화면을 새로 만들지 않는다(12-12 에뮬레이터 — 감쌈을 넣었다 뺐다 하면 방의 기억이 날아가 다시 불러오기로 돌아갔다).
package com.yehsung.aingcheck.ui.theme

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.runComposeUiTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class AingChatColorsDesktopTest {
    @Test
    fun darkRoomIsVersion13BlueAndLightStaysLavender() = runComposeUiTest {
        var dark by mutableStateOf(true)
        var enabled by mutableStateOf(true)
        var seen: AingColors? = null
        setContent { AingTheme(dark = dark) { AingChatColors(enabled = enabled) { seen = AingTheme.colors } } }
        waitForIdle()
        assertEquals(AingRgb.hex(0x2A74DE).toColor(), seen!!.accentFill, "어두운 대화방 내 말풍선 · 보내기 바탕이 판 13 파랑이 아니다")
        assertEquals(Color.White, seen!!.onAccentFill, "어두운 대화방 파랑 위 글이 흰색이 아니다")
        assertEquals(AingRgb(0.33, 0.67, 1.0).toColor(), seen!!.accent, "어두운 대화방 강조 글이 판 13 파랑이 아니다")
        assertEquals(AingColors.Dark.bubbleIn, seen!!.bubbleIn, "받은 말풍선까지 바뀌었다 — 바꾸는 것은 강조색 다섯 자리뿐")
        dark = false
        waitForIdle()
        assertEquals(AingColors.Light.accentFill, seen!!.accentFill, "밝은 대화방이 라벤더가 아니다")
        assertEquals(AingColors.Light.onAccentFill, seen!!.onAccentFill)
        dark = true
        enabled = false
        waitForIdle()
        assertEquals(AingColors.Dark.accentFill, seen!!.accentFill, "끈 자리(Windows 옛 1:1)까지 파랑이 됐다")
    }

    @Test
    fun switchingModesKeepsTheRoom() = runComposeUiTest {
        var dark by mutableStateOf(true)
        var made = 0
        setContent { AingTheme(dark = dark) { AingChatColors { remember { made += 1 } } } }
        waitForIdle()
        dark = false
        waitForIdle()
        dark = true
        waitForIdle()
        assertEquals(1, made, "모드를 바꿀 때 방 화면을 새로 만들었다 — 불러온 글 · 스크롤 · 열린 방 기억이 날아간다")
    }
}
