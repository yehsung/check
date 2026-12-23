// 원본: Sources/CheckMobileKit/Me/MeSettingsView.swift @ 3bd04bd (공개 설정 · 안전 · 알림 · 화면 모드 · 팀 · 계정 · 처리방침 · 버전)
//
// 설정 화면(공용 한 벌 — §8-4 settings-common). 위에서 아래로: 공개 설정 → 안전(차단한 사람) → 알림(플랫폼 자리) → 화면 모드 → 팀(코드·공유) →
// 계정(이메일 · 로그아웃 · 계정 삭제 행) → 처리방침 → 버전. **이 화면은 계정 삭제를 부르지 않는다** — 행은 삭제 화면을 열기만 한다(소스 계약,
// AccountDeletionScreen 만 deleteAccount 를 부른다). 로그아웃은 확인을 한 번 거친다(isConfirmingSignOut — 껍데기가 확인 시트를 띄운다).
// 플랫폼 몫(알림 절 · 링크 열기 · 공유 시트 · 로그아웃 확인 대화상자)은 인자로 받는다 — Android 껍데기 androidApp …/screens/settings.
// 〔판 10 · WP-10〕 group(그룹 화면 문)이면 공개 설정 자리에 '순위 공개' — 판마다 '내 그룹 순위에 보이기'(지금 값 승계) · '전체 순위 공개'(처음 꺼짐,
//   전체 순위 문) + 대결 한 쌍. 저장 길은 스토어 한 곳(MeStore.setRankSwitch — 그룹 쪽 토큰 · 미니게임은 PATCH, 나머지는 set_rank_visibility).
// 〔판 10 · WP-17〕 안전 절 맨 위 '집중 모드' 스위치(가정 A-08 · SF-05 — 두 모드). 값 · 저장은 메시지 스토어 한 곳(myFocusMode · set_focus_mode RPC —
//   profiles PATCH 아님). 폰 조립만 [focus] 를 넘기고(Windows 동결 조립은 없음 → 판 9 그대로), 서버에 함수가 없으면(PGRST202) 줄이 숨는다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupPermissions
import com.yehsung.aingcheck.core.stores.me.CenterSettingsRowState
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.inviteCodeFailed
import com.yehsung.aingcheck.core.stores.me.isSavingRankSwitch
import com.yehsung.aingcheck.core.stores.me.rankSwitchValue
import com.yehsung.aingcheck.core.stores.me.rankSwitches
import com.yehsung.aingcheck.core.stores.me.setRankSwitch
import com.yehsung.aingcheck.core.stores.me.showsDuelGroupSwitch
import com.yehsung.aingcheck.core.stores.me.showsGlobalRankSwitches
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.stores.me.loadMyCenterIfNeeded
import com.yehsung.aingcheck.core.stores.me.privacyLoadFailed
import com.yehsung.aingcheck.core.stores.me.retrySettings
import com.yehsung.aingcheck.core.stores.me.setMiniGamePublic
import com.yehsung.aingcheck.core.stores.me.setTokenUsagePublic
import com.yehsung.aingcheck.core.stores.me.versionLine
import com.yehsung.aingcheck.core.stores.me.showsSignedInDevicesMenu
import com.yehsung.aingcheck.core.stores.me.signedInDeviceCountText
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleText
import com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.groupPhotosShown
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.foundation.layout.size
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.Role

/** 설정 화면이 껍데기에 맡기는 일(링크·공유·화면 이동·확인 대화상자). */
interface SettingsActions {
    fun openBlockedPeople()

    /** 계정 삭제 화면을 연다(삭제 자체는 그 화면의 [영구 삭제] 하나로만 나간다). */
    fun openAccountDeletion()

    /** 로그아웃 확인 대화상자를 띄운다(확인되면 껍데기가 `store.signOut()`). */
    fun confirmSignOut()

    /** 〔판 14 · A45〕 '로그인한 기기' 화면을 연다(껍데기가 없으면 아무것도 안 한다 — 메뉴는 목록을 받은 뒤에만 선다). */
    fun openSignedInDevices() {}

