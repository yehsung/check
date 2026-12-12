import AppKit
import SwiftUI
import CheckCore

// MARK: - 상점 [뽑기] 탭 (v0.3.54 뽑기 패널 → 맥 셋째 판 4-1-3)
//
// 상점 탭 넷 중 [뽑기] 탭의 본문이다(`CheckShopPanel` 이 탭 본문 자리 `region` 을 준다 — 어느 탭이든 같은 높이라 탭을 오가도 창이
// 출렁이지 않는다). 한 화면에 위에서 아래로:
//  ① 윗판 하나 — '루비 50개로 하나를 뽑아요 · 확률표 ›' · 확률 띠(그림 + %) · [뽑기 기계 열기]. '확률표 ›'는 띠 자리에 확률표를 편다.
//  ② '조각 교환 · 🧩 조각 N개' + [캐릭터] 탭과 같은 큰 칸(3열 112pt). 칸 아래는 조각 값만. 칸은 **고르기만** 한다.
//  ③ 칸을 고르면 자리 맨 아래 한 줄 판 — 이름 · 🧩 값 · [교환하기] 또는 테 없는 '조각 N개 부족'.
// 내용이 자리를 넘으면(교환 칸이 아홉 · 큰 배너로 자리가 줄 때) 그 안에서 스크롤한다 — 판은 늘 보인다.
//
// **[뽑기 기계 열기] 는 뽑지 않는다 — 뽑기 창(캡슐 기계 · `CheckGachaWindow.swift`)을 연다.** 뽑기·연출·결과는 그 창의 몫이다.
// 판정·문구·확률표·교환 목록은 전부 코어(`GachaRules` · `GachaText`)가 만든다 — 이 파일은 그리기만 한다. **숫자 · 캐릭터 목록을 적지 않는다**
// (값 50 · 확률 · 교환값 · 교환할 수 있는 캐릭터는 서버 `shop_state.gacha` 에서 온다 — 조각 교환이 황금 · 무지개 · 흑우 셋뿐인 것도
// 서버 교환표가 정한다 · 셋째 판 §5-1).
//
// ⚠️ `Menu`·`Picker`·`popover` 를 쓰지 않는다 — `ImageRenderer` 가 그 자리를 노란 상자로 그려 렌더 검증이 눈이 먼다.

/// 확률표 한 줄(맥 화면용). 코어 `GachaOddsRow` 에서 만든다 — 스냅샷이 줄을 직접 넣을 수 있게 맥 쪽에 한 벌 둔다.
struct GachaOddsLine: Equatable, Identifiable {
    let id: String
    let name: String
    /// 상점가 칸: "60" · "뽑기 전용"(또는 코어가 정한 금 문구) · "—".
    let priceText: String
    let percentText: String
    /// 희귀 강조(.gold · .rainbow · .standard — v0.3.59). 코어 `GachaOddsRow.finish`(= 3D 마감과 같은 판정)에서 온다.
    let finish: CharacterManifest.Finish
    var isGold: Bool { finish == .gold }
    var isRainbow: Bool { finish == .rainbow }

    init(id: String, name: String, priceText: String, percentText: String, finish: CharacterManifest.Finish) {
        self.id = id
        self.name = name
        self.priceText = priceText
        self.percentText = percentText
        self.finish = finish
    }

    /// 스냅샷 호환(v0.3.54 모양): 금이 아니면 id 로 무지개를 가린다.
    init(id: String, name: String, priceText: String, percentText: String, isGold: Bool) {
        self.init(id: id, name: name, priceText: priceText, percentText: percentText,
                  finish: isGold ? .gold : (CharacterCatalog.isRainbowAing(id) ? .rainbow : .standard))
    }

    init(_ row: GachaOddsRow) {
        self.init(id: row.characterID, name: row.name, priceText: row.priceText, percentText: row.percentText,
                  finish: row.finish)
    }
}

/// 교환 목록 한 칸(맥 화면용). 코어 `GachaExchangeRow` 에서 만든다.
struct GachaExchangeLine: Equatable, Identifiable {
    let id: String
    let name: String
    let availability: GachaExchangeAvailability

    init(id: String, name: String, availability: GachaExchangeAvailability) {
        self.id = id
        self.name = name
        self.availability = availability
    }

    init(_ row: GachaExchangeRow) {
        self.init(id: row.characterID, name: row.name, availability: row.availability)
    }
}

