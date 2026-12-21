#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

// 새 그룹 만들기(명세 6) · 공개 그룹 찾기(7-1) · 미리보기 시트(7-2 · 링크 미리보기 10) · 신고 시트(7-3).

// MARK: - 새 그룹 만들기

struct GroupCreateSheet: View {
    let groups: GroupsStore
    let now: () -> Date
    /// 만들었다 — 시트를 닫은 뒤 부르는 쪽이 그 그룹의 초대 시트를 연다(명세 6 결과 ◇).
    let onCreated: (String) -> Void
    /// 만들 수 없는 계정의 다음 길(이유 카드 — [초대 코드로 들어가기] [공개 그룹 찾기]).
    var onEnterCode: (() -> Void)?
    var onFind: (() -> Void)?

    @State private var draft = GroupCreateDraft()
    /// 이 화면을 연 때의 uuid — 두 번 눌러도 그룹은 하나(계약 l.407).
    @State private var requestID = UUID().uuidString.lowercased()
    @State private var isSending = false
    /// 〔1.0.25 · 만들 때 사진 필수 §1〕 고른 사진(자르기 [완료]의 384 JPEG · 메모리에만 — 시트를 닫으면 버린다) · 미리보기.
    @State private var photoJPEG: Data?
    @State private var photoPreview: UIImage?
    @State private var pickedPhoto: PhotosPickerItem?
    /// 사진 없이 [만들기]를 눌렀다(칸 · 아래 글 빨강 — 사진을 고르면 원래대로) · 흔들림 횟수.
    @State private var photoMissingShown = false
    @State private var nudges = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupSheetChrome(title: GroupsText.createTitle) {
            if groups.createAbility == .allowed {
                form
            } else {
                reasonCard
            }
        }
        .groupToast(groups)
        .interactiveDismissDisabled(isSending)
        #if DEBUG
        .task {
            guard let mode = MobileDemoGroups.createPhoto() else { return }
            draft.name = "새벽 커피단"
            if mode == "picked", let url = MobileArtNames.url(MobileArtNames.hub("tetris"), ext: "webp"),
               let image = UIImage(contentsOfFile: url.path), let jpeg = image.jpegData(compressionQuality: 0.85) {
                photoJPEG = jpeg
                photoPreview = UIImage(data: jpeg)
            } else if mode == "nudge" {
                photoMissingShown = true
            }
        }
        #endif
    }

    private var form: some View {
        let photoNeeded = groups.teamPhotoOpen
        let ready = GroupsRules.canSubmitCreate(name: draft.name, photoOpen: photoNeeded, hasPhoto: photoJPEG != nil)
        return VStack(alignment: .leading, spacing: 8) {
            // 〔1.0.25 · 만들 때 사진 필수 §1〕 맨 위 가운데 사진 칸 — 사진 문이 열렸을 때만(닫히면 지금 그대로 사진 없이 만든다).
            if photoNeeded {
                photoField
                    .padding(.bottom, MobileTheme.space3)
            }
            InsetGroup {
                GroupRow(divider: .none) {
                    TextField(GroupsText.namePlaceholder, text: $draft.name)
                        .submitLabel(.done)
                    let count = draft.name.trimmingCharacters(in: .whitespacesAndNewlines).count
                    Text("\(count)/\(GroupsText.nameLimit)").font(.caption.monospacedDigit())
                        .foregroundStyle(count > GroupsText.nameLimit ? MobileTheme.danger : MobileTheme.label2)
                }
            }
            SectionHeaderBar(GroupsText.visibilityRow, topPadding: 14) { EmptyView() }
            InsetGroup {
                visibilityOption(isPublic: true)
                visibilityOption(isPublic: false)
            }
            InsetGroup {
                GroupRow(minHeight: MobileTheme.rowHeightTwoLine) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(GroupsText.approvalSwitch).font(.body).foregroundStyle(MobileTheme.label)
                        Text(GroupsText.approvalDetail).font(.footnote).foregroundStyle(MobileTheme.label2)
                    }
                    Spacer(minLength: MobileTheme.space2)
                    Toggle(GroupsText.approvalSwitch, isOn: $draft.needsApproval).labelsHidden().tint(MobileTheme.accent)
                }
                GroupRow(divider: .none, minHeight: MobileTheme.rowHeightTwoLine) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(GroupsText.goalHoursOption(draft.weeklyGoalHours)).font(.body).foregroundStyle(MobileTheme.label)
                        Text(GroupsText.goalStepperNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                    }
                    Spacer(minLength: MobileTheme.space2)
                    Stepper(GroupsText.goalSheetTitle, value: $draft.weeklyGoalHours, in: GroupsRules.goalHoursRange).labelsHidden()
                }
            }
            .padding(.top, 14)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(GroupsText.createNotes, id: \.self) { line in
                    Label(line, systemImage: "info.circle").font(.footnote).foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .padding(.vertical, 10)
            Button {
                send()
            } label: {
                HStack(spacing: 8) {
                    if isSending { ProgressView().tint(MobileTheme.onAccentFill) }
                    Text(GroupsText.createButton)
                }
            }
            .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
            .disabled(!ready || isSending)
            // 사진이 없어 꺼진 [만들기]를 누르면 사진 칸이 흔들린다(서버를 부르지 않는다 — 안드로이드 GroupSubmitNudgeCover 와 같은 꼴).
            .overlay {
                if photoNeeded, photoJPEG == nil, !isSending {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: nudgePhoto)
                        .accessibilityHidden(true)
                }
            }
            if photoNeeded, !ready {
                Text(GroupsText.createHint).font(MobileTheme.type13).foregroundStyle(MobileTheme.label3Text)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, MobileTheme.space1)
            }
        }
        .disabled(isSending)
        .groupPhotoPickFlow(groups: groups, picked: $pickedPhoto) { jpeg in
            photoJPEG = jpeg
            photoPreview = UIImage(data: jpeg)
            photoMissingShown = false
        }
    }

    /// 96 정사각 · 모서리 20. 빈 칸 = surface2 + 점선 테 1.5 label3 + 카메라 28 label2 · 고른 뒤 = 미리보기 + 연필 원 28 ·
    /// 사진 없이 [만들기] 누름 = 한 번 흔들림 + 테 · 기호 · 아래 글 danger. 읽는 말은 칸 하나(단추)가 한다.
    private var photoField: some View {
        let shape = RoundedRectangle(cornerRadius: GroupCreatePhotoLayout.radius, style: .continuous)
        let picked = photoJPEG != nil
        let missing = photoMissingShown && !picked
        let caption = picked ? GroupsText.createPicked : (missing ? GroupsText.createNeedPhoto : GroupsText.createPick)
        let captionColor = picked ? MobileTheme.label3Text : (missing ? MobileTheme.danger : MobileTheme.label2)
        return VStack(spacing: MobileTheme.space2) {
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if picked, let photoPreview {
                            Image(uiImage: photoPreview).resizable().scaledToFill()
                                .frame(width: GroupCreatePhotoLayout.slot, height: GroupCreatePhotoLayout.slot)
                                .clipShape(shape)
                                .overlay(shape.strokeBorder(Color.black.opacity(0.10), lineWidth: 1))
                        } else {
                            shape.fill(missing ? MobileTheme.dangerTint : MobileTheme.surface2)
                                .overlay(shape.strokeBorder(missing ? MobileTheme.danger : MobileTheme.label3,
                                                            style: StrokeStyle(lineWidth: GroupCreatePhotoLayout.dashStroke, dash: [6, 4])))
                                .overlay(Image(systemName: "camera.fill").font(.system(size: GroupCreatePhotoLayout.camera))
                                    .foregroundStyle(missing ? MobileTheme.danger : MobileTheme.label2))
                                .frame(width: GroupCreatePhotoLayout.slot, height: GroupCreatePhotoLayout.slot)
                        }
                    }
                    if picked {
                        Circle().fill(MobileTheme.accentFill)
                            .overlay(Image(systemName: "pencil").font(.system(size: 14, weight: .semibold)).foregroundStyle(MobileTheme.onAccentFill))
                            .overlay(Circle().strokeBorder(MobileTheme.background, lineWidth: 2))
                            .frame(width: GroupCreatePhotoLayout.pencil, height: GroupCreatePhotoLayout.pencil)
                            .offset(x: 6, y: 6)
                    }
                }
                .modifier(GroupPhotoShake(travel: CGFloat(nudges)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(picked ? GroupsText.createPickedSpoken : caption)
            Text(caption).font(MobileTheme.type13.weight(.medium)).foregroundStyle(captionColor)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private func nudgePhoto() {
        photoMissingShown = true
        if !reduceMotion {
            withAnimation(.linear(duration: GroupCreatePhotoLayout.shakeSeconds)) { nudges += 1 }
        }
        AccessibilityNotification.Announcement(GroupsText.createNeedPhoto).post()
    }

    private func visibilityOption(isPublic: Bool) -> some View {
        Button {
            draft.isPublic = isPublic
        } label: {
            GroupRow(divider: isPublic ? .inset(MobileTheme.cardPadding) : .none, minHeight: MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isPublic ? GroupsText.publicGroup : GroupsText.privateGroup).font(.body).foregroundStyle(MobileTheme.label)
                    Text(isPublic ? GroupsText.publicOptionNote : GroupsText.privateOptionNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                }
                Spacer(minLength: 0)
                Image(systemName: draft.isPublic == isPublic ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(draft.isPublic == isPublic ? MobileTheme.accent : MobileTheme.label3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(draft.isPublic == isPublic ? .isSelected : [])
    }

    private var reasonCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            InsetGroup {
                VStack(alignment: .leading, spacing: 6) {
                    if groups.createAbility == .suspended {
                        Text(GroupsText.cannotCreateSuspended).font(.body).foregroundStyle(MobileTheme.label)
                        // 〔1.0.27 · A15〕 정지로 막힌 줄 아래 [이의 신청].
                        SuspensionAppealEnvironmentButton()
                    } else {
                        Text(GroupsText.cannotCreateTitle).font(.headline).foregroundStyle(MobileTheme.label)
                        Text(GroupsText.createNeedsSocial).font(.subheadline).foregroundStyle(MobileTheme.label2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MobileTheme.cardPadding)
            }
            if groups.createAbility == .needsSocialAccount {
                if let onEnterCode {
                    Button(GroupsText.enterCode) { dismiss(); onEnterCode() }
                        .buttonStyle(AingButtonStyle(.tinted, size: .lg, fillsWidth: true))
                }
                if let onFind, groups.canBrowsePublic {
                    Button(GroupsText.findGroup) { dismiss(); onFind() }
                        .buttonStyle(AingButtonStyle(.tinted, size: .lg, fillsWidth: true))
                }
            }
        }
    }

    private func send() {
        guard !isSending else { return }
        isSending = true
        // 〔1.0.25 · §2〕 만들기 → (사진 문이 열렸으면) begin → 올리기 → set 동안 시트를 닫지 않고 [만들기] 자리에 진행 표시.
        let jpeg = groups.teamPhotoOpen ? photoJPEG : nil
        Task {
            let created = await groups.createWithPhoto(draft, requestID: requestID, now: now(), jpeg: jpeg)
            isSending = false
            if let created {
                dismiss()
                onCreated(created)
            }
        }
    }
}

/// 〔1.0.25 · 만들 때 사진 필수 §1〕 만들기 사진 칸 값(안드로이드 GroupCreatePhotoLayout 과 같은 값).
enum GroupCreatePhotoLayout {
    static let slot: CGFloat = 96
    static let radius: CGFloat = 20
    static let camera: CGFloat = 28
    static let pencil: CGFloat = 28
    static let dashStroke: CGFloat = 1.5
    /// 흔들림 좌우 폭 · 시간(0.35초 · 두 번 오감).
    static let shake: CGFloat = 6
    static let shakeSeconds: Double = 0.35
}

/// 사진 칸 흔들림 — `travel` 이 정수 하나 오를 때 좌우 6pt 로 두 번 오가고 제자리에 선다.
private struct GroupPhotoShake: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: GroupCreatePhotoLayout.shake * sin(travel * .pi * 4), y: 0))
    }
}