    /** 〔판 14 · A48〕 '내 주간 목표' 화면을 연다(줄은 서버 스위치가 켜졌거나 디버그 빌드일 때만 선다). */
    fun openWeeklyGoal() {}

    /** 〔판 16 다음 · A11〕 '시간 정해 두기' 화면을 연다(줄은 서버가 예약을 받을 때만 선다). */
    fun openFocusSchedule() {}

    fun openUrl(url: String)

    /** 팀 코드 공유(문장 하나 — MeText.inviteShareMessage). */
    fun share(text: String)
}

object SettingsTags {
    const val ACCOUNT_DELETION_ROW = "settings-account-deletion"
    const val SIGN_OUT = "settings-sign-out"
    const val VERSION = "settings-version"
    /** 〔B4〕 '근무' 묶음 설명 줄(폰만). */
    const val WORK_FOOTER = "settings-work-footer"
    const val PRIVACY_POLICY = "settings-privacy-policy"
    const val TERMS = "settings-terms"
    const val CENTER_ROW = "settings-center"

    /** 〔판 10 · WP-17〕 '집중 모드' 스위치. */
    const val FOCUS_MODE = "settings-focus-mode"

    /** 〔WP-19〕 그룹 절(group) · 코드 칸 · [초대 링크 보내기]. */
    const val GROUP_INVITE = "settings-group-invite"
    const val GROUP_INVITE_CODE = "settings-group-invite-code"
    const val GROUP_INVITE_SHARE = "settings-group-invite-share"

    /** 〔판 10〕 순위 공개 스위치(`settings-rank:token.global` 꼴). */
    fun rankSwitch(board: String, scope: String) = "settings-rank:$board.$scope"
    fun appearance(raw: String) = "settings-appearance:$raw"
}

/** 설정 화면 판정(순수). */
object SettingsRules {
    /** 팀 코드 칸: 코드 → 그대로 · 받았거나(코드 없음) 실패가 끝났으면 "—" · 아니면 불러오는 중. */
    fun inviteCodeText(code: String?, loaded: Boolean, failed: Boolean, isLoading: Boolean): String = when {
        code != null -> code
        loaded || (failed && !isLoading) -> "—"
        else -> MeText.loading
    }

    /** 계정 절 맨 위 이메일(프로필 → 저장된 로그인 이메일). 둘 다 없으면 줄을 만들지 않는다. */
    fun email(profileEmail: String?, storedEmail: String?): String? = profileEmail ?: storedEmail

    /** 계정 삭제 행을 누를 수 있는가 — 로그아웃·삭제가 도는 동안은 잠근다. */
    fun accountDeletionEnabled(isSigningOut: Boolean, isDeletingAccount: Boolean): Boolean = !isSigningOut && !isDeletingAccount

    /**
     * 〔판 10 · WP-19 → 판 13 소마 인계 A2〕 소속 센터 줄을 세울까. 조립이 켰고([enabled] — Android 만) · 그룹 화면 문이 닫혔으면(legacy) 판 9 그대로 세운다.
     * 문이 열리면 센터는 소마 그룹(서버 `app_config.soma_team_id` — 배지도 서버가 같은 기준으로 싣는다) 안에서만 쓰이므로(RG-01) 소마에 든 사람에게만 세운다.
     * 판정은 `team_mine.is_soma`(12-06 소마 깃발 `admin_managed` 를 끈 뒤에도 소마를 구분한다 — 대표 #E66514DA "구분은 해놔야돼").
     * `is_soma` 칸이 없는 옛 서버면 옛 깃발(`admin_managed`)로 접는다.
     */
    fun showsCenterRow(enabled: Boolean, groupWording: Boolean, groups: List<GroupSummary>): Boolean =
        enabled && (!groupWording || groups.any { it.isSoma ?: (it.adminManaged == true) })

