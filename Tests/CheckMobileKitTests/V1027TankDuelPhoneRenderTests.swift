import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 아잉 탱크 1:1 — 폰 판 화면 렌더(12-18 · #d_n2D4WxXkAbNo). 몸통은 폰 판 화면과 같은 함수(`GamesTankDuelMatchModel.duel` →
// `GamesTankDuelMatchColumn`)로 그린다. 진짜 코어 스토어 둘을 가짜 서버 · 모의망 위에서 굴려 세운다(맥 렌더 시험과 같은 받침).
// 기다림 · 판(두 자리) · 결과 × 어두운 · 밝은 모드 × 폭 390(아이폰 기본). PNG 는 `CHECK_TANK_DUEL_PHONE_RENDER_DIR`(없으면 임시 폴더).
// 대표 상시 규칙(두 모드는 색만 다르고 구성이 같다)은 같은 장면의 두 모드 크기가 같은지로 먼저 잰다.

private func tpSave(_ rep: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_TANK_DUEL_PHONE_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots/tank-duel-phone", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

@MainActor
private func tpShot(_ store: TankDuelStore, _ name: String, width: CGFloat = 390) throws -> [SCRMode: CGSize] {
    var sizes: [SCRMode: CGSize] = [:]
    for mode in SCRMode.allCases {
        let model = try #require(GamesTankDuelMatchModel.duel(store: store, now: store.uptime(), myName: TankDuelText.me, myCharacter: nil))
        let view = GamesTankDuelMatchColumn(model: model, sprites: GamesTankSprites(), screenWidth: width)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(width: width)
            .background(mode.background)
            .environment(\.colorScheme, mode.scheme)
        let rep = try scrBitmap(view, name)
        tpSave(rep, "\(name)-\(mode.rawValue)")
        sizes[mode] = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
    }
    return sizes
}

@MainActor
@Suite("탱크 1:1 폰 렌더 — 기다림 · 판(두 자리) · 결과 × 두 모드", .serialized)
struct V1027TankDuelPhoneRenderTests {
    @Test("기다림 → 판(왼쪽 · 오른쪽 자리) → 결과 — 두 모드 같은 크기 · 판 폭 = 화면 − 32")
    func screens() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock, liveTicks: 90 * 60, goldenTicks: 30 * 60)   // 실제 규칙(맥 렌더와 같다)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub, lag: 2)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "tp-a")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "tp-b")
        await a.refreshDoor(force: true)
        await b.refreshDoor(force: true)
        a.isWindowVisible = true
        b.isWindowVisible = true
        _ = try await tddAcceptedPair(server, a: a, b: b)
        await tddWait("A 판") { a.match != nil }

        let waiting = try tpShot(a, "01-waiting")
        #expect(waiting[.dark] == waiting[.light], "두 모드 구성이 다르다(크기): \(waiting)")
        #expect(GamesTankDuelLayout.canvasSize(screenWidth: 390) == CGSize(width: 358, height: 304))

        var shot = false
        for step in 0..<(30 * 140) {
            for (i, s) in [a, b].enumerated() {
                tddBot(s, step: step, fires: i == 1 || step % 3 == 0)
                s.tick()
            }
            net.step()
            await tddSettle(server, [a, b])
            if !shot, a.screen == .playing, b.screen == .playing, let e = a.session?.engine, e.tickNo > 60 * 4 {
                let right = try tpShot(a, "02-playing-a")
                let left = try tpShot(b, "02-playing-b")
                #expect(right[.dark] == right[.light] && left[.dark] == left[.light], "판 중 두 모드 크기가 다르다")
                shot = true
            }
            if a.match?.isFinished == true && b.match?.isFinished == true { break }
            clock.advance(1.0 / 30)
        }
        #expect(shot, "판 중 그림을 못 찍었다")
        #expect(a.match?.isFinished == true && b.match?.isFinished == true, "판이 안 끝났다")
        clock.advance(TankDuelStore.resultLockSeconds + 1)
        try? await Task.sleep(for: .seconds(TankDuelStore.resultLockSeconds + 0.3))   // 결과 단추 켜진 뒤
        let resultA = try tpShot(a, "03-result-a")
        _ = try tpShot(b, "03-result-b")
        #expect(resultA[.dark] == resultA[.light])
        a.reset()
        b.reset()
    }
}
