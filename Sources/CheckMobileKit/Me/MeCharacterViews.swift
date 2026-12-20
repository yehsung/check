import CheckCore
import CheckMobileShared

// MARK: - 캐릭터 이름 · 타일 상태(플랫폼 무관 — macOS `swift test` 가 값으로 잰다)

/// 타일 · 구매 막대 · 고르기 머리에 설 캐릭터 이름. 카드 표 → **코어 내장 이름**(아잉 · 황금 아잉이 · 무지개 아잉이) → id 차례다.
///
/// 왜 카드 표(`MeCharacterCards`)의 이름을 그대로 쓰지 않나: 그건 표에 없으면 **id 글자**를 돌려준다. 폰 카드 표에 무지개
/// 아잉이가 아직 없으면 상점 타일·막대에 "aing_rainbow" 가 그려진다(실측 — 카드 그림은 다른 레인에서 온다).
/// 서버가 준 **모르는** 캐릭터는 여전히 id 로 선다(`GachaRules.name` 의 마지막 갈래 — 이름을 지어내지 않는다는 관례 그대로).
package enum MeCharacterName {
    package static func display(_ id: String) -> String {
        GachaRules.name(for: id, displayName: MeStore.gachaDisplayName)
    }
}

/// 타일 상태 줄이 말하는 것. 뷰(`MeCharacterTile`)는 `MeCharacterTile.Status` 라는 이름으로 이 타입을 쓴다.
///
/// 왜 `#if os(iOS)` 바깥인가: 타일은 폰 뷰라 macOS 스위트가 한 줄도 못 본다(저장소 메모 '폰 뷰는 맥 스위트가 못 본다').
/// "뽑기 전용 카드가 루비 값을 말하지 않는다" 는 **값으로** 잡혀야 하므로 상태 → 내용 판정을 여기 두고 뷰는 `content` 로만 가른다.
package enum MeCharacterTileStatus: Equatable, Sendable {
    case equipped
    case owned
    case price(Int, balance: Int?)
    /// 뽑기·조각 교환으로만 얻는다(황금 · 무지개 아잉이) — 가격 대신 얻는 길("뽑기 · 조각 20"). 교환값은 서버 값(모르면 nil).
    case gachaOnly(shardCost: Int?)
    /// 선물로만 얻는다 — **안 가진 사람의 잠긴 칸**. 가격 · 사기 단추 없이 그 선물 종류의 캡션(케이크 아잉이 둘 — v0.3.66
    /// "생일 선물 전용" · 이슬 아잉이 — 폰 1.0.17 "술 한잔 선물 전용"). 종류는 `MeStore.giftKind(of:)` 가 정한다(맥 `giftCopy(for:)` 와 같은 규칙).
    case giftOnly(CharacterGiftKind)
    /// 조각 교환으로만 얻는다(흑우 아잉이 — 폰 1.0.18) — "조각 교환 전용 · 20". 뽑기에서는 안 나와 '뽑기 ·' 를 말하면 거짓이다.
    case shardOnly(shardCost: Int?)
    /// 미션 보상으로만 얻는다(개발에 찌든 아잉이 — 폰 1.0.18) — 잠긴 칸 "미션 보상"(맥 `.missionLocked` 와 같은 글자).
    case missionLocked
    /// 〔1.0.24 A01〕 기간 이벤트 미션 보상(순록 아잉이) — 잠긴 칸 "크리스마스 이벤트" · 얻는 길은 날짜로 갈린다(`hint`).
    /// 〔1.0.27〕 눈사람 아잉이도 이 모양 — 아래 줄 "1월 공개 예정"(행사 줄이 오면 "겨울 이벤트") · 얻는 길은 `hint`. 글은 `MeStore.missionLocked…`.
    case eventLocked(caption: String, hint: String)
    case unknownPrice
    case busy
    case none

    /// 상태 줄이 실제로 그리는 것.
    package enum Content: Equatable, Sendable {
        /// 보석 + 숫자(`RubyPrice`) — **루비로 사는 줄만** 이 값이다.
        case ruby(price: Int, balance: Int?)
        /// 글자 한 줄(`emphasized` = 착용 중 — 파랑 semibold).
        case text(String, emphasized: Bool)
        /// 반짝임 + 얻는 길("뽑기 · 조각 20") — 반짝임은 희귀 마감 빛깔(금빛 · 일곱 빛)이다.
        case acquire(String)
        /// 선물 기호 + 한 줄("생일 선물 전용" · "술 한잔 선물 전용") — 잠긴 칸이다. 루비 값도 반짝임도 없다(사는 줄도 뽑는 줄도 아니다).
        /// 기호는 자물쇠가 아니다 — 상점 · 고르기는 자물쇠를 쓰지 않는다(w15 디자인 계약 `MeDesignContractTests`).
        case locked(String)
        case spinner
    }

    /// **뽑기 전용은 `.acquire` 다 — `.ruby` 가 아니다**: 서버가 금·무지개 행에 싣는 명목 가격(1000)은 사는 값이 아니라서
    /// 화면이 말하면 거짓이 된다(`ShopCharacterRow.isPurchasable` 과 같은 규칙의 화면 쪽 짝). 생일 선물 전용(케이크 — 장식값 2000)도
    /// 같은 까닭으로 `.locked` 다.
    package var content: Content {
        switch self {
        case .equipped: return .text(MeText.equipped, emphasized: true)
        case .owned: return .text(MeText.owned, emphasized: false)
        case .price(let price, let balance): return .ruby(price: price, balance: balance)
        case .gachaOnly(let shardCost): return .acquire(MeText.gachaTileStatus(shardCost: shardCost))
        case .giftOnly(let kind): return .locked(kind.copy.lockedCaption)
        case .shardOnly(let shardCost): return .acquire(GachaText.shardOnlyPrice(shardCost: shardCost))
        case .missionLocked: return .locked(DevAingMission.lockedCaption)
        case .eventLocked(let caption, _): return .locked(caption)
        case .unknownPrice: return .text("—", emphasized: false)
        case .busy: return .spinner
        case .none: return .text(" ", emphasized: false)
        }
    }
}

