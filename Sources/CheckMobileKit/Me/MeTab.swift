#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 나 탭 화면(SPEC-ios §3.6 · w15 재디자인). 루트: **무대**(착용 캐릭터 · 이름 · 팀 · 센터 · 큰 루비 칩 · 근무 상태 · [캐릭터 바꾸기][상점])
/// → **[미션] 줄**(v1.0.13 — 「이번 주 근무」 카드와 「도전 미션」 절은 이 줄 뒤의 미션 화면으로 갔다) → **기록**(회고 한 줄 +
/// 12주 근무 · AI 토큰 잔디가 스크롤 없이 한눈에 + 지난주 근무 리듬) → 프로필 · 제보 · 설정 그룹.
/// 하위 화면은 `MeDestination` 을 `router.pathBinding(for: .me)` 에 쌓는다. 딥링크 `me` · `me/shop` · `me/settings` · `feedback[/<id>]`.
struct MeTab: View {
    let store: MeStore

    var body: some View {
        let router = store.context.router
        NavigationStack(path: router.pathBinding(for: .me)) {
            MeHomeView(store: store)
                .navigationDestination(for: MeDestination.self) { destination in
                    switch destination {
                    case .shop: MeShopView(store: store)
                    case .characters: MeCharacterPickerView(store: store)
                    case .profile: MeProfileView(store: store)
                    case .feedback: MeFeedbackView(store: store)
                    case .settings: MeSettingsView(store: store)
                    // 차단 목록은 메시지 스토어가 쥔다(차단은 메시지 관계다 — 나 탭이 같은 목록을 두 벌 갖지 않는다).
                    case .blocked: MeBlockedPeopleView(messages: store.context.links.messages)
                    // 잔디 상세(칸 탭 → 그 날 실제 값). sheet 가 아니라 push 인 이유: 시트는 "돌아올 것이 전제인 짧은 확인·고르기"에 쓴다
                    // (차단 목록 · 할 일 · 오목 대국). 잔디 상세는 제목과 뒤로가 필요한 **읽기 화면**이다.
                    case .grass(let axis): MeGrassDetailView(store: store, initialAxis: axis)
                    // v1.0.13 「미션」 — 루트에서 나간 「이번 주 근무」 카드 + 「도전 미션」 절이 사는 화면. 잔디 상세와 같은
                    // 이유로 push 다(제목과 뒤로가 필요한 읽기 화면이고, 받기는 '짧은 확인'이 아니라 이 화면에서 계속 한다).
                    case .missions: MeMissionsView(store: store)
                    // 〔1.0.24 · A02〕 루비 내역 — 상점에서 쌓는 읽기 화면(잔디 상세와 같은 까닭으로 push).
                    case .rubyLedger: MeRubyLedgerView(store: store)
                    }
                }
                .navigationDestination(for: GroupDestination.self) { destination in
                    // 1.0.20 보완 4 — 나 탭 '내 그룹' 줄 → 내 그룹 시트 → 그룹 화면(나 탭 스택에 쌓는다).
                    if let groups = store.context.links.groups {
                        GroupDestinationView(destination: destination, groups: groups, router: router, now: { store.context.clock.now() },
                                             messages: store.context.links.messages)
                    }
                }
        }
        .onAppear {
            consumeRoute()
            if let destination = MeDemoHooks.takeInitialDestination() {
                router.push(destination, on: .me)
            }
            store.tabDidAppear()
        }
        .onDisappear { store.tabDidDisappear() }
        .onChange(of: router.routeSerial) { consumeRoute() }
    }

    private func consumeRoute() {
        if let route = store.context.router.consumePendingRoute(for: .me) {
            store.open(route)
        }
    }
}

// MARK: - 루트

struct MeHomeView: View {
    let store: MeStore
    /// 1.0.20 — '내 그룹' 줄이 여는 내 그룹 시트.
    @State private var showsMyGroups = false

