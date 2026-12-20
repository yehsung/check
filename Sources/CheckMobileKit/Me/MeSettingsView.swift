#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI
import UIKit

/// 설정: 공개 설정 · 알림(푸시 코디네이터 — 시스템 권한 · 알림 켜기 · 종류별 3토글) · 화면 모드 · 팀 코드 공유 · 로그아웃 · 계정 삭제 · 버전.
///
/// w15 정돈: 절마다 인셋 그룹 한 장 안의 행(구분선 0.5pt) · 토글은 **파랑**(초록은 근무 중·달성 전용 — w14 비평 30) · 알림 권한을
/// 아직 정하지 않았거나 꺼져 있으면 종류별 토글은 **꺼진 모양으로** 흐리게 선다(켜진 채 흐린 모양이 '켜졌는데 고장'처럼 읽혔다) ·
/// 채운 버튼은 [알림 켜기] 하나(팀 코드 공유는 틴트) · 맨 아래 버전 줄은 탭 막대와 띄운다.
///
/// 계정 삭제(앱스토어 5.1.1(v)): 계정 절 맨 아래 빨간 글자 행 하나 — 누르면 시트(`MeAccountDeletionSheet`)가 무엇이 지워지는지 ·
/// 되돌릴 수 없음 · 비밀번호 재입력 · [영구 삭제] 를 묻는다. **이 화면은 삭제를 부르지 않는다**(시트만 부른다 — 소스 계약).
struct MeSettingsView: View {
    let store: MeStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var confirmingSignOut = false
    @State private var showsAccountDeletion = false

