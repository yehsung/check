// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 3bd04bd (NowTab · NowStatusSection · NowWorkControlRow · NowStatusCard · NowWorkingSection · NowWorkingRow)
// 원본: Sources/CheckMobileKit/Components/InsetGroup.swift @ 3bd04bd (ProgressBar — 막대)
// 원본: Sources/CheckMobileKit/Now/NowTab.swift:426 @ 1ca907fa (timerLine) — 〔B2〕 연속 근무 칩(:568)은 나 탭으로 옮겨 여기 없다
// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 23b91326 (NowSectionHeader · NowTeamRosterLink · NowWorkingSection · NowWorkingGroup — [전체 보기] 입구)
//
// 지금 탭(SPEC-ios §3.2 · 재디자인 B 01·02): 큰 제목 + 부제(날짜 · 팀) · 내 상태 카드(착용 캐릭터 초상 · 큰 타이머 · 이번 주 막대) ·
// [근무 시작/종료] · 오늘 할 일 · 지금 근무 중(우리 팀 경과 / 다른 팀 말 걸기). 무소속이면 팀 합류 카드가 그 자리에 선다.
//
// 근무 시작·종료·생존 신호는 폰 근무 갈래(W2-f NowStorePhoneWork) 몫이다 — 이 화면은 [NowWorkActions] 문으로만 부른다. 그 문이 없는
// 조립(W2-f 병합 전)에서는 버튼 줄을 그리지 않고 "근무 시작과 종료는 맥 앱에서 해요" 를 말한다(서버에 폰 근무 함수가 없을 때와 같은 모양).
// 시각은 스토어 시계에서만 읽는다(1초 · 1분 다시 그리기는 rememberNow).
//
// 집중(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" — iOS 1.0.17 1776440d NowWorkingSection · NowWorkingGroup · NowWorkingRow 의 짝):
// 근무 중 줄(우리 팀 · 다른 팀)의 이름 뒤 '집중' 칩. 출처는 NowStore.focusedPeerIDs(= 메시지 스토어 집합 그대로 — 폰 조립이 잇는다) 하나다.
//
// 〔다음 판 · 프로필 12-05〕 근무 중 **같은 그룹 줄**(isTeammate)을 누르면 프로필 시트(폰 조립이 [personProfile] 을 넣고 그룹 문이 열렸을 때만).
// 다른 그룹 줄은 지금처럼 말풍선만. 누르는 줄은 한 덩이로 읽힌다(명단 줄 · 아이폰 Button 줄과 같다). 시트가 돌려준 한 줄은 근무 중 절 위에 선다.
//
// 〔판 10 · WP-06〕 B안(layout-B.md): 그룹 화면 문이 열리면 제목 아래 칩 줄(그룹 고르기 — 순위 탭과 함께) · 내 카드 아래 고른 그룹 카드(또는 개인 안내
// 카드 — NowGroupPicker.kt · 〔다음 판〕 칩 줄 대신 카드 이름 팝업). group 모드의 내 카드는 `my_work_state`(개인은 목표 없는 카드), 무소속 합류 카드는 legacy 에서만 — group 은 개인도 근무를
// 연다(짝 게이트: PhoneWorkController.showsWorkControl · clockIn 과 이 화면의 갈래 · 단추 enabled). 문이 닫혀 있으면 판 9 모습 그대로다.
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.animation.fadeOut
import androidx.compose.animation.fadeIn
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.expandVertically
import androidx.compose.animation.AnimatedVisibility
import com.yehsung.aingcheck.core.stores.now.NowSavedArea
import com.yehsung.aingcheck.core.session.SessionPhase
import kotlin.math.roundToInt
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.layout.imePadding
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import com.yehsung.aingcheck.ui.components.kit.SectionHeader as KitSectionHeader
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.horizontalScroll
import com.yehsung.aingcheck.android.nav.LocalShellContentBottom
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.ui.screens.profile.opensProfile
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.MobileRelativeTime
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.stores.now.NowFormat
import com.yehsung.aingcheck.core.stores.now.NowLoadState
import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.stores.now.NowWorkingPerson
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.AingPullRefresh
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.CharacterPortrait
import com.yehsung.aingcheck.ui.screens.messages.MessagesFocusModeButton
import com.yehsung.aingcheck.ui.screens.now.AppNoticeCardView
import com.yehsung.aingcheck.ui.screens.now.NowWorkingFacesLayout
import com.yehsung.aingcheck.ui.screens.session.CreatedTeamCard
import com.yehsung.aingcheck.ui.screens.session.kit.rememberPortrait
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.PersonName
import com.yehsung.aingcheck.ui.screens.session.kit.personFocusChip
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.SectionHeader
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.components.kit.AingCard
import com.yehsung.aingcheck.ui.components.kit.CharacterStageCard
import com.yehsung.aingcheck.ui.components.kit.ProgressBar
import com.yehsung.aingcheck.ui.components.kit.StagePlacement
import com.yehsung.aingcheck.ui.components.kit.StageSlotGeometry
import com.yehsung.aingcheck.ui.components.kit.WorkingLabel
import com.yehsung.aingcheck.ui.components.kit.AingButton as KitButton
import com.yehsung.aingcheck.ui.screens.me.MeStageContent
import com.yehsung.aingcheck.ui.screens.me.MeStageDefaults
import com.yehsung.aingcheck.ui.screens.me.MeStageSpec
import com.yehsung.aingcheck.ui.theme.AingMotion
import com.yehsung.aingcheck.ui.theme.AingType
import kotlinx.coroutines.launch

/**
 * 폰 근무 시작·종료 문(W2-f `NowStorePhoneWork` 가 구현 — Swift `NowStorePhoneWork.swift` 의 화면 값과 두 동작).
 * 조립이 넘긴다. 이 화면은 판정을 다시 적지 않는다(버튼을 그릴지 · 근무 중인지 · 출처는 저쪽 계산).
 */
interface NowWorkActions {
    /** 버튼 줄을 그릴지(소속 · 팀 상태 · 서버 함수). */
    val showsWorkControl: Boolean

    /** 무소속이라 꺼진 버튼 + 이유를 그릴지(서버에 함수가 있을 때만). */
    val showsDisabledWorkControlForNoTeam: Boolean

    /** 지금 근무 중인가(카드와 같은 값). */
    val isMyWorkOpen: Boolean

    /** 내 열린 근무의 출처(버튼 아래 안내 · 종료 확인 문구). */
    val myWorkOrigin: NowWorkOrigin

