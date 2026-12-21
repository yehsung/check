#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

// 그룹 화면(그림 ③ · 명세 3) · 톱니 설정(보완 1 · 명세 4) · 멤버 화면(명세 4-2).
// 들어오는 길: 지금 탭 그룹 카드 · 내 그룹 시트 줄 · 가입 요청/승인 푸시 · 대화방 ⋯ '그룹 화면'.
// 화면은 `GroupsStore` 의 뷰 상태만 본다 — 쓰기는 스토어의 `writeCall`(11-28 CheckCore 그룹 서비스)로 간다.

/// 그룹 화면들이 함께 쓰는 짧은 안내(`GroupsStore.toast`). 2초 뒤 스스로 지운다.
struct GroupToastOverlay: ViewModifier {
    let groups: GroupsStore

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text = groups.toast {
                // 〔새 디자인 §10 · C21〕 검은 알약 → 공용 토스트 · 탭 막대 위 12.
                AingToast(text)
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, 12)
                    .transition(.opacity)
                    .task(id: text) {
                        try? await Task.sleep(for: .seconds(2.2))
                        if groups.toast == text { withAnimation { groups.toast = nil } }
                    }
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.snappy, value: groups.toast)
    }
}

extension View {
    func groupToast(_ groups: GroupsStore) -> some View { modifier(GroupToastOverlay(groups: groups)) }

    /// 그룹 스토어가 없을 수도 있는 화면(지금 탭)용.
    @ViewBuilder
    func groupToast(_ groups: GroupsStore?) -> some View {
        if let groups { modifier(GroupToastOverlay(groups: groups)) } else { self }
    }
}

// MARK: - 그룹 화면

struct GroupHomeView: View {
    let groups: GroupsStore
    let router: MobileRouter
    let groupID: String
    /// 가입 요청 푸시로 왔다 — 서자마자 초대 시트(요청 목록)를 연다(한 번만).
    let opensInvite: Bool
    /// 앱 시계(데모는 멈춘 시계 — 만료 · '5분 전'이 이것으로 센다).
    let now: () -> Date
    var messages: MessagesStore?

    @State private var showsInvite = false
    /// 순위 줄을 눌러 연 사람 프로필(〔1.0.23〕 내 줄도 — 내 프로필).
    @State private var person: PersonProfileKey?
    /// 〔1.0.24 · 그룹 사진 B1-2〕 큰 표지를 눌러 고른 사진.
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var didAutoOpen = false
    @State private var wasLoaded = false
    /// 〔1.0.24 · F07〕 연 시각 — 그 뒤의 현황 받기 실패만 실패 줄로 보인다.
    @State private var openedAt: Date?
    /// 〔새 디자인 2단계〕 머리 가운데 그룹 이름은 정보 판 이름 줄을 지나 내린 뒤에만(안드로이드 120 과 같은 거리).
    @State private var showsTitle = false
    @Environment(\.appUserCharacters) private var characters

    var body: some View {
        let card = groups.cards[groupID]
        Group {
            if let card {
                content(card, groups.home(groupID))
            } else {
                GroupDetailLoadingView(groups: groups, groupID: groupID, openedAt: openedAt)
            }
        }
        .onAppear { if openedAt == nil { openedAt = now() } }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(showsTitle ? (card?.name ?? "") : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if card != nil {
                    Button {
                        router.push(GroupDestination.settings(groupID: groupID), on: router.selectedTab)
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(GroupsText.settingsTitle)
                }
            }
        }
        .sheet(isPresented: $showsInvite) { GroupInviteSheet(groups: groups, groupID: groupID, now: now) }
        .sheet(item: $person) { key in GroupPersonSheet(groups: groups, key: key, messages: messages, router: router, now: now) }
        #if DEBUG
        .task {
            guard let id = MobileDemoGroups.openPerson() else { return }
            try? await Task.sleep(for: .milliseconds(600))
            // 순위 줄에 있으면 그 줄로, 없으면(정지된 사람 등) 멤버 줄로 — 같은 사람의 새 프로필을 연다.
            if let row = groups.personRows(groupID, weeksAgo: 0).first(where: { $0.id == id }) {
                person = profileKey(row)
            } else if let member = groups.home(groupID)?.members.first(where: { $0.id == id }) {
                person = PersonProfileKey(userID: member.id, fallbackName: member.name, groupID: groupID, origin: .members, isMe: member.isMe)
            } else if let member = groups.boardMember(groupID, userID: id) {
                // 보드에만 있는 사람(근무 숨김 데모 줄 등).
                person = PersonProfileKey(userID: id, fallbackName: member.displayName ?? id, groupID: groupID, origin: .groupHome)
            }
        }
        #endif
        .task(id: groupID) { groups.needs(.detail(groupID: groupID)) }
        .groupPhotoFlow(groups: groups, groupID: groupID, picked: $pickedPhoto)
        .onChange(of: card != nil, initial: true) { _, loaded in
            if loaded {
                wasLoaded = true
                if opensInvite, !didAutoOpen, let card, GroupsRules.showsInvite(card, groups.home(groupID)) {
                    didAutoOpen = true
                    showsInvite = true
                }
            } else if wasLoaded {
                // 나갔거나 해산됐거나 내보내졌다 — 화면을 닫는다(안내는 스토어가 띄운다).
                router.popToRoot(router.selectedTab)
            }
        }
        .groupToast(groups)
    }

