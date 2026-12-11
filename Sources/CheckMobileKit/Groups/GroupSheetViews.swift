#if os(iOS)
import SwiftUI
import UIKit

// 초대 시트(그림 ⑥ · 명세 8) · 코드 바꾸기(8-2) · 가입 요청 목록(9-2) · 내 그룹 시트(그림 ② · 명세 5) · 이름 · 목표 시트(4-4).

/// 시트 머리 — 제목 + ✕(모든 그룹 시트가 같은 모양).
struct GroupSheetChrome<Content: View>: View {
    let title: String
    var trailingTitle: String?
    /// 〔1.0.24 · 프로필 재검토 2차〕 머리 ✕ 를 끈다(신고 보내는 중 — 끌어 닫기만 막던 R-2 의 빈 곳).
    var closeDisabled = false
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.vertical, 12)
            }
            .background(MobileTheme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 〔새 디자인 §10 · C12〕 시트 머리 = 왼쪽 ✕(모든 시트와 같은 자리 — 옛 그룹 시트만 오른쪽) · 가운데 제목 type17.
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        Text(title).font(MobileTheme.type17).foregroundStyle(MobileTheme.label)
                        if let trailingTitle { Text(trailingTitle).font(MobileTheme.type15).foregroundStyle(MobileTheme.label2) }
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(MobileTheme.label)
                    }
                    .disabled(closeDisabled)
                    .accessibilityLabel(GroupsText.close)
                }
            }
        }
    }
}

// MARK: - 초대 시트

struct GroupInviteSheet: View {
    let groups: GroupsStore
    let groupID: String
    let now: () -> Date

    @State private var copied = false
    @State private var showsRotate = false

    var body: some View {
        let card = groups.cards[groupID]
        GroupSheetChrome(title: GroupsText.inviteTitle(card?.name ?? "")) {
            if let card {
                VStack(alignment: .leading, spacing: 14) {
                    inviteBlock(card, groups.home(groupID))
                    if GroupsRules.canManage(card), let home = groups.home(groupID) {
                        manageBlock(card, home)
                    }
                }
            }
        }
        .sheet(isPresented: $showsRotate) { GroupRotateCodeSheet(groups: groups, groupID: groupID, now: now) }
        .groupToast(groups)
    }

    @ViewBuilder
    private func inviteBlock(_ card: GroupCardState, _ home: GroupHomeState?) -> some View {
        if let invite = home?.invite {
            InsetGroup {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(GroupsText.inviteCodeLabel).font(.caption).foregroundStyle(MobileTheme.label2)
                            Text(invite.code).font(MobileTheme.number(.title2, weight: .bold)).monospaced()
                                .foregroundStyle(MobileTheme.label).textSelection(.enabled)
                                .accessibilityLabel(Text("\(GroupsText.inviteCodeLabel) \(invite.code.map(String.init).joined(separator: " "))"))
                        }
                        Spacer(minLength: 0)
                        Button(copied ? GroupsText.copied : GroupsText.copy) {
                            UIPasteboard.general.string = invite.code
                            copied = true
                        }
                        .buttonStyle(AingButtonStyle(.tinted, size: .sm))
                    }
                    HStack {
                        Text(GroupsRules.inviteUsageLine(invite, now: now())).font(.footnote).foregroundStyle(MobileTheme.label2)
                        Spacer(minLength: 0)
                        if GroupsRules.canManage(card) {
                            Button(GroupsText.rotateCode) { showsRotate = true }
                                .font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.accent)
                        }
                    }
                }
                .padding(MobileTheme.cardPadding)
            }
            .onChange(of: invite.code) { copied = false }
            if groups.justCreatedGroupID == groupID {
                // 방금 만든 그룹(명세 6 결과 ◇ — MI-02 미션 보상 안내).
                InlineNotice(text: GroupsText.createdReward, kind: .info)
            }
            ShareLink(item: GroupsText.inviteShare(name: card.name, link: invite.link)) {
                Label(GroupsText.sendInviteLink, systemImage: "square.and.arrow.up")
            }
            .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
            Text(GroupsText.inviteLinkNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        } else if home == nil {
            InsetGroup { LoadingRow().padding(.horizontal, MobileTheme.cardPadding) }
        } else {
            InlineNotice(text: GroupsText.inviteLoadFailed, kind: .warning)
        }
    }

    @ViewBuilder
    private func manageBlock(_ card: GroupCardState, _ home: GroupHomeState) -> some View {
        InsetGroup {
            GroupRow(minHeight: MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(GroupsText.approvalSwitch).font(.body).foregroundStyle(MobileTheme.label)
                    Text(GroupsText.approvalDetail).font(.footnote).foregroundStyle(MobileTheme.label2)
                }
                Spacer(minLength: MobileTheme.space2)
                // 부그룹장은 읽기만(명세 8-1).
                Toggle(GroupsText.approvalSwitch, isOn: Binding(get: { home.joinNeedsApproval },
                                                                set: { value in Task { await groups.setSwitch(groupID, .joinNeedsApproval, value) } }))
                    .labelsHidden()
                    .tint(MobileTheme.accentFill)
                    .disabled(!GroupsRules.isOwner(card))
            }
            GroupRow(divider: .none) {
                Text(GroupsText.headcount(card.memberCount, home.memberLimit)).font(.body).foregroundStyle(MobileTheme.label)
                Spacer(minLength: 0)
            }
        }
        SectionHeaderBar(GroupsText.requestsTitle(home.requests.count), topPadding: 6) { EmptyView() }
        InsetGroup {
            if home.requests.isEmpty {
                Text(GroupsText.requestsEmpty).font(.subheadline).foregroundStyle(MobileTheme.label2)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(MobileTheme.cardPadding)
            } else {
                ForEach(Array(home.requests.enumerated()), id: \.element.id) { index, request in
                    GroupRow(divider: index == home.requests.count - 1 ? .none : .inset(MobileTheme.cardPadding + 48)) {
                        PersonAvatar(name: request.name, colorSeed: request.userID, userID: request.userID, size: 36, characterHint: request.character)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.name).font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label).lineLimit(1)
                            Text(MobileRelativeTime.text(for: request.requestedAt, now: now())).font(.caption).foregroundStyle(MobileTheme.label2)
                        }
                        Spacer(minLength: 0)
                        Button(GroupsText.reject) { Task { await groups.decideRequest(groupID, requestID: request.id, approve: false) } }
                            .buttonStyle(AingButtonStyle(.gray, size: .sm))
                        Button(GroupsText.approve) { Task { await groups.decideRequest(groupID, requestID: request.id, approve: true) } }
                            .buttonStyle(AingButtonStyle(.filled, size: .sm))
                    }
                }
            }
        }
    }
}

