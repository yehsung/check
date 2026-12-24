// 계약: server-contract.md §3-3 team_status_board · team_person_ranking · §3-5 app_user_directory · list_blocks · report_target('profile') · block_user ·
//       결재 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로"(아이폰 · 안드로이드 같은 모양) · 시안 .claude/profile-1205/profile-draft.html 3절
//
// 〔다음 판 · 프로필 12-05 — 대표 "모바일에서 특히 그룹 목록에서 사람 클릭하면 아무것도 안뜨는게 이상해"〕 사람을 누르면 뜨는 프로필 시트.
// 위에서 아래로: ⋯(신고 · 차단 · 신고하고 차단 · 차단 해제) · 캐릭터 무대 · 얼굴 + 이름 + 꼬리표 · 상태메시지 · 근무 줄 · 세 칸(오늘 · 이번 주 · 이번 주 순위) ·
// 같이 있는 그룹 · [메시지 보내기](나면 [내 프로필 고치기]). 판정은 코어 [PersonProfileRules] 한 곳 — 이 파일은 재료를 모아 넘기고 그리기만 한다.
// 새 목적지(Dest) · 딥링크 없이 부르는 화면 안에서 띄우는 시트다(인계 1-1). 서버 함수는 이미 부르는 것만 쓴다(새 RPC 없음).
// 그릇은 순위 탭의 옛 사람 시트와 같다: ModalBottomSheet 하나 + ModalPresenceMark 한 번, 안에서 걸음(프로필 → 신고 · 신고하고 차단 · 차단 확인)을 바꾼다.
package com.yehsung.aingcheck.ui.screens.profile

import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.stores.groups.GroupLoadState
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.loadBlocks
import com.yehsung.aingcheck.core.stores.messages.reportOpensFeedbackInstead
import com.yehsung.aingcheck.core.stores.messages.reportSheetDidDisappear
import com.yehsung.aingcheck.core.stores.messages.unblock
import com.yehsung.aingcheck.core.stores.now.NowBoardAdapter
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.profile.PersonProfileActions
import com.yehsung.aingcheck.core.stores.profile.PersonProfileBlocks
import com.yehsung.aingcheck.core.stores.profile.PersonProfileContext
import com.yehsung.aingcheck.core.stores.profile.PersonProfileInput
import com.yehsung.aingcheck.core.stores.profile.PersonProfileLoad
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMainButton
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMenuItem
import com.yehsung.aingcheck.core.stores.profile.PersonProfileModel
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMyGroup
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileRankTile
import com.yehsung.aingcheck.core.stores.profile.PersonProfileRanking
import com.yehsung.aingcheck.core.stores.profile.PersonProfileRules
import com.yehsung.aingcheck.core.stores.profile.PersonProfileStage
import com.yehsung.aingcheck.core.stores.profile.PersonProfileTag
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.core.stores.profile.PersonProfileTiles
import com.yehsung.aingcheck.core.stores.profile.PersonProfileWork
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupReportSheet
import com.yehsung.aingcheck.ui.screens.groups.GroupRoleBadge
import com.yehsung.aingcheck.ui.screens.groups.GroupSuspendedTag
import com.yehsung.aingcheck.ui.screens.groups.rememberGroupStore
import com.yehsung.aingcheck.ui.screens.me.MeStageContent
import com.yehsung.aingcheck.ui.screens.me.MeStageDefaults
import com.yehsung.aingcheck.ui.screens.me.MeStageSpec
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.CenterChip
import com.yehsung.aingcheck.ui.screens.session.kit.FocusChip
import com.yehsung.aingcheck.ui.screens.session.kit.LocalAppUserCharacters
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.StatusDot
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.max

/**
 * 프로필 시트의 재료(폰 조립이 넣는다 — Windows 는 넣지 않는다: 입구 매개변수가 null 이면 누름이 없다).
 * [openConversation] = [메시지 보내기](자리마다 다르다 — 다른 탭은 메시지 탭을 뿌리부터, 메시지 탭 안 대화방은 그 위에 쌓기 · 인계 §4).
 * [openMyProfile] = [내 프로필 고치기](나 탭 '프로필' 화면). [stage] = 무대 칸(폰은 살아 있는 아잉이, 시험 · 데스크톱은 정지 초상).
 * [now] · [rankings] 는 이미 받아 둔 board · 순위를 다시 부르지 않으려고 읽는다(없어도 된다 — 따로 받는다). [teamChat] 은 대화방에서 연 차단의 길.
 */
class PersonProfileDeps(
    val messages: MessagesStore,
    val groups: GroupsStore,
    val openConversation: (String) -> Unit,
    val openMyProfile: () -> Unit,
    val stage: MeStageContent = MeStageDefaults.Static,
    val now: NowStore? = null,
    val rankings: RankingsStore? = null,
    val teamChat: TeamChatStore? = null,
) {
    /** 같은 재료에서 [메시지 보내기] 길만 바꾼 것(메시지 탭 안 대화방은 그 위에 대화를 쌓는다). */
    fun withConversation(open: (String) -> Unit): PersonProfileDeps =
        PersonProfileDeps(messages, groups, open, openMyProfile, stage, now, rankings, teamChat)
}

/**
 * 누가 어디서 열었나. [groupID] = 연 자리의 그룹(그룹원 화면 · 대화방 · 지금 탭 · 명단 · 순위 탭의 고른 그룹 — 1:1 머리는 null).
 * [name] · [avatarURL] · [character] = 연 자리가 이미 그린 값(board 를 받기 전 · 같은 그룹 아님일 때 쓴다).
 */
data class PersonProfileRequest(
    val userID: String,
    val name: String,
    val origin: PersonProfileOrigin,
    val groupID: String?,
    val avatarURL: String? = null,
    val character: String? = null,
)

