#if os(iOS)
import CheckCore
import SwiftUI

/// 사람 프로필(〔1.0.23〕 대표 "모바일에서 특히 그룹 목록에서 사람 클릭하면 아무것도 안뜨는게 이상해" · 결재 #d_8dQ72Rrka7eq
/// "대결 신청은 빼고 시안대로"). 1.0.20 사람 시트(순위 줄 → [메시지 보내기] · [신고] · [차단])를 키운 것이다 — 입구는 일곱
/// (그룹 화면 순위 · 멤버 · 지금 탭 우리 팀 · 명단 · 순위 탭 · 그룹 대화방 사진 · 1:1 머리, `GroupProfileOrigin`).
///
/// 모양(시안 3절): 끌개 · 오른쪽 위 ⋯ · 무대(착용 캐릭터 132 + 발밑 빛) · 얼굴 + 이름 + 꼬리표 · 상태 메시지 · 근무 한 줄 · 타일 셋
/// [오늘] [이번 주] [이번 주 순위] · 같이 있는 그룹 · 아래 [메시지 보내기](나면 [내 프로필 고치기]). 반쯤 올라오고 끌어 올리면 꽉 찬다.
/// 무엇을 그리고 무엇을 빼는지는 `GroupProfileRules.state` 하나가 정한다(안드로이드 · 맥과 같은 판정 순서). 서버는 부르지 않는다 —
/// 연 그룹의 현황 · 이번 주 순위가 없으면 그룹 화면이 부르던 같은 읽기(`groups.needs(.detail)`)를 한 번 부탁할 뿐이다.
///
/// - 신고는 `report_target` kind 'profile'(계약 §3-11 · §13-6 J). '신고만' 성공하면 **프로필까지 닫고** 연 화면에 '신고를 받았어요' 한 줄
///   (덧붙임 4 — 안드로이드 · 1.0.20 사람 시트와 같다). 1:1 머리에서 연 것이면 대화 화면 한 줄(`MessagesStore.noteProfileReported`).
/// - [신고하고 차단]은 **신고 → 차단** 순서다(§13-7 11-26 — 차단한 뒤엔 그 사람에게 닿지 않아 신고가 invalid). 신고가 받아진 뒤에만 차단한다.
/// - 차단은 1:1 대화 · 오목 채팅 · 지난 확성기와 같은 규약: 확인을 지나야만 한다. [차단]은 확인 시트(`MessagesBlockConfirmSheet`),
///   [신고하고 차단]은 '신고한 뒤 차단해요' 설명이 붙은 신고 시트가 그 확인이다. 차단을 부르는 자리는 `block()` 한 곳이다.
/// - [차단 해제]도 확인을 지난다(설정 → 차단한 사람 화면과 같은 확인 · 같은 함수).
struct GroupPersonSheet: View {
    let groups: GroupsStore
    let key: PersonProfileKey
    let messages: MessagesStore?
    let router: MobileRouter
    /// 앱 시계(데모는 멈춘 시계).
    let now: () -> Date
    /// 1:1 머리에서 연 프로필 — 차단하면 대화 화면도 빠져나온다(대화 화면 `confirmBlock` 의 `dismiss()` 와 같게).
    var onBlocked: (() -> Void)? = nil