    /**
     * 〔판 10 · WP-19〕 그룹 절 한 벌(그룹 화면 문이 열렸을 때). [group] = 고른 그룹(세션 프로필 `team_mine` 줄 — 바뀌면 바로 따라간다). 초대 시트와 같은
     * 권한 판정(`GroupPermissions.canShareInvite` — 서버가 invite 를 준 사람 · 운영자 관리 그룹 아님 · 정지 아님)일 때만 코드와 [공유] — 아니면 코드 칸 '—'.
     * 링크는 서버 값 그대로(◇38), 없으면 공유 글은 코드만 싣는다.
     */
    fun groupInvite(group: GroupSummary?, suspended: Boolean): GroupInviteRow {
        val name = group?.let { GroupManageText.displayName(it.name) } ?: MeText.noGroup
        val invite = group?.invite
        val code = invite?.code?.takeIf { it.isNotEmpty() }
        val shareable = group != null && invite != null && GroupPermissions.of(group, suspended).canShareInvite &&
            (code != null || !invite.link.isNullOrEmpty())
        return GroupInviteRow(
            name = name,
            codeText = if (shareable) code ?: "—" else "—",
            shareText = if (shareable) GroupManageText.shareText(group?.name, invite?.link, code) else null,
            photoPath = group?.photoPath,
            hasGroup = group != null,
        )
    }
}

/** 〔WP-19〕 설정 그룹 절의 값(이름 · 코드 칸 · 공유 글 — null 이면 [공유] 단추가 없다). */
data class GroupInviteRow(
    val name: String,
    val codeText: String,
    val shareText: String?,
    /** 〔판 13 · 그룹 사진 #16〕 이름 앞 24dp 표지(폰만 — [groupPhotosShown]). 그룹이 없으면 표지 없음([hasGroup]). */
    val photoPath: String? = null,
    val hasGroup: Boolean = false,
)

@Composable
fun SettingsScreen(
    store: MeStore,
    appearance: AppearanceStore,
    actions: SettingsActions,
    modifier: Modifier = Modifier,
    notifications: (@Composable () -> Unit)? = null,
    scrollable: Boolean = true,
    /** 이용약관 줄 · 소속 센터 줄(맥 SettingsLegalLinks · CenterSettingsRow). Android 경로만 켠다 — Windows 는 기능 동결이다. */
    showsTermsRow: Boolean = false,
    showsCenterRow: Boolean = false,
    /** 〔판 10 · WP-17〕 '집중 모드' 스위치의 주인(메시지 스토어 — 폰 조립만 넘긴다). null 이면 줄이 없다. */
    focus: MessagesStore? = null,
) {
    val colors = AingTheme.colors
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    // 〔WP-19〕 그룹 화면 문 · 내 그룹(소속 센터 줄 · 그룹 절 글자) — 켜는 날 · 소속이 바뀌면 다시 그린다.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    Column(
        modifier.background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
        verticalArrangement = Arrangement.spacedBy(AingDimens.space2),
    ) {
        PrivacySection(store)
        SafetySection(actions, focus)
        if (notifications != null) notifications()
        AppearanceSection(appearance)
        // 〔B4〕 폰: '근무' 묶음(주간 목표 줄 + 근무 설명 줄 — 지금 탭 근무 단추 아래에서 옮김). Windows 는 지금처럼 주간 목표 절만.
        if (LocalDesktopWording.current) store.weeklyGoal?.let { WeeklyGoalSection(it, actions) } else WorkSection(store.weeklyGoal, actions)
        TeamSection(store, actions)
        AccountSection(store, actions, SettingsRules.showsCenterRow(showsCenterRow, gate.groupWording, profile?.groups.orEmpty()))
        InsetGroup {
            GroupRow(divider = if (showsTermsRow) RowDivider.Card else RowDivider.None, onClick = { actions.openUrl(MeText.privacyPolicyURL) }, modifier = Modifier.testTag(SettingsTags.PRIVACY_POLICY)) {
                ChevronRowContent(MeText.privacyPolicy, trailingIcon = AppIcon.NorthEast)
            }
            if (showsTermsRow) {
                GroupRow(divider = RowDivider.None, onClick = { actions.openUrl(MeText.termsOfServiceURL) }, modifier = Modifier.testTag(SettingsTags.TERMS)) {
                    ChevronRowContent(MeText.termsOfService, trailingIcon = AppIcon.NorthEast)
                }
            }
        }
        Text(
            store.versionLine,
            style = MaterialTheme.typography.bodySmall,
            color = colors.label2,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = AingDimens.space4, bottom = AingDimens.space6).testTag(SettingsTags.VERSION),
        )
    }
}

