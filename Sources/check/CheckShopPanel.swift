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

/// 상점 탭(셋째 판 4-1-1 1번 — 대표 1번 "글자로 있는게 각각 버튼이 너무 구분되지 않고 잘 안보여"): 아이콘 + 글 단추 넷
/// [캐릭터 · 뽑기 · 오목알 · 소모품]. 예전 맨 위 소모품 카드(울트라 · 확성기)는 [소모품] 탭으로, 뽑기 카드는 [뽑기] 탭으로 옮겼다.
/// 서버에 뽑기가 없으면 [뽑기], 스킨 상점이 없으면 [오목알]을 뺀다(`visible`).
enum ShopTab: Equatable, Hashable, CaseIterable {
    case characters
    case gacha
    case omokSkins
    case consumables

    var title: String {
        switch self {
        case .characters: return OmokSkinShopText.tabCharacters
        case .gacha: return ShopText.tabGacha
        case .omokSkins: return OmokSkinShopText.tabSkins
        case .consumables: return ShopText.tabConsumables
        }
    }

    /// 지금 세울 탭(순서 고정). [캐릭터] · [소모품]은 언제나 선다.
    static func visible(gachaAvailable: Bool, omokSkinsAvailable: Bool) -> [ShopTab] {
        allCases.filter {
            switch $0 {
            case .gacha: return gachaAvailable
            case .omokSkins: return omokSkinsAvailable
            case .characters, .consumables: return true
            }
        }
    }
}

/// 상점을 연 문(셋째 판 4-1-2 5번). 캐릭터 고르기에서 왔으면 상점 ‹ 가 고르기로 돌아간다.
enum ShopOrigin: Equatable, Sendable {
    case home
    case characterPicker
    /// 콕 화면 위 '상점에서 사기 ›'(셋째 판 4-2-2) — ‹ 는 콕으로.
    case poke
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

    // ── [소모품] 카드 · 판 문구(셋째 판 4-1-5 · §5-2) ─────────────────────────────────────────

    /// 울트라 상품 이름(2번 — 옛 '울트라 찌르기 1개'). 몇 장 살지는 판 [−] N [+] 에서 고른다.
    static let ultraName = "울트라 찌르기권"
    /// 카드 쓰임 한 줄(4번 — 둘째 판 판 안내 두 줄을 카드마다 한 줄로). 홀드 시간은 리터럴로 적지 않는다(`UltraChargeStyle`).
    static var ultraUse: String { "콕에서 이름을 \(UltraChargeStyle.holdSecondsText)초 꾹" }
    /// 확성기 카드 쓰임 한 줄(옛 부제 '모두의 화면에 크게 떠요'는 뺐다 — 두 말이 함께 보이지 않게).
    static let megaphoneUse = "그룹 사람들 화면에 크게"
    /// 확성기 카드 아래 파랑 글(3번 — 누르면 쓰기 화면).
    static let megaphoneWrite = "쓰기 ›"
    static let heldPrefix = "보유 "
    /// 카드 보유 수. 잔량을 **모르면 숫자를 만들지 않는다**. 세는 말은 '장'(셋째 판 — 맥 안 울트라 찌르기권 수는 모두 '장').
    static func ultraHeldCount(_ balance: Int?) -> String {
        balance.map { "\(max(0, $0))장" } ?? "—"
    }
    static func ultraHeld(_ balance: Int?) -> String { heldPrefix + ultraHeldCount(balance) }
    /// 산 직후 판 글(7번 — 옛 '울트라 N개를 샀어요!').
    static func ultraBought(_ count: Int) -> String { "\(ultraName) \(count)장을 샀어요" }
    /// 산 직후 판 단추 — 어디서 쓰는지 바로 간다(콕 화면).
    static let toPoke = "콕 찌르기로 ›"

    // ── 하단 구매 바 문구(순수 — 값으로 검증한다) ────────────────────────────────────────────