object PersonProfileTags {
    const val SHEET = "person-profile"
    const val STAGE = "person-profile-stage"
    const val NAME = "person-profile-name"
    const val STATUS = "person-profile-status"
    const val WORK = "person-profile-work"
    const val TILES = "person-profile-tiles"
    const val TILE_TODAY = "person-profile-tile-today"
    const val TILE_WEEK = "person-profile-tile-week"
    const val TILE_RANK = "person-profile-tile-rank"
    const val GOAL_BAR = "person-profile-goal-bar"
    const val MY_HIDDEN = "person-profile-my-hidden"
    const val GROUPS = "person-profile-groups"
    fun group(teamID: String): String = "person-profile-group:$teamID"
    const val LOADING = "person-profile-loading"
    const val RETRY = "person-profile-retry"
    const val TAG_SUSPENDED = "person-profile-tag-suspended"
    const val TAG_BLOCKED = "person-profile-tag-blocked"
    const val MESSAGE = "person-profile-message"
    const val EDIT = "person-profile-edit"
    const val MENU = "person-profile-menu"
    fun menuItem(item: PersonProfileMenuItem): String = "person-profile-menu:${item.name}"
    const val NOTICE = "person-profile-notice"
    const val UNBLOCK_CONFIRM = "person-profile-unblock-confirm"
}

/** 큰 글자 기준(지금 탭 명단 `TeamRosterLayout.STACK_FONT_SCALE` 와 같은 1.3 — 인계 1-4). 이 이상이면 시트를 처음부터 펼치고 세 칸을 세로로 쌓는다. */
object PersonProfileLayout {
    const val STACK_FONT_SCALE: Float = 1.3f

    /** 이보다 낮은 창이면 반 높이 없이 처음부터 펼친다(검토 D — 태블릿 가로). */
    val SHORT_WINDOW = 560.dp

    /** 그룹원 화면이 든 명단이 이보다 오래됐으면 시트가 열릴 때 · 열려 있는 동안 다시 받는다(지금 탭의 60초 갱신과 같은 간격 — 검토 A-1). */
    const val BOARD_MAX_AGE_SECONDS: Double = 60.0

    /** 열려 있는 동안 다시 받기를 따져 보는 틱 간격(재검토 R-1 — 다시 그리기와 상관없이 1분에 한 번만). */
    const val BOARD_REFRESH_PERIOD_MS: Long = 60_000L

    /** 1분 틱 비교 여유(재검토 R-1 — 열 때 받은 직후의 첫 틱이 '60초 미만'으로 건너뛰어 2분마다가 되지 않게). */
    const val BOARD_REFRESH_SLACK_SECONDS: Double = 5.0
}

/** 시트 안의 걸음(프로필 → 신고 · 신고하고 차단 · 차단 확인). */
private enum class ProfileStep { Profile, Report, ReportAndBlock, Block }

/**
 * 프로필 시트 한 벌. 닫을 때 [onDone] 으로 연 화면에 세울 한 줄을 돌려준다(없으면 null — 인계 §4 알림 표). [members] = 그룹원 화면이 이미 든 명단
 * (그 그룹이 맥락이면 board 를 다시 부르지 않는다). [onLeave] = 1:1 머리에서 차단한 뒤 목록으로 나가기.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PersonProfileHost(
    deps: PersonProfileDeps,
    request: PersonProfileRequest,
    onDone: (String?) -> Unit,
    members: GroupMembersStore? = null,
    onLeave: () -> Unit = {},
) {
    val messages = deps.messages
    val userID = request.userID
    val scope = rememberCoroutineScope()
    var step by remember(userID) { mutableStateOf(ProfileStep.Profile) }
    var askUnblock by remember(userID) { mutableStateOf(false) }
    var unblockTapped by remember(userID) { mutableStateOf(false) }
    DisposableEffect(messages, userID) { onDispose { messages.reportSheetDidDisappear() } }
    val profile = rememberPersonProfileModel(deps, request, members)
    val model = profile.model
    // 그룹 문이 닫히면(되돌리는 날 · 정지) 시트를 닫는다 — 입구도 함께 사라진다.
    LaunchedEffect(model.opens) { if (!model.opens) onDone(null) }
    fun backToProfile() {
        messages.reportSheetDidDisappear()
        step = ProfileStep.Profile
    }
    val name = model.name
    val density = LocalDensity.current
    val largeText = density.fontScale >= PersonProfileLayout.STACK_FONT_SCALE
    // 낮은 창(태블릿 가로 등 — 높이 560dp 미만)은 반 높이가 너무 낮아 이름도 다 안 보인다. 처음부터 펼친다(검토 D).
    val shortWindow = with(density) { LocalWindowInfo.current.containerSize.height.toDp() } < PersonProfileLayout.SHORT_WINDOW
    // 반쯤 올라오고 끌어 올리면 다 채운다(아이폰 .medium/.large). 큰 글자 · 낮은 창이면 처음부터 펼친다(인계 1-1).
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = largeText || shortWindow)
    // 신고 · 신고하고 차단 · 차단 확인 걸음은 반 높이를 물려받지 않는다 — 확인 단추가 화면 밖으로 밀렸다(검토 A-2 · 360×800).
    // 내용이 화면 반보다 작으면 반 높이 자리가 없어 아무 일도 없다. 레이아웃이 새 걸음의 높이를 잰 뒤에 펼친다(한 프레임 기다림).
    // 창 높이가 560dp 를 넘나들면(접는 폰) 시트 상태가 새로 만들어진다 — 그때도 다시 펼치게 상태도 열쇠로 둔다(재검토 작은 것).
    LaunchedEffect(step, sheetState) {
        if (step != ProfileStep.Profile) {
            withFrameNanos { }
            sheetState.expand()
        }
    }
    ModalPresenceMark()
    ModalBottomSheet(
        onDismissRequest = { if (!messages.isSendingReport) onDone(null) },
        sheetState = sheetState,
        containerColor = AingTheme.colors.surface,
    ) {
        when (step) {
            ProfileStep.Profile -> PersonProfileContent(
                model = model,
                userID = userID,
                stage = deps.stage,
                fillsHeight = true,
                notice = if (unblockTapped) messages.blockedListNotice else null,
                onMessage = {
                    when (model.mainButton) {
                        PersonProfileMainButton.CloseOnly -> onDone(null)
                        else -> {
                            onDone(null)
                            deps.openConversation(userID)
                        }
                    }
                },
                onEdit = {
                    onDone(null)
                    deps.openMyProfile()
                },
                onMenu = { item ->
                    when (item) {
                        PersonProfileMenuItem.Report -> step = ProfileStep.Report
                        PersonProfileMenuItem.ReportAndBlock -> step = ProfileStep.ReportAndBlock
                        PersonProfileMenuItem.Block -> step = ProfileStep.Block
                        PersonProfileMenuItem.Unblock -> askUnblock = true
                    }
                },
                onRetry = profile.retry,
            )
            ProfileStep.Report, ProfileStep.ReportAndBlock -> {
                val andBlock = step == ProfileStep.ReportAndBlock
                GroupReportSheet(
                    title = GroupReportText.profileTitle(name),
                    isSending = messages.isSendingReport,
                    notice = messages.reportNotice,
                    andBlock = andBlock,
                    suspended = messages.reportOpensFeedbackInstead,
                    key = "profile:$userID:$andBlock",
                    onSubmit = { reason, detail ->
                        scope.launch { submitReport(deps, request, name, reason, detail, andBlock, onDone, onLeave) }
                    },
                    onClose = ::backToProfile,
                )
            }
            ProfileStep.Block -> MessagesBlockConfirmSheet(
                peerName = name,
                onConfirm = { block(deps, request, name, onDone, onLeave) },
                onClose = ::backToProfile,
            )
        }
    }
    if (askUnblock) {
        ConfirmSheet(
            title = BlockReportText.unblockConfirmTitle(name),
            message = BlockReportText.unblockConfirmMessage,
            confirmText = BlockReportText.unblockConfirm,
            onConfirm = {
                askUnblock = false
                unblockTapped = true
                messages.unblock(userID)
            },
            onDismiss = { askUnblock = false },
            destructive = false,
            cancelText = BlockReportText.blockCancel,
            confirmTag = PersonProfileTags.UNBLOCK_CONFIRM,
        )
    }
}

/** 신고 · 신고하고 차단 → 결과대로 닫기(판정은 코어 [PersonProfileActions] 한 곳 — 신고 ok 뒤에만 차단). */
private suspend fun submitReport(
    deps: PersonProfileDeps,
    request: PersonProfileRequest,
    name: String,
    reason: com.yehsung.aingcheck.core.wire.models.ContentReportReason,
    detail: String,
    andBlock: Boolean,
    onDone: (String?) -> Unit,
    onLeave: () -> Unit,
) {
    var close: PersonProfileActions.Close? = null
    ReportDrafts.sending("profile:${request.userID}:$andBlock") {
        close = PersonProfileActions.report(
            deps.messages, deps.teamChat, request.origin, request.groupID, request.userID, name, reason, detail, andBlock,
        )
        close != null
    }
    finish(close ?: return, onDone, onLeave)
}