    /// 〔새 디자인 2단계 · SCREENS §6 · 안드로이드 423a5c63〕 무대(근무 중 최대 셋이 판 뒤) + 정보 판(표지 52 · 이름 · '6명 · 공개 · 👑 그룹장'
    /// / 이번 주 그룹 평균 · 목표 % · 막대) → 내 근무 보임 띠 → 3열 [대화방 n][초대 n][알림 켬/꺼짐] → '이번 주 순위' → 순위 줄(C16 — 누르면 프로필).
    @ViewBuilder
    private func content(_ card: GroupCardState, _ home: GroupHomeState?) -> some View {
        let rows = groups.personRows(groupID, weeksAgo: 0)
        let showWork = home?.prefs.showWork ?? true
        let stage = GroupsRules.stageCharacters(GroupsRules.stage(rows, showWork: showWork), characters: characters, canDraw: MeCharacterArt.canDraw)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    // 무대(C18): 근무 중인 사람의 착용 캐릭터가 판 뒤에 서서 위쪽만 보인다 — 왼쪽부터 순위 순(1위가 가장 왼쪽).
                    // 그림은 꾸밈(말은 순위 줄이 한다).
                    ForEach(Array(stage.enumerated()), id: \.offset) { index, character in
                        MeCharacterArt(id: character, size: GroupHomeLayout.stageArt)
                            .offset(x: -(GroupHomeLayout.stageEnd + GroupHomeLayout.stageStep * CGFloat(stage.count - 1 - index)),
                                    y: -GroupHomeLayout.stageVisible)
                            .accessibilityHidden(true)
                    }
                    infoCard(card, home)
                }
                .padding(.top, stage.isEmpty ? MobileTheme.space2 : GroupHomeLayout.stageTop)
                if card.nameHidden { GroupNameHiddenNote().padding(.top, MobileTheme.space2) }
                // 〔1.0.25 · 그룹 만들 때 사진 필수 §3〕 그룹장 · 부그룹장 · 사진 없음 — 근무 보임 띠보다 위. 사진이 생기면 바로 사라진다.
                if let band = groups.photoBand(groupID) {
                    GroupPhotoBandView(band: band, busy: groups.photoUploadingIDs.contains(groupID),
                                       canChange: groups.canChangeGroupPhoto(groupID), picked: $pickedPhoto) {
                        Task { await groups.retryHeldCreatePhoto(groupID) }
                    }
                    .padding(.top, MobileTheme.space3)
                }
                if let home {
                    GroupShowWorkBand(isOn: home.prefs.showWork) { Task { await groups.setSwitch(groupID, .showWork, !home.prefs.showWork) } }
                        .padding(.top, MobileTheme.space3)
                }
                // 칸이 좁으면(작은 폰) 기호를 빼고 글만 — 지금 탭 그룹 카드와 같은 규칙(안드로이드 칸 110 기준과 같은 뜻).
                ViewThatFits(in: .horizontal) {
                    buttons(card, home, showsIcons: true)
                    buttons(card, home, showsIcons: false)
                }
                .padding(.top, MobileTheme.space3)
                // 〔B7〕 'n명 ›'(그룹 인원) = 멤버 화면 — 설정 화면 '멤버' 줄과 같은 곳.
                SectionHeaderBar(GroupsText.weekRankingTitle) {
                    Button {
                        router.push(GroupDestination.members(groupID: groupID), on: router.selectedTab)
                    } label: {
                        HStack(spacing: 2) {
                            Text(GroupsText.membersCount(card.memberCount)).font(MobileTheme.type13.monospacedDigit())
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(MobileTheme.label3Text)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressedOpacityStyle())
                    // 누르는 높이 44 는 지키되 머리 줄 높이는 글 높이 그대로(나 탭 그룹 이름 줄과 같은 수).
                    .padding(.vertical, -12)
                    .accessibilityLabel(Text(GroupsText.membersEntrySpoken(card.memberCount)))
                }
                ranking(rows, showWork: showWork)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, 24)
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > GroupHomeLayout.titleAfterScroll
        } action: { _, scrolled in
            showsTitle = scrolled
        }
        .refreshable { groups.needs(.detail(groupID: groupID)) }
    }

    /// 정보 판(C08 무대 판 · 안쪽 20, 위 18): 표지 52 · 이름 22/700(두 줄) · '6명 · 공개 · 👑 그룹장' / 구분선 / 이번 주 그룹 평균.
    private func infoCard(_ card: GroupCardState, _ home: GroupHomeState?) -> some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                coverBadge(card)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.name).font(MobileTheme.type22).foregroundStyle(MobileTheme.label).lineLimit(2)
                    infoLine(card)
                }
                Spacer(minLength: 0)
            }
            Rectangle().fill(MobileTheme.separator).frame(height: 0.5).padding(.top, 14)
            goalRow(card, home).padding(.top, 12)
        }
        .padding(EdgeInsets(top: 18, leading: MobileTheme.stagePadding, bottom: MobileTheme.stagePadding, trailing: MobileTheme.stagePadding))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(MobileTheme.surface))
        .aingEdge(shape)
    }

    /// '6명 · 공개' + (그룹장 · 부그룹장이면) ' · 👑 그룹장'(왕관 14 + 강조색).
    private func infoLine(_ card: GroupCardState) -> some View {
        HStack(spacing: 0) {
            Text(GroupsText.homeInfoLine(memberCount: card.memberCount, isPublic: card.isPublic, adminManaged: card.adminManaged))
                .foregroundStyle(MobileTheme.label2)
            if let role = GroupsRules.roleBadge(card.role) {
                Text(" · ").foregroundStyle(MobileTheme.label2)
                HStack(spacing: 3) {
                    Image(systemName: "crown.fill").font(.system(size: 12, weight: .semibold)).frame(width: 14, height: 14)
                    Text(role)
                }
                .foregroundStyle(MobileTheme.accent)
            }
        }
        .font(MobileTheme.type13)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    /// 큰 표지(52 — 새 디자인 정보 판). 그룹장 · 부그룹장이고 바꿀 수 있으면(문 · 잠금 · 정지) 사진 고르기로 감싼다 — 읽히는 것은 단추 이름 "그룹 사진 바꾸기"뿐.
    /// 표지 자체는 옆에 이름 글자가 보여 늘 숨김(계약 §8-5-4).
    @ViewBuilder
    private func coverBadge(_ card: GroupCardState) -> some View {
        let name = card.name
        let url = card.photoURL
        if groups.canChangeGroupPhoto(groupID) {
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                GroupBadgeIcon(name: name, url: url, size: 52).accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(GroupsText.photoChangeSpoken)
        } else {
            GroupBadgeIcon(name: name, url: url, size: 52).accessibilityHidden(true)
        }
    }

    /// 이번 주 그룹 평균 `type26` 500 고정폭 + '/ 목표 40시간' · 오른쪽 '43%' · 막대. 평균을 모르면 '–', 목표가 없으면 꼬리 · % · 막대 없음.
    /// 〔B7〕 목표 고치기는 그룹 설정 '주간 목표' 줄 한 곳(옛 연필 없앰 — 두 폰 같게).
    private func goalRow(_ card: GroupCardState, _ home: GroupHomeState?) -> some View {
        let goal = home?.weeklyGoalHours
        let percent = GroupsRules.goalPercent(averageSeconds: card.averageSeconds, goalHours: goal)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(GroupsText.groupAverageTitle).font(MobileTheme.type13).foregroundStyle(MobileTheme.label2)
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(card.averageSeconds.map(GroupsRules.hoursMinutes) ?? GroupsText.unknownAverage)
                            .scaledFont(size: 26, weight: .medium, relativeTo: .title)
                            .monospacedDigit()
                            .foregroundStyle(MobileTheme.label)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if let suffix = GroupsText.goalSuffix(hours: goal) {
                            Text(suffix).font(MobileTheme.type15).foregroundStyle(MobileTheme.label2).lineLimit(1)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if let percent {
                    Text(GroupsText.percent(percent)).font(MobileTheme.type13Strong.monospacedDigit()).foregroundStyle(MobileTheme.accent)
                        .padding(.bottom, 4)
                }
            }
            if let percent { ProgressBar(Double(percent) / 100, style: .accent) }
        }
    }

    /// 3열 보조 단추 md 44(C04 · 사이 8): [대화방 n] · [초대 n](요청 수 — 그룹장 · 부그룹장) · [알림 켬/꺼짐](누르면 바로 바뀜).
    private func buttons(_ card: GroupCardState, _ home: GroupHomeState?, showsIcons: Bool) -> some View {
        HStack(spacing: 8) {
            GroupCardButton(title: GroupsText.tileChat, systemImage: showsIcons ? "bubble.left" : nil, count: card.chatUnread) {
                router.push(GroupDestination.chat(groupID: groupID), on: router.selectedTab)
            }
            if GroupsRules.showsInvite(card, home) {
                let pending = GroupsRules.canManage(card) ? card.pendingRequests : 0
                GroupCardButton(title: GroupsText.tileInvite, systemImage: showsIcons ? "person.badge.plus" : nil,
                                count: pending, spoken: GroupsText.inviteSpoken(pending: pending)) { showsInvite = true }
            }
            if let home {
                let muted = home.prefs.notifyMuted
                GroupCardButton(title: muted ? GroupsText.tileNotifyOff : GroupsText.tileNotifyOn,
                                systemImage: showsIcons ? (muted ? "bell.slash" : "bell") : nil, count: 0,
                                spoken: GroupsText.notifySpoken(muted: muted)) {
                    Task { await groups.toggleNotify(groupID) }
                }
            }
        }
    }

    /// 이번 주 순위(C16 줄 · 묶음 목록). 아무도 안 보이면 카드 안 한 줄. 내 줄 위아래 구분선은 숨긴다(css:191).
    @ViewBuilder
    private func ranking(_ rows: [GroupPersonRankRowState], showWork: Bool) -> some View {
        if rows.isEmpty {
            InsetGroup {
                Text(GroupsText.personEmptyThisWeek).font(MobileTheme.type15).foregroundStyle(MobileTheme.label2)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(MobileTheme.cardPadding)
            }
        } else {
            InsetGroup {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    // 근무 보이기를 끈 나 — 서버는 내 줄을 늘 주지만 숫자 · 시간 대신 회색 한 줄(PR-02 ◇).
                    let hidden = row.isMe && !showWork
                    let rank: Int? = hidden ? nil : row.displayRank(index: index)
                    let next = index + 1 < rows.count ? rows[index + 1] : nil
                    let status = hidden ? nil : GroupsRules.homeStatus(row.status)
                    // 〔1.0.23〕 모든 줄이 프로필 입구다(내 줄 두 모양 → 내 프로필).
                    AingRankRow(
                        rank: rank, name: row.name, value: hidden ? nil : NowFormat.hoursMinutes(row.seconds),
                        isMine: row.isMe, mineLabel: row.isMe ? GroupsText.meChip : nil,
                        showsDivider: next.map { !row.isMe && !$0.isMe } ?? false,
                        spoken: GroupsRules.homeRowSpoken(rank: rank, row: row)
                    ) {
                        PersonAvatar(name: row.name, colorSeed: row.id, status: Self.presence(status?.kind), url: row.avatarURL, userID: row.id,
                                     size: AingRankRowMetrics.faceSize, characterHint: row.character)
                    } status: {
                        if hidden {
                            AingRankStatus(GroupsText.myRowHidden, color: MobileTheme.label2)
                        } else if let status {
                            switch status.kind {
                            case .working: AingRankStatus(status.text, color: MobileTheme.working, dot: true)
                            case .stale: AingRankStatus(status.text, color: MobileTheme.pending, dot: true)
                            case .resting: AingRankStatus(status.text, color: MobileTheme.label2)
                            }
                        }
                    }
                    .profileTap { person = profileKey(row) }
                }
            }
        }
    }

    /// 얼굴 점: 근무 중 = 초록 · 끊김 = 대기색 · 나머지 없음.
    private static func presence(_ kind: GroupHomeStatusKind?) -> PresenceStatus? {
        switch kind {
        case .working: return .working
        case .stale: return .pending
        case .resting, nil: return nil
        }
    }
}


