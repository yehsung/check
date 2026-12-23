import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 탱크 — 맥 혼자 판 화면(2026-12-07, 대표 #d_0YgTe8wFuxE2 "네모난 미니 탱크로")
//
// 정본: `.claude/minigames-1206/tank/v2/SPEC-v0.2-DELTA.md`(이름 · 그림 · 스프라이트 이름 표) > `tank/SPEC-v0.1.md`(§6 화면 · §7.1 조작).
// 맥 배치(v0.2 §0 — 시안 `art-v6/design/renders/mac-boxy.png`): 놀 때 순위 칸을 접는 **큰 판**. 게임 구역(672 × 442) =
// 머리글(32) + 10 + [판 상자 476 × 400 | 14 | 상태 칸 182 × 400]. 순위는 상태 칸의 [순위 보기 ›] 로 여는 덮개다(허브 몫).
//
// 겹은 셋: 판(Canvas — 바닥 · 블록 · 지뢰 · 탱크 · 포탄 · 효과) · 판 위 카드(시작 · 판 소개 · 판 깸 · 결과 — 누름을 받지 않는다) ·
// 상태 칸. 규칙 상태는 `TankScreen`(CheckCore) 하나이고 여기는 그리기와 배선뿐이다(헤드리스 시험이 같은 값을 두드린다).
//
// 그림: 받은 점토 스프라이트(`TankArt` — Storage `game-art/tank/<이름>@2x.png`)가 있으면 그 그림, 없으면 v0.2 §2 의 색 · 모양으로
// 벡터를 그린다(네모 차체 + 바퀴띠 두 줄 · 둥근 네모 포탑 + 포신 · 해치에서 내민 아잉이 — 아잉이는 미니게임 공통 아잉 그림).
//
// 두 모드: 맥 창은 늘 어둡다(`CheckMiniGameWindow` 의 darkAqua — 앱 전체 규약). 대표 상시 규칙(어두운 · 밝은 모드는 색 · 질감만
// 다르고 구성은 같다)에 맞춰 판 · 상태 칸 · 카드는 `TankPalette` 두 벌로 그린다 — 구성(요소 · 위치 · 순서 · 글)은 한 벌이다.

// MARK: - 배치(순수 상수)

enum TankMacLayout {
    /// 탱크 구역(머리글 아래) = 672 × 400.
    static var areaSize: CGSize {
        CGSize(width: MiniGameWindowLayout.innerSize.width,
               height: MiniGameWindowLayout.innerSize.height - MiniGameWindowLayout.headerHeight - MiniGameWindowLayout.headerSpacing)
    }
    /// 오른쪽 상태 칸 폭(시안 그대로).
    static let statusWidth: CGFloat = 182
    static var columnSpacing: CGFloat { MiniGameWindowLayout.columnSpacing }
    /// 판 상자(판 + 둘레 여백) = 476 × 400.
    static var boardBoxSize: CGSize { CGSize(width: areaSize.width - statusWidth - columnSpacing, height: areaSize.height) }
    /// 한 칸(pt). 13 × 34 = 442 · 11 × 34 = 374 — 판 상자 안에 둘레 17 · 13 을 두고 선다.
    static let cell: CGFloat = 34
    static var boardSize: CGSize { CGSize(width: cell * CGFloat(TankConst.cols), height: cell * CGFloat(TankConst.rows)) }
    /// 판 상자 안 판의 왼쪽 위.
    static var boardOrigin: CGPoint {
        CGPoint(x: ((boardBoxSize.width - boardSize.width) / 2).rounded(), y: ((boardBoxSize.height - boardSize.height) / 2).rounded())
    }
    /// 1u 의 pt.
    static var pointsPerUnit: CGFloat { cell / CGFloat(TankConst.cell) }

    /// 판 상자 안 한 점(pt) → 판 u(0 쪽 버림 · NaN · 무한 안전 — `TankBoardGeometry.clampedInt` 한 곳).
    static func units(_ p: CGPoint) -> (x: Int, y: Int) {
        (TankBoardGeometry.clampedInt(Double((p.x - boardOrigin.x) / pointsPerUnit)),
         TankBoardGeometry.clampedInt(Double((p.y - boardOrigin.y) / pointsPerUnit)))
    }

    /// 판 u → 판 상자 안 한 점(pt).
    static func point(x: Double, y: Double) -> CGPoint {
        CGPoint(x: boardOrigin.x + CGFloat(x) * pointsPerUnit, y: boardOrigin.y + CGFloat(y) * pointsPerUnit)
    }
}

/// 시작 · 결과 카드의 자리와 단추 칸(판 상자 좌표). 카드는 누름을 받지 않고(`allowsHitTesting(false)`), 판의 클릭 하나가
/// 이 표로 어느 단추에 들었는지 가른다 — 단추 밖 클릭 · 스페이스는 **기본 = 이어하기**(설계서 §6). 그림과 판정이 같은 표를 읽는다.
@MainActor
enum TankCardLayout {
    static let size = CGSize(width: MiniGameCardChrome.width, height: 186)
    static var origin: CGPoint {
        CGPoint(x: ((TankMacLayout.boardBoxSize.width - size.width) / 2).rounded(),
                y: ((TankMacLayout.boardBoxSize.height - size.height) / 2).rounded())
    }
    static let sidePadding: CGFloat = 18
    static let bottomPadding: CGFloat = 14
    static let buttonHeight: CGFloat = 28
    static let buttonSpacing: CGFloat = 8

    /// 단추 칸(열린 이어하기 자리가 없으면 한 칸 — '처음부터'와 같다).
    static func buttonRects(checkpoint: Int) -> [(button: TankStartChoice.Button, rect: CGRect)] {
        let y = origin.y + size.height - bottomPadding - buttonHeight
        let inner = size.width - sidePadding * 2
        guard TankStartChoice.checkpoint(stored: checkpoint) > 1 else {
            return [(.fromStart, CGRect(x: origin.x + sidePadding, y: y, width: inner, height: buttonHeight))]
        }
        let w = (inner - buttonSpacing) / 2
        return [(.fromStart, CGRect(x: origin.x + sidePadding, y: y, width: w, height: buttonHeight)),
                (.fromCheckpoint, CGRect(x: origin.x + sidePadding + w + buttonSpacing, y: y, width: w, height: buttonHeight))]
    }

    /// 판 상자 안 한 점이 든 단추(없으면 nil).
    static func hit(_ p: CGPoint, checkpoint: Int) -> TankStartChoice.Button? {
        buttonRects(checkpoint: checkpoint).first { $0.rect.contains(p) }?.button
    }

    /// 카드에 **그리는** 단추 칸. 그룹이 막았으면 '지금은 할 수 없어요' 한 칸이 폭을 다 쓴다(12-07 검토 — 이어하기 자리가 열린
    /// 계정이 막히면 반 폭 단추 + 보이지 않는 오른쪽 칸이 남았다). 막힌 카드는 클릭이 판을 안 켜므로 판정 표와 갈려도 된다.
    static func drawnButtons(checkpoint: Int, blocked: Bool) -> [(button: TankStartChoice.Button, rect: CGRect)] {
        buttonRects(checkpoint: blocked ? 1 : checkpoint)
    }
}

/// 순위 덮개(허브의 `showsTankRanks`)가 떠 있는 동안 판으로 가는 입력의 규칙(12-07 검토 — 순수 판정, 허브는 이것만 부른다).
///
/// 덮개는 판 상자의 오른쪽 2/3 를 가리고 나머지를 어둡게 덮는다. 그 뒤에서 판이 돌면 사람은 못 보는 채 맞는다. 고친 세 길:
///  ① 3-2-1(`.resuming`) 중에 열어도 멈춘다 — 전에는 `isFrozen` 이 참이라 그냥 열려 카운트다운이 덮개 뒤에서 끝나 판이 돌았다.
///  ② 덮개가 뜬 동안 게임 창으로 간 ESC 는 **덮개를 닫는다** — 전에는 정지를 풀어(3-2-1) 덮개 뒤에서 판이 돌았다.
///  ③ 덮개가 뜬 동안 스페이스는 판에 안 간다 — 전에는 시작 · 결과 카드에서 덮개 뒤로 새 판을 켰다.
enum TankRankSheetGate {
    /// [순위 보기 ›] 를 열 때 옮길 정지 상태(nil = 그대로). 도는 판은 정지 카드로, 3-2-1 도 정지 카드로 되돌린다.
    static func pauseOnOpen(isPlaying: Bool, pause: MiniGamePauseState) -> MiniGamePauseState? {
        guard isPlaying else { return nil }
        switch pause {
        case .none, .resuming: return .paused
        case .paused: return nil
        }
    }

    /// 덮개가 떠 있고 ESC 가 게임 창으로 갔으면 참 — 그 ESC 는 덮개를 닫고 정지 · 재개에는 안 간다.
    static func escapeClosesSheet(showsSheet: Bool, belongsToGame: Bool) -> Bool { showsSheet && belongsToGame }

    /// 스페이스가 판(지뢰 · 시작)으로 가는가 — 덮개가 떠 있으면 안 간다.
    static func spaceReachesBoard(showsSheet: Bool) -> Bool { !showsSheet }
}

/// 마우스 누름 걸쇠 — 누름 하나에 클릭(발사 · 시작) 한 번, 그 뒤 끌기는 겨눔만.
///
/// 12-07 검토: 전에는 `@State Bool` 하나를 `onEnded` 가 풀었다. 그런데 뗌 없이 온 다음 마우스 다운에는 SwiftUI 가 앞 제스처의
/// `onEnded` 를 부르지 않는다(체스 판 실측 2026-10-12 — `ChessPlayBoard.isPressing` 주석). 그러면 걸쇠가 잠긴 채 남아 **다음
/// 클릭 한 번이 사라졌다**(발사 안 됨 · 시작 카드가 안 눌림). 이제 누름의 **시작점**으로 가른다 — 한 제스처 안에서는 시작점이 그대로이고,
/// 새 누름은 시작점이 다르다. 뗌이 사라진 채 **같은 점**을 또 누르는 경우만 남는다(그때도 그다음 누름은 산다).
struct TankPressLatch: Equatable {
    private(set) var start: CGPoint?

    /// 제스처 변화 하나. 새 누름이면 참(클릭 한 번), 같은 누름의 끌기면 거짓.
    mutating func changed(start s: CGPoint) -> Bool {
        guard start != s else { return false }
        start = s
        return true
    }

    /// 뗌.
    mutating func ended() { start = nil }
}

/// 받은 그림을 칸에 놓는 자리(12-07 검토). 그림 받기 검사는 비율을 넉넉히 받는다(0.4~2.5 — 그림 갈래가 아직 자르지 않아 정확한
/// 비를 모른다). 그 그림을 정사각 칸에 그대로 늘려 그리면 찌그러진다 — 그래서 **비율 그대로 칸 안에**(가운데) 놓는다.
/// 바닥 한 장만 판을 **빈틈없이 덮는다**(넘치는 쪽은 판 모양으로 잘린다 — 바닥에 틈이 보이면 안 된다).
enum TankSpriteFit {
    static func fit(_ image: CGSize, in rect: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, rect.width > 0, rect.height > 0 else { return rect }
        let k = min(rect.width / image.width, rect.height / image.height)
        return centered(CGSize(width: image.width * k, height: image.height * k), in: rect)
    }

    static func fill(_ image: CGSize, in rect: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, rect.width > 0, rect.height > 0 else { return rect }
        let k = max(rect.width / image.width, rect.height / image.height)
        return centered(CGSize(width: image.width * k, height: image.height * k), in: rect)
    }

    private static func centered(_ size: CGSize, in rect: CGRect) -> CGRect {
        CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
    }
}

// MARK: - 색(두 모드 — 구성은 한 벌)

private func tankHex(_ v: UInt32, _ alpha: Double = 1) -> Color {
    Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: alpha)
}