    /** 알림 권한이 거절됐다(폰이 연 근무면 "확인 알림 없이 끝날 수 있어요" 경고). 알림 문은 W2-f · 셸 몫. */
    val isPushDenied: Boolean

    /** 〔판 16 · 24번〕 '근무 확인' 알림 종류만 꺼졌다(같은 경고 자리 — 새 줄 없음). */
    val isWorkCheckOff: Boolean get() = false

    /** 〔판 16 · 2번〕 '아직 근무 중' 답을 끝내 못 보냈다(같은 경고 자리). */
    val isCheckUnsent: Boolean get() = false

    suspend fun clockIn()

    suspend fun clockOut()
}

/** 지금 탭 시험 표식. */
object NowTags {
    const val SCREEN = "now-screen"
    const val STATUS_CARD = "now-status-card"
    const val TIMER = "now-timer"
    const val STREAK_CHIP = "now-streak-chip"
    const val WORK_START = "now-work-start"
    const val WORK_STOP = "now-work-stop"
    /** 〔B4〕 근무 단추 아래 안내 한 줄(최대 하나). */
    const val WORK_NOTICE = "now-work-notice"
    const val EDIT_GOAL = "now-edit-goal"
    /** 〔판 10〕 목표 없는 카드의 이번 주 줄. */
    const val WEEK_NO_GOAL = "now-week-no-goal"
    const val TODO_FIELD = "now-todo-field"
    const val TODO_ADD = "now-todo-add"
    fun todoRow(id: String): String = "now-todo-$id"
    fun todoCheck(id: String): String = "now-todo-check-$id"
    const val TODO_UNDO = "now-todo-undo"
    fun workingRow(id: String): String = "now-working-$id"
    fun talk(id: String): String = "now-talk-$id"
    /** 〔B1〕 지금 근무 중 얼굴 줄 카드. 얼굴 칸은 [workingRow]. */
    const val WORKING_FACES = "now-working-faces"
    const val TEAM_JOIN = "now-team-join"
    const val TEAM_ROSTER_ENTRY = "now-team-roster-entry"
    const val CREATED_TEAM_CARD = "now-created-team"
    const val CREATED_TEAM_CONFIRM = "now-created-team-confirm"
    const val GOAL_SHEET = "now-goal-sheet"
    const val GOAL_SAVE = "now-goal-save"
    const val UPDATE_NOTICE = "now-update-notice"
    const val UPDATE_OPEN = "now-update-open"
    const val UPDATE_DISMISS = "now-update-dismiss"
}

/**
 * 지금 탭 화면. [work] 는 폰 근무 문(없으면 버튼 줄 없음). [characterID] 는 내 착용 캐릭터(나 탭이 아는 값 — 모르면 아잉).
 * [onTalk] 는 다른 팀 사람에게 말 걸기(메시지 탭 대화 열기 — 조립이 AingRoute.Message 로 연다). [onEditGoal] 은 주간 목표 시트를 연다.
 * [onOpenUpdate] 는 새 버전 안내의 [업데이트] — Play 상세(조립이 AppLinks 의 주소로 연다).
 * 〔판 10 · 합친 뒤〕 [groups] = 그룹 한 줄 알림(`GroupsStore.notice` — 칩 아래) · [teamChat] = 카드 [대화방 n](WP-12 입구 단추)과 칩 안 읽은 수.
 * 둘 다 앱 조립(AppScreens)이 넘긴다 — 없으면 그 줄 · 단추가 없다.
 * 〔판 10 · WP-17 검토〕 [focus] = 제목 오른쪽 위 [집중] 단추의 주인(메시지 스토어 — layout-B '오른쪽 위 [집중] 단추'). 없으면(시험 · 다른 조립) 단추가 없다.
 */
