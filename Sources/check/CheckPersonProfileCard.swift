import AppKit
import CheckCore
import SwiftUI

// MARK: - 사람 프로필 카드(맥 팝업 안 덮개) — 화면 (2026-12-05)
//
// 결재 #d_ORa7uVpFoKEK "팝업 안에서 보던 화면 위에 카드 덮기" — 대표가 고른 A안 그림(`.claude/profile-1205/card-mac.png`).
// 본문 열(316)에만 어두운 막을 덮고 카드를 얹는다. 레일은 덮지 않는다(눌리면 그 패널이 열리고 카드는 화면 열쇠가 바뀌어 닫힌다).
//
// ── 지키는 것 ──
// · overlay 로만 얹는다 — 팝업 높이가 1pt 도 바뀌지 않는다. 깃발도 새로 없다(`WorkTimerStorePersonProfile` 머리).
// · 막 · 줄 · 단추는 모두 `Button(.plain)` — 키 창이 아닌 팝업의 첫 클릭이 SwiftUI 제스처에 닿지 않는다(인계 6-4).
// · `···` 는 AppKit 팝업(`NSMenu`) — `ImageRenderer` 가 SwiftUI `Menu` 를 못 그린다. 시험 실행에서는 띄우지 않는다.
// · 초 단위 값(근무 중 몇 시간째 · 오늘 · 이번 주 · 쿨타임)은 `MenuClockLeaf` 안에서만 읽는다(V0238 — 팝업 전체가 매초 다시 그려지지 않게).
// · 툴팁은 `.checkTooltip` 만(`.help` 금지).

enum PersonProfileLayout {
    /// 막 색 — 시안 `.mdim` `rgba(10,11,18,0.55)`(`profile-draft.html:128`). 이 카드에서만 시스템 토큰 밖의 색을 쓴다.
    static let dimColor = Color(red: 10 / 255, green: 11 / 255, blue: 18 / 255).opacity(0.55)
    /// 본문 열 안에서 카드가 들어서는 자리(시안 `.mcard` left/right 6 · top 22 — 본문 머리 줄이 살짝 비친다).
    static let sideInset: CGFloat = 6
    static let topInset: CGFloat = 22
    static let bottomInset: CGFloat = 6
    /// 카드 폭 = 본문 열 316 − 12, 안쪽 여백 12 → 내용 폭 280.
    /// (본문 열 폭 316 = `CheckMenuView.contentColumnWidth` — 화면 타입이라 메인 액터 값이어서 숫자로 적고 시험이 같은지 본다.)
    static let cardWidth: CGFloat = 316 - sideInset * 2
    static let padding: CGFloat = 12
    static var contentWidth: CGFloat { cardWidth - padding * 2 }
    /// 카드 최대 높이(인계 1-1): 본문 열 최소 408(레일 432 − 바깥 여백 24) − 위 22 − 아래 6.
    static let maxCardHeight: CGFloat = 380
    static let spacing: CGFloat = 8
    static let avatarSize: CGFloat = 30
    static let chipHeight: CGFloat = 18
    static let tileSpacing: CGFloat = 6
    static let tileMinHeight: CGFloat = 50
    /// 카드 안 차단 확인 시트의 본문 상한(인계 6-15): 카드 높이 − 시트 고정 크롬 100(− 안내 줄 45).
    static func sheetBodyCap(cardCap: CGFloat, hasFooterNotice: Bool) -> CGFloat {
        let chrome = padding * 2 + BlockReportSheetLayout.headerHeight + BlockReportSheetLayout.spacing * 3 + 1
            + BlockReportSheetLayout.footerRowHeight
        return max(60, cardCap - chrome - (hasFooterNotice ? BlockReportSheetLayout.footerNoticeHeight : 0))
    }
    /// 본문 열 높이에서 카드가 쓸 수 있는 높이(위 22 · 아래 6 을 뺀다, 380 을 넘지 않는다).
    static func cardCap(columnHeight: CGFloat) -> CGFloat {
        min(maxCardHeight, max(160, columnHeight - topInset - bottomInset))
    }
}

/// 본문 열 위 덮개(막 + 카드). 보이는 카드가 없으면 아무것도 그리지 않는다.
struct PersonProfileOverlay: View {
    @Bindable var store: WorkTimerStore
    /// 스냅샷 전용: 넘치는 본문을 스크롤 대신 클립으로 그린다(`ImageRenderer` 는 ScrollView 를 못 그린다). **앱은 언제나 false**.
    var clipsInsteadOfScrolling: Bool = false
    /// 스냅샷 전용: 시트의 자유 입력 칸을 글자로 그린다. **앱은 언제나 false**.
    var rendersPlainTextEditor: Bool = false