extension GroupHomeView {
    /// 순위 줄 → 프로필 열쇠(연 그룹 = 이 그룹).
    fileprivate func profileKey(_ row: GroupPersonRankRowState) -> PersonProfileKey {
        PersonProfileKey(userID: row.id, fallbackName: row.name, groupID: groupID, origin: .groupHome, isMe: row.isMe)
    }
}

/// 내 근무 보임 띠(정보 판 아래 한 줄 — '이 그룹에 내 근무가 보여요 [끄기]' / '…안 보여요 [켜기]', PR-02).
/// `surface` + 테 · 반지름 18 · 최소 52 · 눈 기호 20(보임 = 근무 초록 · 숨김 = 회색) · 15/500 · 오른쪽 글 단추 15/600 `accent`(누르는 높이 44).
private struct GroupShowWorkBand: View {
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: isOn ? "eye" : "eye.slash").font(.system(size: 17, weight: .medium))
                .frame(width: 20, height: 20)
                .foregroundStyle(isOn ? MobileTheme.working : MobileTheme.label2)
                .accessibilityHidden(true)
            Text(isOn ? GroupsText.showWorkOnBand : GroupsText.showWorkOffBand)
                .font(MobileTheme.type15).foregroundStyle(MobileTheme.label)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: toggle) {
                Text(isOn ? GroupsText.turnOff : GroupsText.turnOn)
                    .font(MobileTheme.type15Strong).foregroundStyle(MobileTheme.accent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressedOpacityStyle())
        }
        .padding(.leading, 14).padding(.trailing, 4)
        .frame(minHeight: 52)
        .background(shape.fill(MobileTheme.surface))
        .aingEdge(shape)
    }
}