@Composable
fun NowScreen(
    store: NowStore,
    work: NowWorkActions?,
    characterID: String?,
    onTalk: (String) -> Unit,
    onEditGoal: () -> Unit,
    onOpenUpdate: () -> Unit,
    modifier: Modifier = Modifier,
    onOpenTeamRoster: () -> Unit = {},
    groupNav: NowGroupNav = NowGroupNav.None,
    groups: GroupsStore? = null,
    teamChat: TeamChatStore? = null,
    focus: MessagesStore? = null,
    personProfile: PersonProfileDeps? = null,
    /** 〔새 디자인 2단계 · C18〕 내 카드 위 무대 캐릭터 자리(기본 정지 초상 — 앱 조립은 살아 있는 아잉 AingStage 를 넣는다). */
    stage: MeStageContent = MeStageDefaults.Static,
) {
    val colors = AingTheme.colors
    LaunchedEffect(store) { store.tabDidAppear() }
    var profileFor by remember { mutableStateOf<PersonProfileRequest?>(null) }
    var profileNotice by remember { mutableStateOf<String?>(null) }
    // 최신 빌드는 실행 때 한 번 오는 Flow 값이라 구독해 둔다 — 그 한 번에 이 줄이 다시 판정된다.
    val latestBuild by store.context.sessionStore.latestBuildFlow.collectAsState()
    // 〔판 22〕 켜는 동안(실행 확인 · 열쇠 새로 받기)에는 마지막에 본 값으로 자리를 잡는다 — 단계가 바뀌면 다시 판정한다.
    val sessionPhase by store.context.sessionStore.phaseFlow.collectAsState()
    // 〔판 10〕 서버 문(켜는 날 · 되돌리는 날에 바뀐다)과 내 소속(칩 · 카드)을 구독한다 — 바뀌면 이 화면이 다시 판정된다.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    val groupsOpen = gate.groupsOpen
    val now = rememberNow(store.context.clock, everySeconds = 1)
    // 〔새 디자인 2단계 · C13〕 목록이 떠 있는 탭 막대 뒤로 지나간다 — 끝 여백 = 막대 자리 + 24(셸이 준다 · 막대가 없으면 24). 되돌리기 토스트는 막대 위.
    val contentBottom = LocalShellContentBottom.current
    val scroll = rememberScrollState()
    val keyboardScope = rememberCoroutineScope()
    var todoTop by remember { mutableFloatStateOf(0f) }
    var viewport by remember { mutableIntStateOf(0) }
    Box(modifier.fillMaxSize().background(colors.background).testTag(NowTags.SCREEN), contentAlignment = Alignment.TopCenter) {
        // 〔판 13 · B04〕 아이폰 NowTab `.refreshable { groups.needs(.groups); await store.refreshNow() }` — 내 그룹 · 근무 현황 · 할 일.
        // 스크롤 칸이 높이를 다 써서 내용이 짧아도 어디서든 당겨진다.
        AingPullRefresh({
            val groupsRead = groups?.takeIf { it.isOpen }?.refresh()
            store.refreshNow()
            groupsRead?.join()
        }, Modifier.fillMaxSize().imePadding().onSizeChanged { viewport = it.height }) { Column(Modifier.widthIn(max = READABLE_WIDTH).fillMaxSize().verticalScroll(scroll).padding(bottom = contentBottom)) {
            // 〔새 디자인 2단계 · SCREENS §2〕 맨 위 안내(그룹 한 줄 알림 · 운영 공지 · 새 버전 · 경고 · 초대 링크 · 방금 만든 팀)는 날짜 줄 **위**에 선다 —
            // 내 카드 위 무대 캐릭터가 카드 위 88 까지 올라와(머리 칸 62 + 여백 30 = 92) 그 사이에 줄이 끼면 캐릭터가 줄을 가린다.
            Column {
                if (groupsOpen) {
                    // 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 맨 위 그룹 칩 줄은 없다 — 그룹은 아래 그룹 카드의 이름(▾) 팝업으로 고른다.
                    // 〔판 10〕 그룹 한 줄 알림(나가게 됐어요 · 나왔어요 · 해산했어요 — WP-03 · WP-08 이 GroupsStore.postNotice 로 남긴다).
                    groups?.let { NowGroupNoticeRow(it, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) }
                }
                // 〔판 10 · WP-17〕 운영자 공지 한 장(두 모드 — A-09). 그룹 대상 공지는 내 그룹을 안 뒤에만(소속 고리를 구독해 다시 판정).
                // 〔판 22〕 서버가 답할 때까지는 마지막에 보이던 공지가 자리를 지킨다(안 눌린다). 이번에 새로 생긴 줄은 부드럽게 끼운다.
                NowTopSlot(store.noticeLook(profile?.takeIf { it.groupsLoaded }?.groups?.mapTo(HashSet()) { it.teamId })) { look ->
                    AppNoticeCardView(
                        look.card, onDismiss = { store.appNotice?.dismiss(look.card.id) },
                        Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).nowNotYet(!look.isLive, "${look.card.title}, ${look.card.body}"),
                    )
                }
                val showsUpdate = (latestBuild != null || sessionPhase == SessionPhase.Launching) && store.showsUpdateNoticeSlot
                NowTopSlot(Unit.takeIf { showsUpdate }) {
                    NowUpdateNoticeRow(onOpenUpdate, store::dismissUpdateNotice, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp))
                }
                store.notice?.let { InlineNotice(it, NoticeKind.Warning, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) }
                // 〔판 10 · WP-13〕 문이 닫힌 동안 받은 초대 링크(팀이 있을 때) — '곧 열려요' 한 줄(A-30). 무소속이면 아래 합류 카드에 코드가 채워진다.
                store.inviteLinkNotice?.let { InlineNotice(it, NoticeKind.Info, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) }
                store.createdTeamCode?.let { code -> CreatedTeamSection(code, onConfirm = store::dismissCreatedTeamCode) }
            }
            // 〔새 디자인 2단계 · C11 지금 탭 꼴〕 큰 제목 '지금' 없음(대표 12-07) — 머리 칸 62 안에 날짜 한 줄(15/600 label2 · x = 20 · 위 12).
            // 〔판 10 · 판 13〕 그룹 화면 문이 열리면 그룹 이름은 카드가 말한다 — 날짜만(legacy 는 지금처럼 날짜 · 팀).
            val subtitleTeam = if (groupsOpen) null else store.membership?.teamName
            NowDateHeader(NowText.expandedSubtitle(NowFormat.longDate(now), subtitleTeam))
            StatusSection(store, work, characterID, now, onEditGoal, groupsOpen, focus, stage)
            // 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 카드 자리는 서버가 소속을 답하기 전부터 있다 — 마지막 값(또는 자리만)으로 서고, 답이 오면 같은 자리에서 새 값으로 바뀐다.
            if (!(groupsOpen && profile?.groupsLoaded == true)) {
                val cardModifier = Modifier.padding(start = AingDimens.sideMargin, end = AingDimens.sideMargin, top = 12.dp)
                when (val saved = store.savedArea(now)) {
                    is NowSavedArea.Group -> NowSavedGroupCard(saved.look, cardModifier)
                    is NowSavedArea.Solo -> NowPersonalGuideCard(
                        NowGroupNav.None, cardModifier.nowNotYet(true, NowText.personalGuideTitle), pendingJoin = saved.solo.pendingLine,
                    )
                    null -> Unit
                }
            } else {
                val selected = profile?.selectedGroup
                val cardModifier = Modifier.padding(start = AingDimens.sideMargin, end = AingDimens.sideMargin, top = 12.dp)
                // 〔판 10〕 정지(WP-04)면 [초대] · 개인 카드 단추를 숨긴다 — 그룹 현황 · 대화방 읽기는 그대로(보내기는 방이 끈다).
                if (selected != null) {
                    NowGroupCard(
                        store, selected, groupNav, cardModifier, now = now, teamChat = teamChat, entriesOpen = gate.groupEntriesOpen, suspended = gate.isSuspended,
                        groups = profile?.groups.orEmpty(),
                    )
                } else {
                    NowPersonalGuideCard(groupNav, cardModifier, entriesOpen = gate.groupEntriesOpen, pendingJoin = com.yehsung.aingcheck.core.stores.now.NowPendingJoin.line(profile?.requestsOut.orEmpty()))
                }
            }
            Box(Modifier.onGloballyPositioned { todoTop = it.positionInParent().y }) {
                Column {
                    NowTodoSection(store) {
                        // 〔판 20〕 적는 칸이 자판에 가렸다 — 칸을 화면 위쪽에 두어 칸과 아래 줄들이 자판 위에 보이게(아이폰 `todoSectionID` 0.15 와 같은 뜻).
                        keyboardScope.launch { scroll.animateScrollTo((todoTop - viewport * TODO_ANCHOR).roundToInt().coerceAtLeast(0)) }
                    }
                }
            }
            profileNotice?.let { InlineNotice(it, NoticeKind.Info, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).testTag(PersonProfileTags.NOTICE)) }
            val openProfile: ((NowWorkingPerson) -> Unit)? = if (personProfile != null && groupsOpen) {
                { person ->
                    profileNotice = null
                    profileFor = PersonProfileRequest(
                        person.id, person.name, PersonProfileOrigin.NowWorking, store.boardGroupID, avatarURL = person.avatarURL?.absoluteString,
                    )
                }
            } else null
            WorkingSection(store, now, onTalk, onOpenTeamRoster, onOpenProfile = openProfile, canOpen = { personProfile.canOpen(it, groupsOpen) })
        } }
        NowUndoToast(store, Modifier.align(Alignment.BottomCenter).padding(bottom = contentBottom - NowHeaderLayout.TOAST_ABOVE_END))
    }
    val request = profileFor
    if (personProfile != null && request != null) {
        PersonProfileHost(personProfile, request, onDone = { line ->
            profileFor = null
            if (line != null) profileNotice = line
        })
    }
}

