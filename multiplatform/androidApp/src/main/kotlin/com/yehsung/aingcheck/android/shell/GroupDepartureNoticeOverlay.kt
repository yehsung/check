// 원본: Sources/CheckMobileKit/Groups/GroupDepartureNoticeOverlay.swift(아이폰 1.0.24 19e842e0 — B43)
package com.yehsung.aingcheck.android.shell

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.ui.theme.AingMotion
import kotlinx.coroutines.delay

/** 〔판 14 · B43〕 덮개 치수 · 시간(아이폰 GroupDepartureNoticeOverlay 와 같은 값). */
internal object GroupDepartureNoticeMetrics {
    /** 4초 뒤 스스로 닫는다. */
    const val SHOW_MILLIS = 4_000L

    /** 탭 막대(56) 위로 띄우는 틈. 막대를 숨긴 화면은 바닥(제스처 영역 위)에서 이만큼 뜬다. */
    val gapAboveBar = 8.dp
    val gapWithoutBar = 16.dp
    val sideMargin = 16.dp
    const val TAG = "group-departure-notice"
}

/**
 * 〔판 14 · B43 · #d_oyD6razea9xz〕 내 그룹이 끝났다는 한 줄 — '‘주말 스터디’ 그룹에서 나가게 됐어요' · '‘주말 스터디’ 그룹이 해산됐어요'.
 *
 * 셸(AingShell)의 바닥 덮개로 **어느 화면에 있든** 한 번 그린다 — 그룹 화면은 그 순간 닫히므로 그 안의 안내로는 못 본다.
 * 4초 뒤 스스로 지우고, 누르면 바로 지운다. 화면 읽기(TalkBack)는 나타나는 순간 읽는다(live region). 판정(언제 · 어떤 말)은
 * 전부 `GroupsStore.noteTeamChange` · `profileDidApply` 에 있다. 색은 테마의 반대 면(스낵바와 같은 inverseSurface — 밝은 모드는 어두운 알약,
 * 어두운 모드는 밝은 알약). 자리 · 글 · 크기는 두 모드가 같다(#r_HxsSbcUerv2o — 색만 다름).
 *
 * @param text 띄울 글(null = 없음).
 * @param tabBarShown 탭 막대가 보이는 화면이면 그 위로, 숨긴 화면이면 바닥에서 조금 뜬 자리.
 * @param onDismiss 4초가 지났거나 눌렀을 때 — 그 글을 넘긴다(사이에 새 글이 섰으면 스토어가 그대로 둔다).
 */
@Composable
fun GroupDepartureNoticeOverlay(text: String?, tabBarShown: Boolean, onDismiss: (String) -> Unit, modifier: Modifier = Modifier) {
    // 사라지는 동안에도 그 글을 그린다(text 는 이미 null).
    var shown by remember { mutableStateOf<String?>(null) }
    if (text != null && text != shown) shown = text
    if (text != null) {
        LaunchedEffect(text) {
            delay(GroupDepartureNoticeMetrics.SHOW_MILLIS)
            onDismiss(text)
        }
    }
    // 떠 있는 탭 막대(C13) 위 끝 = 화면 아래에서 ShellTabMetrics.reserved(내비 인셋). 막대가 없으면 내비 인셋 위로 조금.
    val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottom = if (tabBarShown) ShellTabMetrics.reserved(navInset) + GroupDepartureNoticeMetrics.gapAboveBar else navInset + GroupDepartureNoticeMetrics.gapWithoutBar
    AnimatedVisibility(
        visible = text != null,
        modifier = modifier
            .padding(start = GroupDepartureNoticeMetrics.sideMargin, end = GroupDepartureNoticeMetrics.sideMargin, bottom = bottom),
        enter = fadeIn(AingMotion.fade(AingMotion.SHORT_MS)),
        exit = fadeOut(AingMotion.fade(AingMotion.SHORT_MS)),
    ) {
        val line = shown ?: return@AnimatedVisibility
        val scheme = MaterialTheme.colorScheme
        Box(
            Modifier
                .testTag(GroupDepartureNoticeMetrics.TAG)
                .background(scheme.inverseSurface, RoundedCornerShape(percent = 50))
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { text?.let(onDismiss) }
                .semantics { liveRegion = LiveRegionMode.Polite }
                .padding(horizontal = 16.dp, vertical = 10.dp),
        ) {
            Text(line, color = scheme.inverseOnSurface, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        }
    }
}
