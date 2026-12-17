#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

/// 제보: 쓰기(종류 · 본문 1000자 · 자동 첨부 안내) + 내가 보낸 제보(상태 · 답장). 딥링크 `feedback/<id>` 는 그 제보를 펼쳐 보인다.
struct MeFeedbackView: View {
    let store: MeStore
    @State private var expanded: Set<String> = []
    @FocusState private var editorFocused: Bool
    /// 사진 고르기로 고른 것(받는 즉시 원본을 읽어 스토어에 넘기고 비운다 — 폰 1.0.19 제보 캡처).
    @State private var pickedShots: [PhotosPickerItem] = []

    var body: some View {
        @Bindable var store = store
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    composeCard(store: store)
                        .id("compose")
                    VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                        SectionHeader(FeedbackText.mineTitle)
                        listContent
                    }
                    .id("mine")
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.rowSpacing)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await store.loadFeedback() }
            .background(MobileTheme.background.ignoresSafeArea())
            .navigationTitle(MeText.feedbackTitle)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                store.feedbackDidAppear()
                revealFocusedReport(proxy)
                #if DEBUG
                // 데모 캡처(`-AingCheckDemoFeedbackExpand fb02`): id 끝이 같은 제보를 펼쳐 둔다.
                if store.context.isDemo, let flag = ProcessInfo.processInfo.arguments.firstIndex(of: "-AingCheckDemoFeedbackExpand"),
                   ProcessInfo.processInfo.arguments.indices.contains(flag + 1) {
                    let suffix = ProcessInfo.processInfo.arguments[flag + 1].lowercased()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        for report in store.feedbackList where report.id.lowercased().hasSuffix(suffix) { expanded.insert(report.id) }
                    }
                }
                #endif
                if let target = MeDemoHooks.scrollTarget() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(target, anchor: .top) }
                }
            }
            .onDisappear { store.feedbackDidDisappear() }
            // 두 계기 — 목록이 새로 왔다(처음 연 화면) · 딥링크·알림이 또 가리켰다(이미 떠 있는 화면, 목록은 그대로일 수 있다).
            .onChange(of: store.feedbackList) { _, _ in revealFocusedReport(proxy) }
            .onChange(of: store.feedbackFocusSerial) { _, _ in revealFocusedReport(proxy) }
        }
    }

    /// 가리킨 제보가 목록에 있으면 펼치고 그 줄로 스크롤한다(없으면 목록이 올 때 다시 불린다).
    private func revealFocusedReport(_ proxy: ScrollViewProxy) {
        guard let focused = store.focusedReport else { return }
        expanded.insert(focused.id)
        DispatchQueue.main.async { proxy.scrollTo(focused.id, anchor: .top) }
    }

    private func composeCard(store: MeStore) -> some View {
        @Bindable var store = store
        return AingCard {
            // 〔1.0.27 · A15 · #d_OMdWyn3EUDJx〕 정지 중일 때만 맨 위 한 줄 + [이의 신청](그 자리에서 글 머리를 채우고 쓰기 칸으로).
            if store.isAccountSuspended {
                InlineNotice(text: SuspensionAppeal.feedbackLine, kind: .warning) {
                    store.beginSuspensionAppeal()
                    editorFocused = true
                }
            }
            Picker(MeText.feedbackKindLabel, selection: $store.feedbackKind) {
                ForEach(FeedbackKind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $store.feedbackDraft)
                    .focused($editorFocused)
                    .frame(minHeight: 140)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous).fill(MobileTheme.fill))
                    .accessibilityLabel(Text("제보 내용"))
                if store.feedbackDraft.isEmpty {
                    Text(FeedbackText.placeholder)
                        .font(.body)
                        .foregroundStyle(MobileTheme.label3Text)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            HStack(alignment: .firstTextBaseline) {
                Text(store.feedbackAutoAttachNotice)
                    .font(.caption)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(FeedbackComposer.counterText(store.feedbackDraft))
                    .font(MobileTheme.number(.caption))
                    .monospacedDigit()
                    .foregroundStyle(FeedbackComposer.isCounterWarning(store.feedbackDraft) ? MobileTheme.pending : MobileTheme.label2)
                    .fixedSize()
            }
            // 화면 캡처(폰 1.0.19 — 맥 0.3.86 과 같은 계약 · 최대 3장 · 글이 먼저 가고 그 제보에 붙는다).
            if store.feedbackShotAttachShown {
                shotsRow(store: store)
            }
            if let notice = store.feedbackNotice {
                InlineNotice(text: notice, kind: FeedbackText.isSuccessNotice(notice) ? .info : .warning)
            }
            AingButton(
                store.isSendingFeedback ? FeedbackText.sending : FeedbackText.sendAction,
                systemImage: store.isSendingFeedback ? nil : "paperplane.fill",
                kind: .filled, size: .lg, fillsWidth: true
            ) {
                editorFocused = false
                Task { await store.sendFeedback() }
            }
            .disabled(!store.canSendFeedback)
        }
    }

    /// 캡처 줄: 이름 · n/3 · [이미지 고르기](시스템 사진 고르기 — 권한 창 없음) · 붙인 썸네일(✕ 빼기) · 붙인 동안 늘 보이는 경고 한 줄.
    private func shotsRow(store: MeStore) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(FeedbackShotText.rowTitle)
                    .font(.subheadline.weight(.semibold))
                Text(FeedbackShotText.attachedCount(store.feedbackShots.count))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label2)
                Spacer(minLength: 4)
                PhotosPicker(selection: $pickedShots, maxSelectionCount: max(1, store.feedbackShotRoom), matching: .images) {
                    Label(FeedbackShotText.pickAction, systemImage: "photo.on.rectangle")
                        .font(.footnote.weight(.semibold))
                }
                .disabled(!store.canEditFeedbackShots || store.feedbackShotRoom == 0)
            }
            if store.feedbackShots.isEmpty, !store.feedbackShotPreparing {
                Text(FeedbackShotText.limitHint)
                    .font(.caption)
                    .foregroundStyle(MobileTheme.label2)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.feedbackShots) { shot in
                            Image(decorative: shot.preview.image, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 72, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Button { store.removeFeedbackShot(id: shot.id) } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title3)
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(store.isSendingFeedback)
                                    .accessibilityLabel(Text(FeedbackShotText.removeAction))
                                    .padding(2)
                                }
                        }
                        if store.feedbackShotPreparing {
                            ProgressView()
                                .frame(width: 72, height: 96)
                                .accessibilityLabel(Text(FeedbackShotText.preparing))
                        }
                    }
                }
                Text(FeedbackShotText.privacyWarning)
                    .font(.caption)
                    .foregroundStyle(MobileTheme.pending)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: pickedShots) { _, items in
            guard !items.isEmpty else { return }
            Task { @MainActor in
                var datas: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) }
                }
                pickedShots = []
                store.attachFeedbackShots(datas: datas)
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        let state = store.feedbackState
        if store.feedbackList.isEmpty {
            AingCard {
                if state.isLoading, !state.hasLoaded {
                    LoadingRow(FeedbackText.loading)
                } else if state.hasFailed, !state.hasLoaded {
                    LoadFailureRow(FeedbackText.failed, isRetrying: state.isLoading) {
                        Task { await store.loadFeedback() }
                    }
                } else {
                    Text(FeedbackText.mineEmpty)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                }
            }
        } else {
            ForEach(store.feedbackList) { report in
                MeFeedbackRow(
                    report: report,
                    now: store.context.clock.now(),
                    isExpanded: expanded.contains(report.id),
                    isFocused: store.focusedReportID == report.id,
                    isUnseenReply: store.isUnseenReply(report),
                    shotCount: store.feedbackShotCount(forReport: report.id),
                    thread: store.shownFeedbackThread(report.id),
                    footer: expanded.contains(report.id) && store.hasFollowUpFooter(report.id)
                        ? AnyView(MeFeedbackFollowUpFooter(store: store, reportID: report.id)) : nil,
                    toggle: {
                        if expanded.contains(report.id) { expanded.remove(report.id) } else { expanded.insert(report.id) }
                    }
                )
                .id(report.id)
            }
        }
    }
}