/**
 * 〔판 22〕 맨 위 안내 한 줄의 자리: 처음부터 있던 줄은 그대로 서고, 이번에 새로 생기거나 없어지는 줄은 부드럽게 끼우고 접는다(아래가 튀지 않게).
 * 접는 동안에는 마지막에 있던 값을 그린다.
 */
@Composable
private fun <T : Any> NowTopSlot(value: T?, content: @Composable (T) -> Unit) {
    var last by remember { mutableStateOf(value) }
    if (value != null) last = value
    AnimatedVisibility(value != null, enter = expandVertically() + fadeIn(AingMotion.fade()), exit = shrinkVertically() + fadeOut(AingMotion.fade())) { last?.let { content(it) } }
}

/** 할 일을 적는 동안 그 절의 머리가 서는 자리(보이는 높이의 위에서 이만큼). */
private const val TODO_ANCHOR = 0.15f

// ---------------------------------------------------------------- 팀 만든 직후

/**
 * 원본: Sources/check/CheckComponents.swift:1413(CreatedTeamCodeCard). 방금 만든 팀의 참여코드 한 장 — 설정까지 찾아가지 않게 지금 탭 맨 위에 세운다(맥은 패널을 통째로 갈지만 폰은 탭 위에 얹는다).
 * 코드 칸은 가입 화면과 같은 한 벌([CreatedTeamCard] — 큰 글자 · 안내 · 복사). [확인]을 누를 때까지 남는다.
 */
@Composable
private fun CreatedTeamSection(code: String, onConfirm: () -> Unit) {
    val colors = AingTheme.colors
    Column(Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 8.dp).testTag(NowTags.CREATED_TEAM_CARD), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AingIcon(sf("party.popper.fill", AppIcon.CelebrationFill), null, size = 22.dp, tint = colors.working)
            Text(SignUpText.createdTitle, style = MaterialTheme.typography.titleMedium, color = colors.label, modifier = Modifier.semantics { heading() })
        }
        CreatedTeamCard(code)
        AingButton(NowText.createdTeamConfirm, onConfirm, Modifier.testTag(NowTags.CREATED_TEAM_CONFIRM), fillsWidth = true)
    }
}

// ---------------------------------------------------------------- 새 버전 안내

/** 새 버전 안내 줄의 배치 규칙. 이 글꼴 배율부터 [업데이트] 를 제목 아래로 내린다(iOS `isAccessibilitySize` ≈ 시스템 글자 크기 최대 단계 이상 — 나 탭 `MeAILimitRowLayout` 과 같은 값). */
object NowUpdateNoticeLayout {
    const val STACK_FONT_SCALE: Float = 1.5f
}

/**
 * 카드 한 줄(원본: Sources/CheckMobileKit/Now/NowTab.swift:147 NowUpdateNoticeRow @ 1a5eeca6): 글자 · [업데이트](틴트 — 채운 단추는 화면당 하나) · 닫기(X, 누름 영역 44dp).
 * 세 요소를 합치지 않아 톡백이 두 단추에 따로 닿는다. 큰 글자에서는 [업데이트] 를 제목 아래로 내린다 — 한 줄에 두면 단추가 폭을 먼저 차지해 제목이 "새 / 버전…" 으로 잘린다.
 */
@Composable
private fun NowUpdateNoticeRow(onOpen: () -> Unit, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val stacked = LocalDensity.current.fontScale >= NowUpdateNoticeLayout.STACK_FONT_SCALE
    val card = modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).testTag(NowTags.UPDATE_NOTICE)
    val title: @Composable (Modifier) -> Unit = { m ->
        Text(NowText.updateNoticeTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label, modifier = m)
    }
    val update: @Composable () -> Unit = {
        AingButton(NowText.updateNoticeAction, onOpen, Modifier.testTag(NowTags.UPDATE_OPEN), kind = AingButtonKind.Tinted, size = AingButtonSize.Sm)
    }
    val dismiss: @Composable () -> Unit = {
        Box(
            Modifier.size(44.dp).clickable(role = Role.Button, onClick = onDismiss)
                .semantics { contentDescription = NowText.updateNoticeDismiss }.testTag(NowTags.UPDATE_DISMISS),
            contentAlignment = Alignment.Center,
        ) {
            AingIcon(sf("xmark", AppIcon.Close), null, size = 16.dp, tint = colors.label2)
        }
    }
    if (stacked) {
        // 행의 오른쪽 여백이 0 이라(X 가 카드 끝까지 간다) 단추만 여백을 따로 둔다.
        Column(card.padding(start = 16.dp, top = 4.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Top) {
                title(Modifier.weight(1f).padding(top = 8.dp))
                dismiss()
            }
            Box(Modifier.padding(end = 16.dp)) { update() }
        }
    } else {
        Row(card.padding(start = 16.dp, top = 4.dp, bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            title(Modifier.weight(1f))
            update()
            dismiss()
        }
    }
}

// ---------------------------------------------------------------- 내 상태

/**
 * 〔새 디자인 2단계 · C11 지금 탭 꼴〕 머리 칸 62: 날짜 한 줄 `type15` 600 `label2`(x = 20 · 위 12). 큰 제목 '지금'은 없다(대표 12-07 "쓸데없이 상단에 지금
 * 이라는 단어는 왜 넣어 이상하니까 빼") — 탭 이름 '지금'은 아래 탭 막대가 말한다. 날짜 줄을 머리로 읽는다(화면 첫 머리).
 */
@Composable
private fun NowDateHeader(text: String) {
    Box(Modifier.fillMaxWidth().height(NowHeaderLayout.HEIGHT)) {
        Text(
            text, style = AingType.type15Strong, color = AingTheme.colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis,
            // 오른쪽은 무대 캐릭터 머리 자리(머리 끝이 이 칸 위 4 에 선다) — 글은 보이는 몸 왼쪽 8 앞에서 줄임표로 멈춘다.
            modifier = Modifier.padding(start = AingDimens.titleMargin, end = NowHeaderLayout.textEnd, top = NowHeaderLayout.TOP).semantics { heading() },
        )
    }
}