    var body: some View {
        if let card = store.personProfileCard {
            GeometryReader { proxy in
                let cap = PersonProfileLayout.cardCap(columnHeight: proxy.size.height)
                ZStack(alignment: .top) {
                    // 막 — 누르면 카드가 닫힌다(시트가 있으면 시트 먼저 · 보내는 중이면 그대로 — 스토어 한 함수).
                    Button {
                        store.dismissPersonProfileByUser()
                    } label: {
                        PersonProfileLayout.dimColor
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PersonProfileCopy.close)

                    PersonProfileCardView(
                        store: store,
                        card: card,
                        cap: cap,
                        clipsInsteadOfScrolling: clipsInsteadOfScrolling,
                        rendersPlainTextEditor: rendersPlainTextEditor
                    )
                    .padding(.top, PersonProfileLayout.topInset)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            }
            .onAppear { PersonProfileEscapeMonitor.shared.install(store: store) }
            .onDisappear { PersonProfileEscapeMonitor.shared.remove() }
        }
    }
}

/// 카드 한 장(막 없이). 시험이 따로 그려 높이를 잰다.
struct PersonProfileCardView: View {
    @Bindable var store: WorkTimerStore
    let card: PersonProfileCardModel
    var cap: CGFloat = PersonProfileLayout.maxCardHeight
    var clipsInsteadOfScrolling: Bool = false
    var rendersPlainTextEditor: Bool = false

    private typealias Layout = PersonProfileLayout

    var body: some View {
        Group {
            if let sheet = store.blockReportSheet(on: .profile) {
                // 차단 확인 시트는 카드 **자리에** 선다(확성기 페이지 · 대화 패널과 같은 규약 — 팝업은 겹쳐 띄울 자리가 없다).
                BlockReportSheetView(
                    store: store,
                    sheet: sheet,
                    rendersPlainTextEditor: rendersPlainTextEditor,
                    clipsInsteadOfScrolling: clipsInsteadOfScrolling,
                    bodyCap: Layout.sheetBodyCap(
                        cardCap: cap,
                        hasFooterNotice: sheet.kind == .report && store.reportNotice != nil
                    )
                )
            } else {
                // 들어가면 내용 높이 그대로(카드가 늘어나지 않는다), 넘치면 높이를 고정한 스크롤(스냅샷은 클립 — ScrollView 를 못 그린다).
                // `.frame(maxHeight:)` 는 쓰지 않는다 — 넉넉한 제안을 받으면 상한까지 **늘어난다**(카드 바탕이 빈 채로 길어졌다, 12-05 그림).
                PersonProfileHeightCap(cap: cap - Layout.padding * 2) {
                    ViewThatFits(in: .vertical) {
                        content
                        if clipsInsteadOfScrolling {
                            content
                                .frame(height: cap - Layout.padding * 2, alignment: .top)
                                .clipped()
                        } else {
                            ScrollView(.vertical, showsIndicators: true) { content }
                                .frame(height: cap - Layout.padding * 2)
                        }
                    }
                }
            }
        }
        .padding(Layout.padding)
        .frame(width: Layout.cardWidth, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.panelElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.border, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Layout.spacing) {
            header
            if let status = card.statusMessage, !status.isEmpty, card.shape != .blocked {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
            }
            switch card.workState {
            case .shown:
                PersonProfileWorkSection(store: store, card: card)
                if card.showsRetryRow { PersonProfileLoadFailedRow(store: store) }
            case .loading:
                Text(PersonProfileCopy.loading)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            case .failed:
                PersonProfileLoadFailedRow(store: store)
            case .hidden:
                EmptyView()
            }
            if !card.sharedGroupNames.isEmpty {
                PersonProfileSharedGroups(names: card.sharedGroupNames, photoURLs: card.sharedGroupPhotoURLs)
            }
            actions
            if let notice = card.notice {
                Text(notice.text)
                    .font(.caption)
                    .foregroundStyle(notice.isError ? CheckTheme.danger : CheckTheme.accent)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: Layout.contentWidth, alignment: .leading)
    }

    // MARK: 머리 줄

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            CheckAvatarView(
                name: card.name,
                userID: card.userID,
                avatarURL: card.avatarURL,
                size: Layout.avatarSize,
                center: nil,
                characterHint: card.characterHint
            )
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(card.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if hasTags {
                    tags
                }
            }
            Spacer(minLength: 4)
            if !card.menu.isEmpty {
                IconButton(icon: "ellipsis", help: PersonProfileCopy.more, enabled: !card.isSending) {
                    PersonProfileMenuPopup.present(card.menu) { choice in
                        handle(choice)
                    }
                }
            }
            IconButton(icon: "xmark", help: PersonProfileCopy.close, enabled: !card.isSending) {
                store.dismissPersonProfileByUser()
            }
        }
        .frame(minHeight: 44)
    }