/// 뽑기 패널 문구(맥 전용 조각). 공용 문구는 `GachaText` 가 주인이다.
enum GachaPanelText {
    /// 윗판 오른쪽 링크 — 띠 자리에 확률표를 편다 · 접는다.
    static let oddsLink = "확률표 ›"
    static let oddsClose = "접기"
    /// 윗판 단추 — 뽑기 창을 연다(값은 첫 줄이 말한다).
    static let openMachine = "뽑기 기계 열기"
    /// 고른 교환 칸 판의 단추.
    static let exchangeConfirm = "교환하기"
    /// 조각이 모자란 칸을 고르면 단추 자리에 테 없이 한 마디('루비 N개 부족'과 같은 모양).
    static func shardShort(missing: Int) -> String { "조각 \(max(0, missing))개 부족" }

    /// 상점 카드 둘째 말: "확률 공개 · 조각 3개"(조각 수를 모르면 앞말만).
    static func cardSubtitle(shards: Int?) -> String {
        guard let shards else { return "확률 공개" }
        return "확률 공개 · \(GachaText.shards(max(0, shards)))"
    }

    /// 결과가 아직 없을 때 첫 줄: "루비 50개로 하나를 뽑아요"(값은 서버 값).
    static func idleLine(price: Int?) -> String {
        guard let price else { return "캐릭터 하나를 뽑아요" }
        return "루비 \(max(0, price))개로 하나를 뽑아요"
    }

    /// 마지막 결과 한 줄(패널은 연출하지 않는다 — 연출은 뽑기 창): "방금 · 새 캐릭터: 여우" · "방금 · 이미 있는 다람쥐 → 조각 +1" ·
    /// "방금 · 황금 아잉이!" · "방금 · 무지개 아잉이!"(이미 있던 희귀면 조각 줄).
    static func lastResult(_ result: GachaPullResult, name: String) -> String {
        let line = GachaText.rareHeadline(result.kind) != nil && result.isDuplicate
            ? GachaText.duplicate(name: name, shardsGained: result.shardsGained)
            : GachaText.headline(for: result, name: name)
        return "방금 · \(line)"
    }
    static let oddsHeaderName = "캐릭터"
    static let oddsHeaderPrice = "상점가"
    static let oddsHeaderPercent = "확률"
}

/// 희귀 강조색(결과 한 줄 · 확률표 줄 · 교환 칸 테두리 · 상점 카드 문구). 금은 금 초상과 같은 계열의 진한 금,
/// 무지개(v0.3.59)는 무지개 초상과 같은 차례(빨 → 보)의 일곱 빛 — 어두운 판(`CheckTheme`) 위 글자라 밝은 파스텔이다.
enum GachaPalette {
    static let gold = Color(red: 0.96, green: 0.76, blue: 0.27)
    static let rainbowColors: [Color] = [
        Color(red: 1.00, green: 0.56, blue: 0.64), Color(red: 1.00, green: 0.72, blue: 0.44),
        Color(red: 1.00, green: 0.90, blue: 0.43), Color(red: 0.56, green: 0.90, blue: 0.61),
        Color(red: 0.49, green: 0.76, blue: 1.00), Color(red: 0.65, green: 0.61, blue: 1.00),
        Color(red: 0.91, green: 0.61, blue: 1.00),
    ]
    /// 글자 · 테두리에 거는 무지개(왼쪽 → 오른쪽).
    static var rainbow: LinearGradient {
        LinearGradient(colors: rainbowColors, startPoint: .leading, endPoint: .trailing)
    }