/// 탱크 · 포탄 · 지뢰 · 블록의 색(설계서 v0.2 §1 · §2 값 그대로 — 두 모드 같다. 그림 자체의 색이다).
enum TankColors {
    static let meHull = tankHex(0x8A72E6)
    static let meTrack = tankHex(0x463494)
    static let meTread = tankHex(0x6E5AD0)
    static let meTurret = tankHex(0x9C88EE)
    static let meBarrel = tankHex(0x6E5AD0)
    static let meRider = tankHex(0xBAA3FF)
    static let enHull = tankHex(0x2E9A80)
    static let enTrack = tankHex(0xF3E4CC)
    static let enTread = tankHex(0xC9B79A)
    static let enOutline = tankHex(0x13493C)
    static let enTurret = tankHex(0x38AE92)
    static let enBarrel = tankHex(0x237D68)
    static let enRider = tankHex(0xFFC978)
    static let shellMe = tankHex(0xDCD0FF)
    static let shellEn = tankHex(0xFF8A2B)
    static let shellEnEdge = tankHex(0x8A3D0B)
    static let mine = tankHex(0xD8394A)
    static let cream = tankHex(0xF3E4CC)
    static let shield = tankHex(0xEADFC8)
    static let shieldEdge = tankHex(0xA89878)
    static let sand = tankHex(0xE8CFA0)
    static let sandSide = tankHex(0xC9A672)
    static let crack = tankHex(0xA98552)
    static let caramel = tankHex(0xB9853F)
    static let alert = tankHex(0xFFD24A)
    static let stamp = tankHex(0xE0475A)
}

/// 모드마다 갈리는 색 · 질감(바닥 · 안 깨지는 블록 · 상자 · 글자). 어두운 바탕은 남색 그대로(#262B38), 밝은 바탕은 라벤더 안개.
struct TankPalette {
    let isDark: Bool

    init(_ scheme: ColorScheme) { isDark = scheme == .dark }

    var floor: Color { isDark ? tankHex(0x262B38) : tankHex(0xECE8F6) }
    /// 바닥 질감(위가 살짝 밝고 아래가 살짝 어둡다 — 점토 판의 빛).
    var floorTop: Color { isDark ? Color.white.opacity(0.045) : Color.white.opacity(0.55) }
    var floorBottom: Color { isDark ? Color.black.opacity(0.18) : tankHex(0x8E84B8, 0.12) }
    /// 판 상자 = 바닥 한 판(시안 그대로 — 둘레 여백도 같은 바닥이다). 포탄이 튕기는 판 끝은 아주 옅은 선 하나로만 보인다.
    var boardBox: Color { floor }
    var boardBoxStroke: Color { isDark ? Color.white.opacity(0.10) : tankHex(0x9C93C2, 0.45) }
    var playEdge: Color { isDark ? Color.white.opacity(0.06) : tankHex(0x8E84B8, 0.22) }
    var solidTop: Color { isDark ? tankHex(0x68739A) : tankHex(0x9AA3C6) }
    var solidSide: Color { isDark ? tankHex(0x56607E) : tankHex(0x7C86AA) }
    var solidShine: Color { isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.45) }
    var blockShadow: Color { isDark ? Color.black.opacity(0.32) : tankHex(0x5B5389, 0.18) }
    var sticky: Color { isDark ? TankColors.caramel.opacity(0.55) : TankColors.caramel.opacity(0.45) }
    var panel: Color { isDark ? tankHex(0x1E222D) : tankHex(0xF7F5FC) }
    var panelStroke: Color { isDark ? Color.white.opacity(0.10) : tankHex(0x9C93C2, 0.40) }
    var chip: Color { isDark ? Color.white.opacity(0.06) : tankHex(0x8A72E6, 0.08) }
    var chipStroke: Color { isDark ? Color.white.opacity(0.14) : tankHex(0x8A72E6, 0.28) }
    var text: Color { isDark ? Color.white.opacity(0.94) : tankHex(0x272238) }
    var subtext: Color { isDark ? Color.white.opacity(0.62) : tankHex(0x655E80) }
    var faint: Color { isDark ? Color.white.opacity(0.22) : tankHex(0x655E80, 0.30) }
    var accent: Color { isDark ? CheckTheme.accent : tankHex(0x2F6FD6) }
    var warn: Color { isDark ? CheckTheme.danger : tankHex(0xD23A4A) }
    var good: Color { isDark ? CheckTheme.working : tankHex(0x1F9A63) }
    var card: Color { isDark ? tankHex(0x2B2F3E, 0.97) : tankHex(0xFFFFFF, 0.97) }
    var cardStroke: Color { isDark ? Color.white.opacity(0.16) : tankHex(0x9C93C2, 0.5) }
    var dim: Color { isDark ? Color.black.opacity(0.30) : tankHex(0x3B3360, 0.18) }
    var keycap: Color { isDark ? tankHex(0xE9E4FA) : tankHex(0xFFFFFF) }
    var keycapText: Color { tankHex(0x2A2540) }
}

// MARK: - 아잉이(해치에서 내민 얼굴 — 미니게임 공통 아잉 그림)

/// 탄 아잉이. 나 = 공통 아잉 그림(연보라) 그대로, 동료 = 같은 그림의 보랏빛만 살구(#FFC978)로 한 번 돌려 캐시한다.
@MainActor
enum TankRiderArt {
    private static var enemyCache: NSImage??

    static func me(hurt: Bool) -> NSImage? {
        CheckMascotAssets.image(for: hurt ? .negative : .neutral, characterID: CharacterCatalog.builtInAingID)
    }

    static func enemy() -> NSImage? {
        if let cached = enemyCache { return cached }
        let made = me(hurt: false).flatMap(apricot)
        enemyCache = .some(made)
        return made
    }

