// 〔판 13 · 반응 #d_3wiDGkXmO7pY · REACTIONS-HIDE-contract §1 · §2〕 말풍선 밑 반응 칩 줄 · 이모지 여섯 고르개 — 그룹 대화방 · 1:1 같은 부품.
// 모양(맥 제안 · 인계 7절): 말풍선 바로 밑 [이모지 수] 알약, 내 반응은 강조색 테두리 · 옅은 강조색 바탕. 칩을 누르면 켜고 끄기(규칙은 ChatReactionRules.tap),
// 길게 누르면 누른 사람(그룹만). 고르개는 여섯 칸 한 줄 — 내 반응 칸은 강조색 동그라미.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.clickable
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.draw.clip
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.text.ChatReactionChip
import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 반응 부품 시험 꼬리표. [owner] 는 글 id 글자(그룹 Long · 1:1 uuid). */
object ChatReactionTags {
    fun chips(owner: String) = "chat-reactions-$owner"
    fun chip(owner: String, key: String) = "chat-reaction-$owner-$key"
    fun picker(owner: String) = "chat-reaction-picker-$owner"
    fun pick(owner: String, key: String) = "chat-reaction-pick-$owner-$key"
}

/**
 * 말풍선 밑 칩 줄. [interactive] 가 거짓이면(스위치 꺼짐 · 가린 글 · 문 닫힘) 그리기만 한다(계약 §0 — 받은 반응은 그려도 된다).
 * [onPeople] 이 있으면 길게 누르기 · TalkBack '누른 사람 보기'(그룹만 — 1:1 은 둘뿐이라 없음).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ChatReactionChips(
    owner: String,
    chips: List<ChatReactionChip>,
    alignEnd: Boolean,
    interactive: Boolean,
    onTap: (String) -> Unit,
    onPeople: ((String) -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    if (chips.isEmpty()) return
    val colors = AingTheme.colors
    FlowRow(
        modifier.widthIn(max = 260.dp).testTag(ChatReactionTags.chips(owner)),
        horizontalArrangement = Arrangement.spacedBy(4.dp, if (alignEnd) Alignment.End else Alignment.Start),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        for (chip in chips) {
            val key = chip.kind.key
            val shape = RoundedCornerShape(50)
            val people = onPeople?.takeIf { interactive }
            // 〔새 디자인 3단계 · 아이폰 78d01286〕 누르는 자리 28 · 보이는 알약 24(fill + 1 stroke / 내 것 accentTint + accentLine).
            Box(
                Modifier
                    .heightIn(min = CHIP_TOUCH)
                    .clip(shape)
                    .then(
                        if (interactive) {
                            Modifier.combinedClickable(
                                onClick = { onTap(key) },
                                onLongClick = people?.let { open -> { open(key) } },
                            )
                        } else Modifier,
                    )
                    // 꼬리표는 이 블록 안에 둔다 — 뒤에 붙인 testTag 는 clearAndSetSemantics 가 지운다.
                    .clearAndSetSemantics {
                        testTag = ChatReactionTags.chip(owner, key)
                        contentDescription = ChatReactionText.chipAccessibility(chip)
                        if (interactive) {
                            role = Role.Button
                            onClick(if (chip.mine) ChatReactionText.removeAction else ChatReactionText.addAction) { onTap(key); true }
                            if (people != null) customActions = listOf(CustomAccessibilityAction(ChatReactionText.peopleAction) { people(key); true })
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Row(
                    Modifier
                        .heightIn(min = CHIP_HEIGHT)
                        .background(if (chip.mine) colors.accentTint else colors.fill, shape)
                        .border(1.dp, if (chip.mine) colors.accentLine else colors.stroke, shape)
                        .padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(chip.kind.emoji, fontSize = 14.sp)
                    Text(
                        chip.count.toString(),
                        style = AingType.type12.copy(fontFeatureSettings = "tnum"),
                        color = if (chip.mine) colors.accent else colors.label2,
                    )
                }
            }
        }
    }
}

/** 이모지 여섯 고르개 한 줄(말풍선 메뉴 맨 위 · 글 도구 막대의 [반응 달기]가 여는 작은 창). [mineKey] 칸은 강조색 동그라미. */
@Composable
fun ChatReactionPickerRow(owner: String, mineKey: String?, onPick: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Row(
        modifier
            .padding(horizontal = 6.dp, vertical = 4.dp)
            .semantics { paneTitle = ChatReactionText.pickerTitle }
            .testTag(ChatReactionTags.picker(owner)),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        for (kind in ChatReactionKind.entries) {
            val mine = kind.key == mineKey
            Box(
                Modifier
                    .size(44.dp)
                    .background(if (mine) colors.accentTint else colors.surface.copy(alpha = 0f), CircleShape)
                    .then(if (mine) Modifier.border(1.dp, colors.accentLine, CircleShape) else Modifier)
                    .clickable(role = Role.Button) { onPick(kind.key) }
                    .semantics {
                        contentDescription = ChatReactionText.pickerAccessibility(kind, mine)
                        selected = mine
                    }
                    .testTag(ChatReactionTags.pick(owner, kind.key)),
                contentAlignment = Alignment.Center,
            ) {
                Text(kind.emoji, fontSize = 24.sp, modifier = Modifier.clearAndSetSemantics { })
            }
        }
    }
}

/** 반응 알약 보이는 높이 · 누르는 높이(아이폰 ChatReactionChip.height · touchHeight). */
internal val CHIP_HEIGHT = 24.dp
internal val CHIP_TOUCH = 28.dp
