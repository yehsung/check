// 원본: 없음 — 〔판 14 · A04 · #d_GUFyANmhdr3D〕 처음 쓰는 사람에게 탭으로 넘어가기 전 짧은 첫 안내(근무 시작 · 그룹 들기 · 메시지 · 알림 켜기).
// 두 폰이 같은 글자를 쓴다(아이폰 1.0.25 가 옮긴다). 그림을 대표께 먼저 보이고 고른 모양 하나만 남긴다 — 지금은 두 모양(넘기는 네 장 · 한 장 목록)이 시안이다.
// 그림은 앱에 이미 있는 캐릭터 초상(LocalScreenArt — 알림 켜기 설명 시트와 같은 부품) · 기호 · 단추만 쓴다. 밝은 · 어두운 모드는 색만 다르고 구성이 같다(#r_HxsSbcUerv2o).
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.CharacterPortrait
import com.yehsung.aingcheck.ui.components.PortraitBadge
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 두 폰 공통 글자(정본). 바꾸면 아이폰 인계에도 같은 글자를 적는다. */
object FirstRunGuideText {
    data class Page(val key: String, val icon: AppIcon, val mood: CharacterMood, val title: String, val body: String)

    val pages: List<Page> = listOf(
        Page("work", AppIcon.ScheduleFill, CharacterMood.Working, "근무를 시작해요", "지금 탭에서 [근무 시작]을 누르면 그룹 사람들에게 '근무 중'으로 보여요. 맥 앱에서 시작해도 같아요."),
        Page("group", AppIcon.GroupsFill, CharacterMood.Plain, "그룹에 들어가요", "초대 코드를 넣거나 공개 그룹을 찾아 들어가면 함께 일하는 사람들이 지금 탭에 보여요."),
        Page("message", AppIcon.ChatBubbleFill, CharacterMood.Plain, "메시지를 주고받아요", "1:1 대화와 그룹 대화방에서 이야기하고, 콕 찔러 가볍게 인사할 수 있어요."),
        Page("notify", AppIcon.NotificationsFill, CharacterMood.Plain, "알림을 켜 두세요", "새 메시지와 대결 신청, 근무 확인 알림을 놓치지 않아요."),
    )

    const val skip = "건너뛰기"
    const val next = "다음"
    const val allow = "알림 켜기"
    const val later = "나중에"
    const val listTitle = "아잉체크는 이렇게 써요"
    const val listBody = "처음이라면 이 네 가지만 알면 돼요."
    const val listAllow = "알림 켜고 시작하기"
    const val listLater = "알림 없이 시작하기"

    /** 화면 읽기: "4장 가운데 1장". */
    fun pageLabel(index: Int, count: Int): String = "${count}장 가운데 ${index + 1}장"
}

object FirstRunGuideTags {
    const val SCREEN = "first-run-guide"
    const val SKIP = "first-run-guide-skip"
    const val NEXT = "first-run-guide-next"
    const val ALLOW = "first-run-guide-allow"
    const val LATER = "first-run-guide-later"
    const val DOTS = "first-run-guide-dots"
    fun row(key: String) = "first-run-guide-row:$key"
}

/**
 * 모양 A — 넘기는 네 장. 한 장에 캐릭터 · 제목 · 한두 줄. 위 오른쪽 [건너뛰기], 아래 [다음]. 마지막 장은 [알림 켜기] · [나중에].
 * @param page 0 부터.
 */