    /// 보랏빛(색상 0.62~0.86 · 채도 0.12 위 · 밝기 0.35 위)만 살구 색상으로 옮긴다 — 눈 · 입(어두움) · 볼(분홍)은 그대로.
    static func apricot(_ image: NSImage) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let made: CGImage? = px.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let p = raw.bindMemory(to: UInt8.self)
            for i in stride(from: 0, to: w * h * 4, by: 4) {
                let a = Double(p[i + 3])
                guard a > 8 else { continue }
                let r = Double(p[i]) / a, g = Double(p[i + 1]) / a, b = Double(p[i + 2]) / a
                let hsv = Self.hsv(r, g, b)
                guard hsv.s > 0.12, hsv.v > 0.35, hsv.h > 0.62, hsv.h < 0.86 else { continue }
                let rgb = Self.rgb(h: 0.112, s: min(1, hsv.s * 1.25 + 0.10), v: min(1, hsv.v * 1.02))
                p[i] = UInt8(max(0, min(255, (rgb.r * a).rounded())))
                p[i + 1] = UInt8(max(0, min(255, (rgb.g * a).rounded())))
                p[i + 2] = UInt8(max(0, min(255, (rgb.b * a).rounded())))
            }
            return ctx.makeImage()
        }
        _ = px
        guard let made else { return nil }
        return NSImage(cgImage: made, size: image.size)
    }

    static func hsv(_ r: Double, _ g: Double, _ b: Double) -> (h: Double, s: Double, v: Double) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }

    static func rgb(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
        let i = Int(h * 6) % 6
        let f = h * 6 - Double(Int(h * 6))
        let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
        switch i {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}

/// 판 위 십자 커서(놀이 중에만 — 설계서 §7.1 ④). 쌓기(push)와 빼기(pop)가 짝을 잃지 않게 한 깃발로만 다룬다.
@MainActor
enum TankCursor {
    private(set) static var pushed = false

    static func set(_ on: Bool) {
        guard on != pushed else { return }
        if on { NSCursor.crosshair.push() } else { NSCursor.pop() }
        pushed = on
    }
}

// MARK: - 잎 뷰

/// 상태 칸 아래쪽(순위 한 줄 · 최고 · 제출 안내) — 허브가 스토어에서 읽어 넘긴다(잎 뷰는 스토어를 안 읽는다).
struct TankSideInfo: Equatable, Sendable {
    /// "오늘 3위" · "오늘 기록 없음".
    var rankLine: String
    var hasRank: Bool
    /// "최고 13번째 판 · 1:23.4" · 깬 판이 없으면 "최고 깬 판 없음"(아이폰 머리 줄 `GamesMiniGameText.bestLine` 과 같은 글 — 12-08 세 기기 맞춤).
    var bestLine: String

    /// 최고 한 줄 — 0 점도 `TankScoreText.score` 의 '깬 판 없음' 을 그대로 쓴다(맥만 '최고 기록 없음' 이던 것을 아이폰 글로 하나).
    static func bestLine(_ best: Int) -> String { "최고 " + TankScoreText.score(best) }
    /// 점수를 못 올렸을 때 한 줄(있으면 조작 안내 자리를 빌린다 — 허브 하단 스트립과 같은 규약).
    var notice: String?
}

/// 탱크 판 + 상태 칸(672 × 400). 규칙은 `TankScreen` 에 맡긴다.
///
/// 프레임 루프는 `TimelineView(.animation(paused:))` 하나뿐 — 판이 돌 때만 돌고 시작 · 결과 카드와 허브 일시정지에서 멈춘다(유휴 0%).
/// 마우스(겨눔 · 클릭)는 이 뷰가 직접 받는다 — 판 좌표를 아는 것이 이 뷰뿐이고, 겨눔을 허브 상태로 올리면 마우스가 움직일 때마다
/// 창 전체가 다시 그려진다. 키보드(이동 · 지뢰)는 허브의 `MiniGameInput` 으로 온다(엄격한 키 게이트 · 출구마다 놓기는 허브 몫).
struct TankGameView: View {
    let host: MiniGameHost
    let input: MiniGameInput
    /// 열린 이어하기 자리(1 · 6 · 11 · 16).
    let checkpoint: Int
    /// 시작 카드 막힘 까닭(자물쇠 · 시작 막음). 〔GGL v2 · 12-11〕 탱크는 혼자뿐이라 그룹이 막지 않아 앱은 늘 nil 을 준다.
    let blockReason: String?
    let side: TankSideInfo
    let onCheckpoint: (Int) -> Void
    let onShowRanks: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var screen: TankScreen
    @State private var lastTick: Date?
    /// 마우스 다운 걸쇠(DragGesture minimumDistance 0 의 onChanged 는 누르는 동안 계속 온다 — 첫 번만 클릭이다).
    /// 뗌이 사라져도 다음 누름이 살게 시작점으로 가른다(`TankPressLatch`).
    @State private var press = TankPressLatch()

    init(host: MiniGameHost, input: MiniGameInput, checkpoint: Int, blockReason: String?, side: TankSideInfo,
         onCheckpoint: @escaping (Int) -> Void = { _ in }, onShowRanks: @escaping () -> Void = {},
         initialScreen: TankScreen? = nil) {
        self.host = host
        self.input = input
        self.checkpoint = checkpoint
        self.blockReason = blockReason
        self.side = side
        self.onCheckpoint = onCheckpoint
        self.onShowRanks = onShowRanks
        _screen = State(initialValue: initialScreen ?? TankScreen(readyAt: checkpoint))
    }

    /// 판마다 새 씨앗(규칙은 씨앗으로만 갈린다 — 같은 씨앗 · 같은 입력이면 같은 판).
    static func newSeed() -> UInt64 { UInt64.random(in: 1...UInt64.max) }

    var body: some View {
        let palette = TankPalette(scheme)
        HStack(alignment: .top, spacing: TankMacLayout.columnSpacing) {
            board(palette)
                .frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                // 클라우드 맥 실제 조작 시험 때만(`CheckPlayProbe`) 판 상자의 창 안 자리를 잰다 — 평소엔 아무것도 안 붙는다.
                .background { if CheckPlayProbe.isOn { CheckPlayProbeFrameReader() } }
            TankStatusColumn(hud: screen.hud, side: side, isDark: palette.isDark, onShowRanks: onShowRanks)
                .equatable()
                .frame(width: TankMacLayout.statusWidth, height: TankMacLayout.areaSize.height)
        }
        .frame(width: TankMacLayout.areaSize.width, height: TankMacLayout.areaSize.height, alignment: .topLeading)
        .onChange(of: input.tankMoveBits) { _, _ in applyKeys(mineDelta: 0) }
        .onChange(of: input.tankMineCount) { old, new in applyKeys(mineDelta: new &- old) }
        .onChange(of: host.interruptToken) { _, _ in
            var next = screen
            let notes = next.interrupt()
            if next != screen { screen = next }
            dispatch(notes)
            TankCursor.set(false)
        }
        .onChange(of: host.isPaused) { _, paused in
            guard paused else { return }
            // 정지에 들어가면 눌림 · 남은 누름을 버린다(재개 뒤 저절로 움직이거나 쏘지 않게). 커서도 내린다.
            var next = screen
            next.releaseAll()
            if next != screen { screen = next }
            lastTick = nil
            TankCursor.set(false)
        }
        .onChange(of: checkpoint) { _, open in
            var next = screen
            next.showReady(at: open)
            if next != screen { screen = next }
        }
        .onDisappear { TankCursor.set(false) }
        // 시험 기록(`CheckPlayProbe` — 인자가 없으면 곧바로 돌아간다): 판이 멈춘 단계(시작 · 결과)는 프레임이 안 돌아 여기서 적는다.
        .onChange(of: screen.engine.phase) { _, _ in CheckPlayProbe.noteTank(screen.engine) }
        .onReceive(CheckPlayProbe.ticker) { now in CheckPlayProbe.noteTank(screen.engine, now: now) }
    }

    // MARK: 판

    private func board(_ palette: TankPalette) -> some View {
        let sprites = TankArt.current.sprites()
        let meRider = TankRiderArt.me(hurt: screen.phase == .hit).map { Image(nsImage: $0) }
        let enemyRider = TankRiderArt.enemy().map { Image(nsImage: $0) }
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: host.refreshHz),
                                       paused: !screen.isRunning || host.isPaused)) { context in
            ZStack(alignment: .topLeading) {
                Canvas(rendersAsynchronously: false) { ctx, _ in
                    TankBoardPainter(screen: screen, palette: palette, sprites: sprites,
                                     meRider: meRider, enemyRider: enemyRider, reduceMotion: host.reduceMotion).draw(&ctx)
                }
                TankBoardOverlay(screen: screen, palette: palette, checkpoint: checkpoint, blockReason: blockReason,
                                 howToPlay: MiniGameKind.tank.howToPlay)
                    .allowsHitTesting(false)
            }
            .onChange(of: context.date) { _, now in tick(now) }
        }
        .background(shape.fill(palette.boardBox))
        .clipShape(shape)
        .overlay(shape.stroke(palette.boardBoxStroke, lineWidth: 1))
        .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.12), radius: 10, y: 4)
        .contentShape(Rectangle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let p): hover(p)
            case .ended: TankCursor.set(false)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    var next = press
                    let isNewPress = next.changed(start: value.startLocation)
                    if next != press { press = next }
                    if isNewPress {
                        click(at: value.startLocation)
                    } else {
                        // 누른 채 끌면 겨눔만 따라간다(마우스를 누르고 있는 동안은 hover 가 안 온다).
                        hover(value.location)
                    }
                }
                .onEnded { _ in press.ended() }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(CheckPlayProbe.tankBoardID)
        // 시험 때만 이름에도 상태 글을 싣는다 — 맥에서는 묶음 칸의 값이 XCUITest 에 안 닿을 때가 있다(12-22 클라우드 실행).
        .accessibilityLabel(CheckPlayProbe.isOn
            ? CheckPlayProbe.tankState(screen.engine)
            : "\(MiniGameKind.tank.title) 판 — \(MiniGameKind.tank.controlHint)로 조작")
        .accessibilityValue(TankBoardOverlay.accessibilityValue(screen: screen, blockReason: blockReason))
    }

    // MARK: 입력

    private func hover(_ p: CGPoint) {
        let live = screen.isRunning && !host.isPaused
        TankCursor.set(live)
        guard live else { return }
        let u = TankMacLayout.units(p)
        guard screen.aimX != u.x || screen.aimY != u.y else { return }
        screen.hover(x: u.x, y: u.y, frozen: false)
    }

    private func click(at p: CGPoint) {
        let u = TankMacLayout.units(p)
        let hit = screen.isRunning ? nil : TankCardLayout.hit(p, checkpoint: checkpoint)
        var next = screen
        let notes = next.click(x: u.x, y: u.y, hit: hit, checkpoint: checkpoint, frozen: host.isPaused,
                               seed: Self.newSeed(), best: host.bestScore, blocked: blockReason != nil)
        if next != screen { screen = next }
        dispatch(notes)
    }

    private func applyKeys(mineDelta: Int) {
        var next = screen
        let notes = next.keys(moveBits: input.tankMoveBits, mineDelta: mineDelta, checkpoint: checkpoint, frozen: host.isPaused,
                              seed: Self.newSeed(), best: host.bestScore, blocked: blockReason != nil)
        if next != screen { screen = next }
        dispatch(notes)
    }

    private func tick(_ now: Date) {
        // 프로브는 가드 앞 — 재는 것이 '프레임 루프가 돌았는가'다(다른 잎 뷰와 같다).
        MiniGameFrameProbe.note()
        guard screen.isRunning, !host.isPaused else { lastTick = nil; return }
        // 클라우드 맥 실제 조작 시험 기록(`CheckPlayProbe` — 인자가 없으면 곧바로 돌아간다). 멈춘 단계는 아래 단계 바뀜이 적는다.
        CheckPlayProbe.noteTank(screen.engine, now: now)
        defer { lastTick = now }
        guard let last = lastTick else { return }
        dispatch(screen.frame(dt: now.timeIntervalSince(last), frozen: host.isPaused))
    }

    private func dispatch(_ notes: [TankScreenNote]) {
        for note in notes {
            switch note {
            case .playing(let playing):
                // 새 판 첫 프레임은 앞 판이 끝난 시각을 물려받지 않는다.
                lastTick = nil
                if !playing { TankCursor.set(false) }
                host.onPlayingChanged(playing)
            case .score(let score):
                host.onScoreChanged(score)
            case .finished(let score):
                host.onFinished(score)
            case .checkpoint(let stage):
                onCheckpoint(stage)
            }
        }
    }
}