/// 〔1.0.25 · 그룹 만들 때 사진 필수 §3〕 그룹 화면 맨 위 사진 띠 — 근무 보임 띠와 같은 꼴(반지름 18 · 최소 52 · surface + accentLine 테),
/// 실패는 danger 옅은 바탕. [올리기] = 설정의 사진 바꾸기와 같은 길(고르기 → 자르기 → 올리기) · [다시 올리기] = 든 사진을 바로 올림 · 잠금은 단추 없음.
private struct GroupPhotoBandView: View {
    let band: GroupPhotoBand
    let busy: Bool
    let canChange: Bool
    @Binding var picked: PhotosPickerItem?
    let retry: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: "camera.fill").font(.system(size: 17, weight: .medium))
                .frame(width: 22, height: 22)
                .foregroundStyle(band.isError ? MobileTheme.danger : MobileTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(band.title).font(MobileTheme.type15Strong).foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = band.detail {
                    Text(detail).font(MobileTheme.type12Regular).foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if busy {
                ProgressView().frame(minWidth: 44, minHeight: 44)
            } else if let title = band.button {
                if band == .failed {
                    Button(title, action: retry)
                        .buttonStyle(AingButtonStyle(.filled, size: .sm))
                        .disabled(!canChange)
                } else {
                    PhotosPicker(selection: $picked, matching: .images) { Text(title) }
                        .buttonStyle(AingButtonStyle(.filled, size: .sm))
                        .disabled(!canChange)
                }
            }
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 6)
        .frame(minHeight: 52)
        .background(shape.fill(band.isError ? MobileTheme.dangerTint : MobileTheme.surface))
        .overlay(shape.strokeBorder(band.isError ? MobileTheme.danger.opacity(0.45) : MobileTheme.accentLine, lineWidth: 1))
    }
}

/// 정보 카드의 작은 칩([공개] [그룹장] …).
struct GroupTagChip: View {
    let text: String
    var accent = false

    var body: some View {
        Text(text).font(.caption2.weight(.semibold))
            .foregroundStyle(accent ? MobileTheme.accent : MobileTheme.label2)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(accent ? MobileTheme.accentLine : MobileTheme.separator, lineWidth: 1))
    }
}

// MARK: - 그룹 설정(톱니)

struct GroupSettingsView: View {
    let groups: GroupsStore
    let router: MobileRouter
    let groupID: String
    let now: () -> Date

    @State private var showsLeave = false
    @State private var showsDisband = false
    @State private var showsVisibility = false
    @State private var showsGoal = false
    @State private var showsName = false
    @State private var showsRotate = false
    @State private var showsInvite = false
    @State private var showsReport = false
    /// 〔1.0.24 · 그룹 사진 B1-1〕 [사진 바꾸기]로 고른 사진. 〔1.0.25 · 만들 때 사진 필수 §4〕 [지우기]는 뺐다(서버 함수는 옛 앱용 그대로).
    @State private var pickedPhoto: PhotosPickerItem?
    /// 〔1.0.24 · F07〕 연 시각(그룹 화면과 같은 규칙).
    @State private var openedAt: Date?