    @State private var detent: PresentationDetent = .medium
    @State private var confirmsBlock = false
    @State private var confirmsUnblock = false
    @State private var reportMode: ReportMode?
    /// 이 프로필에서 [차단 해제]를 눌렀다 — 그 뒤에 선 실패 문구만 그린다(누르기 전부터 남아 있던 문구는 그리지 않는다).
    @State private var triedUnblock = false
    /// 연 시각 — 그보다 앞선 받기 실패는 세지 않는다(덧붙임 7 · 8). 나타나기 전 첫 그림은 '지금'으로 본다.
    @State private var openedAt: Date?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.appUserCharacters) private var characters
    @Environment(\.scenePhase) private var scenePhase
    /// 〔1.0.24 · 프로필 재검토 2차〕 앱이 정말 뒤로 갔었나 — 알림 센터 · 제어 센터를 잠깐 내렸다 올리면 `.inactive` 만 지나고
    /// `.background` 는 안 지난다. 그때까지 연 시각을 다시 두면 '같은 그룹 아님' 프로필이 1분마다 깜박였다.
    @State private var wasBackground = false

    /// 무대 캐릭터 크기 — 나 탭 무대(`MeStageCard.artSize`)와 같다.
    private static let artSize: CGFloat = 132

    private enum ReportMode: Identifiable {
        case report, reportAndBlock
        var id: Self { self }
    }

    var body: some View {
        // 근무 중이면 '…째' · 오늘 · 이번 주가 1분마다 자란다(지금 탭 명단과 같은 박자).
        TimelineView(.everyMinute) { timeline in
            let at = now()
            let state = GroupProfileRules.state(
                GroupProfileInput.make(key: key, groups: groups, messages: messages, characters: characters, now: at, openedAt: openedAt ?? at)
            )
            // 다시 받기 열쇠는 1분 틱(`timeline.date`)이다 — 화면 값이 바뀌어 다시 그려도 같은 분이면 다시 부르지 않는다.
            content(state, at: at, tick: timeline.date)
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground(MobileTheme.surface)
        .onAppear {
            if openedAt == nil { openedAt = now() }
            if typeSize.isAccessibilitySize { detent = .large }
        }
        // 시트를 연 채 폰을 잠갔다가 돌아오면 다시 연 것으로 본다 — 60초 넘은 보드는 '불러오는 중'으로(부푼 근무 값을 그리지 않게 · 프로필 검토 R-4).
        .onChange(of: scenePhase) { _, phase in
            let step: GroupProfileRules.SceneStep = phase == .background ? .background : (phase == .active ? .active : .inactive)
            if let reopenedAt = GroupProfileRules.reopenedAt(step: step, wasBackground: &wasBackground, now: now()) {
                openedAt = reopenedAt
            }
        }
        #if DEBUG
        .task {
            // 캡처용 데모 걸음(`-AingCheckDemoProfileStep`) — 시트가 다 올라온 뒤 연다(시트 위 시트). 데모는 DEBUG 에만 있다(검토 꼭-1).
            guard let step = MobileDemoGroups.profileStep() else { return }
            try? await Task.sleep(for: .milliseconds(900))
            switch step {
            case "report": reportMode = .report
            case "reportandblock": reportMode = .reportAndBlock
            case "block": confirmsBlock = true
            default: break
            }
        }
        #endif
        // 차단 여부(`list_blocks`) — 이미 받았으면 부르지 않는다. 받기 전 · 실패면 '모름'이라 [메시지 보내기]가 잠긴다.
        .task { messages?.loadBlocks() }
        .sheet(isPresented: $confirmsBlock) {
            MessagesBlockConfirmSheet(
                peerName: key.fallbackName,
                startsLarge: true,
                onConfirm: {
                    confirmsBlock = false
                    block()
                },
                onClose: { confirmsBlock = false }
            )
        }
        .sheet(isPresented: $confirmsUnblock) {
            AingConfirmSheet(
                title: BlockReportText.unblockConfirmTitle(key.fallbackName),
                message: BlockReportText.unblockConfirmMessage,
                confirmTitle: BlockReportText.unblockConfirm,
                cancelTitle: BlockReportText.blockCancel,
                // 〔B5〕 차단 풀기는 위험한 일이 아니다 — 주 단추(안드로이드와 같음).
                destructive: false,
                onConfirm: {
                    confirmsUnblock = false
                    triedUnblock = true
                    messages?.unblock(key.userID)
                },
                onCancel: { confirmsUnblock = false }
            )
        }
        .sheet(item: $reportMode) { mode in
            GroupReportSheet(groups: groups, target: .profile(userID: key.userID), personName: key.fallbackName,
                             andBlock: mode == .reportAndBlock, startsLarge: true, onSent: {
                                 if mode == .reportAndBlock { block() } else { reported() }
                             })
        }
    }

    // MARK: 본문

    private func content(_ state: GroupProfileState, at: Date, tick: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                top(state)
                identity(state)
                if let status = state.statusMessage {
                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(3)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous).fill(MobileTheme.surface2))
                        .accessibilityLabel(Text("상태메시지 \(status)"))
                }
                if let work = state.work { workLine(work, at: at) }
                tileArea(state)
                if let retry = state.refreshFailed {
                    // 받아 둔 값은 그대로 · 연 뒤 다시 받기가 실패했다 — 저절로 거듭 부르지 않는다(덧붙임 2절).
                    LoadFailureRow(GroupsText.profileLoadFailed) { self.retry(retry) }
                }
                if !state.sharedGroups.isEmpty { sharedGroups(state) }
                if triedUnblock, let notice = messages?.blockedListNotice {
                    InlineNotice(text: notice, kind: .error)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space2)
            .padding(.bottom, MobileTheme.space6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomButton(state) }
        // 연 그룹의 현황 · 이번 주 순위가 없거나 현황이 60초보다 낡았으면 그룹 화면이 부르던 같은 읽기를 부탁한다(덧붙임 2절).
        // 1분 틱에만(열쇠 = 그룹 + 틱) · 받기가 떠 있으면 부르지 않는다 · 연 뒤 실패면 규칙이 nil 을 준다([다시 시도]만).
        .task(id: state.needsDetail.map { "\($0)#\(tick.timeIntervalSince1970)" }) {
            if let id = state.needsDetail, !groups.boardFetching.contains(id) { groups.needs(.detail(groupID: id)) }
        }
        // 1:1 머리에서 같은 그룹인지 가리려면 디렉터리가 있어야 한다(덧붙임 8) — 아직 못 받았으면 한 번 받는다.
        .task(id: state.needsDirectory) {
            if state.needsDirectory { messages?.context.links.now?.loadDirectory() }
        }
    }

    /// 무대 + 오른쪽 위 ⋯. 캐릭터를 모르면 무대를 접는다(nil 을 아잉으로 단정하지 않는다).
    @ViewBuilder
    private func top(_ state: GroupProfileState) -> some View {
        if state.characterID != nil || state.actions.hasMenu {
            ZStack(alignment: .topTrailing) {
                if let id = state.characterID {
                    stage(id: id, mood: state.mood, work: state.work)
                        .frame(maxWidth: .infinity)
                } else {
                    Color.clear.frame(height: 44)
                }
                if state.actions.hasMenu { moreMenu(state) }
            }
        }
    }

    /// 무대(나 탭 `MeStageCard.stage` 와 같은 꼴 — 그 부품은 건드리지 않는다): 캐릭터 132 + 발밑 빛(근무 중 초록 · 끊김 앰버 · 그 밖엔 없음).
    private func stage(id: String, mood: CharacterMood, work: GroupProfileWork?) -> some View {
        let floor: Color? = switch work {
        case .working: MobileTheme.workingDot
        case .disconnected: MobileTheme.pendingDot
        default: nil
        }
        return ZStack(alignment: .bottom) {
            if let floor {
                Ellipse()
                    .fill(RadialGradient(colors: [floor.opacity(0.45), floor.opacity(0.12), .clear],
                                         center: .center, startRadius: 0, endRadius: 62))
                    .frame(width: 122, height: 28)
            }
            CharacterPortrait(id: id, mood: mood, size: Self.artSize, framed: false)
                .shadow(color: .black.opacity(0.22), radius: 8, y: 6)
                .padding(.bottom, 10)
        }
        .frame(width: Self.artSize + 6, height: Self.artSize + 12)
        .accessibilityHidden(true)
    }

    /// 얼굴 + 이름 + 꼬리표(역할 · 센터 · 집중 · 정지/차단).
    private func identity(_ state: GroupProfileState) -> some View {
        HStack(alignment: .center, spacing: MobileTheme.space3) {
            PersonAvatar(name: state.name, colorSeed: key.userID, url: state.photoURL, userID: key.userID, size: 44, characterHint: state.characterID)
                .accessibilityHidden(true)
            PersonName(state.name, center: state.center, chips: chips(state), font: MobileTheme.title(.title3))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    private func chips(_ state: GroupProfileState) -> [PersonName.Chip] {
        var chips: [PersonName.Chip] = []
        if let role = state.roleBadge { chips.append(.accent(role)) }
        if state.isFocused { chips.append(.focus(MessagesFocusText.conversationChip)) }
        if let muted = state.mutedChip { chips.append(.muted(muted)) }
        return chips
    }

    private func workLine(_ work: GroupProfileWork, at: Date) -> some View {
        let (status, text, color): (PresenceStatus, String, Color) = switch work {
        case .working(let since): (.working, GroupProfileRules.workingLine(since: since, now: at), MobileTheme.working)
        case .disconnected: (.pending, GroupsText.statusDisconnected, MobileTheme.pending)
        case .resting: (.off, GroupsText.statusResting, MobileTheme.label2)
        }
        return HStack(spacing: 6) {
            StatusDot(status)
            Text(text).font(.footnote.weight(.semibold)).foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 타일

    @ViewBuilder
    private func tileArea(_ state: GroupProfileState) -> some View {
        switch state.tileArea {
        case .none:
            EmptyView()
        case .loading:
            LoadingRow()
        case .failed(let what):
            LoadFailureRow(GroupsText.profileLoadFailed) { retry(what) }
        case .myRowHidden:
            Text("\(GroupsText.meChip) · \(GroupsText.myRowHidden)").font(.subheadline).foregroundStyle(MobileTheme.label2)
        case .tiles(let tiles):
            if typeSize.isAccessibilitySize {
                VStack(spacing: MobileTheme.space2) { tileViews(tiles, group: state.openGroupName) }
            } else {
                // 세 칸 같은 높이(가장 높은 칸에 맞춘다).
                HStack(alignment: .top, spacing: MobileTheme.space2) { tileViews(tiles, group: state.openGroupName) }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func tileViews(_ tiles: GroupProfileTiles, group: String?) -> some View {
        let today = GroupsRules.hoursMinutes(tiles.todaySeconds)
        let week = GroupsRules.hoursMinutes(tiles.weekSeconds)
        ProfileTile(title: GroupsText.profileToday, value: today, spoken: GroupsText.profileTodaySpoken(today)) { EmptyView() }
        ProfileTile(title: GroupsText.thisWeek, value: week, spoken: GroupsText.profileWeekSpoken(week)) {
            if let progress = tiles.goalProgress {
                ProgressBar(progress, style: tiles.goalMet ? .done : .accent, thin: true).padding(.top, 2)
            }
        }
        if let rank = tiles.rank {
            ProfileTile(title: GroupsText.weekRankingTitle, value: GroupsText.profileRank(rank),
                        spoken: GroupsText.profileRankSpoken(group: group, rank: rank, total: tiles.rankTotal)) {
                Text(GroupsText.profileRankOf(tiles.rankTotal)).font(.caption).foregroundStyle(MobileTheme.label2)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    /// 같이 있는 그룹 — 연 그룹 칩이 맨 앞(역할 · 근무 · 순위 타일이 어느 그룹 기준인지). 칩이 둘 이상이면 나머지는 한 단계 낮춘다.
    private func sharedGroups(_ state: GroupProfileState) -> some View {
        ProfileChipFlow(spacing: 6) {
            Text(GroupsText.profileSharedGroups).font(.footnote).foregroundStyle(MobileTheme.label2)
            ForEach(Array(state.sharedGroups.enumerated()), id: \.element.id) { index, item in
                let leads = index == 0
                // 〔1.0.24 · 그룹 사진 B-16〕 칩 앞 16pt 표지(공용 `AingChip` 은 그대로 · 묶음 읽는 말이 이름을 읽어 표지는 숨김).
                HStack(spacing: 4) {
                    GroupBadgeIcon(name: item.name, url: item.photoURL, size: 16, outlined: true).accessibilityHidden(true)
                    AingChip(text: item.name, tint: leads ? MobileTheme.accent : MobileTheme.label2,
                             background: leads ? MobileTheme.accentTint : MobileTheme.surface2, size: .small)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(GroupsText.profileSharedGroups) \(state.sharedGroups.map(\.name).joined(separator: ", "))"))
    }

    // MARK: 단추

    @ViewBuilder
    private func bottomButton(_ state: GroupProfileState) -> some View {
        let actions = state.actions
        if actions.editMine || actions.message != .hidden {
            Group {
                if actions.editMine {
                    Button(action: editMyProfile) {
                        Label(GroupsText.profileEditMine, systemImage: "pencil")
                    }
                } else {
                    Button(action: sendMessage) {
                        Label(GroupsText.sendMessage, systemImage: "bubble.left")
                    }
                    .disabled(actions.message == .locked)
                }
            }
            .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space2)
            .padding(.bottom, MobileTheme.space2)
            .background(MobileTheme.surface)
        }
    }

    /// ⋯ — 30pt 원(누르는 자리 44pt). 신고 · 차단 · 신고하고 차단 · 차단 해제는 **시트만 연다**.
    private func moreMenu(_ state: GroupProfileState) -> some View {
        Menu {
            if state.actions.report {
                Button(GroupsText.report, systemImage: "exclamationmark.bubble") { reportMode = .report }
            }
            if state.actions.block {
                Button(GroupsText.block, systemImage: "nosign", role: .destructive) { confirmsBlock = true }
            }
            if state.actions.reportAndBlock {
                Button(GroupsText.reportAndBlock, systemImage: "exclamationmark.octagon", role: .destructive) { reportMode = .reportAndBlock }
            }
            if state.actions.unblock {
                Button(BlockReportText.unblockAction, systemImage: "arrow.uturn.backward") { confirmsUnblock = true }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 30, height: 30)
                .background(Circle().fill(MobileTheme.fill))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(BlockReportText.menuAccessibilityLabel))
    }

    /// [메시지 보내기] — 메시지 탭의 그 대화로 간다. 1:1 머리에서 연 프로필이면 시트만 닫는다(이미 그 대화 위다).
    private func sendMessage() {
        dismiss()
        guard key.origin != .conversation else { return }
        router.open(.message(peerID: key.userID))
    }

    /// '불러오지 못했어요'의 [다시 시도] — 그 그룹 현황(또는 디렉터리)과 차단 목록을 다시 받는다.
    private func retry(_ what: GroupProfileRetry) {
        switch what {
        case .board(let id): groups.needs(.detail(groupID: id))
        case .directory: messages?.context.links.now?.loadDirectory()
        }
        messages?.loadBlocks(force: true)
    }

    /// '신고만'이 받아졌다 — 프로필도 닫는다. 연 화면이 '신고를 받았어요'를 띄운다(그 화면의 `.groupToast`). 1:1 머리면 대화 화면 한 줄.
    private func reported() {
        if key.origin == .conversation, let text = groups.toast {
            groups.toast = nil
            messages?.noteProfileReported(text)
        }
        dismiss()
    }

    /// [내 프로필 고치기] — 나 탭 › 프로필. 탭 떠나기가 막히면(`departureGuard`) 아무 일도 없다(나 탭 경로만 바뀌지 않게).
    private func editMyProfile() {
        dismiss()
        router.selectTab(.me)
        guard router.selectedTab == .me else { return }
        router.popToRoot(.me)
        router.push(MeDestination.profile, on: .me)
    }

    /// 차단(이 파일에서 부르는 유일한 자리 — 소스 계약 시험이 센다). 차단하면 메시지 쪽이 그 사람을 곧바로 숨기고, 이 시트도 닫는다.
    /// 1:1 머리에서 연 프로필은 대화까지 닫혀 메시지 목록(토스트 덮개 없음)으로 나온다 — 남은 '신고를 받았어요'가 나중에 엉뚱한 그룹 화면에
    /// 뜨지 않게 먼저 비운다.
    private func block() {
        if key.origin == .conversation { groups.toast = nil }
        messages?.blockPeer(key.userID)
        dismiss()
        onBlocked?()
    }
}

// MARK: - 입구

/// 사람 줄 · 얼굴 · 이름표를 프로필 입구로 만든다 — 줄 전체가 눌리는 단추(`.plain`) + 보이스오버 힌트 "프로필 보기".
/// `action` 이 nil 이면(그룹 화면 문이 닫혔다 · 넘기기 모드 · 이름을 모른다) 지금 모습 그대로 둔다.
private struct ProfileTapModifier: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            Button(action: action) { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHint(Text(GroupsText.profileHint))
        } else {
            content
        }
    }
}

extension View {
    /// 프로필 입구(`ProfileTapModifier`).
    func profileTap(_ action: (() -> Void)?) -> some View { modifier(ProfileTapModifier(action: action)) }
}

private struct OpenPersonProfileKey: EnvironmentKey {
    // 계산 속성 — 저장된 전역 클로저는 Swift 6 동시성 검사에 걸린다(iOS 앱 빌드 · 12-06).
    static var defaultValue: ((PersonProfileKey) -> Void)? { nil }
}

extension EnvironmentValues {
    /// 지금 탭 근무 중 '우리 팀' 줄이 프로필을 여는 길(`NowTab` 이 그룹 화면 문이 열렸을 때만 건다 — 시트 상태는 줄이 아니라 탭에 둔다:
    /// 줄 안에 `.sheet` 를 달면 스크롤로 줄이 사라질 때 시트가 끊긴다).
    var openPersonProfile: ((PersonProfileKey) -> Void)? {
        get { self[OpenPersonProfileKey.self] }
        set { self[OpenPersonProfileKey.self] = newValue }
    }
}

/// 타일 한 칸 — 이름(.caption label2) · 값(굵은 숫자) · 아랫줄(막대 · "8명 중"). 보이스오버는 칸마다 한 덩이로 읽는다.
private struct ProfileTile<Extra: View>: View {
    let title: String
    let value: String
    let spoken: String
    @ViewBuilder let extra: () -> Extra

    var body: some View {
        // 세 칸은 값을 한 줄로 둔다 — 작은 화면에서 글자를 한두 단계 키워도 '분'이 잘리지 않게 줄이지 않고 작게 맞춘다(덧붙임 · 12-05 밤).
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(MobileTheme.label2)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(MobileTheme.number(.subheadline, weight: .bold)).foregroundStyle(MobileTheme.label)
                .lineLimit(1).minimumScaleFactor(0.5).allowsTightening(true)
            extra()
        }
        .padding(MobileTheme.space2)
        .frame(maxWidth: .infinity, minHeight: 62, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous).fill(MobileTheme.surface2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }
}

/// 넘치면 다음 줄로 내리는 가로 줄(같이 있는 그룹 칩).
private struct ProfileChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let used = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
#endif