@Composable
private fun PrivacySection(store: MeStore) {
    // 〔판 10〕 문이 열리면(켜는 날 · 숨김 쪽 Phase B) 순위 공개 절로 바꾼다. 닫히면 판 9 두 스위치 그대로.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    if (gate.groupsOpen) {
        RankSwitchesSection(store)
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(MeText.privacySection)
        InsetGroup {
            GroupRow(minHeight = AingDimens.rowHeightTwoLine) {
                ToggleRow(MeText.tokenPublicTitle, MeText.tokenPublicDetail, store.tokenUsagePublic, store.tokenUsagePublicLoaded, onCheckedChange = store::setTokenUsagePublic)
            }
            val tail = store.privacyLoadFailed || store.settingsNotice != null
            GroupRow(divider = if (tail) RowDivider.Card else RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
                ToggleRow(MeText.miniGamePublicTitle, MeText.miniGamePublicDetail, store.miniGamePublic, store.miniGamePublicLoaded, onCheckedChange = store::setMiniGamePublic)
            }
            if (store.privacyLoadFailed) {
                GroupRow(divider = if (store.settingsNotice != null) RowDivider.Card else RowDivider.None) {
                    LoadFailureRow(MeText.privacyLoadFailed, MeText.retry, isRetrying = store.isLoadingSettings) { store.retrySettings() }
                }
            }
            store.settingsNotice?.let { GroupRow(divider = RowDivider.None) { InlineNotice(it, NoticeKind.Error) } }
        }
    }
}

/** 〔판 10〕 순위 공개 절(group): 판마다 둘 + 대결 한 쌍. 값을 모르면 끈 채 잠근다(지어내지 않는다). */
@Composable
private fun RankSwitchesSection(store: MeStore) {
    val showsGlobal = store.showsGlobalRankSwitches
    val switches = store.rankSwitches
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(MeText.rankSection)
        RankBoardGroup(store, MeText.rankTokenHeader, RankBoardKind.token, MeText.rankTokenGroupDetail, MeText.rankGlobalDetail, showsGroup = true, showsGlobal)
        RankBoardGroup(store, MeText.rankMiniGameHeader, RankBoardKind.minigame, MeText.rankMiniGameGroupDetail, MeText.rankMiniGameGlobalDetail, showsGroup = true, showsGlobal)
        if (store.showsDuelGroupSwitch || showsGlobal) {
            RankBoardGroup(store, MeText.rankDuelHeader, RankBoardKind.duel, MeText.rankDuelGroupDetail, MeText.rankGlobalDetail, store.showsDuelGroupSwitch, showsGlobal)
        }
        val failures = buildList {
            if (store.privacyLoadFailed) add(MeText.privacyLoadFailed)
            if (switches?.loadFailed == true && switches.rank == null) add(MeText.rankSwitchesLoadFailed)
        }
        val notices = listOfNotNull(store.settingsNotice, switches?.notice)
        if (failures.isNotEmpty() || notices.isNotEmpty()) {
            InsetGroup {
                failures.forEachIndexed { index, text ->
                    val last = index == failures.lastIndex && notices.isEmpty()
                    GroupRow(divider = if (last) RowDivider.None else RowDivider.Card) {
                        LoadFailureRow(text, MeText.retry, isRetrying = store.isLoadingSettings || switches?.isLoading == true) {
                            store.retrySettings()
                            switches?.refreshIfStale()
                        }
                    }
                }
                notices.forEachIndexed { index, text ->
                    GroupRow(divider = if (index == notices.lastIndex) RowDivider.None else RowDivider.Card) { InlineNotice(text, NoticeKind.Error) }
                }
            }
        }
    }
}