    /// 희귀 강조 칠. 평범한 캐릭터는 nil — 호출부가 제 기본색을 쓴다.
    static func rare(_ finish: CharacterManifest.Finish) -> AnyShapeStyle? {
        switch finish {
        case .gold: return AnyShapeStyle(gold)
        case .rainbow: return AnyShapeStyle(rainbow)
        case .standard: return nil
        // 케이크(v0.3.66)는 희귀가 아니다 — 생일 선물 전용이라 뽑기 화면에 서지 않는다(`Finish.isRare` 거짓).
        case .cakeStrawberry, .cakeChoco: return nil
        // 이슬(v0.3.74)도 희귀가 아니다 — 술 한잔 선물 전용(`Finish.isRare` 거짓).
        case .isul: return nil
        // 빼빼로(v0.3.77)도 희귀가 아니다 — 빼빼로 데이 선물 전용(`Finish.isRare` 거짓).
        case .pepero: return nil
        // 흑우(v0.3.78)도 희귀 강조를 안 쓴다 — 조각 교환 전용(확률표에 안 선다 · `Finish.isRare` 거짓).
        case .hwoo: return nil
        // 루비 아잉이(v0.3.78)는 보통 상점 캐릭터라 희귀 강조를 안 쓴다(`Finish.isRare` 거짓).
        case .ruby: return nil
        case .dev: return nil
        // 부산 갈매기 아잉이(지역 아잉이 — 센터 선물 전용)도 희귀가 아니다(`Finish.isRare` 거짓).
        case .busan, .seoul: return nil
        // 산타 아잉이(크리스마스 선물 전용)도 희귀가 아니다(`Finish.isRare` 거짓).
        case .santa: return nil
        // 순록 아잉이(크리스마스 근무 미션 보상)도 희귀가 아니다(`Finish.isRare` 거짓).
        case .reindeer: return nil
        }
    }

    /// 희귀면 그 칠, 아니면 `otherwise`.
    static func ink(_ finish: CharacterManifest.Finish, otherwise: Color) -> AnyShapeStyle {
        rare(finish) ?? AnyShapeStyle(otherwise)
    }
}

struct CheckGachaPanel: View {
    @Bindable var store: WorkTimerStore
    var catalog: CharacterCatalog = CheckCharacter3DScene.catalog
    /// 스냅샷 전용: 확률표·교환 목록을 직접 넣는다(코어 결과 대신). 앱은 nil.
    var previewOddsLines: [GachaOddsLine]?
    var previewExchangeLines: [GachaExchangeLine]?
    /// 탭 본문 자리 높이(상점이 준다 — `ShopPanelGridBudget.tabBodyHeight`, 어느 탭이든 같다). 내용이 넘치면 그 안에서 스크롤하고,
    /// 고른 칸의 판은 자리 맨 아래에 붙는다. nil = 자연 높이(시험이 내용 높이를 잴 때).
    var region: CGFloat?
    /// 스냅샷 전용: 넘치는 내용을 ScrollView 대신 클립으로 그린다(`CheckShopPanel.clipsOverflowInsteadOfScroll` 과 같은 뜻). 앱은 false.
    var clipsOverflowInsteadOfScroll = false

    // MARK: 치수(상수 — 내용 높이를 미리 셀 수 있어야 스크롤 상자 · 높이 예산이 거짓이 안 된다)

    /// 윗판 안쪽 여백 · 줄 사이.
    static let cardPadding: CGFloat = 10
    static let cardSpacing: CGFloat = 10
    /// 윗판 첫 줄('루비 50개로 하나를 뽑아요 · 확률표 ›').
    static let titleHeight: CGFloat = 16
    /// 확률 띠(그림 30 + % 한 줄).
    static let stripHeight: CGFloat = 42
    /// [뽑기 기계 열기] 자리.
    static let pullButtonHeight: CGFloat = 28
    /// 윗판(띠 보기) 높이 = 126pt(시안 ⑥ 실측 252px@2x 와 같다).
    static let topCardHeight: CGFloat = cardPadding * 2 + titleHeight + stripHeight + pullButtonHeight + cardSpacing * 2
    /// 확률표 한 줄 높이 · 맨 아래 규칙 줄(두 줄까지) 자리.
    static let oddsRowHeight: CGFloat = 12.5
    static let oddsFootnoteHeight: CGFloat = 26
    /// 윗판과 '조각 교환' 줄 사이 · 그 줄 높이(칩) · 칸 격자 위 간격.
    static let sectionGap: CGFloat = 12
    static let exchangeHeaderHeight: CGFloat = 22
    static let exchangeHeaderGap: CGFloat = 7

    /// 확률표(띠 자리) 높이 = 머리 줄 + 선 + 줄 수 × 12.5 + 간격 + 규칙 줄.
    static func oddsTableHeight(rows: Int) -> CGFloat {
        oddsRowHeight + 1 + CGFloat(max(0, rows)) * oddsRowHeight + 4 + oddsFootnoteHeight
    }