// MARK: - 판 그리기

/// 판 한 장(Canvas). 판 상자 좌표에서 그린다(판 왼쪽 위 = `TankMacLayout.boardOrigin`).
struct TankBoardPainter {
    let screen: TankScreen
    let palette: TankPalette
    let sprites: TankSprites
    let meRider: Image?
    let enemyRider: Image?
    let reduceMotion: Bool

    private var cell: CGFloat { TankMacLayout.cell }
    /// 그리는 엔진. 시작 카드(아직 판을 안 깔았다)에서는 고른 시작 판을 **깔아 본 모습**을 카드 뒤에 보여 준다.
    private let engine: TankEngine
    /// 시작 카드의 미리 보기인가(그때는 보간할 앞 틱이 없다 — 엔진 자리 그대로 그린다).
    private let isPreview: Bool

    init(screen: TankScreen, palette: TankPalette, sprites: TankSprites, meRider: Image?, enemyRider: Image?, reduceMotion: Bool = false) {
        self.screen = screen
        self.palette = palette
        self.sprites = sprites
        self.meRider = meRider
        self.enemyRider = enemyRider
        self.reduceMotion = reduceMotion
        isPreview = screen.phase == .ready
        engine = Self.displayEngine(screen)
    }

    /// 시작 카드면 그 시작 판을 한 번 깔아 본 엔진, 아니면 화면의 엔진 그대로.
    static func displayEngine(_ screen: TankScreen) -> TankEngine {
        guard screen.phase == .ready else { return screen.engine }
        var preview = TankEngine(seed: 0, startStage: screen.engine.startStage)
        preview.start()
        return preview
    }

    private func drawPosition(slot: Int) -> (x: Double, y: Double) {
        guard !isPreview else { return (Double(engine.tanks[slot].x), Double(engine.tanks[slot].y)) }
        return screen.game.drawPosition(slot: slot)
    }

    func draw(_ ctx: inout GraphicsContext) {
        let o = TankMacLayout.boardOrigin
        let size = TankMacLayout.boardSize
        let boardRect = CGRect(origin: o, size: size)
        let boardShape = Path(roundedRect: boardRect, cornerRadius: 10, style: .continuous)
        // 바닥 — 무늬 없음(v0.2 §1). 질감은 위 · 아래 빛 하나. 받은 바닥 그림은 한 장(어두운 남색)이라 **어두운 모드에서만** 쓴다 —
        // 밝은 모드는 라벤더 안개 단색이다(두 모드는 색 · 질감만 다르다 — 바닥 그림 한 장이 두 모드를 같은 색으로 만들면 안 된다).
        if palette.isDark, let floor = sprites[.floor] {
            ctx.drawLayer { layer in
                layer.clip(to: boardShape)
                layer.draw(Image(nsImage: floor), in: TankSpriteFit.fill(floor.size, in: boardRect))
            }
        } else {
            ctx.fill(boardShape, with: .color(palette.floor))
            ctx.fill(boardShape, with: .linearGradient(Gradient(colors: [palette.floorTop, .clear, palette.floorBottom]),
                                                       startPoint: CGPoint(x: o.x, y: o.y), endPoint: CGPoint(x: o.x, y: o.y + size.height)))
        }
        ctx.stroke(boardShape, with: .color(palette.playEdge), lineWidth: 1)
        drawSticky(&ctx)
        drawCells(&ctx)
        drawMines(&ctx)
        // 동료 먼저, 나는 맨 위.
        for slot in engine.tanks.indices.reversed() where slot != 0 && engine.tanks[slot].alive {
            drawTank(&ctx, slot: slot)
        }
        if let me = engine.tanks.first, me.alive || engine.phase == .hit { drawTank(&ctx, slot: 0) }
        drawShells(&ctx)
        drawEffects(&ctx)
    }