    private var hasTags: Bool {
        card.shape == .blocked || card.shape == .suspended || card.role != nil || card.center != nil
            || (card.isFocused && PersonProfileRules.showsWork(card.shape))
    }

    @ViewBuilder
    private var tags: some View {
        HStack(spacing: 4) {
            switch card.shape {
            case .blocked:
                PersonProfileChip(text: PersonProfileCopy.blockedPerson, tint: CheckTheme.secondaryText)
            case .suspended:
                PersonProfileChip(text: PersonProfileCopy.suspended, tint: CheckTheme.danger)
            default:
                if let role = card.role { GroupRoleChip(role: role) }
                if let center = card.center { PersonProfileChip(text: center, tint: CheckTheme.secondaryText) }
                if card.isFocused, PersonProfileRules.showsWork(card.shape) {
                    PersonProfileChip(text: PersonProfileCopy.focus, tint: CheckTheme.aiToken)
                }
            }
        }
        .frame(height: Layout.chipHeight)
    }

    // MARK: 단추

    @ViewBuilder
    private var actions: some View {
        if card.confirmingUnblock {
            VStack(alignment: .leading, spacing: 6) {
                Text(PersonProfileCopy.unblockQuestion(card.name))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(2)
                Text(PersonProfileCopy.unblockQuestionDetail)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    AuthButton(title: PersonProfileCopy.cancel, icon: "xmark") { store.personProfileCancelUnblock() }
                    AuthButton(title: PersonProfileCopy.unblock, icon: "checkmark", prominent: true, action: {
                        store.personProfileConfirmUnblock()
                    }, tint: CheckTheme.accent)
                }
            }
        } else if card.unblocking {
            // 해제 요청이 날아가는 동안(설정 [차단한 사람] 줄의 '푸는 중…'과 같은 글). 끝나면 모양이 바뀌거나 빨간 줄이 선다.
            Text(PersonProfileCopy.unblocking)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if card.shape == .me {
            AuthButton(title: PersonProfileCopy.editMyProfile, icon: "pencil", prominent: true, action: {
                // 레일 [설정]과 같은 꼴 — 창 먼저, 팝오버 나중(`WindowTopAnchor.dismissMenuPopover` 주석). 스토어는 카드만 닫는다.
                store.personProfileWillOpenSettings()
                CheckSettingsWindowController.shared.show()
                WindowTopAnchor.dismissMenuPopover()
            }, tint: CheckTheme.accent)
        } else if card.showsMessage || card.poke != .hidden {
            VStack(spacing: 6) {
                if card.showsMessage {
                    AuthButton(title: PersonProfileCopy.sendMessage, icon: "bubble.left.fill", prominent: true, action: {
                        store.personProfileSendMessage()
                    }, tint: CheckTheme.accent)
                }
                PersonProfilePokeButton(store: store, userID: card.userID, state: card.poke)
            }
        }
    }

    private func handle(_ choice: PersonProfileMenuPopup.Choice) {
        switch choice {
        case .report(let reason): store.sendProfileReport(reason: reason, thenBlock: false)
        case .reportAndBlock(let reason): store.sendProfileReport(reason: reason, thenBlock: true)
        case .block: store.personProfileBlock()
        case .unblock: store.personProfileAskUnblock()
        }
    }
}

/// 받기 실패 한 줄 + [다시 시도](두 폰과 같은 글 — 덧붙임 M-3). 단추는 `Button(.plain)` — 키 창이 아닌 팝업의 첫 클릭도 먹는다.
private struct PersonProfileLoadFailedRow: View {
    let store: WorkTimerStore

    var body: some View {
        HStack(spacing: 8) {
            Text(PersonProfileCopy.loadFailed)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                store.retryPersonProfile()
            } label: {
                Text(PersonProfileCopy.retry)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.accent)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .contain)
    }
}

