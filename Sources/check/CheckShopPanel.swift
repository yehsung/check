import AppKit
import SwiftUI
import CheckCore

// MARK: - 상점 패널 (v0.3.17)
//
// 재화는 **루비**다(2026-09-13 사용자 확정). 파는 것은 캐릭터와 울트라 찌르기 둘뿐이고, 가격·보유·잔량은
// 전부 **서버가 말한다** — 이 파일에 가격표가 없는 것이 설계다(클라가 한 벌 더 가지면 가격을 바꾸는 날
// 화면만 옛 숫자를 말한다, `ultraBalanceCap` 주석이 이미 같은 이유를 적어 뒀다).
//
// **진입점은 헤더 카드의 루비 잔량 칩**이다(사용자 확정: "상점 진입 걍 재화 버튼 눌러서 진입으로 하자").
// 오른쪽 레일에 일곱 번째 칸을 더하지 않는 이유는 캐릭터 패널과 같다 — 레일 6칸이 378pt 인데 제일 짧은
// 메인 화면이 381pt 라 여유가 3pt 뿐이고, 한 칸(+60pt)이면 곧바로 **레일이 창 높이를 결정한다**
// (`CheckMenuSideRail` 주석 · `CheckMenuRenderTests.sideRailSetsTheFloorOfTheWindowHeightAndTheFooterFollowsIt` — v0.3.56 에
// 이름이 바뀌었다: [미션] 칸으로 레일이 432pt 가 되며 짧은 화면은 이제 레일이 높이를 정한다).

/// 상점에서 고른 것. **고른 것이지 산 것이 아니다** — 실제 구매는 `WorkTimerStore.confirmShopPurchase()`
/// 하나뿐이고, 이 값은 하단 구매 바가 무엇을 말할지 정한다.
enum ShopSelection: Equatable, Hashable {
    case character(String)
    case ultra
    /// 오목알 스킨(v0.3.81 — 상점 루비 100).
    case omokSkin(OmokStoneSkin)
}

/// 상점 아래 칸의 탭(v0.3.81). 서버에 스킨 상점이 없으면 탭 없이 캐릭터만(예전 모양).
enum ShopTab: Equatable, Hashable, CaseIterable {
    case characters
    case omokSkins
}

/// 루비 아이콘 비트맵. 번들에서 한 번만 읽어 캐시한다.
///
/// ★★ **`Image(nsImage:)` 는 `.interpolation(...)` 을 통째로 무시한다**(2026-09-13 실측 — 같은 그림을
///    `.none`/`.high` 로 구운 PNG 가 바이트까지 같았다). 원본이 327²라 14pt 로 그리면 **23배 축소**다.
///    그래서 반드시 `Image(decorative: CGImage, scale:)` 로 내려 그린다 — `CharacterPortrait` 위의
///    긴 주석이 같은 함정의 실측 근거를 갖고 있다.
@MainActor
enum RubyAsset {
    private static var cached: CGImage??

    /// 루비 CGImage(없으면 nil — 호출부가 SF Symbol 로 접는다).
    static var image: CGImage? {
        if let cached { return cached }
        let url = CheckResources.bundle.url(forResource: "ruby", withExtension: "png")
        let made = url.flatMap { NSImage(contentsOf: $0) }?
            .cgImage(forProposedRect: nil, context: nil, hints: nil)
        cached = .some(made)
        return made
    }

    static func resetCacheForTesting() { cached = nil }

    /// 에셋을 못 읽을 때 대체 기호의 색 — 그림(`ruby.png`)의 자홍에 맞춘다(실측: 불투명 픽셀 평균 237,119,239 · 가장 흔한 칸
    /// 240,96,240). 예전엔 강조색(파랑)이라 그 순간 "루비는 분홍"이 깨졌다(사용자 결정 2026-10-22 "루비 아이콘 통일" · 검토 지적).
    static let fallbackColor = NSColor(srgbRed: 0.93, green: 0.38, blue: 0.93, alpha: 1)

    private static var fallbackCached: CGImage??

    /// 대체 그림 — SF 기호 `diamond.fill` 을 위 분홍으로 **구운** CGImage(한 번만 굽는다). 색이 그림에 박혀 있어 부르는 쪽의
    /// `foregroundStyle` 이 덮지 못한다 — `Image(systemName:)` 은 템플릿이라 뽑기 기계 안내 줄에선 글자색으로 칠해졌다.
    static var fallbackImage: CGImage? {
        if let fallbackCached { return fallbackCached }
        let made = bakeFallback()
        fallbackCached = .some(made)
        return made
    }