// MARK: - 고르기 판정(B12 — 플랫폼 무관)

/// 〔B12 · 대표 #d_9hEwOpsxynWy〕 캐릭터 고르기 칸을 눌렀을 때 할 일. 칸 누름은 **입지 않는다**:
/// `.select` = 위 머리 판에 크게 고르기(입기는 [착용]) · `.explain` = 안 가진 것 — 지금처럼 얻는 길 안내(서버에 묻지 않는다) ·
/// `.openGachaMachine` = 뽑기 기계(안드로이드 `CharacterPickerTap` 과 같은 갈래).
package enum MeCharacterPickerTap: Equatable, Sendable {
    case select
    case explain
    case openGachaMachine
}

/// 〔B12〕 머리 판 단추: 없음(착용 정보를 아직 못 받음) · [착용] · 저장 중 · '착용 중'(누름 없음).
package enum MeCharacterWearButton: Equatable, Sendable {
    case hidden
    case wear
    case saving
    case wearing
}

package enum MeCharacterPickerRules {
    /// 안 가진 뽑기 전용(황금 · 무지개) → 기계(뽑기가 열린 서버일 때만). 풀린(가진) 캐릭터 → 고르기. 나머지 → 얻는 길 안내.
    package static func tap(showsGacha: Bool, owned: Bool, gachaOnly: Bool, unlocked: Bool) -> MeCharacterPickerTap {
        if showsGacha, !owned, gachaOnly { return .openGachaMachine }
        return unlocked ? .select : .explain
    }

    /// 고른 캐릭터: 누른 칸이 있으면 그것, 없으면 지금 입은 캐릭터(착용을 받은 뒤 — 화면을 처음 열면 입은 것이 골라져 있다).
    /// 착용을 아직 못 받았으면 nil(머리 판은 지금처럼 입은 자리 · 불러오는 중).
    package static func selected(picked: String?, equippedID: String, equippedLoaded: Bool) -> String? {
        picked ?? (equippedLoaded ? equippedID : nil)
    }

    /// 머리 판 단추. 저장 중이면 어느 것을 골랐든 저장 중(두 번 못 누른다).
    package static func wearButton(selected: String?, equippedID: String, equippedLoaded: Bool, savingID: String?) -> MeCharacterWearButton {
        if savingID != nil { return .saving }
        guard let selected, equippedLoaded else { return .hidden }
        return selected == equippedID ? .wearing : .wear
    }
}

#if os(iOS)
import SwiftUI

// MARK: - 상점