    var body: some View {
        ScrollViewReader { proxy in
            content
                .onAppear {
                    if let target = MeDemoHooks.scrollTarget() {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(target, anchor: .bottom) }
                    }
                }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.space2) {
                if let groups = store.context.links.groups, groups.isVisible {
                    // 1.0.20 명세 12-4: 그룹 모드면 공개 설정 자리에 '순위 공개'(판마다 둘 + 대결 한 쌍). 닫히면 판 9 두 스위치 그대로.
                    rankSection(groups)
                } else {
                    privacySection
                }
                safetySection
                pushSection
                appearanceSection
                    .id("appearance")
                // 〔B4〕 '근무' 묶음 — 지금 탭 근무 단추 아래에 있던 폰 · 맥 · PC 근무 설명(안드로이드와 같은 자리: 화면 모드 뒤 · 팀 앞).
                workSection
                    .id("work")
                if store.context.links.groups?.isVisible != true {
                    // 1.0.20 명세 13: 그룹 모드에서는 '팀' 절을 뺀다(초대는 그룹 초대 시트에서 — DV-14).
                    teamSection
                        .id("team")
                }
                accountSection
                policyRow
                Text(store.versionLine)
                    .font(MobileTheme.type13)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label2)
                    .frame(maxWidth: .infinity)
                    .padding(.top, MobileTheme.space4)
                    .padding(.bottom, MobileTheme.space6)
                    .id("version")
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await store.loadSettings() }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(MeText.settingsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            store.settingsDidAppear()
            store.context.links.messages?.focusSettingsDidAppear()
            refreshAuthorization()
        }
        .onDisappear {
            store.settingsDidDisappear()
            store.context.links.messages?.focusSettingsDidDisappear()
        }
        .onChange(of: scenePhase) { _, phase in
            // 설정 앱에서 알림을 켜고 돌아오면 바로 반영한다.
            if phase == .active { refreshAuthorization() }
        }
        // 〔새 디자인 §10 · C20〕 로그아웃 확인 = 아래 확인 시트. 문구 · 결과 그대로.
        // 〔1.0.27 · 9번〕 근무 중이면 세 갈래(근무도 끝내고 · 근무는 두고 · 취소) — `MeSignOutConfirm`.
        .sheet(isPresented: $confirmingSignOut) {
            MeSignOutConfirm(store: store, cancelTitle: "취소") { confirmingSignOut = false }
        }
        // 계정 삭제는 확인 대화상자가 아니라 **시트**다 — 지워지는 것의 목록과 비밀번호 입력이 들어가야 하고, 기권 확인과 같은 이유로
        // 알림창의 재질·시스템 빨강을 피한다(`AingConfirmSheet` 주석). 도는 중에는 시트가 닫히지 않는다.
        .sheet(isPresented: $showsAccountDeletion) {
            MeAccountDeletionSheet(store: store) { showsAccountDeletion = false }
        }
        #if DEBUG
        .task {
            // 데모 캡처(`-AingCheckDemoAccountDeletion apple|google`): 계정 삭제 시트를 바로 연다.
            guard store.context.isDemo, ProcessInfo.processInfo.arguments.contains("-AingCheckDemoAccountDeletion") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            showsAccountDeletion = true
        }
        .task {
            // 데모 캡처(`-AingCheckDemoSettingsPush devices`): 기기 목록을 받은 뒤 '로그인한 기기' 화면을 쌓는다.
            let args = ProcessInfo.processInfo.arguments
            guard store.context.isDemo else { return }
            guard let index = args.firstIndex(of: "-AingCheckDemoSettingsPush"), args.indices.contains(index + 1) else { return }
            try? await Task.sleep(for: .milliseconds(900))
            switch args[index + 1] {
            case "devices": store.context.router.push(MeDestination.signedInDevices, on: .me)
            case "weeklygoal": store.context.router.push(MeDestination.weeklyGoal, on: .me)
            default: break
            }
        }
        .task {
            // 데모 캡처(`-AingCheckDemoConfirm signout`): 로그아웃 확인 시트(§10 · C20)를 연다. 출시 빌드엔 없다.
            let args = ProcessInfo.processInfo.arguments
            guard store.context.isDemo, let index = args.firstIndex(of: "-AingCheckDemoConfirm"),
                  args.indices.contains(index + 1), args[index + 1] == "signout" else { return }
            try? await Task.sleep(for: .milliseconds(600))
            confirmingSignOut = true
        }
        #endif
    }

    // MARK: 공개

    private var privacySection: some View {
        section(MeText.privacySection) {
            InsetGroup {
                GroupRow(divider: .inset(MobileTheme.cardPadding), minHeight: MobileTheme.rowHeightTwoLine) {
                    toggleRow(
                        title: MeText.tokenPublicTitle,
                        detail: MeText.tokenPublicDetail,
                        isOn: Binding(get: { store.tokenUsagePublic }, set: { store.setTokenUsagePublic($0) }),
                        enabled: store.tokenUsagePublicLoaded
                    )
                }
                GroupRow(divider: store.privacyLoadFailed || store.settingsNotice != nil ? .inset(MobileTheme.cardPadding) : .none, minHeight: MobileTheme.rowHeightTwoLine) {
                    toggleRow(
                        title: MeText.miniGamePublicTitle,
                        detail: MeText.miniGamePublicDetail,
                        isOn: Binding(get: { store.miniGamePublic }, set: { store.setMiniGamePublic($0) }),
                        enabled: store.miniGamePublicLoaded
                    )
                }
                if store.privacyLoadFailed {
                    GroupRow(divider: store.settingsNotice != nil ? .inset(MobileTheme.cardPadding) : .none) {
                        loadFailureRow(MeText.privacyLoadFailed)
                    }
                }
                if let notice = store.settingsNotice {
                    GroupRow(divider: .none) {
                        InlineNotice(text: notice, kind: .error)
                    }
                }
            }
        }
    }

    // MARK: 순위 공개(1.0.20 · 그룹 모드)

    /// 판마다 '내 그룹 순위에 보이기' · '전체 순위 공개' + 대결 한 쌍. 토큰 · 미니게임 그룹 쪽은 지금 PATCH(값 승계), 나머지는
    /// `set_rank_visibility`(그룹 스토어 한 곳). 값을 모르면 끈 채 잠근다.
    private func rankSection(_ groups: GroupsStore) -> some View {
        let showsGlobal = groups.showsGlobalRankSwitches
        var failures: [String] = []
        if store.privacyLoadFailed { failures.append(MeText.privacyLoadFailed) }
        if groups.rankSwitchesLoadFailed, groups.rankSwitches == nil { failures.append(MeText.rankSwitchesLoadFailed) }
        let notices = [store.settingsNotice, groups.rankNotice].compactMap { $0 }
        return section(MeText.rankSection) {
            rankBoard(groups, header: MeText.rankTokenHeader, board: .token, groupDetail: MeText.rankTokenGroupDetail,
                      globalDetail: MeText.rankGlobalDetail, showsGroup: true, showsGlobal: showsGlobal)
            rankBoard(groups, header: MeText.rankMiniGameHeader, board: .minigame, groupDetail: MeText.rankMiniGameGroupDetail,
                      globalDetail: MeText.rankMiniGameGlobalDetail, showsGroup: true, showsGlobal: showsGlobal)
            if groups.showsDuelGroupSwitch || showsGlobal {
                rankBoard(groups, header: MeText.rankDuelHeader, board: .duel, groupDetail: MeText.rankDuelGroupDetail,
                          globalDetail: MeText.rankGlobalDetail, showsGroup: groups.showsDuelGroupSwitch, showsGlobal: showsGlobal)
            }
            if !failures.isEmpty || !notices.isEmpty {
                InsetGroup {
                    ForEach(Array(failures.enumerated()), id: \.offset) { index, text in
                        GroupRow(divider: index == failures.count - 1 && notices.isEmpty ? .none : .inset(MobileTheme.cardPadding)) {
                            LoadFailureRow(text, isRetrying: store.isLoadingSettings) {
                                store.retrySettings()
                                groups.needs(.rankSwitches)
                            }
                        }
                    }
                    ForEach(Array(notices.enumerated()), id: \.offset) { index, text in
                        GroupRow(divider: index == notices.count - 1 ? .none : .inset(MobileTheme.cardPadding)) {
                            InlineNotice(text: text, kind: .error)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rankBoard(_ groups: GroupsStore, header: String, board: RankBoardKind, groupDetail: String, globalDetail: String,
                           showsGroup: Bool, showsGlobal: Bool) -> some View {
        if showsGroup || showsGlobal {
            Text(header)
                .font(MobileTheme.type13Strong)
                .foregroundStyle(MobileTheme.label2)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            InsetGroup {
                if showsGroup {
                    let value = rankGroupValue(groups, board)
                    GroupRow(divider: showsGlobal ? .inset(MobileTheme.cardPadding) : .none, minHeight: MobileTheme.rowHeightTwoLine) {
                        toggleRow(
                            title: MeText.rankGroupTitle,
                            detail: groupDetail,
                            isOn: Binding(get: { value == true }, set: { on in setRankGroup(groups, board, on) }),
                            enabled: value != nil && !groups.isSavingRankSwitch(board, .group)
                        )
                    }
                }
                if showsGlobal {
                    let value = groups.rankSwitchValue(board, .global)
                    GroupRow(divider: .none, minHeight: MobileTheme.rowHeightTwoLine) {
                        toggleRow(
                            title: MeText.rankGlobalTitle,
                            detail: globalDetail,
                            isOn: Binding(get: { value == true }, set: { on in Task { await groups.setRankSwitch(board, .global, on) } }),
                            enabled: value != nil && !groups.isSavingRankSwitch(board, .global)
                        )
                    }
                }
            }
        }
    }

    /// '내 그룹 순위에 보이기' 값 — 토큰 · 미니게임은 지금 profiles 값(PATCH 와 같은 칸 · 값 승계), 대결은 `my_account.rank`.
    private func rankGroupValue(_ groups: GroupsStore, _ board: RankBoardKind) -> Bool? {
        switch board {
        case .token: return store.tokenUsagePublicLoaded ? store.tokenUsagePublic : nil
        case .minigame: return store.miniGamePublicLoaded ? store.miniGamePublic : nil
        default: return groups.rankSwitchValue(board, .group)
        }
    }

    private func setRankGroup(_ groups: GroupsStore, _ board: RankBoardKind, _ on: Bool) {
        switch board {
        case .token: store.setTokenUsagePublic(on)
        case .minigame: store.setMiniGamePublic(on)
        default: Task { await groups.setRankSwitch(board, .group, on) }
        }
    }

    // MARK: 안전(차단한 사람)

    /// 앱스토어 심사 지침 1.2 는 **차단한 사람을 되돌릴 수 있는 자리**를 요구한다 — 대화 화면에서 차단하고,
    /// 푸는 곳은 여기 하나다. 목록과 해제는 메시지 스토어가 쥔다(이 화면은 밀어 넣기만 한다).
    private var safetySection: some View {
        section(MeText.safetySection) {
            focusModeRows
            InsetGroup {
                GroupRow(divider: .none, padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
                    Button {
                        store.context.router.push(MeDestination.blocked, on: .me)
                    } label: {
                        HStack(spacing: MobileTheme.space3) {
                            Text(BlockReportText.blockedListTitle)
                                .font(MobileTheme.type16)
                                .foregroundStyle(MobileTheme.label)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MobileTheme.space2)
                            Text(BlockReportText.blockedListMenuDetail)
                                .font(MobileTheme.type15)
                                .foregroundStyle(MobileTheme.label2)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(MobileTheme.label3)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    /// 〔1.0.25 · A03 #d_vkfEbEcxfnMp〕 '안전' 절 맨 위 '집중 모드' 스위치(안드로이드 판 10 `SafetySection` 과 같은 자리 · 글).
    /// 이 폰에서 끌 수 있을 때만 선다(`MessagesStore.canToggleFocusMode`). 값을 모르면 끈 채 잠근다(지어내지 않는다) · 저장 중에도 잠근다.
    /// 실패 · 거절이면 아래 한 줄. 켜고 끄는 길은 `set_focus_mode` 하나(profiles PATCH 아님).
    @ViewBuilder
    private var focusModeRows: some View {
        if let messages = store.context.links.messages, messages.canToggleFocusMode {
            let value = messages.myFocusMode
            let notice = messages.focusModeNotice
            // 〔1.0.27 · A11〕 서버가 예약을 받을 때(스위치 `focus_schedule_on` 켜짐)만 '시간 정해 두기' 줄.
            let showsSchedule = messages.focusScheduleAvailable == true
            InsetGroup {
                GroupRow(divider: notice == nil && !showsSchedule ? .none : .inset(MobileTheme.cardPadding), minHeight: MobileTheme.rowHeightTwoLine) {
                    toggleRow(
                        title: MessagesFocusText.settingsTitle,
                        // 예약으로 켜져 있으면 설명 자리가 '정한 시간이라 7:00까지 켜져 있어요'(이 줄에만 — 지금 탭 '집중 중' 단추는 그대로).
                        detail: messages.focusScheduleDetail(now: store.context.clock.now()) ?? MessagesFocusText.settingsDetail,
                        isOn: Binding(get: { value == true }, set: { on in Task { await messages.setMyFocusMode(on) } }),
                        enabled: value != nil && !messages.isSavingFocusMode
                    )
                }
                if showsSchedule {
                    focusScheduleRow(messages, dividerBelow: notice != nil)
                }
                if let notice {
                    GroupRow(divider: .none) {
                        InlineNotice(text: notice, kind: .error)
                    }
                }
            }
        }
    }

    /// 〔1.0.27 · A11〕 집중 모드 줄 바로 아래 '시간 정해 두기 · 평일 22:00 ~ 7:00 ›'(한 단계 안 — 누르면 정하는 화면).
    private func focusScheduleRow(_ messages: MessagesStore, dividerBelow: Bool) -> some View {
        GroupRow(divider: dividerBelow ? .inset(MobileTheme.cardPadding) : .none, padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
            Button {
                store.context.router.push(MeDestination.focusSchedule, on: .me)
            } label: {
                HStack(spacing: MobileTheme.space3) {
                    Text(FocusScheduleText.row)
                        .font(MobileTheme.type16)
                        .foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MobileTheme.space2)
                    Text(FocusScheduleText.summary(messages.focusSchedule))
                        .font(MobileTheme.type15)
                        .foregroundStyle(MobileTheme.label2)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.label3)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
    }

    // MARK: 알림

    /// 알림: 권한 상태 · 권한 요청(알림 켜기) · 설정 앱 · 종류별 3토글 — 전부 푸시 코디네이터 공개 API(나 탭은 따로 저장하지 않는다).
    /// 토글은 권한이 있고 서버값을 알 때만 켠다. 저장은 코디네이터가 직렬로 보내므로 저장 중에도 다른 토글을 누를 수 있다.
    /// 권한이 없으면(미결정 · 꺼짐) 토글은 **꺼진 모양**으로 보인다 — 알림이 오지 않는다는 사실 그대로(서버 선호값은 건드리지 않는다).
    @ViewBuilder
    private var pushSection: some View {
        if let push = store.push {
            let authorization = push.authorization
            let togglesEnabled = authorization.allowsDelivery && push.knowsPrefs
            section(MeText.pushSection) {
                InsetGroup {
                    GroupRow(divider: .inset(MobileTheme.cardPadding), minHeight: MobileTheme.rowHeightTwoLine) {
                        VStack(alignment: .leading, spacing: MobileTheme.space3) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: authorization.allowsDelivery ? "bell.badge.fill" : "bell.slash.fill")
                                    .foregroundStyle(authorization.allowsDelivery ? MobileTheme.accent : MobileTheme.label2)
                                    .frame(minWidth: 22)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(authorization.meTitle)
                                        .font(MobileTheme.type16Strong)
                                        .foregroundStyle(MobileTheme.label)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let detail = authorization.meDetail {
                                        Text(detail)
                                            .font(MobileTheme.type13)
                                            .foregroundStyle(MobileTheme.label2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer(minLength: 0)
                                if push.isSavingPrefs {
                                    ProgressView()
                                        .accessibilityLabel(Text("알림 설정 저장 중"))
                                }
                            }
                            .accessibilityElement(children: .combine)
                            switch authorization {
                            case .notDetermined:
                                AingButton(PushText.settingsEnable, systemImage: "bell.badge", kind: .filled, size: .md, fillsWidth: true,
                                           isBusy: push.isRequestingAuthorization) {
                                    Task { await push.enableNotifications() }
                                }
                            case .denied, .provisional:
                                AingButton(MeText.openSystemSettings, kind: .tinted, size: .md, fillsWidth: true) {
                                    push.openSystemSettings()
                                }
                            case .unknown, .authorized, .ephemeral:
                                EmptyView()
                            }
                        }
                    }
                    // 끌 수 있는 종류만(근무 확인은 끌 수 없다 — 서버가 키를 받지 않는다). 그룹 대화방 문이 열렸으면 '그룹 대화방' 줄이,
                    // 〔1.0.25 · B02〕 그룹 문이 열렸으면 '가입 요청' · '가입 결과' 줄이 더 선다. 대결 신청 여덟은 늘 선다.
                    let kinds = PushKind.settingsRows(teamChatOpen: store.context.links.groups?.teamChatOpen == true,
                                                      groupsOpen: store.context.links.groups?.joinPushOpen == true)
                    ForEach(Array(kinds.enumerated()), id: \.element) { index, kind in
                        let isLast = index == kinds.count - 1 && !(!push.knowsPrefs && authorization.allowsDelivery) && push.prefsNotice == nil
                        GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding), minHeight: MobileTheme.rowHeightTwoLine) {
                            toggleRow(
                                title: kind.settingTitle,
                                detail: MeText.pushDetail(kind),
                                isOn: Binding(
                                    get: { togglesEnabled && push.isEnabled(kind) },
                                    set: { enabled in Task { await push.setPreference(kind, enabled: enabled) } }
                                ),
                                enabled: togglesEnabled
                            )
                        }
                    }
                    if !push.knowsPrefs, authorization.allowsDelivery {
                        GroupRow(divider: push.prefsNotice == nil ? .none : .inset(MobileTheme.cardPadding)) {
                            InlineNotice(text: MeText.pushPrefsUnknown, kind: .info)
                        }
                    }
                    if let notice = push.prefsNotice {
                        GroupRow(divider: .none) {
                            InlineNotice(text: notice, kind: .error)
                        }
                    }
                }
            }
        }
    }

    // MARK: 화면 모드

    /// 시스템 설정 따르기(기본) · 라이트 · 다크 — 고른 행에 체크. 행 전체가 44pt 이상 누름 영역이고, 큰 글자에서는 제목이 줄바꿈한다.
    /// 알림 절 바로 아래(이 기기에 딸린 설정끼리), 계정에 딸린 팀 · 계정 절 위에 둔다.
    private var appearanceSection: some View {
        section(MeText.appearanceSection, footer: MeText.appearanceWidgetNote) {
            InsetGroup {
                ForEach(Array(MobileAppearanceMode.allCases.enumerated()), id: \.element) { index, mode in
                    appearanceRow(mode, isLast: index == MobileAppearanceMode.allCases.count - 1)
                }
            }
        }
    }

    private func appearanceRow(_ mode: MobileAppearanceMode, isLast: Bool) -> some View {
        let isSelected = store.appearanceMode == mode
        return Button {
            store.selectAppearance(mode)
        } label: {
            GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding + 24 + MobileTheme.space3)) {
                Image(systemName: MeText.appearanceSymbol(mode))
                    .font(.body)
                    .foregroundStyle(isSelected ? MobileTheme.accent : MobileTheme.label2)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(MeText.appearanceTitle(mode))
                    .font(MobileTheme.type16)
                    .foregroundStyle(MobileTheme.label)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MobileTheme.space2)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MobileTheme.accent)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MeRowButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 근무(B4)

    /// 머리 '근무' → 설명 줄 둘(13 `label2`). '내 주간 목표' 줄(A48 화면)이 서면 이 묶음 안 설명 위에 선다.
    private var workSection: some View {
        section(NowText.settingsWorkSection) {
            // 〔1.0.25 · A48〕 '내 주간 목표 · 주 N시간 ›' — 서버 스위치가 켜졌을 때만(디버그 빌드는 꺼져도 미리 보기). 출시 · 꺼짐이면 지금 화면 그대로.
            if let goal = store.context.links.now?.weeklyGoal, goal.showsSettingsRow {
                InsetGroup {
                    GroupRow(divider: .none, padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
                        Button {
                            store.context.router.push(MeDestination.weeklyGoal, on: .me)
                        } label: {
                            HStack(spacing: MobileTheme.space3) {
                                Text(WeeklyGoalText.row)
                                    .font(MobileTheme.type16)
                                    .foregroundStyle(MobileTheme.label)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: MobileTheme.space2)
                                Text(goal.rowValue)
                                    .font(MobileTheme.type15)
                                    .foregroundStyle(MobileTheme.label2)
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(MobileTheme.label3)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(NowText.settingsWorkFooter, id: \.self) { line in
                    Text(line)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        }
    }

    // MARK: 팀

    private var teamSection: some View {
        section(MeText.teamSection) {
            InsetGroup {
                GroupRow {
                    Text(store.teamName ?? MeText.noTeam)
                        .font(MobileTheme.type16Strong)
                        .foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MobileTheme.space2)
                }
                centerRow
                GroupRow(divider: store.inviteCodeFailed || store.inviteCode != nil ? .inset(MobileTheme.cardPadding) : .none) {
                    Text(MeText.inviteCodeTitle)
                        .font(MobileTheme.type15)
                        .foregroundStyle(MobileTheme.label2)
                    Spacer(minLength: MobileTheme.space2)
                    if let code = store.inviteCode {
                        Text(code)
                            .font(MobileTheme.number(.title3, weight: .bold))
                            .monospaced()
                            .foregroundStyle(MobileTheme.label)
                            .textSelection(.enabled)
                            .accessibilityLabel(Text("팀 코드 \(code.map(String.init).joined(separator: " "))"))
                    } else {
                        Text(store.inviteCodeLoaded || (store.inviteCodeFailed && !store.isLoadingSettings) ? "—" : MeText.loading)
                            .font(MobileTheme.type15)
                            .foregroundStyle(MobileTheme.label2)
                    }
                }
                if store.inviteCodeFailed {
                    GroupRow(divider: store.inviteCode != nil ? .inset(MobileTheme.cardPadding) : .none) {
                        loadFailureRow(MeText.inviteCodeMissing)
                    }
                }
                if let code = store.inviteCode {
                    GroupRow(divider: .none) {
                        ShareLink(item: MeText.inviteShareMessage(teamName: store.teamName, code: code)) {
                            Label(MeText.inviteCodeShare, systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(AingButtonStyle(.tinted, size: .md, fillsWidth: true))
                    }
                }
            }
        }
    }

    /// 소속 센터 행. **읽기 전용이다** — 피커도 버튼도 쓰기도 없다(코어 `CenterSettingsRowState` 주석: 본인은 못 바꾸고 운영자가 고친다).
    @ViewBuilder
    private var centerRow: some View {
        if store.centerFailed {
            GroupRow {
                loadFailureRow(MeText.centerLoadFailed)
            }
        } else {
            let state = store.centerRowState
            GroupRow(minHeight: MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(MeText.centerRowTitle)
                        .font(MobileTheme.type16)
                        .foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(MeText.centerRowCaption(state))
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MobileTheme.space2)
                Text(state.value)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: 계정

    private var accountSection: some View {
        section(MeText.accountSection) {
            InsetGroup {
                if let email = store.context.session.profile?.email ?? store.context.session.storedEmail {
                    GroupRow {
                        Text(email)
                            .font(MobileTheme.type15)
                            .foregroundStyle(MobileTheme.label2)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                // 〔1.0.25 · A45〕 '로그인한 기기 · N대 ›' — 목록을 한 번이라도 받은 뒤에만(이메일 아래 · 로그아웃 위 — 안드로이드와 같은 자리).
                if let count = store.signedInDevicesCountText {
                    GroupRow(divider: .inset(MobileTheme.cardPadding), padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
                        Button {
                            store.context.router.push(MeDestination.signedInDevices, on: .me)
                        } label: {
                            HStack(spacing: MobileTheme.space3) {
                                Text(SignedInDeviceText.menuTitle)
                                    .font(MobileTheme.type16)
                                    .foregroundStyle(MobileTheme.label)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: MobileTheme.space2)
                                Text(count)
                                    .font(MobileTheme.type15)
                                    .foregroundStyle(MobileTheme.label2)
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(MobileTheme.label3)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                    }
                }
                // 〔새 디자인 §7〕 로그아웃 = 빨간 글 줄(옛 빨강 캡슐). 누르면 같은 확인 시트 · 도는 동안 '로그아웃 중' + 도는 표시.
                GroupRow(divider: .inset(MobileTheme.cardPadding), padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
                    Button {
                        confirmingSignOut = true
                    } label: {
                        HStack(spacing: MobileTheme.space3) {
                            Text(store.isSigningOut ? MeText.signingOut : MeText.signOut)
                                .font(MobileTheme.type16)
                                .foregroundStyle(MobileTheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MobileTheme.space2)
                            if store.isSigningOut { ProgressView().accessibilityHidden(true) }
                        }
                        .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isSigningOut || store.isDeletingAccount)
                }
                // 〔1.0.27 · 9번〕 근무를 끝내지 못해 로그아웃을 멈췄다 — 로그아웃 줄 바로 아래 한 줄.
                if let notice = store.signOutNotice {
                    GroupRow(divider: .inset(MobileTheme.cardPadding)) {
                        InlineNotice(text: notice, kind: .error)
                    }
                }
                // 계정 삭제 행: 글자만 빨강(`danger`)인 목록 행 — 로그아웃(틴트 캡슐)보다 한 단 낮은 무게. 두 개를 다 캡슐로 두면
                // 되돌릴 수 없는 쪽이 되돌릴 수 있는 쪽과 같은 무게로 읽힌다. 누르는 곳은 행 전체(44pt — 행의 위아래 여백을 버튼이 갖는다).
                GroupRow(divider: .none, padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
                    Button {
                        showsAccountDeletion = true
                    } label: {
                        HStack(spacing: MobileTheme.space3) {
                            Text(MeText.deleteAccount)
                                .font(MobileTheme.type16)
                                .foregroundStyle(MobileTheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MobileTheme.space2)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(MobileTheme.label3)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isSigningOut || store.isDeletingAccount)
                }
            }
        }
    }

    /// 읽는 문서 두 행: 이용약관 · 개인정보 처리방침(앱스토어 5.1.1(i) — 처리방침은 **스토어 메타데이터와 앱 안 둘 다**에 있어야 한다).
    /// 절 머리가 없다: 설정 목록의 끝, 버전 줄 바로 위에 붙는 묶음이다(로그아웃·계정 삭제 같은 '하는 일'이 아니라 '읽는 것'이라
    /// 계정 절 안에 섞지 않았다). 주소는 저장소 docs/ 를 GitHub Pages 로 켜 만든 것이다.
    private var policyRow: some View {
        InsetGroup {
            legalRow(MeText.termsOfService, url: MeText.termsOfServiceURL, hasDivider: true)
            legalRow(MeText.privacyPolicy, url: MeText.privacyPolicyURL, hasDivider: false)
        }
    }

    private func legalRow(_ title: String, url: URL, hasDivider: Bool) -> some View {
        GroupRow(divider: hasDivider ? .inset(MobileTheme.cardPadding) : .none, padding: EdgeInsets(top: 0, leading: MobileTheme.cardPadding, bottom: 0, trailing: MobileTheme.cardPadding)) {
            Button {
                openURL(url)
            } label: {
                HStack(spacing: MobileTheme.space3) {
                    Text(title)
                        .font(MobileTheme.type16)
                        .foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MobileTheme.space2)
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.label3)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 조각

    /// 절 머리(19 bold · 좌우 20) + 본문 + 선택 꼬리말.
    private func section<Content: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MobileTheme.space2) {
            SectionHeader(title)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                .padding(.top, MobileTheme.space3)
            content()
            if let footer {
                Text(footer)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            }
        }
    }

    /// 조회 실패 안내 + [다시 시도](SPEC-ios §0.5 — 원인과 할 일을 말한다). 공용 `LoadFailureRow`(44pt 버튼). 당겨서 새로고침도 같은 조회다.
    private func loadFailureRow(_ text: String) -> some View {
        LoadFailureRow(text, isRetrying: store.isLoadingSettings) { store.retrySettings() }
    }

    private func toggleRow(title: String, detail: String, isOn: Binding<Bool>, enabled: Bool) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(MobileTheme.type16)
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(MobileTheme.accent)
        .disabled(!enabled)
    }

    /// 권한 다시 읽기(표시 · 설정 앱에서 돌아왔을 때) — 코디네이터가 읽고, 받을 수 있으면 원격 등록까지 한다.
    private func refreshAuthorization() {
        guard let push = store.push else { return }
        Task { await push.refreshAuthorization() }
    }
}
/// 로그아웃 확인 시트(설정 · 로그인한 기기 두 곳이 같이 쓴다). 〔1.0.27 · 9번 · 대표 #d_io31pa62n43h〕 이 폰이 연 근무가 열려 있으면
/// 맥 B08 과 같은 세 갈래 — [근무도 끝내고 로그아웃](지금 쓰는 근무 종료로 서버 근무를 먼저 닫음) · [근무는 두고 로그아웃] · [취소].
/// 아니면 예전 두 갈래 그대로(글 · 결과 같음). 부품은 같은 확인 시트(`AingConfirmSheet`)다.
struct MeSignOutConfirm: View {
    let store: MeStore
    let cancelTitle: String
    let dismiss: () -> Void

    var body: some View {
        if store.signOutAsksAboutWork {
            AingConfirmSheet(
                title: MeText.signOutConfirmTitle,
                message: MeText.signOutWorkingMessage,
                confirmTitle: MeText.signOutEndingWork,
                cancelTitle: cancelTitle,
                secondaryTitle: MeText.signOutKeepingWork,
                onConfirm: {
                    dismiss()
                    Task { await store.signOut(endingWork: true) }
                },
                onSecondary: {
                    dismiss()
                    Task { await store.signOut() }
                },
                onCancel: dismiss
            )
        } else {
            AingConfirmSheet(
                title: MeText.signOutConfirmTitle,
                message: MeText.signOutConfirmMessage,
                confirmTitle: MeText.signOut,
                cancelTitle: cancelTitle,
                onConfirm: {
                    dismiss()
                    Task { await store.signOut() }
                },
                onCancel: dismiss
            )
        }
    }
}
#endif