    var body: some View {
        content
            .sheet(isPresented: $showsMyGroups) {
                if let groups = store.context.links.groups {
                    GroupMyGroupsSheet(groups: groups, onOpenGroup: { id in
                        store.context.router.push(GroupDestination.home(groupID: id), on: .me)
                    })
                }
            }
    }

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                    MeStageCard(store: store)
                        .id(MeAnchor.header)
                    // v0.3.66 생일 선물 '다시 열기' 줄 — 축하 시트를 고르지 않고 닫았으면 **수령할 때까지** 무대 바로 아래에 선다
                    // (열린 선물이 없거나 시트가 떠 있으면 아무것도 그리지 않는다).
                    MeCakeGiftReopenRow(store: store)
                    // ★ 1.0.13 「일일 미션」 절은 **여기 두지 않는다.** 한때 주간 카드 위에 뒀었는데, 같은 날
                    //   사용자가 정반대를 지시했다: "폰에서 나 탭에 미션들 쭈루룩 다 나열하니까 칸이 너무 길어져.
                    //   미션 창 버튼 두고 그거 누르면 미션 페이지 따로 있게 해줘." 루트에 미션 블록을 하나 더
                    //   세우는 것은 그 지시를 **더 나쁘게** 만드는 일이다.
                    //   자리는 [미션] 화면 안, 맥 0.3.64 와 같은 **일일 → 주간 → 누적** 순서다(두 기계가 같아야 한다).
                    //   루트에는 [미션] 줄 하나만 남고, 받을 것이 있는지는 그 줄의 배지가 말한다
                    //   (`missionClaimableCount` = 일일 + 누적 + 주간, 날을 넘긴 일일 줄은 뺀다).
                    // v1.0.13 [미션] 줄 — 「이번 주 근무」 카드와 「도전 미션」 절(9줄 ≈ 672pt)이 여기서 루트를
                    // 두 화면 넘게 늘이고 있었다(사용자 지시 2026-10-23). 둘은 미션 화면으로 갔고 여기 남은 것은
                    // 줄 하나다. 자리는 그대로 루비 칩 바로 아래다 — "루비가 어디서 오는가"는 여전히 머리 옆에서 보인다.
                    if let groups = store.context.links.groups, groups.isVisible {
                        // 1.0.20 보완 4 — 미션 줄 바로 위 '내 그룹' 한 줄. 켜는 날까지 숨김.
                        MeMyGroupsRow(groups: groups) { showsMyGroups = true }
                    }
                    MeMissionsRow(store: store)
                        .id(MeAnchor.missions)
                    // 카드 경계 = 시간 범위 하나. 무대 → 「지난주」(회고 + 근무 리듬) → 「최근 12주」(잔디 두 벌) → 메뉴 순으로
                    // 범위가 단조롭게 넓어진다. 예전에는 [회고 + 잔디] 뒤에 [리듬]이 따로 서서 지난주 → 12주 → 지난주로 튀었다
                    // (사용자 지적 0.3.31). 기록이 먼저, 메뉴 그룹이 마지막인 것은 그대로다(w15 검증 낮음 2).
                    MeRecordsCard(store: store)
                        .id(MeAnchor.records)
                    MeGrassCard(store: store)
                        .id(MeAnchor.tokenGrass)
                    // 「AI 리밋」은 범위가 아니라 **축**으로 갈린 카드다(5시간 + 주간이 한 카드 안에 있다 — 범위 단조성에
                    // 들어맞지 않는다). 잔디 **뒤**에 두는 까닭: 잔디까지가 '지난 기록'이고 리밋은 '지금 남은 한도'라
                    // 시제가 바뀐다. 메뉴 그룹은 그대로 마지막이다.
                    MeAILimitsCard(store: store)
                        .id(MeAnchor.aiLimits)
                    MeMenuGroup(store: store)
                        .id(MeAnchor.menu)
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.top, MobileTheme.space1)
                .padding(.bottom, MobileTheme.space6)
            }
            .refreshable { await store.refreshRoot() }
            .background(MobileTheme.background.ignoresSafeArea())
            .navigationTitle(AingTab.me.title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.context.router.push(MeDestination.settings, on: .me)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(MobileTheme.label)
                    }
                    .accessibilityLabel(Text(MeText.settingsTitle))
                }
            }
            .onAppear { MeDemoHooks.scrollIfRequested(proxy) }
        }
    }
}

