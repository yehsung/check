// 계약: server-contract.md §3-2 team_create · §1-1 상한 · §1-2 이름(1~20자) · §13-5(can_create_team=false → 중립 한 줄) · §13-6 A (g1) ·
//       WBS WP-07 '만들기'(목표 60 · 1~168 스테퍼 · 공개/비공개 · 승인제 · PR-05 두 줄) · 가정 A-27
// 〔판 10 · WP-07〕 새 그룹 만들기 화면. 양식 → [만들기] → 공유 카드 + '이 그룹에 내 근무가 보여요 [끄기]' + [그룹 보기]. 자격이 없으면 양식 대신 중립 한 줄.
// 〔판 14 · 그룹 만들 때 사진 필수 — HANDOFF-common.md §1〕 사진 문이 열렸고 앱이 고르기 길([pickPhoto])을 넘겼으면 맨 위 가운데 사진 칸 · 사진 + 이름이
//   있어야 [만들기] · 꺼진 [만들기]를 누르면 칸이 흔들림 · 단추 아래 안내 한 줄. Windows 는 이 화면을 쓰지 않는다(desktopApp 은 v1 동결).
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupCreateStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.StepperButtons
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.jetbrains.compose.resources.decodeToImageBitmap

/** 만들기 화면이 연다. */
interface GroupCreateActions {
    fun back()
    fun openGroup(teamID: String)
    fun copy(text: String)
    fun share(text: String)
}

@Composable
fun GroupCreateScreen(
    store: GroupCreateStore,
    actions: GroupCreateActions,
    modifier: Modifier = Modifier,
    /** 〔판 14〕 사진 고르기 길(안드로이드 조립 — 고르기 → 자르기 → 384 JPEG → [GroupCreateStore.setPhoto]). null 이면 사진 칸 없음. */
    pickPhoto: (() -> Unit)? = null,
    /** 동작 줄이기(흔들지 않고 색만). */
    reduceMotion: Boolean = false,
) {
    val colors = AingTheme.colors
    // 서버 문(모드 · 정지 · 자격)은 StateFlow — 모아서 읽어 다시 그린다. 판정 값은 스토어 것을 쓴다.
    val gate by store.groups.context.serverGate.stateFlow.collectAsState()
    val name = rememberStoreField(store.name) { if (store.name != it) { store.name = it; store.clearNotice() } }
    Column(modifier.fillMaxSize().background(colors.background).imePadding()) {
        GroupTopBar(GroupListText.createTitle, actions::back)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space8), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(
                Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth().padding(horizontal = AingDimens.sideMargin),
                verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
            ) {
                val created = store.created
                when {
                    created != null -> {
                        val share = store.shareText
                        GroupCreatedCard(
                            created.name, store.inviteCode, store.inviteLink, onCopy = actions::copy, onShare = share?.let { text -> { actions.share(text) } },
                            photoPath = created.photoPath,
                        )
                        store.showWork?.let { line -> GroupShowWorkRow(line.text, line.actionTitle, line.isSaving, line.failure, { line.toggle() }) }
                        AingButton(GroupListText.openGroup, { actions.openGroup(created.teamID) }, Modifier.testTag(GroupTags.OPEN_GROUP),
                            kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true)
                    }
                    !gate.groupsOpen -> GroupsClosedView()
                    gate.isSuspended -> InlineNotice(GroupListText.suspendedEntries, NoticeKind.Warning, Modifier.testTag(GroupTags.SUSPENDED))
                    !store.canCreate -> InlineNotice(GroupListText.createUnavailable, NoticeKind.Info, Modifier.testTag(GroupTags.UNAVAILABLE))
                    else -> {
                        val jpeg = store.photoJpeg
                        val preview = remember(jpeg) { jpeg?.let { runCatching { it.decodeToImageBitmap() }.getOrNull() } }
                        val photo = pickPhoto?.takeIf { store.photoRequired }?.let { pick ->
                            GroupCreatePhotoSlot(preview, picked = jpeg != null, missingShown = store.photoMissingShown, nudge = store.photoNudge, onPick = {
                                store.clearNotice()
                                pick()
                            })
                        }
                        GroupCreateForm(
                            name = name,
                            nameLength = store.nameLength,
                            nameProblem = store.nameProblem.takeIf { store.name.isNotEmpty() },
                            goalHours = store.goalHours,
                            isPublic = store.isPublic,
                            requiresApproval = store.requiresApproval,
                            notice = store.notice,
                            canSubmit = store.canSubmit,
                            isSubmitting = store.isSubmitting,
                            onStepGoal = store::stepGoal,
                            onPublic = { store.isPublic = it },
                            onApproval = { store.requiresApproval = it },
                            onSubmit = { store.submit() },
                            photo = photo,
                            onNudge = store::nudgePhoto,
                            reduceMotion = reduceMotion,
                        )
                    }
                }
            }
        }
    }
}

