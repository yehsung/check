import AppKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔시험판 12-18 · 대표 요청 ⑦〕 뽑기 X 뒤 팝오버로 — A(숨겼다 되살리기) · B(팝오버 안 보기) 갈래가 문에서 제대로 갈리는지 ·
// 화면 그림(어두운 · 밝은). A 가 전체 화면에서 정말 되살아나는지는 창 서버 일이라 여기서 못 잰다 — 실화면 시험 몫.
@MainActor
@Suite("시험판 12-18 — 뽑기 X 뒤 팝오버로(A · B)", .serialized)
struct GachaReturnPrototypeTests {
    private typealias F = GroupScreensFixture

    static var shotDir: String? { ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"] }

    static func bitmap(_ view: some View, dark: Bool) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: AnyView(view.fixedSize()))
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.appearance = appearance
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        let size = host.bounds.size
        guard size.width > 0, size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = size
        appearance?.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: rep) }
        return rep
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = shotDir else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    static func popoverStore(_ host: String) -> WorkTimerStore {
        let store = groupScreenStore(host, bootstrap: F.bootstrap())
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", count: 1, code: "AING42")]))
        store.applyShopState(ShopStateResponse(rubyBalance: 370, ultraBalance: 7, ultraPrice: 3, ultraBuyMax: 20,
                                               characters: V0354GachaMacRenderTests.shopRows()))
        store.rubyBalance = 370
        store.gachaInfo = V0354GachaMacRenderTests.info(shards: 3)
        store.shopLoaded = true
        return store
    }

    @Test("문이 세 갈래로 갈린다 — 지금: 창 + 팝오버 닫기 · A: 창(팝오버는 숨김) · B: 창 없이 상점 안 보기, ‹ 는 [뽑기] 탭")
    func doorSplits() {
        defer { GachaPresentation.testOverride = nil }
        let store = Self.popoverStore("gacha-proto-door")
        defer { groupScreenStopLoops(store) }
        var shown = 0
        store.gachaWindowHooks = GachaWindowHooks(show: { shown += 1 }, close: {})
        store.openShop(tab: .gacha)
        #expect(store.isShopPanelVisible && store.shopTab == .gacha && store.isGachaAvailable)

        GachaPresentation.testOverride = .window
        store.openGachaWindow()
        #expect(shown == 1 && !store.isGachaScreenInPopover)

        GachaPresentation.testOverride = .hiddenPopover
        store.openGachaWindow()
        #expect(shown == 2 && !store.isGachaScreenInPopover)
        // 헤드리스엔 팝오버가 없다 — 숨길 것이 없으면 아무것도 안 한다(투명 창이 남지 않는다).
        #expect(!WindowTopAnchor.hideMenuPopoverForWindow() && !WindowTopAnchor.hasHiddenMenuPopover)

        GachaPresentation.testOverride = .popoverScreen
        store.openGachaWindow()
        #expect(shown == 2, "B 는 창을 띄우지 않는다")
        #expect(store.isGachaScreenInPopover && store.isShopPanelVisible)
        store.closeGachaScreenInPopover()
        #expect(!store.isGachaScreenInPopover && store.isShopPanelVisible && store.shopTab == .gacha, "‹ 는 상점 [뽑기] 탭으로")
        #expect(GachaPresentation.allCases.map(\.rawValue) == ["window", "hidden_popover", "popover_screen"])
    }

    @Test("그림 — 팝오버 상점 [뽑기] 탭(지금 · A 의 돌아올 자리) · B 팝오버 안 뽑기(새 캐릭터 · 중복), 어두운 · 밝은")
    func renders() async throws {
        let store = Self.popoverStore("gacha-proto-render")
        defer { groupScreenStopLoops(store) }
        store.openShop(tab: .gacha)
        for dark in [true, false] {
            store.isMenuPresented = true
            let rep = try #require(Self.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true), dark: dark))
            try Self.save(rep, "gacha-proto-shop-gacha-\(dark ? "dark" : "light").png")
        }
        defer {
            CheckGachaPopoverScreen.previewMachineForTests = nil
            CheckGachaPopoverScreen.previewWearIDForTests = nil
        }
        for (name, outcome) in [("new", GachaRevealOutcome(characterID: "fox", name: "여우", kind: .new, shardCount: 3)),
                                ("dup", GachaRevealOutcome(characterID: "squirrel", name: "다람쥐", kind: .duplicate, shardCount: 4))] {
            var sizes: [CGSize] = []
            for dark in [true, false] {
                let (stage, link) = try await UX3GachaRenderTests.settledStage(outcome, scheme: .dark)  // 팝오버 안 기계는 늘 어둡다(`CheckGachaPopoverScreen`)
                CheckGachaPopoverScreen.previewMachineForTests = stage
                CheckGachaPopoverScreen.previewWearIDForTests = link.newCharacterReveal?.outcome.characterID
                store.isGachaScreenInPopover = true
                store.isMenuPresented = true
                let rep = try #require(Self.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true), dark: dark))
                sizes.append(rep.size)
                try Self.save(rep, "gacha-proto-b-\(name)-\(dark ? "dark" : "light").png")
            }
            #expect(sizes[0] == sizes[1], "B \(name): 어두운 · 밝은 구성이 갈렸다 \(sizes)")
            #expect(sizes[0].width == CheckMenuView.mainWindowWidth, "B \(name): 팝오버 폭이 바뀌었다 \(sizes[0])")
        }
        store.closeGachaScreenInPopover()
    }
}
