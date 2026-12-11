// 계약: server-contract.md §3-2 · §13-5 · ◇38 (g1) · WBS WP-07 · 화면 자리 layout-B.md(B안) · 가정 A-27
// 〔판 10 · WP-07〕 그룹 화면 ① 공용 부품: 머리(뒤로 · 제목 · 오른쪽 글자) · 작은 배지 · '이 그룹에 내 근무가 보여요 [끄기]' 줄 · 문 닫힘 안내 ·
//   스토어 칸 잇기 · 초대 코드 칸(정규화는 조합 중이 아닐 때만). 판정은 스토어(core/stores/groups)가 하고 여기는 그리기만.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.TeamFieldRules
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 그룹 화면 ① 시험 표식(스냅숏 · 의미 시험 · 계측이 찾는다). */
object GroupTags {
    const val LIST = "group-list"
    fun row(teamID: String) = "group-row:$teamID"
    fun select(teamID: String) = "group-select:$teamID"
    fun cancelRequest(teamID: String) = "group-cancel-request:$teamID"
    const val CODE = "group-code"
    const val ENTER = "group-enter"
    const val FIND = "group-find"
    const val CREATE = "group-create"
    const val CLOSED = "group-closed"
    const val SUSPENDED = "group-suspended"
    const val LIMIT = "group-limit"

    const val NAME = "group-create-name"
    const val PUBLIC = "group-create-public"
    const val APPROVAL = "group-create-approval"
    const val SUBMIT = "group-create-submit"

    /** 〔판 14 · 그룹 사진 필수〕 만들기 사진 칸 · 꺼진 [만들기] 누름 자리 · 단추 아래 안내 · 그룹 화면 띠 · 띠 단추. */
    const val PHOTO_SLOT = "group-create-photo-slot"
    const val PHOTO_SLOT_CAPTION = "group-create-photo-caption"
    const val SUBMIT_NUDGE = "group-create-submit-nudge"
    const val CREATE_HINT = "group-create-hint"
    const val PHOTO_BAND = "group-photo-band"
    const val PHOTO_BAND_BUTTON = "group-photo-band-button"
    const val UNAVAILABLE = "group-create-unavailable"
    const val CREATED = "group-created"
    const val COPY = "group-created-copy"
    const val SHARE = "group-created-share"
    const val OPEN_GROUP = "group-open"

    const val SHOW_WORK = "group-show-work"
    const val SHOW_WORK_TOGGLE = "group-show-work-toggle"

    const val SEARCH = "group-search"
    fun join(teamID: String) = "group-join:$teamID"
    fun report(teamID: String) = "group-report:$teamID"
    const val MORE = "group-more"

    const val JOIN_CODE = "group-join-code"
    const val JOIN_PREVIEW = "group-join-preview"
    /** 〔판 14 · CONTRACT-GGL §3-2〕 가입 전 '○○ 게임을 막아 둔 그룹이에요' 한 줄(미리보기 · 공개 목록 줄 · 보낸 요청 줄). */
    const val JOIN_GAME_BLOCKS = "group-join-game-blocks"
    fun gameBlocks(teamID: String) = "group-game-blocks:$teamID"
    const val JOIN_SUBMIT = "group-join-submit"
    const val JOIN_RESULT = "group-join-result"
    const val JOIN_CANCEL = "group-join-cancel"
}

/** 머리: 왼쪽 뒤로(‹) · 가운데 제목 · 오른쪽 보조 글자(예 '2/5'). */
@Composable
fun GroupTopBar(title: String, onBack: () -> Unit, trailing: String? = null, closeIcon: Boolean = false) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 4.dp)) {
        IconButton(
            onClick = onBack,
            modifier = Modifier.align(Alignment.CenterStart).semantics { contentDescription = if (closeIcon) GroupListText.close else GroupListText.back },
        ) {
            if (closeIcon) {
                // 〔새 디자인 4단계 · §10 C12 시트 머리〕 폰: ✕ 기호 17 label(공용 SheetHeader 와 같은 크기 · 색). 자리(왼쪽) · 원은 그대로. Windows 는 옛 18 label2.
                val phone = com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign.current
                Box(Modifier.size(32.dp).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                    AingIcon(sf("xmark", AppIcon.Close), null, size = if (phone) 17.dp else 18.dp, tint = if (phone) colors.label else colors.label2)
                }
            } else {
                AingIcon(sf("chevron.left", AppIcon.ChevronLeft), null, size = 26.dp, tint = colors.label)
            }
        }
        Text(
            title,
            style = MaterialTheme.typography.titleMedium,
            color = colors.label,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.Center).padding(horizontal = 56.dp).semantics { heading() },
        )
        if (trailing != null) {
            Text(
                trailing,
                style = MaterialTheme.typography.bodyMedium,
                color = colors.label2,
                modifier = Modifier.align(Alignment.CenterEnd).padding(end = 16.dp),
            )
        }
    }
}