    var body: some View {
        Group {
            if let card = groups.cards[groupID], let home = groups.home(groupID) {
                content(card, home)
            } else {
                GroupDetailLoadingView(groups: groups, groupID: groupID, openedAt: openedAt)
            }
        }
        .onAppear { if openedAt == nil { openedAt = now() } }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GroupsText.settingsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsGoal) { GroupGoalSheet(groups: groups, groupID: groupID) }
        .sheet(isPresented: $showsName) { GroupNameSheet(groups: groups, groupID: groupID) }
        .sheet(isPresented: $showsRotate) { GroupRotateCodeSheet(groups: groups, groupID: groupID, now: now) }
        .sheet(isPresented: $showsInvite) { GroupInviteSheet(groups: groups, groupID: groupID, now: now) }
        .sheet(isPresented: $showsReport) { GroupReportSheet(groups: groups, target: .group(groupID: groupID)) }
        .groupPhotoFlow(groups: groups, groupID: groupID, picked: $pickedPhoto)
        .groupToast(groups)
    }

    /// '막은 게임' 칸 자리표(데모 캡처가 화면 위로 내린다).
    static let gameBlocksAnchor = "group.settings.gameBlocks"

    /// 데모 캡처 전용(`-AingCheckDemoGameBlocks YES` — 〔GGL v2〕 출시 전 화면 확인용) — '막은 게임' 칸이 화면 위에 오게 내린다. Release 는 아무것도 안 한다.
    private static func demoScrollToGameBlocks(_ proxy: ScrollViewProxy) {
        #if DEBUG
        guard MobileDemoGroups.gameBlocksDemo() else { return }
        DispatchQueue.main.async { proxy.scrollTo(gameBlocksAnchor, anchor: .top) }
        #endif
    }

    private func content(_ card: GroupCardState, _ home: GroupHomeState) -> some View {
        // 〔1.0.24 · 계약 §8-7-3〕 그룹장은 자기 그룹 이름을 신고하지 못한다 — 고를 것이 없으면 [이 그룹 신고] 줄을 숨긴다.
        let showsReportRow = groups.canReport && !groups.reportChoices(groupID).isEmpty
        let editsPhoto = groups.canEditGroupPhoto(groupID)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 〔1.0.24 · 그룹 사진 B1-1〕 맨 위 — 소마(운영자 관리) 갈래 밖이라 소마 그룹장 · 부그룹장도 본다(#d_juIw4xHqPWH9).
                    if editsPhoto {
                        photoSection(card)
                    }
                    SectionHeaderBar(GroupsText.sectionMine, topPadding: editsPhoto ? 22 : 8) { EmptyView() }
                    InsetGroup {
                        switchRow(GroupsText.showWorkSwitch, GroupsText.showWorkDetail, isOn: home.prefs.showWork, .showWork)
                        switchRow(GroupsText.notifySwitch, GroupsText.notifyDetail, isOn: home.prefs.notifyMuted, .notifyMuted)
                        switchRow(GroupsText.celebrateSwitch, GroupsText.celebrateDetail, isOn: home.prefs.celebrate, .celebrate)
                        GroupRow(divider: .none) {
                            Button(GroupsText.leaveGroup, role: .destructive) { showsLeave = true }
                                .font(.body).foregroundStyle(MobileTheme.danger)
                            Spacer(minLength: 0)
                        }
                    }

                    SectionHeaderBar(GroupsText.sectionInfo) { EmptyView() }
                    InsetGroup {
                        navRow(GroupsText.membersRow(card.memberCount, home.memberLimit)) {
                            router.push(GroupDestination.members(groupID: groupID), on: router.selectedTab)
                        }
                        GroupRow(divider: showsReportRow ? .inset(MobileTheme.cardPadding) : .none) {
                            Text(card.isPublic ? GroupsText.publicGroup : GroupsText.privateGroup).font(.body).foregroundStyle(MobileTheme.label)
                            Spacer(minLength: 0)
                        }
                        if showsReportRow {
                            GroupRow(divider: .none) {
                                Button(GroupsText.reportGroup) { showsReport = true }.font(.body).foregroundStyle(MobileTheme.danger)
                                Spacer(minLength: 0)
                            }
                        }
                    }

                    if card.nameHidden {
                        GroupNameHiddenNote()
                            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                            .padding(.top, 14)
                    }
                    if card.adminManaged {
                        Text(GroupsText.adminManagedNote)
                            .font(.footnote).foregroundStyle(MobileTheme.label2)
                            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                            .padding(.top, 14)
                    }
                    // 〔1.0.25 · GGL §3-1〕 '막은 게임' — 바꿀 수 없는 사람(그룹원 · 운영자 관리 그룹 · 정지)은 여기서 읽기만(안드로이드 판 14 와 같은 자리).
                    if groups.showsGameBlocks(groupID), !groups.canEditGameBlocks(groupID) {
                        GroupGameBlocksSummaryCard(keys: home.gameBlocks ?? [])
                            .padding(.top, 22)
                            .id(Self.gameBlocksAnchor)
                    }
                    if !card.adminManaged, GroupsRules.canManage(card) {
                        SectionHeaderBar(GroupsText.sectionManage) { EmptyView() }
                        // 〔GGL〕 그룹장 · 부그룹장 — 모두 막기 + 함께 하는 게임(v2 열둘 − 내린 윷 · 줄) + [막은 게임 저장]. 관리 목록 **앞**에 둔다 — 목록 끝은 [그룹 해산](위험한 단추)이
                        // 마지막이어야 해서(안드로이드는 주간 목표 카드 바로 뒤 · 아이폰은 주간 목표가 목록 첫 줄이라 그 바로 앞이 가장 가까운 자리).
                        if groups.canEditGameBlocks(groupID) {
                            GroupGameBlocksEditor(groups: groups, groupID: groupID, saved: home.gameBlocks ?? [])
                                .padding(.bottom, 12)
                                .id(Self.gameBlocksAnchor)
                        }
                        manageSection(card, home)
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.bottom, 24)
            }
            .onAppear { Self.demoScrollToGameBlocks(proxy) }
        }
        // 〔B5 · C20〕 확인 넷 = 아래 확인 시트(안드로이드와 같은 한 벌). 고르는 것 · 결과 · 문구 그대로 — 창만 바뀐다.
        .sheet(isPresented: $showsLeave) {
            let leave = leaveConfirm(card)
            AingConfirmSheet(
                title: leaveTitle(card), message: leaveMessage(card), confirmTitle: leave.title, cancelTitle: GroupsText.cancel,
                destructive: leave.destructive,
                onConfirm: {
                    showsLeave = false
                    leave.action()
                },
                onCancel: { showsLeave = false }
            )
        }
        .sheet(isPresented: $showsDisband) {
            AingConfirmSheet(
                title: GroupsText.disbandTitle(card.name), message: GroupsText.disbandBody, confirmTitle: GroupsText.disbandButton,
                cancelTitle: GroupsText.cancel,
                onConfirm: {
                    showsDisband = false
                    Task { if await groups.disband(groupID) { router.popToRoot(router.selectedTab) } }
                },
                onCancel: { showsDisband = false }
            )
        }
        .sheet(isPresented: $showsVisibility) {
            AingConfirmSheet(
                title: card.isPublic ? GroupsText.makePrivateTitle : GroupsText.makePublicTitle,
                message: card.isPublic ? GroupsText.makePrivateBody : GroupsText.makePublicBody,
                confirmTitle: card.isPublic ? GroupsText.makePrivate : GroupsText.makePublic,
                cancelTitle: GroupsText.cancel,
                destructive: false,
                onConfirm: {
                    showsVisibility = false
                    Task { await groups.setVisibility(groupID, isPublic: !card.isPublic) }
                },
                onCancel: { showsVisibility = false }
            )
        }
    }

    /// 〔1.0.24 · 그룹 사진 B1-1〕 72pt 표지 · [사진 바꾸기] · 안내 줄(정지 → 잠금 → 가림). 이 칸에는 그룹 이름 글자가 없어
    /// 표지가 홀로 "<이름> 그룹 사진"(사진 없으면 "그룹 사진 없음")으로 읽히는 아이폰의 유일한 자리다(계약 §8-5-4 — 숨기지 않는다).
    /// 〔1.0.25 · 만들 때 사진 필수 §4〕 [지우기] · 확인 · '지우는 중' 줄을 뺐다 — 새 앱은 바꾸기만.
    @ViewBuilder
    private func photoSection(_ card: GroupCardState) -> some View {
        let canChange = groups.canChangeGroupPhoto(groupID)
        let suspended = groups.createAbility == .suspended
        SectionHeaderBar(GroupsText.photoSection, topPadding: 8) { EmptyView() }
        InsetGroup {
            GroupRow(divider: .none) {
                GroupBadgeIcon(name: card.name, url: card.photoURL, size: 72, speaksMissing: true)
                Spacer(minLength: 0)
                PhotosPicker(selection: $pickedPhoto, matching: .images) { Text(GroupsText.photoChange) }
                    .buttonStyle(AingButtonStyle(.gray, size: .sm))
                    .disabled(!canChange)
            }
            if let note = suspended ? GroupsText.suspendedAction : photoNoteText(card) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(note).font(.footnote).foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // 〔1.0.27 · A15〕 정지로 막힌 줄 옆 [이의 신청].
                    if suspended { SuspensionAppealEnvironmentButton() }
                }
                .padding(.horizontal, MobileTheme.cardPadding)
                .padding(.bottom, suspended ? 0 : 12)
            }
        }
    }

    private func photoNoteText(_ card: GroupCardState) -> String? {
        switch GroupsRules.photoNote(locked: card.photoLocked, hidden: card.photoHidden) {
        case .locked?: return GroupsText.photoLockedNote
        case .hidden?: return GroupsText.photoHiddenNote
        case nil: return nil
        }
    }

    @ViewBuilder
    private func manageSection(_ card: GroupCardState, _ home: GroupHomeState) -> some View {
        let owner = GroupsRules.isOwner(card)
        InsetGroup {
            navRow(GroupsText.goalRow(hours: home.weeklyGoalHours)) { showsGoal = true }
            if home.invite != nil {
                navRow(GroupsText.inviteCodeRow, detail: home.invite.map { GroupsRules.inviteUsageLine($0, now: now()) }) { showsRotate = true }
            }
            navRow(GroupsText.requestsRow(home.requests.count), isLast: !owner && !groups.megaphoneByGroup) { showsInvite = true }
            // 명세 4 표(SF-06): 그룹장 · 부그룹장 — 이 그룹 지난 확성기로 가서 줄마다 [그룹에서 내리기].
            if groups.megaphoneByGroup {
                navRow(GroupsText.megaphoneHideRow, isLast: !owner) {
                    router.push(GroupDestination.megaphoneFeed(groupID: groupID), on: router.selectedTab)
                }
            }
            if owner {
                navRow(GroupsText.groupNameRow, detail: card.name) { showsName = true }
                navRow(GroupsText.visibilityRow, detail: card.isPublic ? GroupsText.visibilityPublic : GroupsText.visibilityPrivate) {
                    showsVisibility = true
                }
                switchRow(GroupsText.approvalSwitch, GroupsText.approvalDetail, isOn: home.joinNeedsApproval, .joinNeedsApproval)
                switchRow(GroupsText.inviteByMembersSwitch, nil, isOn: home.inviteByMembers, .inviteByMembers)
                navRow(GroupsText.assignDeputy) { router.push(GroupDestination.members(groupID: groupID), on: router.selectedTab) }
                navRow(GroupsText.transferOwner) {
                    router.push(GroupDestination.members(groupID: groupID, picksNewOwner: true), on: router.selectedTab)
                }
                GroupRow(divider: .none) {
                    Button(GroupsText.disband, role: .destructive) { showsDisband = true }
                        .font(.body).foregroundStyle(MobileTheme.danger)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func switchRow(_ title: String, _ detail: String?, isOn: Bool, _ which: GroupSwitch) -> some View {
        GroupRow(minHeight: MobileTheme.rowHeightTwoLine) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(MobileTheme.label).fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(MobileTheme.label2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MobileTheme.space2)
            Toggle(title, isOn: Binding(get: { isOn }, set: { value in Task { await groups.setSwitch(groupID, which, value) } }))
                .labelsHidden()
                .tint(MobileTheme.accent)
        }
    }

    private func navRow(_ title: String, detail: String? = nil, isLast: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding)) {
                Text(title).font(.body).foregroundStyle(MobileTheme.label)
                Spacer(minLength: MobileTheme.space2)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(MobileTheme.label2).lineLimit(1) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // 나가기 확인(명세 4-3) — 갈래 넷.
    private func leaveTitle(_ card: GroupCardState) -> String {
        switch GroupsRules.leaveConfirm(card) {
        case .member, .adminManaged: return GroupsText.leaveTitle(card.name)
        case .ownerMustTransfer: return GroupsText.ownerMustTransfer
        case .ownerAlone: return GroupsText.ownerAloneTitle
        }
    }

    private func leaveMessage(_ card: GroupCardState) -> String {
        switch GroupsRules.leaveConfirm(card) {
        case .member: return GroupsText.leaveBody
        case .adminManaged: return GroupsText.adminLeaveBody
        case .ownerMustTransfer: return ""
        case .ownerAlone: return GroupsText.ownerAloneBody
        }
    }

    @ViewBuilder
    /// 나가기 확인의 단추 하나(글 · 위험한가 · 할 일). 그룹장이 넘겨야 하면 [그룹장 넘기기] = 넘길 사람 고르기(주 단추).
    private func leaveConfirm(_ card: GroupCardState) -> (title: String, destructive: Bool, action: () -> Void) {
        switch GroupsRules.leaveConfirm(card) {
        case .ownerMustTransfer:
            return (GroupsText.transferOwner, false, {
                router.push(GroupDestination.members(groupID: groupID, picksNewOwner: true, leavesAfter: true), on: router.selectedTab)
            })
        case .ownerAlone:
            return (GroupsText.ownerAloneButton, true, { leave() })
        case .member, .adminManaged:
            return (GroupsText.leaveButton, true, { leave() })
        }
    }

    private func leave() {
        Task { if await groups.leave(groupID) { router.popToRoot(router.selectedTab) } }
    }
}

// MARK: - 멤버 화면

struct GroupMembersView: View {
    let groups: GroupsStore
    let router: MobileRouter
    let groupID: String
    /// '그룹장 넘기기'로 왔다 — 줄을 누르면 넘기기 확인.
    let picksNewOwner: Bool
    /// 〔1.0.25〕 나가기 확인에서 왔다 — 확인이 '넘기고 나가기'가 되고, 넘기면 바로 나간다(안드로이드 판 14 `transferAndLeave`).
    var leavesAfter: Bool = false
    /// 앱 시계(프로필의 '…째' · 오늘 · 이번 주).
    let now: () -> Date
    /// 프로필의 차단 · 차단 여부(메시지 스토어가 차단 관계를 쥔다).
    var messages: MessagesStore?

    @State private var pendingKick: GroupMemberState?
    /// 〔1.0.23〕 줄을 눌러 연 프로필.
    @State private var profile: PersonProfileKey?
    @State private var pendingTransfer: GroupMemberState?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let card = groups.cards[groupID]
        let home = groups.home(groupID)
        let members = GroupsRules.sortedMembers(home?.members ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if picksNewOwner {
                    Text(leavesAfter ? GroupsText.pickSuccessorThenLeave : GroupsText.transferBody).font(.footnote).foregroundStyle(MobileTheme.label2)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                }
                if let card, !members.isEmpty {
                    InsetGroup {
                        ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                            row(member, card: card, isLast: index == members.count - 1)
                        }
                    }
                } else {
                    InsetGroup { LoadingRow().padding(.horizontal, MobileTheme.cardPadding) }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, 12)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GroupsText.membersTitle(card?.memberCount ?? members.count, home?.memberLimit))
        .navigationBarTitleDisplayMode(.inline)
        // 〔B5 · C20〕 내보내기 · 그룹장 넘기기 확인 = 아래 확인 시트(둘 다 위험 — 안드로이드와 같음). 문구 · 결과 그대로.
        .sheet(isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } })) {
            if let member = pendingKick {
                AingConfirmSheet(
                    title: GroupsText.kickTitle(member.name), message: GroupsText.kickBody(member.name), confirmTitle: GroupsText.kick,
                    cancelTitle: GroupsText.cancel,
                    onConfirm: {
                        pendingKick = nil
                        Task { await groups.memberAction(groupID, userID: member.id, .kick) }
                    },
                    onCancel: { pendingKick = nil }
                )
            }
        }
        .sheet(isPresented: Binding(get: { pendingTransfer != nil }, set: { if !$0 { pendingTransfer = nil } })) {
            if let member = pendingTransfer {
                if leavesAfter {
                    // 〔1.0.25〕 넘기고 나가기 — 넘기기 → 나가기를 한 번에. 나가면 그룹 화면들을 닫고, 넘긴 뒤 나가기만 실패하면
                    // (이제 부그룹장) 설정으로 돌아가 다시 나가기를 누를 수 있게 한다.
                    AingConfirmSheet(
                        title: GroupsText.transferAndLeaveTitle(member.name), message: GroupsText.transferAndLeaveBody,
                        confirmTitle: GroupsText.transferAndLeaveButton, cancelTitle: GroupsText.cancel,
                        onConfirm: {
                            pendingTransfer = nil
                            Task {
                                switch await groups.transferAndLeave(groupID, userID: member.id) {
                                case .left: router.popToRoot(router.selectedTab)
                                case .transferredOnly: dismiss()
                                case .failed: break
                                }
                            }
                        },
                        onCancel: { pendingTransfer = nil }
                    )
                } else {
                    AingConfirmSheet(
                        title: GroupsText.transferTitle(member.name), message: GroupsText.transferBody, confirmTitle: GroupsText.transferButton,
                        cancelTitle: GroupsText.cancel,
                        onConfirm: {
                            pendingTransfer = nil
                            Task { if await groups.memberAction(groupID, userID: member.id, .transferOwner), picksNewOwner { dismiss() } }
                        },
                        onCancel: { pendingTransfer = nil }
                    )
                }
            }
        }
        .sheet(item: $profile) { key in GroupPersonSheet(groups: groups, key: key, messages: messages, router: router, now: now) }
        .groupToast(groups)
    }

    private func row(_ member: GroupMemberState, card: GroupCardState, isLast: Bool) -> some View {
        let actions = GroupsRules.memberActions(viewer: card, target: member)
        let picks = picksNewOwner && actions.contains(.transferOwner)
        return GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding + 48), isHighlighted: member.isMe) {
            // 〔1.0.23〕 얼굴 + 이름 칸이 프로필 입구다. ⋯ 메뉴는 이 단추 밖에 둔다(누름이 겹치지 않게). 넘기기 모드에서는 줄 누름을 끈다 —
            // 넘기기 확인 대신 프로필이 뜨면 안 된다.
            HStack(spacing: MobileTheme.space3) {
                PersonAvatar(name: member.name, colorSeed: member.id, url: member.avatarURL, userID: member.id, size: 36, characterHint: member.character)
                VStack(alignment: .leading, spacing: 2) {
                    PersonName(member.name, center: member.center, isMe: member.isMe,
                               chips: GroupsRules.roleBadge(member.role).map { [.accent($0)] } ?? [], onTint: member.isMe)
                    if member.isSuspended {
                        Text(GroupsText.suspendedMember).font(.caption).foregroundStyle(MobileTheme.label2)
                    }
                }
                Spacer(minLength: 0)
            }
            .profileTap(picksNewOwner ? nil : {
                profile = PersonProfileKey(userID: member.id, fallbackName: member.name, groupID: groupID, origin: .members, isMe: member.isMe)
            })
            if picks {
                Button(GroupsText.transferButton) { pendingTransfer = member }
                    .buttonStyle(AingButtonStyle(.tinted, size: .sm))
            } else if !member.isMe {
                Menu {
                    Button(GroupsText.sendMessage, systemImage: "bubble.left") { router.open(.message(peerID: member.id)) }
                    if !actions.isEmpty { Divider() }
                    ForEach(actions, id: \.self) { action in
                        menuButton(action, member)
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label2)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .accessibilityLabel("\(member.name) 메뉴")
            }
        }
    }

    @ViewBuilder
    private func menuButton(_ action: GroupMemberAction, _ member: GroupMemberState) -> some View {
        switch action {
        case .makeDeputy:
            Button(GroupsText.makeDeputy, systemImage: "person.badge.shield.checkmark") {
                Task { await groups.memberAction(groupID, userID: member.id, .makeDeputy) }
            }
        case .removeDeputy:
            Button(GroupsText.removeDeputy, systemImage: "person.badge.minus") {
                Task { await groups.memberAction(groupID, userID: member.id, .removeDeputy) }
            }
        case .transferOwner:
            Button(GroupsText.transferOwner, systemImage: "crown") { pendingTransfer = member }
        case .kick:
            Button(GroupsText.kick, systemImage: "person.fill.xmark", role: .destructive) { pendingKick = member }
        }
    }
}

