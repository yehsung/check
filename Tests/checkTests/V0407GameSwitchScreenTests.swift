import AppKit
import Foundation
import SwiftUI
import Testing
import Vision
@testable import check
@testable import CheckCore

// 〔게임 스위치 · 맥 12-12〕 실제 미니게임 창 화면(앱이 띄우는 그 뷰 `CheckMiniGameWindowView`)을 **화면 밖 창**(x = -30000)에 세워 본다.
// 창은 화면에 올리지 않는다(orderFront 없음 · 활성화 없음). 맥 미니게임 창은 늘 어두운 모양이다(`CheckMiniGameWindow` 가
// darkAqua 로 고정). 그래서 시스템이 밝은 모드여도 같은 그림이다.
//   · 스위치 값은 **가짜 서버**가 준다(`rpc/game_switches` — 운영 스위치는 건드리지 않는다). 운영 12-12 값(언덕 · 언덕 1:1 · 박치기 축구 ·
//     탱크 꺼짐)이면 그 이름이 어디에도 안 읽히고, 모두 켜면 다시 읽힌다 — 같이 하기 칸 맨 위 · 맨 아래(끝까지 굴림) 두 장씩.
//   · 0.4.6.1 의 '세 게임 숨김' 화면 시험을 이것으로 바꿨다(그때는 코드에 박은 숨김, 지금은 서버 값).
//   · `CHECK_0407_SHOT_DIR` 가 있으면 그 폴더에 PNG(2배)와 읽은 글을 남긴다(대표 확인 카드용).

@MainActor
private func tdSpin(_ seconds: Double = 0.05) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

@MainActor
private func tdFirst<T: NSView>(_ root: NSView, _ type: T.Type) -> T? {
    if let match = root as? T { return match }
    for sub in root.subviews { if let found = tdFirst(sub, type) { return found } }
    return nil
}

@MainActor
private func tdBitmap(_ host: NSView) -> NSBitmapImageRep? {
    host.layoutSubtreeIfNeeded()
    let size = host.bounds.size
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    rep.size = size
    NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: rep) }
    return rep
}

/// 그림의 글자를 읽는다(한국어 · 정확 모드). 이 맥 안에서만 돈다(네트워크 없음).
private func tdRead(_ rep: NSBitmapImageRep) throws -> [String] {
    guard let image = rep.cgImage else { return [] }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["ko-KR", "en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
}

private let ssMe = "00000000-0000-4000-8000-0000000000d1"

/// 가짜 서버가 이 꺼짐 목록을 주는 가게(나머지 요청은 빈 답).
@MainActor
private func ssStore(off: [String]) -> WorkTimerStore {
    let host = "gw-screen-\(UUID().uuidString.prefix(8))".lowercased()
    let list = off.map { "\"\($0)\"" }.joined(separator: ",")
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        rpc == "game_switches" ? GomokuStubProtocol.Reply(body: #"{"v": 1, "off": [\#(list)], "keys": []}"#) : nil
    }
    let defaults = CheckTestScratch.defaults()
    // 지난번 언덕 드라이브를 골라 둔 사람 — 꺼져 있으면 첫 화면이 타이밍 바여야 한다.
    defaults.set(MiniGameKind.hill.rawValue, forKey: WorkTimerStore.miniGameKindKey)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    return WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                          defaults: defaults, workspaceNotifications: nil)
}

/// 실제 창 뷰를 화면 밖 창에 세워 맨 위 · 맨 아래(같이 하기 칸 끝까지 굴림) 두 장을 찍는다.
@MainActor
private func ssShoot(_ store: WorkTimerStore) throws -> (top: NSBitmapImageRep, bottom: NSBitmapImageRep) {
    let size = MiniGameWindowLayout.contentSize
    let root = CheckMiniGameWindowView(store: store)
        .frame(width: size.width, height: size.height)
        .background(CheckTheme.background)
    let host = NSHostingView(rootView: AnyView(root))
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: size.width, height: size.height),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    tdSpin(0.3)
    defer { window.contentView = nil; window.close() }
    let top = try #require(tdBitmap(host))
    let scrollView = try #require(tdFirst(host, NSScrollView.self), "같이 하기 칸에 스크롤 뷰가 없다")
    let document = try #require(scrollView.documentView)
    let end = max(0, document.frame.height - scrollView.contentView.bounds.height)
    scrollView.contentView.scroll(to: NSPoint(x: 0, y: document.isFlipped ? end : 0))
    scrollView.reflectScrolledClipView(scrollView.contentView)
    tdSpin(0.2)
    let bottom = try #require(tdBitmap(host))
    return (top, bottom)
}