    /// 정사각 `pixels` 칸 가운데에 기호를 80% 크기로 그리고(예전 대체 기호의 글자 크기 비율) 그 모양 위에만 분홍을 덮는다(sourceAtop).
    private static func bakeFallback(pixels: Int = 64) -> CGImage? {
        guard let symbol = NSImage(systemSymbolName: "diamond.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: CGFloat(pixels), weight: .bold)),
              symbol.size.width > 0, symbol.size.height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let side = CGFloat(pixels)
        let scale = min(side / symbol.size.width, side / symbol.size.height) * 0.8
        let width = symbol.size.width * scale, height = symbol.size.height * scale
        let rect = NSRect(x: (side - width) / 2, y: (side - height) / 2, width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        symbol.draw(in: rect)
        fallbackColor.setFill()
        rect.fill(using: .sourceAtop)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

/// 루비 아이콘 한 장. 에셋이 없으면 분홍으로 구운 SF Symbol 로 접는다(`RubyAsset.fallbackImage`) — 그림이 통째로 사라지면
/// "루비 3" 이 "3" 이 된다.
struct RubyIcon: View {
    var size: CGFloat = 13
    /// 시험 전용 — 에셋을 못 읽은 경우를 **이 한 장만** 흉내 낸다(전역 깃발이 아니다 — 같은 프로세스의 다른 시험 그림을 건드리지 않게).
    var simulatesMissingAsset = false

    var body: some View {
        if let image = (simulatesMissingAsset ? nil : RubyAsset.image) ?? RubyAsset.fallbackImage {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            // 굽기마저 실패한 경우(기호를 못 찾았다) — 분홍 기호를 그대로. 안쪽 `foregroundStyle` 이라 바깥 색이 못 덮는다.
            Image(systemName: "diamond.fill")
                .font(.system(size: size * 0.8, weight: .bold))
                .foregroundStyle(Color(nsColor: RubyAsset.fallbackColor))
                .frame(width: size, height: size)
        }
    }
}

/// 루비 잔량 캡슐(아이콘 + 숫자). 헤더 진입 버튼과 상점 제목 행이 **같은 모양**을 쓴다 —
/// 누르고 들어온 곳과 도착한 곳이 같은 표식을 달고 있어야 "여기가 그 화면"임이 읽힌다.
struct RubyBalanceChip: View {
    /// **nil = 아직 모름.** 숫자를 만들지 않고 "—" 를 그린다 — 0 은 "모른다"가 아니라 "없다"로 읽힌다.
    let balance: Int?
    var highlighted: Bool = false
    /// 큰 칩(상점 제목 줄의 잔량). 사용자 지적 2026-09-13: "루비 아이콘이랑 숫자가 지금은 너무 작아."
    /// 작은 칩은 **가격표**에 그대로 쓴다 — 잔량과 가격이 같은 크기면 무엇이 내 것인지 안 읽힌다.
    var large: Bool = false

    var body: some View {
        HStack(spacing: large ? 5 : 3) {
            RubyIcon(size: large ? 20 : 13)
            Text(ShopText.balance(balance))
                .font(large ? .system(size: 17, weight: .bold) : .caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.primaryText)
        }
        .padding(.horizontal, large ? 11 : 6)
        .padding(.vertical, large ? 5 : 2)
        // 테두리를 남기는 이유는 미학이 아니라 **검증**이다(UltraBalanceBadge 와 같은 이유):
        // 배경과의 픽셀 델타가 거의 0 이면 칩 소실 회귀를 렌더가 못 잡는다.
        .background(Capsule().fill(CheckTheme.accent.opacity(highlighted ? 0.28 : 0.16)))
        .overlay(Capsule().stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
    }
}

/// 상점 문구(순수 — 값으로 검증한다).
enum ShopText {
    /// 잔량이 아무리 커져도 헤더 칩이 창을 밀지 않게 접는 지점. 정확한 수는 툴팁이 말한다.
    static let balanceMaxNumber = 9_999
    static let balanceOverflow = "9999+"

    /// 잔량 글자. **nil 은 "—"** 다(0 이 아니다 — 실제로 3 을 가진 사용자에게 "0" 이라고 말한 신고가 있었다).
    static func balance(_ value: Int?) -> String {
        guard let value else { return "—" }
        let v = max(0, value)
        return v > balanceMaxNumber ? balanceOverflow : "\(v)"
    }

    static func entryHelp(_ value: Int?) -> String {
        value.map { "루비 \(max(0, $0))개" } ?? "루비 잔량을 아직 못 읽었어요"
    }

    /// 캐릭터 카드 아래 줄. 보유한 것은 가격 대신 사실을 말한다.
    static func cardPrice(owned: Bool, price: Int?) -> String {
        if owned { return "보유" }
        guard let price else { return "—" }
        return "\(max(0, price))"
    }

    /// 울트라 줄 제목. 가격을 모르면 "1개"를 말하지 않는다 — 몇 개를 얼마에 파는지 모르는 채로
    /// 수량만 단정하면 그 줄이 거짓말을 한다.
    static func ultraRowTitle(price: Int?) -> String {
        price == nil ? "울트라 찌르기" : "울트라 찌르기 1개"
    }

    /// 울트라 줄 오른쪽 보조 문구. 잔량을 **모르면 숫자를 만들지 않는다**.
    static func ultraHeld(_ balance: Int?) -> String {
        balance.map { "보유 \(max(0, $0))개" } ?? "보유 —"
    }

    // ── 하단 구매 바 문구(순수 — 값으로 검증한다) ────────────────────────────────────────────

    /// 바의 첫 줄. 아무것도 안 골랐으면 **무엇을 해야 하는지** 말한다(빈칸으로 두면 고장으로 보인다).
    @MainActor
    static func barTitle(selection: ShopSelection?, catalog: CharacterCatalog) -> String {
        switch selection {
        case .character(let id): return catalog.manifest(id: id)?.displayName ?? id
        case .ultra: return "울트라 찌르기 1개"
        case .omokSkin(let skin): return "오목알 스킨 · \(skin.displayName)"
        case nil: return WorkTimerStore.pickSomethingNotice
        }
    }

    /// 하단 바에 [구매하기] 를 세우는가. 생일 선물 전용 잠긴 칸(케이크 아잉이 — v0.3.66)을 눌러 바가 **얻는 길**(`CakeGiftText.lockedHint`)을
    /// 말하는 동안은 세우지 않는다 — 루비로 살 수 없는 것을 말하는 줄 옆에 흐린 [구매하기] 가 서면 "지금은 못 산다(루비가 모자라다)"로
    /// 읽힌다(폰 검토의 흐린 '사기' 단추와 같은 결함). 그 자리는 안내가 두 줄로 쓴다. 그 밖(아무것도 안 고름 · 고름 · 다른 안내)은 그대로다.
    /// (v0.3.74) 술 한잔 선물 전용(이슬 아잉이)의 잠긴 칸도 같다 — 안내가 **어느 선물 종류의** 얻는 길이든(`CharacterGiftKind.allCases`).
    /// 미션 보상 잠긴 칸(개발에 찌든 아잉이 · 순록 아잉이)도 같다 — 판매하지 않는 캐릭터의 얻는 길 옆에 흐린 [구매하기] 가 서면 판매로 읽힌다
    /// (폰은 미션 보상 칸에서 사기 단추를 일부러 없앴다 — `MeStoreCharacters.isMissionLocked`).
    static func barShowsBuyButton(selection: ShopSelection?, notice: String?) -> Bool {
        !(selection == nil && (isGiftLockedHint(notice) || isMissionLockedHint(notice)))
    }

    /// 이 안내가 미션 보상 잠긴 칸의 얻는 길인가(개발 아잉이 · 순록 아잉이 기간 중 · 끝난 뒤 — `CharacterCatalog.missionRewardLockedHints`).
    static func isMissionLockedHint(_ notice: String?) -> Bool {
        guard let notice else { return false }
        return CharacterCatalog.missionRewardLockedHints.contains(notice)
    }

    /// 이 안내가 선물 전용 잠긴 칸의 얻는 길인가(생일 · 술 한잔 — 종류의 문구 묶음 그대로).
    static func isGiftLockedHint(_ notice: String?) -> Bool {
        guard let notice else { return false }
        return CharacterGiftKind.allCases.contains { $0.copy.lockedHint == notice }
    }

    /// 바의 둘째 줄. **언제나 문자열을 돌려준다**(빈 문자열이어도) — 높이를 상태에 안 맡긴다.
    ///
    /// 우선순위: 방금 일어난 일(`notice`) > 모자란 양 > 침묵.
    /// 안내가 모자람보다 앞서는 이유: "샀어요!" 직후에도 잔량이 다음 상품에 모자랄 수 있는데,
    /// 그때 "루비 N개 더 필요해요"만 보이면 **방금 산 것이 실패한 것처럼 읽힌다.**
    static func barDetail(notice: String?, selection: ShopSelection?,
                          price: Int?, balance: Int?) -> String {
        if let notice { return notice }
        guard selection != nil, let price, let balance, balance < price else { return " " }
        return WorkTimerStore.shortfallNotice(need: price, have: balance)
    }
}

// MARK: - 상점 격자 높이 예산 (순수 계산 — 결정적 검증 지점)

/// 상점 격자의 표시 높이 예산.
///
/// `CharacterPanelGridBudget` 과 **같은 조립**이고 `chromeOutsideGrid` 하나만 다르다 — 상점은 제목 행
/// 아래에 울트라 구매 줄과 안내 줄이 더 붙기 때문이다. 그 값은 **실측으로 정한다**(아래 주석).
enum ShopPanelGridBudget {
    static let columns = CharacterPanelGridBudget.columns
    static let cardSpacing = CharacterPanelGridBudget.cardSpacing
    /// 카드 고정 높이. 캐릭터 패널(96)보다 **가격 줄 하나만큼** 높다.
    /// 상수로 못 박는 이유는 저쪽과 같다 — 내용에 따라 흔들리면 아래 예산이 거짓이 된다.
    static let cardHeight: CGFloat = 112

    /// 패널 안에서 격자가 **아닌** 부분의 높이(pt) = 패널 여백 12×2 + 제목 행 + 구분선 + 울트라 구매 줄
    /// + 안내 줄 + 간격들.
    ///
    /// **실측값이다**(ImageRenderer · 콘텐츠 폭 292pt): 카드 3장(1행)과 6장(2행)으로 각각 재어
    /// 패널 높이 − 격자 자연 높이 = **둘 다 199.0pt**. 행 수와 무관하게 같다는 것이 이 상수가 참이라는
    /// 근거다(캐릭터 패널의 101pt 를 같은 방법으로 잰 것과 같은 절차).
    /// 손으로 추정하지 마라 — 틀리면 창이 700pt 상한을 넘어 푸터(로그아웃/앱 종료)가 잘린다.
    /// `V0317ShopTests.shopChromeHeightMatchesMeasurement` 가 이 숫자를 실측과 맞대 못 박는다.
    ///
    /// 캐릭터 패널(101pt)보다 98pt 높은 것이 곧 **큰 잔량 칩 + 소모품 구획(소제목 + 카드)
    /// + 캐릭터 소제목 + 하단 구매 바(38pt)** 의 값이다.
    /// 이력: 바깥 간격 12pt·안내 줄 별도일 때 210pt → 간격 7pt 로 174pt → 2단 구매의 하단 바를 더해 199pt.
    /// (안내 줄을 따로 두지 않고 **구매 바 둘째 줄로 합쳐** 25pt 만 늘었다 — 따로 뒀으면 39pt 였다.)
    /// → v0.3.51 확성기 카드(한 줄 27pt + 간격 4pt)를 소모품 구획에 더해 **230pt**(같은 절차로 3장·6장 둘 다 230.0 실측).
    ///   처음엔 226 이었다 — 가격 칩이 없을 때(정보를 모를 때)만 잰 값이었고, 칩(아이콘 13 + 위아래 2)이 서면 카드가 23 → 27pt 로
    ///   자라 230 이 됐다. 이제 칩 자리를 늘 비워 둬서 칩 유무와 무관하게 230 이다(`V0351MegaphoneMacTests.priceChipKeepsTheChromeConstant`).
    ///   격자 상한은 700 − 216 − 230 − 5 = 249pt 로, 캐릭터 6장(2행 232pt)은 평소 화면에서 여전히 스크롤 없이 다 보인다.
    static let chromeOutsideGrid: CGFloat = 230
    /// 팝오버에서 패널이 아닌 부분(헤더 카드 + 푸터 + 바깥 여백).
    ///
    /// ★ **캐릭터 패널의 194pt 를 그대로 쓰면 안 된다**(처음에 그렇게 했다가 최악 조합이 717pt 로
    ///   상한을 넘었다). 같은 방법으로 상점 기준으로 다시 재면 **216pt** 다 — 팝오버 717pt 에서
    ///   패널(199 + 격자 210)과 목표 편집 행(92)을 뺀 값이다. 두 패널이 갈리는 이유까지는 못 밝혔고,
    ///   그래서 **추정하지 않고 잰 값을 쓴다**(`V0317ShopTests.popoverStaysUnderTheCapInTheWorstCase`
    ///   가 최악 조합을 렌더로 확인한다).
    static let popoverChromeOutsidePanel: CGFloat = 216
    /// [캐릭터 뽑기] 카드(v0.3.54 — 한 줄 27pt + 소모품 구획 간격 4pt)가 크롬에 더하는 높이(pt). **실측값이다**
    /// (`V0354GachaMacTests.gachaCardChromeMatchesMeasurement` — 카드가 선 패널과 안 선 패널의 크롬 차).
    ///
    /// `chromeOutsideGrid`(230)에 섞지 않은 이유: 카드는 서버가 `gacha` 를 줄 때만 선다(옛 서버 · 능력 번호 2 미만이면 숨는다).
    /// 상수에 섞으면 숨은 때 격자가 31pt 손해를 보고, 기존 실측 계약(230)이 카드 유무에 따라 거짓이 된다. 그래서 격자는
    /// 카드가 섰을 때만 이만큼을 **추가 크롬**으로 받아 상한을 깎는다(`CheckShopPanel.grid`) — 팝오버 합은 어느 쪽이든 같다.
    ///
    /// ★ **단, 격자가 받을 수 있을 때만이다.** 상한은 바닥(`minGridHeight` — 카드 한 줄)에서 멈추므로, 큰 배너(새 버전 노트 4줄 149pt ·
    ///   앱 공지 QR 144pt)가 얹힌 화면에선 31pt 가 그대로 팝오버에 더해져 700pt 를 넘었다(리뷰 실측 714 · 711pt — 0.3.23 사고와 같은 꼴).
    ///   격자 바닥을 더 낮추면 같은 자리를 빌리는 뽑기 패널(173)·확성기 작성기(166)가 그 자리보다 커져 또 넘는다. 그래서 그 경우엔
    ///   카드가 **확성기 카드와 한 줄을 나눠 쓴다**(`sharesConsumableRow`) — 줄이 늘지 않으니 크롬도 안 는다(`gachaChrome`).
    static let gachaCardChrome: CGFloat = 31

    /// 뽑기 카드가 확성기 카드와 **한 줄을 나눠 쓰는가** — 격자가 카드의 높이를 받지 못할 때(상한이 바닥에 닿을 때)다.
    /// 경계에서는 따로 선다: `extra + 31 == max − min` 이면 상한이 정확히 바닥이라 카드 높이를 격자가 다 받는다.
    static func sharesConsumableRow(extraChromeHeight: CGFloat) -> Bool {
        extraChromeHeight + gachaCardChrome > maxGridHeight - minGridHeight
    }

    /// 뽑기 카드가 격자 상한에서 가져가는 높이: 따로 한 줄이면 `gachaCardChrome`, 확성기와 나눠 쓰거나 카드가 없으면 0.
    static func gachaChrome(gachaShown: Bool, extraChromeHeight: CGFloat) -> CGFloat {
        guard gachaShown, !sharesConsumableRow(extraChromeHeight: extraChromeHeight) else { return 0 }
        return gachaCardChrome
    }
    static let safetySlack = CharacterPanelGridBudget.safetySlack

    static let maxGridHeight: CGFloat = 700 - popoverChromeOutsidePanel - chromeOutsideGrid - safetySlack
    static let minGridHeight: CGFloat = cardHeight

    static func naturalHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        let rows = CGFloat(rowCount)
        return rows * cardHeight + (rows - 1) * cardSpacing
    }

    static func rowCount(cardCount: Int) -> Int {
        guard cardCount > 0 else { return 0 }
        return (cardCount + columns - 1) / columns
    }

    static func capHeight(extraChromeHeight: CGFloat) -> CGFloat {
        max(minGridHeight, maxGridHeight - extraChromeHeight)
    }
}

// MARK: - 상점 패널

struct CheckShopPanel: View {
    @Bindable var store: WorkTimerStore
    /// 이 빌드가 세울 수 있는 캐릭터 전부. 순서의 주인은 **서버 목록**이고, 서버가 모르는 것은 안 판다.
    var catalog: CharacterCatalog = CheckCharacter3DScene.catalog
    var extraChromeHeight: CGFloat = 0
    /// 스냅샷 전용: 넘치는 격자를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    let onBack: () -> Void

    var body: some View {
        // 간격 7pt — 캐릭터 패널(12)보다 좁다. 이 패널은 줄이 둘 더 붙는데(소모품 카드 · 구획 소제목 둘),
        // 12 로 두면 크롬만 210pt 가 되어 최악 조합(배너 + 목표 편집)에서 창이 700pt 를 넘는다(실측 728pt).
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                Text("상점")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
                // 루비 내역(0.4.4 — 기능 조사 A02)의 문. 잔액 바로 옆이라 '이 숫자가 어떻게 됐나'로 읽힌다.
                Button(action: { store.openRubyLedger() }) {
                    Text("\(RubyLedgerText.entry) ›")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.accent)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .checkTooltip(RubyLedgerText.openHint)
                .accessibilityLabel(RubyLedgerText.openHint)
                // 진입점이 아니게 됐으므로(레일의 [상점] 칸이 문이다) 잔량은 **여기서** 확인한다.
                // 그래서 크게 그린다 — 이 화면에서 제일 먼저 읽어야 할 숫자다.
                // 칩을 눌러도 내역이 열린다(안드로이드 판 13 과 같은 두 문 — 칩 · '루비 내역 ›'). 그림은 그대로.
                Button(action: { store.openRubyLedger() }) {
                    RubyBalanceChip(balance: store.rubyBalance, highlighted: true, large: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .checkTooltip(RubyLedgerText.openHint)
            }
            PanelDivider()
            // ── 구획 ①: 소모품 ────────────────────────────────────────────────────────────
            // 사용자 지적 2026-09-13: "상점에서 울트라 찌르기도 너무 구분이 안되어 있어서 알아보기가
            // 힘들어." 예전에는 캐릭터 카드들과 **같은 평면에 한 줄**로 얹혀 있어 다른 종류의 상품이라는
            // 것이 안 읽혔다. 소제목 + 자기 배경을 가진 카드로 감싸 갈라 놓는다.
            VStack(alignment: .leading, spacing: 4) {
                sectionHeader("소모품")
                ultraCard
                // 캐릭터 뽑기(v0.3.54). 서버가 `gacha` 를 안 주면(옛 서버 · 능력 번호 2 미만) 카드째 숨는다 —
                // 섰을 때 더해지는 높이(`ShopPanelGridBudget.gachaCardChrome`)만큼 격자 상한이 깎인다(`grid`).
                // 큰 배너가 얹혀 격자가 그 높이를 못 받으면 확성기 카드와 한 줄을 나눠 쓴다(`sharesConsumableRow` — 팝오버 700pt).
                if store.isGachaAvailable && ShopPanelGridBudget.sharesConsumableRow(extraChromeHeight: extraChromeHeight) {
                    HStack(spacing: 4) {
                        megaphoneCard(compact: true)
                        gachaCard(compact: true)
                    }
                } else {
                    megaphoneCard(compact: false)
                    if store.isGachaAvailable {
                        gachaCard(compact: false)
                    }
                }
            }
            // 확성기 작성기(v0.3.51)는 캐릭터 구획과 구매 바 **자리를 빌려** 선다 — 높이가 그 자리의 최소보다 작아서
            // 팝오버 예산(`ShopPanelGridBudget`)에 새 항목을 만들지 않는다(`MegaphoneComposer.height` 주석).
            // 뽑기 패널(v0.3.54)도 같은 자리를 같은 규약으로 빌린다(`CheckGachaPanel.height`). 둘은 서로 배타다.
            if store.megaphone.isComposerOpen {
                MegaphoneComposer(store: store)
            } else if store.isGachaPanelOpen && store.isGachaAvailable {
                CheckGachaPanel(store: store, catalog: catalog)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    // v0.3.81: [캐릭터 | 오목알] 탭 — 같은 자리 · 같은 높이 예산(격자 상자)을 나눠 쓴다. 서버에 스킨 상점이 없으면 예전 소제목.
                    if store.omokSkinsUnavailable {
                        sectionHeader("캐릭터")
                        grid
                    } else {
                        ShopTabHeader(selection: store.shopTab) { tab in
                            if store.shopTab != tab { store.shopTab = tab; store.shopSelection = nil; store.shopNotice = nil }
                        }
                        if store.shopTab == .omokSkins { omokSkinGrid } else { grid }
                    }
                }
                purchaseBar
            }
        }
        .padding(12)
        .pagePanelStyle()
    }

    // MARK: 하단 구매 바 — **실제 구매로 가는 유일한 문**

    /// ★ **높이가 상태와 무관하게 고정이다.** 고른 것이 있든 없든, 안내가 있든 없든 같은 자리를
    ///   차지한다 — 상태마다 높이가 달라지면 `chromeOutsideGrid` 예산이 거짓이 되고, 그 순간 창이
    ///   700pt 상한을 넘는 조합이 생긴다(안내 줄을 "비어도 자리 유지"로 둔 것과 같은 이유).
    ///
    /// 예전의 별도 안내 줄을 **여기로 합쳤다**. 둘 다 "지금 무슨 일이 일어나는가"를 말하는 자리라
    /// 합치면 높이가 한 번만 든다.
    @ViewBuilder
    private var purchaseBar: some View {
        let selection = store.shopSelection
        let price = store.shopSelectionPrice
        let busy = store.purchasingID != nil
        HStack(spacing: 8) {
            if ShopText.barShowsBuyButton(selection: selection, notice: store.shopNotice) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ShopText.barTitle(selection: selection, catalog: catalog))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selection == nil ? CheckTheme.secondaryText : CheckTheme.primaryText)
                        .lineLimit(1)
                    // 둘째 줄은 **언제나 그려진다**(빈 문자열이어도) — 높이를 상태에 안 맡긴다.
                    Text(ShopText.barDetail(notice: store.shopNotice, selection: selection,
                                            price: price, balance: store.rubyBalance))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let price {
                    RubyBalanceChip(balance: price)
                }
                BuyButton(title: busy ? "…" : "구매하기",
                          enabled: store.canConfirmShopPurchase) {
                    store.confirmShopPurchase()
                }
            } else {
                // 선물 전용 잠긴 칸을 눌렀다(v0.3.66 생일 · v0.3.74 술 한잔) — 살 수 없으므로 [구매하기] · 값을 세우지 않고, 얻는 길만 두 줄로 말한다
                // (한 줄이면 "루비나 뽑기로…" 에서 잘린다). 두 줄 caption2 는 바의 고정 높이 안에 든다 — 높이는 그대로다.
                // 글자는 스토어가 고른 그 종류의 안내다(`selectShopItem` → `WorkTimerStore.giftCopy(for:)`). 미션 보상 잠긴 칸(개발 · 순록)도 이 자리다
                // (안내 = `CharacterCatalog.missionRewardLockedHint` — 순록은 날짜로 갈린다).
                Image(systemName: "lock.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                Text(store.shopNotice ?? CharacterGiftCopy.birthday.lockedHint)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.purchaseBarHeight)
        .padding(.horizontal, 10)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.trackFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selection == nil ? CheckTheme.border : CheckTheme.accent,
                                      lineWidth: selection == nil ? 1 : 2)
                }
        }
    }