@Composable
private fun RankBoardGroup(
    store: MeStore,
    header: String,
    board: String,
    groupDetail: String,
    globalDetail: String,
    showsGroup: Boolean,
    showsGlobal: Boolean,
) {
    val colors = AingTheme.colors
    if (!showsGroup && !showsGlobal) return
    Text(header, style = MaterialTheme.typography.labelLarge, color = colors.label2, modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin))
    InsetGroup {
        if (showsGroup) {
            val value = store.rankSwitchValue(board, RankScope.group)
            GroupRow(divider = if (showsGlobal) RowDivider.Card else RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
                ToggleRow(
                    MeText.rankGroupTitle, groupDetail, value == true, value != null && !store.isSavingRankSwitch(board, RankScope.group),
                    onCheckedChange = { store.setRankSwitch(board, RankScope.group, it) },
                    modifier = Modifier.testTag(SettingsTags.rankSwitch(board, RankScope.group)),
                )
            }
        }
        if (showsGlobal) {
            val value = store.rankSwitchValue(board, RankScope.global)
            GroupRow(divider = RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
                ToggleRow(
                    MeText.rankGlobalTitle, globalDetail, value == true, value != null && !store.isSavingRankSwitch(board, RankScope.global),
                    onCheckedChange = { store.setRankSwitch(board, RankScope.global, it) },
                    modifier = Modifier.testTag(SettingsTags.rankSwitch(board, RankScope.global)),
                )
            }
        }
    }
}

/**
 * 안전: 차단한 사람(되돌리는 자리는 여기 하나 — 목록과 해제는 메시지 스토어가 쥔다).
 * 〔판 10 · WP-17〕 [focus] 가 있고 이 폰에서 끌 수 있으면 맨 위 '집중 모드' 스위치(값을 모르면 끈 채 잠근다 — 지어내지 않는다 · 저장 중에도 잠근다).
 */
@Composable
private fun SafetySection(actions: SettingsActions, focus: MessagesStore?) {
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(MeText.safetySection)
        if (focus != null && focus.showsFocusModeSwitch) {
            InsetGroup {
                val value = focus.myFocusMode
                val notice = focus.focusModeNotice
                // 〔A11〕 서버가 예약을 받으면 바로 아래 '시간 정해 두기' 줄 · 예약으로 켜져 있으면 설명 자리가 '정한 시간이라 7:00까지 켜져 있어요'.
                val showsSchedule = focus.focusScheduleAvailable == true
                GroupRow(divider = if (notice != null || showsSchedule) RowDivider.Card else RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
                    ToggleRow(
                        MessagesFocusText.settingsTitle, focus.focusScheduleDetail() ?: MessagesFocusText.settingsDetail, value == true,
                        value != null && !focus.isSavingFocusMode,
                        onCheckedChange = { focus.setMyFocusMode(it) },
                        modifier = Modifier.testTag(SettingsTags.FOCUS_MODE),
                    )
                }
                if (showsSchedule) {
                    GroupRow(
                        divider = if (notice != null) RowDivider.Card else RowDivider.None,
                        onClick = actions::openFocusSchedule,
                        modifier = Modifier.testTag(FocusScheduleTags.ROW),
                    ) {
                        ChevronRowContent(FocusScheduleText.row, FocusScheduleText.summary(focus.focusSchedule))
                    }
                }
                notice?.let { GroupRow(divider = RowDivider.None) { InlineNotice(it, NoticeKind.Error) } }
            }
        }
        InsetGroup {
            GroupRow(divider = RowDivider.None, onClick = actions::openBlockedPeople) {
                ChevronRowContent(BlockReportText.blockedListTitle, BlockReportText.blockedListMenuDetail)
            }
        }
    }
}