/// 루트 스크롤 앵커(데모 스크린샷이 아래 절을 찍을 때 쓴다).
enum MeAnchor: String {
    case header, records, tokenGrass, characters, menu, rhythm, missions, dailyMissions
    /// v0.3.45 「AI 리밋」 카드. 이름은 데모 스크린샷 명령(`-AingCheckDemoMeAnchor aiLimits`)의 인자다 — 바꾸면
    /// 저장소 밖 스크린샷 스크립트가 깨진다(`MeDesignContractTests` 가 이름 목록을 되묻는다).
    case aiLimits
}

// MARK: - 무대(A 09 구성)

/// 착용 캐릭터를 크게 세운 무대 카드. 캐릭터 132pt(원·링 없이 전신) + 발밑 빛(근무 상태 색) · 이름 · 팀 · 센터 · 큰 루비 칩(→ 상점) ·
/// 근무 상태 한 줄 · [캐릭터 바꾸기][상점]. 접근성 글자 크기에서는 캐릭터를 위로 올리고 버튼을 세로로 쌓는다.
struct MeStageCard: View {
    let store: MeStore
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 무대 캐릭터 크기(시안 A 112×126 · 명세 120~140).
    private let artSize: CGFloat = 132

    var body: some View {
        let mood = presence
        let id = store.equippedCharacterID
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                        stage(id: id, mood: mood)
                            .frame(maxWidth: .infinity)
                        identity(mood: mood)
                    }
                } else {
                    HStack(alignment: .center, spacing: MobileTheme.space2) {
                        stage(id: id, mood: mood)
                        identity(mood: mood)
                        Spacer(minLength: 0)
                    }
                }
            }
            if store.headerState.hasFailed, !store.headerState.hasLoaded {
                LoadFailureRow(MeText.headerLoadFailed, isRetrying: store.headerState.isLoading) {
                    Task { await store.loadHeader() }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MobileTheme.space2) { actions }
                VStack(spacing: MobileTheme.space2) { actions }
            }
        }
        .padding(.top, MobileTheme.space2)
        .padding([.horizontal, .bottom], MobileTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous).fill(MobileTheme.surface))
    }

    /// 내 근무 상태: 지금 탭 내 카드(가장 새 값) → 없으면 위젯 스냅샷의 지난 값 → 둘 다 없으면 모름(nil).
    private var presence: CharacterMood? {
        if let card = store.context.links.now?.myCard(now: store.context.clock.now()) {
            return MeText.stageMood(isWorking: card.isWorking, isStale: card.isStale)
        }
        return store.context.widgetSnapshots.current?.me.map { CharacterMood($0.resolvedStatus) }
    }

    private func stage(id: String, mood: CharacterMood?) -> some View {
        ZStack(alignment: .bottom) {
            // 발밑 빛(시안 A .a-floor) — 색은 근무 상태 뜻 색(모르면 회색).
            Ellipse()
                .fill(RadialGradient(
                    colors: [floorTint(mood).opacity(0.45), floorTint(mood).opacity(0.12), .clear],
                    center: .center, startRadius: 0, endRadius: 62
                ))
                .frame(width: 122, height: 28)
                .accessibilityHidden(true)
            CharacterPortrait(id: id, mood: mood ?? .plain, size: artSize, framed: false)
                .shadow(color: .black.opacity(0.22), radius: 8, y: 6)
                .padding(.bottom, 10)
        }
        .frame(width: artSize + 6, height: artSize + 12)
    }

    private func floorTint(_ mood: CharacterMood?) -> Color {
        switch mood {
        case .working: return MobileTheme.workingDot
        case .lost: return MobileTheme.pendingDot
        case .off: return MobileTheme.offWorkDot
        case .plain, nil: return MobileTheme.label3
        }
    }

    private func identity(mood: CharacterMood?) -> some View {
        // 이메일은 프로필을 **받았는데** 별명이 비었을 때만 제목으로 쓴다 — 못 받은 채(오프라인) 이메일을 제목으로 세우던 결함(통합 검증 E-me).
        let email = store.headerState.hasLoaded ? store.context.session.profile?.email : nil
        let name = store.displayName ?? email ?? MeText.meFallbackName
        return VStack(alignment: .leading, spacing: 7) {
            Text(name)
                .font(MobileTheme.title(.title))
                .foregroundStyle(MobileTheme.label)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            teamLine
            RubyBalanceChip(store.rubyBalance, style: .large) {
                store.context.router.push(MeDestination.shop, on: .me)
            }
            .accessibilityHint(Text("상점 열기"))
            .padding(.vertical, -5)
            statusLine(mood: mood)
        }
    }

    /// 팀 이름 + 센터 배지(이름 뒤). 한 줄에 안 들어가면 배지를 아래 줄로(잘리지 않게).
    /// 1.0.20 그룹 모드: 고른 그룹 이름(+ "외 n") · 0개면 "그룹 없음"(명세 13).
    private var teamLine: some View {
        let groups = store.context.links.groups
        let groupMode = groups.map { $0.isVisible } == true
        let label = groupMode
            ? GroupsRules.meProfileLine(items: groups?.items ?? [], selectedID: groups?.selectedID)
            : (store.teamName ?? MeText.noTeam)
        // 〔1.0.24 · 그룹 사진 B-17〕 그룹 모드면 고른 그룹(없으면 첫 그룹) 표지 18pt — 옆에 이름 글자가 보여 숨김(계약 §8-5-4).
        let badgeItem = groupMode ? (groups?.items.first { $0.id == groups?.selectedID } ?? groups?.items.first) : nil
        let team = HStack(spacing: 6) {
            if let badgeItem {
                GroupBadgeIcon(name: badgeItem.name, url: badgeItem.photoURL, size: 18).accessibilityHidden(true)
            }
            Text(label)
                .font(.subheadline)
                .foregroundStyle(MobileTheme.label2)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                team.lineLimit(1)
                CenterBadge(store.centerServerValue)
            }
            VStack(alignment: .leading, spacing: 4) {
                team.fixedSize(horizontal: false, vertical: true)
                CenterBadge(store.centerServerValue)
            }
        }
    }

    /// "● 근무 중 · 여우 착용 중". 착용값을 모르면 불러오는 중 · 실패 문구.
    private func statusLine(mood: CharacterMood?) -> some View {
        let wear: Text
        if store.equippedLoaded {
            wear = Text(MeText.wearing(MeCharacterCards.displayName(for: store.equippedCharacterID)))
                .foregroundStyle(MobileTheme.label2)
        } else if store.equippedLoadFailed {
            wear = Text(MeText.equippedLoadFailed).foregroundStyle(MobileTheme.pending)
        } else {
            wear = Text(MeText.loading).foregroundStyle(MobileTheme.label2)
        }
        let status = mood.flatMap(MeText.stageStatus)
        let line = status.map { Text($0).fontWeight(.semibold).foregroundStyle(statusColor(mood)) + Text(" · ").foregroundStyle(MobileTheme.label2) + wear } ?? wear
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let mood, let dot = mood.ring {
                StatusDot(dot)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            }
            line
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func statusColor(_ mood: CharacterMood?) -> Color {
        switch mood {
        case .working: return MobileTheme.working
        case .lost: return MobileTheme.pending
        case .off: return MobileTheme.offWork
        case .plain, nil: return MobileTheme.label2
        }
    }

    @ViewBuilder
    private var actions: some View {
        AingButton(MeText.changeCharacter, systemImage: "person.crop.square", kind: .tinted, size: .md, fillsWidth: true) {
            store.context.router.push(MeDestination.characters, on: .me)
        }
        AingButton(MeText.shopTitle, systemImage: "bag", kind: .tinted, size: .md, fillsWidth: true) {
            store.context.router.push(MeDestination.shop, on: .me)
        }
    }
}

