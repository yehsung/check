// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 3bd04bd (NowTab · NowStatusSection · NowWorkControlRow · NowStatusCard · NowWorkingSection · NowWorkingRow)
// 원본: Sources/CheckMobileKit/Components/InsetGroup.swift @ 3bd04bd (ProgressBar — 막대)
// 원본: Sources/CheckMobileKit/Now/NowTab.swift:426 @ 1ca907fa (timerLine) · :568 (NowStreakChip — 연속 근무 칩)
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
import com.yehsung.aingcheck.core.rules.achievements.HeaderStreakCopy
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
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
import com.yehsung.aingcheck.ui.screens.now.AppNoticeSlot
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
    // 〔판 10〕 서버 문(켜는 날 · 되돌리는 날에 바뀐다)과 내 소속(칩 · 카드)을 구독한다 — 바뀌면 이 화면이 다시 판정된다.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    val groupsOpen = gate.groupsOpen
    val now = rememberNow(store.context.clock, everySeconds = 1)
    // 〔새 디자인 2단계 · C13〕 목록이 떠 있는 탭 막대 뒤로 지나간다 — 끝 여백 = 막대 자리 + 24(셸이 준다 · 막대가 없으면 24). 되돌리기 토스트는 막대 위.
    val contentBottom = LocalShellContentBottom.current
    Box(modifier.fillMaxSize().background(colors.background).testTag(NowTags.SCREEN), contentAlignment = Alignment.TopCenter) {
        // 〔판 13 · B04〕 아이폰 NowTab `.refreshable { groups.needs(.groups); await store.refreshNow() }` — 내 그룹 · 근무 현황 · 할 일.
        // 스크롤 칸이 높이를 다 써서 내용이 짧아도 어디서든 당겨진다.
        AingPullRefresh({
            val groupsRead = groups?.takeIf { it.isOpen }?.refresh()
            store.refreshNow()
            groupsRead?.join()
        }, Modifier.fillMaxSize()) { Column(Modifier.widthIn(max = READABLE_WIDTH).fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = contentBottom)) {
            // 〔새 디자인 2단계 · SCREENS §2〕 맨 위 안내(그룹 한 줄 알림 · 운영 공지 · 새 버전 · 경고 · 초대 링크 · 방금 만든 팀)는 날짜 줄 **위**에 선다 —
            // 내 카드 위 무대 캐릭터가 카드 위 88 까지 올라와(머리 칸 62 + 여백 30 = 92) 그 사이에 줄이 끼면 캐릭터가 줄을 가린다.
            Column {
                if (groupsOpen) {
                    // 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 맨 위 그룹 칩 줄은 없다 — 그룹은 아래 그룹 카드의 이름(▾) 팝업으로 고른다.
                    // 〔판 10〕 그룹 한 줄 알림(나가게 됐어요 · 나왔어요 · 해산했어요 — WP-03 · WP-08 이 GroupsStore.postNotice 로 남긴다).
                    groups?.let { NowGroupNoticeRow(it, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) }
                }
                // 〔판 10 · WP-17〕 운영자 공지 한 장(두 모드 — A-09). 그룹 대상 공지는 내 그룹을 안 뒤에만(소속 고리를 구독해 다시 판정).
                AppNoticeSlot(store.appNotice, profile?.takeIf { it.groupsLoaded }?.groups?.mapTo(HashSet()) { it.teamId }, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp))
                if (latestBuild != null && store.showsUpdateNotice) {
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
            if (groupsOpen && profile?.groupsLoaded == true) {
                val selected = profile?.selectedGroup
                val cardModifier = Modifier.padding(start = AingDimens.sideMargin, end = AingDimens.sideMargin, top = 12.dp)
                // 〔판 10〕 정지(WP-04)면 [초대] · 개인 카드 단추를 숨긴다 — 그룹 현황 · 대화방 읽기는 그대로(보내기는 방이 끈다).
                if (selected != null) {
                    NowGroupCard(
                        store, selected, groupNav, cardModifier, teamChat = teamChat, entriesOpen = gate.groupEntriesOpen, suspended = gate.isSuspended,
                        groups = profile?.groups.orEmpty(),
                    )
                } else {
                    NowPersonalGuideCard(groupNav, cardModifier, entriesOpen = gate.groupEntriesOpen)
                }
            }
            NowTodoSection(store)
            profileNotice?.let { InlineNotice(it, NoticeKind.Info, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).testTag(PersonProfileTags.NOTICE)) }
            val openProfile: ((NowWorkingPerson) -> Unit)? = if (personProfile != null && groupsOpen) {
                { person ->
                    profileNotice = null
                    profileFor = PersonProfileRequest(
                        person.id, person.name, PersonProfileOrigin.NowWorking, store.boardGroupID, avatarURL = person.avatarURL?.absoluteString,
                    )
                }
            } else null
            WorkingSection(store, work != null, now, onTalk, onOpenTeamRoster, onOpenProfile = openProfile, canOpen = { personProfile.canOpen(it, groupsOpen) })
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
            val showsControl = work?.showsWorkControl == true
            val card = store.myCard(now)
            val mood = card?.let(NowWorkLines::mood)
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
                        if (card != null) {
                            WorkingLabel(card.stateText, NowWorkLines.stateColor(card, AingTheme.colors), dot = card.isWorking)
                        }
                    }
                    focus?.let { MessagesFocusModeButton(it) }
                }
                focus?.takeIf { it.showsFocusModeSwitch }?.focusModeNotice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = 4.dp)) }
                // 〔판 10〕 group 의 목표 머리 '주말 스터디 목표 · 1인당 주 20시간'(B안 ①) — 그룹 화면 문이 열렸고 목표가 있을 때만.
                // 〔판 14 · A48〕 고리가 내 목표면 "내 목표 · 주 30시간"이고 그룹 목표 연필은 숨긴다(내 목표는 설정에서 — NowStore.goalCaption · showsGoalEdit).
                val goalCaption = if (groupsOpen) store.goalCaption(card) else null
                when {
                    card != null -> StatusCard(card, store.myStreakDays, onEditGoal, canEditGoal = store.showsGoalEdit, goalCaption = goalCaption)
                    store.myCardLoadState == NowLoadState.failed ->
                        LoadFailureRow(NowText.statusUnavailableTitle, store.isRefreshing, retry = { store.refresh() })
                    else -> LoadingRow()
                }
                if (showsControl && work != null) {
                    Box(Modifier.padding(top = 18.dp)) {
                        WorkControlRow(store, work, onStop = { confirmingStop = true })
                    }
                }
            }
        }
    }
    if (confirmingStop && work != null) {
        val colors = AingTheme.colors
        ModalPresenceMark()
        AlertDialog(
            onDismissRequest = { confirmingStop = false },
            title = { Text(NowText.workStopConfirmTitle) },
            text = { Text(NowText.workStopConfirmMessage(work.myWorkOrigin)) },
            confirmButton = {
                TextButton({ confirmingStop = false; scope.launch { work.clockOut() } }) { Text(NowText.workStop, color = colors.danger) }
            },
            dismissButton = { TextButton({ confirmingStop = false }) { Text(NowText.close) } },
            containerColor = colors.surface,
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
 * 아래 안내 줄 · 결과 · 알림 꺼짐 경고.
 */
@Composable
private fun WorkControlRow(store: NowStore, work: NowWorkActions, onStop: () -> Unit) {
    val colors = AingTheme.colors
    val scope = rememberCoroutineScope()
    val working = work.isMyWorkOpen
    val origin = work.myWorkOrigin
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (working) {
            KitButton(NowText.workStop, onStop, Modifier.testTag(NowTags.WORK_STOP), fillsWidth = true,
                isBusy = store.isWorkBusy, enabled = !store.isWorkBusy, icon = sf("stop.fill", AppIcon.StopFill))
        } else {
            KitButton(NowText.workStart, { scope.launch { work.clockIn() } }, Modifier.testTag(NowTags.WORK_START), fillsWidth = true,
                isBusy = store.isWorkBusy, enabled = !store.isWorkBusy && !store.blocksWorkForNoTeam, icon = sf("play.fill", AppIcon.PlayArrowFill))
        }
        // 무소속 막기는 legacy 만(짝 게이트 — 스토어 쪽 PhoneWorkController 와 같은 값 NowStore.blocksWorkForNoTeam). group 개인은 단추가 켜진다.
        for (line in NowWorkLines.lines(store.blocksWorkForNoTeam, working, origin, store.phoneSession?.checkAfterSeconds)) {
            Text(line, style = AingType.type13, color = colors.label2)
        }
        store.workNotice?.let { InlineNotice(it, NoticeKind.Info) }
        if (working && origin == NowWorkOrigin.phone && work.isPushDenied) InlineNotice(NowText.pushOffWarning, NoticeKind.Warning)
    }
}

/** 버튼 아래 안내 줄(Swift `NowWorkControlRow.lines`). 순수 — 시험이 잰다. */
object NowWorkLines {
    fun lines(hasNoTeam: Boolean, working: Boolean, origin: NowWorkOrigin, checkAfterSeconds: Int?): List<String> {
        if (hasNoTeam) return listOf(NowText.workNeedsTeam)
        if (!working) return emptyList()
        return when (origin) {
            NowWorkOrigin.phone -> listOf(NowText.phoneWorkCaption(checkAfterSeconds))
            NowWorkOrigin.mac -> listOf(NowText.macWorkCaption)
            NowWorkOrigin.windows -> listOf(NowText.pcWorkCaption)
            NowWorkOrigin.unknown -> emptyList()
        }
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
 * 내 카드 몸(시안 a-now `.mine` — a.css:127-135): 큰 타이머 `timer54`(옆에 연속 근무 칩) → '10:20부터' `type13` → 이번 주 줄
 * ('이번 주 **15시간 48분** / 40시간' · % `accent` 600 · 목표 연필) → 막대(달성도도 라벤더 — 민트는 근무 중 표시에만).
 * 첫 줄 상태 글(근무 글)은 카드가 그린다. [streakDays] 가 null 이면 칩이 없다(서버가 안 알려 줌).
 */
@Composable
private fun StatusCard(
    card: NowMyCard,
    streakDays: Long?,
    onEditGoal: () -> Unit,
    canEditGoal: Boolean = true,
    goalCaption: String? = null,
) {
    val colors = AingTheme.colors
    Column {
        NowTimerLine(streakDays, Modifier.padding(top = 4.dp)) {
            Text(
                NowFormat.clock(card.todaySeconds),
                style = AingType.timer54.copy(fontFeatureSettings = "tnum"),
                color = colors.label,
                maxLines = 1,
                modifier = Modifier.testTag(NowTags.TIMER)
                    .clearAndSetSemantics { contentDescription = "${NowText.todayLabel} ${NowFormat.spokenDuration(card.todaySeconds)}" },
            )
        }
        Text(NowWorkLines.subtitle(card), style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = if (card.isStale) colors.pending else colors.label2)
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
                        style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, modifier = Modifier.weight(1f))
                    Text("${card.percent}%", style = AingType.type13Strong.copy(fontFeatureSettings = "tnum"), color = colors.accent)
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

/**
 * 큰 타이머 줄(Swift `timerLine`). 칩은 그 오른쪽 빈자리에 선다 — 타이머(48)보다 낮아 카드 높이를 1dp 도 안 더한다. 큰 글자에서 한 줄에 안 들어가면
 * 그때만 아래로 내린다(타이머가 칩 때문에 줄어들지 않는다). 칩이 없으면 타이머 혼자다.
 */
@Composable
private fun NowTimerLine(streakDays: Long?, modifier: Modifier = Modifier, timer: @Composable () -> Unit) {
    if (streakDays == null) {
        Box(modifier) { timer() }
        return
    }
    Layout(content = { timer(); NowStreakChip(streakDays) }, modifier = modifier) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val timerPlaceable = measurables[0].measure(loose)
        val chipPlaceable = measurables[1].measure(loose)
        val rowWidth = timerPlaceable.width + NowTimerLineLayout.ROW_SPACING.roundToPx() + chipPlaceable.width
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else rowWidth
        if (rowWidth <= width) {
            val height = maxOf(timerPlaceable.height, chipPlaceable.height)
            layout(width, height) {
                timerPlaceable.place(0, (height - timerPlaceable.height) / 2)
                chipPlaceable.place(width - chipPlaceable.width, (height - chipPlaceable.height) / 2)
            }
        } else {
            val chipTop = timerPlaceable.height + NowTimerLineLayout.STACK_SPACING.roundToPx()
            layout(width, chipTop + chipPlaceable.height) {
                timerPlaceable.place(0, 0)
                chipPlaceable.place(0, chipTop)
            }
        }
    }
}

/** 타이머 줄 간격(Swift `HStack(spacing: 8)` · `VStack(spacing: 6)`). */
private object NowTimerLineLayout {
    val ROW_SPACING: Dp = 8.dp
    val STACK_SPACING: Dp = 6.dp
}

/**
 * 연속 근무 칩(iOS `NowStreakChip`과 같은 문장 · 같은 기호). 0일도 그린다. 불꽃만 빨강이다 — 앰버(`pending`)는 같은 카드에서 '연결 끊김'을 말한다.
 * 톡백은 칩 전체를 한 문장으로 읽는다(느낌표 없이). 누르는 자리가 아니다.
 */
@Composable
private fun NowStreakChip(days: Long) {
    val colors = AingTheme.colors
    Row(
        Modifier.testTag(NowTags.STREAK_CHIP)
            .clearAndSetSemantics { contentDescription = HeaderStreakCopy.accessibilityLabel(days) }
            .heightIn(min = 22.dp)
            .background(colors.fill, CircleShape)
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        AingIcon(sf(HeaderStreakCopy.icon, AppIcon.LocalFireDepartmentFill), null, size = 13.dp, tint = colors.danger)
        Text(
            HeaderStreakCopy.text(days),
            style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"),
            color = colors.label2,
            maxLines = 1,
        )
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
@Composable
internal fun WorkingSection(
    store: NowStore,
    phoneWorkWired: Boolean,
    now: SwiftDate,
    onTalk: (String) -> Unit,
    onOpenTeamRoster: () -> Unit,
    onOpenProfile: ((NowWorkingPerson) -> Unit)? = null,
    canOpen: (String) -> Boolean = { false },
) {
    // 〔프로필 12-05〕 같은 그룹 줄만 프로필을 연다(다른 그룹 줄은 말풍선만).
    val rowProfile: ((NowWorkingPerson) -> (() -> Unit)?) = { person ->
        if (onOpenProfile != null && person.isTeammate && canOpen(person.id)) ({ onOpenProfile(person) }) else null
    }
    val colors = AingTheme.colors
    val people = store.workingPeople(now)
    // 집중 중인 사람은 **한 번** 받아 줄마다 묻는다 — 출처는 메시지 스토어 한 곳(NowStore.focusedPeerIDs → MessagesStore.focusedPeerIDs —
    // [보내기] 잠금과 같은 겹치기 · 같은 차단 거르기).
    val focused = store.focusedPeerIDs
    val teammates = people.filter { it.isTeammate }
    val others = people.filter { !it.isTeammate }
    val state = store.workingLoadState
    // [전체 보기]는 "우리 팀" 줄에 있다. 근무 중인 팀원이 없으면 그 줄이 없으므로 절 머리로 옮긴다 — 줄을 하나 더 세우면 첫 화면이 길어지고,
    // 머리의 사람 수는 "다른 팀" 줄(또는 "근무 중인 사람이 없어요")이 이미 말하고 있어 잃는 것이 없다.
    val showRoster: (() -> Unit)? = if (store.showsTeamRosterEntry) onOpenTeamRoster else null
    // 〔판 10〕 group: 첫 묶음 머리 = 고른 그룹 이름 · 둘째 = '내 다른 그룹'. legacy 는 '우리 팀' · '다른 팀'(판 9).
    // 〔WP-19〕 이름을 모르는 그룹 묶음은 '이 그룹'(문이 열렸을 때 — DV-09).
    val groupWording = store.groupsOpen
    val ourLabel = if (store.isGroupMode) store.membership?.teamName ?: NowText.ourLabel(groupWording) else NowText.ourTeam
    val otherLabel = if (store.isGroupMode) NowText.otherGroups else NowText.otherTeams
    // 〔판 13 · 그룹 사진 #17〕 첫 묶음 머리가 고른 그룹 이름일 때만 표지('이 그룹' · '내 다른 그룹' · legacy '우리 팀'에는 없음).
    val showsOurIcon = store.isGroupMode && store.membership?.teamName != null
    NowSectionHeader(
        title = NowText.workingTitle(null),
        trailing = if (state == NowLoadState.loaded) NowText.peopleCount(people.size) else null,
        onShowTeamRoster = if (teammates.isEmpty()) showRoster else null,
        groupWording = groupWording,
    )
    Column(Modifier.padding(horizontal = AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (state != NowLoadState.loaded || people.isEmpty()) {
            Card {
                when (state) {
                    NowLoadState.loading -> LoadingRow()
                    // 모르는데 "근무 중인 사람이 없어요"나 스피너를 보이지 않는다.
                    NowLoadState.failed -> LoadFailureRow(NowText.workingUnavailable, retry = null)
                    NowLoadState.loaded -> Text(NowText.workingEmpty, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                }
            }
        } else if (teammates.isNotEmpty() && others.isNotEmpty()) {
            WorkingGroup(
                ourLabel, teammates, focused, now, store, onTalk, onShowRoster = showRoster,
                groupPhotoPath = store.boardGroupPhotoPath, showsGroupIcon = showsOurIcon, rowProfile = rowProfile,
            )
            WorkingGroup(otherLabel, others, focused, now, store, onTalk, rowProfile = rowProfile)
        } else {
            // 다른 팀 묶음에는 [전체 보기]를 붙이지 않는다 — 우리 팀 명단으로 가는 입구다.
            WorkingGroup(
                if (teammates.isEmpty()) otherLabel else ourLabel, people, focused, now, store, onTalk,
                onShowRoster = if (teammates.isEmpty()) null else showRoster,
                groupPhotoPath = store.boardGroupPhotoPath, showsGroupIcon = showsOurIcon && teammates.isNotEmpty(),
                rowProfile = rowProfile,
            )
        }
        // 폰 근무 문이 이어졌고 서버에 함수가 있을 때만 "이 탭 맨 위 버튼으로" 를 말한다.
        Text(
            if (phoneWorkWired && store.phoneWorkAvailable) NowText.workingFooter else NowText.workingFooterMacOnly,
            style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp),
        )
    }
}

/** 절 머리. [onShowTeamRoster] 가 있으면 오른쪽 글자 대신 [우리 팀 전체 보기] 링크를 둔다. 큰 글자에서 한 줄에 안 들어가면 링크가 아래 줄로 내려간다(제목이 꺾이지 않게). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NowSectionHeader(title: String, trailing: String?, onShowTeamRoster: (() -> Unit)?, groupWording: Boolean = false) {
    if (onShowTeamRoster == null) {
        SectionHeader(title, trailing)
    } else {
        FlowRow(
            Modifier.fillMaxWidth().padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 16.dp, bottom = 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.Bottom,
        ) {
            Text(title, style = MaterialTheme.typography.titleLarge, color = AingTheme.colors.label, maxLines = 1, modifier = Modifier.semantics { heading() })
            NowTeamRosterLink(NowText.rosterSeeAllInHeader(groupWording), onShowTeamRoster, groupWording)
        }
    }
}

/**
 * [전체 보기] 링크. 누르는 칸은 44 이지만 **자리는 글자 높이만큼만 차지한다** — 지금 탭 첫 화면 길이를 늘리지 않는 것이 이 링크의 조건이다(iOS 음수 여백 -14).
 * 큰 글자에서는 겹침을 풀어 준다 — 글자가 44 를 넘으면 위아래 줄과 겹친다. 톡백은 어느 자리에서든 "우리 팀 전체 보기"로 읽는다.
 */
@Composable
private fun NowTeamRosterLink(title: String, onClick: () -> Unit, groupWording: Boolean = false) {
    val colors = AingTheme.colors
    val overlap = if (LocalDensity.current.fontScale >= TeamRosterLayout.STACK_FONT_SCALE) 0.dp else 14.dp
    Row(
        Modifier
            .testTag(NowTags.TEAM_ROSTER_ENTRY)
            .layout { measurable, constraints ->
                val placeable = measurable.measure(constraints)
                val inset = overlap.roundToPx()
                layout(placeable.width, (placeable.height - inset * 2).coerceAtLeast(0)) { placeable.place(0, -inset) }
            }
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = NowText.rosterSeeAllInHeader(groupWording) }
            .heightIn(min = 44.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(title, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.accent, maxLines = 1)
        AingIcon(sf("chevron.right", AppIcon.ChevronRight), null, size = 12.dp, tint = colors.accent)
    }
}

/** [onShowRoster] 는 우리 팀 묶음만. 그때 사람 수는 이름 옆으로 오고 오른쪽 끝이 [전체 보기]다(큰 글자에서 한 줄에 안 들어가면 링크가 아래 줄로). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WorkingGroup(
    label: String,
    people: List<NowWorkingPerson>,
    focused: Set<String>,
    now: SwiftDate,
    store: NowStore,
    onTalk: (String) -> Unit,
    onShowRoster: (() -> Unit)? = null,
    /** 〔판 13 · 그룹 사진 #17〕 머리 글자 앞 18dp 표지(머리 글자가 그룹 이름 — 표지 말은 숨김). */
    groupPhotoPath: String? = null,
    showsGroupIcon: Boolean = false,
    rowProfile: (NowWorkingPerson) -> (() -> Unit)? = { null },
) {
    val colors = AingTheme.colors
    val headerStyle = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold)
    Column(Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius))) {
        if (onShowRoster != null) {
            FlowRow(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalArrangement = Arrangement.spacedBy(8.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (showsGroupIcon) GroupPhotoIcon(groupPhotoPath, label, 18.dp)
                    Text(label, style = headerStyle, color = colors.label2, modifier = Modifier.semantics { heading() })
                    Text(NowText.peopleCount(people.size), style = headerStyle, color = colors.label2)
                }
                NowTeamRosterLink(NowText.teamRosterSeeAll, onShowRoster, store.groupsOpen)
            }
        } else {
            Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                if (showsGroupIcon) {
                    GroupPhotoIcon(groupPhotoPath, label, 18.dp)
                    Spacer(Modifier.width(8.dp))
                }
                Text(label, style = headerStyle, color = colors.label2, modifier = Modifier.weight(1f).semantics { heading() })
                Text(NowText.peopleCount(people.size), style = headerStyle, color = colors.label2)
            }
        }
        people.forEachIndexed { index, person ->
            WorkingRow(person, person.id in focused, now, onOpenProfile = rowProfile(person)) { onTalk(person.id) }
            if (index < people.size - 1) HorizontalDivider(Modifier.padding(start = 64.dp), thickness = AingDimens.hairline, color = colors.separator)
        }
        Spacer(Modifier.height(6.dp))
    }
}

/**
 * 근무 중 줄의 큰 글자 모양 기준(검토 F5). iOS `NowWorkingRow` 는 접근성 크기(AX)부터 쌓는다 — 이 화면 새 버전 안내([NowUpdateNoticeLayout]) ·
 * 나 탭 AI 한도와 같은 1.5 자리다. 명단 줄([TeamRosterLayout] 1.3)을 따르면 '크게'(1.3 — iOS xxxLarge 쯤)에서 집중과 무관한 모든 줄의 배치가
 * 판 7 전과 달라진다(iOS xxxLarge 는 한 줄 그대로).
 */
object NowWorkingRowLayout {
    const val STACK_FONT_SCALE: Float = NowUpdateNoticeLayout.STACK_FONT_SCALE
}

/**
 * 사람 한 줄. [isFocused] = 이 사람이 집중 중(우리 팀 · 다른 팀 줄 모두 — 대표 답 #d_6A32rmcoJZZd). 이름 뒤 '집중' 칩 — 이 줄은 조각을 하나씩
 * 읽으므로 TalkBack 은 칩 자신이 "집중 중"으로 말한다(FocusChip). 다른 팀 줄의 [말 걸기]는 그대로 대화를 연다(보내기만 막힌다).
 *
 * 두 모양(iOS NowWorkingRow 의 보통 · 접근성 크기 갈래 — 칩은 두 모양 모두 이름 줄에 선다): 큰 글자([NowWorkingRowLayout.STACK_FONT_SCALE] 이상 —
 * iOS `isAccessibilitySize` 자리)에서는 첫 줄이 얼굴 · 이름(+ 칩)(+ 다른 팀 말 걸기)이고, 상태메시지 · 끊김 부제 · 우리 팀 경과는 아랫줄로 내린다.
 * 한 줄에 얼굴 · 이름 · 배지 · 칩 · 경과를 두면 큰 글자에서 이름이 말줄임표만 남는다(판 7 큰 글꼴 골든 실측 — iOS 는 AX5 에서 이름이 꺾였다).
 */
@Composable
private fun WorkingRow(person: NowWorkingPerson, isFocused: Boolean, now: SwiftDate, onOpenProfile: (() -> Unit)? = null, onTalk: () -> Unit) {
    val colors = AingTheme.colors
    val stacked = LocalDensity.current.fontScale >= NowWorkingRowLayout.STACK_FONT_SCALE
    // 〔프로필 12-05〕 testTag 는 clickable 보다 앞(누름 의미가 줄 노드에 붙는다). 누름이 없으면 예전 그대로.
    val rowModifier = if (onOpenProfile == null) {
        Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 6.dp).testTag(NowTags.workingRow(person.id))
    } else {
        Modifier.fillMaxWidth().testTag(NowTags.workingRow(person.id)).opensProfile(onOpenProfile).heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 6.dp)
    }
    val avatar: @Composable () -> Unit = {
        PersonAvatar(person.name, person.id, person.avatarURL?.absoluteString, 36.dp, status = if (person.isStale) PresenceStatus.pending else PresenceStatus.working, characterHint = person.character)
    }
    val statusText: @Composable (Int) -> Unit = { lines ->
        person.statusMessage?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, maxLines = lines, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { contentDescription = "상태메시지 $it" })
        }
    }
    val staleText: @Composable () -> Unit = {
        if (person.isStale) {
            Text(NowText.staleLastSeen(person.lastSeenAt?.let { MobileRelativeTime.text(it, now) }),
                style = MaterialTheme.typography.bodySmall, color = colors.pending)
        }
    }
    val trailing: @Composable () -> Unit = {
        if (person.isTeammate) {
            // 경과(분 단위). 신호가 끊긴 사람은 스토어가 멈춘 값을 준다.
            val seconds = NowWorkingElapsed.seconds(person, now)
            Text(NowFormat.hoursMinutesText(seconds), style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                modifier = Modifier.semantics { contentDescription = "근무 ${NowFormat.spokenDuration(seconds)}째" })
        } else {
            Box(
                Modifier.size(44.dp).clickable(role = Role.Button, onClick = onTalk)
                    .semantics { contentDescription = NowText.talkTo(person.name) }.testTag(NowTags.talk(person.id)),
                contentAlignment = Alignment.Center,
            ) { AingIcon(sf("bubble.left", AppIcon.ChatBubble), null, size = 22.dp, tint = colors.accent) }
        }
    }
    if (stacked) {
        Column(rowModifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                avatar()
                PersonName(person.name, person.center, Modifier.weight(1f), focusChip = personFocusChip(isFocused))
                if (!person.isTeammate) trailing()
            }
            // 상태메시지는 아랫줄에서 여러 줄로 접혀도 이름을 꺾지 않는다(iOS 3줄).
            statusText(3)
            staleText()
            if (person.isTeammate) trailing()
        }
    } else {
        Row(rowModifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            avatar()
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(person.name, person.center, focusChip = personFocusChip(isFocused))
                statusText(1)
                staleText()
            }
            trailing()
        }
    }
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