/** 차단(확인 시트를 지난 뒤). */
private fun block(deps: PersonProfileDeps, request: PersonProfileRequest, name: String, onDone: (String?) -> Unit, onLeave: () -> Unit) {
    finish(PersonProfileActions.block(deps.messages, deps.teamChat, request.origin, request.groupID, request.userID, name), onDone, onLeave)
}

private fun finish(close: PersonProfileActions.Close, onDone: (String?) -> Unit, onLeave: () -> Unit) {
    onDone(close.line)
    if (close.leave) onLeave()
}

/** 판정 결과와 '다시 시도'(맥락 그룹 board 를 다시 받는다 — 그 board 를 든 스토어에 맞게). */
private class ProfileState(val model: PersonProfileModel, val retry: () -> Unit)

/**
 * 판정 재료를 모아 [PersonProfileRules.model] 을 돌린다(인계 §2 출처 순서).
 * - board: ① 그룹원 화면이 든 명단 ② 지금 탭이 받은 고른 그룹 board ③ 그 밖은 시트가 `team_status_board` 를 한 번 부른다.
 * - 순위: 순위 탭이 같은 그룹 이번 주를 읽어 두었으면 그 줄, 아니면 따로 한 번.
 * - 차단 목록: 시트가 설 때 `list_blocks` 를 한 번(이미 받았으면 안 부른다). 디렉터리: 지금 탭 명부 → 메시지 명부(없으면 한 번 받는다).
 */