struct MeFeedbackRow: View {
    let report: FeedbackReport
    let now: Date
    let isExpanded: Bool
    let isFocused: Bool
    let isUnseenReply: Bool
    /// 이 제보에 붙은 화면 캡처 수(폰 1.0.19 — 0 이면 칩이 없다).
    var shotCount: Int = 0
    /// 〔1.0.25 · B15〕 줄 목록으로 그릴 이력(nil 이면 지금처럼 답장 한 줄 — 스위치 꺼짐 · 되돌린 서버).
    var thread: FeedbackThread? = nil
    /// 〔1.0.25 · B15〕 펼친 줄 아래 이어 쓰기 자리(칸 또는 까닭 한 줄) — 눌러 접기 영역 밖. nil 이면 자리 없음.
    var footer: AnyView? = nil
    let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 〔1.0.25 · B15〕 카드 바탕 · 테두리는 바깥 상자가, 눌러 접기 · 여백은 안 단추가 갖는다 — 펼친 줄 아래 이어 쓰기 자리는
        // 눌러 접기 영역 **밖**이다(칸을 누르다 줄이 접히지 않게). 자리가 없으면(스위치 꺼짐) 지금 카드와 같다.
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 8) {
                    // 칩은 상태 하나(뜻 색 — 초록 금지). 종류는 칩이 아니라 시각 앞 글자로(한 카드에 칩 셋이던 것, w14 비평 29).
                    HStack(alignment: .center, spacing: 6) {
                        statusChip
                        Text("\(report.kind.label) · \(FeedbackText.ageText(report.createdAt, now: now))")
                            .font(.caption)
                            .foregroundStyle(MobileTheme.label2)
                            .fixedSize(horizontal: false, vertical: true)
                        if shotCount > 0 {
                            Label(FeedbackShotText.chip(shotCount), systemImage: "photo")
                                .labelStyle(.titleAndIcon)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize()
                        }
                        Spacer(minLength: 0)
                    }
                    Text(MeFeedbackDiagnostics.userText(report.body))
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(isExpanded ? nil : 3)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if isExpanded, let version = report.appVersion, !version.isEmpty {
                        Text(MeText.feedbackVersionLine(appVersion: version, osVersion: report.osVersion))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(MobileTheme.label2)
                    }
                    if let thread {
                        // 〔1.0.25 · B15〕 주고받은 줄(오래된 것부터 · 접으면 마지막 줄 하나 + "주고받은 글 N개"). '새 답장'은 마지막 운영자 줄에.
                        let collapsed = FeedbackThreadRules.collapsed(thread)
                        let lastAdmin = FeedbackThreadRules.newReplyLineID(thread)
                        if !isExpanded, let count = collapsed.count {
                            Text(count)
                                .font(.caption)
                                .foregroundStyle(MobileTheme.label2)
                        }
                        ForEach(isExpanded ? thread.lines : collapsed.lines) { line in
                            let mine = line.from == .reporter
                            replyLine(
                                title: mine ? FeedbackThreadText.reporterHeader : FeedbackThreadText.adminHeader,
                                icon: mine ? "person.fill" : "arrowshape.turn.up.left.fill",
                                rule: mine ? MobileTheme.label3 : MobileTheme.accentLine,
                                isUnseen: !mine && isUnseenReply && line.id == lastAdmin,
                                at: line.createdAt,
                                text: line.body
                            )
                        }
                    } else if let reply = report.reply {
                        replyLine(
                            title: FeedbackText.replyBlockTitle, icon: "arrowshape.turn.up.left.fill", rule: MobileTheme.accentLine,
                            isUnseen: isUnseenReply, at: report.adminNoteAt, text: reply
                        )
                    }
                }
                .padding(MobileTheme.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text(isExpanded ? "눌러서 접기" : "눌러서 펼치기"))
            if let footer {
                VStack(alignment: .leading, spacing: 8) { footer }
                    .padding(.horizontal, MobileTheme.cardPadding)
                    .padding(.bottom, MobileTheme.cardPadding)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous).fill(MobileTheme.surface))
        .overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous)
                    .strokeBorder(MobileTheme.accent, lineWidth: 2)
            }
        }
    }

    /// 답장 한 줄(운영자 답 · 내가 이어 쓴 글) — 카드 안 카드(파랑 틴트 상자) 대신 왼쪽 선 하나로 가른다.
    private func replyLine(title: String, icon: String, rule: Color, isUnseen: Bool, at: Date?, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            replyHeader(title: title, icon: icon, isUnseen: isUnseen, at: at)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(isExpanded ? nil : 3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(rule)
                .frame(width: 3)
        }
        .padding(.top, 2)
    }

    /// 답장 머리: '답장' · '새 답장' 캡슐 · 시각. 접근성 글자 크기에서는 줄로 나눈다 — 가로 그대로면 '답/장'·'21시간/전'이 꺾이고
    /// 캡슐이 원으로 눌려 글자가 밖으로 넘쳤다(AX5 실측). 캡슐은 늘 제 크기(`fixedSize`)를 지킨다.
    @ViewBuilder
    private func replyHeader(title: String, icon: String, isUnseen: Bool, at: Date?) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                replyTitle(title, icon: icon)
                if isUnseen { replyBadge }
                replyTime(at)
            }
        } else {
            HStack(spacing: 6) {
                replyTitle(title, icon: icon)
                if isUnseen { replyBadge }
                Spacer(minLength: 4)
                replyTime(at)
            }
        }
    }

    private func replyTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.bold))
            .foregroundStyle(MobileTheme.label2)
            .fixedSize()
    }

    private var replyBadge: some View {
        AingChip(text: MeText.feedbackReplyBadge, tint: MobileTheme.accent)
    }

    @ViewBuilder
    private func replyTime(_ at: Date?) -> some View {
        if let at {
            Text(FeedbackText.ageText(at, now: now))
                .font(.caption)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 상태 칩: 미해결 = 대기(앰버) · 진행 = 파랑 · 완료·보류 = 회색(`MeText.feedbackStatusTone`).
    @ViewBuilder
    private var statusChip: some View {
        switch MeText.feedbackStatusTone(report.status) {
        case .pending: AingChip(text: report.status.label, tint: MobileTheme.pending)
        case .accent: AingChip(text: report.status.label, tint: MobileTheme.accent)
        case .neutral: AingChip(text: report.status.label, tint: MobileTheme.label2, background: MobileTheme.fill)
        }
    }
}

/// 〔1.0.25 · B15〕 펼친 줄 아래: 못 쓰는 까닭 한 줄 또는 이어 쓰기 칸(글자 수 · 다시 열림 안내 · [이어 쓰기]). 보내기 실패면 글이 남는다.
struct MeFeedbackFollowUpFooter: View {
    let store: MeStore
    let reportID: String
    @FocusState private var focused: Bool

    var body: some View {
        if let block = store.followUpBlockLine(reportID) {
            Text(block)
                .font(.caption)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        if store.isFollowUpComposerShown(reportID) {
            composer
        }
    }

    private var composer: some View {
        let draft = store.followUpDraft(reportID)
        let max = store.followUpBodyMax
        let count = FeedbackThreadRules.characterCount(draft)
        let sending = store.feedbackFollowUpSending == FeedbackThreadWire.reportKey(reportID)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: Binding(get: { store.followUpDraft(reportID) }, set: { store.setFollowUpDraft(reportID, $0) }))
                    .focused($focused)
                    .font(.subheadline)
                    .frame(minHeight: 72)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous).fill(MobileTheme.fill))
                    .accessibilityLabel(Text("이어 쓸 내용"))
                if draft.isEmpty {
                    Text(FeedbackThreadText.placeholder)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label3Text)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(store.feedbackThreads?.thread(for: reportID)?.reopens == true ? FeedbackThreadText.reopenNote : "")
                    .font(.caption)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(FeedbackThreadText.counter(count, max: max))
                    .font(MobileTheme.number(.caption))
                    .monospacedDigit()
                    .foregroundStyle(count > max ? MobileTheme.pending : MobileTheme.label2)
                    .fixedSize()
            }
            if let notice = store.followUpNotice(reportID) {
                InlineNotice(text: notice, kind: .warning)
            }
            AingButton(
                sending ? FeedbackThreadText.sending : FeedbackThreadText.send,
                systemImage: sending ? nil : "paperplane.fill",
                kind: .tinted, size: .lg, fillsWidth: true
            ) {
                focused = false
                Task { await store.sendFeedbackFollowUp(reportID) }
            }
            .disabled(!store.canSendFollowUp(reportID))
        }
    }
}
#endif