    private func cellRect(_ c: Int) -> CGRect {
        let o = TankMacLayout.boardOrigin
        return CGRect(x: o.x + CGFloat(c % TankConst.cols) * cell, y: o.y + CGFloat(c / TankConst.cols) * cell, width: cell, height: cell)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint { TankMacLayout.point(x: x, y: y) }

    // MARK: 바닥 위

    private func drawSticky(_ ctx: inout GraphicsContext) {
        for f in engine.sticky {
            let r = cellRect(f.cell).insetBy(dx: 3, dy: 3)
            // 마지막 1초는 옅어진다.
            let fade = min(1, Double(f.left) / Double(TankConst.ticksPerSecond))
            if let img = sprites[.stickyFloor] {
                var layer = ctx
                layer.opacity = fade
                layer.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r))
                continue
            }
            let blob = Path(roundedRect: r, cornerRadius: 9, style: .continuous)
            ctx.fill(blob, with: .color(palette.sticky.opacity(fade)))
            let shine = Path(ellipseIn: CGRect(x: r.minX + r.width * 0.18, y: r.minY + r.height * 0.18, width: r.width * 0.32, height: r.height * 0.18))
            ctx.fill(shine, with: .color(Color.white.opacity(0.22 * fade)))
        }
    }

    private func drawCells(_ ctx: inout GraphicsContext) {
        let cells = engine.cells
        for c in cells.indices {
            switch cells[c] {
            case 1, 3: drawSolid(&ctx, c, bar: false)
            case 2: drawSolid(&ctx, c, bar: true)
            case 4: drawBreakable(&ctx, c, placing: false)
            case 5: drawBreakable(&ctx, c, placing: true)
            default: break
            }
        }
    }

    /// 안 깨지는 블록 — 남회색 옆면 + 밝은 윗면. 막대(K)는 이웃 K 쪽으로 이어 그린다(1~4칸 막대 하나).
    /// 그림이 있으면 막대 칸마다 끝 · 가운데 조각을 고르고 돌리거나 거울로 뒤집는다(TankBarRule — 세 기기 같은 규칙).
    private func drawSolid(_ ctx: inout GraphicsContext, _ c: Int, bar: Bool) {
        var r = cellRect(c).insetBy(dx: 2, dy: 2)
        if bar, let mid = sprites[.barSolidMid], let p = TankBarRule.piece(cells: engine.cells, at: c) {
            switch p.shape {
            case .single:
                if let img = sprites[.blockSolid] {
                    ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: cellRect(c)))
                    return
                }
            case .end:
                drawBarPiece(&ctx, Image(nsImage: sprites[.barSolidEnd] ?? mid), p, in: cellRect(c))
                return
            case .mid:
                drawBarPiece(&ctx, Image(nsImage: mid), p, in: cellRect(c))
                return
            }
        }
        if bar {
            let x = c % TankConst.cols, y = c / TankConst.cols
            let cells = engine.cells
            func isBar(_ dx: Int, _ dy: Int) -> Bool {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, nx < TankConst.cols, ny >= 0, ny < TankConst.rows else { return false }
                return cells[ny * TankConst.cols + nx] == 2
            }
            if isBar(-1, 0) { r.origin.x -= 2; r.size.width += 2 }
            if isBar(1, 0) { r.size.width += 2 }
            if isBar(0, -1) { r.origin.y -= 2; r.size.height += 2 }
            if isBar(0, 1) { r.size.height += 2 }
        } else if let img = sprites[.blockSolid] {
            ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: cellRect(c)))
            return
        }
        ctx.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 2.5), cornerRadius: 7, style: .continuous), with: .color(palette.blockShadow))
        ctx.fill(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(palette.solidSide))
        let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4)
        ctx.fill(Path(roundedRect: top, cornerRadius: 6, style: .continuous), with: .color(palette.solidTop))
        let shine = Path(roundedRect: CGRect(x: top.minX + 4, y: top.minY + 3, width: max(0, top.width - 8), height: 3), cornerRadius: 1.5)
        ctx.fill(shine, with: .color(palette.solidShine))
    }

    /// 막대 조각 한 칸: 칸 가운데로 옮겨 (세로면 시계 방향 90° · 끝이면 거울) 그린다. 이어지는 쪽은 이음매가 안 보이게 조금 넓힌다.
    private func drawBarPiece(_ ctx: inout GraphicsContext, _ image: Image, _ p: TankBarPiece, in cell: CGRect) {
        var layer = ctx
        layer.translateBy(x: cell.midX, y: cell.midY)
        if p.vertical {
            if p.flip { layer.scaleBy(x: 1, y: -1) }
            layer.rotate(by: .degrees(90))
        } else if p.flip {
            layer.scaleBy(x: -1, y: 1)
        }
        let o = CGFloat(TankBarRule.seamOverlap)
        let l = -cell.width / 2 - (p.joinsImageLeft ? o : 0)
        let rr = cell.width / 2 + (p.joinsImageRight ? o : 0)
        layer.draw(image, in: CGRect(x: l, y: -cell.height / 2, width: rr - l, height: cell.height))
    }

    /// 깨지는 블록 — 모래색 · 금 하나. 놓는 중(5)은 옅게 + 점선 테.
    private func drawBreakable(_ ctx: inout GraphicsContext, _ c: Int, placing: Bool) {
        let r = cellRect(c).insetBy(dx: 2, dy: 2)
        var layer = ctx
        if placing { layer.opacity = 0.45 }
        if let img = sprites[.blockBreak] {
            layer.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: cellRect(c)))
        } else {
            layer.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 2.5), cornerRadius: 7, style: .continuous), with: .color(palette.blockShadow))
            layer.fill(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(TankColors.sandSide))
            let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4)
            layer.fill(Path(roundedRect: top, cornerRadius: 6, style: .continuous), with: .color(TankColors.sand))
            var crack = Path()
            crack.move(to: CGPoint(x: top.minX + top.width * 0.34, y: top.minY + top.height * 0.12))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.50, y: top.minY + top.height * 0.40))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.42, y: top.minY + top.height * 0.58))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.56, y: top.minY + top.height * 0.80))
            layer.stroke(crack, with: .color(TankColors.crack), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        if placing {
            ctx.stroke(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(TankColors.sandSide),
                       style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
        }
    }

    private func drawMines(_ ctx: inout GraphicsContext) {
        let tick = engine.tickNo
        for m in engine.mines where !m.dead {
            let p = point(Double(m.x), Double(m.y))
            let radius = CGFloat(TankConst.mineHalf) * TankMacLayout.pointsPerUnit
            // 불빛: 째깍(0.5초마다) · 마지막 1초 빨리(0.1초마다).
            let last = m.fuse <= TankConst.mineLastSecond
            let lightOn = reduceMotion ? true : (last ? (tick / 6) % 2 == 0 : (tick / 30) % 2 == 0)
            let kind: TankArt.Kind = m.fuse > TankConst.mineFuse - 30 ? .mine0 : (last ? .mine2 : .mine1)
            let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            if let img = sprites[kind] {
                ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: disc.insetBy(dx: -2, dy: -2)))
                continue
            }
            ctx.fill(Path(ellipseIn: disc.offsetBy(dx: 0, dy: 2)), with: .color(palette.blockShadow))
            ctx.fill(Path(ellipseIn: disc), with: .color(TankColors.mine))
            ctx.stroke(Path(ellipseIn: disc.insetBy(dx: 1.5, dy: 1.5)), with: .color(TankColors.cream), lineWidth: 2)
            let core = disc.insetBy(dx: radius * 0.62, dy: radius * 0.62)
            ctx.fill(Path(ellipseIn: core), with: .color(lightOn ? TankColors.cream : TankColors.mine.opacity(0.6)))
            if lightOn && last {
                ctx.fill(Path(ellipseIn: core.insetBy(dx: -3, dy: -3)), with: .color(TankColors.cream.opacity(0.35)))
            }
        }
    }

    // MARK: 탱크

    private func drawTank(_ ctx: inout GraphicsContext, slot: Int) {
        let t = engine.tanks[slot]
        let isMe = slot == 0
        let pos = drawPosition(slot: slot)
        let p = point(pos.x, pos.y)
        let scale: CGFloat = t.kind == .boss ? 1.33 : 1
        let s = cell * 0.94 * scale
        let hull = (isPreview ? nil : screen.hullAngles[slot]) ?? (isMe ? -Double.pi / 2 : TankScreen.axisAngle(ofAim: t.aim))
        let aim = TankScreen.angle(ofAim: t.aim)
        var layer = ctx
        // 큰 탱크 무적: 깜빡.
        if t.kind == .boss, t.invuln > 0, !reduceMotion, (engine.tickNo / 5) % 2 == 0 { layer.opacity = 0.5 }
        layer.translateBy(x: p.x, y: p.y)
        // 맞음(1.25초): 내 탱크가 납작해진다.
        if isMe, engine.phase == .hit { layer.scaleBy(x: 1.12, y: 0.72) }
        // 그림자.
        layer.fill(Path(ellipseIn: CGRect(x: -s * 0.48, y: -s * 0.40 + 3, width: s * 0.96, height: s * 0.86)),
                   with: .color(palette.blockShadow))
        // 차체(이동 방향).
        var hullLayer = layer
        hullLayer.rotate(by: .radians(hull + Double.pi / 2))
        drawHull(&hullLayer, s: s, isMe: isMe, kind: t.kind)
        // 방패(방패 방향 — 차체 · 포탑과 따로).
        if t.kind == .shield {
            var shieldLayer = layer
            shieldLayer.rotate(by: .radians(TankScreen.angle(ofAim: t.shieldDir) + Double.pi / 2))
            let r = CGRect(x: -s * 0.36, y: -s * 0.74, width: s * 0.72, height: s * 0.24)
            if let img = sprites[.shield] {
                // 그림은 정사각 칸(ART-UPLOAD 48×48 — 누운 원반 + 투명 여백)이다. 벡터의 납작한 칸(0.72 × 0.24)에 맞추면
                // 비율을 지키느라 1/3 크기로 줄거나(맞춤) 세로로 찌그러진다(늘림) — 같은 가운데의 정사각 칸에 놓는다.
                let box = CGRect(x: r.midX - r.width / 2, y: r.midY - r.width / 2, width: r.width, height: r.width)
                shieldLayer.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: box))
            } else {
                shieldLayer.fill(Path(ellipseIn: r), with: .color(TankColors.shield))
                shieldLayer.stroke(Path(ellipseIn: r), with: .color(TankColors.shieldEdge), lineWidth: 1.4)
                shieldLayer.stroke(Path(ellipseIn: r.insetBy(dx: s * 0.08, dy: s * 0.04)), with: .color(TankColors.shieldEdge.opacity(0.5)),
                                   lineWidth: 0.8)
            }
        }
        // 포탑 + 포신(겨눔 방향).
        var turretLayer = layer
        turretLayer.rotate(by: .radians(aim + Double.pi / 2))
        drawTurret(&turretLayer, s: s, isMe: isMe, kind: t.kind)
        // 탄 아잉이(돌지 않음 — 늘 화면 쪽 얼굴).
        let riderSize = s * (t.kind == .boss ? 0.62 : 0.58)
        let riderRect = CGRect(x: -riderSize / 2, y: -riderSize * 0.56, width: riderSize, height: riderSize)
        let riderKind: TankArt.Kind = isMe ? (engine.phase == .hit ? .riderMeHurt : .riderMe)
            : (t.kind == .boss ? .riderBoss : (t.kind == .stationary ? .riderEnemySleep : (t.kind == .rammer ? .riderEnemyAngry : .riderEnemy)))
        if let img = sprites[riderKind] ?? (isMe ? nil : sprites[.riderEnemy]) {
            layer.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: riderRect))
        } else if let face = isMe ? meRider : enemyRider {
            layer.draw(face, in: riderRect)
        } else {
            layer.fill(Path(ellipseIn: riderRect.insetBy(dx: riderSize * 0.08, dy: riderSize * 0.08)),
                       with: .color(isMe ? TankColors.meRider : TankColors.enRider))
        }
        // 호출 탱크: 머리 위 '!'(준비 · 모임 동안).
        if t.kind == .caller, t.callPrep > 0 || t.callLeft > 0 {
            let r = CGRect(x: -7, y: -s * 0.98, width: 14, height: 14)
            layer.fill(Path(ellipseIn: r), with: .color(TankColors.alert))
            layer.stroke(Path(ellipseIn: r), with: .color(TankColors.enOutline), lineWidth: 1)
            layer.draw(Text("!").font(.system(size: 10, weight: .black)).foregroundColor(TankColors.enOutline),
                       at: CGPoint(x: r.midX, y: r.midY))
        }
        // 큰 탱크 체력(작은 칸).
        if t.kind == .boss {
            let n = max(0, t.hp)
            let pip: CGFloat = 7, gap: CGFloat = 2
            let total = CGFloat(n) * pip + CGFloat(max(0, n - 1)) * gap
            for i in 0..<n {
                let r = CGRect(x: -total / 2 + CGFloat(i) * (pip + gap), y: -s * 0.86, width: pip, height: 5)
                layer.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(TankColors.stamp))
                layer.stroke(Path(roundedRect: r, cornerRadius: 2), with: .color(TankColors.cream), lineWidth: 0.8)
            }
        }
    }

    /// 차체(앞이 위) — 네모 몸 + 양옆 바퀴띠 두 줄. 끈끈이 · 블록 탱크는 뒤에 작은 짐.
    private func drawHull(_ ctx: inout GraphicsContext, s: CGFloat, isMe: Bool, kind: TankKind) {
        let spriteKind: TankArt.Kind = isMe ? .hullMe : (kind == .boss ? .hullBoss : .hullEnemy)
        if let img = sprites[spriteKind] {
            ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)))
        } else {
            let w = s * 0.90, h = s * 0.94
            let tw = w * 0.25
            let track = isMe ? TankColors.meTrack : TankColors.enTrack
            let tread = isMe ? TankColors.meTread : TankColors.enTread
            let body = isMe ? TankColors.meHull : TankColors.enHull
            let edge = isMe ? TankColors.meTrack : TankColors.enOutline
            for x in [-w / 2, w / 2 - tw] {
                let r = CGRect(x: x, y: -h / 2, width: tw, height: h)
                ctx.fill(Path(roundedRect: r, cornerRadius: tw * 0.45, style: .continuous), with: .color(track))
                ctx.stroke(Path(roundedRect: r, cornerRadius: tw * 0.45, style: .continuous), with: .color(edge), lineWidth: 1)
                var lines = Path()
                for i in 1..<6 {
                    let y = -h / 2 + h * CGFloat(i) / 6
                    lines.move(to: CGPoint(x: x + 1.5, y: y))
                    lines.addLine(to: CGPoint(x: x + tw - 1.5, y: y))
                }
                ctx.stroke(lines, with: .color(tread), lineWidth: 1.1)
            }
            let bodyRect = CGRect(x: -w / 2 + tw * 0.62, y: -h * 0.44, width: w - tw * 1.24, height: h * 0.88)
            ctx.fill(Path(roundedRect: bodyRect, cornerRadius: s * 0.14, style: .continuous), with: .color(body))
            ctx.stroke(Path(roundedRect: bodyRect, cornerRadius: s * 0.14, style: .continuous), with: .color(edge), lineWidth: 1.3)
            // 앞쪽 빛 한 줄(점토 윤기).
            ctx.fill(Path(roundedRect: CGRect(x: bodyRect.minX + 3, y: bodyRect.minY + 2.5, width: bodyRect.width - 6, height: 3), cornerRadius: 1.5),
                     with: .color(Color.white.opacity(0.22)))
        }
        // 짐(차체 뒤).
        switch kind {
        case .sticky:
            let r = CGRect(x: -s * 0.17, y: s * 0.40, width: s * 0.34, height: s * 0.26)
            if let img = sprites[.propSticky] { ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r)) } else {
                ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(TankColors.caramel))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(TankColors.enOutline), lineWidth: 1)
            }
        case .builder:
            let r = CGRect(x: -s * 0.16, y: s * 0.40, width: s * 0.32, height: s * 0.26)
            if let img = sprites[.propBlocks] { ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r)) } else {
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(TankColors.sand))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(TankColors.sandSide), lineWidth: 1)
            }
        default:
            break
        }
    }

    /// 포탑 + 포신(포신이 위) — 둥근 네모 포탑. 세 갈래는 포신 셋(±10 방향 번호), 돌진은 포탑이 없다(쏘지 않는다).
    private func drawTurret(_ ctx: inout GraphicsContext, s: CGFloat, isMe: Bool, kind: TankKind) {
        guard kind != .rammer else { return }
        let spriteKind: TankArt.Kind = isMe ? .turretMe : (kind == .boss ? .turretBoss : (kind == .triple ? .turretTriple : .turretEnemy))
        if let img = sprites[spriteKind] {
            // 회전축 = 그림 한가운데(차체 그림과 같은 칸 · 같은 가운데 — ART-UPLOAD.md '도는 그림'). 포탑 가운데가 그림 가운데에 있고
            // 포신은 위로 나간다. 전에는 칸을 0.16 칸 위로 올려 그려, 가운데에 둔 포탑 그림이 겨눔에 따라 차체 둘레를 돌았다.
            ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)))
            return
        }
        let turret = isMe ? TankColors.meTurret : TankColors.enTurret
        let barrel = isMe ? TankColors.meBarrel : TankColors.enBarrel
        let edge = isMe ? TankColors.meTrack : TankColors.enOutline
        let bw = s * 0.17
        let spreads: [Double] = kind == .triple ? [-Double(TankConst.tripleSpread), 0, Double(TankConst.tripleSpread)] : [0]
        for k in spreads {
            var b = ctx
            b.rotate(by: .radians(k * Double.pi / 128))
            let r = CGRect(x: -bw / 2, y: -s * 0.66, width: bw, height: s * 0.52)
            b.fill(Path(roundedRect: r, cornerRadius: bw * 0.3), with: .color(barrel))
            b.stroke(Path(roundedRect: r, cornerRadius: bw * 0.3), with: .color(edge), lineWidth: 1)
            b.fill(Path(roundedRect: CGRect(x: -bw * 0.62, y: -s * 0.68, width: bw * 1.24, height: s * 0.09), cornerRadius: 1.5),
                   with: .color(edge))
        }
        let t = s * 0.52
        let r = CGRect(x: -t / 2, y: -t / 2 + s * 0.02, width: t, height: t)
        ctx.fill(Path(roundedRect: r, cornerRadius: t * 0.32, style: .continuous), with: .color(turret))
        ctx.stroke(Path(roundedRect: r, cornerRadius: t * 0.32, style: .continuous), with: .color(edge), lineWidth: 1.2)
    }

    // MARK: 포탄 · 효과

    private func drawShells(_ ctx: inout GraphicsContext) {
        let radius = CGFloat(TankConst.shellHalf) * TankMacLayout.pointsPerUnit
        for shell in engine.shells where !shell.dead {
            guard let pos = isPreview ? (Double(shell.x), Double(shell.y)) : screen.game.drawPosition(shellID: shell.id) else { continue }
            let p = point(pos.x, pos.y)
            let r = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            let mine = shell.owner == 0
            if let img = sprites[mine ? .shellMe : .shellEnemy] {
                ctx.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r.insetBy(dx: -1.5, dy: -1.5)))
                continue
            }
            ctx.fill(Path(ellipseIn: r.offsetBy(dx: 0, dy: 1.5)), with: .color(palette.blockShadow))
            ctx.fill(Path(ellipseIn: r), with: .color(mine ? TankColors.shellMe : TankColors.shellEn))
            ctx.stroke(Path(ellipseIn: r), with: .color(mine ? TankColors.meTrack : TankColors.shellEnEdge), lineWidth: 1.2)
            ctx.fill(Path(ellipseIn: CGRect(x: r.minX + radius * 0.45, y: r.minY + radius * 0.35, width: radius * 0.6, height: radius * 0.45)),
                     with: .color(Color.white.opacity(0.6)))
        }
    }

    private func drawEffects(_ ctx: inout GraphicsContext) {
        for fx in screen.effects where !isPreview {
            let life = TankScreen.effectLife(fx.kind)
            let t = min(1, max(0, (screen.clock - fx.born) / life))
            let a = 1 - t
            let p = point(Double(fx.x), Double(fx.y))
            switch fx.kind {
            case .boom:
                // 지뢰 펑 — 터짐 범위(엔진 `mineReach`)까지 단번에 부푼다(범위가 곧 규칙이라 원 끝이 범위 끝이다).
                let reach = CGFloat(TankConst.mineReach) * TankMacLayout.pointsPerUnit
                let radius = reach * CGFloat(0.6 + 0.4 * min(1, t * 2))
                let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                if let img = sprites[.fxBoom] {
                    var l = ctx
                    l.opacity = a
                    l.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: disc))
                } else {
                    ctx.fill(Path(ellipseIn: disc), with: .color(TankColors.shellEn.opacity(0.55 * a)))
                    let core = disc.insetBy(dx: radius * 0.38, dy: radius * 0.38)
                    ctx.fill(Path(ellipseIn: core), with: .color(TankColors.alert.opacity(0.95 * a)))
                    ctx.fill(Path(ellipseIn: core.insetBy(dx: core.width * 0.28, dy: core.height * 0.28)), with: .color(TankColors.cream.opacity(a)))
                    ctx.stroke(Path(ellipseIn: disc), with: .color(TankColors.mine.opacity(0.9 * a)), lineWidth: 3)
                    shards(&ctx, at: p, count: 8, reach: radius * 1.12, alpha: a, color: TankColors.sandSide)
                }
            case .blockBreak:
                shards(&ctx, at: p, count: 6, reach: cell * 0.8 * CGFloat(t), alpha: a, color: TankColors.sandSide)
            case .enemyDown, .meHit:
                let radius = cell * CGFloat(0.3 + 0.5 * t)
                let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                if let img = sprites[.fxHit] {
                    var l = ctx
                    l.opacity = a
                    l.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: disc))
                } else {
                    let color = fx.kind == .meHit ? TankColors.meHull : Color.white
                    ctx.fill(Path(ellipseIn: disc), with: .color(color.opacity(0.28 * a)))
                    ctx.stroke(Path(ellipseIn: disc), with: .color(color.opacity(0.8 * a)), lineWidth: 2)
                    shards(&ctx, at: p, count: 5, reach: radius * 1.1, alpha: a, color: fx.kind == .meHit ? TankColors.meTrack : TankColors.enHull)
                }
            case .bossHit:
                let radius = cell * CGFloat(0.5 + 0.5 * t)
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(TankColors.alert.opacity(a)), lineWidth: 3)
            case .reflect, .bounce:
                sparkle(&ctx, at: p, size: 7 * CGFloat(a) + 2, alpha: a)
            case .fizzle:
                let radius = 3 + 6 * CGFloat(t)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(palette.subtext.opacity(0.45 * a)))
            }
        }
    }

    /// 조각 몇 개가 가운데에서 바깥으로(정해진 각 — 같은 효과는 같은 그림).
    private func shards(_ ctx: inout GraphicsContext, at p: CGPoint, count: Int, reach: CGFloat, alpha: Double, color: Color) {
        for i in 0..<count {
            let ang = Double(i) / Double(count) * 2 * Double.pi + 0.3
            let q = CGPoint(x: p.x + CGFloat(cos(ang)) * reach, y: p.y + CGFloat(sin(ang)) * reach)
            let r = CGRect(x: q.x - 2.5, y: q.y - 2.5, width: 5, height: 5)
            if i % 2 == 0, let img = sprites[.shardA] { var l = ctx; l.opacity = alpha; l.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r.insetBy(dx: -2, dy: -2))); continue }
            if i % 2 == 1, let img = sprites[.shardB] { var l = ctx; l.opacity = alpha; l.draw(Image(nsImage: img), in: TankSpriteFit.fit(img.size, in: r.insetBy(dx: -2, dy: -2))); continue }
            ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(color.opacity(alpha)))
        }
    }

    private func sparkle(_ ctx: inout GraphicsContext, at p: CGPoint, size: CGFloat, alpha: Double) {
        var star = Path()
        star.move(to: CGPoint(x: p.x, y: p.y - size))
        star.addLine(to: CGPoint(x: p.x + size * 0.25, y: p.y - size * 0.25))
        star.addLine(to: CGPoint(x: p.x + size, y: p.y))
        star.addLine(to: CGPoint(x: p.x + size * 0.25, y: p.y + size * 0.25))
        star.addLine(to: CGPoint(x: p.x, y: p.y + size))
        star.addLine(to: CGPoint(x: p.x - size * 0.25, y: p.y + size * 0.25))
        star.addLine(to: CGPoint(x: p.x - size, y: p.y))
        star.addLine(to: CGPoint(x: p.x - size * 0.25, y: p.y - size * 0.25))
        star.closeSubpath()
        ctx.fill(star, with: .color(Color.white.opacity(0.9 * alpha)))
    }
}