@Composable
private fun rememberPersonProfileModel(deps: PersonProfileDeps, request: PersonProfileRequest, members: GroupMembersStore?): ProfileState {
    val messages = deps.messages
    val nowStore = deps.now
    val userID = request.userID
    val context = messages.context
    val gate by context.serverGate.stateFlow.collectAsState()
    val now = rememberNow(context.clock, everySeconds = 60)
    val myID = context.sessionStore.userID

    LaunchedEffect(messages, userID) { messages.loadBlocks() }

    // 디렉터리(같이 있는 그룹 · 1:1 머리의 맥락 그룹 · 숨김일 때 상태메시지).
    val nowDirectory = nowStore?.takeIf { it.hasLoadedDirectory }?.directory
    val directoryRow = nowDirectory?.firstOrNull { PersonProfileRules.sameID(it.userId, userID) }
    val messageEntry = if (nowDirectory == null && messages.directoryLoaded) messages.directory.firstOrNull { PersonProfileRules.sameID(it.userID, userID) } else null
    val directoryTeamIDs: Set<String>? = when {
        nowDirectory != null -> directoryRow?.teamIds.orEmpty().map { it.lowercase() }.toSet()
        messages.directoryLoaded -> messageEntry?.teamIDs.orEmpty().map { it.lowercase() }.toSet()
        else -> null
    }
    val inDirectory: Boolean? = when {
        nowDirectory != null -> directoryRow != null
        messages.directoryLoaded -> messageEntry != null
        else -> null
    }
    // 이 시트가 부른 받기의 실패만 센다(앞선 실패 깃발이 새 요청이 도는 동안 남아 '같은 그룹 아님'으로 접히지 않게 — 검토 B-6).
    var askedDirectory by remember(userID) { mutableStateOf(false) }
    LaunchedEffect(messages, userID) {
        if (nowStore?.hasLoadedDirectory != true) {
            askedDirectory = true
            messages.loadDirectory()
        }
    }
    val directoryFailed = askedDirectory && messages.directoryFailed && !messages.directoryLoading && directoryTeamIDs == null

    // 맥락 그룹 고르기 — board 를 받았는데 그 사람이 없던 그룹은 [absent] 에 모아 다시 고른다(대화방의 나간 사람 · 순위 탭의 지난 사람).
    var absent by remember(userID, request.groupID) { mutableStateOf(emptySet<String>()) }
    val groups = deps.groups
    val myGroups = groups.groups.map(PersonProfileMyGroup::of)
    val nowBoardGroup = nowStore?.boardGroupID
    val nowFetched = nowStore?.teamFetchedAt
    val nowHasPerson = nowFetched != null && nowStore?.teamMembers.orEmpty().any { PersonProfileRules.sameID(it.id, userID) }
    val profileContext = PersonProfileRules.context(
        opened = request.groupID,
        absent = absent,
        selectedGroupID = groups.selectedGroupID,
        myGroupIDs = myGroups.map { it.teamID },
        directoryTeamIDs = directoryTeamIDs,
        directoryFailed = directoryFailed,
        nowBoardGroupID = nowBoardGroup,
        nowBoardHasPerson = nowHasPerson,
    )
    val contextID = (profileContext as? PersonProfileContext.Group)?.teamID

    // board 출처.
    val fromMembers = members?.takeIf { contextID != null && PersonProfileRules.sameID(it.teamID, contextID) }
    val fromNow = nowStore?.takeIf { contextID != null && nowFetched != null && PersonProfileRules.sameID(nowBoardGroup, contextID) }
    val own: GroupMembersStore? = if (contextID != null && fromMembers == null && fromNow == null) {
        key(contextID) { rememberGroupStore(groups, contextID, ::GroupMembersStore) }
    } else null
    val store = fromMembers ?: own
    // 그룹원 화면은 명단을 들어올 때 한 번만 받는다 — 오래 켜 둔 명단을 그대로 늘려 보이면 끝낸 사람이 '근무 중 · N시간째'로 뜨고 오늘 값이 부푼다
    // (검토 A-1). 시트가 설 때 명단이 60초보다 오래됐으면 다시 받고, 그 첫 받기가 끝날 때까지는 받는 중으로 그린다(낡은 값을 한 번도 보이지 않게).
    // 열려 있는 동안은 1분마다 같은 기준으로 다시 받되 앞 값을 그대로 둔다(겹친 호출은 스토어가 하나로 모은다). 실패하면 끊김을 지금 시각으로 잰다.
    var refreshingOld by remember(store) { mutableStateOf(store != null && store.loadState == GroupLoadState.Loaded && store.isOlderThan(now, PersonProfileLayout.BOARD_MAX_AGE_SECONDS)) }
    LaunchedEffect(store) {
        val job = store?.takeIf { it.isOlderThan(now, PersonProfileLayout.BOARD_MAX_AGE_SECONDS) }?.load()
        job?.join()
        refreshingOld = false
    }
    // 〔재검토 R-1 · 세 기기 표준〕 주기 다시 받기는 이 시트의 1분 틱 번호에만 건다 — `now` 는 다시 그릴 때마다 새 시각이라 열쇠로 두면 받기 상태가
    // 바뀔 때마다(받는 중 ↔ 실패) 다시 돌아 서버를 쉬지 않고 불렀다. 그리고 **이미 받은 명단에만** 한다: 한 번도 못 받았거나 받기에 실패한
    // 명단(실패 모양 · 받은 뒤 실패해 끊김을 지금으로 재는 중)은 자동으로 다시 부르지 않고 [다시 시도]를 기다린다. 여유 5초 — 열 때 받은 직후
    // 첫 틱이 '60초 미만'으로 건너뛰어 2분마다가 되지 않게. 열 때(틱 0)는 위 효과가 맡는다.
    var refreshTick by remember(store) { mutableIntStateOf(0) }
    if (LocalScreenTicking.current) {
        LaunchedEffect(store) {
            while (true) {
                delay(PersonProfileLayout.BOARD_REFRESH_PERIOD_MS)
                refreshTick += 1
            }
        }
    }
    LaunchedEffect(store, refreshTick) {
        if (refreshTick == 0) return@LaunchedEffect
        store?.takeIf {
            it.loadState == GroupLoadState.Loaded && !it.failedSinceLoad &&
                it.isOlderThan(context.clock.now(), PersonProfileLayout.BOARD_MAX_AGE_SECONDS - PersonProfileLayout.BOARD_REFRESH_SLACK_SECONDS)
        }?.load()
    }
    val retry: () -> Unit = {
        messages.loadBlocks(force = true)
        when {
            profileContext is PersonProfileContext.Failed -> messages.loadDirectory(force = true)
            fromMembers != null -> fromMembers.load()
            own != null -> own.load()
            fromNow != null -> fromNow.refresh()
        }
    }
    var boardLoad = PersonProfileLoad.Loading
    var member: TeamMemberStatus? = null
    var fetchedAt: SwiftDate? = null
    var presenceAt: SwiftDate? = null
    when {
        store != null -> {
            boardLoad = when {
                refreshingOld -> PersonProfileLoad.Loading
                store.loadState == GroupLoadState.Loaded -> PersonProfileLoad.Loaded
                store.loadState == GroupLoadState.Failed -> PersonProfileLoad.Failed
                else -> PersonProfileLoad.Loading
            }
            fetchedAt = store.loadedAt
            presenceAt = store.presenceJudgedAt(now)
            val at = fetchedAt
            if (boardLoad == PersonProfileLoad.Loaded && at != null) {
                member = store.members.firstOrNull { PersonProfileRules.sameID(it.userId, userID) }?.let { NowBoardAdapter.member(it, at, myID) }
            } else if (boardLoad == PersonProfileLoad.Loaded) {
                boardLoad = PersonProfileLoad.Loading
            }
        }
        fromNow != null -> {
            boardLoad = PersonProfileLoad.Loaded
            fetchedAt = fromNow.teamFetchedAt
            presenceAt = fromNow.presenceJudgedAt(now)
            member = fromNow.teamMembers.firstOrNull { PersonProfileRules.sameID(it.id, userID) }
        }
    }
    LaunchedEffect(contextID, boardLoad, member == null) {
        if (contextID != null && boardLoad == PersonProfileLoad.Loaded && member == null) absent = absent + contextID.lowercase()
    }

    // 순위.
    val fromRankings = contextID?.let { PersonProfileRanking.fromRankings(deps.rankings, it) }
    val ranking = remember(context) { PersonProfileRanking(context) }
    LaunchedEffect(contextID, fromRankings == null) { if (contextID != null && fromRankings == null) ranking.load(contextID) }
    val (rankLoad, rankRows) = when {
        fromRankings != null -> PersonProfileLoad.Loaded to fromRankings
        contextID != null && PersonProfileRules.sameID(ranking.teamID, contextID) -> ranking.load to ranking.rows
        else -> PersonProfileLoad.Loading to emptyList()
    }

    val goalHours: Long? = when {
        contextID == null -> null
        nowStore != null && PersonProfileRules.sameID(nowBoardGroup, contextID) -> nowStore.goalHours.toLong()
        else -> myGroups.firstOrNull { PersonProfileRules.sameID(it.teamID, contextID) }?.weeklyGoalHours
    }
    val blocks = PersonProfileBlocks(
        loaded = messages.blocksLoaded,
        loading = messages.blocksLoading,
        failed = messages.blocksFailed,
        blockedIDs = messages.blockedPeople.map { it.userID }.toSet(),
        hiddenIDs = messages.hiddenBlockedPeerIDs,
    )
    val model = PersonProfileRules.model(
        PersonProfileInput(
            userID = userID,
            myUserID = myID,
            origin = request.origin,
            gateOpen = gate.groupsOpen,
            deleted = messages.isPeerDeleted(userID),
            fallbackName = request.name,
            fallbackAvatarURL = request.avatarURL,
            fallbackCharacter = request.character,
            context = profileContext,
            boardLoad = boardLoad,
            member = member,
            fetchedAt = fetchedAt,
            presenceAt = presenceAt,
            blocks = blocks,
            unblocking = messages.unblockingUserIDs.any { PersonProfileRules.sameID(it, userID) },
            rankLoad = rankLoad,
            rankRows = rankRows,
            goalHours = goalHours,
            myGroups = myGroups,
            directoryTeamIDs = directoryTeamIDs,
            inDirectory = inDirectory,
            focusedElsewhere = messages.isPeerFocused(userID),
            now = now,
        ),
    )
    return ProfileState(model, retry)
}

