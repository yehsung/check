import AppKit
@testable import CheckCore
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · GGL × 박치기 축구〕 폰 렌더 — 축구 로비 '신청할 사람'(막힌 사람 하나 섞임 · 스토어가 맨 뒤로) · 수락이 막힌 받은 신청([거절]만).
// 폰 화면과 **같은 몸통**(`GamesSoccerUserLine` · `GamesSoccerInviteLine`)을 그린다. 사진 · 단추는 iOS 층 부품이라 같은 크기 자리로 둔다
// (언덕 `V1025HillGameBlocksRenderTests` 와 같은 꼴). SE(375) · 430 폭 × 어두운 · 밝은. PNG 는 `CHECK_BLOCK_RENDER_DIR`/soccer-tank-ggl 에.
// ⚠️ macOS ImageRenderer 는 글자 스타일(.footnote)을 맥 크기로 잡는다 — 폰보다 글자가 조금 작다(배치 · 색 · 흐림은 같다).

@MainActor
private func sgrBitmap(_ view: some View) throws -> NSBitmapImageRep {
    var last: Data?
    var image: NSImage?
    for pass in 1...6 {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let next = renderer.nsImage else { break }
        let bytes = next.tiffRepresentation
        image = next
        if pass >= 3, bytes == last { break }
        last = bytes
    }
    guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else {
        throw CocoaError(.featureUnsupported)
    }
    return rep
}

private func sgrSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    let base = ProcessInfo.processInfo.environment["CHECK_BLOCK_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots", isDirectory: true)
    let dir = base.appendingPathComponent("soccer-tank-ggl", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// 2배 그림에서 이 색(±tol)에 가까운 픽셀 수(sRGB 8비트로 다시 그려 센다 — 그림의 색 공간에 휘둘리지 않게).
private func sgrCount(_ rep: NSBitmapImageRep, hex: Int, tolerance: Int = 10) -> Int {
    guard let image = rep.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return 0 }
    let w = image.width, h = image.height
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let drawn: Bool = bytes.withUnsafeMutableBytes { raw in
        guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    guard drawn else { return 0 }
    let (tr, tg, tb) = (hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF)
    var n = 0
    for i in stride(from: 0, to: bytes.count, by: 4)
    where abs(Int(bytes[i]) - tr) <= tolerance && abs(Int(bytes[i + 1]) - tg) <= tolerance && abs(Int(bytes[i + 2]) - tb) <= tolerance {
        n += 1
    }
    return n
}

private func sgrHex(_ pair: MobileThemePalette.Pair, _ mode: HDRScheme) -> Int {
    let rgb = mode == .dark ? pair.dark : pair.light
    return Int((rgb.r * 255).rounded()) << 16 | Int((rgb.g * 255).rounded()) << 8 | Int((rgb.b * 255).rounded())
}

private struct SGRFace: View {
    let letter: String
    var size: CGFloat = 36
    var body: some View {
        Circle().fill(Color(.sRGB, red: 0.55, green: 0.62, blue: 0.72, opacity: 1))
            .overlay(Text(letter).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white))
            .frame(width: size, height: size)
    }
}

/// 폰 로비 '신청할 사람' 카드 한 벌 — 줄 몸통은 폰과 같은 `GamesSoccerUserLine`, 단추는 폰 `AingButton(.tinted/.gray, .sm)` 자리.
@MainActor
private struct SGRLobby: View {
    let users: [BumpSoccerDuelUserRow]
    let mode: HDRScheme
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(BumpSoccerDuelText.challenge)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, mode.scheme))
                .padding(.horizontal, 16)
            VStack(spacing: 0) {
                ForEach(users) { user in
                    GamesSoccerUserLine(
                        user: user,
                        avatar: SGRFace(letter: String(user.name.prefix(1))),
                        name: Text(user.name).font(.system(.callout, weight: .semibold))
                            .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label, mode.scheme)),
                        action: Button(BumpSoccerDuelText.challenge) {}
                            .buttonStyle(GamesHillDuelButtonStyle(kind: user.canBeChallenged ? .filled : .gray, size: .sm))
                            .disabled(!user.canBeChallenged)
                            .fixedSize())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: 56)
                }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(GamesHillDuelPalette.color(MobileThemePalette.surface, mode.scheme)))
        }
        .padding(16)
        .frame(width: width)
        .background(mode.background)
        .environment(\.colorScheme, mode.scheme)
    }
}

