// 원본: Sources/CheckMobileKit/Messages/MessagesConversationView.swift ChatResendButton @ 40604a220(폰 1.0.31)
//
// 〔판 20 · 대표 #d_slXtli4QPfdV〕 보내지 못한 내 글의 시각 자리 — 빨간 느낌표(14) · '다시 보내기'(12) · 사이 3. 1:1 · 그룹 대화방이 한 벌이다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

object ChatSendFailedText {
    const val failed = "보내지 못했어요"
    const val resend = "다시 보내기"
}

/** 누르는 자리는 Compose 가 48dp 까지 넓혀 받는다 — 줄 높이는 글 높이 그대로다. */
@Composable
internal fun ChatResendButton(tag: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val color = AingTheme.colors.danger
    Row(
        modifier
            .clickable(role = Role.Button, onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = "${ChatSendFailedText.failed} · ${ChatSendFailedText.resend}"
                role = Role.Button
                testTag = tag
                onClick { onClick(); true }
            }
            .padding(bottom = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(AppIcon.ErrorFill, null, size = 14.dp, tint = color)
        Text(ChatSendFailedText.resend, style = AingType.type12Regular, color = color, softWrap = false, maxLines = 1)
    }
}