/** 양식(그리기만 — 스냅숏이 직접 부른다). */
@Composable
fun GroupCreateForm(
    name: TextFieldState,
    nameLength: Int,
    nameProblem: String?,
    goalHours: Long,
    isPublic: Boolean,
    requiresApproval: Boolean,
    notice: String?,
    canSubmit: Boolean,
    isSubmitting: Boolean,
    onStepGoal: (Long) -> Unit,
    onPublic: (Boolean) -> Unit,
    onApproval: (Boolean) -> Unit,
    onSubmit: () -> Unit,
    /** 〔판 14〕 사진 칸(null = 없음 — 지금 그대로). */
    photo: GroupCreatePhotoSlot? = null,
    /** 〔판 14〕 꺼진 [만들기]를 사진 없이 눌렀다. */
    onNudge: () -> Unit = {},
    reduceMotion: Boolean = false,
) {
    val colors = AingTheme.colors
    photo?.let { GroupCreatePhotoField(it, reduceMotion) }
    InsetGroup {
        GroupRow {
            AingIcon(sf("person.3", AppIcon.Groups), null, size = 20.dp, tint = colors.label2)
            // 그룹 이름은 한글 허용(ASCII 강제 없음).
            AingTextInput(name, GroupListText.namePlaceholder, Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), tag = GroupTags.NAME)
            Text(GroupListText.nameCount(nameLength), style = MaterialTheme.typography.bodySmall,
                color = if (nameLength > com.yehsung.aingcheck.core.stores.groups.GroupNameRules.MAX_LENGTH) colors.danger else colors.label3Text)
        }
        GroupRow(dividerInset = null) {
            AingIcon(sf("target", AppIcon.Target), null, size = 20.dp, tint = colors.label2, modifier = Modifier.size(20.dp))
            Text(GroupListText.weeklyGoal, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
            Text(GroupListText.goalHours(goalHours), style = MaterialTheme.typography.bodyLarge, color = colors.label,
                modifier = Modifier.semantics { contentDescription = GroupListText.weeklyGoal; stateDescription = GroupListText.goalHours(goalHours) })
            StepperButtons(
                onMinus = { onStepGoal(-1) }, onPlus = { onStepGoal(1) },
                canMinus = goalHours > GroupCreateStore.GOAL_RANGE.first, canPlus = goalHours < GroupCreateStore.GOAL_RANGE.last,
            )
        }
    }
    nameProblem?.let { InlineNotice(it, NoticeKind.Error) }
    InsetGroup {
        GroupSwitchRow(
            if (isPublic) GroupListText.visibilityPublic else GroupListText.visibilityPrivate,
            if (isPublic) GroupListText.visibilityPublicDetail else GroupListText.visibilityPrivateDetail,
            isPublic, onPublic, GroupTags.PUBLIC, isLast = false,
        )
        GroupSwitchRow(GroupListText.approval, GroupListText.approvalDetail, requiresApproval, onApproval, GroupTags.APPROVAL, isLast = true)
    }
    InlineNotice(GroupListText.notAttendance, NoticeKind.Info)
    InlineNotice(GroupListText.leagueNotice, NoticeKind.Info)
    notice?.let { InlineNotice(it, NoticeKind.Error) }
    Box(Modifier.fillMaxWidth()) {
        AingButton(GroupListText.createButton, onSubmit, Modifier.testTag(GroupTags.SUBMIT), size = AingButtonSize.Lg, fillsWidth = true,
            enabled = canSubmit, isBusy = isSubmitting)
        // 사진이 없으면 꺼진 단추 위를 누를 수 있게 덮는다 — 누르면 사진 칸이 흔들린다(서버를 부르지 않는다).
        if (photo != null && !photo.picked && !isSubmitting) GroupSubmitNudgeCover(onNudge, Modifier.matchParentSize())
    }
    if (photo != null && !canSubmit && !isSubmitting) GroupCreateHint()
}

@Composable
private fun GroupSwitchRow(title: String, detail: String, checked: Boolean, onChange: (Boolean) -> Unit, tag: String, isLast: Boolean) {
    val colors = AingTheme.colors
    GroupRow(dividerInset = if (isLast) null else AingDimens.cardPadding, minHeight = AingDimens.rowHeightTwoLine) {
        Column(Modifier.weight(1f).padding(vertical = 4.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = colors.label)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        Switch(checked = checked, onCheckedChange = onChange, modifier = Modifier.testTag(tag).semantics { contentDescription = title })
    }
}
