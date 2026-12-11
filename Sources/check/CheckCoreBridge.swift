import AppKit
import CheckCore
import Foundation

// B3: 코어로 옮긴 타입 중 AppKit·맥 스토어에 닿는 조각을 맥 타깃에 남긴 자리.
// (코어는 iOS 에서도 빌드되므로 NSWindow·NSPanel·CheckMascotAssets 를 모른다.)

extension WorkTimerStore: GomokuStoreHost {}

extension MiniGameFrameRate {
    /// 이 창이 선 화면의 주사율. 창이 아직 화면에 없으면 주 화면, 그것도 없으면(헤드리스·테스트) 폴백.
    /// `NSScreen.maximumFramesPerSecond` 는 macOS 12+ 다(이 앱은 14+).
    @MainActor
    static func refreshRate(of window: NSWindow?) -> Int {
        guard let screen = window?.screen ?? NSScreen.main else { return baselineFPS }
        return screen.maximumFramesPerSecond
    }
}

extension CheckPanelVisibility {
    /// 패널 생성 경로가 마지막에 부르는 한 줄. **창 알파를 만지는 곳은 여기뿐이어야 한다** —
    /// 다른 곳에서 만지면 "투명하게 했더니 글자가 안 보인다" 신고가 그대로 되살아난다.
    ///
    /// `@MainActor` 인 이유는 `NSWindow.alphaValue` 가 메인 액터 격리라서다(두 호출자 모두 이미
    /// 메인 액터의 `makePanel` 이다). 안 붙이면 Swift 6 가 경고만 내고 통과시키는데, 그 경고는
    /// 언젠가 오류가 되는 종류다.
    @MainActor
    static func apply(to panel: NSPanel) {
        panel.alphaValue = panelAlpha
    }
}

extension CharacterCatalog {
    /// 메뉴바·팝오버용 초상 PNG 의 절대 URL. 내장 아잉·3D 캐릭터는 nil(호출부는 종전 `aing-*.png` 경로를 쓴다).
    /// 황금 아잉이(v0.3.54 내장)는 폴더가 없고 매니페스트에 초상도 없다 — 번들 루트의 `aing_gold-*.png` 를 준다
    /// (이 분기가 없으면 메뉴바·헤더·카드는 아잉으로 접히고, 남의 아바타는 이니셜이 된다).
    /// 무지개 아잉이(v0.3.59 내장)도 같은 자리(`aing_rainbow-*.png`) — 뽑기 결과 초상 · 아바타 · 고르기 카드가 이 한 길을 탄다.
    func portraitURL(for id: String, mood: CheckMascotAssets.Mood) -> URL? {
        if CharacterCatalog.isGoldAing(id) {
            return entry(id: id) == nil ? nil : GoldAingFinish.portraitURL(for: mood)
        }
        if CharacterCatalog.isRainbowAing(id) {
            return entry(id: id) == nil ? nil : RainbowAingFinish.portraitURL(for: mood)
        }
        // 케이크 아잉이 둘(v0.3.66 내장)도 같은 자리(`aing_cake_{strawberry,choco}-*.png`) — 축하 창 · 아바타 · 상점 · 고르기 카드가 이 한 길을 탄다.
        if let cake = CakeAingFinish.Kind(characterID: id) {
            return entry(id: id) == nil ? nil : CakeAingFinish.portraitURL(cake, mood: mood)
        }
        // 이슬 아잉이(v0.3.74 내장)도 같은 자리지만 **굽지 않는다**(설계서 §6): 그림 저장소 `IsulArt` 가 디스크 캐시(운영 Storage 에서 받은 새 초상)
        // → 번들 폴백(`aing_isul-*.png`) 순으로 고른 파일을 준다. 메뉴바 · 헤더 · 카드 · 남의 아바타 · 상점 칸이 이 한 길을 탄다.
        if CharacterCatalog.isIsulAing(id) {
            return entry(id: id) == nil ? nil : IsulArt.current.portraitURL(mood)
        }
        // 빼빼로 아잉이(v0.3.77 내장)도 이슬과 같은 길 — 그림 저장소 `PeperoArt`(디스크 캐시 → 번들 폴백 `aing_pepero-*.png`).
        if CharacterCatalog.isPeperoAing(id) {
            return entry(id: id) == nil ? nil : PeperoArt.current.portraitURL(mood)
        }
        // 흑우 아잉이(v0.3.78 내장)는 금 · 무지개와 같은 자리(번들 루트 `aing_hwoo-*.png`).
        if CharacterCatalog.isHwooAing(id) {
            return entry(id: id) == nil ? nil : HwooAingFinish.portraitURL(for: mood)
        }
        // 루비 아잉이(v0.3.78 내장)도 같은 자리(번들 루트 `aing_ruby-*.png` — 몸 모양이 바뀌어 3D 렌더에서 구운 초상).
        if CharacterCatalog.isRubyAing(id) {
            return entry(id: id) == nil ? nil : RubyAingFinish.portraitURL(for: mood)
        }
        // 개발에 찌든 아잉이도 같은 자리(번들 루트 `aing_dev-*.png` — 3D 렌더에서 구운 초상).
        if CharacterCatalog.isDevAing(id) {
            return entry(id: id) == nil ? nil : DevAingFinish.portraitURL(for: mood)
        }
        // 지역 아잉이(부산 갈매기)도 같은 자리(번들 루트 `aing_busan-*.png` — 3D 렌더에서 구운 초상).
        if CharacterCatalog.isRegionAing(id) {
            return entry(id: id) == nil ? nil : RegionAingFinish.portraitURL(for: id, mood: mood)
        }
        // 산타 아잉이도 같은 자리(번들 루트 `aing_santa-*.png` — 3D 렌더에서 구운 초상).
        if CharacterCatalog.isSantaAing(id) {
            return entry(id: id) == nil ? nil : SantaAingFinish.portraitURL(for: mood)
        }
        // 순록 아잉이도 같은 자리(번들 루트 `aing_reindeer-*.png` — 3D 렌더에서 구운 초상).
        if CharacterCatalog.isReindeerAing(id) {
            return entry(id: id) == nil ? nil : ReindeerAingFinish.portraitURL(for: mood)
        }
        // 눈사람 아잉이(A13 — 원격 그림 캐릭터)는 번들에 초상이 없다: 그림 저장소 `SnowmanArt` 가 받아 둔 초상 → 없으면 **아잉 기본 초상**을 준다
        // (nil 이면 남의 아바타가 이니셜이 된다 — 정본 §4 "빈 그림 · 물음표 · 이니셜 금지"). 이 조회가 받기를 연다(처음 그리려 할 때 한 번).
        if SnowmanAingFinish.isSnowmanID(id) {
            return entry(id: id) == nil ? nil : SnowmanArt.current.portraitURL(mood)
        }
        guard let entry = entry(id: id), let directory = entry.directory,
              let portrait = entry.manifest.portrait else { return nil }
        let file = mood == .neutral ? portrait.neutral : portrait.negative
        return directory.appendingPathComponent(file)
    }
}

