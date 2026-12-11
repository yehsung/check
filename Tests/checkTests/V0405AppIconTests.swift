import AppKit
import Foundation
import Testing

// MARK: - 맥 앱 아이콘 묶음 계약 (0.4.5 — 새 앱 아이콘, 대표 결재 #d_bSI4rWEOs10n · 넣기 #d_hVxIhdvt1967)
//
// `scripts/build-local.sh` · `package-dmg.sh` · `package-mas.sh` 는 `packaging/appicon/AppIcon.icns` 를 그대로 앱에 넣고,
// 홈페이지 자산(`landing/scripts/build-assets.mjs`)은 같은 폴더의 `icon-1024.png` 에서 뽑는다. 둘 중 하나만 바꾸면
// 앱(Finder · Dock)과 홈페이지가 서로 다른 그림을 보인다 — 그리고 icns 의 작은 크기만 옛 그림으로 남으면 Finder 목록 · 메뉴처럼
// 작게 그리는 자리에서만 옛 아이콘이 나온다. 그래서 icns 의 **모든 크기**를 1024 원본을 그 크기로 줄인 그림에 잰다.
//
// 기준(12-11 실측, 새 icns 대 새 png — 평균 채널 차): 16 → 11.9 · 32 → 6.6 · 64 → 3.5 · 128 이상 ≤ 1.8 · 1024 → 0.
// 작은 크기는 아이콘 직원이 따로 또렷하게 뽑아 차가 크다. 옛 icns(0.3.33) 대 새 png 는 모든 크기에서 26 이상이라 문턱(32 이하 16 ·
// 그 위 6)으로 갈린다.

private let appIconRoot = CheckCoreSourceLayout.repoRoot.appendingPathComponent("packaging/appicon")

private func appIconPixels(_ image: CGImage, side: Int) -> [UInt8] {
    var buffer = [UInt8](repeating: 0, count: side * side * 4)
    let context = CGContext(data: &buffer, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return buffer
}

@Suite struct V0405AppIconTests {
    @Test("icns 는 16~1024 일곱 크기를 다 갖고, 크기마다 icon-1024.png 와 같은 그림이다(작은 크기만 옛 그림으로 남지 않는다)")
    func icnsMatchesTheMasterAtEverySize() throws {
        let icns = try #require(NSImage(contentsOf: appIconRoot.appendingPathComponent("AppIcon.icns")), "AppIcon.icns 를 못 읽었다")
        let master = try #require(NSImage(contentsOf: appIconRoot.appendingPathComponent("icon-1024.png"))?
            .cgImage(forProposedRect: nil, context: nil, hints: nil), "icon-1024.png 를 못 읽었다")
        #expect(master.width == 1024 && master.height == 1024)

        var seen = Set<Int>()
        for case let rep as NSBitmapImageRep in icns.representations {
            let side = rep.pixelsWide
            #expect(rep.pixelsHigh == side, "정사각이 아니다: \(side)×\(rep.pixelsHigh)")
            seen.insert(side)
            let image = try #require(rep.cgImage)
            let a = appIconPixels(image, side: side), b = appIconPixels(master, side: side)
            var sum = 0
            for k in a.indices { sum += abs(Int(a[k]) - Int(b[k])) }
            let mean = Double(sum) / Double(a.count)
            #expect(mean < (side <= 32 ? 16 : 6), "icns \(side)px 가 icon-1024.png 와 다른 그림이다(평균 차 \(mean))")
        }
        #expect(seen.isSuperset(of: [16, 32, 64, 128, 256, 512, 1024]), "icns 크기가 모자란다: \(seen.sorted())")
    }

    @Test("1024 원본은 지금 맥 틀 그대로 — 네 귀퉁이는 비고 가운데는 꽉 찼다(둥근 사각 + 그림자, macOS 가 덧씌우지 않는 모양)")
    func masterKeepsTheMacFrame() throws {
        let master = try #require(NSImage(contentsOf: appIconRoot.appendingPathComponent("icon-1024.png"))?
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        let px = appIconPixels(master, side: 1024)
        func alpha(_ x: Int, _ y: Int) -> UInt8 { px[(y * 1024 + x) * 4 + 3] }
        for (x, y) in [(4, 4), (1019, 4), (4, 1019), (1019, 1019)] {
            #expect(alpha(x, y) == 0, "귀퉁이(\(x),\(y))가 비어 있지 않다 — 꽉 찬 정사각이면 Dock 에서 macOS 가 틀을 덧씌운다")
        }
        #expect(alpha(512, 512) == 255 && alpha(200, 512) == 255 && alpha(824, 512) == 255, "둥근 사각 안이 비었다")
    }
}