/** 무대 표정 · 발밑 빛(인계 1-2 #2): 근무 중 · 끊김만 빛, 쉬는 중은 웃는 얼굴(Plain) · 빛 없음, 그 밖은 표정 모름(null) · 빛 없음. */
internal fun stageSpec(characterID: String, stage: PersonProfileStage): MeStageSpec = when (stage) {
    PersonProfileStage.Working -> MeStageSpec(characterID, CharacterMood.Working, floor = true)
    PersonProfileStage.Lost -> MeStageSpec(characterID, CharacterMood.Lost, floor = true)
    PersonProfileStage.Resting -> MeStageSpec(characterID, CharacterMood.Plain, floor = false)
    PersonProfileStage.Quiet -> MeStageSpec(characterID, null, floor = false)
}

/**
 * 프로필 몸통(그리기만 — 스냅숏 시험이 [PersonProfileModel] 을 바로 넣어 찍는다). [fillsHeight] 면 시트 높이를 다 쓰고 큰 단추를 보이는 아래 끝에 붙인다
 * (반 높이에서도 [메시지 보내기]가 보이게 — Compose 시트의 반 높이는 시트를 줄이지 않고 아래로 내려 그린다).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PersonProfileContent(
    model: PersonProfileModel,
    userID: String,
    stage: MeStageContent,
    modifier: Modifier = Modifier,
    fillsHeight: Boolean = false,
    notice: String? = null,
    onMessage: () -> Unit = {},
    onEdit: () -> Unit = {},
    onMenu: (PersonProfileMenuItem) -> Unit = {},
    onRetry: () -> Unit = {},
) {
    val colors = AingTheme.colors
    val stacked = LocalDensity.current.fontScale >= PersonProfileLayout.STACK_FONT_SCALE
    val characters = LocalAppUserCharacters.current
    // 무대 캐릭터는 44dp 얼굴과 같은 판정(아이폰 규칙 · AppUserCharacters 불변식 — 모르는 사람을 아잉으로 단정하지 않는다, 검토 B-1):
    // 표가 아는 캐릭터 → 연 자리 · board 가 준 값 중 이 빌드가 그릴 수 있는 것. 둘 다 없으면 무대를 접는다(1:1 머리 · 같은 그룹 아님 · 받는 중).
    val characterID = characters.characterID(userID)
        ?: model.characterID?.trim()?.takeIf { it.isNotEmpty() && it in characters.knownIDs }
    Column(modifier.fillMaxWidth().then(if (fillsHeight) Modifier.fillMaxHeight() else Modifier).background(colors.surface).testTag(PersonProfileTags.SHEET)) {
        Column(
            Modifier.fillMaxWidth().then(if (fillsHeight) Modifier.weight(1f) else Modifier).verticalScroll(rememberScrollState())
                .padding(horizontal = AingDimens.sideMargin).padding(bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            // ⋯ 와 무대: ⋯ 는 오른쪽 위, 무대는 가운데(읽는 말에서 무대는 건너뛴다).
            if (characterID != null || model.menu.isNotEmpty()) {
                Box(Modifier.fillMaxWidth()) {
                    if (characterID != null) {
                        val spec = stageSpec(characterID, model.stage)
                        Box(
                            Modifier.align(Alignment.TopCenter).padding(top = 4.dp).size(spec.slotWidth, spec.slotHeight)
                                // 태그를 먼저 — clearAndSetSemantics 뒤의 태그는 함께 지워져 시험이 무대를 찾지 못했다.
                                .testTag(PersonProfileTags.STAGE).clearAndSetSemantics { },
                        ) { stage(spec, Modifier.size(spec.slotWidth, spec.slotHeight)) }
                    }
                    if (model.menu.isNotEmpty()) {
                        ProfileMenuButton(model.menu, model.menuEnabled, onMenu, Modifier.align(Alignment.TopEnd))
                    }
                }
            }
            ProfileHeader(model, userID, stacked)
            // 차단 해제 실패 줄은 빨강(설정 차단 목록 · 아이폰과 같다 — 검토 B-5).
            notice?.let { InlineNotice(it, NoticeKind.Error, Modifier.testTag(PersonProfileTags.NOTICE)) }
            model.statusMessage?.let { message ->
                Text(
                    message, style = MaterialTheme.typography.bodyMedium, color = colors.label,
                    modifier = Modifier.fillMaxWidth().background(colors.surface2, RoundedCornerShape(AingDimens.innerRadius)).padding(12.dp)
                        .semantics { contentDescription = "상태메시지 $message" }.testTag(PersonProfileTags.STATUS),
                )
            }
            if (model.loadingLine) LoadingRow(PersonProfileText.loading, Modifier.testTag(PersonProfileTags.LOADING))
            if (model.retryLine) {
                LoadFailureRow(PersonProfileText.failed, PersonProfileText.retry, modifier = Modifier.testTag(PersonProfileTags.RETRY), onRetry = onRetry)
            }
            model.workLine?.let { line -> WorkLine(line, model.work) }
            model.tiles?.let { tiles -> Tiles(tiles, model.contextGroupName, stacked) }
            model.myWorkHiddenLine?.let { line ->
                Text(
                    line, style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                    modifier = Modifier.fillMaxWidth().background(colors.surface2, RoundedCornerShape(AingDimens.innerRadius)).padding(12.dp)
                        .testTag(PersonProfileTags.MY_HIDDEN),
                )
            }
            if (model.sharedGroups.isNotEmpty()) {
                Column(Modifier.testTag(PersonProfileTags.GROUPS), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(PersonProfileText.sharedGroups, style = MaterialTheme.typography.labelMedium, color = colors.label2, modifier = Modifier.semantics { heading() })
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        model.sharedGroups.forEach { g ->
                            // 맥락 그룹(역할 · 근무 · 순위의 기준)을 맨 앞에 지금 모양으로, 나머지는 한 단계 낮춘다(아이폰과 같다).
                            AingChipLabel(
                                g.name,
                                if (g.isContext) colors.accent else colors.label2,
                                background = if (g.isContext) colors.accentTint else colors.surface2,
                                modifier = Modifier.testTag(PersonProfileTags.group(g.teamID)),
                                // 〔판 13 · 그룹 사진 #13〕 칩 글자 앞 18dp 표지(칩 글자가 그룹 이름 — 표지 말은 숨김).
                                leading = { GroupPhotoIcon(g.photoPath, g.name, 18.dp) },
                            )
                        }
                    }
                }
            }
        }
        val main: (@Composable () -> Unit)? = when (model.mainButton) {
            PersonProfileMainButton.None -> null
            PersonProfileMainButton.EditProfile -> {
                { AingButton(PersonProfileText.editProfile, onEdit, Modifier.testTag(PersonProfileTags.EDIT), size = AingButtonSize.Lg, fillsWidth = true) }
            }
            PersonProfileMainButton.Message, PersonProfileMainButton.CloseOnly -> {
                {
                    AingButton(
                        GroupReportText.sendMessage, onMessage, Modifier.testTag(PersonProfileTags.MESSAGE),
                        size = AingButtonSize.Lg, fillsWidth = true, enabled = model.mainEnabled, icon = AppIcon.ChatBubble,
                    )
                }
            }
        }
        if (main != null) {
            if (fillsHeight) PinnedToVisibleBottom { ButtonSlot(main) } else ButtonSlot(main)
        } else {
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
private fun ButtonSlot(content: @Composable () -> Unit) {
    // 아래 여백 24(인계 · 지금 사람 시트 · 아이폰과 같다 — 검토 D).
    Box(Modifier.fillMaxWidth().background(AingTheme.colors.surface).padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = AingDimens.space6)) { content() }
}

/**
 * 시트가 반 높이일 때 단추를 보이는 아래 끝으로 올린다. 자리(바깥 Box)는 그대로 두고 잰다 — 옮긴 안쪽을 재면 옮김이 다시 재기를 바꿔 흔들린다.
 * 옮김은 그리기 층(graphicsLayer)이라 누르는 자리도 함께 간다.
 * 반 높이에서는 단추 띠 아래(제스처 막대 자리)로 그 뒤 내용이 비친다 — 띠의 바탕을 화면 아래 끝까지 칠하고, 띠 위는 짧게 흐려 내용이 띠 밑으로
 * 들어가 보이게 한다(기기 12-05: '같이 있는 그룹' 글자가 단추 밑에 비쳤다). 다 펼쳐 옮김이 없으면 칠하지 않는다(지금 픽셀 그대로).
 */