/** 화면 모드: 다크(기본) · 라이트 · 시스템 — 고른 행에 체크. 행 전체가 누름 영역(44 이상). */
@Composable
private fun AppearanceSection(appearance: AppearanceStore) {
    val colors = AingTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(AppearanceText.section)
        InsetGroup {
            AppearanceText.modes.forEachIndexed { index, mode ->
                val selected = appearance.mode == mode
                GroupRow(
                    divider = if (index == AppearanceText.modes.lastIndex) RowDivider.None else RowDivider.Inset(AingDimens.cardPadding + 24.dp + AingDimens.space3),
                    onClick = { appearance.select(mode) },
                    modifier = Modifier.testTag(SettingsTags.appearance(mode.storedValue)).semantics { this.selected = selected },
                ) {
                    AingIcon(AppearanceText.icon(mode), contentDescription = null, tint = if (selected) colors.accent else colors.label2)
                    Text(AppearanceText.title(mode), style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                    AingIcon(AppIcon.Check, contentDescription = null, tint = if (selected) colors.accent else androidx.compose.ui.graphics.Color.Transparent)
                }
            }
        }
        Text(AppearanceText.widgetNote, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin))
    }
}

@Composable
private fun TeamSection(store: MeStore, actions: SettingsActions) {
    // 〔판 10 · WP-19〕 그룹 화면 문이 열리면 그룹 절(고른 그룹의 서버 초대 링크) — 닫힌 동안(legacy)은 아래 판 9 팀 절 그대로.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    if (gate.groupWording) {
        GroupInviteSection(store, actions, gate.isSuspended)
        return
    }
    val colors = AingTheme.colors
    val code = store.inviteCode
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(MeText.teamSection)
        InsetGroup {
            GroupRow {
                Text(store.teamName ?: MeText.noTeam, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            }
            GroupRow(divider = if (store.inviteCodeFailed || code != null) RowDivider.Card else RowDivider.None) {
                Text(MeText.inviteCodeTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.weight(1f))
                val text = SettingsRules.inviteCodeText(code, store.inviteCodeLoaded, store.inviteCodeFailed, store.isLoadingSettings)
                Text(text, style = if (code != null) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyMedium, color = if (code != null) colors.label else colors.label2)
            }
            if (store.inviteCodeFailed) {
                GroupRow(divider = if (code != null) RowDivider.Card else RowDivider.None) {
                    LoadFailureRow(MeText.inviteCodeMissing, MeText.retry, isRetrying = store.isLoadingSettings) { store.retrySettings() }
                }
            }
            if (code != null) {
                GroupRow(divider = RowDivider.None) {
                    FilledTonalButton(onClick = { actions.share(MeText.inviteShareMessage(store.teamName, code)) }, modifier = Modifier.fillMaxWidth()) {
                        AingIcon(AppIcon.IosShare, contentDescription = null, size = 18.dp)
                        Spacer(Modifier.width(6.dp))
                        Text(MeText.inviteCodeShare)
                    }
                }
            }
        }
    }
}