extension CharacterCatalog {
    /// 번들에서 카탈로그를 만든다. 폴더가 없으면(아직 캐릭터를 안 실은 빌드) 아잉만 담긴 카탈로그 — 거기에 맥이 그리는 원격 그림 캐릭터
    /// (눈사람 아잉이 — `withMacRemoteArtCharacters`)를 더한다.
    static func load(
        bundle: Bundle = CheckResources.bundle,
        subdirectory: String = charactersSubdirectory,
        fileManager: FileManager = .default
    ) -> CharacterCatalog {
        load(charactersDirectory: directoryURL(in: bundle, named: subdirectory, fileManager: fileManager),
             fileManager: fileManager).withMacRemoteArtCharacters()
    }

    /// 맥이 3D 몸까지 그리는 원격 그림 캐릭터(눈사람 아잉이 — `SnowmanAingFinish.manifest`)를 더한 카탈로그. 코어 내장 열에는 넣지 않는다
    /// (아이폰 · 안드로이드는 몸 없이 초상만 그린다). 카탈로그에 있어야 착용값이 아잉으로 접히지 않고(`resolvedCharacterID` · 고르기) 3D 씬이 선다.
    /// ★ 카탈로그에 든다고 칸이 서지 않는다 — 고르기 · 상점 자리표시는 `WorkTimerStore.isCharacterListed` 가 서버 행 · 보유 · 착용일 때만 세운다.
    func withMacRemoteArtCharacters() -> CharacterCatalog {
        guard entry(id: SnowmanAingFinish.characterID) == nil else { return self }
        let existing = allIDs.compactMap { entry(id: $0) }
        return CharacterCatalog(entries: existing + [Entry(manifest: SnowmanAingFinish.manifest, directory: nil)])
    }
}

extension CodexAccountUsageStore {
    /// 프로덕션 조립: 실홈 + 로그인 셸의 CODEX_HOME + 실제 프로브. **CheckApp 한 곳에서만** 만든다(소스 계약 테스트가 되묻는다).
    ///
    /// ★ 맥 앱스토어 판(v0.3.51)은 **무해 인스턴스**다 — 그 판에는 로그인 셸 조회도 `codex app-server` 실행도 컴파일되지 않는다
    ///   (`MacEdition.probesCodexAccount`). 호출 지점(CheckApp 의 한 줄)은 두 판이 같다: 갈래를 조립 지점 안에 두어야
    ///   "라이브 조립은 CheckApp 한 곳" 계약이 판마다 둘로 갈리지 않는다.
    static func live(defaults: UserDefaults = .standard) -> CodexAccountUsageStore {
        #if CHECK_MAS
        return .inert()
        #else
        let version = UpdateCheckStore.bundleShortVersion()
        return CodexAccountUsageStore(
            defaults: defaults,
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            codexHome: { await CodexAccountUsageProbe.resolveCodexHome() },
            runner: { home, now in
                await CodexAccountUsageProbe.fetch(homeDirectory: home, appVersion: version, now: now)
            }
        )
        #endif
    }
}