@Composable
private fun PinnedToVisibleBottom(content: @Composable () -> Unit) {
    val windowHeight = LocalWindowInfo.current.containerSize.height
    val density = LocalDensity.current
    val navBottom = WindowInsets.navigationBars.getBottom(density)
    val fade = with(density) { 16.dp.toPx() }
    val surface = AingTheme.colors.surface
    var hidden by remember { mutableFloatStateOf(0f) }
    Box(
        Modifier.fillMaxWidth().onGloballyPositioned { c ->
            val bottom = c.positionInWindow().y + c.size.height
            // 열고 닫는 애니메이션 · 끌어내리는 동안 띠가 화면 바닥에 남지 않게 옮김을 창 반 높이로 막는다(반 높이 자리보다 더 옮길 일이 없다 — 검토 D).
            hidden = if (windowHeight <= 0) 0f else max(0f, bottom - (windowHeight - navBottom)).coerceIn(0f, windowHeight / 2f)
        },
    ) {
        Box(
            Modifier.fillMaxWidth()
                .graphicsLayer { translationY = -hidden }
                .drawBehind {
                    if (hidden > 0f) {
                        drawRect(surface, topLeft = Offset.Zero, size = Size(size.width, size.height + navBottom + hidden))
                        drawRect(
                            Brush.verticalGradient(listOf(surface.copy(alpha = 0f), surface), startY = -fade, endY = 0f),
                            topLeft = Offset(0f, -fade), size = Size(size.width, fade),
                        )
                    }
                },
        ) { content() }
    }
}