/** 지금 탭 머리 칸(C11 지금 탭 꼴 — a.css:127 · SCREENS §2). */
object NowHeaderLayout {
    val HEIGHT: Dp = 62.dp
    val TOP: Dp = 12.dp
    /** 날짜 글 오른쪽 끝 여백 = 옆 여백 + 무대 캐릭터 보이는 몸 폭(카드 오른쪽 끝부터) + 8. */
    val textEnd: Dp get() = AingDimens.sideMargin + StageSlotGeometry.bodyLeftFromEnd(StagePlacement.Now) + 8.dp
    /** 되돌리기 토스트 칸 아래 끝 = 목록 끝 여백(막대 자리 + 24)에서 24 아래 — 토스트 자체 여백 12 와 더해 막대 위 12(막대가 없으면 화면 아래 12 — 전과 같다). */
    val TOAST_ABOVE_END: Dp = 24.dp
}

// ---------------------------------------------------------------- 내 상태

@Composable
private fun StatusSection(
    store: NowStore,
    work: NowWorkActions?,
    characterID: String?,
    now: SwiftDate,
    onEditGoal: () -> Unit,
    groupsOpen: Boolean = false,
    focus: MessagesStore? = null,
    stage: MeStageContent = MeStageDefaults.Static,
) {
    var confirmingStop by rememberSaveable { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    Column(Modifier.padding(horizontal = AingDimens.sideMargin)) {
        // 무소속 합류 카드는 legacy(판 9) 몫이다. 〔판 10〕 group 은 hasNoTeam 이 서지 않는다 — 개인도 아래 내 카드 · 근무 단추를 그린다(짝 게이트).
        if (store.blocksWorkForNoTeam) {
            // 무소속: 맨 위 버튼은 꺼진 채 이유를 말한다 — 아래 합류 카드가 그 이유를 푸는 자리다.
            if (work?.showsDisabledWorkControlForNoTeam == true) {
                Spacer(Modifier.height(8.dp))
                AingCard { WorkControlRow(store, work, onStop = {}) }
                Spacer(Modifier.height(AingDimens.rowSpacing))
            }
            NowTeamJoinSection(store.teamJoin)
        } else {
            // 〔판 22〕 서버 값 · 마지막 값 · 자리만이 모두 같은 카드다 — 답이 와도 자리가 안 움직인다. 단추 자리는 늘 있고, 서버가 내 근무를 답해야 눌린다.
            val look = store.workLook(now)
            val showsControl = work != null && (work.showsWorkControl || (store.phoneWorkAvailable && look != null))
            // 날이 바뀌었으면 표정도 모름(어제 '근무 중' 얼굴이 오늘 서지 않게).
            val mood = look?.takeIf { it.knowsState }?.card?.let(NowWorkLines::mood)
            // 〔C18〕 캐릭터가 카드 뒤에 선다(받침 · 그림자 · 발밑 빛 없음). [집중] 단추가 있는 날도 무대 자리는 그대로 — 단추는 카드 안 첫 줄 오른쪽이다.
            val spec = MeStageSpec(characterId = characterID ?: DEFAULT_CHARACTER, mood = mood, artSize = StagePlacement.Now.artSize, floor = false, shadow = false)
            CharacterStageCard(
                StagePlacement.Now,
                character = { m -> Box(m.clearAndSetSemantics {}) { stage(spec, Modifier.fillMaxSize()) } },
                cardModifier = Modifier.testTag(NowTags.STATUS_CARD),
            ) {
                // 〔WP-17 검토 → 새 디자인 2단계〕 [집중](B안 · 켬/끔은 set_focus_mode 하나 · 함수 없는 서버면 숨는다)은 머리에서 카드 첫 줄 오른쪽으로 옮겼다 —
                // 머리 오른쪽은 무대 캐릭터 머리 자리다.
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.weight(1f)) {
                        if (look != null) {
                            WorkingLabel(look.card.stateText, NowWorkLines.stateColor(look.card, AingTheme.colors), Modifier.nowPlaceholder(!look.knowsState), dot = look.card.isWorking)
                        }
                    }
                    when {
                        focus == null -> Unit
                        focus.showsFocusModeSwitch -> MessagesFocusModeButton(focus)
                        // 단추 자리만 먼저(켜져 있는지는 서버가 답한 뒤에 칠한다).
                        !store.context.sessionStore.isSignedIn && store.lastSeen?.showsFocus == true -> AingButton(
                            MessagesFocusText.buttonOff, {}, Modifier.clearAndSetSemantics {}, kind = AingButtonKind.Tinted, size = AingButtonSize.Sm, enabled = false,
                            icon = sf("moon.fill", AppIcon.Info),
                        )
                    }
                }
                focus?.takeIf { it.showsFocusModeSwitch }?.focusModeNotice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = 4.dp)) }
                // 〔판 10〕 group 의 목표 머리 '주말 스터디 목표 · 1인당 주 20시간'(B안 ①) — 그룹 화면 문이 열렸고 목표가 있을 때만(값은 workLook).
                // 〔판 14 · A48〕 고리가 내 목표면 "내 목표 · 주 30시간"이고 그룹 목표 연필은 숨긴다(내 목표는 설정에서 — NowStore.goalCaption · showsGoalEdit).
                when {
                    look != null -> {
                        StatusCard(look.card, { if (look.isLive) onEditGoal() }, canEditGoal = look.canEditGoal, goalCaption = look.goalCaption, isPlaceholder = !look.knowsNumbers)
                        // 못 받았다 — 마지막 값은 그대로 두고 [다시 시도].
                        if (store.showsWorkRetry(now)) LoadFailureRow(NowText.statusUnavailableTitle, store.isRefreshing, retry = { store.refresh() })
                    }
                    store.myCardLoadState == NowLoadState.failed ->
                        LoadFailureRow(NowText.statusUnavailableTitle, store.isRefreshing, retry = { store.refresh() })
                    else -> LoadingRow()
                }
                if (showsControl && work != null) {
                    Box(Modifier.padding(top = 18.dp)) {
                        WorkControlRow(store, work, onStop = { confirmingStop = true }, waiting = look?.card.takeIf { !work.showsWorkControl })
                    }
                }
            }
        }
    }
    // 〔B5〕 근무 종료 확인 = 아래 확인 시트(C20, 아이폰과 같은 한 벌). 문구 · 결과 그대로.
    if (confirmingStop && work != null) {
        ConfirmSheet(
            title = NowText.workStopConfirmTitle,
            message = NowText.workStopConfirmMessage(work.myWorkOrigin),
            confirmText = NowText.workStop,
            onConfirm = { confirmingStop = false; scope.launch { work.clockOut() } },
            onDismiss = { confirmingStop = false },
            cancelText = NowText.close,
        )
    }
}