    /// 바의 첫 줄. 아무것도 안 골랐으면 **무엇을 해야 하는지** 말한다(빈칸으로 두면 고장으로 보인다).
    @MainActor
    static func barTitle(selection: ShopSelection?, catalog: CharacterCatalog) -> String {
        switch selection {
        case .character(let id): return catalog.manifest(id: id)?.displayName ?? id
        case .ultra: return ultraName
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

    // ── 셋째 판(4-1-1) 탭 · 칸 글 · 한 줄 판 ─────────────────────────────────────────────────

    static let tabGacha = "뽑기"
    static let tabConsumables = "소모품"
    /// 칸 글 한 마디(4번 — '뽑기 또는 조각 20개'는 두 줄로 넘쳤다). 조각 수는 [뽑기] 탭 교환 칸에.
    static let cellGachaOrShards = "뽑기 · 조각"
    /// 흑우(조각 교환 전용) 칸 글.
    static let cellShardTrade = "조각 교환"
    /// 선물 잠긴 칸 글(자물쇠 옆). 어떤 선물인지는 칸을 고르면 판 오른쪽에.
    static let cellGift = "선물"
    /// 미션 보상 잠긴 칸 글(자물쇠 옆). 시안에 없던 칸 — 선물 칸과 같은 한 마디 꼴.
    static let cellMission = "미션"
    /// 잠긴 칸 아래 줄 — 개발 · 순록 아잉이는 한 마디 '미션', 눈사람 아잉이는 그 캐릭터의 글('1월 공개 예정' · 행사 줄이 오면 '겨울 이벤트').
    /// 눈사람은 아직 미션이 없어 '미션'이라 쓰면 거짓이다(12-18 대표 #d_r0BGZibHjzXD "흭득조건은 1월 공개 예정으로 해놓자" · 세 기기 같은 글).
    static func cellMissionCaption(_ id: String, caption: String) -> String {
        CharacterCatalog.isSnowmanAing(id) ? caption : cellMission
    }
    static let wornBadge = "착용 중"
    static let wear = "입기"
    static let wearNow = "지금 입기"
    static let openGift = "선물 열기"
    static let toGachaTab = "뽑기 탭으로 ›"
    static let toMission = "미션 ›"
    /// 루비 칩 말풍선(8번 — 루비 모으는 길은 칩에 마우스를 올리면). 폰 `MeText.shopLede` 결.
    static let rubyEarnHint = "루비는 미니게임 순위 상금과 근무 미션으로 모여요"

    /// 루비가 모자라면 단추 자리에 한 마디(테 없음). 값 · 잔량을 모르면 nil — 숫자를 지어내지 않는다.
    static func shortfall(price: Int?, balance: Int?) -> String? {
        guard let price, let balance, balance < price else { return nil }
        return "루비 \(price - balance)개 부족"
    }

    /// 산 직후 판 글 — "여우를 샀어요" · "다람쥐를 샀어요"(받침으로 을/를).
    static func bought(_ name: String) -> String {
        "\(name)\(objectParticle(name)) 샀어요"
    }

    /// 을/를. 한글 음절이 아니면 '를'.
    static func objectParticle(_ word: String) -> String {
        guard let last = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return "를" }
        return (last.value - 0xAC00) % 28 == 0 ? "를" : "을"
    }

    /// 선물 칸을 고른 판의 한 마디 — 그 선물 종류의 칸 글에서 ' 전용'을 뗀다('빼빼로 데이 선물 전용' → '빼빼로 데이 선물').
    static func giftWord(_ copy: CharacterGiftCopy) -> String {
        let caption = copy.lockedCaption
        return caption.hasSuffix(" 전용") ? String(caption.dropLast(3)) : caption
    }
}

/// 상점 [캐릭터] 탭의 한 줄 판(셋째 판 4-1-1 6~9번 — 순수 판정 한 곳). 판은 이름 · (값) · 단추 또는 한 마디뿐이다.
enum ShopCharacterBar: Equatable {
    /// 살 것: 값 칩 + [구매하기], 루비가 모자라면 단추 자리에 '루비 N개 부족'(`shortfall`).
    case buy(price: Int?, shortfall: String?)
    /// 산 직후: '여우를 샀어요' + [지금 입기].
    case bought
    /// 가진 칸: [입기].
    case wear
    /// 입은 칸: 초록 '✓ 착용 중'(누를 것 없음).
    case worn
    /// 선물이 와 있는 잠긴 칸: [선물 열기].
    case openGift
    /// 단추 자리의 테 없는 한 마디(아직 안 온 선물 '빼빼로 데이 선물' 등).
    case say(String)
    /// 황금 · 무지개 · 흑우: [뽑기 탭으로 ›].
    case toGacha
    /// 미션 보상 잠긴 칸: [미션 ›].
    case toMission
    /// 잠긴 산타 칸이고 산타 보스전이 열려 있을 때: [도전] → 게임 창(12-23 · 대표 #d_oZNAjiajH8Vz). 닫혀 있으면 `.toMission` 그대로.
    case playSantaBoss