/** 얼굴 + 이름 + 꼬리표(역할 · 센터 · 집중 · 정지 · 차단). 큰 글자면 이름이 줄을 꺾는다. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ProfileHeader(model: PersonProfileModel, userID: String, stacked: Boolean) {
    val colors = AingTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.clearAndSetSemantics { }) {
            PersonAvatar(model.name, userID, model.avatarURL, 44.dp, characterHint = model.characterID)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                model.name, style = MaterialTheme.typography.titleLarge, color = colors.label,
                maxLines = if (stacked) Int.MAX_VALUE else 2,
                modifier = Modifier.semantics { heading() }.testTag(PersonProfileTags.NAME),
            )
            val center = CenterLabel.display(model.center)
            // 보통 그룹원은 역할 칩을 그리지 않는다 — 빈 꼬리표 줄 때문에 이름이 뜨지 않게 보이는 칩이 있을 때만 줄을 둔다(검토 D).
            val hasChips = (model.role != null && GroupRole.resolve(model.role) != GroupRole.member) || center != null || model.focused || model.tag != null
            if (hasChips) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    GroupRoleBadge(model.role)
                    center?.let { CenterChip(it) }
                    if (model.focused) FocusChip(MessagesFocusText.conversationChip)
                    when (model.tag) {
                        PersonProfileTag.Suspended -> GroupSuspendedTag(Modifier.testTag(PersonProfileTags.TAG_SUSPENDED))
                        PersonProfileTag.Blocked -> AingChipLabel(BlockReportText.blockedListTitle, colors.label2, modifier = Modifier.testTag(PersonProfileTags.TAG_BLOCKED))
                        null -> Unit
                    }
                }
            }
        }
    }
}

/** 근무 줄: 점 + 글자(근무 중 초록 · 끊김 앰버 · 쉬는 중 회색). */
@Composable
private fun WorkLine(line: String, work: PersonProfileWork?) {
    val colors = AingTheme.colors
    val (status, tint) = when (work) {
        PersonProfileWork.Working -> PresenceStatus.working to colors.working
        PersonProfileWork.Stale -> PresenceStatus.pending to colors.pending
        else -> PresenceStatus.off to colors.label2
    }
    Row(
        Modifier.semantics(mergeDescendants = true) { }.testTag(PersonProfileTags.WORK),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        StatusDot(status, 8.dp)
        // 시안 700 · 아이폰 semibold — labelLarge(15 SemiBold)(검토 B-4).
        Text(line, style = MaterialTheme.typography.labelLarge, color = tint)
    }
}

/**
 * 세 칸(순위를 모르면 두 칸 — 폭을 반씩). 큰 글자면 세로로 쌓고 칸 안에서 이름은 왼쪽 · 값은 오른쪽.
 * 〔재검토 R-2〕 쌓을지는 글자 크기([fontStacked])만이 아니라 **값이 칸에 실제로 드는지**로도 정한다 — 한 줄 값이 넘치면(360dp 폭 · 글자 1.1~1.29,
 * 320dp 폭, 한 주 100시간 넘김 등) 끝 '분'이 잘렸다. 한 번 넘치면 이 창 폭 · 글자 크기 동안 쌓아 둔다(쌓으면 칸이 넓어져 다시 넘치지 않으니 오가지 않는다).
 * 고유 높이를 재는 `IntrinsicSize.Min` 줄이라 `BoxWithConstraints`(SubcomposeLayout)로 재지 않고 값 Text 의 그린 결과로 안다.
 */
@Composable
private fun Tiles(tiles: PersonProfileTiles, groupName: String?, fontStacked: Boolean) {
    val windowWidth = LocalWindowInfo.current.containerSize.width
    var overflowed by remember(windowWidth, LocalDensity.current.fontScale) { mutableStateOf(false) }
    val stacked = fontStacked || overflowed
    val onOverflow: (() -> Unit)? = if (stacked) null else ({ overflowed = true })
    val today: @Composable (Modifier) -> Unit = { m ->
        Tile(PersonProfileText.today, NowTextFormat.duration(tiles.todaySeconds), PersonProfileText.todayAccessibility(tiles.todaySeconds), stacked, m.testTag(PersonProfileTags.TILE_TODAY), onOverflow = onOverflow)
    }
    val week: @Composable (Modifier) -> Unit = { m ->
        Tile(PersonProfileText.week, NowTextFormat.duration(tiles.weekSeconds), PersonProfileText.weekAccessibility(tiles.weekSeconds), stacked, m.testTag(PersonProfileTags.TILE_WEEK), onOverflow = onOverflow) {
            tiles.goalProgress?.let { progress ->
                GoalBar(progress, if (tiles.goalReached) AingTheme.colors.workingDot else AingTheme.colors.accent)
            }
        }
    }
    val rank: (@Composable (Modifier) -> Unit)? = tiles.rank?.let { r ->
        { m ->
            when (r) {
                PersonProfileRankTile.Loading -> Tile(PersonProfileText.rank, null, PersonProfileText.rank, stacked, m.testTag(PersonProfileTags.TILE_RANK))
                is PersonProfileRankTile.Shown -> Tile(
                    PersonProfileText.rank, PersonProfileText.rankValue(r.rank),
                    PersonProfileText.rankAccessibility(groupName, r.rank, r.count), stacked, m.testTag(PersonProfileTags.TILE_RANK),
                    sub = PersonProfileText.rankOf(r.count), onOverflow = onOverflow,
                )
            }
        }
    }
    if (stacked) {
        Column(Modifier.fillMaxWidth().testTag(PersonProfileTags.TILES), verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            today(Modifier.fillMaxWidth())
            week(Modifier.fillMaxWidth())
            rank?.invoke(Modifier.fillMaxWidth())
        }
    } else {
        // 세 칸은 같은 높이에 값을 한 줄로(시안 · 아이폰 — 검토 B-2). 값이 한 줄 Text 라 고유 높이가 바로 재여 IntrinsicSize 로 맞춘다.
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).testTag(PersonProfileTags.TILES), horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            today(Modifier.weight(1f).fillMaxHeight())
            week(Modifier.weight(1f).fillMaxHeight())
            rank?.invoke(Modifier.weight(1f).fillMaxHeight())
        }
    }
}