/** 면 카드 한 장(C08 — 반지름 24 · 테 · 위 빛 · 안쪽 16). */
@Composable
private fun Card(content: @Composable () -> Unit) {
    AingCard { content() }
}

/**
 * 근무 시작·종료 줄(C03 주 단추 lg 50 — 근무 중이면 [근무 종료], 아니면 [근무 시작], 같은 자리 · 같은 모양. 종료는 누르면 확인).
 * 〔B4 · 대표 #d_4ipI2nzxoLHP〕 아래 안내는 **최대 한 줄**([NowWorkLines.notice]). 폰 근무 · 맥 · PC 근무 설명 줄은 설정 '근무' 묶음 설명으로 옮겼다.
 */
@Composable
private fun WorkControlRow(store: NowStore, work: NowWorkActions, onStop: () -> Unit, waiting: NowMyCard? = null) {
    val colors = AingTheme.colors
    val scope = rememberCoroutineScope()
    // 〔판 22〕 서버가 이번 실행에서 내 근무를 답하기 전([waiting] = 지금 그리는 카드)에는 그 상태의 글로 꺼진 채 자리만 잡는다(안에서도 clockIn · clockOut 이 막는다).
    val ready = waiting == null
    val working = waiting?.isWorking ?: work.isMyWorkOpen
    val origin = waiting?.origin ?: work.myWorkOrigin
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (working) {
            KitButton(NowText.workStop, onStop, Modifier.testTag(NowTags.WORK_STOP), fillsWidth = true,
                isBusy = store.isWorkBusy, enabled = ready && !store.isWorkBusy, icon = sf("stop.fill", AppIcon.StopFill))
        } else {
            KitButton(NowText.workStart, { scope.launch { work.clockIn() } }, Modifier.testTag(NowTags.WORK_START), fillsWidth = true,
                isBusy = store.isWorkBusy, enabled = ready && !store.isWorkBusy && !store.blocksWorkForNoTeam, icon = sf("play.fill", AppIcon.PlayArrowFill))
        }
        // 무소속 막기는 legacy 만(짝 게이트 — 스토어 쪽 PhoneWorkController 와 같은 값 NowStore.blocksWorkForNoTeam). group 개인은 단추가 켜진다.
        NowWorkLines.notice(store.blocksWorkForNoTeam, working, origin, work.isPushDenied, store.workNotice, store.autoEndLine, work.isWorkCheckOff, work.isCheckUnsent)?.let { (text, warning) ->
            InlineNotice(text, if (warning) NoticeKind.Warning else NoticeKind.Info, Modifier.testTag(NowTags.WORK_NOTICE))
        }
    }
}

/** 버튼 아래 안내(Swift `NowWorkControlRow`). 순수 — 시험이 잰다. */
object NowWorkLines {
    /**
     * 〔B4〕 근무 단추 아래 **최대 한 줄**(글 · 경고인가). 차례: ① 폰 근무 중 알림 꺼짐 경고(〔판 16 · 24번〕 '근무 확인' 종류만 꺼져도) ② 방금 누른 결과(시작 실패 · 소속 없음 등 — 스토어 [workNotice])
     * ③ 〔판 16 · 13번〕 근무가 저절로 끝난 '언제 · 왜'([autoEnded] — 근무 안 함일 때만) ④ legacy 무소속(단추가 꺼진 까닭).
     * 그 밖(폰 · 맥 · PC 근무 설명)은 없다 — 설정 '근무' 묶음 설명 줄([NowText.settingsWorkFooter]).
     */
    fun notice(
        hasNoTeam: Boolean, working: Boolean, origin: NowWorkOrigin, pushDenied: Boolean, result: String?, autoEnded: String? = null,
        workCheckOff: Boolean = false, checkUnsent: Boolean = false,
    ): Pair<String, Boolean>? = when {
        working && origin == NowWorkOrigin.phone && pushDenied -> NowText.pushOffWarning to true
        working && origin == NowWorkOrigin.phone && workCheckOff -> NowText.workCheckOffWarning to true
        working && origin == NowWorkOrigin.phone && checkUnsent -> NowText.workCheckUnsent to true
        result != null -> result to false
        !working && autoEnded != null -> autoEnded to false
        hasNoTeam -> NowText.workNeedsTeam to false
        else -> null
    }

    /** 첫 줄 상태 글 색(C17 근무 글): 근무 중 `working` · 끊김 `pending` · 근무 안 함 `label2`(색 없음 — 민트는 근무 중에만). */
    fun stateColor(card: NowMyCard, colors: com.yehsung.aingcheck.ui.theme.AingColors): androidx.compose.ui.graphics.Color = when {
        !card.isWorking -> colors.label2
        card.isStale -> colors.pending
        else -> colors.working
    }

    /** 상태 카드 초상 기분(근무 중 · 끊김 · 안 함). */
    fun mood(card: NowMyCard): CharacterMood = if (card.isWorking) (if (card.isStale) CharacterMood.Lost else CharacterMood.Working) else CharacterMood.Off

    /** 상태 글자 아래 부제. */
    fun subtitle(card: NowMyCard): String = when {
        card.isStale -> NowText.staleSubtitle
        card.isWorking && card.sessionStartedAt != null -> NowText.sessionSince(NowFormat.clockTime(card.sessionStartedAt!!))
        else -> NowText.offSubtitle
    }
}

/**
 * 내 카드 몸(시안 a-now `.mine` — a.css:127-135): 큰 타이머 `timer54` → '10:20부터' `type13` → 이번 주 줄
 * ('이번 주 **15시간 48분** / 40시간' · % `accent` 600 · 목표 연필) → 막대(달성도도 라벤더 — 민트는 근무 중 표시에만).
 * 첫 줄 상태 글(근무 글)은 카드가 그린다. 〔B2 · 대표 #d_4ipI2nzxoLHP〕 연속 근무 칩은 여기 없다 — 나 탭 '이번 주 근무' 카드 알약 하나로 옮겼다.
 */