@MainActor
@Suite("1.0.25 — GGL × 박치기 축구 폰 렌더(로비 막힌 사람 · 수락 막힌 신청 · SE · 430 · 어두운/밝은)", .serialized)
struct V1025SoccerTankGameBlocksRenderTests {
    private static let lobbyJSON = """
    {"status": "ok", "server_now_ms": 1800000000000, "stakes": [0], "engine_version": 1, "net_protocol": 1,
     "me": {"ruby_balance": 50, "wins": 4, "losses": 2, "draws": 1, "incoming": [], "outgoing": null, "dispute_hold": false},
     "users": [
       {"id": "u-1", "display_name": "구름빵", "capable": true, "in_match": false, "focus_mode": false, "is_working": true, "platform": "mac", "game_blocked": false},
       {"id": "u-2", "display_name": "소금빵", "capable": true, "in_match": false, "focus_mode": false, "is_working": true, "platform": "ios", "game_blocked": true},
       {"id": "u-3", "display_name": "초코칩", "capable": true, "in_match": false, "focus_mode": false, "is_working": false, "platform": "android", "game_blocked": false}]}
    """

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    @Test("로비 — 막힌 사람은 맨 뒤 · 흐림 · '이 게임 못 함' · 신청 회색(기준선: 같은 줄이 안 막히면 파란 신청 하나 더)", arguments: HDRScheme.allCases)
    func lobby(mode: HDRScheme) throws {
        let store = BumpSoccerDuelStore()
        store.lobby = try Self.decode(BumpSoccerDuelLobbyResponse.self, Self.lobbyJSON)
        let users = store.visibleUsers
        #expect(users.map(\.id) == ["u-1", "u-3", "u-2"], "막힌 사람이 맨 뒤가 아니다")
        for width in [CGFloat(375), 430] {
            let on = try sgrBitmap(SGRLobby(users: users, mode: mode, width: width))
            sgrSave(on, "soccer-lobby-\(Int(width))-\(mode.rawValue)")
            var open = users
            open[2].gameBlocked = false
            let off = try sgrBitmap(SGRLobby(users: open, mode: mode, width: width))
            let accent = sgrHex(MobileThemePalette.accentFill, mode)
            let blueOn = sgrCount(on, hex: accent), blueOff = sgrCount(off, hex: accent)
            // 신청 단추 셋 중 막힌 사람 하나만 회색 — 파란 채움이 셋 → 둘(약 2/3).
            #expect(blueOff > 1_500 && Double(blueOn) < Double(blueOff) * 0.8 && Double(blueOn) > Double(blueOff) * 0.5,
                    "파란 신청 단추 — 막힘 \(blueOn) · 기준선 \(blueOff)")
            let label = sgrHex(MobileThemePalette.label, mode)
            #expect(sgrCount(on, hex: label, tolerance: 14) < sgrCount(off, hex: label, tolerance: 14), "막힌 줄의 이름이 흐려지지 않았다")
            #expect(on.pixelsWide == off.pixelsWide && on.pixelsHigh == off.pixelsHigh, "막힘이 줄 구성을 바꿨다")
        }
    }

    @Test("받은 신청 — 수락이 막힌 카드: 자물쇠 까닭 한 줄 · [거절]만(기준선: 같은 카드에 파란 [수락])", arguments: HDRScheme.allCases)
    func blockedInvite(mode: HDRScheme) throws {
        let now = 1_800_000_000_000.0
        let row = try Self.decode(BumpSoccerDuelInviteRow.self, """
        {"match_id": "bbbbbbbb-0000-4000-8000-0000000000bb", "stake": 0, "expires_at_ms": \(now + 42_000),
         "from": {"id": "u-9", "display_name": "구름빵", "platform": "android"}, "to": {"id": "me", "display_name": "나"}}
        """)
        for width in [CGFloat(375), 430] {
            func card(_ reason: String?) -> some View {
                GamesSoccerInviteLine(
                    row: row, serverNowMs: now, avatar: SGRFace(letter: "구", size: 40),
                    decline: Button(BumpSoccerDuelText.decline) {}
                        .buttonStyle(GamesHillDuelButtonStyle(kind: .gray, size: .sm)).fixedSize(),
                    accept: Button(BumpSoccerDuelText.accept) {}
                        .buttonStyle(GamesHillDuelButtonStyle(kind: .filled, size: .sm)).fixedSize(),
                    blockReason: reason)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(GamesHillDuelPalette.color(MobileThemePalette.surface, mode.scheme)))
                    .padding(16)
                    .frame(width: width)
                    .background(mode.background)
                    .environment(\.colorScheme, mode.scheme)
            }
            let blocked = try sgrBitmap(card(V1025GameBlocksPhoneTests.reason))
            sgrSave(blocked, "soccer-invite-blocked-\(Int(width))-\(mode.rawValue)")
            let open = try sgrBitmap(card(nil))
            sgrSave(open, "soccer-invite-open-\(Int(width))-\(mode.rawValue)")
            let accent = sgrHex(MobileThemePalette.accentFill, mode)
            let blueBlocked = sgrCount(blocked, hex: accent), blueOpen = sgrCount(open, hex: accent)
            #expect(blueOpen > 1_500 && blueBlocked < 50, "[수락] 파란 채움 — 막힘 \(blueBlocked) · 기준선 \(blueOpen)")
            #expect(blocked.pixelsHigh > open.pixelsHigh, "까닭 줄이 그려지지 않았다")
        }
    }
}