/** 〔판 10 · WP-19〕 그룹 절(group): 고른 그룹 이름 · 초대 코드(권한 없으면 '—') · [초대 링크 보내기](서버 링크 그대로). 절 모양은 판 9 팀 절과 같다. */
@Composable
private fun GroupInviteSection(store: MeStore, actions: SettingsActions, suspended: Boolean) {
    val colors = AingTheme.colors
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    val row = SettingsRules.groupInvite(profile?.selectedGroup, suspended)
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2), modifier = Modifier.testTag(SettingsTags.GROUP_INVITE)) {
        SectionTitle(MeText.groupSection)
        InsetGroup {
            GroupRow {
                // 〔판 13 · 그룹 사진 #16〕 폰만(Windows 는 앞머리가 없어 지금 줄 그대로). 줄 글자가 이름 — 표지 말은 숨김.
                if (row.hasGroup && groupPhotosShown()) GroupPhotoIcon(row.photoPath, row.name, 24.dp)
                Text(row.name, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            }
            GroupRow(divider = if (row.shareText != null) RowDivider.Card else RowDivider.None) {
                Text(MeText.groupInviteCodeTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.weight(1f))
                val known = row.codeText != "—"
                Text(
                    row.codeText,
                    style = if (known) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyMedium,
                    color = if (known) colors.label else colors.label2,
                    modifier = Modifier.testTag(SettingsTags.GROUP_INVITE_CODE),
                )
            }
            row.shareText?.let { text ->
                GroupRow(divider = RowDivider.None) {
                    FilledTonalButton(onClick = { actions.share(text) }, modifier = Modifier.fillMaxWidth().testTag(SettingsTags.GROUP_INVITE_SHARE)) {
                        AingIcon(AppIcon.IosShare, contentDescription = null, size = 18.dp)
                        Spacer(Modifier.width(6.dp))
                        Text(GroupManageText.shareLink)
                    }
                }
            }
        }
    }
}

/**
 * 〔판 14 · A48〕 주간 목표 절 — '내 주간 목표 · 주 30시간 ›'. 받았고(함수 있음) 서버 스위치가 켜졌을 때만(디버그 빌드는 꺼져 있어도).
 * 출시 빌드에서 스위치가 꺼져 있으면 절 자체가 없다 — 지금 설정 화면과 같다.
 */
@Composable
private fun WeeklyGoalSection(goal: WeeklyGoalStore, actions: SettingsActions) {
    LaunchedEffect(goal) { goal.settingsDidAppear() }
    if (!goal.showsSettingsRow) return
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(WeeklyGoalText.sectionTitle)
        InsetGroup {
            GroupRow(divider = RowDivider.None, onClick = actions::openWeeklyGoal, modifier = Modifier.testTag(WeeklyGoalTags.ROW)) {
                ChevronRowContent(WeeklyGoalText.rowTitle, goal.rowValue)
            }
        }
    }
}

/**
 * 〔B4 · 대표 #d_4ipI2nzxoLHP〕 폰 설정 '근무' 묶음: 머리 '근무' → (서버 스위치가 켜졌으면) '내 주간 목표 · 주 30시간 ›' → 설명 줄 둘(type13 label2).
 * 설명 줄은 지금 탭 근무 단추 아래에 있던 폰 · 맥 · PC 근무 안내다(두 폰 같은 자리 · 같은 글).
 */
@Composable
private fun WorkSection(goal: WeeklyGoalStore?, actions: SettingsActions) {
    val colors = AingTheme.colors
    goal?.let { LaunchedEffect(it) { it.settingsDidAppear() } }
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(NowText.settingsWorkSection)
        if (goal?.showsSettingsRow == true) {
            InsetGroup {
                GroupRow(divider = RowDivider.None, onClick = actions::openWeeklyGoal, modifier = Modifier.testTag(WeeklyGoalTags.ROW)) {
                    ChevronRowContent(WeeklyGoalText.rowTitle, goal.rowValue)
                }
            }
        }
        Column(Modifier.padding(horizontal = 4.dp).testTag(SettingsTags.WORK_FOOTER), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            for (line in NowText.settingsWorkFooter) Text(line, style = AingType.type13, color = colors.label2)
        }
    }
}

/** 소속 센터(읽기 전용 — 피커도 버튼도 없다, 맥 `CenterSettingsRow`). 값은 줄이지 않고 설명이 접힌다. 아직 모르면 이 줄이 묻는다(복구 경로). */
@Composable
private fun CenterRow(store: MeStore) {
    val colors = AingTheme.colors
    LaunchedEffect(store) { store.loadMyCenterIfNeeded() }
    val state = CenterSettingsRowState.of(store.centerLoaded, store.centerServerValue)
    GroupRow(minHeight = AingDimens.rowHeightTwoLine, modifier = Modifier.testTag(SettingsTags.CENTER_ROW)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(CenterSettingsRowState.title, style = MaterialTheme.typography.bodyLarge, color = colors.label)
            Text(state.caption, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        Spacer(Modifier.width(AingDimens.space2))
        Text(
            state.value,
            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold),
            color = colors.label,
            maxLines = 1,
            modifier = Modifier.semantics { contentDescription = "${CenterSettingsRowState.title} ${state.value}" },
        )
    }
}