@Composable
private fun StatusCard(
    card: NowMyCard,
    onEditGoal: () -> Unit,
    canEditGoal: Boolean = true,
    goalCaption: String? = null,
    /** 〔판 22〕 숫자를 모른다 — 진짜 글과 같은 모양을 가려 자리만 잡는다(글자 크기를 키워도 높이가 같다). */
    isPlaceholder: Boolean = false,
) {
    val colors = AingTheme.colors
    Column(if (isPlaceholder) Modifier.clearAndSetSemantics {} else Modifier) {
        Box(Modifier.padding(top = 4.dp)) {
            Text(
                NowFormat.clock(card.todaySeconds),
                style = AingType.timer54.copy(fontFeatureSettings = "tnum"),
                color = colors.label,
                maxLines = 1,
                modifier = Modifier.nowPlaceholder(isPlaceholder).testTag(NowTags.TIMER)
                    .clearAndSetSemantics { contentDescription = "${NowText.todayLabel} ${NowFormat.spokenDuration(card.todaySeconds)}" },
            )
        }
        Text(NowWorkLines.subtitle(card), style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = if (card.isStale) colors.pending else colors.label2,
            modifier = Modifier.nowPlaceholder(isPlaceholder))
        if (!card.hasGoal) {
            // 〔판 10〕 목표 없는 카드(개인 — PR-04): 고리 · % · 막대 없이 이번 주 시간만.
            Text(
                weekLine(NowFormat.hoursMinutesText(card.weekSeconds), null), style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2,
                modifier = Modifier.padding(top = 18.dp).testTag(NowTags.WEEK_NO_GOAL).clearAndSetSemantics { contentDescription = card.weekLine },
            )
            return@Column
        }
        Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.clearAndSetSemantics { contentDescription = listOfNotNull(goalCaption, card.weekLine).joinToString(", ") }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                goalCaption?.let { Text(it, style = AingType.type13, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(weekLine(NowFormat.hoursMinutesText(card.weekSeconds), NowText.goalSuffix(card.goalHours)),
                        style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, modifier = Modifier.weight(1f).nowPlaceholder(isPlaceholder))
                    Text("${card.percent}%", style = AingType.type13Strong.copy(fontFeatureSettings = "tnum"), color = colors.accent,
                        modifier = Modifier.nowPlaceholder(isPlaceholder))
                }
            }
            // 목표 연필: legacy 는 소속이 있으면 늘(판 9). 〔판 10〕 group 은 그룹장·부그룹장 ∧ 운영자 관리 아님만 · 개인은 목표가 없어 없다.
            // 〔새 디자인 2단계〕 막대 오른쪽 끝 원 단추(누르는 칸 44 — 원 28). 이번 주 줄 누르기로 바꿀지는 SCREENS §2 제안 — 동작이라 이 커밋에서 바꾸지 않는다.
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                ProgressBar(card.progress, Modifier.weight(1f))
                if (canEditGoal) {
                    Box(
                        Modifier.size(width = 44.dp, height = 28.dp).layout { m, c ->
                            // 보이는 원은 28 · 누르는 칸은 44(막대 줄 높이를 늘리지 않게 위아래로 8 씩 넘친다).
                            val p = m.measure(c.copy(minHeight = 0, maxHeight = Int.MAX_VALUE))
                            layout(p.width, 28.dp.roundToPx()) { p.place(0, (28.dp.roundToPx() - p.height) / 2) }
                        }.height(44.dp).clickable(role = Role.Button, onClick = onEditGoal)
                            .semantics { contentDescription = NowText.goalEdit }.testTag(NowTags.EDIT_GOAL),
                        contentAlignment = Alignment.CenterEnd,
                    ) {
                        Box(Modifier.size(28.dp).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                            AingIcon(sf("pencil", AppIcon.Edit), null, size = 15.dp, tint = colors.label2)
                        }
                    }
                }
            }
        }
    }
}

/** '이번 주 **15시간 48분** / 40시간' — 값만 `label` 600(a.css:131 `.wk b`). [goal] 이 null 이면 목표 없이. */
@Composable
private fun weekLine(value: String, goal: String?): androidx.compose.ui.text.AnnotatedString {
    val colors = AingTheme.colors
    return androidx.compose.ui.text.buildAnnotatedString {
        append(NowText.weekPrefix)
        append(" ")
        pushStyle(androidx.compose.ui.text.SpanStyle(color = colors.label, fontWeight = FontWeight.SemiBold))
        append(value)
        pop()
        if (goal != null) {
            append(" ")
            append(goal)
        }
    }
}

/** 막대(빈 트랙 fill · 채움 6pt 캡슐). */
@Composable
internal fun ProgressBar(fraction: Double, fill: androidx.compose.ui.graphics.Color, height: Dp = 6.dp) {
    val clamped = fraction.coerceIn(0.0, 1.0).toFloat()
    Box(Modifier.fillMaxWidth().height(height).background(AingTheme.colors.fill, CircleShape)) {
        // 조금이라도 찼으면 점 하나는 보인다(iOS `max(height, 폭 * fraction)`).
        if (clamped > 0f) Box(Modifier.widthIn(min = height).fillMaxHeight().fillMaxWidth(clamped).background(fill, CircleShape))
    }
}

// ---------------------------------------------------------------- 지금 근무 중

// internal: 지금 탭 시험이 근무 중 절만 따로 찍는다(화면 한 장 높이 아래에 있어 NowScreen 골든에는 안 잡힌다).
/**
 * 〔B1 · 대표-04 ① #d_UZXsEuAZkARC〕 지금 근무 중 = 머리 '지금 근무 중' + 'n명 ›'(누르면 명단 화면) → 면 카드 안 얼굴 줄(얼굴 52 + 이름 12/500,
 * 많으면 옆으로 넘김). 얼굴을 누르면: 같은 그룹 사람 = 프로필 시트([말 걸기]는 시트 안) · 다른 그룹 사람 = 대화(옛 줄의 [말 걸기]) · 그 밖 = 누름 없음.
 * 상태메시지 · 집중 칩 · 경과는 첫 화면에서 빠지고 명단 화면 줄에 있다. 받았고 0명이면 절이 없다. 못 받았으면 · 받는 중이면 카드 한 줄(지금과 같음).
 */