// MARK: - 코드 바꾸기

struct GroupRotateCodeSheet: View {
    let groups: GroupsStore
    let groupID: String
    let now: () -> Date

    @State private var days: Int? = 7
    @State private var uses: Int? = nil
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupSheetChrome(title: GroupsText.rotateTitle) {
            VStack(alignment: .leading, spacing: 14) {
                InsetGroup {
                    GroupRow {
                        Text(GroupsText.expiryLabel).font(.body)
                        Spacer(minLength: 0)
                        Picker(GroupsText.expiryLabel, selection: $days) {
                            ForEach(GroupsText.expiryOptions, id: \.self) { Text(GroupsText.expiryOption($0)).tag($0) }
                        }
                    }
                    GroupRow(divider: .none) {
                        Text(GroupsText.usesLabel).font(.body)
                        Spacer(minLength: 0)
                        Picker(GroupsText.usesLabel, selection: $uses) {
                            ForEach(GroupsText.useOptions, id: \.self) { Text(GroupsText.useOption($0)).tag($0) }
                        }
                    }
                }
                InlineNotice(text: GroupsText.rotateWarning, kind: .warning)
                Button(GroupsText.rotateButton) {
                    isSaving = true
                    Task {
                        let ok = await groups.rotateCode(groupID, expiresInDays: days, maxUses: uses, now: now())
                        isSaving = false
                        if ok { dismiss() }
                    }
                }
                .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
                .disabled(isSaving)
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 이름 · 목표

struct GroupNameSheet: View {
    let groups: GroupsStore
    let groupID: String

    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupSheetChrome(title: GroupsText.groupNameRow) {
            VStack(alignment: .leading, spacing: 10) {
                InsetGroup {
                    GroupRow(divider: .none) {
                        TextField(GroupsText.groupNameRow, text: $name)
                            .submitLabel(.done)
                            .onSubmit(save)
                        Text("\(name.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(GroupsText.nameLimit)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(name.trimmingCharacters(in: .whitespacesAndNewlines).count > GroupsText.nameLimit ? MobileTheme.danger : MobileTheme.label2)
                    }
                }
                Button(GroupsText.save, action: save)
                    .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
                    .disabled(GroupsRules.validGroupName(name) == nil)
            }
        }
        .presentationDetents([.medium])
        .onAppear { name = groups.cards[groupID]?.name ?? "" }
        .groupToast(groups)
    }

    private func save() {
        Task { if await groups.rename(groupID, to: name) { dismiss() } }
    }
}

struct GroupGoalSheet: View {
    let groups: GroupsStore
    let groupID: String

    @State private var hours = 20
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupSheetChrome(title: GroupsText.goalSheetTitle) {
            VStack(alignment: .leading, spacing: 14) {
                InsetGroup {
                    GroupRow(divider: .none) {
                        Stepper(GroupsText.goalHoursOption(hours), value: $hours, in: GroupsRules.goalHoursRange)
                    }
                }
                Button(GroupsText.save) {
                    Task { if await groups.setGoal(groupID, hours: hours) { dismiss() } }
                }
                .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            let saved = groups.home(groupID)?.weeklyGoalHours ?? 20
            hours = min(GroupsRules.goalHoursRange.upperBound, max(GroupsRules.goalHoursRange.lowerBound, saved))
        }
        .groupToast(groups)
    }
}

// MARK: - 내 그룹 시트

struct GroupMyGroupsSheet: View {
    let groups: GroupsStore
    /// 줄을 누르면 — 시트를 닫고 그 그룹을 고른 뒤 그룹 화면을 연다(부르는 탭이 스택에 쌓는다).
    let onOpenGroup: (String) -> Void
    /// 공개 그룹 찾기 · 새 그룹 만들기(명세 6 · 7). nil 이면 줄을 두지 않는다.
    var onFind: (() -> Void)?
    var onCreate: (() -> Void)?

    @State private var code = ""
    @State private var isJoining = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupSheetChrome(title: GroupsText.myGroupsTitle,
                         trailingTitle: GroupsText.myGroupsCount(groups.items.count, groups.teamsMax)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(GroupsText.myGroupsSubtitle).font(.footnote).foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if !groups.items.isEmpty || !groups.outgoingRequests.isEmpty {
                    InsetGroup {
                        ForEach(Array(groups.items.enumerated()), id: \.element.id) { index, item in
                            groupRow(item, isLast: index == groups.items.count - 1 && groups.outgoingRequests.isEmpty)
                        }
                        ForEach(Array(groups.outgoingRequests.enumerated()), id: \.element.id) { index, request in
                            GroupRow(divider: index == groups.outgoingRequests.count - 1 ? .none : .inset(MobileTheme.cardPadding + 52)) {
                                GroupBadgeIcon(name: request.name, url: request.photoURL, size: 40).opacity(0.55).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(request.name).font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label).lineLimit(1)
                                    Text(GroupsText.waitingApproval).font(.footnote).foregroundStyle(MobileTheme.label2)
                                    // 〔1.0.25 · GGL §3-2〕 보낸 요청 줄에도 막힌 게임 한 줄.
                                    if let line = request.gameBlocksLine {
                                        Text(line).font(.footnote).foregroundStyle(MobileTheme.label2).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer(minLength: 0)
                                Button(GroupsText.cancelRequest) { Task { await groups.cancelOutgoing(request.id) } }
                                    .buttonStyle(AingButtonStyle(.gray, size: .sm))
                            }
                        }
                    }
                }
                SectionHeaderBar(GroupsText.addGroupTitle) { EmptyView() }
                if GroupsRules.canAddGroup(count: groups.items.count, max: groups.teamsMax) {
                    addBlock
                } else {
                    InlineNotice(text: GroupsText.groupsFull(groups.teamsMax), kind: .info)
                }
            }
        }
        .groupToast(groups)
    }

    private func groupRow(_ item: GroupChipItem, isLast: Bool) -> some View {
        let card = groups.cards[item.id]
        let isSelected = groups.selectedID == item.id
        let badge = GroupsRules.myGroupBadge(item, card: card)
        return Button {
            groups.select(item.id)
            dismiss()
            onOpenGroup(item.id)
        } label: {
            GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding + 52)) {
                GroupBadgeIcon(name: item.name, url: item.photoURL, size: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.name).font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label).lineLimit(1)
                        if let card, let chip = GroupsRules.myGroupChip(card) { GroupTagChip(text: chip, accent: !card.adminManaged) }
                    }
                    if let card {
                        Text(GroupsRules.myGroupLine(card)).font(.footnote).foregroundStyle(MobileTheme.label2).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                // 〔B11e ②③ · 두 폰 합의 12-11〕 배지 하나(안 읽은 대화 · 없으면 받은 가입 요청) · 지금 고른 그룹 = 오른쪽 체크 accent, 나머지 = ›.
                if let badge { CountBadge(badge.count, muted: badge.muted) }
                if isSelected {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(MobileTheme.accent)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var addBlock: some View {
        InsetGroup {
            GroupRow(divider: onFind == nil && onCreate == nil ? .none : .inset(MobileTheme.cardPadding)) {
                TextField(GroupsText.codePlaceholder, text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.join)
                    .onSubmit(join)
                Button(GroupsText.enter, action: join)
                    .buttonStyle(AingButtonStyle(.filled, size: .sm))
                    .disabled(GroupsRules.normalizedCode(code) == nil || isJoining)
            }
            if let onFind {
                Button(action: onFind) {
                    GroupRow(divider: onCreate == nil ? .none : .inset(MobileTheme.cardPadding)) {
                        Label(GroupsText.findGroup, systemImage: "magnifyingglass").foregroundStyle(MobileTheme.label)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let onCreate {
                Button(action: onCreate) {
                    GroupRow(divider: .none, minHeight: MobileTheme.rowHeightTwoLine) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(GroupsText.createGroup, systemImage: "plus").foregroundStyle(MobileTheme.label)
                            Text(GroupsRules.createSubtitle(groups.createAbility)).font(.footnote).foregroundStyle(MobileTheme.label2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(groups.createAbility != .allowed)
            }
        }
    }

    private func join() {
        guard GroupsRules.normalizedCode(code) != nil, !isJoining else { return }
        isJoining = true
        Task {
            let opened = await groups.join(code: code)
            isJoining = false
            if let opened {
                code = ""
                dismiss()
                onOpenGroup(opened)
            }
        }
    }
}
#endif