    /// 판을 뺀 내용의 자연 높이. 교환 칸이 없으면 '조각 교환' 줄도 세우지 않는다. 칸은 [캐릭터] 탭과 같은 3열 112pt.
    static func contentHeight(oddsOpen: Bool, oddsRows: Int, exchangeCount: Int) -> CGFloat {
        let card = oddsOpen ? topCardHeight - stripHeight + oddsTableHeight(rows: oddsRows) : topCardHeight
        guard exchangeCount > 0 else { return card }
        return card + sectionGap + exchangeHeaderHeight + exchangeHeaderGap
            + ShopPanelGridBudget.naturalHeight(rowCount: ShopPanelGridBudget.rowCount(cardCount: exchangeCount))
    }

    var body: some View {
        let lines = exchangeLines
        let picked = store.gachaPickedExchangeID.flatMap { id in lines.first { $0.id == id } }
        let oddsOpen = store.gachaPanelMode == .odds
        let natural = Self.contentHeight(oddsOpen: oddsOpen, oddsRows: oddsLines.count, exchangeCount: lines.count)
        if let region {
            let barRoom = picked == nil ? 0 : CheckShopPanel.purchaseBarHeight + ShopPanelGridBudget.barGap
            VStack(spacing: 0) {
                FeedbackListBox(contentHeight: natural, capHeight: max(0, region - barRoom),
                                clipsInsteadOfScrolling: clipsOverflowInsteadOfScroll) {
                    content(lines, oddsOpen: oddsOpen)
                }
                // 판은 자리 맨 아래(시안 ⑦) — 칸 수가 서버마다 달라도 판 자리가 같다.
                Spacer(minLength: picked == nil ? 0 : ShopPanelGridBudget.barGap)
                if let picked { exchangeBar(picked) }
            }
            .frame(height: region, alignment: .top)
        } else {
            VStack(spacing: ShopPanelGridBudget.barGap) {
                content(lines, oddsOpen: oddsOpen)
                if let picked { exchangeBar(picked) }
            }
        }
    }

