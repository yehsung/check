import CheckCore
import CheckMobileShared
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CheckMobileKit

/// w15 기반 부품의 순수 규칙 · 번들 에셋 · 소스 계약. 그림(렌더)은 시뮬레이터 견본(`components/1…5`)으로 따로 찍는다.
@MainActor
@Suite struct BaseComponentTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    // MARK: 에셋

    @Test("초상 24장: 12 캐릭터 × 표정 2 가 공용 번들(위젯도 읽는다)에 있고, 맥 원본과 픽셀까지 같고, 알파가 있다")
    func portraitsAreBundledCopiesOfMacArt() throws {
        // 0.3.43(2026-10-05)에 로봇이 들어와 6 → **7 캐릭터 · 14장**이 됐다(맥 `AppUserAvatarArt.knownIDs` 도 7).
        // 개수를 **두 자리**에서 잰다: 명단 길이(7)와 **맥 원본과 실제로 대조한 장수**(14). 명단만 재면 번들 사본이
        // 안 들어온 날에도 초록이고, 장수만 재면 명단이 줄어도 초록이다 — 폰 자산이 맥과 갈리면 같은 캐릭터가 두 앱에서
        // 다르게 보인다(위젯까지 이 번들을 읽는다).
        // 0.3.54(폰 1.0.8, 2026-10-15)에 황금 아잉이가 들어와 **8 캐릭터 · 16장**이 됐다. 원본은 아잉처럼 맥 `Resources/` 의
        // `aing_gold-<표정>.png` 다(내장 3D 캐릭터라 `Characters/<id>/` 폴더가 없다).
        // 0.3.59(폰 1.0.10, 2026-10-20)에 무지개 아잉이가 들어와 **9 캐릭터 · 18장**이 됐다 — 금과 같은 자리(`Resources/aing_rainbow-<표정>.png`).
        // 0.3.66(폰 1.0.14, 2026-10-26)에 케이크 아잉이 둘(딸기 · 초코 — 생일 선물 전용)이 들어와 **11 캐릭터 · 22장**이 됐다 — 같은 자리
        // (`Resources/aing_cake_<맛>-<표정>.png`, 생성기 `scripts/make-cake-aing.swift` 가 맥 · 폰 사본을 바이트 그대로 굽는다).
        // 폰 1.0.17(맥 0.3.74 먼저)에 이슬 아잉이('술 한잔' 선물 전용)가 들어와 **12 캐릭터 · 24장**이 됐다 — 같은 자리
        // (`Resources/aing_isul-<표정>.png`, 생성기 `scripts/make-isul-aing.swift` 는 맥 사본만 굽고 폰 사본은 그 파일을 바이트 그대로 복사했다).
        // 폰 1.0.18 에 빼빼로 · 흑우 · 루비 · 개발이 들어와 16, 폰 1.0.19 에 지역 아잉이 둘(부산 · 서울) · 산타가 들어와 **19 캐릭터 · 38장**.
        // 폰 1.0.24 에 순록 아잉이(크리스마스 근무 미션 보상 — 맥 0.4.0)가 들어와 **20 캐릭터 · 40장**.
        #expect(AingCharacterArt.knownIDs.count == 20, "폰 초상 명단이 20 캐릭터가 아니다(1.0.24 — 순록): \(AingCharacterArt.knownIDs)")
        #expect(AingCharacterArt.knownIDs.contains("aing_isul"),
                "이슬 아잉이(폰 1.0.17)가 폰 초상 명단에 없다 — 폰이 능력 번호 5 를 못 말해 술 선물을 못 받고, 이슬 착용자는 아잉으로 선다")
        #expect(AingCharacterArt.knownIDs.contains("aing_cake_strawberry") && AingCharacterArt.knownIDs.contains("aing_cake_choco"),
                "케이크 아잉이(0.3.66)가 폰 초상 명단에 없다 — 폰이 능력 번호 4 를 못 말해 생일 선물을 못 받고, 케이크 착용자는 아잉으로 선다")
        #expect(AingCharacterArt.knownIDs.contains("robot"), "로봇(0.3.43)이 폰 초상 명단에 없다 — 맥에만 있는 캐릭터는 폰에서 이니셜로 선다")
        #expect(AingCharacterArt.knownIDs.contains("aing_gold"), "황금 아잉이(0.3.54)가 폰 초상 명단에 없다 — 폰이 뽑기를 못 보고 금 착용자는 아잉으로 선다")
        #expect(AingCharacterArt.knownIDs.contains("aing_rainbow"), "무지개 아잉이(0.3.59)가 폰 초상 명단에 없다 — 폰이 상점 능력 번호 3 을 못 말해 무지개를 아예 못 받고, 무지개 착용자는 아잉으로 선다")
        #expect(AingCharacterArt.Expression.allCases.count == 2, "표정이 둘(neutral·negative)이 아니다")
        var comparedWithMac = 0
        for id in AingCharacterArt.knownIDs {
            for expression in AingCharacterArt.Expression.allCases {
                let url = try #require(AingCharacterArt.portraitURL(id: id, expression: expression), "\(id)-\(expression) 초상이 번들에 없다")
                let image = try #require(AingCharacterArt.portraitImage(id: id, expression: expression), "\(id)-\(expression) 디코드 실패")
                #expect(image.width == AingCharacterArt.portraitPixelSize && image.height == AingCharacterArt.portraitPixelSize)
                #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipLast && image.alphaInfo != .noneSkipFirst, "\(id) 알파 없음")
                // 내장 캐릭터(아잉 · 황금 아잉이)는 맥 `Resources/<id>-<표정>.png`, 스프라이트는 `Characters/<id>/portrait-<표정>.png`.
                let builtIn = CharacterCatalog.builtIns.contains { $0.id == id }
                let mac = builtIn
                    ? Self.root.appendingPathComponent("Sources/check/Resources/\(id)-\(expression.rawValue).png")
                    : Self.root.appendingPathComponent("Sources/check/Characters/\(id)/portrait-\(expression.rawValue).png")
                // 무손실 재압축(PNG optimize)이라 파일 바이트가 아니라 **픽셀**을 대조한다 — 실측(2026-10-06): 로봇 2장만
                // 바이트까지 같고 나머지 12장은 사본이 재압축돼 바이트가 다르다. 그래서 기준은 픽셀이다(이름도 그렇게 말한다).
                // 빼빼로만 예외(폰 1.0.18): 폰 초상은 상자에 '빼빼로' 글자가 없는 판(상표 대비 — `pepero-aing/art-alt`)이라 맥 원본과 **달라야** 한다.
                // 크기 · 알파는 위에서 같이 잰다. 같아지면 상표 글자 판이 폰에 실린 것이다.
                if id == CharacterCatalog.peperoAingID {
                    #expect(try Self.pixels(url) != Self.pixels(mac), "\(id)-\(expression) 이 맥 원본(상자에 '빼빼로' 글자)과 같다 — 폰은 글자 없는 판이어야 한다")
                    continue
                }
                #expect(try Self.pixels(url) == Self.pixels(mac), "\(id)-\(expression) 이 맥 원본 그림과 다르다")
                comparedWithMac += 1
            }
        }
        #expect(comparedWithMac == 38, "맥 원본과 대조한 초상이 38장(20 캐릭터 × 2 − 빼빼로 2)이 아니다: \(comparedWithMac)장")
    }

    @Test("초상 id 목록은 앱 캐릭터 카드(MeCharacterCards)와 같고, 착용값 접기도 같다")
    func portraitIDsMatchAppCatalog() {
        #expect(AingCharacterArt.knownIDs == MeCharacterCards.knownIDs)
        for raw in [nil, "", "  ", "fox", " fox ", "ghost", "unknown-new", "aing", "FOX", "aing_gold", "AING_GOLD",
                    "aing_cake_strawberry", "aing_cake_choco", "AING_CAKE_CHOCO", "aing-cake-choco",
                    "aing_isul", " aing_isul ", "AING_ISUL", "aing-isul"] as [String?] {
            #expect(AingCharacterArt.resolvedID(raw) == MeCharacterCards.equippedID(fromServer: raw), "\(String(describing: raw))")
        }
    }

    @Test("앱 그림: 루비 원본 327px + 48/96px 축소본 · 무대용 고해상 초상 5장(420px) · 플래피 아잉 옆모습")
    func appArtIsBundled() throws {
        for name in MobileArtNames.all {
            let url = try #require(MobileArtNames.url(name), "\(name) 이 앱 번들에 없다")
            let image = try #require(Self.image(url))
            #expect(image.alphaInfo != .none, "\(name) 알파 없음")
            switch name {
            case "ruby": #expect(image.width == 327)
            case "ruby-48": #expect(image.width == 48)
            case "ruby-96": #expect(image.width == 96)
            case MobileArtNames.flappyAing: #expect(image.width == 192)
            default: #expect(image.width == 420 && image.height == 420, "\(name) 무대 그림 크기")
            }
        }
        let original = try Self.pixels(Self.root.appendingPathComponent("Sources/check/Resources/ruby.png"))
        let bundled = try Self.pixels(try #require(MobileArtNames.url("ruby")))
        #expect(original == bundled, "루비가 맥 ruby.png 와 다르다")
    }

    @Test("루비 그림 고르기: 픽셀 48 이하 48px · 96 이하 96px · 그 위 원본")
    func rubyAssetChoice() {
        #expect(RubyGlyph.assetName(pointSize: 14, displayScale: 3) == "ruby-48")
        #expect(RubyGlyph.assetName(pointSize: 17, displayScale: 3) == "ruby-96")
        #expect(RubyGlyph.assetName(pointSize: 24, displayScale: 2) == "ruby-48")
        #expect(RubyGlyph.assetName(pointSize: 24, displayScale: 3) == "ruby-96")
        #expect(RubyGlyph.assetName(pointSize: 40, displayScale: 3) == "ruby")
        #expect(RubyGlyph.assetName(pointSize: 17, displayScale: 0) == "ruby-48", "배율 0 은 1 로")
    }

    @Test("가격: 잔량이 모자랄 때만 흐림 · 잔량 모름은 모자라지 않다")
    func rubyPriceRule() {
        #expect(RubyPriceRule.isShort(price: 80, balance: 47))
        #expect(!RubyPriceRule.isShort(price: 30, balance: 47))
        #expect(!RubyPriceRule.isShort(price: 47, balance: 47), "같으면 살 수 있다")
        #expect(!RubyPriceRule.isShort(price: 80, balance: nil), "모르면 막지 않는다")
        #expect(RubyPriceRule.accessibilityText(price: 80, isShort: true) == "루비 80개, 모자라요")
    }

    @Test("기분 = 근무 상태: 표정·링 · 스냅샷 상태에서 · 무대 그림은 웃는 얼굴이 192px 를 넘을 때만")
    func characterMood() {
        #expect(CharacterMood.working.expression == .neutral && CharacterMood.working.ring == .working)
        #expect(CharacterMood.lost.expression == .neutral && CharacterMood.lost.ring == .pending)
        #expect(CharacterMood.off.expression == .negative && CharacterMood.off.ring == .off)
        #expect(CharacterMood.plain.expression == .neutral && CharacterMood.plain.ring == nil)
        #expect(CharacterMood(WidgetSnapshot.WorkState.working) == .working)
        #expect(CharacterMood(WidgetSnapshot.WorkState.disconnected) == .lost)
        #expect(CharacterMood(WidgetSnapshot.WorkState.off) == .off)
        #expect(CharacterMood.ringWidth(diameter: 25) == 2 && CharacterMood.ringWidth(diameter: 140) == 6)

        #expect(CharacterArtChoice.choose(id: "fox", expression: .neutral, pointSize: 52, displayScale: 3) == .portrait)
        #expect(CharacterArtChoice.choose(id: "fox", expression: .neutral, pointSize: 68, displayScale: 3) == .stage)
        #expect(CharacterArtChoice.choose(id: "fox", expression: .negative, pointSize: 140, displayScale: 3) == .portrait, "시무룩은 원본뿐")
        #expect(CharacterArtChoice.choose(id: "aing", expression: .neutral, pointSize: 140, displayScale: 3) == .portrait, "아잉은 192px 뿐")
        #expect(CharacterArtChoice.choose(id: "aing_gold", expression: .neutral, pointSize: 140, displayScale: 3) == .portrait,
                "황금 아잉이도 192px 뿐(무대 고해상 그림이 없다 — 없는 파일을 고르면 그림이 빈다)")
        #expect(CharacterArtChoice.choose(id: "mystery", expression: .neutral, pointSize: 140, displayScale: 3) == .portrait, "모르는 id 는 아잉")
    }

    // MARK: 잔디

    @Test("잔디 단계는 나 탭(맥 ContributionGridView)과 같은 사다리")
    func contributionLevelsMatchMe() {
        for denominator in [0, 1, 4, 28_800, TokenDailyGrid.fullDayTokens] {
            for value in [-5, 0, 1, 7_200, 7_201, 14_400, 21_600, 28_800, 99_999, 12_500_000, 50_000_000, 80_000_000] {
                #expect(ContributionLevels.level(value: value, denominator: denominator) == MeText.gridLevel(value: value, denominator: denominator),
                        "\(value)/\(denominator)")
            }
        }
        #expect((0...5).map(ContributionLevels.opacity(level:)) == [0, 0.30, 0.55, 0.78, 1, 1])
    }

    @Test("잔디 칸: 원값 → 단계 · 미래 칸 nil · 빈 격자는 13주 × 7 의 0 · 활동 여부")
    func contributionGridData() {
        let values = [[0, 28_800, 7_200], [3_600]]
        // weekStart 는 **필수 인자**다(0.3.31) — 기본값을 주면 어느 호출부가 빠뜨려도 컴파일이 통과하고 상세 화면이 조용히 '1월 1일'을 말한다.
        let data = ContributionGridData(weeks: 2, values: values, weekStart: Date(timeIntervalSince1970: 0), denominator: 28_800) { week, weekday in week == 1 && weekday >= 1 }
        #expect(data.level(week: 0, weekday: 0) == 0)
        #expect(data.level(week: 0, weekday: 1) == 4)
        #expect(data.level(week: 0, weekday: 2) == 1)
        #expect(data.level(week: 0, weekday: 6) == 0, "값 없는 칸은 0")
        #expect(data.level(week: 1, weekday: 0) == 1)
        #expect(data.level(week: 1, weekday: 1) == nil, "미래")
        #expect(data.hasActivity)
        let blank = ContributionGridData.blank()
        // 13 = 이번 주 + 지난 12주(코어 WorkDailyGrid.defaultWeeks) — 달라지면 불러오는 중 격자 폭이 한 칸 튄다.
        #expect(blank.weeks == 13 && blank.levels.count == 13 && blank.levels.allSatisfy { $0 == Array(repeating: 0, count: 7) })
        #expect(!blank.hasActivity)
    }

    @Test("잔디 문구: 기록 없음은 격자 + 한 줄(섹션을 접지 않는다) · 불러오는 중 · 실패")
    func contributionGridCaptions() {
        #expect(ContributionGridPhase.ready.caption(hasActivity: true) == nil)
        #expect(ContributionGridPhase.ready.caption(hasActivity: false) == "최근 12주 기록이 없어요")
        #expect(ContributionGridPhase.loading.caption(hasActivity: false) == MobileLoadText.retrying)
        #expect(ContributionGridPhase.failed.caption(hasActivity: true) == ContributionGridText.failed)
    }

    @Test("잔디 칸 크기: 폭에 12열이 딱 맞고 · 상한 · 나 탭 카드 폭(329pt)에서 두 격자가 나란히 · 좁거나 접근성 글자면 위아래")
    func contributionGridLayout() {
        let half = (329 - ContributionGridLayout.pairSpacing) / 2
        let cell = ContributionGridLayout.cellSize(width: half, columns: 12)
        #expect(cell > 10 && cell < 11, "폰 393pt 카드 안 반 폭의 칸 \(cell)")
        let size = ContributionGridLayout.gridSize(cell: cell, columns: 12)
        #expect(abs(size.width - half) < 0.001, "칸 × 12 + 틈 × 11 = 폭")
        #expect(abs(size.height - (cell * 7 + ContributionGridLayout.spacing * 6)) < 0.001)
        #expect(ContributionGridLayout.cellSize(width: 1_000, columns: 12) == ContributionGridLayout.maximumCell)
        #expect(ContributionGridLayout.cellSize(width: 0, columns: 12) == 0)
        #expect(ContributionGridLayout.cellSize(width: 10, columns: 12) == 0, "음수가 되지 않는다")
        #expect(ContributionGridLayout.pairSideBySide(width: 329, isAccessibilitySize: false))
        #expect(!ContributionGridLayout.pairSideBySide(width: 329, isAccessibilitySize: true))
        #expect(!ContributionGridLayout.pairSideBySide(width: 200, isAccessibilitySize: false), "좁으면 쌓는다")
        // 두 격자(나란히) 높이는 폰 첫 화면에서 무대 카드 아래에 들어갈 만큼 작다(칸 약 10.8pt × 7 + 틈 6).
        #expect(size.height < 100)
    }

    // MARK: 버튼 · 막대

    @Test("버튼 3단 높이 50/44/30(새 디자인 C03) · 누름 영역은 늘 44 이상 · 막대 비율 자르기")
    func buttonMetricsAndProgress() {
        #expect(AingButtonMetrics.Size.allCases.map(\.height) == [50, 44, 30])
        for size in AingButtonMetrics.Size.allCases {
            #expect(AingButtonMetrics.targetHeight(for: size) >= 44)
        }
        #expect(ProgressBarRule.clamped(-1) == 0 && ProgressBarRule.clamped(0.62) == 0.62 && ProgressBarRule.clamped(3) == 1)
        #expect(ProgressBarRule.clamped(.nan) == 0 && ProgressBarRule.clamped(.infinity) == 0)
    }

    // MARK: 소스 계약(주석을 걷어내고 본다)

    @Test("진홍 마름모(SF diamond.fill)와 진홍 루비 색 토큰이 폰 소스에서 사라졌다 · 루비는 RubyIcon 계열로만")
    func noCrimsonDiamond() throws {
        let diamonds = try IntegrationContractTests.files(containing: ["\"diamond.fill\"", "MobileTheme.ruby", "MobileThemePalette.ruby"], under: "Sources/CheckMobileKit")
        #expect(diamonds.isEmpty, "진홍 마름모·루비 색이 남았다: \(diamonds)")
        let widget = try IntegrationContractTests.files(containing: ["\"diamond.fill\""], under: "Sources/CheckWidgetsKit")
        #expect(widget.isEmpty)
        let gems = try IntegrationContractTests.files(containing: ["RubyIcon("], under: "Sources/CheckMobileKit")
        #expect(gems.contains("Sources/CheckMobileKit/Components/RubyComponents.swift"), "대조: 보석 부품을 못 찾았다")
    }

    @Test("탭 막대 숨김은 공용 수단 하나(`hidesTabBar(for:)`)가 정의한다 · 숨기는 화면 목록 아홉")
    func tabBarPolicy() throws {
        // reversiMatch 는 아잉 뒤집기(1.0.17)에 늘었다 — 한 수 30초 몰입 화면이라 탭을 잘못 눌러 나가면 자동 착수가 쌓인다(3번이면 진다).
        // rummyMatch 는 아잉 큐브(1.0.16)에 늘었다 — 끌기가 화면 아래 받침대에서 시작해 탭 막대와 겹친다.
        // grassDetail 은 0.3.31 에 늘었다 — 잔디 상세는 **자체 하단 값 막대**를 가져 탭 막대와 둘이 쌓이면 엄지 사정권이 좁아진다.
        // tetrisMatch 는 1:1 테트리스(1.0.11)에 늘었다 — 체스보다 까닭이 세다: 판 시간이 단조 시계로 흐르므로(D10)
        // 탭을 잘못 눌러 나가면 **안 보이는 채로 조각이 계속 떨어진다**(판돈이 걸린 판이다). 갈래만 더하고
        // 호출을 잊으면 목록만 늘고 화면은 그대로이므로, 아래 소스 계약이 그 호출 자리까지 되묻는다.
        // chessMatch 는 폰 체스(1.0.5)에 늘었다 — 오목 대국과 같은 몰입 화면이고, 그 갈래가 없으면 체스 대국 화면이
        // 탭 막대를 **숨길 수단이 없다**(직접 `toolbar(.hidden, for: .tabBar)` 를 쓰는 길은 게임 폴더 계약이 막는다).
        #expect(Set(TabBarPolicy.Screen.allCases.map { $0.rawValue })
                == ["conversation", "gomokuMatch", "chessMatch", "tetrisMatch", "rummyMatch", "reversiMatch", "alkkagiMatch", "mahjongMatch", "shop", "miniGamePlay",
                   "grassDetail", "yutMatch", "tugMatch"])  // yut · tugMatch 는 윷 · 줄다리기 새 화면(72a047cf5)에 늘었다
        let chrome = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/SheetChrome.swift")
        // d7701ab 부터 숨김은 정책 표(`TabBarPolicy.hidesTabBar(on:)`)를 거쳐 `.hidden`/`.automatic` 중 하나를 고른다 — 리터럴
        // `toolbar(.hidden, for: .tabBar)` 는 주석에만 남아 이 대조가 주석을 걷어낸 소스에서 늘 빨갰다(1.0.6 이후).
        // ★ 목록에 든 게임 화면은 **실제로 부르는 자리**가 있어야 한다(chessMatch 가 선언만 돼 있던 동안
        //   체스 대국의 [기권]이 탭 막대 뒤에 가렸다 — 이 파일 머리말의 그 사고다).
        let tetrisMatchView = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesTetrisDuelMatch.swift")
        #expect(tetrisMatchView.contains(".hidesTabBar(for: .tetrisMatch)"),
                "1:1 테트리스 판이 탭 막대 숨김을 부르지 않는다 — 갈래만 늘었다")
        let rummyMatchView = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesRummyMatch.swift")
        #expect(rummyMatchView.contains(".hidesTabBar(for: .rummyMatch)"),
                "아잉 큐브 판이 탭 막대 숨김을 부르지 않는다 — 갈래만 늘었다")
        let reversiMatchView = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesReversiMatch.swift")
        #expect(reversiMatchView.contains(".hidesTabBar(for: .reversiMatch)"),
                "아잉 뒤집기 판이 탭 막대 숨김을 부르지 않는다 — 갈래만 늘었다")
        #expect(chrome.contains("func hidesTabBar(for screen: TabBarPolicy.Screen)")
                && chrome.contains("toolbar(TabBarPolicy.hidesTabBar(on: screen) ? .hidden : .automatic, for: .tabBar)"))
    }

    @Test("부품 견본은 DEBUG 에서만 컴파일되고 루트는 DEBUG 갈래로만 연다")
    func galleryIsDebugOnly() throws {
        let gallery = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/MobileComponentsGallery.swift")
        let lines = gallery.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        #expect(lines.first == "#if DEBUG && os(iOS)" && lines.last == "#endif")
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift")
        let call = try #require(root.range(of: "MobileComponentsGallery(route:"))
        let before = root[root.startIndex..<call.lowerBound]
        let lastDebug = before.range(of: "#if DEBUG", options: .backwards)?.lowerBound
        let lastEnd = before.range(of: "#endif", options: .backwards)?.lowerBound
        #expect(lastDebug != nil && (lastEnd == nil || lastEnd! < lastDebug!), "견본 호출이 #if DEBUG 안에 있지 않다")
    }

    // MARK: 도우미

    static func image(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// RGBA8 프리멀티플라이드로 그린 픽셀(파일 압축과 무관한 그림 대조).
    static func pixels(_ url: URL) throws -> [UInt8] {
        let image = try #require(image(url), "\(url.lastPathComponent) 디코드 실패")
        let width = image.width, height = image.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return buffer
    }
}
