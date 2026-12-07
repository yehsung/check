import AppKit
import CheckCore

// MARK: - 아잉 박치기 축구 — 판 위 아잉 두 장 · 옆 카드 얼굴 (SPEC v0.1 §8 · 시안 art3/final)
//
// 판 위 아잉은 미니게임 공통 옆모습(`MiniGameMascot.sideProfile()` — 아잉 고정, 오른쪽을 봄)이다. 상대(컴퓨터 · 1:1 상대)는 같은 그림을
// **살구 사다리**로 다시 칠한 한 장이다(시안 `gen3.py` 의 apricot 필터: 회색으로 접고 → 밝기 다섯 칸 표로 색을 다시 입힌다).
// 그리는 쪽이 좌우를 뒤집는다(오른쪽 자리는 왼쪽을 봄). 다시 칠하기는 그림 하나당 **한 번만** 하고 들고 있는다(프레임마다 안 한다).
// 그림이 없으면(굽기 실패) 정면 PNG(`aing-neutral`)로, 그것도 없으면 그리는 쪽 벡터 아잉으로 접는다.

enum BumpSoccerTint {
    /// 살구 사다리(밝기 0 · ¼ · ½ · ¾ · 1 에서의 R · G · B). 시안 생성기 값 그대로.
    static let ladderR: [Double] = [0.17, 0.56, 0.87, 1, 1]
    static let ladderG: [Double] = [0.09, 0.34, 0.60, 0.80, 0.95]
    static let ladderB: [Double] = [0.05, 0.17, 0.32, 0.47, 0.80]

    /// 밝기(0…1) → 살구 색(0…1).
    static func apricot(luma: Double) -> (r: Double, g: Double, b: Double) {
        let x = min(max(luma, 0), 1) * 4
        let i = min(Int(x), 3)
        let t = x - Double(i)
        func lerp(_ table: [Double]) -> Double { table[i] + (table[i + 1] - table[i]) * t }
        return (lerp(ladderR), lerp(ladderG), lerp(ladderB))
    }

    /// 그림 한 장을 살구로 다시 칠한다(알파는 그대로). 못 읽으면 nil.
    static func apricot(_ image: NSImage) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0, w <= 4096, h <= 4096 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let made: CGImage? = pixels.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let p = raw.bindMemory(to: UInt8.self)
            for k in stride(from: 0, to: w * h * 4, by: 4) {
                let a = Double(p[k + 3])
                guard a > 0 else { continue }
                let r = Double(p[k]) / a, g = Double(p[k + 1]) / a, b = Double(p[k + 2]) / a
                let c = apricot(luma: 0.299 * r + 0.587 * g + 0.114 * b)
                p[k] = UInt8(min(255, (c.r * a).rounded()))
                p[k + 1] = UInt8(min(255, (c.g * a).rounded()))
                p[k + 2] = UInt8(min(255, (c.b * a).rounded()))
            }
            return ctx.makeImage()
        }
        guard let made else { return nil }
        return NSImage(cgImage: made, size: image.size)
    }
}

/// 판 위 두 장과 옆 카드 얼굴을 한 번 만들어 들고 있는 곳(창 하나 = 한 벌). 메인 액터 — 굽기(SceneKit)가 메인에서 돈다.
@MainActor
enum BumpSoccerFaces {
    private static var sideMe: NSImage??
    private static var sideOpponent: NSImage??
    private static var frontCPU: NSImage??
    private static var stickers: [BumpSoccerOutcome: NSImage]?

    /// 판 위 아잉 두 장(나 · 살구). 처음 부를 때 굽는다.
    static func players() -> BumpSoccerPlayers {
        if sideMe == nil {
            let side = MiniGameMascot.sideProfile() ?? CheckMascotAssets.image(for: .neutral)
            sideMe = .some(side)
            sideOpponent = .some(side.flatMap(BumpSoccerTint.apricot))
        }
        return BumpSoccerPlayers(me: sideMe ?? nil, opponent: sideOpponent ?? nil, stickers: resultStickers())
    }

    /// 컴퓨터 카드 얼굴(정면 아잉을 살구로).
    static func cpuFace() -> NSImage? {
        if frontCPU == nil {
            frontCPU = .some(CheckMascotAssets.image(for: .neutral).flatMap(BumpSoccerTint.apricot))
        }
        return frontCPU ?? nil
    }

    /// 결과 카드 이모티콘(이김 기쁨 · 짐 슬픔 · 비김 놀람 — 시안 result_card).
    static func resultStickers() -> [BumpSoccerOutcome: NSImage] {
        if let stickers { return stickers }
        var made: [BumpSoccerOutcome: NSImage] = [:]
        for (outcome, sticker) in [(BumpSoccerOutcome.win, AingSticker.joy), (.loss, .sad), (.draw, .surprised)] {
            if let url = AingStickerArt.url(sticker), let image = NSImage(contentsOf: url) { made[outcome] = image }
        }
        stickers = made
        return made
    }

    #if DEBUG
    static func resetForTesting() {
        sideMe = nil
        sideOpponent = nil
        frontCPU = nil
        stickers = nil
    }
    #endif
}