// MARK: - 메뉴 그룹(시안 B)

/// 프로필 · 제보 · 설정 — 인셋 그룹 한 장 안의 행(회색 기호 타일 · 제목 · 오른쪽 보조 글자 또는 '새 답장' · ›).
struct MeMenuGroup: View {
    let store: MeStore

    var body: some View {
        InsetGroup {
            row(.profile, title: MeText.profileTitle, detail: MeText.profileMenuDetail, systemImage: "person.fill", divider: .inset(Self.textInset))
            row(.feedback, title: MeText.feedbackTitle, detail: MeText.feedbackMenuDetail, systemImage: "exclamationmark.bubble.fill",
                showsReply: store.hasUnseenFeedbackReply, divider: .inset(Self.textInset))
            row(.settings, title: MeText.settingsTitle, detail: MeText.settingsMenuDetail, systemImage: "gearshape.fill", divider: .none)
        }
    }

    /// 구분선 시작 = 좌 여백 16 + 타일 30 + 틈 12.
    private static let textInset: CGFloat = MobileTheme.cardPadding + 30 + MobileTheme.space3

    private func row(_ destination: MeDestination, title: String, detail: String, systemImage: String, showsReply: Bool = false, divider: GroupRow<AnyView>.Divider) -> some View {
        Button {
            store.context.router.push(destination, on: .me)
        } label: {
            GroupRow(divider: divider, minHeight: 50) {
                AnyView(MeMenuRowContent(title: title, detail: detail, systemImage: systemImage, showsReply: showsReply))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MeRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text(showsReply ? "새 답장이 있어요" : ""))
    }
}

private struct MeMenuRowContent: View {
    let title: String
    let detail: String
    let systemImage: String
    let showsReply: Bool

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(uiColor: .systemGray)))
            .accessibilityHidden(true)
        // 큰 글자에서 보조 글자가 제목을 밀어내면 보조 글자를 뺀다(제목·'새 답장'·› 는 남는다).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MobileTheme.space2) {
                titleText.lineLimit(1)
                Spacer(minLength: MobileTheme.space2)
                if showsReply { replyBadge } else { detailText.lineLimit(1) }
            }
            HStack(spacing: MobileTheme.space2) {
                titleText.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MobileTheme.space2)
                if showsReply { replyBadge }
            }
        }
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(MobileTheme.label3)
            .accessibilityHidden(true)
    }

    private var titleText: some View {
        Text(title)
            .font(.body)
            .foregroundStyle(MobileTheme.label)
    }

    private var detailText: some View {
        Text(detail)
            .font(.subheadline)
            .foregroundStyle(MobileTheme.label2)
    }

    private var replyBadge: some View {
        Text(MeText.feedbackReplyBadge)
            .font(.caption.weight(.bold))
            .foregroundStyle(MobileTheme.onAccentFill)
            .padding(.horizontal, 8)
            .frame(minHeight: 20)
            .background(Capsule().fill(MobileTheme.accentFill))
            .fixedSize()
    }
}