/** 칸 하나: 위 이름(labelMedium label2) · 값(labelLarge 고정폭 숫자 label) · [sub](작은 글자) · [extra](목표 막대). 읽는 말은 칸마다 한 덩이. [value] 가 null 이면 받는 중. */
@Composable
private fun Tile(
    title: String,
    value: String?,
    spoken: String,
    stacked: Boolean,
    modifier: Modifier,
    sub: String? = null,
    onOverflow: (() -> Unit)? = null,
    extra: (@Composable () -> Unit)? = null,
) {
    val colors = AingTheme.colors
    Column(
        modifier.background(colors.surface2, RoundedCornerShape(AingDimens.tileRadius)).padding(AingDimens.space2)
            .clearAndSetSemantics { contentDescription = spoken },
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (stacked) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, style = MaterialTheme.typography.labelMedium, color = colors.label2, modifier = Modifier.weight(1f))
                TileValue(value, sub, alignEnd = true)
            }
        } else {
            Text(title, style = MaterialTheme.typography.labelMedium, color = colors.label2)
            TileValue(value, sub, onOverflow = onOverflow)
        }
        extra?.invoke()
    }
}

/**
 * 값(labelLarge 15 SemiBold · 고정폭 숫자) + 작은 글자. 값은 한 줄이다(검토 B-2, 인계 1-2 #6 titleMedium 을 바꿈). 칸에 다 들지 않으면 [onOverflow] 로
 * 알려 세 칸을 세로로 쌓게 한다(재검토 R-2 — 360dp · 글자 1.0 에서는 '15시간 33분'이 들지만 1.15 · 320dp 폭에서는 넘쳤다).
 * 큰 글자로 세로로 쌓을 때는 칸 오른쪽 끝에 붙인다([alignEnd] — 검토 D).
 */
@Composable
private fun TileValue(value: String?, sub: String?, alignEnd: Boolean = false, onOverflow: (() -> Unit)? = null) {
    val colors = AingTheme.colors
    if (value == null) {
        CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
        return
    }
    Column(horizontalAlignment = if (alignEnd) Alignment.End else Alignment.Start) {
        Text(
            value, style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1, softWrap = false,
            onTextLayout = { layout -> if (layout.hasVisualOverflow) onOverflow?.invoke() },
        )
        sub?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = colors.label2) }
    }
}

/** 4dp 목표 막대(빈 트랙 fill · 채움 캡슐 — 지금 탭 막대와 같은 꼴, 공용 ui 에 작은 것 하나). */
@Composable
private fun GoalBar(fraction: Double, fill: Color) {
    val clamped = fraction.coerceIn(0.0, 1.0).toFloat()
    Box(Modifier.fillMaxWidth().height(4.dp).background(AingTheme.colors.fill, CircleShape).testTag(PersonProfileTags.GOAL_BAR)) {
        if (clamped > 0f) Box(Modifier.widthIn(min = 4.dp).fillMaxHeight().fillMaxWidth(clamped).background(fill, CircleShape))
    }
}

/**
 * ⋯ 단추: 44dp 누름 칸 안에 30dp 원(fill 바탕) · label2 기호(꺼짐은 label3), 눌림 자국도 원(시안 · 아이폰 — 검토 B-3).
 * 대화 머리 · 오목 서랍이 같이 쓰는 `ReportBlockMenuButton` 은 건드리지 않는다.
 */
@Composable
private fun ProfileMenuButton(items: List<PersonProfileMenuItem>, enabled: Boolean, onPick: (PersonProfileMenuItem) -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    var expanded by remember { mutableStateOf(false) }
    Box(modifier) {
        Box(
            Modifier.size(AingDimens.minimumTarget)
                .clip(CircleShape)
                .clickable(enabled = enabled, role = Role.Button) { expanded = true }
                .semantics { contentDescription = BlockReportText.menuAccessibilityLabel }
                .testTag(PersonProfileTags.MENU),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(MENU_CIRCLE).clip(CircleShape).background(colors.fill), contentAlignment = Alignment.Center) {
                AingIcon(sf("ellipsis", AppIcon.MoreHoriz), null, size = 18.dp, tint = if (enabled) colors.label2 else colors.label3)
            }
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            items.forEach { item ->
                val (label, icon, danger) = when (item) {
                    PersonProfileMenuItem.Report -> Triple(GroupReportText.report, sf("exclamationmark.bubble", AppIcon.Feedback), false)
                    PersonProfileMenuItem.Block -> Triple(GroupReportText.block, sf("nosign", AppIcon.Block), true)
                    PersonProfileMenuItem.ReportAndBlock -> Triple(GroupReportText.reportAndBlock, sf("nosign", AppIcon.Block), true)
                    PersonProfileMenuItem.Unblock -> Triple(BlockReportText.unblockAction, sf("nosign", AppIcon.Block), false)
                }
                val tint = if (danger) colors.danger else colors.label
                DropdownMenuItem(
                    text = { Text(label, color = tint) },
                    leadingIcon = { AingIcon(icon, null, size = 20.dp, tint = tint) },
                    onClick = { expanded = false; onPick(item) },
                    modifier = Modifier.testTag(PersonProfileTags.menuItem(item)),
                )
            }
        }
    }
}

/** ⋯ 원 지름(시안 30pt). */
private val MENU_CIRCLE = 30.dp

/** 시간 글자 한 곳("5시간 40분" · "48분"). */
private object NowTextFormat {
    fun duration(seconds: Int): String = com.yehsung.aingcheck.core.stores.now.NowFormat.hoursMinutesText(seconds)
}

/** 입구 줄 · 얼굴에 거는 누름(읽는 말 끝 누름 이름은 '프로필 보기'). [onOpen] 이 null 이면 아무것도 걸지 않는다(Windows · 게이트 꺼짐). */
fun Modifier.opensProfile(onOpen: (() -> Unit)?): Modifier =
    if (onOpen == null) this else this.clickable(role = Role.Button, onClickLabel = PersonProfileText.openHint, onClick = onOpen)

/** 열 수 있나(재료가 있고 · 그룹 문이 열렸고 · 탈퇴가 아니고 · id 가 있을 때). 입구가 누름을 달지 정한다. */
fun PersonProfileDeps?.canOpen(userID: String?, gateOpen: Boolean): Boolean =
    this != null && PersonProfileRules.opens(gateOpen, userID != null && messages.isPeerDeleted(userID), userID)