// MARK: - 판 위 카드(누름을 받지 않는다)

/// 시작 · 판 소개 · 판 깸 · 다 깸 · 끝 · 결과 카드와 시간 경고(설계서 §6 표 — v0.2 이름).
struct TankBoardOverlay: View {
    let screen: TankScreen
    let palette: TankPalette
    let checkpoint: Int
    let blockReason: String?
    let howToPlay: String

    static let introStamp = "판 깸"
    static let allClearStamp = "다 깸"
    static let overTitle = "목숨을 다 썼어요"
    static let timeWarning = "30초 남았어요"
    static let startAction = "클릭해서 시작"
    static let againAction = "클릭해서 다시"
    static let blockedAction = "지금은 할 수 없어요"

    var body: some View {
        let engine = screen.engine
        ZStack(alignment: .topLeading) {
            switch engine.phase {
            case .ready:
                palette.dim.frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                card(result: false)
            case .result:
                palette.dim.frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                card(result: true)
            case .intro:
                palette.dim.frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                memo(title: TankScoreText.stageName(engine.stage), line: engine.stageDef(engine.stage).line, stamp: nil,
                     pop: Double(TankConst.introTicks - engine.phaseLeft))
            case .cleared:
                memo(title: TankScoreText.stageName(engine.stage), line: engine.stageDef(engine.stage).line, stamp: Self.introStamp,
                     pop: Double(TankConst.clearTicks - engine.phaseLeft))
            case .allClear:
                palette.dim.frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                memo(title: TankResultText.title(score: engine.score), line: "20판을 다 깼어요!", stamp: Self.allClearStamp, pop: 30)
            case .over:
                palette.dim.frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                memo(title: Self.overTitle, line: TankScoreText.stageName(engine.stage), stamp: nil, pop: 30)
            case .playing, .hit:
                if engine.phase == .playing, engine.stageTick >= TankConst.timeWarnFrom {
                    Text(Self.timeWarning)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(palette.warn))
                        .frame(width: TankMacLayout.boardBoxSize.width)
                        .offset(y: TankMacLayout.boardOrigin.y + 8)
                }
            }
        }
        .frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height, alignment: .topLeading)
    }

    /// 판 소개 · 판 깸 메모(가운데) — 큰 글 'N번째 판' + 작은 글 할 일 한 줄. 처음 10틱 동안 '탁' 붙는다(살짝 커지며).
    private func memo(title: String, line: String, stamp: String?, pop: Double) -> some View {
        let k = min(1, max(0, pop / 10))
        return VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(line)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 18)
        .frame(width: 220, height: 78)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.cardStroke, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if let stamp {
                Text(stamp)
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(TankColors.stamp)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(TankColors.stamp, lineWidth: 2.2))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 14, y: -12)
            }
        }
        .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.15), radius: 12, y: 4)
        .scaleEffect(0.88 + 0.12 * k)
        .frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
    }

    /// 시작 카드 · 결과 카드(공용 카드 틀 폭 240 — 단추 칸은 `TankCardLayout` 표 그대로).
    private func card(result: Bool) -> some View {
        let engine = screen.engine
        let blocked = blockReason != nil
        let open = TankStartChoice.checkpoint(stored: checkpoint)
        let title = result ? TankResultText.title(score: engine.score) : MiniGameKind.tank.title
        let subtitle: String
        if let blockReason { subtitle = blockReason }
        else if result { subtitle = TankResultText.subtitle(score: engine.score, bestAtStart: screen.bestAtStart) }
        else { subtitle = howToPlay }
        let record = result && TankResultText.isRecord(score: engine.score, bestAtStart: screen.bestAtStart)
        let rects = TankCardLayout.drawnButtons(checkpoint: open, blocked: blocked)
        let size = TankCardLayout.size
        let origin = TankCardLayout.origin
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 6) {
                Image(systemName: blocked ? GroupLockIcon.symbol : (result ? "flag.checkered" : MiniGameKind.tank.icon))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(blocked ? CheckTheme.pending : palette.accent)
                    .frame(width: MiniGameCardChrome.iconDiameter, height: MiniGameCardChrome.iconDiameter)
                    .background(Circle().fill((blocked ? CheckTheme.pending : palette.accent).opacity(0.16)))
                    .overlay(Circle().stroke((blocked ? CheckTheme.pending : palette.accent).opacity(0.40), lineWidth: 1))
                Text(title)
                    .font(result ? .system(size: 22, weight: .heavy, design: .rounded) : .headline)
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(subtitle)
                    .font(record ? .caption.bold() : .caption2)
                    .foregroundStyle(blocked ? CheckTheme.pending : (record ? palette.good : palette.subtext))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.top, 14)
            .padding(.horizontal, TankCardLayout.sidePadding)
            .frame(width: size.width, height: size.height - TankCardLayout.bottomPadding - TankCardLayout.buttonHeight - 4, alignment: .top)
            // 단추 칸 — 판정 표(`TankCardLayout.buttonRects`)와 **같은 자리**에 그린다.
            ForEach(Array(rects.enumerated()), id: \.offset) { _, item in
                let primary = item.button == .fromCheckpoint || rects.count == 1
                let label: String = {
                    if blocked { return Self.blockedAction }
                    if rects.count == 1 { return result ? Self.againAction : Self.startAction }
                    return item.button == .fromStart ? TankStartChoice.fromStartTitle : TankStartChoice.checkpointTitle(open)
                }()
                let tint = blocked ? palette.subtext : palette.accent
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(primary && !blocked ? Color.white : tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: item.rect.width, height: item.rect.height)
                    .background(Capsule().fill(primary && !blocked ? tint : tint.opacity(0.14)))
                    .overlay(Capsule().stroke(tint.opacity(0.45), lineWidth: 1))
                    .offset(x: item.rect.minX - origin.x, y: item.rect.minY - origin.y)
                    .opacity(blocked && item.button == .fromCheckpoint ? 0 : 1)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: MiniGameCardChrome.cornerRadius, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: MiniGameCardChrome.cornerRadius, style: .continuous)
            .stroke(LinearGradient(colors: [palette.accent.opacity(0.45), palette.cardStroke], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1))
        .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.15), radius: 12, y: 4)
        .offset(x: origin.x, y: origin.y)
    }

    /// 보이스오버 값 — 지금 무엇이 보이는가.
    static func accessibilityValue(screen: TankScreen, blockReason: String?) -> String {
        let engine = screen.engine
        // 클라우드 맥 실제 조작 시험 때만 기계가 읽는 상태 글(`CheckPlayProbe.tankState`). 평소엔 아래 사람 글 그대로.
        if CheckPlayProbe.isOn { return CheckPlayProbe.tankState(engine) }
        switch engine.phase {
        case .ready: return blockReason ?? startAction
        case .result: return TankResultText.title(score: engine.score) + " — " + againAction
        case .intro, .cleared: return TankScoreText.stageName(engine.stage) + " — " + engine.stageDef(engine.stage).line
        default: return TankScoreText.stageName(engine.stage)
        }
    }
}