/// 〔1.0.24 · F07〕 그룹 화면 · 그룹 설정이 아직 현황을 못 받았을 때 — 받는 중이면 '불러오는 중…', 연 뒤 받기가 실패했으면
/// '그룹을 불러오지 못했어요' + [다시 시도](현황을 다시 부탁한다). 예전엔 실패해도 도는 표시만 남았다.
// MARK: - 막은 게임(GGL · 1.0.25)

/// 읽기만 보는 사람의 '막은 게임' 칸 — 제목 · 요약 한 줄(없음 · 모두 · 이름들) · 그룹원 안내(안드로이드 `GroupGameBlocksCard(editable = false)`).
struct GroupGameBlocksSummaryCard: View {
    let keys: [String]

    var body: some View {
        InsetGroup {
            GroupRow(divider: .none, minHeight: MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(GameBlockText.settingsTitle).font(.subheadline).foregroundStyle(MobileTheme.label2)
                        .accessibilityAddTraits(.isHeader)
                    // 〔12-11 내림〕 내린 게임은 이름을 말하지 않는다(`GamesTakedown`).
                    Text(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(keys))).font(.body).foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(GameBlockText.settingsMemberNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// 그룹장 · 부그룹장의 '막은 게임' 칸 — 제목 · 안내 · '모두 막기' · §2 열다섯 체크 · [막은 게임 저장].
/// '모두 막기'면 낱개를 모두 켠 채 흐리게(풀려면 '모두 막기'를 먼저 끈다 — §2). 같은 값이면 저장 단추가 꺼진다(서버를 부르지 않는다).
/// 고르는 값은 저장 전까지 이 화면에만 있다 — 저장된 값이 바뀌면(다른 사람이 바꿈 · 다시 읽음) 그 값에서 다시 시작한다.
struct GroupGameBlocksEditor: View {
    let groups: GroupsStore
    let groupID: String
    let saved: [String]

    @State private var draft: [String]?

    var body: some View {
        let current = draft ?? saved
        let allOn = current.contains(GameBlockKey.all)
        let saving = groups.gameBlocksSavingIDs.contains(groupID)
        VStack(spacing: 12) {
            InsetGroup {
                GroupRow(minHeight: MobileTheme.rowHeightTwoLine) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(GameBlockText.settingsTitle).font(.body).foregroundStyle(MobileTheme.label)
                            .accessibilityAddTraits(.isHeader)
                        Text(GameBlockText.settingsLeaderNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                checkRow(GameBlockText.settingsAll, detail: GameBlockText.settingsAllDetail, checked: allOn, enabled: !saving, isLast: false) { on in
                    // 〔12-12 숨김 검토〕 끌 때 보이는 줄만 비운다 — 내린 게임을 이미 막아 둔 키는 남긴다(`GamesTakedown.keptWhenAllOff`).
                    draft = on ? [GameBlockKey.all] : GamesTakedown.keptWhenAllOff(saved)
                }
                // 〔12-11 내림〕 내린 게임(윷놀이 · 줄다리기)은 줄이 없다 — 이미 막아 둔 값은 `current` 에 남아 저장해도 지우지 않는다.
                let rows = GamesTakedown.shownBlockKeys
                ForEach(Array(rows.enumerated()), id: \.offset) { index, item in
                    checkRow(item.name, detail: nil, checked: allOn || current.contains(item.key), enabled: !saving && !allOn,
                             isLast: index == rows.count - 1) { on in
                        draft = GameBlockKey.normalized(on ? current + [item.key] : current.filter { $0 != item.key })
                    }
                }
            }
            AingButton(GameBlockText.settingsSave, kind: .tinted, size: .md, fillsWidth: true, isBusy: saving) {
                let keys = current
                Task { if await groups.setGameBlocks(groupID, keys: keys) { draft = nil } }
            }
            .disabled(saving || GameBlockKey.normalized(current) == saved)
        }
        .onChange(of: saved) { draft = nil }
    }

    /// 줄 전체가 누름 자리 — 끝의 동그라미는 그림만(화면 읽기는 줄 하나를 '선택됨'으로 읽는다).
    private func checkRow(_ title: String, detail: String?, checked: Bool, enabled: Bool, isLast: Bool,
                          onChange: @escaping (Bool) -> Void) -> some View {
        Button { onChange(!checked) } label: {
            GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding),
                     minHeight: detail == nil ? MobileTheme.rowHeight : MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body).foregroundStyle(enabled ? MobileTheme.label : MobileTheme.label2)
                    if let detail {
                        Text(detail).font(.footnote).foregroundStyle(MobileTheme.label2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: MobileTheme.space2)
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? MobileTheme.accent : MobileTheme.label3)
                    .opacity(enabled ? 1 : 0.55)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(checked ? [.isSelected] : [])
    }
}

private struct GroupDetailLoadingView: View {
    let groups: GroupsStore
    let groupID: String
    let openedAt: Date?

    var body: some View {
        let failed = openedAt.map {
            GroupsRules.detailLoadFailed(fetching: groups.boardFetching.contains(groupID), failedAt: groups.boardFailedAt[groupID], openedAt: $0)
        } ?? false
        ScrollView {
            InsetGroup {
                if failed {
                    LoadFailureRow(GroupsText.homeLoadFailed) { groups.needs(.detail(groupID: groupID)) }
                        .padding(.horizontal, MobileTheme.cardPadding)
                } else {
                    LoadingRow().padding(.horizontal, MobileTheme.cardPadding)
                }
            }
            .padding(MobileTheme.sideMargin)
        }
    }
}

/// 〔1.0.24 · F25 · 대표 #d_omVfQ263wPhw〕 운영자가 이름을 가린 그룹의 한 줄 안내(그룹 화면 · 설정).
private struct GroupNameHiddenNote: View {
    var body: some View {
        Label {
            Text(GroupsText.nameHiddenNote).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "eye.slash").accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(MobileTheme.label2)
    }
}

#endif
