import AppKit
import Foundation
import SwiftUI
import Testing
import Vision
@testable import check
@testable import CheckCore

// 0.4.6.1 — 실제 미니게임 창 화면(앱이 띄우는 그 뷰 `CheckMiniGameWindowView`)을 **화면 밖 창**(x = -30000)에 세워 본다.
// 창은 화면에 올리지 않는다(orderFront 없음 · 활성화 없음). 맥 미니게임 창은 늘 어두운 모양이다(`CheckMiniGameWindow` 가
// darkAqua 로 고정 — 0.4.6 도 같다). 그래서 시스템이 밝은 모드여도 같은 그림이다.
//   · 그린 픽셀을 글자 인식(Vision, 이 맥 안에서만)으로 읽어 세 게임(언덕 드라이브 · 아잉 탱크 · 박치기 축구) 이름이 어디에도 없고
//     남는 게임 이름은 읽히는지 잰다 — 같이 하기 칸 맨 위 · 맨 아래(끝까지 굴림) 두 장. 언덕 1:1 서버 문이 **열려 있어도**.
//   · `CHECK_04061_SHOT_DIR` 가 있으면 그 폴더에 PNG(2배)와 읽은 글을 남긴다(대표 확인 카드용).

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

@Suite(.serialized)
@MainActor
struct V04061TakedownScreenTests {
    @Test("0.4.6.1 실제 미니게임 창: 세 게임 이름이 어디에도 안 읽히고 다른 게임은 읽힌다(맨 위 · 맨 아래)")
    func theRealWindowShowsNoneOfTheThreeGames() throws {
        defer { MiniGameSpaceKey.remove() }
        let suite = CheckTestScratch.uniqueSuitePath()
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        // 지난번 언덕 드라이브를 골라 둔 사람 — 첫 화면이 타이밍 바여야 한다.
        defaults.set(MiniGameKind.hill.rawValue, forKey: WorkTimerStore.miniGameKindKey)
        let store = WorkTimerStore(environment: [:], defaults: defaults, workspaceNotifications: nil)
        store.isMiniGamePanelVisible = true
        // 언덕 1:1 서버 문이 열려 있어도(0.4.6 의 그 조건) 문이 서지 않아야 한다.
        store.hillDuel.doorOpen = true
        #expect(store.miniGameKind == .timingBar)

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

        let topText = try tdRead(top)
        let bottomText = try tdRead(bottom)
        let all = (topText + bottomText).joined(separator: "\n")
        print("[0.4.6.1] 맨 위 읽음: \(topText)")
        print("[0.4.6.1] 맨 아래 읽음: \(bottomText)")
        for hidden in ["언덕", "탱크", "박치기", "축구"] {
            #expect(!all.contains(hidden), "내린 게임 이름 '\(hidden)'이 화면에서 읽혔다")
        }
        // 기준선: 남는 게임 이름은 읽힌다(이 글자 읽기가 실제로 사이드바를 읽는다는 증거). 맨 아래는 알까기가 마지막 문.
        for shown in ["타이밍", "플래피", "길건너", "오목", "체스"] {
            #expect(topText.joined().contains(shown), "맨 위에 남아야 할 '\(shown)'이 안 읽혔다")
        }
        #expect(bottomText.joined().contains("알까기"), "끝까지 굴린 칸에 마지막 문(알까기)이 안 읽혔다")

        if let dir = ProcessInfo.processInfo.environment["CHECK_04061_SHOT_DIR"].map({ URL(fileURLWithPath: $0, isDirectory: true) }) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try top.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("minigame-window-top.png"))
            try bottom.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("minigame-window-bottom.png"))
            try ("맨 위\n" + topText.joined(separator: "\n") + "\n\n맨 아래\n" + bottomText.joined(separator: "\n") + "\n")
                .write(to: dir.appendingPathComponent("read-text.txt"), atomically: true, encoding: .utf8)
        }
    }
}