// MARK: - 공개 그룹 찾기

struct GroupFindView: View {
    let groups: GroupsStore
    let router: MobileRouter
    let now: () -> Date

    @State private var query = ""
    @State private var previewRow: GroupPublicRowState?
    /// 〔1.0.24 · B1-6 공개 줄〕 신고 대상 — 이름 보이는 줄은 그룹 신고, 이름 가린 줄은 사진 신고(`GroupsRules.publicReport`).
    @State private var reportTarget: GroupReportTarget?
    /// 미리보기 시트의 신고 단추 — 미리보기가 다 닫힌 뒤 신고 시트를 연다(시트가 닫히는 중에 새 시트를 세우면 뜨지 않는다).
    @State private var reportAfterPreview: GroupReportTarget?

    var body: some View {
        let full = !GroupsRules.canAddGroup(count: groups.items.count, max: groups.teamsMax)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if full {
                    InlineNotice(text: GroupsText.findFull(groups.teamsMax), kind: .info)
                }
                if groups.publicRows.isEmpty {
                    emptyState
                } else {
                    InsetGroup {
                        ForEach(Array(groups.publicRows.enumerated()), id: \.element.id) { index, row in
                            let report = GroupsRules.publicReport(row, canReport: groups.canReport, photoOpen: groups.teamPhotoOpen)
                            GroupPublicRow(row: row, joinDisabled: full, report: report, reportLabel: reportLabel(row, report),
                                           isLast: index == groups.publicRows.count - 1,
                                           onOpen: { previewRow = row },
                                           onJoin: { join(row) },
                                           onReport: { reportTarget = Self.target(row, report) })
                            .onAppear {
                                if index == groups.publicRows.count - 1 { Task { await groups.loadMorePublic() } }
                            }
                        }
                    }
                    if groups.publicLoading { LoadingRow().padding(.horizontal, MobileTheme.cardPadding) }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, 12)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GroupsText.findTitle)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: GroupsText.searchPrompt)
        .task(id: query) {
            // 칠 때마다 부르지 않게 잠깐 기다린다(처음 열 때는 바로).
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await groups.loadPublic(query: query)
        }
        .sheet(item: $previewRow, onDismiss: {
            if let target = reportAfterPreview {
                reportAfterPreview = nil
                reportTarget = target
            }
        }) { row in
            let report = GroupsRules.publicReport(row, canReport: groups.canReport, photoOpen: groups.teamPhotoOpen)
            GroupPublicPreviewSheet(groups: groups, row: row, now: now, onOpenGroup: { id in
                router.push(GroupDestination.home(groupID: id), on: router.selectedTab)
            }, onReport: report == nil ? nil : { reportAfterPreview = Self.target(row, report) },
               reportTitle: report == .photoOnly ? GroupsText.reportPhotoFlag : GroupsText.reportGroup)
        }
        .sheet(isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } })) {
            if let reportTarget { GroupReportSheet(groups: groups, target: reportTarget) }
        }
        .groupToast(groups)
    }

    @ViewBuilder
    private var emptyState: some View {
        // 〔새 디자인 §10 · C19〕 실패 = 공용 실패 줄 · 비었음 = 카드 밖 가운데 빈 화면(옛 카드 속 회색 한 줄).
        if groups.publicFailed {
            InsetGroup {
                LoadFailureRow(GroupsText.findFailed) { Task { await groups.loadPublic(query: query) } }
                    .padding(MobileTheme.cardPadding)
            }
        } else if groups.publicLoading || !groups.publicLoaded {
            InsetGroup { LoadingRow().padding(.horizontal, MobileTheme.cardPadding) }
        } else {
            EmptyStateView(systemImage: "magnifyingglass", message: GroupsRules.publicEmptyText(query: groups.publicQuery))
        }
    }

    /// 깃발 읽는 말: 사진만이면 "그룹 사진 신고", 첫 걸음에서 고를 줄이면 "그룹 신고", 그 밖은 지금 "이 그룹 신고"(계약 §8-2-3).
    private func reportLabel(_ row: GroupPublicRowState, _ report: GroupLeagueReport?) -> String {
        switch report {
        case .photoOnly?: return GroupsText.reportPhotoFlag
        case .group?: return groups.reportChoices(row.id).count > 1 ? GroupsText.reportGroupFlag : GroupsText.reportGroup
        case nil: return GroupsText.reportGroup
        }
    }

    private static func target(_ row: GroupPublicRowState, _ report: GroupLeagueReport?) -> GroupReportTarget {
        report == .photoOnly ? .groupPhoto(groupID: row.id) : .group(groupID: row.id)
    }

    private func join(_ row: GroupPublicRowState) {
        Task {
            if let id = await groups.joinPublic(row, now: now()) {
                router.push(GroupDestination.home(groupID: id), on: router.selectedTab)
            }
        }
    }
}