/// 세로 제안을 `cap` 으로 묶고 **아이 크기 그대로** 돌려주는 틀(늘어나지 않는 '최대 높이').
struct PersonProfileHeightCap: Layout {
    let cap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        return child.sizeThatFits(ProposedViewSize(width: proposal.width, height: min(proposal.height ?? cap, cap)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// 꼬리표(역할 칩 `GroupRoleChip` 과 같은 모양 — 높이 18 캡슐).
struct PersonProfileChip: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: PersonProfileLayout.chipHeight)
            .background(Capsule().fill(tint.opacity(0.16)))
            .fixedSize()
    }
}

// MARK: - 근무 줄 · 타일 셋(시계 잎)

/// 근무 줄 · '기준' 줄 · 타일 셋. 초 단위 값이라 통째로 `MenuClockLeaf` 안에서 센다 — 카드 body 는 시계를 모른다.
private struct PersonProfileWorkSection: View {
    let store: WorkTimerStore
    let card: PersonProfileCardModel

    private typealias Layout = PersonProfileLayout

    var body: some View {
        MenuClockLeaf(read: { store.personProfileWork(now: store.menuClockNow) }) { work in
            if let work {
                VStack(alignment: .leading, spacing: Layout.spacing) {
                    workLine(work.line)
                    VStack(alignment: .leading, spacing: 4) {
                        if let basis = card.basisCaption {
                            Text(basis)
                                .font(.caption2)
                                .foregroundStyle(CheckTheme.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        tiles(work)
                    }
                }
            }
        }
    }

    private func workLine(_ line: PersonProfileWorkLine) -> some View {
        let (text, color): (String, Color) = {
            switch line {
            case .working(let seconds): return (PersonProfileCopy.working(seconds), CheckTheme.working)
            case .resting: return (PersonProfileCopy.resting, CheckTheme.secondaryText)
            case .stale: return (PersonProfileCopy.stale, CheckTheme.pending)
            }
        }()
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func tiles(_ work: PersonProfileWork) -> some View {
        HStack(alignment: .top, spacing: Layout.tileSpacing) {
            tile(label: PersonProfileCopy.today, value: PersonProfileRules.hoursMinutes(work.todaySeconds)) { EmptyView() }
            tile(label: PersonProfileCopy.week, value: PersonProfileRules.hoursMinutes(work.weekSeconds)) {
                if let fraction = work.goalFraction { GoalBar(fraction: fraction) }
            }
            tile(label: PersonProfileCopy.rank, value: card.rank.map { PersonProfileCopy.rankValue($0.rank) } ?? PersonProfileCopy.rankUnknown) {
                if let rank = card.rank {
                    Text(PersonProfileCopy.rankOf(rank.of))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile<Extra: View>(label: String, value: String, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            extra()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Layout.tileMinHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 같이 있는 그룹

/// 이름표 + 그룹 이름 칩 한 줄. 넘치면 `+N` 으로 줄인다(가장 많이 들어가는 것부터 시험해 보고 고른다).
private struct PersonProfileSharedGroups: View {
    let names: [String]
    /// 같은 순서의 그룹 사진 주소(0.4.4 · B-1). 짧으면 모자란 자리는 첫 글자 네모.
    var photoURLs: [URL?] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PersonProfileCopy.sharedGroups)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
            ViewThatFits(in: .horizontal) {
                ForEach(Array(stride(from: names.count, through: 1, by: -1)), id: \.self) { shown in
                    HStack(spacing: 4) {
                        ForEach(Array(names.prefix(shown).enumerated()), id: \.offset) { index, name in
                            chip(name, badge: (url: photoURLs.indices.contains(index) ? photoURLs[index] : nil, name: name))
                        }
                        if shown < names.count {
                            chip(PersonProfileCopy.moreGroups(names.count - shown), badge: nil)
                        }
                    }
                    .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// 그룹 칩 — 표지 12pt(숨김 — 줄이 합쳐 읽고 옆에 이름 글자가 있다, CONTRACT §8-3 ⑤) + 이름. `+N` 칩은 표지 없음.
    private func chip(_ text: String, badge: (url: URL?, name: String)?) -> some View {
        HStack(spacing: 3) {
            if let badge {
                GroupPhotoBadge(name: badge.name, url: badge.url, size: 12, decorative: true)
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 120)
        }
            .padding(.horizontal, 7)
            .frame(height: PersonProfileLayout.chipHeight)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .fixedSize()
    }
}

// MARK: - [콕 찌르기]

/// 일반 콕만(울트라 · 3초 누르기 없음). 막히면 Button 이 아니라 같은 모양의 흐린 라벨 + 사유 툴팁(콕 목록 관례 — 제스처 대상을 두지 않는다).
/// 쿨타임은 초 단위라 이 잎 안에서만 읽는다.
private struct PersonProfilePokeButton: View {
    let store: WorkTimerStore
    let userID: String
    let state: PersonProfilePokeState

    var body: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .loading:
            dimmed(PersonProfileCopy.loading)
        case .blocked(let reason):
            dimmed(reason)
        case .ready:
            MenuClockLeaf(read: { store.pokeCooldownRemaining(for: userID, now: store.menuClockNow) }) { remaining in
                if remaining > 0 {
                    dimmed(PersonProfileCopy.pokeCooldown)
                } else {
                    AuthButton(title: PersonProfileCopy.poke, icon: "hand.point.right.fill", action: {
                        store.personProfilePoke()
                    }, tint: CheckTheme.accent)
                }
            }
        }
    }

    private func dimmed(_ reason: String) -> some View {
        AuthButtonFace(title: PersonProfileCopy.poke, icon: "hand.point.right.fill", tint: CheckTheme.accent)
            .opacity(0.45)
            .checkTooltip(reason)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(PersonProfileCopy.poke) — \(reason)")
    }
}

// MARK: - ··· 팝업(AppKit)

/// 프로필 전용 항목 표(`BlockReportMenuItem` 에 칸을 더하면 1:1 머리 · 오목의 ··· 도 같은 칸을 얻는다 — 인계 4-3).
/// 신고 두 항목은 사유 넷을 **하위 메뉴**로 고르고, 고른 순간 보낸다.
enum PersonProfileMenuPopup {
    enum Choice: Equatable {
        case report(ContentReportReason)
        case reportAndBlock(ContentReportReason)
        case block
        case unblock
    }

    /// 메뉴 줄 하나(시험이 읽는다 — 팝업은 시험 실행에서 띄우지 않는다).
    struct Row: Equatable {
        let title: String
        let systemImage: String
        /// 하위 메뉴(사유). 비면 줄 자체가 고르는 항목이다.
        let children: [(title: String, choice: Choice)]
        let choice: Choice?

        static func == (lhs: Row, rhs: Row) -> Bool {
            lhs.title == rhs.title && lhs.systemImage == rhs.systemImage && lhs.choice == rhs.choice
                && lhs.children.map(\.title) == rhs.children.map(\.title) && lhs.children.map(\.choice) == rhs.children.map(\.choice)
        }
    }

    static func rows(_ entries: [PersonProfileMenuEntry]) -> [Row] {
        entries.map { entry in
            switch entry {
            case .report:
                return Row(title: PersonProfileCopy.report, systemImage: "exclamationmark.bubble",
                           children: ContentReportReason.allCases.map { ($0.label, .report($0)) }, choice: nil)
            case .reportAndBlock:
                return Row(title: PersonProfileCopy.reportAndBlock, systemImage: "exclamationmark.octagon",
                           children: ContentReportReason.allCases.map { ($0.label, .reportAndBlock($0)) }, choice: nil)
            case .block:
                return Row(title: PersonProfileCopy.block, systemImage: "nosign", children: [], choice: .block)
            case .unblock:
                return Row(title: PersonProfileCopy.unblock, systemImage: "arrow.uturn.backward", children: [], choice: .unblock)
            }
        }
    }

    private final class Target: NSObject {
        let choices: [Choice]
        let onSelect: (Choice) -> Void

        init(choices: [Choice], onSelect: @escaping (Choice) -> Void) {
            self.choices = choices
            self.onSelect = onSelect
        }

        @objc func choose(_ sender: NSMenuItem) {
            guard choices.indices.contains(sender.tag) else { return }
            onSelect(choices[sender.tag])
        }
    }

    @MainActor private static var retained: Target?

    @MainActor
    static func present(_ entries: [PersonProfileMenuEntry], onSelect: @escaping (Choice) -> Void) {
        // 시험 실행에서는 띄우지 않는다 — 팝업은 사용자가 고를 때까지 돌아오지 않는다(스위트가 멈춘다).
        guard !CheckPanelVisibility.isRunningTests else { return }
        var choices: [Choice] = []
        var items: [NSMenuItem] = []
        func item(_ title: String, _ choice: Choice) -> NSMenuItem {
            let entry = NSMenuItem(title: title, action: #selector(Target.choose(_:)), keyEquivalent: "")
            entry.tag = choices.count
            choices.append(choice)
            items.append(entry)
            return entry
        }
        let popup = NSMenu()
        popup.autoenablesItems = false
        for row in rows(entries) {
            let entry: NSMenuItem
            if let choice = row.choice {
                entry = item(row.title, choice)
            } else {
                entry = NSMenuItem(title: row.title, action: nil, keyEquivalent: "")
                let sub = NSMenu(title: row.title)
                sub.autoenablesItems = false
                for child in row.children { sub.addItem(item(child.title, child.choice)) }
                entry.submenu = sub
            }
            entry.image = NSImage(systemSymbolName: row.systemImage, accessibilityDescription: nil)
            popup.addItem(entry)
        }
        // 메뉴 항목의 과녁. 메뉴가 떠 있는 동안 살아 있어야 하므로 다음 팝업까지 붙잡아 둔다(`BlockReportPopup` 과 같은 꼴).
        let target = Target(choices: choices, onSelect: onSelect)
        for entry in items { entry.target = target }
        retained = target
        popup.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: - Esc

/// 카드가 떠 있는 동안 팝업 창에 온 Esc(보조키 없음)를 삼켜 카드만 닫는다(인계 6-8 의 2안).
///
/// 왜 로컬 모니터인가: 카드 아래에 입력칸(대화 · 대화방)이 포커스를 쥐고 있으면 Esc 는 그 칸의 `cancelOperation:`(낱말 완성 창)으로 간다 —
/// 단추의 `.cancelAction` 은 거기까지 닿지 않는다. 그래서 창으로 가기 **전에** 한 번 본다.
///
/// ⚠️ 이것으로 확인할 수 있는 것은 판단까지다: SwiftUI 메뉴바 창(`MenuBarExtra(.window)`)도 자기 로컬 모니터를 단다. 로컬 모니터끼리의
/// 순서는 정해져 있지 않다(헤드리스 실측 — 앞에서 nil 을 돌려준 모니터 뒤의 것은 안 불린다). 그쪽이 Esc 로 팝업을 닫는다면 이 모니터가
/// 늦게 불린 판에서는 팝업까지 닫힌다 — 그래도 `setMenuPresented(false)` 가 카드를 닫아 낡은 카드는 남지 않는다. 실제 앱 확인은 대표 화면이 필요하다.
///
/// · 설치는 '한 번만'이 아니라 **바꿔 끼우기**(MiniGameSpaceKey 의 실사고 — `onDisappear` 가 안 오는 길이 있다).
/// · 게이트는 `isKeyWindow` 가 아니라 **카드가 보이는가 + 이벤트 창이 팝업 창인가**. 다른 창(설정 · 게임)의 Esc 는 건드리지 않는다.
@MainActor
final class PersonProfileEscapeMonitor {
    static let shared = PersonProfileEscapeMonitor()
    nonisolated static let escapeKeyCode: UInt16 = 53

    private var monitor: Any?
    private weak var store: WorkTimerStore?

    /// 순수 판정(시험이 부른다).
    nonisolated static func shouldHandle(keyCode: UInt16, flags: NSEvent.ModifierFlags, cardVisible: Bool, isPopoverWindow: Bool) -> Bool {
        keyCode == escapeKeyCode
            && flags.intersection([.command, .option, .control, .shift]).isEmpty
            && cardVisible
            && isPopoverWindow
    }

    func install(store: WorkTimerStore) {
        remove()
        self.store = store
        guard !CheckPanelVisibility.isRunningTests else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            let window = event.window
            let consumed = MainActor.assumeIsolated { () -> Bool in
                self?.handle(keyCode: keyCode, flags: flags, window: window) ?? false
            }
            return consumed ? nil : event
        }
    }

    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(keyCode: UInt16, flags: NSEvent.ModifierFlags, window: NSWindow?) -> Bool {
        guard let store else { return false }
        let popover = WindowTopAnchor.current?.window
        let isPopover = window != nil && window === popover
        guard Self.shouldHandle(keyCode: keyCode, flags: flags, cardVisible: store.visiblePersonProfile != nil,
                                isPopoverWindow: isPopover) else { return false }
        return store.dismissPersonProfileByUser()
    }
}