/// 그룹 잠금 자물쇠 그림 한 곳(사이드바 칸과 시작 카드가 같은 표시).
enum GroupLockIcon {
    static let symbol = "lock.fill"
}

// MARK: - 상태 칸

/// 오른쪽 상태 칸(182 × 400 — 시안 그대로의 순서): N번째 판 + 할 일 · 남은 동료 · 목숨 | 포탄 · 지뢰 · 이 판 시간 ·
/// [순위 보기 ›](오늘 순위 · 최고는 그 말풍선 — 셋째 판 decl-22) · 조작 안내. 값이 같으면 다시 그리지 않는다(`Equatable` — 판 시간은 0.1초마다만 바뀐다).
struct TankStatusColumn: View, Equatable {
    let hud: TankHUD
    let side: TankSideInfo
    let isDark: Bool
    let onShowRanks: () -> Void

    nonisolated static func == (a: TankStatusColumn, b: TankStatusColumn) -> Bool {
        a.hud == b.hud && a.side == b.side && a.isDark == b.isDark
    }

    static let matesTitle = "남은 동료"
    static let livesTitle = "목숨"
    static let shellsTitle = "포탄"
    static let mineTitle = "지뢰"
    static let clockTitle = "이 판 시간"
    static let showRanks = "순위 보기 ›"
    static let moveCaption = "이동"
    static let fireCaption = "발사"
    static let mineCaption = "지뢰 놓기"
    static let mineReady = "놓을 수 있어요"