    /// 구매 바의 고정 높이(pt). 상수로 못 박는다 — 내용에 따라 흔들리면 예산 계산이 거짓이 된다.
    static let purchaseBarHeight: CGFloat = 38

    /// 구획 소제목. 높이가 상태와 무관하게 고정이어야 예산이 참이다(둘 다 언제나 그려진다).
    @ViewBuilder
    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(CheckTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 소모품 — 울트라 구매 카드

    /// 캐릭터 격자와 **다른 물건**임을 배경으로 말한다. 격자 카드는 `trackFill` 평면인데 이쪽은
    /// accent 틴트 + accent 테두리라, 색을 못 보는 화면에서도 소제목("소모품")이 한 번 더 말한다.
    @ViewBuilder
    private var ultraCard: some View {
        // ★ [사기] 버튼이 여기 있었는데 **없앴다.** 상품 종류마다 구매 방법이 다르면 그게 곧 실수의
        //   자리다 — 울트라도 캐릭터와 똑같이 "누르면 고르기 → 하단 바에서 구매하기"를 지난다.
        let picked = store.shopSelection == .ultra
        Button {
            store.selectShopItem(.ultra)
        } label: {
            ultraRow
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(CheckTheme.accent.opacity(picked ? 0.22 : 0.10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(CheckTheme.accent.opacity(picked ? 1.0 : 0.35),
                                              lineWidth: picked ? 2 : 1)
                        }
                }
                .overlay(alignment: .topTrailing) {
                    if picked { pickedBadge.padding(4) }
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil)
        .accessibilityLabel("울트라 찌르기 고르기")
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    /// 고른 것에 얹는 배지. 캐릭터 선택 패널의 체크 배지와 **같은 문법**이다(오버레이라 크기에 영향 0).
    private var pickedBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 18, height: 18)
            .background(Circle().fill(CheckTheme.accent))
    }

    @ViewBuilder
    private var ultraRow: some View {
        let price = store.ultraPrice
        let busy = store.purchasingID == WorkTimerStore.ultraPurchaseID
        // 가격을 모르면 **살 수 없다**(값을 지어내지 않는다). 잔량 부족도 같은 이유로 서버가 최종 판정이고,
        // 여기 비활성화는 헛왕복을 줄이는 장치다.
        let affordable = (store.rubyBalance).flatMap { have in price.map { have >= $0 } } ?? false
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(ShopText.ultraRowTitle(price: price))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Text(ShopText.ultraHeld(store.ultraBalance))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if let price {
                RubyBalanceChip(balance: price)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 소모품 — 확성기 카드 (v0.3.51)

    /// 카드 부제(2026-10-30 — 받는 쪽은 화면 위 배너로 본다). 한 줄 카드라 짧게 둔다.
    static let megaphoneCardSubtitle = "모두의 화면에 크게 떠요"

    /// 📢 확성기 · 루비 N. **한 줄짜리**다(울트라 카드보다 낮다) — 이 줄만큼 크롬이 늘고(`chromeOutsideGrid` 실측) 격자 상한이
    /// 그만큼 줄어드는데, 두 줄 카드면 캐릭터 6장(2행)이 평소 화면에서도 스크롤로 밀린다.
    /// 누르면 작성기를 열고 닫는다(사지 않는다 — 실제 전송은 작성기의 2단 확인 하나뿐이다).
    /// `compact` 면 뽑기 카드와 한 줄을 나눠 쓰는 반쪽이다 — 부제(`megaphoneCardSubtitle`)를 빼고 높이는 그대로다.
    @ViewBuilder
    private func megaphoneCard(compact: Bool) -> some View {
        let open = store.megaphone.isComposerOpen
        let price = store.megaphone.price
        Button {
            store.toggleMegaphoneComposer()
        } label: {
            HStack(spacing: compact ? 4 : 6) {
                Text(MegaphoneText.badgeTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                if !compact {
                    // 2026-10-30: 받는 쪽은 메시지 대신 화면 위 배너로 본다(계약 C4 — "앱 사용자 모두의 화면 위에 크게 떠요" 결, 한 줄에 맞춰 줄였다).
                    Text(Self.megaphoneCardSubtitle)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: compact ? 2 : 6)
                // 값은 서버가 말한다(`megaphone_info` — 상점을 여는 순간 미리 읽는다: `prefetchMegaphoneInfo`).
                // 모르면 숫자를 지어내지 않되 **칩 자리는 비워 둔다**(.hidden) — 칩(아이콘 13 + 위아래 2)이 글자 줄보다 4pt 높아서,
                // 값이 도착하는 순간 카드가 자라면 크롬이 갈리고(226 → 230 실측) 격자 상한(`chromeOutsideGrid`)이 거짓이 된다.
                // 반쪽 카드에선 칩이 접혀 두 줄이 되면 줄이 자란다(실측 +13pt) — 칩은 제 크기를 지킨다.
                Group {
                    if let price {
                        RubyBalanceChip(balance: price)
                    } else {
                        RubyBalanceChip(balance: nil).hidden()
                    }
                }
                .fixedSize()
                Image(systemName: open ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.accent.opacity(open ? 0.22 : 0.10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CheckTheme.accent.opacity(open ? 1.0 : 0.35), lineWidth: open ? 2 : 1)
                    }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil)
        .accessibilityLabel(open ? "확성기 작성 닫기" : (price.map { "확성기 보내기, 루비 \($0)개" } ?? "확성기 보내기"))
        .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: 소모품 — 캐릭터 뽑기 카드 (v0.3.54)

    /// 🎁 캐릭터 뽑기 · 루비 50. 확성기 카드와 **같은 한 줄 문법**이다(칩 자리를 늘 비워 둬서 값 도착 전후 높이가 같다).
    /// 누르면 뽑기 패널을 열고 닫는다(뽑지 않는다 — 실제 뽑기는 패널의 [뽑기 · 50] 하나뿐이다).
    /// `compact` 면 확성기 카드와 한 줄을 나눠 쓰는 반쪽이다 — 부제(확률 공개 · 조각 N개)를 빼고 높이는 그대로다(조각 수는 패널이 말한다).
    @ViewBuilder
    private func gachaCard(compact: Bool) -> some View {
        let open = store.isGachaPanelOpen
        let price = store.gachaInfo?.price
        Button {
            store.toggleGachaPanel()
        } label: {
            HStack(spacing: compact ? 4 : 6) {
                // 반쪽 카드는 폭이 모자라 선물 아이콘을 뺀다(제목 · 값 칩 · 펼침 표시가 다 들어가게).
                if !compact {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.accent)
                }
                Text(GachaText.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(compact ? 0.85 : 1)
                if !compact {
                    Text(GachaPanelText.cardSubtitle(shards: store.gachaShards))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: compact ? 2 : 6)
                Group {
                    if let price {
                        RubyBalanceChip(balance: price)
                    } else {
                        RubyBalanceChip(balance: nil).hidden()
                    }
                }
                .fixedSize()
                Image(systemName: open ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.accent.opacity(open ? 0.22 : 0.10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CheckTheme.accent.opacity(open ? 1.0 : 0.35), lineWidth: open ? 2 : 1)
                    }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil)
        .accessibilityLabel(open ? "캐릭터 뽑기 닫기" : (price.map { "캐릭터 뽑기, 루비 \($0)개" } ?? "캐릭터 뽑기"))
        .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: 격자

    private var rows: [[ShopCharacterRow?]] {
        // 서버 목록이 유일한 출처다. 아직 못 읽었으면 **번들 목록으로 자리만** 그린다(가격 없음) —
        // 빈 화면보다 낫고, 가격을 지어내지도 않는다. 황금 아잉이는 고르기와 같은 규칙으로 거른다(`shopGridRows`).
        let source = store.shopGridRows(catalog: catalog)
        var out: [[ShopCharacterRow?]] = []
        var index = 0
        while index < source.count {
            let slice = source[index..<min(index + ShopPanelGridBudget.columns, source.count)].map { Optional($0) }
            out.append(slice + Array(repeating: nil, count: ShopPanelGridBudget.columns - slice.count))
            index += ShopPanelGridBudget.columns
        }
        return out
    }

    @ViewBuilder
    private var grid: some View {
        let natural = ShopPanelGridBudget.naturalHeight(rowCount: rows.count)
        // 뽑기 카드가 따로 한 줄로 서 있으면 그 줄만큼 격자 상한을 깎는다(`gachaCardChrome` 주석) — 팝오버 700pt 합이 그대로다.
        // 확성기와 한 줄을 나눠 쓰면 줄이 안 늘었으니 깎을 것도 없다(`gachaChrome`).
        let cap = ShopPanelGridBudget.capHeight(
            extraChromeHeight: extraChromeHeight + ShopPanelGridBudget.gachaChrome(gachaShown: store.isGachaAvailable,
                                                                                  extraChromeHeight: extraChromeHeight))
        FeedbackListBox(contentHeight: natural, capHeight: cap,
                        clipsInsteadOfScrolling: clipsOverflowInsteadOfScroll) {
            VStack(spacing: ShopPanelGridBudget.cardSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: ShopPanelGridBudget.cardSpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, entry in
                            if let entry {
                                card(entry)
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .frame(height: ShopPanelGridBudget.cardHeight)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: 오목알 스킨 격자(v0.3.81)

    /// '일반 돌' + 서버가 말한 스킨들(못 읽었으면 번들 스킨을 자리만 — 값 없음). 캐릭터 격자와 같은 상자 · 같은 칸 크기.
    private var omokSkinCells: [OmokSkinCell] {
        let rows = store.omokSkins?.rows ?? OmokStoneSkin.allCases.map { OmokSkinsState.Row(skin: $0) }
        return [OmokSkinCell(skin: nil, row: nil)] + rows.map { OmokSkinCell(skin: $0.skin, row: $0) }
    }

    private var omokSkinGrid: some View {
        let cells = omokSkinCells
        let rowCount = (cells.count + ShopPanelGridBudget.columns - 1) / ShopPanelGridBudget.columns
        let natural = ShopPanelGridBudget.naturalHeight(rowCount: rowCount)
        let cap = ShopPanelGridBudget.capHeight(
            extraChromeHeight: extraChromeHeight + ShopPanelGridBudget.gachaChrome(gachaShown: store.isGachaAvailable,
                                                                                  extraChromeHeight: extraChromeHeight))
        // 탭을 오가도 패널 높이가 안 흔들리게 캐릭터 격자가 차지할 높이만큼은 자리를 지킨다(스킨이 셋으로 줄어 한 줄이 된 뒤 — 대표 11-10
        // "네온 흑백 다이아 이렇게 3개 빼."). 넘치는 쪽은 예전처럼 상한에서 스크롤한다.
        let charactersHeight = min(ShopPanelGridBudget.naturalHeight(rowCount: rows.count), cap)
        return FeedbackListBox(contentHeight: natural, capHeight: cap, clipsInsteadOfScrolling: clipsOverflowInsteadOfScroll) {
            VStack(spacing: ShopPanelGridBudget.cardSpacing) {
                ForEach(0..<rowCount, id: \.self) { r in
                    HStack(spacing: ShopPanelGridBudget.cardSpacing) {
                        ForEach(0..<ShopPanelGridBudget.columns, id: \.self) { c in
                            let index = r * ShopPanelGridBudget.columns + c
                            if index < cells.count {
                                omokSkinCard(cells[index])
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: ShopPanelGridBudget.cardHeight)
                            }
                        }
                    }
                }
            }
        }
        .frame(minHeight: charactersHeight, alignment: .top)
    }

    private func omokSkinCard(_ cell: OmokSkinCell) -> some View {
        let equipped = store.omokSkins.map { $0.equipped == cell.skin } ?? (cell.skin == nil)
        let owned = cell.skin == nil || cell.row?.owned == true
        let picked = cell.skin.map { store.shopSelection == .omokSkin($0) } ?? false
        let busy = cell.skin.map { store.purchasingID == OmokSkinShopText.purchaseID($0) } ?? false
        let line = OmokSkinCardLine.of(owned: owned, equipped: equipped, price: cell.row?.price)
        return Button {
            store.selectOmokSkin(cell.skin)
        } label: {
            VStack(spacing: 4) {
                OmokSkinPreview(skin: cell.skin)
                    .frame(width: 80, height: 56)
                Text(OmokSkinShopText.name(cell.skin))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                switch line {
                case .equipped:
                    HStack(spacing: 2) {
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                        Text(OmokSkinShopText.equippedBadge).font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(CheckTheme.working)
                case .owned:
                    Text(OmokSkinShopText.owned).font(.caption2.weight(.bold)).foregroundStyle(CheckTheme.secondaryText)
                case .price(let price):
                    HStack(spacing: 3) {
                        RubyIcon(size: 10)
                        Text(busy ? "…" : ShopText.cardPrice(owned: false, price: price))
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.primaryText)
                            .lineLimit(1)
                    }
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
                                                 : (equipped ? CheckTheme.working.opacity(0.7) : CheckTheme.border),
                                          lineWidth: picked || equipped ? 2 : 1)
                    }
            }
            .overlay(alignment: .topTrailing) {
                if picked { pickedBadge.padding(4) }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil || store.omokSkinEquipInFlight)
        .checkTooltip(OmokSkinCardLine.tooltip(name: OmokSkinShopText.name(cell.skin), line: line))
        .accessibilityLabel(OmokSkinCardLine.tooltip(name: OmokSkinShopText.name(cell.skin), line: line))
    }

    @ViewBuilder
    private func card(_ entry: ShopCharacterRow) -> some View {
        let owned = entry.owned == true || store.ownedCharacterIDs.contains(entry.id)
        let busy = store.purchasingID == entry.id
        // 루비로 안 파는 캐릭터(황금 아잉이 — v0.3.54 · 무지개 아잉이 — v0.3.59): 가격 대신 "뽑기 또는 조각 20개", 흐리게 하지 않는다
        // (살 수 없는 게 아니라 다른 길로 얻는다). 누르면 뽑기 패널이 열린다(`selectShopItem` 이 가른다). 문구는 금빛 · 무지개빛(희귀 강조) —
        // 서버 표식으로만 뽑기 전용인 캐릭터(희귀 아님)는 금빛 그대로다(v0.3.54 와 같다).
        // 생일 선물 전용(케이크 아잉이 — v0.3.66): 안 가진 사람에겐 **잠긴 칸**이다 — 가격 · 루비 아이콘 대신 자물쇠 + '생일 선물 전용', 흐리게.
        // 누르면 고르지 않고 얻는 길을 말한다(`selectShopItem` → `CakeGiftText.lockedHint`). 가진 사람은 보통 보유 칸이다.
        // 아래 줄의 갈래는 순수 판정 한 곳(`ShopCardLine.of`)이 정한다 — 시험이 같은 함수를 부른다.
        let line = ShopCardLine.of(id: entry.id, owned: owned, rows: store.shopCharacters)
        let gachaOnly = line == .gachaOnly
        let giftLocked = line == .giftLocked
        // 미션 보상 잠긴 칸(v0.3.81 개발에 찌든 아잉이 — 안 가진 사람): 자물쇠 + '미션 보상', 흐리게. 누르면 얻는 길을 말한다.
        let missionLocked = line == .missionLocked
        // 잠긴 칸의 글자는 그 캐릭터를 주는 선물 종류의 묶음(케이크 → 생일 · 이슬 → 술 한잔 — v0.3.74).
        let giftCopy = WorkTimerStore.giftCopy(for: entry.id)
        // 미션 보상 잠긴 칸의 글자도 캐릭터마다(개발 아잉이 '누적 근무 100시간' · 순록 아잉이 '크리스마스 근무 미션').
        let missionCaption = CharacterCatalog.missionRewardLockedCaption(entry.id)
        let missionHint = CharacterCatalog.missionRewardLockedHint(entry.id)
        let affordable = !giftLocked && !missionLocked && (gachaOnly || ((store.rubyBalance).flatMap { have in entry.price.map { have >= $0 } } ?? false))
        let name = catalog.manifest(id: entry.id)?.displayName ?? entry.id
        let picked = store.shopSelection == .character(entry.id)
        Button {
            store.selectShopItem(.character(entry.id))
        } label: {
            VStack(spacing: 4) {
                // 카드 그림은 캐릭터 선택 패널과 **같은 것**을 쓴다(아틀라스 frontIdle 셀을 알파로 조인 전신).
                // 두 화면이 같은 캐릭터를 다르게 그리면 "이게 그거 맞나"를 묻게 된다.
                CharacterPortrait(characterID: entry.id,
                                  isPixelArt: catalog.manifest(id: entry.id)?.pixelArt == true)
                    .frame(width: 80, height: 56)
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if missionLocked {
                    ShopMissionLockedCaption(caption: missionCaption)
                } else if giftLocked {
                    ShopGiftLockedCaption(copy: giftCopy)
                } else if gachaOnly {
                    // 두 줄까지 — "뽑기 또는 / 조각 20개". 카드 높이(112)는 그대로다(초상 56 + 이름 + 두 줄이 그 안에 든다).
                    // 문구는 코어 한 벌(`GachaText.gachaOnlyPrice` — 확률표 금 줄 · 폰과 같은 글자): "뽑기 또는 조각 20개", 교환값을 모르면
                    // "뽑기 전용". 숫자는 서버 `shard_costs` 다. 가진 것은 다른 카드처럼 "보유".
                    // 조각 교환 전용(흑우 — v0.3.78)은 "조각 20개로 교환"(뽑기에는 안 나온다).
                    Text(owned ? GachaText.owned
                         : CharacterCatalog.isShardOnlyBuiltIn(entry.id) ? GachaText.shardOnlyPrice(shardCost: store.gachaShardCost(of: entry.id))
                         : GachaText.gachaOnlyPrice(shardCost: store.gachaShardCost(of: entry.id)))
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(owned ? AnyShapeStyle(CheckTheme.secondaryText)
                                               : (GachaPalette.rare(CharacterManifest.Finish(characterID: entry.id))
                                                  ?? AnyShapeStyle(GachaPalette.gold)))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                } else {
                    HStack(spacing: 3) {
                        if !owned { RubyIcon(size: 10) }
                        Text(busy ? "…" : ShopText.cardPrice(owned: owned, price: entry.price))
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(owned ? CheckTheme.secondaryText : CheckTheme.primaryText)
                            .lineLimit(1)
                    }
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
                                                 : (owned ? CheckTheme.accent.opacity(0.5) : CheckTheme.border),
                                          lineWidth: picked ? 2 : 1)
                    }
            }
            // 살 수 없는 카드는 흐리게. 그래도 **누를 수는 있다** — 골라 보면 하단 바가 얼마가
            // 모자란지 말해 준다(서버로는 안 나간다).
            .opacity(owned || affordable ? 1 : 0.5)
            .overlay(alignment: .topTrailing) {
                if picked { pickedBadge.padding(4) }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        // 구매 중에만 막는다. 보유한 것도 누를 수 있다 — 누르면 "이미 갖고 있어요"라고 말한다
        // (침묵하면 눌러도 아무 일이 없어 고장으로 보인다).
        .disabled(store.purchasingID != nil)
        .checkTooltip(line.tooltip(name: name, owned: owned, gift: giftCopy, acquireHint: GachaText.acquireHint(for: entry.id), missionHint: missionHint))
        .accessibilityLabel(line.accessibilityLabel(name: name, owned: owned, gift: giftCopy, acquireHint: GachaText.acquireHint(for: entry.id),
                                                    missionCaption: missionCaption, missionHint: missionHint))
    }
}

/// 상점 캐릭터 카드 아래 줄의 갈래(순수 — 카드가 이 판정 하나로 그리고, 시험이 같은 함수를 부른다).
enum ShopCardLine: Equatable, Sendable {
    /// 생일 선물 전용 잠긴 칸(안 가진 케이크 아잉이 — v0.3.66): 자물쇠 + `CakeGiftText.lockedCaption`. 가격 · 루비 아이콘이 없다.
    case giftLocked
    /// 뽑기 전용(황금 · 무지개 아잉이 — 서버 표식 포함): "뽑기 또는 조각 20개" / 보유.
    case gachaOnly
    /// 미션 보상 잠긴 칸(v0.3.81 개발에 찌든 아잉이 · 순록 아잉이 — 안 가진 사람): 자물쇠 + '미션 보상'. 서버 행은 판매를 막으려 `gacha_only` 를
    /// 싣지만 뽑기에는 없다 — 그래서 뽑기 갈래보다 **먼저** 가른다(id 로 안다). 글자는 캐릭터마다(`CharacterCatalog.missionRewardLocked…`).
    case missionLocked
    /// 루비 가격 / 보유. 가진 케이크도 여기다(보통 보유 칸).
    case price

    static func of(id: String, owned: Bool, rows: [ShopCharacterRow]) -> ShopCardLine {
        if !owned, CharacterCatalog.isMissionRewardBuiltIn(id) { return .missionLocked }
        if !owned, WorkTimerStore.isGiftOnly(id, rows: rows) { return .giftLocked }
        if WorkTimerStore.isGachaOnly(id, rows: rows) { return .gachaOnly }
        return .price
    }

    /// 말풍선 — 얻는 길을 말한다(잠긴 칸 · 뽑기 전용에 "사기"는 거짓이다). `gift` = 잠긴 칸을 주는 선물 종류의 문구(기본 생일 — 0.3.66).
    /// `acquireHint` = 뽑기 전용 칸의 얻는 길(기본 "뽑기나 조각 교환으로…" · 조각 교환 전용 흑우는 "조각 교환으로만…" — `GachaText.acquireHint(for:)`).
    /// `missionHint` = 미션 보상 잠긴 칸의 얻는 길(기본 개발 아잉이 — 순록은 `CharacterCatalog.missionRewardLockedHint(id)`).
    func tooltip(name: String, owned: Bool, gift: CharacterGiftCopy = .birthday, acquireHint: String = GachaText.gachaOnlyHint,
                 missionHint: String = DevAingMission.lockedHint) -> String {
        if owned { return "\(name) — 보유 중" }
        switch self {
        case .giftLocked: return "\(name) — \(gift.lockedHint)"
        case .gachaOnly: return "\(name) — \(acquireHint)"
        case .missionLocked: return "\(name) — \(missionHint)"
        case .price: return "\(name) 사기"
        }
    }

    /// 읽기 이름. `missionCaption` · `missionHint` = 미션 보상 잠긴 칸의 글자(기본 개발 아잉이).
    func accessibilityLabel(name: String, owned: Bool, gift: CharacterGiftCopy = .birthday, acquireHint: String = GachaText.gachaOnlyHint,
                            missionCaption: String = DevAingMission.lockedCaption, missionHint: String = DevAingMission.lockedHint) -> String {
        if owned { return "\(name) 보유 중" }
        switch self {
        case .giftLocked: return "\(name) 잠김, \(gift.lockedCaption) — \(gift.lockedHint)"
        case .gachaOnly: return "\(name), \(acquireHint)"
        case .missionLocked: return "\(name) 잠김, \(missionCaption) — \(missionHint)"
        case .price: return "\(name) 사기"
        }
    }
}

/// 상점 잠긴 칸(선물 전용 — v0.3.66 케이크 아잉이 · v0.3.74 이슬 아잉이)의 아래 줄: 자물쇠 + 그 선물 종류의 `lockedCaption`
/// ('생일 선물 전용' · '술 한잔 선물 전용'). 가격 · 사기 단추 자리를 대신한다. 카드 높이(112)는 그대로다(가격 줄 한 줄 자리에 든다).
struct ShopGiftLockedCaption: View {
    var copy: CharacterGiftCopy = .birthday

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
            Text(copy.lockedCaption)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(CheckTheme.secondaryText)
    }
}

/// 오목알 스킨 칸 하나('일반 돌'은 skin nil).
struct OmokSkinCell: Equatable {
    let skin: OmokStoneSkin?
    let row: OmokSkinsState.Row?
}

/// 스킨 칸 아래 줄(순수 — 시험이 같은 함수를 부른다): 착용 중 › 보유 › 값.
enum OmokSkinCardLine: Equatable {
    case equipped
    case owned
    case price(Int?)

    static func of(owned: Bool, equipped: Bool, price: Int?) -> OmokSkinCardLine {
        if equipped { return .equipped }
        return owned ? .owned : .price(price)
    }

    static func tooltip(name: String, line: OmokSkinCardLine) -> String {
        switch line {
        case .equipped: return "\(name) — 지금 쓰는 돌"
        case .owned: return "\(name) — 눌러서 바꾸기"
        case .price: return "\(name) 스킨 사기 — \(OmokSkinShopText.tabNote)"
        }
    }
}

/// [캐릭터 | 오목알] 탭 머리. 예전 소제목("캐릭터")과 같은 글자 크기 · 같은 높이라 아래 격자가 움직이지 않는다.
struct ShopTabHeader: View {
    let selection: ShopTab
    let onSelect: (ShopTab) -> Void

    var body: some View {
        HStack(spacing: 10) {
            tab(.characters, OmokSkinShopText.tabCharacters)
            tab(.omokSkins, OmokSkinShopText.tabSkins)
            Spacer(minLength: 4)
            if selection == .omokSkins {
                Text(OmokSkinShopText.tabNote)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tab(_ tab: ShopTab, _ title: String) -> some View {
        let on = selection == tab
        return Button { onSelect(tab) } label: {
            Text(title)
                .font(.caption2.weight(on ? .bold : .semibold))
                .foregroundStyle(on ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .overlay(alignment: .bottom) {
                    Capsule().fill(on ? CheckTheme.accent : Color.clear).frame(height: 2).offset(y: 3)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// 스킨 칸의 그림 — 나무 판 조각 위에 그 스킨의 흑 · 백 돌 한 쌍(일반 돌 칸은 일반 흑 · 백). 판 그림과 **같은 식**(코어 `OmokStoneSkin.draw`).
struct OmokSkinPreview: View {
    let skin: OmokStoneSkin?

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: frame, cornerRadius: 8, style: .continuous),
                         with: .linearGradient(Gradient(colors: [BoardGameDrawing.woodLight, BoardGameDrawing.woodDark]),
                                               startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            var grid = Path()
            let midY = size.height / 2
            grid.move(to: CGPoint(x: 0, y: midY)); grid.addLine(to: CGPoint(x: size.width, y: midY))
            for x in [size.width * 0.3, size.width * 0.7] { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
            context.stroke(grid, with: .color(BoardGameDrawing.lineColor.opacity(0.7)), lineWidth: 0.8)
            let r = min(size.height * 0.36, size.width * 0.18)
            for (i, black) in [true, false].enumerated() {
                let c = CGPoint(x: size.width * (i == 0 ? 0.3 : 0.7), y: midY)
                GomokuBoardView.drawStone(&context, at: c, radius: r, color: black ? .black : .white, opacity: 1,
                                          skin: skin, seed: i == 0 ? 3 : 7)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 상점 잠긴 칸(미션 보상 — v0.3.81 개발에 찌든 아잉이 · 순록 아잉이)의 아래 줄: 자물쇠 + '미션 보상'. 선물 잠긴 칸과 같은 모양 · 같은 자리.
struct ShopMissionLockedCaption: View {
    /// 아래 줄 글자(캐릭터마다 — `CharacterCatalog.missionRewardLockedCaption`). 기본은 개발 아잉이 '미션 보상'.
    var caption: String = DevAingMission.lockedCaption

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
            Text(caption)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(CheckTheme.secondaryText)
    }
}

/// 상점의 작은 [사기] 버튼. `Menu`·`TextField` 를 쓰지 않는 이유는 렌더 검증 때문이다 —
/// `ImageRenderer` 가 그 둘을 **노란 상자**로 그려서 그 자리의 결함이 스냅샷에서 통째로 사라진다
/// (이 저장소가 실제로 8일간 못 잡은 색 결함이 그 자리에 있었다).
struct BuyButton: View {
    let title: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 22)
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
    }
}

// MARK: - 진입점
//
// **진입점은 오른쪽 레일의 [상점] 칸이다**(`CheckMenuSideRail`). v0.3.17 초안에서는 헤더 카드의 루비
// 잔량 칩이 문이었는데, 사용자가 실제 화면을 보고 뒤집었다: "루비표시랑 위치가 별로야. (…) 그냥 루비가
// 아니라 상점 버튼으로 따로 만들고, 상점에서 루비 개수 확인 할 수 있게하자. (…) 상점 버튼 위치는
// 오른쪽 버튼 목록으로 바꾸자." 그래서 헤더에는 아무것도 없고, 잔량은 상점 제목 줄에서 크게 보인다.
//
// 칸을 일곱으로 늘리면서 `CheckMenuSideRail.buttonHeight` 를 54 → 45pt 로 내렸다 — 그 이유와 실측은
// 그쪽 '높이 계약' 주석에 있다.