@Composable
internal fun WorkingSection(
    store: NowStore,
    now: SwiftDate,
    onTalk: (String) -> Unit,
    onOpenTeamRoster: () -> Unit,
    onOpenProfile: ((NowWorkingPerson) -> Unit)? = null,
    canOpen: (String) -> Boolean = { false },
) {
    val people = store.workingPeople(now)
    val state = store.workingLoadState
    if (state == NowLoadState.loaded && people.isEmpty()) return
    // 〔판 22〕 서버가 답하기 전에는 절이 없다('불러오는 중'을 보이지 않는다 — 맨 아래라 밀릴 것도 없다).
    if (state == NowLoadState.loading) return
    // 같은 그룹(팀) 사람 먼저 — 각 무더기 안은 스토어 차례.
    val ordered = people.filter { it.isTeammate } + people.filter { !it.isTeammate }
    val tap: (NowWorkingPerson) -> NowWorkingTap = { p ->
        when {
            onOpenProfile != null && p.isTeammate && canOpen(p.id) -> NowWorkingTap.Profile { onOpenProfile(p) }
            !p.isTeammate -> NowWorkingTap.Talk { onTalk(p.id) }
            else -> NowWorkingTap.None
        }
    }
    val showRoster: (() -> Unit)? = if (store.showsTeamRosterEntry) onOpenTeamRoster else null
    KitSectionHeader(
        NowText.workingTitle(null),
        Modifier.padding(horizontal = AingDimens.sideMargin),
        trailing = if (state == NowLoadState.loaded) ({ NowWorkingCount(people.size, showRoster, store.groupsOpen) }) else null,
    )
    Box(Modifier.padding(horizontal = AingDimens.sideMargin)) {
        when (state) {
            NowLoadState.loading -> Unit
            // 모르는데 "근무 중인 사람이 없어요"나 스피너를 보이지 않는다.
            NowLoadState.failed -> Card { LoadFailureRow(NowText.workingUnavailable, retry = null) }
            NowLoadState.loaded -> NowWorkingFaces(ordered, store.focusedPeerIDs, tap)
        }
    }
}

/** 〔B1〕 얼굴을 누르면 무엇을 하나. */
sealed interface NowWorkingTap {
    data class Profile(val open: () -> Unit) : NowWorkingTap
    data class Talk(val open: () -> Unit) : NowWorkingTap
    data object None : NowWorkingTap
}

/** 'n명 ›' — 명단이 있으면 누르면 명단 화면(누르는 높이 44 · 자리는 글자 높이만), 없으면 'n명' 글만. */
@Composable
private fun NowWorkingCount(count: Int, onShowRoster: (() -> Unit)?, groupWording: Boolean) {
    val colors = AingTheme.colors
    val text = NowText.peopleCount(count)
    if (onShowRoster == null) {
        Text(text, style = AingType.type13.copy(fontFeatureSettings = "tnum"), color = colors.label3Text, maxLines = 1)
        return
    }
    Row(
        Modifier
            .testTag(NowTags.TEAM_ROSTER_ENTRY)
            .layout { measurable, constraints ->
                val placeable = measurable.measure(constraints)
                val inset = 14.dp.roundToPx()
                layout(placeable.width, (placeable.height - inset * 2).coerceAtLeast(0)) { placeable.place(0, -inset) }
            }
            .clickable(role = Role.Button, onClick = onShowRoster)
            .semantics { contentDescription = text + ", " + NowText.rosterSeeAllInHeader(groupWording) }
            .heightIn(min = 44.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(text, style = AingType.type13.copy(fontFeatureSettings = "tnum"), color = colors.label3Text, maxLines = 1)
        AingIcon(sf("chevron.right", AppIcon.ChevronRight), null, size = 12.dp, tint = colors.label3)
    }
}

/** 면 카드 안 얼굴 줄: 안쪽 위 14 · 아래 12 · 좌우 16, 많으면 옆으로 넘김. */
@Composable
private fun NowWorkingFaces(people: List<NowWorkingPerson>, focused: Set<String>, tap: (NowWorkingPerson) -> NowWorkingTap) {
    val colors = AingTheme.colors
    BoxWithConstraints(
        Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).testTag(NowTags.WORKING_FACES),
    ) {
        val gap = NowWorkingFacesLayout.gap(maxWidth - 32.dp, people.size)
        Row(
            Modifier.horizontalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(gap),
        ) {
            for (person in people) NowWorkingFace(person, person.id in focused, tap(person))
        }
    }
}

/**
 * 얼굴 한 칸 읽는 말 — "이름, 근무 중"(끊김이면 "연결 끊김"). 집중 중이면 ", 집중 중"(얼굴 띠는 칩 없이 TalkBack 만 — 대표 답 #d_6A32rmcoJZZd ·
 * 아이폰 c690a6f0 `NowWorkingFacesRules.spoken` 과 같은 말 · 인계 ios-to-android-1211 B1).
 */
internal fun nowWorkingFaceSpoken(name: String, isStale: Boolean, isFocused: Boolean): String =
    listOfNotNull(name, if (isStale) "연결 끊김" else "근무 중", MessagesFocusText.accessibility.takeIf { isFocused }).joinToString(", ")

/** 얼굴 52(사진 우선 · 근무 점 — 끊겼으면 pending) + 이름 12/500 label2 한 줄. 읽는 말 = [nowWorkingFaceSpoken]. */
@Composable
private fun NowWorkingFace(person: NowWorkingPerson, focused: Boolean, tap: NowWorkingTap) {
    val colors = AingTheme.colors
    val status = if (person.isStale) PresenceStatus.pending else PresenceStatus.working
    val click = when (tap) {
        is NowWorkingTap.Profile -> Modifier.opensProfile(tap.open)
        is NowWorkingTap.Talk -> Modifier.clickable(role = Role.Button, onClickLabel = NowText.talkTo(person.name), onClick = tap.open)
        NowWorkingTap.None -> Modifier
    }
    Column(
        Modifier.width(NowWorkingFacesLayout.CELL).testTag(NowTags.workingRow(person.id)).then(click)
            .semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        PersonAvatar(
            person.name, person.id, person.avatarURL?.absoluteString, NowWorkingFacesLayout.FACE, status = status, characterHint = person.character,
            spoken = nowWorkingFaceSpoken(person.name, person.isStale, focused),
        )
        Text(
            person.name, style = AingType.type12.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.clearAndSetSemantics {},
        )
    }
}

/**
 * 근무 중 줄의 큰 글자 모양 기준(검토 F5). 〔B1〕 지금 탭은 얼굴 줄이라 쓰지 않는다 — 같은 값을 쓰는 다른 화면 기준으로 남긴다.
 */
object NowWorkingRowLayout {
    const val STACK_FONT_SCALE: Float = NowUpdateNoticeLayout.STACK_FONT_SCALE
}

/** 우리 팀 경과(Swift `NowWorkingRow.elapsed`): 끊겼으면 멈춘 값, 아니면 시작 시각부터 지금까지. */
object NowWorkingElapsed {
    fun seconds(person: NowWorkingPerson, now: SwiftDate): Int {
        if (person.isStale) return person.elapsedSeconds ?: 0
        val started = person.startedAt ?: return person.elapsedSeconds ?: 0
        return maxOf(0, now.timeIntervalSince(started).toInt())
    }
}

private const val DEFAULT_CHARACTER = "aing"
