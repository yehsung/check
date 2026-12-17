import AppKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 — 뽑기 · 선물 받기를 팝오버 안 화면으로(대표 #d_VC9qFiwXjafs "B안으로 하고 0.4.9에 넣기" · 요청 ⑦ "엑스 누르면 … 직전에 탭바 화면으로").
// 문: 창을 띄우지 않고 팝오버도 닫지 않는다 · ‹ · [닫기] 는 연 화면으로 · 연 화면을 떠나면 받는 화면은 내려가고 다시 솟지 않는다 · 홈 돌아가기도 내린다.
// 그림: 팝오버 폭 그대로 · 어두운 · 밝은 구성 같음(팝오버는 늘 어두운 한 벌).
@MainActor
@Suite("맥 0.4.9 — 뽑기 · 선물을 팝오버 안 화면으로", .serialized)
struct PopoverGiftScreensTests {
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

    @MainActor final class GiftSpy {
        var shows: [Bool] = []
        var closes = 0
        var returns = 0
        var hooks: CakeGiftWindowHooks {
            CakeGiftWindowHooks(show: { [self] activating in shows.append(activating) }, close: { [self] in closes += 1 },
                                isOpen: { false }, returnToPopover: { [self] in returns += 1 })
        }
    }

    @Test("뽑기 문 — 창을 띄우지 않고 상점 자리에 기계 · ‹ 는 상점 [뽑기] 탭 · 상점을 닫았다 다시 열면 첫 화면")
    func gachaDoor() {
        let store = Self.popoverStore("gift-screens-gacha-door")
        defer { groupScreenStopLoops(store) }
        var shown = 0
        store.gachaWindowHooks = GachaWindowHooks(show: { shown += 1 }, close: {})
        store.openShop(tab: .gacha)
        #expect(store.isShopPanelVisible && store.shopTab == .gacha && store.isGachaAvailable)
        store.openGachaWindow()
        #expect(shown == 0, "창을 띄웠다")
        #expect(store.isGachaScreenShowing && store.isShopPanelVisible)
        store.closeGachaScreenInPopover()
        #expect(!store.isGachaScreenShowing && store.isShopPanelVisible && store.shopTab == .gacha, "‹ 는 상점 [뽑기] 탭으로")
        // 기계가 선 채 상점을 닫으면 기계도 안 보이고, 상점을 다시 열면 첫 화면이다(기계가 다시 솟지 않는다).
        store.openGachaWindow()
        store.toggleShopPanel()
        #expect(!store.isShopPanelVisible && !store.isGachaScreenShowing)
        store.toggleShopPanel()
        #expect(store.isShopPanelVisible && !store.isGachaScreenShowing, "상점을 다시 열었더니 기계가 남아 있다")
        // 서버가 뽑기를 거두면 기계도 내려간다 · 로그아웃도.
        store.openGachaWindow()
        let info = store.gachaInfo
        store.applyShopState(ShopStateResponse(rubyBalance: 370, characters: V0354GachaMacRenderTests.shopRows()))
        #expect(!store.isGachaAvailable && !store.isGachaScreenInPopover, "뽑기를 거뒀는데 기계가 남았다")
        store.gachaInfo = info
        store.openGachaWindow()
        #expect(store.isGachaScreenShowing)
        store.resetGachaState()
        #expect(!store.isGachaScreenInPopover, "로그아웃 뒤 기계가 남았다")
    }

    @Test("선물 문 — 창 없이 연 화면 자리에 · 닫으면 그 화면 · 다른 화면으로 가면 내려가고 돌아와도 안 솟는다 · 홈 돌아가기도 내린다")
    func cakeDoor() {
        let store = Self.popoverStore("gift-screens-cake-door")
        defer { groupScreenStopLoops(store) }
        let spy = GiftSpy()
        store.cakeGiftWindowHooks = spy.hooks
        store.cakeGiftOffer = V0366CakeMacScreensTests.offer
        #expect(store.showsCakeGiftCard)

        // 상점에서 연다 → 상점 자리에 받는 화면. 창은 안 뜨고 팝오버로 돌아가는 문도 안 누른다.
        store.openShop(tab: .characters)
        store.openCakeGiftWindow()
        #expect(spy.shows.isEmpty && spy.returns == 0)
        #expect(store.isCakeGiftScreenShowing && store.cakeGiftPresented == V0366CakeMacScreensTests.offer)
        store.closeCakeGiftWindow()
        #expect(!store.isCakeGiftScreenShowing && store.isShopPanelVisible && spy.returns == 0, "닫았더니 상점이 아니다")
        #expect(store.cakeGiftOffer == V0366CakeMacScreensTests.offer && store.showsCakeGiftCard, "받지 않았는데 선물이 사라졌다")

        // 다시 열고 다른 화면(미션)으로 간다 → 받는 화면은 내려간다. 상점으로 돌아와도 다시 솟지 않는다.
        store.openCakeGiftWindow()
        #expect(store.isCakeGiftScreenShowing)
        store.toggleMissionPanel()
        #expect(!store.isCakeGiftScreenShowing)
        store.dropCakeGiftScreenIfLeft()
        #expect(store.cakeGiftScreenSignature == nil)
        store.openShop(tab: .characters)
        #expect(!store.isCakeGiftScreenShowing, "떠났다 돌아왔더니 받는 화면이 다시 솟았다")

        // 팝오버가 닫히기만 한 것은 떠난 것이 아니다 — 같은 화면이면 그대로 둔다.
        store.openCakeGiftWindow()
        store.dropCakeGiftScreenIfLeft()
        #expect(store.isCakeGiftScreenShowing)

        // 홈에서 열어도 홈 돌아가기(닫고 5분 뒤)는 받는 화면을 내린다.
        store.closeCakeGiftWindow()
        store.closeShopPanel()
        store.openCakeGiftWindow()
        #expect(store.isCakeGiftScreenShowing)
        #expect(store.closeSubPanelsForHomeReturn())
        #expect(!store.isCakeGiftScreenShowing && store.cakeGiftScreenSignature == nil)
        #expect(spy.shows.isEmpty, "어느 길에서도 창이 뜨면 안 된다")
    }

    @Test("그림 — 상점 [뽑기] 탭 · 팝오버 안 뽑기(새 캐릭터 · 중복) · 팝오버 안 선물 받기, 어두운 · 밝은 구성 같음 · 팝오버 폭 그대로")
    func renders() async throws {
        let store = Self.popoverStore("gift-screens-render")
        defer { groupScreenStopLoops(store) }
        store.openShop(tab: .gacha)
        for dark in [true, false] {
            store.isMenuPresented = true
            let rep = try #require(Self.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true), dark: dark))
            try Self.save(rep, "gift-screens-shop-gacha-\(dark ? "dark" : "light").png")
        }
        defer {
            CheckGachaPopoverScreen.previewMachineForTests = nil
            CheckGachaPopoverScreen.previewWearIDForTests = nil
        }
        for (name, outcome) in [("new", GachaRevealOutcome(characterID: "fox", name: "여우", kind: .new, shardCount: 3)),
                                ("dup", GachaRevealOutcome(characterID: "squirrel", name: "다람쥐", kind: .duplicate, shardCount: 4))] {
            var sizes: [CGSize] = []
            for dark in [true, false] {
                let (stage, link) = try await UX3GachaRenderTests.settledStage(outcome, scheme: .dark)  // 팝오버 안 기계는 늘 어둡다
                CheckGachaPopoverScreen.previewMachineForTests = stage
                CheckGachaPopoverScreen.previewWearIDForTests = link.newCharacterReveal?.outcome.characterID
                store.openGachaWindow()
                store.isMenuPresented = true
                let rep = try #require(Self.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true), dark: dark))
                sizes.append(rep.size)
                try Self.save(rep, "gift-screens-gacha-\(name)-\(dark ? "dark" : "light").png")
            }
            #expect(sizes[0] == sizes[1], "뽑기 \(name): 어두운 · 밝은 구성이 갈렸다 \(sizes)")
            #expect(sizes[0].width == CheckMenuView.mainWindowWidth, "뽑기 \(name): 팝오버 폭이 바뀌었다 \(sizes[0])")
        }
        store.closeGachaScreenInPopover()
        store.closeShopPanel()

        let spy = GiftSpy()
        store.cakeGiftWindowHooks = spy.hooks
        store.cakeGiftOffer = V0366CakeMacScreensTests.offer
        store.openCakeGiftWindow()
        var sizes: [CGSize] = []
        for dark in [true, false] {
            store.isMenuPresented = true
            let rep = try #require(Self.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true), dark: dark))
            sizes.append(rep.size)
            try Self.save(rep, "gift-screens-cake-\(dark ? "dark" : "light").png")
        }
        #expect(sizes[0] == sizes[1], "선물: 어두운 · 밝은 구성이 갈렸다 \(sizes)")
        // 머리는 화면 이름만 — 축하 글을 두 번 쓰지 않는다.
        #expect(PopoverGiftScreenLayout.cakeHeaderTitle == "선물 받기"
                && PopoverGiftScreenLayout.cakeHeaderTitle != CheckCakeGiftWindowController.title(presenting: V0366CakeMacScreensTests.offer))
        #expect(sizes[0].width == CheckMenuView.mainWindowWidth, "선물: 팝오버 폭이 바뀌었다 \(sizes[0])")
        store.closeCakeGiftWindow()
    }
}