/// 공개 목록 한 줄(그림 ②): 아이콘 · 이름 · [승인제] · "12명 · 1인당 주 25시간" · [들어가기] / '승인 기다리는 중' / '내 그룹' · 깃발.
private struct GroupPublicRow: View {
    let row: GroupPublicRowState
    let joinDisabled: Bool
    /// 〔1.0.24〕 깃발 갈래(nil = 깃발 없음 — 내 그룹 줄 · 이름 가린 줄에 사진 없음 · 신고 문 닫힘).
    let report: GroupLeagueReport?
    let reportLabel: String
    let isLast: Bool
    let onOpen: () -> Void
    let onJoin: () -> Void
    let onReport: () -> Void

    var body: some View {
        GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding + 52)) {
            Button(action: onOpen) {
                HStack(spacing: MobileTheme.space3) {
                    GroupBadgeIcon(name: row.name, url: row.photoURL, size: 40).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(row.name).font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label).lineLimit(1)
                            if row.needsApproval { GroupTagChip(text: GroupsText.approvalChip) }
                        }
                        Text(GroupsText.publicLine(memberCount: row.memberCount, goalHours: row.weeklyGoalHours))
                            .font(.footnote).foregroundStyle(MobileTheme.label2).lineLimit(1)
                        // 〔1.0.25 · GGL §3-2〕 들기 전에 막힌 게임을 안다(이미 든 그룹이면 안 그림).
                        if let line = row.gameBlocksLine, !row.isMember {
                            Text(line).font(.footnote).foregroundStyle(MobileTheme.label2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing
            if report != nil {
                Button(action: onReport) { Image(systemName: "flag").font(.footnote).foregroundStyle(MobileTheme.label3) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(reportLabel)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if row.isMember {
            GroupTagChip(text: GroupsText.myGroupBadge, accent: true)
        } else if row.pendingRequestID != nil {
            Text(GroupsText.waitingApproval).font(.caption.weight(.semibold)).foregroundStyle(MobileTheme.pending)
        } else {
            // 〔B11e ④ · 두 폰 합의 12-11〕 승인제 그룹 = [요청](바로 들어가지 않는다는 것이 글자로 보인다) · 아니면 [들어가기].
            Button(row.needsApproval ? GroupsText.requestShort : GroupsText.enter, action: onJoin)
                .buttonStyle(AingButtonStyle(.filled, size: .sm))
                .disabled(joinDisabled)
        }
    }
}

// MARK: - 미리보기 시트(공개 목록 줄 · 초대 링크)

struct GroupPublicPreviewSheet: View {
    let groups: GroupsStore
    let row: GroupPublicRowState
    let now: () -> Date
    /// 들어왔다(또는 이미 든 그룹을 열기) — 시트를 닫은 뒤 그룹 화면을 연다.
    let onOpenGroup: (String) -> Void
    var onReport: (() -> Void)?
    /// 초대 링크로 왔으면 그 코드로 들어간다(`team_join(code)`). nil 이면 공개 목록 들어가기(`team_join_public`).
    var code: String?
    /// 〔1.0.24〕 신고 단추 글자 — 이름 가린 줄이면 "그룹 사진 신고"(계약 §8-5-3).
    var reportTitle: String = GroupsText.reportGroup

    @State private var isSending = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // 줄은 스토어의 최신 값(요청을 보내거나 취소하면 바뀐다)을 본다.
        let current = groups.publicRows.first { $0.id == row.id } ?? liveRow
        GroupSheetChrome(title: code == nil ? GroupsText.findTitle : GroupsText.inviteReceivedTitle) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 8) {
                    GroupBadgeIcon(name: current.name, url: current.photoURL, size: 72).accessibilityHidden(true)
                    Text(current.name).font(.title2.weight(.bold)).foregroundStyle(MobileTheme.label).multilineTextAlignment(.center)
                    HStack(spacing: 6) {
                        GroupTagChip(text: current.isPublic ? GroupsText.visibilityPublic : GroupsText.visibilityPrivate)
                        if current.needsApproval { GroupTagChip(text: GroupsText.approvalChip) }
                    }
                    Text(GroupsText.publicLine(memberCount: current.memberCount, goalHours: current.weeklyGoalHours))
                        .font(.subheadline).foregroundStyle(MobileTheme.label2)
                    // 〔1.0.25 · GGL §3-2〕 들기 전 한 줄(이미 든 그룹이면 안 그림 — '들어오는 방식' 칩과 같이).
                    if let line = current.gameBlocksLine, !current.isMember {
                        Text(line).font(.footnote).foregroundStyle(MobileTheme.label2).multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                InlineNotice(text: GroupsText.previewNotice, kind: .info)
                actions(current)
                if let onReport, groups.canReport {
                    Button(reportTitle) { dismiss(); onReport() }
                        .font(.footnote).foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .groupToast(groups)
    }

    /// 링크 미리보기 줄은 공개 목록에 없을 수 있다 — 보낸 요청은 스토어의 보낸 요청 목록으로 본다.
    private var liveRow: GroupPublicRowState {
        var row = row
        if let request = groups.outgoingRequests.first(where: { $0.groupID == row.id }) { row.pendingRequestID = request.id } else { row.pendingRequestID = nil }
        if groups.items.contains(where: { $0.id == row.id }) { row.isMember = true }
        return row
    }

    @ViewBuilder
    private func actions(_ current: GroupPublicRowState) -> some View {
        if current.isMember {
            Button(GroupsText.open) { dismiss(); onOpenGroup(current.id) }
                .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
        } else if current.pendingRequestID != nil {
            HStack {
                Text(GroupsText.waitingApproval).font(.subheadline.weight(.semibold)).foregroundStyle(MobileTheme.pending)
                Spacer(minLength: 0)
                Button(GroupsText.cancelRequest) { Task { await groups.cancelRequest(toGroup: current.id) } }
                    .buttonStyle(AingButtonStyle(.gray, size: .sm))
            }
        } else {
            Button(current.needsApproval ? GroupsText.sendRequest : GroupsText.enter) { join(current) }
                .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
                .disabled(isSending || !GroupsRules.canAddGroup(count: groups.items.count, max: groups.teamsMax))
            if !GroupsRules.canAddGroup(count: groups.items.count, max: groups.teamsMax) {
                Text(GroupsText.groupsFull(groups.teamsMax)).font(.footnote).foregroundStyle(MobileTheme.label2)
            }
        }
    }

    private func join(_ current: GroupPublicRowState) {
        isSending = true
        Task {
            let opened: String?
            if let code { opened = await groups.join(code: code) } else { opened = await groups.joinPublic(current, now: now()) }
            isSending = false
            if let opened {
                dismiss()
                onOpenGroup(opened)
            }
        }
    }
}

/// 초대 링크(`https://aing-check.vercel.app/g/<코드>` · `aingcheck://g/<코드>`)를 눌렀을 때 지금 탭 위에 뜨는 시트(명세 10).
/// 저절로 들어가지 않는다 — 미리보고 [들어가기] / [가입 요청 보내기]를 눌러야 한다.
struct GroupLinkPreviewSheet: View {
    let groups: GroupsStore
    let code: String
    let now: () -> Date
    let onOpenGroup: (String) -> Void

    @State private var outcome: GroupPreviewOutcome?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch outcome {
            case .found(let row):
                GroupPublicPreviewSheet(groups: groups, row: row, now: now, onOpenGroup: onOpenGroup, code: code)
            case .alreadyMember(let id):
                message(GroupsText.alreadyMember) {
                    Button(GroupsText.open) { dismiss(); onOpenGroup(id) }
                        .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
                }
            case let other?:
                message(GroupsRules.previewErrorText(other) ?? GroupsText.retryLater) { EmptyView() }
            case nil:
                GroupSheetChrome(title: GroupsText.inviteReceivedTitle) {
                    InsetGroup { LoadingRow().padding(.horizontal, MobileTheme.cardPadding) }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task { outcome = await groups.preview(code: code) }
    }

    private func message<Actions: View>(_ text: String, @ViewBuilder actions: () -> Actions) -> some View {
        GroupSheetChrome(title: GroupsText.inviteReceivedTitle) {
            VStack(alignment: .leading, spacing: 14) {
                InlineNotice(text: text, kind: .warning)
                actions()
            }
        }
    }
}

// MARK: - 신고 시트

/// 그룹 이름 · 대화 글 · 사람 신고(명세 7-3 · 계약 §3-11 `report_target`). 이유는 서버가 받는 넷(1:1 신고와 같은 글자),
/// '기타'면 직접 적기(200자 — 서버 char_length 와 같은 눈금). `andBlock` 이면 단추가 [신고하고 차단]이고, 신고가 받아진 뒤에만
/// `onSent` 가 불린다 — 부르는 쪽이 그때 차단한다(신고 → 차단 순서, §13-7 11-26: 차단한 뒤엔 신고가 invalid).
struct GroupReportSheet: View {
    let groups: GroupsStore
    let target: GroupReportTarget
    /// 사람 신고의 제목에 쓸 이름.
    var personName: String?
    var andBlock = false
    var onSent: () -> Void = {}

    @State private var reason: ContentReportReason?
    @State private var detail = ""
    @State private var isSending = false
    /// 〔1.0.24 · 그룹 사진 B1-4〕 첫 걸음 '무엇을 신고할까요?'에서 고른 것(그룹 신고에 [그룹 이름][그룹 사진]이 둘 다 설 때만).
    @State private var picked: GroupReportChoice?
    /// 처음 높이. 프로필에서 열 때는 꽉 — 작은 폰(SE) 반쯤 높이에선 [신고하고 차단] 아래가 잘린다(프로필 검토 1차).
    @State private var detent: PresentationDetent
    @Environment(\.dismiss) private var dismiss

    init(groups: GroupsStore, target: GroupReportTarget, personName: String? = nil, andBlock: Bool = false, startsLarge: Bool = false,
         onSent: @escaping () -> Void = {}) {
        self.groups = groups
        self.target = target
        self.personName = personName
        self.andBlock = andBlock
        self.onSent = onSent
        _detent = State(initialValue: startsLarge ? .large : .medium)
    }

    var body: some View {
        GroupSheetChrome(title: title, closeDisabled: isSending) {
            if let resolved {
                reasons(resolved)
            } else {
                pickStep
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        // 보내는 중엔 끌어 내려 닫지 못한다 — 실패 문구가 아래 화면에 가려지지 않게(사진 미리 보기와 같은 규약, 프로필 검토 R-2).
        .interactiveDismissDisabled(isSending)
        .groupToast(groups)
        #if DEBUG
        .onAppear {
            // 캡처용(`-AingCheckDemoReportReason other`) — '기타' 입력칸까지 연 모양을 본다. 데모는 DEBUG 에만 있다(검토 꼭-1).
            if MobileDemoGroups.reportReason() == "other" { reason = .other }
        }
        #endif
    }

    /// 실제로 보낼 대상. 그룹 신고(`.group`)는 고를 수 있는 것(`GroupsStore.reportChoices` — 그룹장 · `photo_mine` · 사진 문)에 따라
    /// 이름 · 사진으로 바로 가거나, 둘 다 서면 첫 걸음에서 고를 때까지 nil.
    private var resolved: GroupReportTarget? {
        guard case .group(let id) = target else { return target }
        if let picked { return picked == .photo ? .groupPhoto(groupID: id) : target }
        let choices = groups.reportChoices(id)
        if choices.count > 1 { return nil }
        return choices == [.photo] ? .groupPhoto(groupID: id) : target
    }

    /// 첫 걸음 — [그룹 이름] [그룹 사진](계약 §8-2-3 '신고 고르기').
    private var pickStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            InsetGroup {
                pickRow(GroupsText.reportPickName, .name, isLast: false)
                pickRow(GroupsText.reportPickPhoto, .photo, isLast: true)
            }
        }
    }

    private func pickRow(_ text: String, _ choice: GroupReportChoice, isLast: Bool) -> some View {
        Button {
            picked = choice
        } label: {
            GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding)) {
                Text(text).font(.body).foregroundStyle(MobileTheme.label)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reasons(_ resolved: GroupReportTarget) -> some View {
        let overflow = !ContentReportDetail.isWithinLimit(detail)
        return VStack(alignment: .leading, spacing: 12) {
                InsetGroup {
                    ForEach(Array(ContentReportReason.allCases.enumerated()), id: \.element) { index, item in
                        Button {
                            reason = item
                        } label: {
                            GroupRow(divider: index == ContentReportReason.allCases.count - 1 ? .none : .inset(MobileTheme.cardPadding)) {
                                Text(GroupsText.reportReason(item)).font(.body).foregroundStyle(MobileTheme.label)
                                Spacer(minLength: 0)
                                if reason == item { Image(systemName: "checkmark").foregroundStyle(MobileTheme.accent) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(reason == item ? .isSelected : [])
                    }
                }
                if reason == .other {
                    InsetGroup {
                        GroupRow(divider: .none) {
                            TextField(GroupsText.reportDetailPlaceholder, text: $detail, axis: .vertical).lineLimit(2...5)
                            Text("\(ContentReportDetail.length(detail))/\(GroupsText.reportDetailLimit)").font(.caption.monospacedDigit())
                                .foregroundStyle(overflow ? MobileTheme.danger : MobileTheme.label2)
                        }
                    }
                }
                if andBlock {
                    Text(GroupsText.reportAndBlockNote).font(.footnote).foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                }
                Button(andBlock ? GroupsText.reportAndBlock : GroupsText.reportSend) {
                    guard let reason else { return }
                    isSending = true
                    Task {
                        let sent = await groups.report(resolved, reason: reason, detail: reason == .other ? detail : nil)
                        isSending = false
                        if sent {
                            dismiss()
                            onSent()
                        }
                    }
                }
                .buttonStyle(AingButtonStyle(.destructive, size: .lg, fillsWidth: true))
                .disabled(reason == nil || isSending || (reason == .other && overflow))
            }
    }

    private var title: String {
        switch resolved {
        case nil: return GroupsText.reportWhichTitle
        case .group?: return GroupsText.reportGroupTitle
        case .groupPhoto?: return GroupsText.reportPhotoTitle
        case .chatMessage?: return GroupsText.reportMessageTitle
        case .profile?, .duelMatch?, .duelRoom?: return GroupsText.reportProfileTitle(personName ?? "")
        }
    }
}
#endif