/// 그룹 행 누름 모양: 누르는 동안 옅은 칠.
struct MeRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? MobileTheme.fill2 : Color.clear)
    }
}

// MARK: - 데모 훅(DEBUG 전용)

/// 데모 스크린샷용: `-AingCheckDemoMeAnchor records|menu|rhythm|tokenGrass` 이면 루트를 그 절까지 내린다.
/// (0.3.31 배치 변경 후 잔디는 자기 카드로 나갔다 — 잔디까지 내리려면 `tokenGrass`. `rhythm` 은 기록 카드 **안** 블록을 가리킨다.)
/// 스토어 동작은 바꾸지 않는다(스크롤 위치만). Release 에서는 아무것도 하지 않는다.
///
/// 기록 없는 계정 장면: `-AingCheckDemoRoute me/` — 라우트 해석은 `me` 와 같고(끝 `/` 는 빈 조각이라 버려진다) 픽스처 장면 이름만
/// `me-` 가 된다(`Demo/Fixtures/me/_me-/` — 완료 세션 0 · 토큰 0 · 근무 안 함 · 기본 캐릭터). 빈 잔디 격자 스크린샷용.
@MainActor
enum MeDemoHooks {
    private static var initialDestinationTaken = false

    /// 실행당 한 번만 꺼낸다(탭을 오갈 때마다 다시 쌓지 않게).
    static func takeInitialDestination() -> MeDestination? {
        guard !initialDestinationTaken else { return nil }
        initialDestinationTaken = true
        return initialDestination()
    }