    static func of(id: String, owned: Bool, worn: Bool, justBought: Bool, rows: [ShopCharacterRow],
                   giftArrived: Bool, gachaAvailable: Bool, price: Int?, balance: Int?,
                   santaBossOpen: Bool = false) -> ShopCharacterBar {
        if owned {
            if worn { return .worn }
            return justBought ? .bought : .wear
        }
        switch ShopCardLine.of(id: id, owned: false, rows: rows) {
        case .missionLocked: return santaBossOpen && id == SantaBoss.characterID ? .playSantaBoss : .toMission
        case .giftLocked: return giftArrived ? .openGift : .say(ShopText.giftWord(WorkTimerStore.giftCopy(for: id)))
        case .gachaOnly:
            if gachaAvailable { return .toGacha }
            return .say(CharacterCatalog.isShardOnlyBuiltIn(id) ? ShopText.cellShardTrade : ShopText.cellGachaOrShards)
        case .price: return .buy(price: price, shortfall: ShopText.shortfall(price: price, balance: balance))
        }
    }
}

/// [캐릭터] 탭 칸 순서(셋째 판 4-1-1 3번): 살 것(싼 순) → 뽑기 · 조각 → 선물 · 미션 → 가진 것. 같은 묶음 안은 서버 순서 그대로(안정 정렬).
/// 묶음 제목 줄은 넣지 않는다(칸 모양만 봐도 갈린다). 선물 잠긴 칸을 모두에게 보이는 정책(#d_zCowzb68KWlC)은 그대로 — 자리만 뒤로.
/// `keepsPlace` = 이번에 상점을 연 동안 산 것 — 가진 것 묶음으로 옮기지 않고 살 것 자리에 둔다(산 칸이 눈앞에서 사라지지 않게).
enum ShopCharacterOrder {
    static func sorted(_ rows: [ShopCharacterRow], owned: Set<String>, keepsPlace: Set<String> = []) -> [ShopCharacterRow] {
        func rank(_ row: ShopCharacterRow) -> Int {
            let has = (row.owned == true || owned.contains(row.id)) && !keepsPlace.contains(row.id)
            if has { return 3 }
            switch ShopCardLine.of(id: row.id, owned: false, rows: rows) {
            case .price: return 0
            case .gachaOnly: return 1
            case .giftLocked, .missionLocked: return 2
            }
        }
        return rows.enumerated().sorted { a, b in
            let (ra, rb) = (rank(a.element), rank(b.element))
            if ra != rb { return ra < rb }
            if ra == 0, a.element.price != b.element.price {
                // 값을 모르는 칸(nil)은 살 것 묶음의 끝으로.
                return (a.element.price ?? .max) < (b.element.price ?? .max)
            }
            return a.offset < b.offset
        }.map(\.element)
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
    ///   → **셋째 판(4-1-1 1번): 맨 위 소모품 구획(소제목 · 울트라 카드 · 확성기 카드 · 뽑기 카드)과 '캐릭터' 소제목을 걷고 탭 단추 넷(34pt)을
    ///   세웠다.** 같은 절차(3장 · 6장)로 다시 잰 값이다. 판(38pt + 간격 7)은 고르기 전에는 숨지만 그 자리는 칸 격자가 받으므로
    ///   (`CheckShopPanel.characterTab` — 격자 + 판 합은 그대로) 이 값에 판을 넣어 센다. 뽑기 카드 몫(옛 `gachaCardChrome` 31pt ·
    ///   확성기와 한 줄 나눠 쓰기)은 카드가 [뽑기] 탭이 되며 없어졌다. 230 → **155pt**(6장 · 9장 둘 다 155.0 실측) — 격자 상한이
    ///   700 − 216 − 155 − 5 = 324pt 로 늘어, 판을 숨긴 첫 화면은 칸 세 줄(352pt)이 다 보인다(시안 ①).
    static let chromeOutsideGrid: CGFloat = 155
    /// 팝오버에서 패널이 아닌 부분(헤더 카드 + 푸터 + 바깥 여백).
    ///
    /// ★ **캐릭터 패널의 194pt 를 그대로 쓰면 안 된다**(처음에 그렇게 했다가 최악 조합이 717pt 로
    ///   상한을 넘었다). 같은 방법으로 상점 기준으로 다시 재면 **216pt** 다 — 팝오버 717pt 에서
    ///   패널(199 + 격자 210)과 목표 편집 행(92)을 뺀 값이다. 두 패널이 갈리는 이유까지는 못 밝혔고,
    ///   그래서 **추정하지 않고 잰 값을 쓴다**(`V0317ShopTests.popoverStaysUnderTheCapInTheWorstCase`
    ///   가 최악 조합을 렌더로 확인한다).
    static let popoverChromeOutsidePanel: CGFloat = 216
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

    /// 한 줄 판 높이(예전 구매 바와 같다)와 판 위 간격.
    static let barHeight: CGFloat = 38
    static let barGap: CGFloat = 7

    /// 탭 본문 자리의 바닥(pt) = 확성기 카드 한 줄(27 — `chromeOutsideGrid` 이력의 실측) + 간격 7 + 작성기(`MegaphoneComposer.height` 166).
    /// [뽑기] 탭 판(`CheckGachaPanel.height` 173)도 이 안에 든다. 셋째 판에서 뽑기 · 작성기가 격자 자리를 빌리지 않고 제 탭에 서게 되어,
    /// 캐릭터 칸이 한 줄뿐이거나(번들 자리표시) 큰 배너 + 목표 편집으로 격자가 바닥(한 줄)에 닿아도 탭을 오갈 때 창이 출렁이지 않게
    /// 본문 자리를 이만큼은 지킨다. 평소(칸 두 줄 이상 · 배너 하나)는 격자 자리가 이보다 커서 이 바닥이 안 걸린다.
    static let tabBodyFloor: CGFloat = 200

    /// 탭 아래 본문 자리 높이 = 캐릭터 격자(상한까지) + 판 + 간격(바닥 `tabBodyFloor`). **고르든 안 고르든 · 어느 탭이든 같다**
    /// (셋째 판 4-1-1 2번 — 고르기 전에는 판을 숨기고 그 자리를 격자가 받는다).
    static func tabBodyHeight(rowCount: Int, extraChromeHeight: CGFloat) -> CGFloat {
        max(tabBodyFloor, min(naturalHeight(rowCount: rowCount), capHeight(extraChromeHeight: extraChromeHeight)) + barHeight + barGap)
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
        // 간격 7pt — 캐릭터 패널(12)보다 좁다(최악 조합에서 창이 700pt 를 넘지 않게 — `ShopPanelGridBudget`).
        let tabs = ShopTab.visible(gachaAvailable: store.isGachaAvailable, omokSkinsAvailable: !store.omokSkinsUnavailable)
        let tab = tabs.contains(store.shopTab) ? store.shopTab : .characters
        let region = regionHeight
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
                // 셋째 판(4-1-1 8번): 루비 모으는 길은 판에서 빼고 이 칩의 말풍선으로 옮겼다.
                Button(action: { store.openRubyLedger() }) {
                    RubyBalanceChip(balance: store.rubyBalance, highlighted: true, large: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .checkTooltip(Self.rubyChipHelp)
            }
            PanelDivider()
            ShopTabBar(tabs: tabs, selection: tab, enabled: store.purchasingID == nil) { store.selectShopTab($0) }
            switch tab {
            case .characters:
                characterTab(region: region)
            case .gacha:
                // 뽑기(v0.3.54)는 [뽑기] 탭 본문이다(셋째 판 4-1-3) — 자리 높이를 받아 넘치면 그 안에서 스크롤한다.
                CheckGachaPanel(store: store, catalog: catalog, region: region,
                                clipsOverflowInsteadOfScroll: clipsOverflowInsteadOfScroll)
            case .omokSkins:
                omokTab(region: region)
            case .consumables:
                consumablesTab(region: region)
            }
        }
        .padding(12)
        .pagePanelStyle()
    }

    /// 루비 칩 말풍선 — 모으는 길 한 줄 + 누르면 내역(칩을 눌러도 내역이 열린다).
    static let rubyChipHelp = "\(ShopText.rubyEarnHint)\n\(RubyLedgerText.openHint)"

    /// 판과 판 위 격자 사이 간격.
    static let barGap: CGFloat = ShopPanelGridBudget.barGap

    /// 탭 아래 본문 자리(`ShopPanelGridBudget.tabBodyHeight`) — 고르든 안 고르든 · 어느 탭이든 같다.
    private var regionHeight: CGFloat {
        ShopPanelGridBudget.tabBodyHeight(rowCount: rows.count, extraChromeHeight: extraChromeHeight)
    }

    // MARK: [캐릭터] 탭

    /// 고른 칸(셋째 판 — 살 것 · 잠긴 것 · 가진 것 모두 고른다). 격자에 없는 id 면 없음.
    private var pickedEntry: ShopCharacterRow? {
        guard let id = store.shopPickedCharacterID else { return nil }
        return orderedSource.first { $0.id == id }
    }

    @ViewBuilder
    private func characterTab(region: CGFloat) -> some View {
        let picked = pickedEntry
        VStack(spacing: Self.barGap) {
            grid(cap: picked == nil ? region : region - Self.purchaseBarHeight - Self.barGap)
            if let picked {
                characterBar(picked)
            }
        }
        .frame(height: region, alignment: .top)
    }

    /// 한 줄 판(4-1-1 6~9번): 이름 · (값) · 단추 또는 테 없는 한 마디. 높이는 예전 판 그대로(38pt).
    @ViewBuilder
    private func characterBar(_ entry: ShopCharacterRow) -> some View {
        // 입은 캐릭터가 바뀌면 판이 따라 바뀌어야 한다 — 선택은 UserDefaults 라 관찰 신호가 없어 방송의 `revision` 을 읽어 의존을 건다.
        let _ = store.characterSync.broadcast.revision
        let owned = entry.owned == true || store.ownedCharacterIDs.contains(entry.id)
        let name = catalog.manifest(id: entry.id)?.displayName ?? entry.id
        let busy = store.purchasingID != nil
        let state = ShopCharacterBar.of(id: entry.id, owned: owned, worn: owned && store.wornCharacterID == entry.id,
                                        justBought: store.shopJustBoughtID == entry.id, rows: store.shopCharacters,
                                        giftArrived: store.cakeGiftOffer?.options.contains(entry.id) == true,
                                        gachaAvailable: store.isGachaAvailable && store.gachaOffers(entry.id),
                                        price: entry.price, balance: store.rubyBalance,
                                        santaBossOpen: store.santaBossRow != nil)
        barFrame {
            switch state {
            case .buy(let price, let shortfall):
                // 실패 한 줄(구매 실패 · 업데이트 필요 · 서버가 말한 모자람)은 이름 자리에 — 둘째 줄을 만들지 않는다.
                barTitle(store.shopNotice ?? name, dim: store.shopNotice != nil)
                if let price { RubyBalanceChip(balance: price) }
                if let shortfall, !busy {
                    ShopBarSay(text: shortfall)
                } else {
                    BuyButton(title: busy ? "…" : "구매하기", enabled: store.canConfirmShopPurchase) {
                        store.confirmShopPurchase()
                    }
                }
            case .bought:
                barTitle(ShopText.bought(name))
                BuyButton(title: ShopText.wearNow, enabled: !busy) { store.wearCharacter(entry.id) }
            case .wear:
                barTitle(name)
                BuyButton(title: ShopText.wear, enabled: !busy) { store.wearCharacter(entry.id) }
            case .worn:
                barTitle(name)
                ShopWornLabel()
            case .openGift:
                barTitle(name)
                BuyButton(title: ShopText.openGift, enabled: !busy) { store.openCakeGiftWindow() }
            case .say(let word):
                barTitle(name)
                ShopBarSay(text: word)
            case .toGacha:
                barTitle(name)
                ShopNavButton(title: ShopText.toGachaTab) { store.showGachaTab(for: entry.id) }
            case .toMission:
                barTitle(name)
                ShopNavButton(title: ShopText.toMission) { store.toggleMissionPanel() }
            case .playSantaBoss:
                barTitle(name)
                ShopNavButton(title: SantaBossCopy.play) { store.openSantaBoss() }
                    .accessibilityLabel("\(SantaBossCopy.title) \(SantaBossCopy.play)")
            }
        }
    }

    /// 판 왼쪽 글(이름 또는 한 줄 안내). 남는 폭을 다 받고 넘치면 말줄임.
    private func barTitle(_ text: String, dim: Bool = false) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(dim ? CheckTheme.secondaryText : CheckTheme.primaryText)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 판 틀 — 예전 구매 바와 같은 바탕 · 파랑 2pt 테 · 높이 38.
    private func barFrame<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ShopBarFrame(content: content)
    }