@Composable
fun FirstRunGuidePages(
    page: Int,
    onNext: () -> Unit,
    onSkip: () -> Unit,
    onAllow: () -> Unit,
    onLater: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    val pages = FirstRunGuideText.pages
    val p = pages[page.coerceIn(0, pages.lastIndex)]
    val last = page >= pages.lastIndex
    Column(modifier.fillMaxSize().background(colors.background).testTag(FirstRunGuideTags.SCREEN)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space2), horizontalArrangement = Arrangement.End) {
            // 자리는 늘 같다(마지막 장은 아래 [나중에]가 같은 일을 해서 글자만 숨긴다 — 장마다 위치가 흔들리지 않게).
            Box(Modifier.height(44.dp), contentAlignment = Alignment.Center) {
                if (!last) AingButton(FirstRunGuideText.skip, AingButtonKind.Plain, onClick = onSkip, modifier = Modifier.testTag(FirstRunGuideTags.SKIP))
            }
        }
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Column(Modifier.widthIn(max = 520.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                CharacterPortrait(
                    LocalScreenArt.current.portrait("aing", null),
                    p.mood,
                    132.dp,
                    badge = PortraitBadge.Symbol(p.icon),
                    ringGap = colors.background,
                    framed = false,
                )
                Spacer(Modifier.height(AingDimens.space6))
                Text(
                    p.title,
                    style = MaterialTheme.typography.headlineSmall,
                    color = colors.label,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.semantics { heading() },
                )
                Spacer(Modifier.height(AingDimens.space3))
                Text(p.body, style = MaterialTheme.typography.bodyLarge, color = colors.label2, textAlign = TextAlign.Center)
            }
        }
        PageDots(page, pages.size)
        Column(
            Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space4, bottom = AingDimens.space2),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(AingDimens.space1),
        ) {
            if (last) {
                AingButton(FirstRunGuideText.allow, AingButtonKind.Filled, onClick = onAllow, fillsWidth = true, modifier = Modifier.widthIn(max = 520.dp).testTag(FirstRunGuideTags.ALLOW))
                AingButton(FirstRunGuideText.later, AingButtonKind.Plain, onClick = onLater, fillsWidth = true, modifier = Modifier.widthIn(max = 520.dp).testTag(FirstRunGuideTags.LATER))
            } else {
                AingButton(FirstRunGuideText.next, AingButtonKind.Filled, onClick = onNext, fillsWidth = true, modifier = Modifier.widthIn(max = 520.dp).testTag(FirstRunGuideTags.NEXT))
                // 마지막 장의 두 단추와 높이를 맞춘다 — [다음]이 장마다 같은 자리에 있게.
                Spacer(Modifier.height(44.dp))
            }
        }
    }
}

@Composable
private fun PageDots(page: Int, count: Int) {
    val colors = AingTheme.colors
    Row(
        Modifier.fillMaxWidth().testTag(FirstRunGuideTags.DOTS).semantics { contentDescription = FirstRunGuideText.pageLabel(page, count) },
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        repeat(count) { i ->
            Box(Modifier.size(if (i == page) 8.dp else 6.dp).background(if (i == page) colors.accent else colors.label3, CircleShape))
        }
    }
}

/** 모양 B — 한 장 목록. 캐릭터 · 제목 아래 네 줄(기호 · 제목 · 한 줄), 아래 [알림 켜고 시작하기] · [알림 없이 시작하기]. */
@Composable
fun FirstRunGuideList(
    onAllow: () -> Unit,
    onLater: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background).testTag(FirstRunGuideTags.SCREEN)) {
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                .padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space4),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 520.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(AingDimens.space4))
                CharacterPortrait(
                    LocalScreenArt.current.portrait("aing", null),
                    CharacterMood.Working,
                    88.dp,
                    ringGap = colors.background,
                    framed = false,
                )
                Spacer(Modifier.height(AingDimens.space4))
                Text(
                    FirstRunGuideText.listTitle,
                    style = MaterialTheme.typography.titleLarge,
                    color = colors.label,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.semantics { heading() },
                )
                Spacer(Modifier.height(AingDimens.space2))
                Text(FirstRunGuideText.listBody, style = MaterialTheme.typography.bodyLarge, color = colors.label2, textAlign = TextAlign.Center)
                Spacer(Modifier.height(AingDimens.space6))
                InsetGroup {
                    val pages = FirstRunGuideText.pages
                    pages.forEachIndexed { index, p ->
                        GroupRow(
                            divider = if (index == pages.lastIndex) RowDivider.None else RowDivider.Inset(64.dp),
                            minHeight = 72.dp,
                            modifier = Modifier.testTag(FirstRunGuideTags.row(p.key)),
                        ) {
                            AingIcon(
                                p.icon,
                                contentDescription = null,
                                size = 18.dp,
                                tint = colors.accent,
                                modifier = Modifier.size(36.dp).background(colors.accentTint, CircleShape).padding(9.dp),
                            )
                            Column(Modifier.weight(1f).padding(vertical = AingDimens.space2), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(p.title, style = MaterialTheme.typography.bodyLarge, color = colors.label)
                                Text(p.body, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                            }
                        }
                    }
                }
            }
        }
        Column(
            Modifier.fillMaxWidth().background(colors.background).padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space3, bottom = AingDimens.space2),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(AingDimens.space1),
        ) {
            AingButton(FirstRunGuideText.listAllow, AingButtonKind.Filled, onClick = onAllow, fillsWidth = true, modifier = Modifier.widthIn(max = 520.dp).testTag(FirstRunGuideTags.ALLOW))
            AingButton(FirstRunGuideText.listLater, AingButtonKind.Plain, onClick = onLater, fillsWidth = true, modifier = Modifier.widthIn(max = 520.dp).testTag(FirstRunGuideTags.LATER))
        }
    }
}