    static func scrollIfRequested(_ proxy: ScrollViewProxy) {
        #if DEBUG
        guard let raw = argument("-AingCheckDemoMeAnchor"), let anchor = MeAnchor(rawValue: raw) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            proxy.scrollTo(anchor, anchor: .top)
        }
        #endif
    }

    /// 하위 화면 안에서 아래로 내릴 앵커 이름(`-AingCheckDemoMeScroll <id>`).
    static func scrollTarget() -> String? {
        #if DEBUG
        return argument("-AingCheckDemoMeScroll")
        #else
        return nil
        #endif
    }

    /// 상점에서 미리 골라 둘 캐릭터(`-AingCheckDemoMeSelect <id>`) — 구매 막대·미리 보기 스크린샷용(고르기만, 사지 않는다).
    static func shopSelection() -> String? {
        #if DEBUG
        return argument("-AingCheckDemoMeSelect")
        #else
        return nil
        #endif
    }

    /// 상점 뽑기 장면(`-AingCheckDemoMeGacha odds|exchange|pull|machine`) — 확률표·교환 시트를 열거나 · 한 번 뽑거나 · 캡슐 뽑기
    /// 기계 덮개를 연다(스크린샷용). 뽑기 응답은 데모 픽스처(`Demo/Fixtures/me/rpc.gacha_pull.json`)다 — 실제 서버에 닿지 않는다.
    /// 라우트 `me/shop/odds` · `me/shop/exchange` 도 **같은 자리로** 온다(`MobileDemoShopSheetRoute` — 깃발과 라우트를
    /// 손으로 맞추지 않게). 깃발이 있으면 깃발이 이긴다. 그 값은 `Demo/` 안 `#if DEBUG` 파일이라 Release 에는 이름이 없고,
    /// 여기 쓰는 자리도 `#if DEBUG` 안이다(출시 게이트의 금지 심볼 `MobileDemo`).
    static func gachaAction() -> String? {
        #if DEBUG
        if let flag = argument("-AingCheckDemoMeGacha") { return flag }
        return argument("-AingCheckDemoRoute").flatMap { MobileDemoShopSheetRoute(demoRoute: $0)?.action }
        #else
        return nil
        #endif
    }

    private static var gachaActionTaken = false

    /// `gachaAction()` 을 **한 번만** 내준다 — 기계 덮개가 닫혀 상점이 다시 뜰 때마다 덮개가 또 열리지 않게.
    static func takeGachaAction() -> String? {
        guard !gachaActionTaken else { return nil }
        guard let action = gachaAction() else { return nil }
        gachaActionTaken = true
        return action
    }

    /// 생일 선물 축하 시트 장면(`me/gift/picked|received|dismissed` — `MobileDemoCakeGiftRoute`)이 시트에 시킬 일. Release 는 nil.
    static func cakeGiftAction() -> String? {
        #if DEBUG
        return argument("-AingCheckDemoRoute").flatMap { MobileDemoCakeGiftRoute(demoRoute: $0)?.action }
        #else
        return nil
        #endif
    }

    private static var cakeGiftActionTaken = false

    /// `cakeGiftAction()` 을 **한 번만** 내준다 — 받은 뒤 시트를 닫았다 다시 열 때 또 고르거나 받지 않게.
    static func takeCakeGiftAction() -> String? {
        guard !cakeGiftActionTaken, let action = cakeGiftAction() else { return nil }
        cakeGiftActionTaken = true
        return action
    }

    /// 루트 대신 열 하위 화면(`-AingCheckDemoMeScreen characters|profile|grass|grass-token|missions|ruby-ledger`) — 라우트가 없는 화면을 찍을 때.
    ///
    /// 미션 화면은 깃발 **없이도** 열린다(1.0.13): 주간 카드·도전 미션 절이 루트에서 나갔으므로 `-AingCheckDemoRoute me/missions`
    /// 만 넘긴 저장소 밖 스크린샷 명령이 루트를 찍으면 **빈 손**으로 돌아간다. 판정은 `MobileDemoMissionsRoute` 한 곳이다
    /// (깃발 글자와 라우트 글자를 손으로 맞추지 않으려고 — 상점 시트 라우트와 같은 관용구).
    static func initialDestination() -> MeDestination? {
        #if DEBUG
        switch argument("-AingCheckDemoMeScreen") {
        case "characters": return .characters
        case "profile": return .profile
        case "shop": return .shop
        case "feedback": return .feedback
        case "settings": return .settings
        // 잔디 상세는 딥링크가 없다 — 새 깃발을 만들지 않고 이미 있는 `-AingCheckDemoMeScreen` 관용을 쓴다.
        case "grass": return .grass(.work)
        case "grass-token": return .grass(.token)
        case "missions": return .missions
        case "ruby-ledger": return .rubyLedger
        default: break
        }
        // 데모 라우트 `me/missions…` · `me/weekly…` 는 **미션 화면**을 연다(1.0.13 에 그 둘이 루트에서 나갔다).
        // 깃발을 따로 주지 않아도 열려야 한다 — 저장소 밖 스크린샷 명령이 라우트만 넘긴다.
        if let route = argument("-AingCheckDemoRoute"), MobileDemoMissionsRoute.opensMissionsPage(route: route) {
            return .missions
        }
        return nil
        #else
        return nil
        #endif
    }

    #if DEBUG
    private static func argument(_ flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
    #endif
}
#endif

