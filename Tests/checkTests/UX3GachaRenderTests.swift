import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

/// 맥 셋째 판 갈래 a · A2 — 상점 [뽑기] 탭(4-1-3) · 조각 교환은 서버 교환표 그대로(§5-1) · 뽑기 창 결과(4-1-4).
///
/// 렌더는 상태마다 어두운 · 밝은 두 장(`UX3_SHOTS_DIR` 이 있을 때만 PNG 를 쓴다 — 없으면 렌더만 하고 단언).
/// 상점 팔레트(`CheckTheme`)는 고정 색이라 두 모드가 같은 그림이다(구성 · 글 · 위치 같음 — 대표 상시 규칙 1). 뽑기 창은 창 팔레트가
/// 모드마다 색만 다르다.
@Suite("맥 셋째 판 A2 [뽑기] 탭 · 뽑기 창")
@MainActor
struct UX3GachaRenderTests {

    // MARK: - 픽스처(서버 교환표 셋 · 아홉)

    static let gold = CharacterCatalog.goldAingID
    static let rainbow = CharacterCatalog.rainbowAingID
    static let hwoo = CharacterCatalog.hwooAingID
    static let regulars = ["fox", "squirrel", "shiba", "ghost", "jellyfish", "robot"]

    /// 서버 `shop_state.gacha` 모양(번호 3 · 흑우는 확률 0 — 확률표 · 띠에는 안 선다). `costs` 가 교환표 — 서버가 일반 여섯의 값을
    /// 비우면 셋, 아직 안 비웠으면 아홉이다. 앱은 이 표 말고는 아무것도 보지 않는다.
    static func gachaJSON(shards: Int, nine: Bool) -> String {
        let odds: [(String, String)] = [(hwoo, "0"), (gold, "3"), (rainbow, "2"), ("fox", "24"), ("squirrel", "24"), ("shiba", "14"),
                                        ("ghost", "14"), ("jellyfish", "11"), ("robot", "8")]
        let oddsJSON = "[" + odds.map { #"{"character_id":""# + $0.0 + #"","percent":"# + $0.1 + "}" }.joined(separator: ",") + "]"
        var costs = [(gold, 20), (rainbow, 20), (hwoo, 20)]
        if nine { costs += [("fox", 2), ("squirrel", 2), ("shiba", 4), ("ghost", 4), ("jellyfish", 5), ("robot", 8)] }
        let costsJSON = "{" + costs.map { #"""# + $0.0 + #"":"# + "\($0.1)" }.joined(separator: ",") + "}"
        return #"{"price":50,"shards":"# + "\(shards)" + #","odds":"# + oddsJSON + #","shard_costs":"# + costsJSON + "}"
    }

    static func info(shards: Int, nine: Bool) -> GachaInfo? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase   // 서비스 디코더와 같은 전략
        return try? decoder.decode(GachaInfo.self, from: Data(gachaJSON(shards: shards, nine: nine).utf8))
    }

    static func store(shards: Int = 3, nine: Bool = false, ruby: Int = 420, function: String = #function, line: Int = #line) -> WorkTimerStore {
        let store = UX3ShopRenderTests.store(owned: ["shiba"], ruby: ruby, function: function, line: line)
        store.gachaInfo = info(shards: shards, nine: nine)
        store.selectShopTab(.gacha)
        return store
    }

    // MARK: - 서버 목록 그대로(§5-1)

    @Test("조각 교환 칸은 서버 교환표 그대로 — 셋이면 황금 · 무지개 · 흑우, 아홉이면 아홉(앱이 거르지 않는다)")
    func exchangeFollowsTheServerTable() throws {
        let three = Self.store(nine: false)
        #expect(CheckGachaPanel(store: three).exchangeLines.map(\.id) == [Self.gold, Self.rainbow, Self.hwoo])
        let nine = Self.store(nine: true)
        let ids = CheckGachaPanel(store: nine).exchangeLines.map(\.id)
        #expect(ids.count == 9 && Array(ids.prefix(3)) == [Self.gold, Self.rainbow, Self.hwoo] && Set(ids.dropFirst(3)) == Set(Self.regulars))
        // 확률 띠는 교환표와 무관하게 여덟(흑우 0% 는 코어가 뺀다 — 일반 여섯은 띠에 그대로).
        #expect(CheckGachaPanel(store: three).oddsLines.map(\.id) == [Self.gold, Self.rainbow] + Self.regulars)
        // 소스에도 캐릭터 목록 · 교환값을 박지 않았다(주석 걷은 소스).
        let panel = try #require(try V0325TooltipTests.strippedSources()["CheckGachaPanel.swift"])
        for literal in ["\"fox\"", "\"squirrel\"", "\"aing_hwoo\"", "gachaOnlyBuiltInIDs", "isShardOnlyBuiltIn", "hwooAingID"] {
            #expect(!panel.contains(literal), "[뽑기] 탭 소스에 목록 · 값 '\(literal)' 이 박혔다")
        }
    }

    @Test("칸은 고르기만 — 같은 칸을 다시 누르면 푼다 · 모자라면 '조각 N개 부족' · 넉넉하면 [교환하기] · 탭을 떠나면 푼다")
    func pickThenConfirm() {
        let store = Self.store(shards: 3)
        store.selectGachaExchange(Self.gold)
        #expect(store.gachaPickedExchangeID == Self.gold && store.gachaExchangingID == nil, "칸을 누르는 순간 교환이 떠났다")
        let line = CheckGachaPanel(store: store).exchangeLines.first { $0.id == Self.gold }
        #expect(line?.availability == .short(cost: 20, missing: 17))
        #expect(CheckGachaPanel.barAction(.short(cost: 20, missing: 17), busy: false, worn: false, justExchanged: false)
                == .short(cost: 20, missing: 17))
        #expect(GachaPanelText.shardShort(missing: 17) == "조각 17개 부족")
        store.selectGachaExchange(Self.gold)
        #expect(store.gachaPickedExchangeID == nil)
        store.gachaInfo?.shards = 23
        store.selectGachaExchange(Self.hwoo)
        #expect(CheckGachaPanel(store: store).exchangeLines.first { $0.id == Self.hwoo }?.availability == .available(cost: 20))
        store.selectShopTab(.characters)
        #expect(store.gachaPickedExchangeID == nil && !store.isGachaPanelOpen)
        // 흑우(조각 교환 전용)는 어디서 와도 그 교환 칸이 골라진 채 · 황금은 고르지 않는다(뽑기로도 나온다).
        store.showGachaTab(for: Self.hwoo)
        #expect(store.shopTab == .gacha && store.gachaPickedExchangeID == Self.hwoo)
        store.selectShopTab(.characters)
        store.showGachaTab(for: Self.gold)
        #expect(store.shopTab == .gacha && store.gachaPickedExchangeID == nil)
    }