    private var palette: TankPalette { TankPalette(isDark ? .dark : .light) }

    var body: some View {
        let palette = self.palette
        VStack(alignment: .leading, spacing: 8) {
            stageChip(palette)
            section(Self.matesTitle, palette) { mates(palette) }
            HStack(alignment: .top, spacing: 8) {
                section(Self.livesTitle, palette) { lives }
                Spacer(minLength: 0)
                section(Self.shellsTitle, palette) { shells }
            }
            section(Self.mineTitle, palette) { minePill(palette) }
            section(Self.clockTitle, palette) {
                Text(TankScoreText.clock(deciseconds: hud.stageDeciseconds))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(hud.timeWarning ? palette.warn : palette.text)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Rectangle().fill(palette.faint).frame(height: 1)
            // 셋째 판 decl-22 — '오늘 2위 · 최고 …' 두 줄을 [순위 보기 ›] 한 줄로 합쳤다(그 글은 단추 말풍선 · 순위 덮개 안).
            Button(action: onShowRanks) {
                Text(Self.showRanks)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 24)
                    .background(Capsule().fill(palette.accent.opacity(0.14)))
                    .overlay(Capsule().stroke(palette.accent.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .checkTooltip(side.rankLine + " · " + side.bestLine)
            if let notice = side.notice {
                Text(notice)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.warn)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                controls(palette)
            }
        }
        .padding(12)
        .frame(width: TankMacLayout.statusWidth, height: TankMacLayout.areaSize.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.panelStroke, lineWidth: 1))
    }

    private func stageChip(_ palette: TankPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(TankScoreText.stageName(hud.stage))
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(palette.text)
            Text(hud.line)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.chip))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.chipStroke, lineWidth: 1))
    }

    private func section<Content: View>(_ title: String, _ palette: TankPalette, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.subtext)
            content()
        }
    }

    /// 남은 동료 — 얼굴 동그라미(숫자 아님 — 설계서 §6). 쓰러진 동료는 빗금 동그라미. 여섯이 넘으면 두 줄.
    private func mates(_ palette: TankPalette) -> some View {
        let size: CGFloat = hud.mates.count > 5 ? 20 : 24
        let rows = stride(from: 0, to: hud.mates.count, by: 6).map { Array(hud.mates[$0..<min($0 + 6, hud.mates.count)]) }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 5) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, alive in
                        mateDot(alive: alive, size: size, palette)
                    }
                }
            }
        }
        .frame(minHeight: 24, alignment: .leading)
    }

    private func mateDot(alive: Bool, size: CGFloat, _ palette: TankPalette) -> some View {
        ZStack {
            if alive {
                Circle().fill(TankColors.enHull)
                Circle().stroke(TankColors.enOutline, lineWidth: 1)
                Circle().fill(TankColors.enRider).frame(width: size * 0.48, height: size * 0.48)
                // 눈 둘(작은 얼굴).
                HStack(spacing: size * 0.12) {
                    Circle().fill(TankColors.enOutline).frame(width: size * 0.07, height: size * 0.07)
                    Circle().fill(TankColors.enOutline).frame(width: size * 0.07, height: size * 0.07)
                }
                .offset(y: -size * 0.02)
            } else {
                Circle().fill(palette.chip)
                Circle().stroke(palette.faint, lineWidth: 1.2)
                Path { p in
                    for i in 0..<4 {
                        let x = size * (0.15 + 0.22 * CGFloat(i))
                        p.move(to: CGPoint(x: x, y: size * 0.85))
                        p.addLine(to: CGPoint(x: x + size * 0.28, y: size * 0.15))
                    }
                }
                .stroke(palette.faint, lineWidth: 1)
                .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(alive ? "남은 동료" : "쓰러진 동료")
    }

    private var lives: some View {
        HStack(spacing: 4) {
            ForEach(0..<TankConst.lives, id: \.self) { i in
                let on = i < hud.lives
                ZStack {
                    Circle().fill(on ? TankColors.meHull : Color.clear)
                    Circle().stroke(on ? TankColors.meTrack : palette.faint, lineWidth: 1.4)
                }
                .frame(width: 16, height: 16)
            }
        }
        .frame(height: 18)
        .accessibilityLabel("목숨 \(hud.lives)")
    }

    private var shells: some View {
        HStack(spacing: 4) {
            ForEach(0..<TankConst.meMaxShells, id: \.self) { i in
                let on = i < hud.shellsLeft
                ZStack {
                    Circle().fill(on ? TankColors.shellMe : Color.clear)
                    Circle().stroke(on ? TankColors.meTrack : palette.faint, lineWidth: 1.2)
                }
                .frame(width: 10, height: 10)
            }
        }
        .frame(height: 18)
        .accessibilityLabel("포탄 \(hud.shellsLeft)")
    }

    /// 지뢰 — 놓을 수 있음 · 째깍 N초 · 마지막 1초.
    private func minePill(_ palette: TankPalette) -> some View {
        let text: String
        let hot: Bool
        switch hud.mine {
        case .ready:
            text = Self.mineReady
            hot = false
        case .ticking(let left):
            text = left <= TankConst.mineLastSecond ? "곧 펑!" : "째깍 \((left + TankConst.ticksPerSecond - 1) / TankConst.ticksPerSecond)초"
            hot = true
        }
        return HStack(spacing: 6) {
            ZStack {
                Circle().fill(TankColors.mine)
                Circle().stroke(TankColors.cream, lineWidth: 1.6).padding(1.5)
                Circle().fill(TankColors.cream).frame(width: 5, height: 5)
            }
            .frame(width: 16, height: 16)
            Text(text)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(hot ? palette.warn : palette.text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(Capsule().fill(hot ? palette.warn.opacity(0.14) : palette.chip))
        .overlay(Capsule().stroke(hot ? palette.warn.opacity(0.7) : palette.chipStroke, lineWidth: 1.2))
    }

    /// 조작 안내 — 키캡 W A S D 이동 · 마우스 발사 / Space 지뢰 놓기(시안 그대로).
    private func controls(_ palette: TankPalette) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                ForEach(["W", "A", "S", "D"], id: \.self) { keycap($0, palette) }
                Text(Self.moveCaption).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.subtext).padding(.leading, 2)
                Image(systemName: "computermouse.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.text)
                    .padding(.leading, 6)
                Text(Self.fireCaption).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.subtext)
            }
            HStack(spacing: 4) {
                keycap("Space", palette)
                Text(Self.mineCaption).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.subtext)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MiniGameKind.tank.controlHint)
    }

    private func keycap(_ key: String, _ palette: TankPalette) -> some View {
        Text(key)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(palette.keycapText)
            .padding(.horizontal, key.count > 1 ? 5 : 0)
            .frame(minWidth: 16, minHeight: 16)
            .background(RoundedRectangle(cornerRadius: 4).fill(palette.keycap))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(TankColors.meTrack.opacity(0.35), lineWidth: 1))
    }
}