/** 계정: 이메일 · [로그아웃](확인 대화상자) · 계정 삭제 행(글자만 빨강 — 로그아웃보다 한 단 낮은 무게, 시트만 연다). */
@Composable
private fun AccountSection(store: MeStore, actions: SettingsActions, showsCenterRow: Boolean) {
    val colors = AingTheme.colors
    val session = store.context.sessionStore
    Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        SectionTitle(MeText.accountSection)
        InsetGroup {
            SettingsRules.email(session.profile?.email, session.storedEmail)?.let { email ->
                GroupRow { Text(email, style = MaterialTheme.typography.bodyMedium, color = colors.label2) }
            }
            if (showsCenterRow) CenterRow(store)
            // 〔판 14 · A45〕 목록을 한 번이라도 받았고 서버에 함수가 있을 때만(되돌린 서버 · 망 실패면 숨김).
            if (store.showsSignedInDevicesMenu) {
                GroupRow(onClick = actions::openSignedInDevices, modifier = Modifier.testTag(SignedInDevicesTags.MENU_ROW)) {
                    ChevronRowContent(SignedInDeviceText.menuTitle, store.signedInDeviceCountText)
                }
            }
            if (LocalPhoneDesign.current) {
                // 〔새 디자인 4단계 · §7〕 폰: 로그아웃 = 계정 칸 안 빨간 글 줄(type16 danger · 왼쪽 정렬 — 옛 토널 단추). 누르면 같은 확인 시트 ·
                // 도는 동안 '로그아웃 중' + 도는 표시 · 누름 막음. 계정 삭제 줄(빨간 글 + ›) 바로 위. 꼬리표 그대로. Windows 는 옛 단추.
                val signingOut = store.isSigningOut
                GroupRow(
                    onClick = if (signingOut) null else actions::confirmSignOut,
                    modifier = Modifier.testTag(SettingsTags.SIGN_OUT).semantics {
                        role = Role.Button
                        if (signingOut) disabled()
                    },
                ) {
                    if (signingOut) CircularProgressIndicator(Modifier.size(16.dp), color = colors.danger, strokeWidth = 2.dp)
                    Text(if (signingOut) MeText.signingOut else MeText.signOut, style = AingType.type16, color = colors.danger, modifier = Modifier.weight(1f))
                }
            } else {
                GroupRow {
                    FilledTonalButton(
                        onClick = actions::confirmSignOut,
                        enabled = !store.isSigningOut,
                        modifier = Modifier.fillMaxWidth().testTag(SettingsTags.SIGN_OUT),
                    ) { Text(if (store.isSigningOut) MeText.signingOut else MeText.signOut, color = colors.danger) }
                }
            }
            val enabled = SettingsRules.accountDeletionEnabled(store.isSigningOut, store.isDeletingAccount)
            GroupRow(
                divider = RowDivider.None,
                onClick = if (enabled) actions::openAccountDeletion else null,
                modifier = Modifier.testTag(SettingsTags.ACCOUNT_DELETION_ROW),
            ) {
                ChevronRowContent(MeText.deleteAccount, titleColor = if (enabled) colors.danger else colors.label3Text)
            }
        }
    }
}

/** 화면 맨 위 제목 한 줄(시트 대신 화면으로 열 때 껍데기가 쓴다). */
@Composable
fun SettingsTitle(modifier: Modifier = Modifier) {
    Text(MeText.settingsTitle, style = MaterialTheme.typography.titleMedium, color = AingTheme.colors.label, modifier = modifier.padding(vertical = 12.dp))
}