    @Test("서버가 not_exchangeable 로 답하면 판 이름 자리에 '교환할 수 없는 캐릭터예요' · 조각은 그대로")
    func notExchangeableAnswer() throws {
        let store = Self.store(shards: 23, nine: true)
        store.selectGachaExchange("fox")
        let response = try JSONDecoder().decode(GachaExchangeResponse.self, from: Data(#"{"status":"not_exchangeable"}"#.utf8))
        let outcome = GachaExchangeOutcome(response: response, requestedID: "fox")
        #expect(outcome == .notExchangeable)
        store.applyGachaExchange(outcome, requestedID: "fox")
        #expect(store.gachaNotice == "교환할 수 없는 캐릭터예요" && store.gachaNoticeIsError)
        #expect(store.gachaInfo?.shards == 23 && !store.ownedCharacterIDs.contains("fox"))
        #expect(store.gachaPickedExchangeID == "fox", "거절 한 줄이 설 판이 사라졌다")
        for (look, appearance) in [("dark", NSAppearance(named: .darkAqua)), ("light", NSAppearance(named: .aqua))] {
            let rep = try #require(UX3ShopRenderTests.render(Self.shop(store), appearance: appearance))
            UX3ShopRenderTests.save(rep, name: "shop-gacha-not-exchangeable-\(look).png")
        }
    }

    // MARK: - 렌더(시안 ⑥ · ⑦ · ⑦-나 · §5-1 아홉 · 확률표)

    enum GachaState: String, CaseIterable {
        /// ⑥ 첫 화면(아무것도 안 고름 · 조각 3).
        case tab
        /// ⑦ 조각 3 · 황금 고름 → '조각 17개 부족'.
        case short
        /// ⑦-나 조각 23 · 흑우 고름 → [교환하기].
        case enough
        /// §5-1 서버가 아직 일반 여섯을 안 비움(교환표 아홉) — 줄을 넘겨도 깨지지 않는다(자리 안에서 스크롤).
        case nine
        /// 아홉 + 칸 고름(판이 자리 맨 아래에 그대로).
        case ninePicked
        /// '확률표 ›' — 띠 자리에 확률표.
        case odds
        /// 루비 모자람 — 단추 자리 '루비 N개 부족'.
        case rubyShort
    }

    static func store(for state: GachaState) -> WorkTimerStore {
        switch state {
        case .tab: return store(shards: 3)
        case .short:
            let s = store(shards: 3); s.selectGachaExchange(gold); return s
        case .enough:
            let s = store(shards: 23); s.selectGachaExchange(hwoo); return s
        case .nine: return store(shards: 3, nine: true)
        case .ninePicked:
            let s = store(shards: 3, nine: true); s.selectGachaExchange(hwoo); return s
        case .odds:
            let s = store(shards: 3); s.toggleGachaOdds(); return s
        case .rubyShort: return store(shards: 3, ruby: 30)
        }
    }

    static func shop(_ store: WorkTimerStore) -> some View {
        CheckShopPanel(store: store, clipsOverflowInsteadOfScroll: true, onBack: {})
    }

    @Test("[뽑기] 탭 렌더(어두운 · 밝은): 구성 같음 · 높이는 [캐릭터] 탭과 같음 · 셋은 한 줄 · 아홉은 자리 안 스크롤", arguments: GachaState.allCases)
    func gachaTabRenders(_ state: GachaState) throws {
        let store = Self.store(for: state)
        #expect(store.shopTab == .gacha && store.isGachaPanelOpen)
        var heights: [CGFloat] = []
        for (look, appearance) in [("dark", NSAppearance(named: .darkAqua)), ("light", NSAppearance(named: .aqua))] {
            let rep = try #require(UX3ShopRenderTests.render(Self.shop(store), appearance: appearance))
            heights.append(CGFloat(rep.pixelsHigh) / 2)
            UX3ShopRenderTests.save(rep, name: "shop-gacha-\(state.rawValue)-\(look).png")
        }
        #expect(heights.count == 2 && heights[0] == heights[1], "\(state): 두 모드 높이가 다르다 \(heights)")
        // 탭을 바꿔도 창이 출렁이지 않는다 — [캐릭터] 탭과 같은 높이.
        let characters = Self.store(for: state)
        characters.selectShopTab(.characters)
        let base = try #require(UX3ShopRenderTests.render(Self.shop(characters), appearance: nil))
        #expect(abs(CGFloat(base.pixelsHigh) / 2 - heights[0]) < 1, "\(state): [뽑기] \(heights[0])pt vs [캐릭터] \(base.pixelsHigh / 2)pt")
        // 구성 단언: 줄 수 · 판 유무 · 자연 높이와 자리.
        let panel = CheckGachaPanel(store: store)
        let lines = panel.exchangeLines
        switch state {
        case .nine, .ninePicked: #expect(lines.count == 9)
        default: #expect(lines.map(\.id) == [Self.gold, Self.rainbow, Self.hwoo])
        }
        let picked = store.gachaPickedExchangeID != nil
        #expect(picked == [.short, .enough, .ninePicked].contains(state), "\(state): 고르기 전에 판이 섰다(또는 반대)")
        let natural = CheckGachaPanel.contentHeight(oddsOpen: state == .odds, oddsRows: panel.oddsLines.count, exchangeCount: lines.count)
        let region = ShopPanelGridBudget.tabBodyHeight(rowCount: ShopPanelGridBudget.rowCount(cardCount: store.shopGridRows(catalog: CheckCharacter3DScene.catalog).count),
                                                       extraChromeHeight: 0)
        if state == .nine || state == .ninePicked || state == .odds {
            #expect(natural > region - (picked ? 45 : 0), "\(state): 넘쳐야 할 내용이 자리 안에 들었다(기준선)")
        } else {
            #expect(natural + (picked ? 45 : 0) <= region, "\(state): 셋 한 줄 화면이 자리 \(region)pt 를 넘는다(\(natural))")
        }
    }

    @Test("[뽑기] 탭 자연 높이는 산식과 같다(셋 · 아홉 · 확률표) — 스크롤 상자가 잘못 갈리지 않는다")
    func naturalHeightMatchesTheFormula() throws {
        for state in [GachaState.tab, .nine, .odds, .enough] {
            let store = Self.store(for: state)
            let panel = CheckGachaPanel(store: store)
            let measured = try #require(V0317ShopTests.height(panel, width: CheckMenuView.contentColumnWidth - 24))
            let bar: CGFloat = store.gachaPickedExchangeID == nil ? 0 : ShopPanelGridBudget.barHeight + ShopPanelGridBudget.barGap
            let formula = CheckGachaPanel.contentHeight(oddsOpen: state == .odds, oddsRows: panel.oddsLines.count,
                                                        exchangeCount: panel.exchangeLines.count) + bar
            #expect(abs(measured - formula) < 0.5, "\(state): 잰 높이 \(measured) ≠ 산식 \(formula)")
        }
        #expect(CheckGachaPanel.topCardHeight == 126)
    }

    // MARK: - 뽑기 창(4-1-4)

    @Test("뽑기 창 글: 중복 큰 글은 '조각 +1'(이름 없음) · 확률 판 아래 '조각 교환은 상점…' 줄 없음")
    func windowCopy() throws {
        let dup = GachaRevealOutcome(characterID: "squirrel", name: "다람쥐", kind: .duplicate, shardCount: 4)
        #expect(GachaMachineText.shardLine(dup) == "조각" && GachaMachineText.shardGain(dup) == "+1")
        let window = try #require(try V0325TooltipTests.strippedSources()["CheckGachaWindow.swift"])
        #expect(!window.contains("조각 교환은 상점"), "창 확률 판에 옛 안내 줄이 남았다")
        #expect(window.contains("store.wearCharacter(id)"), "창의 [지금 입기]가 입기 길로 안 간다")
    }

    final class Clock { var now = Date(timeIntervalSinceReferenceDate: 820_000_000) }

    /// 공개가 자리 잡은 기계(동작 줄이기 — 마지막 모습이 정상 연출과 같다). 감독이 뷰 안 `@State` 라 무대를 직접 세운다.
    static func settledStage(_ outcome: GachaRevealOutcome, scheme: ColorScheme) async throws -> (AnyView, GachaMachineLink) {
        let clock = Clock()
        let d = GachaMachineDirector(clock: { [clock] in clock.now })
        d.autoSchedule = false
        let env = GachaMachineEnv(balance: 370, cost: 50, shards: outcome.shardCount, ruby: CheckGachaWindowView.rubyImage,
                                  portrait: CheckGachaWindowView.portrait, art: .bundled, teaseChance: 0,
                                  haptics: GachaMachineNoHaptics(), pull: { outcome }, onAgain: {}, onClose: {},
                                  blockedReason: nil, againEnabled: true, isActive: true, reduceMotion: true, onFrame: nil)
        d.update(env: env)
        d.autoTurn()
        clock.now = clock.now.addingTimeInterval(d.autoTurnDuration)
        d.advance(clock.now)
        await Task.yield()
        await d.pullTask?.value
        d.advance(clock.now)
        let ds = try #require(d.dropStart, "낙하가 없다")
        clock.now = ds.addingTimeInterval(GDropTimes.reduced.total + GTiming.Reduced.buttonsAt(outcome.kind) + 4)
        d.advance(clock.now)
        #expect(d.revealSettled(clock.now), "공개가 자리 잡지 않았다")
        let link = GachaMachineLink()
        link.attach(d)
        let stage = GachaMachineScaler {
            GachaMachineStage(d: d, env: env, theme: .of(scheme), sprites: GachaCapsuleSprites.shared(for: .bundled), now: clock.now)
        }
        return (AnyView(stage), link)
    }

    enum WindowState: String, CaseIterable { case dup, new }

    @Test("뽑기 창 렌더(어두운 · 밝은): ⑧ 중복 '조각 +1' · ⑧-나 새 캐릭터 [지금 입기]", arguments: WindowState.allCases)
    func windowRenders(_ state: WindowState) async throws {
        let outcome = state == .dup
            ? GachaRevealOutcome(characterID: "squirrel", name: "다람쥐", kind: .duplicate, shardCount: 4)
            : GachaRevealOutcome(characterID: "fox", name: "여우", kind: .new, shardCount: 3)
        let store = V0354GachaMacRenderTests.store(ruby: 370, shards: outcome.shardCount)
        for (look, scheme) in [("dark", ColorScheme.dark), ("light", ColorScheme.light)] {
            let (stage, link) = try await Self.settledStage(outcome, scheme: scheme)
            // 새로 얻은 캐릭터일 때만 [지금 입기]를 세울 결과가 있다(중복은 nil).
            let reveal = link.newCharacterReveal
            #expect((reveal?.outcome.characterID) == (state == .new ? "fox" : nil), "\(state): 공개 판정 \(String(describing: reveal?.outcome))")
            let view = CheckGachaWindowView(store: store, state: GachaWindowState(), onClose: {}, previewMachine: stage,
                                            previewWearID: reveal?.outcome.characterID)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.nsImage?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
            #expect(image.pixelsWide == Int(GachaWindowLayout.contentSize.width * 2))
            UX3ShopRenderTests.save(image, name: "gacha-window-\(state.rawValue)-\(look).png")
        }
    }
}