    private func content(_ lines: [GachaExchangeLine], oddsOpen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topCard(oddsOpen: oddsOpen)
            if !lines.isEmpty {
                Color.clear.frame(height: Self.sectionGap)
                exchangeHeader
                Color.clear.frame(height: Self.exchangeHeaderGap)
                exchangeGrid(lines)
            }
        }
    }

    // MARK: 윗판 — 한 판에 값 안내 · 확률 띠(또는 확률표) · [뽑기 기계 열기] (4-1-3 2번)

    private func topCard(oddsOpen: Bool) -> some View {
        VStack(spacing: Self.cardSpacing) {
            HStack(spacing: 6) {
                // 값은 서버 `gacha.price`(앱에 박지 않는다). 마지막 결과 한 줄은 세우지 않는다 — 결과는 뽑기 창이 말하고, 이 줄이 값을 말하는 유일한 곳이다.
                Text(GachaPanelText.idleLine(price: store.gachaInfo?.price))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Button { store.toggleGachaOdds() } label: {
                    Text(oddsOpen ? GachaPanelText.oddsClose : GachaPanelText.oddsLink)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.accent)
                        .lineLimit(1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel(oddsOpen ? "확률표 접기" : GachaText.oddsTitle)
            }
            .frame(height: Self.titleHeight)
            if oddsOpen {
                oddsTable
                    .frame(height: Self.oddsTableHeight(rows: oddsLines.count), alignment: .top)
            } else {
                strip
                    .frame(height: Self.stripHeight)
            }
            pullControl
                .frame(maxWidth: .infinity)
                .frame(height: Self.pullButtonHeight)
        }
        .padding(Self.cardPadding)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.trackFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(CheckTheme.border, lineWidth: 1)
                }
        }
    }

    /// 확률 띠: 확률표의 캐릭터 그림과 %(서버 순서 그대로 · 0% 줄은 코어가 뺀다). 가진 것 표시 · 안내 줄은 없다(셋째 판에서 뺌).
    private var strip: some View {
        HStack(spacing: 2) {
            ForEach(oddsLines) { line in
                VStack(spacing: 2) {
                    CharacterPortrait(characterID: line.id,
                                      isPixelArt: catalog.manifest(id: line.id)?.pixelArt == true)
                        .frame(width: 32, height: 28)
                    Text(line.percentText)
                        .font(.system(size: 9, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(GachaPalette.ink(line.finish, otherwise: CheckTheme.secondaryText))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(line.name) \(line.percentText)")
            }
        }
    }

    /// [뽑기 기계 열기] — 뽑지 않는다, 뽑기 창을 연다(창 기계의 손잡이가 실제 뽑기다). 루비가 모자라면 단추 자리에 테 없는 한 마디
    /// '루비 N개 부족'([캐릭터] 탭 판과 같은 모양). 그 밖에 잠긴 까닭(잔량 모름 · 뽑기 없음)은 흐린 단추의 말풍선으로.
    @ViewBuilder
    private var pullControl: some View {
        let availability = store.gachaPullAvailability
        if case .short(let price, let missing) = availability, !store.gachaPulling {
            ShopBarSay(text: ShopText.shortfall(price: price, balance: price - missing) ?? "")
                .checkTooltip(ShopText.rubyEarnHint)
        } else {
            let button = Self.pullButtonState(store)
            GachaPullButton(title: GachaPanelText.openMachine, price: store.gachaInfo?.price, busy: store.gachaPulling,
                            enabled: button.enabled) {
                store.openGachaWindow()
            }
            .checkTooltip(button.reason ?? "")
        }
    }

    /// [뽑기] 의 상태: 뽑을 수 있을 때만 눌린다(모자람 · 잔량 모름 · 뽑기 없음 · 왕복 중 · 구매 중이면 잠긴다), 잠겼으면 이유 한 줄.
    /// 잠긴 버튼은 창도 안 연다 — 창의 기계도 같은 이유로 손잡이가 안 도는데, 그걸 보러 창을 여는 것은 한 번 더 누르게 할 뿐이다.
    static func pullButtonState(_ store: WorkTimerStore) -> (enabled: Bool, reason: String?) {
        let availability = store.gachaPullAvailability
        let enabled = availability.canPull && !store.isGachaBusy && store.purchasingID == nil
        return (enabled, reason(for: availability, balance: store.rubyBalance))
    }

    /// 버튼을 잠근 이유(뽑을 수 있으면 nil). 잔량을 모르면 "루비 잔량을 아직 못 읽었어요"(코어는 nil 을 준다 — 침묵하면 고장으로 보인다).
    static func reason(for availability: GachaPullAvailability, balance: Int?) -> String? {
        if case .unknownBalance = availability { return ShopText.entryHelp(balance) }
        return GachaText.blockedReason(availability)
    }

    // MARK: 확률표('확률표 ›' — 띠 자리)

    /// 확률표 줄(서버 순서 그대로). 이름은 맥 카탈로그(강아지 등), 상점가는 `shop_state.characters`.
    var oddsLines: [GachaOddsLine] {
        if let previewOddsLines { return previewOddsLines }
        return store.gachaOddsLines(catalog: catalog)
    }

    private var oddsTable: some View {
        VStack(alignment: .leading, spacing: 0) {
            oddsRow(name: GachaPanelText.oddsHeaderName, price: GachaPanelText.oddsHeaderPrice,
                    percent: GachaPanelText.oddsHeaderPercent, header: true, finish: .standard)
            Rectangle().fill(CheckTheme.border).frame(height: 1)
            ForEach(oddsLines) { line in
                oddsRow(name: line.name, price: line.priceText, percent: line.percentText, header: false, finish: line.finish)
            }
            Color.clear.frame(height: 4)
            // 규칙 한 줄(공용 문구 — 폰과 같은 말). '이미 있는 캐릭터가 나오면 조각…' 안내가 사는 곳이다(셋째 판).
            Text(GachaText.oddsFootnote)
                .font(.system(size: 9.5))
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: Self.oddsFootnoteHeight, alignment: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(GachaText.oddsTitle)
    }

    /// 확률표 한 줄. 희귀(황금 · 무지개)는 이름과 확률을 그 빛깔로 칠한다(머리 줄은 언제나 흐린 글자).
    private func oddsRow(name: String, price: String, percent: String, header: Bool, finish: CharacterManifest.Finish) -> some View {
        let ink = header ? AnyShapeStyle(CheckTheme.secondaryText) : GachaPalette.ink(finish, otherwise: CheckTheme.primaryText)
        return HStack(spacing: 6) {
            Text(name)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .frame(width: 78, alignment: .leading)
            Text(price)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(percent)
                .font(header ? .caption2.weight(.semibold) : .caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .frame(width: 40, alignment: .trailing)
        }
        .frame(height: Self.oddsRowHeight)
    }

    // MARK: 조각 교환 — 서버 교환표 그대로 · [캐릭터] 탭과 같은 큰 칸 (4-1-3 3~5번 · §5-1)

    /// 교환 목록(코어 순서 그대로 — 금이 교환표에 있으면 맨 위, 무지개가 그 다음). **앱에서 거르지 않는다** — 줄은 서버 교환표
    /// (`shop_state.gacha.shard_costs`) 키로만 서고(`GachaRules.exchangeRows`), 서버가 일반 캐릭터 값을 비우면 저절로 셋이 된다.
    var exchangeLines: [GachaExchangeLine] {
        if let previewExchangeLines { return previewExchangeLines }
        guard let info = store.gachaInfo else { return [] }
        return GachaRules.exchangeRows(info: info, ownedIDs: store.ownedCharacterIDs) { catalog.manifest(id: $0)?.displayName }
            .map(GachaExchangeLine.init)
    }

    /// '조각 교환' + 내 조각 칩. 조각 규칙은 칩 말풍선(확률표 맨 아래 줄과 같은 공용 글).
    private var exchangeHeader: some View {
        HStack(spacing: 6) {
            Text(GachaText.exchangeTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
            Spacer(minLength: 4)
            GachaShardChip(text: store.gachaShards.map { GachaText.shards(max(0, $0)) } ?? "조각 —")
                .checkTooltip(GachaText.oddsFootnote)
                .accessibilityHint(GachaText.oddsFootnote)
        }
        .frame(height: Self.exchangeHeaderHeight)
    }

    private func exchangeGrid(_ lines: [GachaExchangeLine]) -> some View {
        let columns = ShopPanelGridBudget.columns
        let rows = stride(from: 0, to: lines.count, by: columns).map { start in
            Array(lines[start..<min(start + columns, lines.count)])
        }
        // 입은 칸 표시('✓ 착용 중')가 입기에 따라 바뀌게 방송의 `revision` 에 의존을 건다(상점 격자와 같은 이유).
        let _ = store.characterSync.broadcast.revision
        let worn = store.wornCharacterID
        return VStack(spacing: ShopPanelGridBudget.cardSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: ShopPanelGridBudget.cardSpacing) {
                    ForEach(row) { line in exchangeCell(line, worn: worn == line.id) }
                    ForEach(0..<(columns - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).frame(height: ShopPanelGridBudget.cardHeight)
                    }
                }
            }
        }
    }

    /// 교환 칸 — 누르면 **고르기만** 한다(파랑 테 · 체크). 칸 아래는 조각 값 '🧩 20'(서버 값)만, 가진 것은 '보유'(입은 것은 '✓ 착용 중').
    private func exchangeCell(_ line: GachaExchangeLine, worn: Bool) -> some View {
        let picked = store.gachaPickedExchangeID == line.id
        let owned = line.availability == .owned
        return Button {
            store.selectGachaExchange(line.id)
        } label: {
            VStack(spacing: 4) {
                CharacterPortrait(characterID: line.id, isPixelArt: catalog.manifest(id: line.id)?.pixelArt == true)
                    .frame(width: 80, height: 56)
                Text(line.name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if owned {
                    if worn {
                        ShopWornLabel()
                    } else {
                        Text(GachaText.owned)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                } else if let cost = line.availability.cost {
                    GachaShardCost(cost: cost)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: ShopPanelGridBudget.cardHeight)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.trackFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(picked ? CheckTheme.accent
                                                 : worn ? CheckTheme.working.opacity(0.7)
                                                 : (owned ? CheckTheme.accent.opacity(0.5) : CheckTheme.border),
                                          lineWidth: picked || worn ? 2 : 1)
                    }
            }
            .overlay(alignment: .topTrailing) {
                if picked { ShopPickedBadge().padding(4) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.isGachaBusy || store.purchasingID != nil)
        .accessibilityLabel(Self.cellAccessibilityLabel(line))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    static func cellAccessibilityLabel(_ line: GachaExchangeLine) -> String {
        switch line.availability {
        case .owned: return "\(line.name), \(GachaText.owned)"
        case .available(let cost), .unknownShards(let cost): return "\(line.name), \(GachaText.shardCost(cost))로 교환"
        case .short(let cost, let missing): return "\(line.name), \(GachaText.shardCost(cost))로 교환, \(GachaPanelText.shardShort(missing: missing))"
        case .notExchangeable: return "\(line.name), \(GachaText.notExchangeable)"
        }
    }

    /// 고른 교환 칸의 한 줄 판([캐릭터] 탭 판과 같은 틀 · 높이 38): 이름 · 🧩 값 · [교환하기] 또는 테 없는 '조각 N개 부족'.
    /// 결과 · 거절 한 줄(교환했어요 · 교환할 수 없는 캐릭터예요 등)은 이름 자리에 — 둘째 줄을 만들지 않는다.
    private func exchangeBar(_ line: GachaExchangeLine) -> some View {
        let _ = store.characterSync.broadcast.revision
        let busy = store.gachaExchangingID == line.id
        let notice = store.gachaNotice
        return ShopBarFrame {
            Text(notice ?? line.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(notice != nil && store.gachaNoticeIsError ? CheckTheme.secondaryText : CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            switch Self.barAction(line.availability, busy: busy, worn: store.wornCharacterID == line.id,
                                  justExchanged: notice != nil && !store.gachaNoticeIsError) {
            case .exchange(let cost, let enabled):
                GachaShardChip(text: "\(cost)")
                BuyButton(title: busy ? "…" : GachaPanelText.exchangeConfirm,
                          enabled: enabled && !store.isGachaBusy && store.purchasingID == nil) {
                    store.exchangeGacha(line.id)
                }
            case .short(let cost, let missing):
                GachaShardChip(text: "\(cost)")
                ShopBarSay(text: GachaPanelText.shardShort(missing: missing))
            case .wear(let now):
                BuyButton(title: now ? ShopText.wearNow : ShopText.wear, enabled: store.purchasingID == nil) {
                    store.wearCharacter(line.id)
                }
            case .worn:
                ShopWornLabel()
            case .none:
                EmptyView()
            }
        }
    }

    /// 판 오른쪽 갈래(순수 — 시험이 같은 함수를 부른다).
    enum BarAction: Equatable {
        case exchange(cost: Int, enabled: Bool)
        case short(cost: Int, missing: Int)
        /// 가진 칸: [입기](방금 교환했으면 [지금 입기]).
        case wear(now: Bool)
        case worn
        case none
    }

    static func barAction(_ availability: GachaExchangeAvailability, busy: Bool, worn: Bool, justExchanged: Bool) -> BarAction {
        switch availability {
        case .available(let cost): return .exchange(cost: cost, enabled: true)
        // 모자라도 왕복 중(같은 id 로 다시 묻는 중)이면 '…' 단추를 그대로 둔다.
        case .short(let cost, let missing): return busy ? .exchange(cost: cost, enabled: false) : .short(cost: cost, missing: missing)
        case .unknownShards(let cost): return .exchange(cost: cost, enabled: false)
        case .owned: return worn ? .worn : .wear(now: justExchanged)
        case .notExchangeable: return .none
        }
    }
}

/// 조각 칩(‘조각 3개’ · 판의 값 ‘20’) — 퍼즐 그림 + 글, 파랑 옅은 바탕(예전 뽑기 판 조각 알약과 같은 모양 · 새 색 없음).
struct GachaShardChip: View {
    let text: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "puzzlepiece.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            Text(text)
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(Capsule().fill(CheckTheme.accent.opacity(0.14)))
        .overlay(Capsule().stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// 칸 아래 조각 값 '🧩 20'([캐릭터] 탭 칸의 '💎 60'과 같은 자리 · 같은 글꼴).
struct GachaShardCost: View {
    let cost: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "puzzlepiece.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            Text("\(max(0, cost))")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(GachaText.shardCost(cost))
    }
}

/// 큰 [뽑기 · 50] 버튼. 상점 [구매하기](`BuyButton`)보다 크다 — 이 패널에서 누를 것은 이것 하나다. 누르면 뽑기 창이 열린다.
/// 값을 모르면 숫자를 지어내지 않는다("뽑기" 만).
struct GachaPullButton: View {
    /// 단추 글. nil 이면 '뽑기 · 50'(값을 모르면 '뽑기'). [뽑기] 탭은 '뽑기 기계 열기'(값은 윗판 첫 줄이 말한다).
    var title: String? = nil
    let price: Int?
    let busy: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if busy {
                    Text("…")
                        .font(.caption.weight(.heavy))
                } else {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(title ?? price.map { GachaText.pullButton(price: $0) } ?? GachaText.pullButton)
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background {
                if enabled {
                    Capsule().fill(CheckTheme.gaugeGradient)
                } else {
                    Capsule().fill(CheckTheme.trackFill)
                        .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
        .accessibilityLabel(price.map { "뽑기, 루비 \($0)개" } ?? "뽑기")
        .accessibilityHint("뽑기 창을 열어요")
    }
}
