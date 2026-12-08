// 〔새 디자인 2단계 · SCREENS §5 · C12〕 나 탭 하위 화면 머리줄 틀(Android).
//
// 프로필 · 제보 · 잔디 상세 · 캐릭터 고르기는 공용 화면(ui)에 머리가 없다 — 데스크톱(Windows 동결 조립)은 플라이아웃 머리를 따로 쓴다.
// 폰은 여기서 하위 머리줄(왼쪽 유리 원 뒤로 · 가운데 제목 17/600)을 얹는다. [onBack] 이 없으면(뒤로를 모르는 조립 · 시험) 머리 없이 그대로.
package com.yehsung.aingcheck.android.screens.me

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.ui.components.kit.SubpageHeader
import com.yehsung.aingcheck.ui.theme.AingTheme

@Composable
internal fun MeSubpageFrame(title: String, onBack: (() -> Unit)?, modifier: Modifier = Modifier, content: @Composable (Modifier) -> Unit) {
    if (onBack == null) {
        content(modifier)
        return
    }
    val c = AingTheme.colors
    Column(modifier.fillMaxSize().background(c.background)) {
        SubpageHeader(title, onBack = onBack)
        content(Modifier.weight(1f))
    }
}