private func ssSave(_ shots: (top: NSBitmapImageRep, bottom: NSBitmapImageRep), top: [String], bottom: [String], name: String) throws {
    guard let dir = ProcessInfo.processInfo.environment["CHECK_0407_SHOT_DIR"].map({ URL(fileURLWithPath: $0, isDirectory: true) }) else { return }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try shots.top.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name)-top.png"))
    try shots.bottom.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name)-bottom.png"))
    try ("맨 위\n" + top.joined(separator: "\n") + "\n\n맨 아래\n" + bottom.joined(separator: "\n") + "\n")
        .write(to: dir.appendingPathComponent("\(name)-read-text.txt"), atomically: true, encoding: .utf8)
}

@Suite(.serialized)
@MainActor
struct V0407GameSwitchScreenTests {
    @Test("실제 미니게임 창 · 가짜 서버가 네 키(언덕 · 언덕 1:1 · 박치기 축구 · 탱크)를 끄면 그 이름이 어디에도 안 읽히고, 모두 켜면 다시 읽힌다")
    func theRealWindowFollowsTheServerSwitch() async throws {
        defer { MiniGameSpaceKey.remove() }
        // ① 운영 12-12 값 — 네 게임 꺼짐. 언덕 1:1 서버 문이 **열려 있어도** 문이 서지 않아야 한다(둘 다 열려야 선다).
        //    12-19 부터 새 앱의 혼자 언덕 칸은 `hill_stunt` 를 본다(`hill` 줄은 옛 맥 숨김 전용) — 운영처럼 두 줄을 함께 끈다.
        let offStore = ssStore(off: ["bump_soccer", "hill", "hill_stunt", "hill_duel", "tank"])
        await offStore.gameSwitches.refresh(force: true)
        #expect(offStore.gameSwitches.off == [.hill, .hillStunt, .hillDuel, .bumpSoccer, .tank], "가짜 서버 값을 못 읽었다")
        offStore.isMiniGamePanelVisible = true
        offStore.hillDuel.doorOpen = true
        #expect(offStore.miniGameKind == .timingBar)
        let offShots = try ssShoot(offStore)
        let offTop = try tdRead(offShots.top)
        let offBottom = try tdRead(offShots.bottom)
        let offAll = (offTop + offBottom).joined(separator: "\n")
        print("[게임 스위치] 꺼짐 맨 위: \(offTop)")
        print("[게임 스위치] 꺼짐 맨 아래: \(offBottom)")
        for hidden in ["언덕", "탱크", "박치기", "축구"] {
            #expect(!offAll.contains(hidden), "꺼진 게임 이름 '\(hidden)'이 화면에서 읽혔다")
        }
        // 기준선: 남는 게임 이름은 읽힌다(이 글자 읽기가 실제로 사이드바를 읽는다는 증거). 맨 아래는 알까기가 마지막 문.
        for shown in ["타이밍", "플래피", "길건너", "오목", "체스"] {
            #expect(offTop.joined().contains(shown), "맨 위에 남아야 할 '\(shown)'이 안 읽혔다")
        }
        #expect(offBottom.joined().contains("줄다리기"), "끝까지 굴린 칸에 마지막 문(줄다리기 — 0.4.9 에서 되살림)이 안 읽혔다")
        try ssSave(offShots, top: offTop, bottom: offBottom, name: "switch-four-off")

        // ② 모두 켜짐 — 새 판 없이 서버에서 켜면 같은 창에 네 칸 · 문이 다시 선다.
        let onStore = ssStore(off: [])
        await onStore.gameSwitches.refresh(force: true)
        onStore.isMiniGamePanelVisible = true
        onStore.hillDuel.doorOpen = true
        #expect(onStore.miniGameKind == .hill, "켜져 있는데 사람이 고른 게임(언덕)으로 안 열렸다")
        let onShots = try ssShoot(onStore)
        let onTop = try tdRead(onShots.top)
        let onBottom = try tdRead(onShots.bottom)
        let onAll = (onTop + onBottom).joined(separator: "\n")
        print("[게임 스위치] 켜짐 맨 위: \(onTop)")
        print("[게임 스위치] 켜짐 맨 아래: \(onBottom)")
        for shown in ["언덕", "탱크", "축구"] {
            #expect(onAll.contains(shown), "켰는데 '\(shown)'이 안 읽혔다")
        }
        // 0.4.9: 윷놀이 · 줄다리기 내림을 풀었다(#d_uplcKyndgOiX) — 스위치가 켜져 있으면 두 문이 읽힌다.
        #expect(onAll.contains("줄다리기") && offAll.contains("줄다리기"), "되살린 줄다리기 문이 화면에서 안 읽혔다")
        try ssSave(onShots, top: onTop, bottom: onBottom, name: "switch-all-on")
    }
}