/// 상점(캐릭터만 · 시안 B 11). 카드를 누르면 **고르기만** 하고, 아래 막대의 [보석 30 사기] → 확인 대화상자 → `confirmPurchase()` 로만 산다.
/// 잔량은 오른쪽 위 알약 하나 · 가격은 맨 보석 + 숫자(모자라면 흐림 — 자물쇠·진홍 없음) · 고른 캐릭터의 두 표정 미리 보기 · 탭 막대 숨김.
/// 보유 · 착용 표시는 고르기 화면과 같은 타일 부품(`MeCharacterTile`)이 그린다.
///
/// v0.3.54(폰 1.0.8): 캐릭터 머리 **위**에 뽑기 카드(`MeGachaCard`)가 선다 — 서버가 `shop_state.gacha` 를 줄 때만. 확률표·조각 교환
/// 시트와 캡슐 뽑기 기계 덮개는 이 화면(루트)이 띄운다. [뽑기] 와 뽑기 전용 타일(황금 · 무지개 아잉이)이 기계를 연다(타일은 사지 않고
/// 얻는 길도 아래 막대에 말한다).
struct MeShopView: View {
    let store: MeStore
    @State private var confirming = false
    @State private var showsGachaOdds = false
    @State private var showsGachaExchange = false
    @State private var showsGachaMachine = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 뽑기 카드의 스크롤 앵커(데모 `-AingCheckDemoMeScroll gacha` 가 내려갈 자리).
    private static let gachaAnchor = "gacha"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                    Text(MeText.shopLede)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    // 〔1.0.24 · A02〕 루비 내역 문 — 안내 글 바로 아래 한 줄(안드로이드 판 13 과 같은 자리 · 글 "루비 내역 ›").
                    MeRubyLedgerEntryRow { openLedger() }
                    if store.shopState.hasFailed, !store.shopState.hasLoaded {
                        AingCard {
                            LoadFailureRow(MeText.shopFailed, isRetrying: store.shopState.isLoading) {
                                Task { await store.loadShop() }
                            }
                        }
                    }
                    if store.showsGacha {
                        MeGachaCard(store: store, onPull: { showsGachaMachine = true },
                                    onOdds: { showsGachaOdds = true }, onExchange: { showsGachaExchange = true })
                            .id(Self.gachaAnchor)
                    }
                    let ids = tileIDs
                    SectionHeader(MeText.charactersTitle, trailing: .text(MeText.ownedCount(owned: ids.filter(store.isOwned).count, total: ids.count)))
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                        .padding(.top, MobileTheme.space1)
                    LazyVGrid(columns: MeCharacterTile.columns(dynamicTypeSize), spacing: 10) {
                        ForEach(ids, id: \.self) { id in
                            shopTile(id) {
                                // 뽑기 전용(황금 · 무지개 아잉이) "뽑기 · 조각 20" → 기계를 연다(뽑기가 열린 서버일 때만 — 아니면 얻을 길이 없다).
                                guard store.showsGacha, !store.isOwned(id), store.isGachaOnly(id) else { return }
                                showsGachaMachine = true
                            }
                        }
                    }
                    if let previewID {
                        MeCharacterPreviewCard(id: previewID)
                    }
                    // 오목알 스킨(폰 1.0.18) — 서버가 스킨 줄을 말할 때만.
                    if store.showsOmokSkins {
                        MeOmokSkinSection(store: store)
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.rowSpacing)
            }
            .onAppear {
                // 데모(DEBUG) 스크린샷: `-AingCheckDemoMeScroll <캐릭터 id>` — 그 타일까지 내린다(설정·제보 화면과 같은 관용).
                if let target = MeDemoHooks.scrollTarget() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(target, anchor: .center) }
                }
            }
        }
        .refreshable { await store.loadShop() }
        .background(MobileTheme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        .navigationTitle(MeText.shopTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { balancePill }
        }
        .hidesTabBar(for: .shop)
        .onAppear {
            store.charactersDidAppear()
            if let id = MeDemoHooks.shopSelection(), store.shopSelection == nil { store.selectShopItem(id) }
            if store.showsGacha { openDemoGachaSheetIfAsked() }
        }
        .onDisappear { store.shopDidDisappear() }
        .onChange(of: store.showsGacha) { _, shows in
            if shows { openDemoGachaSheetIfAsked() }
        }
        .sheet(isPresented: $showsGachaOdds) { MeGachaOddsSheet(store: store) }
        .sheet(isPresented: $showsGachaExchange) { MeGachaExchangeSheet(store: store) }
        .gachaMachineCover(store: store, isPresented: $showsGachaMachine)
        // 〔B5 · C20〕 사기 확인 = 아래 확인 시트(주 단추 — 위험한 일이 아니다). 문구 · 결과 그대로.
        .sheet(isPresented: $confirming) {
            AingConfirmSheet(
                title: confirmTitle,
                message: store.shopSelectionPrice.flatMap { price in
                    store.rubyBalance.map { MeText.purchaseConfirmMessage(price: price, balance: $0) }
                },
                confirmTitle: MeText.buyAction,
                cancelTitle: "취소",
                destructive: false,
                onConfirm: {
                    confirming = false
                    store.confirmPurchase()
                },
                onCancel: { confirming = false }
            )
        }
    }

    /// 아잉(기본 보유) + 서버 목록 — 고르기 화면과 같은 순서 규칙(`MeCharacterTile.ordered`).
    private var tileIDs: [String] {
        var ids = [MeCharacterCards.aingID]
        for row in store.shopRows where !ids.contains(row.id) { ids.append(row.id) }
        return MeCharacterTile.ordered(ids, isOwned: store.isOwned)
    }

    /// 미리 볼 캐릭터: 고른 것 → 없으면 지금 입은 것(착용값을 알 때).
    private var previewID: String? {
        store.shopSelection ?? (store.equippedLoaded ? store.equippedCharacterID : nil)
    }

    /// 오른쪽 위 잔량 — 게임 탭 오른쪽 위와 **같은 공용 부품**(`RubyBalanceChip(.toolbar)`, 통합 때 승격).
    /// iOS 26 도구 막대가 유리를 스스로 두르는 것(이중 겹침)은 그 부품이 안다.
    /// 〔1.0.24 · A02〕 누르면 루비 내역(안드로이드 판 13 · 맥 0.4.4 와 같다 — 읽는 말 "루비 내역 보기").
    private var balancePill: some View {
        RubyBalanceChip(store.rubyBalance, style: .toolbar, hint: RubyLedgerText.openHint) { openLedger() }
    }

    private func openLedger() {
        store.context.router.push(MeDestination.rubyLedger, on: .me)
    }

    private var confirmTitle: String {
        MeText.purchaseConfirmTitle(name: store.shopSelection.map(MeCharacterName.display) ?? "")
    }

    /// 데모(DEBUG) 스크린샷: `-AingCheckDemoMeGacha odds|exchange|pull|machine` — 서버 뽑기 정보가 선 뒤 그 시트를 열거나 · 한 번
    /// 뽑거나 · 기계 덮개를 연다. **한 번만**(덮개가 닫혀 상점이 다시 뜰 때마다 또 열리지 않게).
    private func openDemoGachaSheetIfAsked() {
        switch MeDemoHooks.takeGachaAction() {
        case "odds": showsGachaOdds = true
        case "exchange": showsGachaExchange = true
        case "pull": store.pullGacha()
        case "machine": showsGachaMachine = true
        default: break
        }
    }

    private func shopTile(_ id: String, onGachaOnly: @escaping () -> Void) -> some View {
        let owned = store.isOwned(id)
        // 생일 선물 전용 잠긴 칸을 누르면 그 칸이 '고름' 틴트를 받는다 — 아래 막대가 그 칸의 이름과 얻는 길을 말한다(사지는 않는다).
        let picked = store.shopSelection == id || store.shopGiftHintID == id
        let equipped = store.equippedLoaded && store.equippedCharacterID == id
        let name = MeCharacterName.display(id)
        let status: MeCharacterTile.Status
        if store.purchasingID == id {
            status = .busy
        } else if equipped {
            status = .equipped
        } else if owned {
            status = .owned
        } else if store.isMissionLocked(id) {
            status = CharacterCatalog.isDevAing(id) ? .missionLocked
                : .eventLocked(caption: store.missionLockedCaption(id), hint: store.missionLockedHint(id))
        } else if store.isGiftOnly(id) {
            // 선물 전용(케이크 · 이슬 아잉이) — 잠긴 칸. 장식값(2000 · 2002)도 사기 단추도 없다. 누르면 아래 막대가 얻는 길을 말한다.
            status = .giftOnly(store.giftKind(of: id))
        } else if store.isShardOnly(id) {
            status = .shardOnly(shardCost: store.gachaShardCost(of: id))
        } else if store.isGachaOnly(id) {
            // 뽑기 전용(황금 · 무지개 아잉이) — 서버가 싣는 명목 가격(1000)을 보이지 않는다. 사는 줄이 아니다.
            status = .gachaOnly(shardCost: store.gachaShardCost(of: id))
        } else if let price = store.price(of: id) {
            status = .price(price, balance: store.rubyBalance)
        } else {
            status = .unknownPrice
        }
        return Button {
            store.selectShopItem(id)
            onGachaOnly()
        } label: {
            // 상점의 표시는 '고름'(틴트 바탕)이고, 체크 + 테두리는 착용 중에만 — 두 뜻이 같은 모양이면 안 된다.
            MeCharacterTile(id: id, name: name, status: status, mark: equipped ? .equipped : (picked ? .picked : .none))
        }
        .buttonStyle(.plain)
        .disabled(store.purchasingID != nil)
        .accessibilityLabel(Text(MeCharacterTile.accessibilityText(name: name, status: status)))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private var purchaseBar: some View {
        let selection = store.shopSelection
        // 생일 선물 전용 잠긴 칸(케이크 아잉이)을 골랐으면 막대는 **그 칸의 이름 + 얻는 길**만 말한다 — 사기 단추를 세우지 않는다.
        // 예전엔 고른 것이 없는 막대("살 것을 골라 주세요" + 흐린 '사기')가 그대로 남아 살 수 있는 것처럼 보였다(증거 shop-locked.png).
        let giftHint = selection == nil ? store.shopGiftHintID : nil
        let lead = selection ?? giftHint
        return VStack(spacing: 0) {
            Rectangle()
                .fill(MobileTheme.separator)
                .frame(height: MobileTheme.hairline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MobileTheme.space3) {
                    barLead(selection: lead)
                    Spacer(minLength: MobileTheme.space2)
                    if giftHint == nil { buyButton(selection: selection) }
                }
                // 긴 안내(예: 황금 아잉이를 얻는 길)로 두 줄 모양이 되면 왼쪽에 붙인다 — 폭을 안 채우면 가운데로 떠 보인다(시뮬레이터 실측).
                VStack(alignment: .leading, spacing: 10) {
                    barLead(selection: lead)
                    if giftHint == nil { buyButton(selection: selection) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, 10)
        }
        .background(MobileTheme.surface.ignoresSafeArea(edges: .bottom))
    }

    private func barLead(selection: String?) -> some View {
        HStack(spacing: 10) {
            if let selection {
                CharacterPortrait(id: selection, mood: .plain, size: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(selection.map(MeCharacterName.display) ?? MeText.pickSomething)
                    .font(.headline)
                    .foregroundStyle(selection == nil ? MobileTheme.label2 : MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = barDetail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(detailColor(detail))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 안내·모자람(스토어) → 살 수 있으면 "사고 나면 루비 N개 남아요".
    private var barDetail: String? {
        if let detail = store.shopBarDetail { return detail }
        guard store.shopSelection != nil, let price = store.shopSelectionPrice, let balance = store.rubyBalance, balance >= price else { return nil }
        return MeText.remainingAfterPurchase(price: price, balance: balance)
    }

    private func detailColor(_ detail: String) -> Color {
        if detail == MeText.bought { return MobileTheme.working }
        if detail == MeText.buyFailed { return MobileTheme.danger }
        return MobileTheme.label2
    }

    private func buyButton(selection: String?) -> some View {
        Button {
            confirming = true
        } label: {
            HStack(spacing: 5) {
                if store.purchasingID != nil {
                    ProgressView().tint(MobileTheme.onAccentFill)
                } else {
                    if let price = store.shopSelectionPrice {
                        RubyIcon(size: 20)
                        Text("\(price) \(MeText.buyShort)").monospacedDigit()
                    } else {
                        Text(MeText.buyShort)
                    }
                }
            }
        }
        .buttonStyle(AingButtonStyle(.filled, size: .lg))
        .disabled(!store.canConfirmPurchase)
    }
}

/// 고른 캐릭터의 두 표정(근무 중 웃음 · 근무 안 함 시무룩) — 사면 무엇이 바뀌는지 보여 빈 가운데를 채운다(시안 B 11).
struct MeCharacterPreviewCard: View {
    let id: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let name = MeCharacterName.display(id)
        AingCard {
            // 설명 글은 줄바꿈하며 남은 폭을 쓰고 두 얼굴은 오른쪽에 제 크기로(시안 B) — 접근성 글자 크기에서만 얼굴을 아래 줄로.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MobileTheme.space3) {
                    caption(name: name)
                    faces
                }
            } else {
                HStack(spacing: MobileTheme.space3) {
                    caption(name: name)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    faces
                        .fixedSize()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func caption(name: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(MeText.previewTitle(name))
                .font(.headline)
                .foregroundStyle(MobileTheme.label)
                .fixedSize(horizontal: false, vertical: true)
            Text(MeText.previewCaption)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var faces: some View {
        HStack(alignment: .top, spacing: MobileTheme.space2) {
            face(mood: .working, label: MeText.previewWorking)
            face(mood: .off, label: MeText.previewOff)
        }
    }

    private func face(mood: CharacterMood, label: String) -> some View {
        VStack(spacing: 6) {
            CharacterPortrait(id: id, mood: mood, size: 52)
                .padding(4)
            Text(label)
                .font(.caption2)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize()
        }
    }
}

// MARK: - 고르기

/// 캐릭터 고르기: 위에 고른 캐릭터를 크게(무엇이 바뀌는지) · 아래 상점과 같은 타일(착용 = 파랑 테두리 + '착용 중' 딱지 · 보유 · 가격).
/// 〔B12 · 동작 바뀜〕 칸 누름 = 고르기(입지 않는다 — 칸 라벤더 바탕 + 파랑 이름) · 머리 판 [착용] = 입기(서버 저장은 지금과 같은 호출 한 번).
/// 입은 것을 고르면 [착용] 대신 '착용 중'(누름 없음). 처음 열면 입은 캐릭터가 골라져 있다. 안 가진 것은 지금처럼(얻는 길 안내 · 뽑기 기계).
struct MeCharacterPickerView: View {
    let store: MeStore
    @State private var showsGachaMachine = false
    /// 〔B12〕 누른 칸(화면 상태 — 나갔다 오면 다시 입은 것부터).
    @State private var picked: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                hero
                if let notice = store.characterNotice {
                    InlineNotice(text: notice, kind: store.isCharacterNoticeError ? .warning : .info)
                }
                let ids = MeCharacterTile.ordered(store.pickerIDs, isOwned: store.isOwned)
                SectionHeader(MeText.charactersTitle, trailing: .text(MeText.ownedCount(owned: ids.filter(store.isOwned).count, total: ids.count)))
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    .padding(.top, MobileTheme.space1)
                LazyVGrid(columns: MeCharacterTile.columns(dynamicTypeSize), spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        pickerTile(id)
                    }
                }
                AingButton(MeText.goToShop, systemImage: "bag", kind: .tinted, size: .md, fillsWidth: true) {
                    store.context.router.push(MeDestination.shop, on: .me)
                }
                .padding(.top, MobileTheme.space1)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        #if DEBUG
        // 〔1.0.27〕 캡처 전용(`-AingCheckDemo1027 snowman`) — 맨 아래(눈사람 잠긴 칸)부터 보인다.
        .defaultScrollAnchor(MobileDemoGroups.scene1027() == "snowman" ? .bottom : nil)
        .defaultScrollAnchor(MobileDemoGroups.scene1027() == "snowman" ? .bottom : nil, for: .sizeChanges)
        .contentMargins(.bottom, MobileDemoGroups.scene1027() == "snowman" ? 90 : 0, for: .scrollContent)
        #endif
        .navigationTitle(MeText.pickerTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.charactersDidAppear() }
        .gachaMachineCover(store: store, isPresented: $showsGachaMachine)
    }

    private var selected: String? {
        MeCharacterPickerRules.selected(picked: picked, equippedID: store.equippedCharacterID, equippedLoaded: store.equippedLoaded)
    }

    /// 고른 캐릭터 크게 + (입은 것이면) 이 캐릭터가 어디에 나오는지 · [착용] / '착용 중'.
    private var hero: some View {
        let id = selected ?? store.equippedCharacterID
        return AingCard {
            // 설명 글은 줄바꿈하며 남은 폭을 쓴다 — 접근성 글자 크기에서만 그림을 위로.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MobileTheme.space2) {
                    heroArt(id: id)
                    heroText(id: id)
                }
            } else {
                HStack(spacing: MobileTheme.space3) {
                    heroArt(id: id)
                    heroText(id: id)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// 〔새 디자인 2단계〕 발밑 빛 · 그림자 없앰(나 탭 무대와 같은 말 — 캐릭터는 바탕 위에 그대로 선다).
    private func heroArt(id: String) -> some View {
        MeCharacterArt(id: id, size: 92)
            .frame(width: 100, height: 104)
            .accessibilityHidden(true)
    }

    /// 〔B12〕 줄 구성: 입지 않은 것을 골랐으면 이름 · '보유 · 지금 입은 캐릭터는 여우' · [착용](설명 줄 없음 — 시안).
    /// 입은 것을 골랐으면 이름 · 설명 줄 · '착용 중'(단추 자리 하나 — 둘째 줄에 또 쓰지 않는다).
    /// 착용을 아직 못 받았으면 지금처럼 이름 · 불러오는 중/실패 · 설명 줄.
    private func heroText(id: String) -> some View {
        let button = MeCharacterPickerRules.wearButton(selected: selected, equippedID: store.equippedCharacterID,
                                                       equippedLoaded: store.equippedLoaded, savingID: store.savingCharacterID)
        let pickedOther = id != store.equippedCharacterID && button != .hidden
        return VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(MeCharacterName.display(id))
                    .font(MobileTheme.title(.title3))
                    .foregroundStyle(MobileTheme.label)
                if pickedOther {
                    Text(MeText.pickedNotWorn(MeCharacterName.display(store.equippedCharacterID)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if button == .hidden {
                    Text(store.equippedLoaded ? MeText.equipped : (store.equippedLoadFailed ? MeText.equippedLoadFailed : MeText.loading))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(store.equippedLoaded ? MobileTheme.accent : (store.equippedLoadFailed ? MobileTheme.pending : MobileTheme.label2))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !pickedOther {
                    Text(MeText.pickerCaption)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            wearButton(button)
                .padding(.top, MobileTheme.space1)
        }
    }

    /// 〔B12〕 [착용] = 입기(서버 저장은 지금과 같은 `chooseCharacter` 한 번 — 채운 단추, 이 화면에 하나). 입은 것을 고르면 같은 자리에 '착용 중'(꺼진 틴트).
    @ViewBuilder
    private func wearButton(_ button: MeCharacterWearButton) -> some View {
        switch button {
        case .hidden:
            EmptyView()
        case .wear, .saving:
            AingButton(MeText.wear, kind: .filled, size: .md, fillsWidth: true, isBusy: button == .saving) {
                if let selected { store.chooseCharacter(selected) }
            }
            .disabled(button == .saving)
        case .wearing:
            AingButton(MeText.equipped, kind: .tinted, size: .md, fillsWidth: true) {}
                .disabled(true)
        }
    }

    private func pickerTile(_ id: String) -> some View {
        let isOn = store.equippedLoaded && id == store.equippedCharacterID
        let isPicked = id == selected
        let unlocked = store.isUnlocked(id)
        let name = MeCharacterName.display(id)
        let status: MeCharacterTile.Status
        if store.savingCharacterID == id {
            status = .busy
        } else if isOn {
            status = .equipped
        } else if store.isOwned(id) {
            status = .owned
        } else if store.isMissionLocked(id) {
            status = CharacterCatalog.isDevAing(id) ? .missionLocked
                : .eventLocked(caption: store.missionLockedCaption(id), hint: store.missionLockedHint(id))
        } else if store.isGiftOnly(id) {
            // 고르기에는 가진 사람에게만 서므로(`pickerIDs`) 거의 닿지 않는다 — 착용값이 소유보다 먼저 도착한 창의 안전망.
            status = .giftOnly(store.giftKind(of: id))
        } else if store.isShardOnly(id) {
            status = .shardOnly(shardCost: store.gachaShardCost(of: id))
        } else if store.isGachaOnly(id) {
            status = .gachaOnly(shardCost: store.gachaShardCost(of: id))
        } else if let price = store.price(of: id) {
            status = .price(price, balance: store.rubyBalance)
        } else {
            status = unlocked ? .none : .unknownPrice
        }
        let lockedLabel: String
        if store.isMissionLocked(id) {
            lockedLabel = "\(name), 잠김 — \(store.missionLockedHint(id))"
        } else if store.isGiftOnly(id) {
            lockedLabel = "\(name), 잠김 — \(store.giftCopy(for: id).lockedCaption)"
        } else if store.isGachaOnly(id) {
            lockedLabel = "\(name), 잠김 — \(MeText.acquirePhrase(id: id, shardCost: store.gachaShardCost(of: id)))"
        } else {
            lockedLabel = "\(name), 잠김 — 상점에서 사기"
        }
        return Button {
            // 〔B12〕 칸 누름은 입지 않는다 — 가진 것은 고르기, 안 가진 뽑기 전용은 기계(뽑기가 열린 서버일 때만), 나머지는 얻는 길 안내.
            switch MeCharacterPickerRules.tap(showsGacha: store.showsGacha, owned: store.isOwned(id),
                                              gachaOnly: store.isGachaOnly(id), unlocked: unlocked) {
            case .openGachaMachine: showsGachaMachine = true
            case .select: picked = id
            case .explain: store.chooseCharacter(id)
            }
        } label: {
            // 착용 = 파랑 테 + '착용 중' 딱지(지금 그대로) · 고름(입지 않은 것) = 라벤더 바탕 + 파랑 이름.
            MeCharacterTile(id: id, name: name, status: status, mark: isOn ? .equipped : (isPicked ? .picked : .none))
        }
        .buttonStyle(.plain)
        .disabled(store.savingCharacterID != nil)
        .accessibilityLabel(Text(unlocked ? MeCharacterTile.accessibilityText(name: name, status: status) : lockedLabel))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - 타일(상점 · 고르기 공용)

/// 캐릭터 타일: 받침(surface2) 위 그림 · 이름 · 상태 한 줄(착용 중 파랑 · 보유 회색 · 가격 `RubyPrice`).
///
/// **표시 둘은 뜻이 다르니 모양도 다르다**(w15 검증 medium 7 — 상점의 '사려고 고른 것'과 고르기의 '착용 중'이 똑같이 파랑 테두리 +
/// 파랑 체크라 비평 26 의 뜻 겹침이 자리만 옮겨 남아 있었다):
/// - `.equipped` 지금 입은 것 — 파랑 2pt 테두리 + 파랑 체크 배지(두 화면 같다).
/// - `.picked` 상점에서 사려고 고른 것 — 파랑 틴트 바탕 + 파랑 이름(테두리·체크 없음). 아래 구매 막대가 이름·가격을 다시 말한다.
///
/// 그림은 **두 화면에서 똑같이** 원색으로 그린다. 고르기에서만 안 가진 캐릭터를 흐리게 그리던 것을 걷었다 — 같은 데이터가 화면마다
/// 다르게 보였고(비평 5), 안 가진 것은 상태 줄의 `RubyPrice`(가격)가 두 화면에서 똑같이 말한다.
struct MeCharacterTile: View {
    /// 상태는 플랫폼 무관한 자리에 있다(`MeCharacterTileStatus` — 맥 스위트가 값으로 잰다).
    typealias Status = MeCharacterTileStatus

    /// 타일에 얹는 표시. 뜻이 다르면 모양도 다르다.
    enum Mark: Equatable {
        case none
        /// 상점에서 사려고 고른 것(파랑 틴트 바탕 · 파랑 이름).
        case picked
        /// 지금 입고 있는 것(파랑 테두리 + 체크).
        case equipped
    }

    let id: String
    let name: String
    let status: Status
    let mark: Mark

    /// 반짝임 기호 하나만 모드를 본다(라이트 무지개는 단색 — `MobileTheme.sparkle(_:in:)`). 다른 색은 전부 동적 `Color` 라
    /// 모드를 묻지 않는다.
    @Environment(\.colorScheme) private var colorScheme

    /// 두 화면 같은 순서: 가진 것 먼저(아잉 → 나머지는 받은 순서), 그다음 안 가진 것(받은 순서). 안정 정렬.
    static func ordered(_ ids: [String], isOwned: (String) -> Bool) -> [String] {
        ids.filter(isOwned) + ids.filter { !isOwned($0) }
    }

    static func columns(_ typeSize: DynamicTypeSize) -> [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : (typeSize >= .xxLarge ? 2 : 3)
        return Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: count)
    }

    static func accessibilityText(name: String, status: Status) -> String {
        switch status {
        case .equipped: return "\(name), \(MeText.equipped)"
        case .owned: return "\(name), \(MeText.owned)"
        case .price(let price, let balance): return "\(name), \(RubyPriceRule.accessibilityText(price: price, isShort: RubyPriceRule.isShort(price: price, balance: balance)))"
        case .gachaOnly(let shardCost): return MeText.gachaTileAccessibility(name: name, shardCost: shardCost)
        case .giftOnly(let kind): return "\(name), \(kind.copy.lockedCaption)"
        case .shardOnly(let shardCost): return "\(name), \(MeText.shardOnlyAcquirePhrase(shardCost: shardCost))"
        case .missionLocked: return "\(name), \(DevAingMission.lockedCaption) — \(DevAingMission.lockedHint)"
        case .eventLocked(let caption, let hint): return "\(name), \(caption) — \(hint)"
        case .unknownPrice: return "\(name), 가격 모름"
        case .busy: return "\(name), \(MeText.loading)"
        case .none: return name
        }
    }

    /// 〔새 디자인 2단계 · SCREENS §5 상점 · 안드로이드 `CharacterTile.kt`〕 그림 정사각(`radiusTile` 22 · 바탕 `surface` + 테) + 그림 76
    /// → 이름 15/500 한 줄(0.8 배까지 줄임) → 값 13 `label2`(루비 15). 글은 왼쪽 정렬(게임 칸과 같다).
    /// 착용 = 그림 칸 `accent` 테 2 + 왼쪽 아래 그림 위 딱지 '착용 중'(C06) — 옛 체크 원 · '착용 중' 글 줄은 없앴다(표시 셋 → 둘).
    /// 고름 = 그림 칸 `accentTint` + 이름 `accent`.
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            // 칸 폭을 다 쓰는 정사각(모양이 크기를 정하고 그림 76 은 가운데 얹는다 — 그림의 이상 크기가 칸을 줄이지 않게).
            shape.fill(mark == .picked ? MobileTheme.accentTint : MobileTheme.surface)
                .aspectRatio(1, contentMode: .fit)
                .overlay { MeCharacterArt(id: id, size: 76) }
                .overlay {
                    if mark == .equipped {
                        shape.strokeBorder(MobileTheme.accent, lineWidth: 2)
                    } else {
                        Color.clear.aingEdge(shape)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if mark == .equipped {
                        AingChip(text: MeText.equipped, tint: .white, size: .overlay)
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }
                .clipShape(shape)
            Text(name)
                .font(MobileTheme.type15.weight(.medium))
                .foregroundStyle(mark == .picked ? MobileTheme.accent : MobileTheme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, 2)
                .padding(.top, 4)
            Group {
                // 착용 중은 그림 위 딱지가 말한다 — 글 줄은 비운다(자리는 지켜 칸 높이가 같다).
                if status != .equipped { statusLine }
            }
            .frame(minHeight: 20, alignment: .leading)
            .padding(.leading, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// 상태 줄. **무엇을 말하는지는 `status.content`**(플랫폼 무관)가 정하고, 여기서는 칠하기만 한다 —
    /// 뽑기 전용(황금 · 무지개)은 반짝임이 그 캐릭터의 희귀 빛깔이다.
    ///
    /// 빛깔은 **글자 갈래(`ink`)가 아니라 기호 갈래(`MobileTheme.sparkle(_:in:)`)**다(폰 1.0.10 색 고르기) — 짧은 기호에는
    /// 그라데이션이 안 읽히고(라이트 무지개 = 단색 보라), 장식이라 글자 4.5:1 을 안 지킨다(라이트 금 = 메달 금 `#F5B700`).
    /// 다크는 두 빛깔 다 1.0.9 값 그대로다. 서버가 표식만 준 평범한 id 면 금빛이다.
    @ViewBuilder
    private var statusLine: some View {
        switch status.content {
        case .ruby(let price, let balance):
            RubyPrice(price, balance: balance, gemSize: 15, style: .footnote)
        case .text(let text, let emphasized):
            Text(text)
                .font(emphasized ? MobileTheme.type13Strong : MobileTheme.type13)
                .foregroundStyle(emphasized ? MobileTheme.accent : MobileTheme.label2)
        case .acquire(let text):
            HStack(spacing: 3) {
                Image(systemName: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(MobileTheme.sparkle(CharacterManifest.Finish(characterID: id), in: colorScheme))
                    .accessibilityHidden(true)
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        case .locked(let text):
            HStack(spacing: 3) {
                Image(systemName: "gift.fill")
                    .font(.caption2)
                    .foregroundStyle(MobileTheme.label2)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        case .spinner:
            ProgressView().controlSize(.small)
        }
    }
}

/// 캐릭터 그림: 이 빌드가 아는 캐릭터는 공용 초상 원본(`CharacterPortrait` 전신 — 무대·위젯과 같은 그림), 모르는 id 는 박힌 카드 그림 →
/// 그것도 없으면 자리표시(아잉으로 **지어내지 않는다** — 서버가 새 캐릭터를 주면 이름은 id, 그림은 물음표).
struct MeCharacterArt: View {
    let id: String
    var size: CGFloat = 76

    /// 이 빌드가 이 캐릭터를 그릴 수 있나(아래 몸체의 앞 두 갈래 — 아니면 물음표). 그룹 화면 무대는 그릴 수 없는 사람을 세우지 않는다.
    static func canDraw(_ id: String) -> Bool {
        AingCharacterArt.knownIDs.contains(id) || AingCharacterArt.remoteIDs.contains(id) || MeCharacterCards.image(id: id) != nil
    }

    var body: some View {
        if AingCharacterArt.knownIDs.contains(id) || AingCharacterArt.remoteIDs.contains(id) {
            // 원격 그림 캐릭터(1.0.25 A13 눈사람)는 받은 그림 · 없으면 아잉 초상 — 물음표가 아니다.
            CharacterPortrait(id: id, mood: .plain, size: size, framed: false)
        } else if let image = MeCharacterCards.image(id: id) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(MeCharacterCards.card(id: id)?.pixelArt == true ? .none : .high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .resizable()
                .scaledToFit()
                .foregroundStyle(MobileTheme.label2)
                .padding(size * 0.15)
                .frame(width: size, height: size)
        }
    }
}
#endif