    // MARK: [오목알] 탭

    @ViewBuilder
    private func omokTab(region: CGFloat) -> some View {
        let picked: Bool = { if case .omokSkin = store.shopSelection { return true } else { return false } }()
        VStack(spacing: Self.barGap) {
            omokSkinGrid(cap: picked ? region - Self.purchaseBarHeight - Self.barGap : region)
            if picked { purchaseBar }
        }
        .frame(height: region, alignment: .top)
    }

    // MARK: [소모품] 탭

    /// 셋째 판(4-1-5 · 안 C — 대표 #d_RrrpDakBaazj): 판 너비 가로 카드 두 장(울트라 찌르기권 · 확성기). 고르기 전엔 판이 없고
    /// ([캐릭터] 탭과 같다) 카드 아래는 늘이지 않고 비워 둔다. 울트라를 고르면 바닥에 한 줄 판([−] N [+] · 합계 · [구매하기]).
    /// 확성기 작성기(v0.3.51)를 연 동안은 확성기 머리 한 줄 + 작성기만 선다 — 탭 본문 바닥(`tabBodyFloor` 200 = 27 + 7 + 166) 안에 들어
    /// 큰 배너가 얹혀도 팝오버가 커지지 않는다(`V0354GachaMacRenderTests.worstCasePopoverWithGacha`). 셋째 판 쓰기 화면(갈래 b)이 들어오면
    /// 상점 대신 그 화면이 서서 이 갈래는 닿지 않는다.
    @ViewBuilder
    private func consumablesTab(region: CGFloat) -> some View {
        if store.megaphone.isComposerOpen {
            VStack(alignment: .leading, spacing: Self.barGap) {
                megaphoneComposerHeader
                MegaphoneComposer(store: store)
            }
            .frame(height: region, alignment: .top)
        } else {
            let picked = store.shopSelection == .ultra
            VStack(spacing: Self.barGap) {
                // 카드 두 장(168pt)이 자리보다 크면(큰 배너 + 목표 편집으로 자리가 바닥 200 까지 내려가고 판이 선 때) 그 안에서 스크롤한다.
                FeedbackListBox(contentHeight: Self.consumableListHeight,
                                capHeight: picked ? region - Self.purchaseBarHeight - Self.barGap : region,
                                clipsInsteadOfScrolling: clipsOverflowInsteadOfScroll) {
                    VStack(spacing: Self.consumableCardSpacing) {
                        ultraCard
                        megaphoneCard
                    }
                }
                Spacer(minLength: 0)
                if picked { ultraBar }
            }
            .frame(height: region, alignment: .top)
        }
    }