/** 절 머리(목록 단 안 — 카드와 같은 들여쓰기 + 4). */
@Composable
fun GroupSectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.titleSmall,
        color = AingTheme.colors.label2,
        modifier = modifier.fillMaxWidth().padding(start = 4.dp, top = 8.dp).semantics { heading() },
    )
}

/** 작은 배지(역할 · 공개 · 승인제 · 가입 요청 수 · 새 글). */
@Composable
fun GroupBadge(text: String, tint: Color, modifier: Modifier = Modifier) {
    Box(
        modifier.background(tint.copy(alpha = 0.14f), CircleShape).heightIn(min = 20.dp).padding(horizontal = 8.dp, vertical = 2.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = MaterialTheme.typography.labelSmall, color = tint, maxLines = 1)
    }
}

/** '이 그룹에 내 근무가 보여요 [끄기]'(A-27) 한 줄 — 값 · 단추 글자는 스토어([com.yehsung.aingcheck.core.stores.groups.GroupShowWorkLine])가 정한다. */
@Composable
fun GroupShowWorkRow(text: String, actionTitle: String, isSaving: Boolean, failure: String?, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxWidth().testTag(GroupTags.SHOW_WORK), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier.fillMaxWidth().background(colors.accentTint, MaterialTheme.shapes.medium).padding(start = 12.dp, end = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AingIcon(sf("eye", AppIcon.Visibility), null, size = 18.dp, tint = colors.accent)
            Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.label, modifier = Modifier.weight(1f).padding(horizontal = 8.dp))
            AingButton(
                actionTitle, onToggle, Modifier.testTag(GroupTags.SHOW_WORK_TOGGLE),
                kind = AingButtonKind.Plain, size = AingButtonSize.Sm, isBusy = isSaving,
            )
        }
        failure?.let { InlineNotice(it, NoticeKind.Error) }
    }
}

/** 그룹 화면 문이 닫혀 있다(legacy · 기능 꺼짐) — 새 RPC 를 부르지 않는 자리. */
@Composable
fun GroupsClosedView(modifier: Modifier = Modifier) {
    AingCard(modifier.testTag(GroupTags.CLOSED)) {
        EmptyStateView(sf("person.3", AppIcon.Groups), GroupListText.closedTitle, GroupListText.closedBody)
    }
}

/** 칸 하나를 스토어 값에 잇는다(칸 → 스토어 한 방향 · 처음 값은 [initial]). Compose 칸 글에는 조합 중 글자도 들어 있어 스토어는 마지막 음절까지 본다. */
@Composable
fun rememberStoreField(initial: String, onChange: (String) -> Unit): TextFieldState {
    val state = remember { TextFieldState(initial) }
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString() }.collect { onChange(it) }
    }
    return state
}

/** 초대 코드 칸(대문자 · 공백/하이픈 제거 — 조합 중이 아닐 때만 되쓴다, 가입 화면 팀 칸과 같은 규칙 [TeamFieldRules]). */
@Composable
fun GroupCodeInput(state: TextFieldState, placeholder: String, tag: String, modifier: Modifier = Modifier, enabled: Boolean = true, onSubmit: (() -> Unit)? = null) {
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString() to state.isComposing }.collect { (text, composing) ->
            TeamFieldRules.normalizedCodeToWrite(text, composing)?.let { state.setTextAndPlaceCursorAtEnd(it) }
        }
    }
    AingTextInput(
        state, placeholder, modifier,
        keyboardOptions = KeyboardOptions(
            capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false,
            keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Go,
        ),
        onSubmit = onSubmit, enabled = enabled, tag = tag,
    )
}