#if os(iOS)
/// 나 탭 '내 그룹' 한 줄(1.0.20 보완 4): 아이콘 · "내 그룹" · 오른쪽 "소마 15기 · 주말 스터디  2/5" ›.
struct MeMyGroupsRow: View {
    let groups: GroupsStore
    let action: () -> Void

    var body: some View {
        InsetGroup {
            Button(action: action) {
                GroupRow(divider: .none, minHeight: 50) {
                    // 라벤더 채움 + 잉크 기호(새 디자인 12-08 — 안드로이드 판 14 와 같은 짝. 타일은 C09 에서 없앤다).
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MobileTheme.onAccentFill)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(MobileTheme.accentFill))
                        .accessibilityHidden(true)
                    Text(GroupsText.myGroupsTitle).font(.body).foregroundStyle(MobileTheme.label).lineLimit(1)
                    Spacer(minLength: MobileTheme.space2)
                    // 〔1.0.24 · 그룹 사진 B-18〕 그룹마다 18pt 표지를 겹쳐(−5pt) — 줄이 합쳐 읽혀 숨김.
                    if !groups.items.isEmpty {
                        HStack(spacing: -5) {
                            ForEach(groups.items.prefix(groups.teamsMax)) { item in
                                GroupBadgeIcon(name: item.name, url: item.photoURL, size: 18, outlined: true).accessibilityHidden(true)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    Text(GroupsRules.meRowDetail(items: groups.items, max: groups.teamsMax))
                        .font(.subheadline).foregroundStyle(MobileTheme.label2).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MeRowButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
    }
}
#endif