    /// 소모품 카드 높이 · 사이(안 C — 둘째 판 줄 44pt 의 약 1.8배).
    static let consumableCardHeight: CGFloat = 80
    static let consumableCardSpacing: CGFloat = 8
    static var consumableListHeight: CGFloat { consumableCardHeight * 2 + consumableCardSpacing }

    // MARK: [소모품] 판 — 울트라 찌르기권 여러 장(§5-2)

    /// 한 줄 판: 이름(또는 방금 일어난 일) · [−] N [+] · 합계 · [구매하기] 또는 테 없는 '루비 N개 부족'. 산 직후엔
    /// '울트라 찌르기권 N장을 샀어요' · [콕 찌르기로 ›]. 보유 수는 카드 한 곳에만 있다(판에 다시 적지 않는다).
    @ViewBuilder
    private var ultraBar: some View {
        let busy = store.purchasingID != nil
        barFrame {
            if let bought = store.shopUltraBoughtCount {
                barTitle(ShopText.ultraBought(bought))
                ShopNavButton(title: ShopText.toPoke) { store.openPokeFromShop() }
            } else {
                // 합계(한 장 값 × N — `shopSelectionPrice`)로 모자람을 판다. 상한은 서버 값이라 1장 고정(값 없음)이면 수량 단추를 세우지 않는다.
                let total = store.shopSelectionPrice
                barTitle(store.shopNotice ?? ShopText.ultraName, dim: store.shopNotice != nil)
                if store.ultraQuantityMax > 1 {
                    ShopQuantityStepper(value: store.ultraQuantity,
                                        canDecrease: store.canDecreaseUltraQuantity,
                                        canIncrease: store.canIncreaseUltraQuantity,
                                        onDecrease: { store.decreaseUltraQuantity() },
                                        onIncrease: { store.increaseUltraQuantity() })
                }
                if let total { RubyBalanceChip(balance: total) }
                if let shortfall = ShopText.shortfall(price: total, balance: store.rubyBalance), !busy {
                    ShopBarSay(text: shortfall)
                } else {
                    BuyButton(title: busy ? "…" : "구매하기", enabled: store.canConfirmShopPurchase) {
                        store.confirmShopPurchase()
                    }
                }
            }
        }
    }

    // MARK: 하단 구매 바(오목알) — **실제 구매로 가는 유일한 문**

    /// 셋째 판: 한 줄(이름 · 값 · [구매하기] 또는 '루비 N개 부족'). 고른 것이 있을 때만 선다. 안내(구매 결과 · 실패)는 이름 자리에.
    @ViewBuilder
    private var purchaseBar: some View {
        let selection = store.shopSelection
        let price = store.shopSelectionPrice
        let busy = store.purchasingID != nil
        let shortfall = ShopText.shortfall(price: price, balance: store.rubyBalance)
        barFrame {
            barTitle(store.shopNotice ?? ShopText.barTitle(selection: selection, catalog: catalog),
                     dim: store.shopNotice != nil)
            if let price { RubyBalanceChip(balance: price) }
            if let shortfall, !busy {
                ShopBarSay(text: shortfall)
            } else {
                BuyButton(title: busy ? "…" : "구매하기", enabled: store.canConfirmShopPurchase) {
                    store.confirmShopPurchase()
                }
            }
        }
    }

    /// 구매 바의 고정 높이(pt). 상수로 못 박는다 — 내용에 따라 흔들리면 예산 계산이 거짓이 된다.
    static let purchaseBarHeight: CGFloat = ShopPanelGridBudget.barHeight

    // MARK: 소모품 카드 (안 C)

    /// 고른 칸에 얹는 배지. 캐릭터 선택 패널의 체크 배지와 **같은 문법**이다(오버레이라 크기에 영향 0).
    private var pickedBadge: some View { ShopPickedBadge() }

    /// 울트라 찌르기권 카드. ★ 누르면 **고르기만 한다**(캐릭터 칸과 같은 길 — 실제 구매는 판 [구매하기] `confirmShopPurchase()` 하나뿐).
    private var ultraCard: some View {
        let picked = store.shopSelection == .ultra
        let price = store.ultraPrice
        return Button {
            store.selectShopItem(.ultra)
        } label: {
            ShopConsumableCard(picked: picked, name: ShopText.ultraName, use: ShopText.ultraUse, price: price) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
            } bottom: {
                (Text(ShopText.heldPrefix).foregroundColor(CheckTheme.secondaryText)
                    + Text(ShopText.ultraHeldCount(store.ultraBalance)).fontWeight(.bold).foregroundColor(CheckTheme.primaryText))
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil)
        .accessibilityLabel([ShopText.ultraName, price.map { "루비 \($0)개" }, ShopText.ultraHeld(store.ultraBalance)]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    /// 확성기 카드(v0.3.51 · 셋째 판 3번). 카드 어디를 눌러도 쓰기 화면이 열린다(§9 — '쓰기 ›'는 그 표시). 사지 않는다 —
    /// 실제 전송은 작성기의 2단 확인 하나뿐이다. 값은 서버가 말한다(`megaphone_info` — 상점을 여는 순간 미리 읽는다).
    private var megaphoneCard: some View {
        let price = store.megaphone.price
        return Button {
            store.toggleMegaphoneComposer()
        } label: {
            ShopConsumableCard(picked: false, name: MegaphoneText.title, use: ShopText.megaphoneUse, price: price) {
                Text(MegaphoneText.icon)
                    .font(.system(size: 27))
            } bottom: {
                Text(ShopText.megaphoneWrite)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.accent)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(store.purchasingID != nil)
        .accessibilityLabel(price.map { "확성기 쓰기, 루비 \($0)개" } ?? "확성기 쓰기")
        .accessibilityAddTraits(.isButton)
    }

    /// 작성기를 연 동안의 확성기 머리 한 줄 — 누르면 접는다. 쓰임 글은 카드에만 둔다(두 말이 함께 보이지 않게).
    /// 값을 모를 때도 칩 자리는 비워 둔다(.hidden) — 값이 도착하는 순간 줄이 자라면 작성기 자리가 바닥(200)을 넘는다.
    private var megaphoneComposerHeader: some View {
        let price = store.megaphone.price
        return Button {
            store.toggleMegaphoneComposer()
        } label: {
            HStack(spacing: 6) {
                Text(MegaphoneText.badgeTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Group {
                    if let price {
                        RubyBalanceChip(balance: price)
                    } else {
                        RubyBalanceChip(balance: nil).hidden()
                    }
                }
                .fixedSize()
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.trackFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CheckTheme.accent, lineWidth: 2)
                    }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("확성기 작성 닫기")
        .accessibilityAddTraits([.isButton, .isSelected])
    }

    // MARK: 격자

    /// 격자에 서는 칸(셋째 판 4-1-1 3번 순서 — `ShopCharacterOrder`). 서버 목록이 유일한 출처다. 아직 못 읽었으면 **번들 목록으로 자리만**
    /// 그린다(가격 없음) — 빈 화면보다 낫고, 가격을 지어내지도 않는다. 황금 아잉이는 고르기와 같은 규칙으로 거른다(`shopGridRows`).
    private var orderedSource: [ShopCharacterRow] {
        ShopCharacterOrder.sorted(store.shopGridRows(catalog: catalog), owned: store.ownedCharacterIDs,
                                  keepsPlace: store.shopBoughtThisVisit)
    }

    private var rows: [[ShopCharacterRow?]] {
        let source = orderedSource
        var out: [[ShopCharacterRow?]] = []
        var index = 0
        while index < source.count {
            let slice = source[index..<min(index + ShopPanelGridBudget.columns, source.count)].map { Optional($0) }
            out.append(slice + Array(repeating: nil, count: ShopPanelGridBudget.columns - slice.count))
            index += ShopPanelGridBudget.columns
        }
        return out
    }

    /// 칸 격자. `cap` = 이 격자가 받는 높이(고르기 전엔 판 자리까지 — `characterTab`).
    @ViewBuilder
    private func grid(cap: CGFloat) -> some View {
        let natural = ShopPanelGridBudget.naturalHeight(rowCount: rows.count)
        // 입은 칸 표시('✓ 착용 중')가 고르기 · 입기에 따라 바뀌게 방송의 `revision` 에 의존을 건다(`characterBar` 와 같은 이유).
        let _ = store.characterSync.broadcast.revision
        let worn = store.wornCharacterID
        FeedbackListBox(contentHeight: natural, capHeight: cap,
                        clipsInsteadOfScrolling: clipsOverflowInsteadOfScroll) {
            VStack(spacing: ShopPanelGridBudget.cardSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: ShopPanelGridBudget.cardSpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, entry in
                            if let entry {
                                card(entry, wornID: worn)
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

    /// `cap` = 이 격자가 받는 높이. 탭을 오가도 패널 높이가 안 흔들리게 자리(`regionHeight`)는 `omokTab` 이 지킨다
    /// (스킨이 셋으로 줄어 한 줄이 된 뒤 — 대표 11-10 "네온 흑백 다이아 이렇게 3개 빼."). 넘치는 쪽은 예전처럼 상한에서 스크롤한다.
    private func omokSkinGrid(cap: CGFloat) -> some View {
        let cells = omokSkinCells
        let rowCount = (cells.count + ShopPanelGridBudget.columns - 1) / ShopPanelGridBudget.columns
        let natural = ShopPanelGridBudget.naturalHeight(rowCount: rowCount)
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
    private func card(_ entry: ShopCharacterRow, wornID: String) -> some View {
        let owned = entry.owned == true || store.ownedCharacterIDs.contains(entry.id)
        let busy = store.purchasingID == entry.id
        // 아래 줄의 갈래는 순수 판정 한 곳(`ShopCardLine.of`)이 정한다 — 시험이 같은 함수를 부른다.
        // 셋째 판(4-1-1 4번): 칸 글은 한 마디만 — 황금 · 무지개 '뽑기 · 조각', 흑우 '조각 교환', 선물 칸 '🔒 선물', 미션 칸 '🔒 미션'.
        // 자세한 것(조각 수 · 어떤 선물 · 얻는 길)은 칸을 고르면 판 · 말풍선에.
        let line = ShopCardLine.of(id: entry.id, owned: owned, rows: store.shopCharacters)
        let gachaOnly = line == .gachaOnly
        let giftLocked = line == .giftLocked
        let missionLocked = line == .missionLocked
        let worn = owned && entry.id == wornID
        // 잠긴 칸의 말풍선 · 읽는 말은 그 캐릭터를 주는 선물 종류 · 미션의 글(v0.3.74 · v0.3.81).
        let giftCopy = WorkTimerStore.giftCopy(for: entry.id)
        let missionCaption = store.missionLockedCaption(entry.id)
        let missionHint = store.missionLockedHint(entry.id)
        let affordable = !giftLocked && !missionLocked && (gachaOnly || ((store.rubyBalance).flatMap { have in entry.price.map { have >= $0 } } ?? false))
        let name = catalog.manifest(id: entry.id)?.displayName ?? entry.id
        let picked = store.shopPickedCharacterID == entry.id
        Button {
            store.selectShopItem(.character(entry.id))
        } label: {
            VStack(spacing: 4) {
                // 카드 그림은 캐릭터 선택 패널과 **같은 것**을 쓴다(아틀라스 frontIdle 셀을 알파로 조인 전신) — 고른 칸도 그림 하나다
                // (셋째 판 5번 · 대표 2번 — 근무 중 · 쉴 때 두 얼굴을 세우지 않는다).
                CharacterPortrait(characterID: entry.id,
                                  isPixelArt: catalog.manifest(id: entry.id)?.pixelArt == true)
                    .frame(width: 80, height: 56)
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if missionLocked {
                    ShopMissionLockedCaption(caption: ShopText.cellMissionCaption(entry.id, caption: missionCaption))
                } else if giftLocked {
                    ShopGiftLockedCaption(caption: ShopText.cellGift)
                } else if worn {
                    ShopWornLabel()
                } else if gachaOnly && !owned {
                    // 문구 색은 금빛 · 무지개빛(희귀 강조) — 서버 표식으로만 뽑기 전용인 캐릭터(희귀 아님)는 금빛 그대로다(v0.3.54 와 같다).
                    Text(CharacterCatalog.isShardOnlyBuiltIn(entry.id) ? ShopText.cellShardTrade : ShopText.cellGachaOrShards)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(GachaPalette.rare(CharacterManifest.Finish(characterID: entry.id))
                                         ?? AnyShapeStyle(GachaPalette.gold))
                        .lineLimit(1)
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
                        // 고른 칸 파랑 2pt · 입은 칸 초록(오목알 탭 끼운 돌과 같은 테) · 가진 칸 옅은 파랑 · 나머지 테.
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(picked ? CheckTheme.accent
                                                 : worn ? CheckTheme.working.opacity(0.7)
                                                 : (owned ? CheckTheme.accent.opacity(0.5) : CheckTheme.border),
                                          lineWidth: picked || worn ? 2 : 1)
                    }
            }
            // 살 수 없는 카드는 흐리게. 그래도 **누를 수는 있다** — 고르면 판이 얼마가 모자란지 · 얻는 길을 한 마디로 말한다.
            .opacity(owned || affordable ? 1 : 0.5)
            .overlay(alignment: .topTrailing) {
                if picked { pickedBadge.padding(4) }
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        // 구매 중에만 막는다. 가진 것 · 잠긴 것도 누를 수 있다 — 고르면 판이 [입기] · [선물 열기] 등 그 칸의 길을 말한다.
        .disabled(store.purchasingID != nil)
        .checkTooltip(line.tooltip(name: name, owned: owned, gift: giftCopy, acquireHint: GachaText.acquireHint(for: entry.id), missionHint: missionHint))
        .accessibilityLabel(line.accessibilityLabel(name: name, owned: owned, gift: giftCopy, acquireHint: GachaText.acquireHint(for: entry.id),
                                                    missionCaption: missionCaption, missionHint: missionHint))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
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
    /// 칸 글을 따로 줄 때(셋째 판 — 상점 칸은 '선물' 한 마디). nil 이면 그 선물 종류의 `lockedCaption`.
    var caption: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
            Text(caption ?? copy.lockedCaption)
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

/// 상점 탭 단추 넷(셋째 판 4-1-1 1번). 오른쪽 레일 단추(`CheckMenuRailButton`)와 같은 말 — 판 바탕 · 1pt 테 · 둥근 10pt 네모를 같은 너비로
/// 나란히, 고른 것은 레일의 켜진 칸과 같은 파랑 옅은 바탕 + 파랑 테 + 파랑 글. 색은 레일이 쓰는 값 그대로다(새 색 없음).
/// 시안 `mock/shop-tabs.css`: 높이 34 · 간격 6 · 아이콘 14 + 글 12 굵게(600) · 아이콘과 글 사이 5.
struct ShopTabBar: View {
    let tabs: [ShopTab]
    let selection: ShopTab
    var enabled: Bool = true
    let onSelect: (ShopTab) -> Void

    static let height: CGFloat = 34

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tabs, id: \.self) { tab in
                button(tab)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func button(_ tab: ShopTab) -> some View {
        let on = selection == tab
        return Button { onSelect(tab) } label: {
            HStack(spacing: 5) {
                ShopTabGlyph(tab: tab)
                    .frame(width: 14, height: 14)
                Text(tab.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? CheckTheme.accent : CheckTheme.secondaryText)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(on ? CheckTheme.accent.opacity(0.18) : CheckTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(on ? CheckTheme.accent.opacity(0.45) : CheckTheme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// 탭 아이콘 14pt. 캐릭터 = 사람 · 소모품 = 번개(레일과 같은 SF 기호), 오목알 = 돌 하나, 뽑기 = 캡슐(원 + 가로줄 + 가운데 점 — 시안 SVG 그대로).
/// 색은 단추 글과 같은 전경색이다.
struct ShopTabGlyph: View {
    let tab: ShopTab

    var body: some View {
        switch tab {
        case .characters:
            Image(systemName: "person.fill").font(.system(size: 11, weight: .bold))
        case .consumables:
            Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold))
        case .omokSkins:
            Image(systemName: "circle.fill").font(.system(size: 11, weight: .bold))
        case .gacha:
            ZStack {
                Circle().strokeBorder(lineWidth: 1.5).padding(1.4)
                Rectangle().frame(height: 1.5).padding(.horizontal, 1.6)
                Circle().frame(width: 3.2, height: 3.2)
            }
            .accessibilityHidden(true)
        }
    }
}

/// [소모품] 가로 카드(안 C): 판 너비 × 80 · 모서리 10 · 바탕 track · 1px 테(고르면 2px 파랑 + 오른쪽 위 체크 — 캐릭터 칸과 같은 표시).
/// 왼쪽 원판 그림 56 → 12 → 이름(10/600) + 쓰임 한 줄(10 · 흐림) → 오른쪽 위 값(보석 10 + 10/700, 캡슐 없음) · 아래 `bottom`.
/// 오른쪽 여백 30 — 고른 칸의 체크와 값이 붙지 않게(두 칸 같게). 색은 지금 팔레트(파랑 옅은 원판)뿐이다.
struct ShopConsumableCard<Art: View, Bottom: View>: View {
    let picked: Bool
    let name: String
    let use: String
    let price: Int?
    @ViewBuilder let art: () -> Art
    @ViewBuilder let bottom: () -> Bottom

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CheckTheme.accent.opacity(0.16))
                Circle().strokeBorder(CheckTheme.accent.opacity(0.35), lineWidth: 1)
                art()
            }
            .frame(width: 56, height: 56)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(use)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 5) {
                HStack(spacing: 3) {
                    if let price {
                        RubyIcon(size: 10)
                        Text("\(max(0, price))")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.primaryText)
                    }
                }
                .frame(height: 13)
                bottom()
            }
            .fixedSize()
        }
        .padding(.leading, 12)
        .padding(.trailing, 30)
        .frame(maxWidth: .infinity)
        .frame(height: CheckShopPanel.consumableCardHeight)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.trackFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(picked ? CheckTheme.accent : CheckTheme.border, lineWidth: picked ? 2 : 1)
                }
        }
        .overlay(alignment: .topTrailing) {
            if picked { ShopPickedBadge().padding(4) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// 판 수량 [−] N [+](§5-2). 높이 22 캡슐 · 테만(새 색 없음). [−]는 1에서, [+]는 **상한에서만** 흐려진다 — 살 수 있는 수에서 막으면
/// 왜 막혔는지 말이 없다(모자라면 단추 자리가 '루비 N개 부족'을 말한다).
struct ShopQuantityStepper: View {
    let value: Int
    let canDecrease: Bool
    let canIncrease: Bool
    let onDecrease: () -> Void
    let onIncrease: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            step("minus", enabled: canDecrease, label: "한 장 덜기", action: onDecrease)
            Text("\(value)")
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.primaryText)
                .frame(minWidth: 16)
                .accessibilityLabel("\(value)장")
            step("plus", enabled: canIncrease, label: "한 장 더하기", action: onIncrease)
        }
        .frame(height: 22)
        .overlay(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
        .fixedSize()
    }

    private func step(_ symbol: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(enabled ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .opacity(enabled ? 1 : 0.4)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// 판 단추 자리의 테 없는 한 마디('루비 750개 부족' · '빼빼로 데이 선물'). 누르는 단추로 보이면 안 된다 — 캡슐 없이 흐린 글(secondaryText).
struct ShopBarSay: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(CheckTheme.secondaryText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 2)
    }
}

/// 한 줄 판 틀 — 예전 구매 바와 같은 바탕 · 파랑 2pt 테 · 높이 38. [캐릭터] · [오목알] · [소모품] 판과 [뽑기] 탭 교환 판이 같이 쓴다.
struct ShopBarFrame<Content: View>: View {
    /// 만들 때 한 번 지어 쥔다(닫힘으로 쥐지 않는다) — 뷰 트리를 거울로 걷는 시험(`ReindeerShopBarTests`)이 판 안 단추를 본다.
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 8) { content }
            .frame(maxWidth: .infinity)
            .frame(height: CheckShopPanel.purchaseBarHeight)
            .padding(.horizontal, 10)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.trackFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CheckTheme.accent, lineWidth: 2)
                    }
            }
    }
}

/// 고른 칸에 얹는 체크 배지. 캐릭터 선택 패널의 체크 배지와 **같은 문법**이다(오버레이라 크기에 영향 0).
struct ShopPickedBadge: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 18, height: 18)
            .background(Circle().fill(CheckTheme.accent))
    }
}

/// 초록 '✓ 착용 중'(오목알 탭 끼운 돌 표시와 같은 그림 — 새 색 없음). 칸 아래 줄과 판 오른쪽에 같이 쓴다.
struct ShopWornLabel: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
            Text(ShopText.wornBadge).font(.caption2.weight(.bold))
        }
        .foregroundStyle(CheckTheme.working)
        .lineLimit(1)
        .fixedSize()
    }
}

/// 다른 탭 · 화면으로 가는 파랑 단추([뽑기 탭으로 ›] · [미션 ›]). 시안 `.navbtn`: 높이 22 · 파랑 옅은 캡슐 · 파랑 글.
struct ShopNavButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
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
