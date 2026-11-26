import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 가입 전 별명 미리 확인 렌더 — 그룹 이메일 가입(쓸 수 있어요 · 이미 있음 · 쓸 수 없는 낱말) · 소셜 첫 로그인 별명 정하기(이미 있음) ·
// 함수 없는 서버(줄 자리 없음). 굳은 PNG 는 CHECK_GROUP_RENDER_DIR 가 있으면 `ui3-signup-name-*.png`(창은 안 띄운다).
// legacy 가입 화면은 새 칸과 무관하게 지금 그림 그대로다(LegacyBaselineTests 의 d190aabe 기준선이 잰다 — 여기선 같은 판끼리도 한 번 더).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

private enum NameRenderError: Error { case failed }

@MainActor
@discardableResult
private func shot(_ name: String, _ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw NameRenderError.failed }
    if let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw NameRenderError.failed }
        try png.write(to: url.appendingPathComponent("ui3-signup-name-\(name).png"))
    }
    return bitmap
}

private func heightPt(_ bitmap: NSBitmapImageRep) -> CGFloat { CGFloat(bitmap.pixelsHigh) / 2 }

@MainActor
private func sameImage(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> Bool {
    let cgA = try #require(a.cgImage)
    let cgB = try #require(b.cgImage)
    let diff = try #require(CheckRenderDiff(cgA, cgB))
    return diff.looksSame
}

@MainActor
private func signedOut(_ host: String, release: String?) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: nil)
    store.session = nil
    store.syncMessage = "로그인 필요"
    if let release { store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, release) }
    return store
}

private let groupRelease = #"{"status":"ok","mode":"group","features":{"social_login":false}}"#

@Suite(.serialized)
@MainActor
struct GroupSignupNameCheckRenderTests {
    @Test("렌더 — 그룹 이메일 가입 별명 줄 셋(쓸 수 있어요 · 이미 있는 별명 · 쓸 수 없는 낱말) · 함수 없는 서버는 줄 자리 없음 · 700pt 안")
    func renderGroupSignUpNameLines() throws {
        func form(_ host: String, name: String, line: DisplayNameCheckLine?, unavailable: Bool = false) -> WorkTimerStore {
            let store = signedOut(host, release: groupRelease)
            store.displayName = name
            store.email = "aing@example.com"
            store.groupAccount.signupAge14 = true
            store.groupAccount.signupTermsAgreed = true
            store.groupAccount.signupNameCheck = line
            store.groupAccount.nameCheckUnavailable = unavailable
            return store
        }
        let ok = form("name-render-ok", name: "아잉러",
                      line: DisplayNameCheckLine(text: GroupAccountCopy.nameAvailable, tone: .available, blocksSubmit: false))
        let taken = form("name-render-taken", name: "예성",
                         line: DisplayNameCheckLine(text: GroupAccountCopy.nameTaken, tone: .problem, blocksSubmit: true))
        let forbidden = form("name-render-forbidden", name: "나쁜말",
                             line: DisplayNameCheckLine(text: GroupAccountCopy.nameForbiddenWord, tone: .problem, blocksSubmit: false))
        let waiting = form("name-render-waiting", name: "아잉러", line: nil)
        let old = form("name-render-old-server", name: "아잉러", line: nil, unavailable: true)
        defer { for store in [ok, taken, forbidden, waiting, old] { groupScreenStopLoops(store) } }
        #expect(!taken.canSubmitGroupSignUp && ok.canSubmitGroupSignUp && forbidden.canSubmitGroupSignUp)

        func view(_ store: WorkTimerStore) -> some View {
            CheckMenuView(store: store, initialAuthMode: .signUp).environment(\.groupPlainFieldPreview, true)
        }
        let a = try shot("ok", view(ok))
        let b = try shot("taken", view(taken))
        let c = try shot("forbidden", view(forbidden))
        let w = try #require(CheckRenderSettle.bitmap(view(waiting).fixedSize(), scale: 2))
        let o = try shot("old-server", view(old))
        for bitmap in [a, b, c, o] { #expect(heightPt(bitmap) <= 700) }
        // 줄 자리는 결과가 없어도 높이를 지킨다(입력 중 카드가 튀지 않게) — 함수가 없는 서버만 자리째 없다.
        #expect(heightPt(a) == heightPt(w) && heightPt(b) == heightPt(w) && heightPt(c) == heightPt(w))
        #expect(heightPt(o) < heightPt(w), "함수가 없는 서버에 빈 줄 자리가 남았다")
        #expect(!(try sameImage(a, w)), "쓸 수 있어요 줄이 안 그려졌다")
        #expect(!(try sameImage(a, b)))
    }

    @Test("렌더 — 소셜 첫 로그인 별명 정하기(이미 있는 별명 · [시작하기] 잠금) · 쓸 수 있어요")
    func renderProfileQuestionNameLine() throws {
        func profile(_ host: String, line: DisplayNameCheckLine?) -> WorkTimerStore {
            let store = groupScreenStore(host, bootstrap: G2.boot(me: #"{"display_name_pending":true}"#))
            groupScreenSeed(store, mine: F.mineJSON([]))
            store.groupAccount.profileName = "민지"
            store.groupAccount.profileAge14 = true
            store.groupAccount.profileTermsAgreed = true
            store.groupAccount.profileNameCheck = line
            return store
        }
        let taken = profile("name-render-profile-taken",
                            line: DisplayNameCheckLine(text: GroupAccountCopy.nameTaken, tone: .problem, blocksSubmit: true))
        let ok = profile("name-render-profile-ok",
                         line: DisplayNameCheckLine(text: GroupAccountCopy.nameAvailable, tone: .available, blocksSubmit: false))
        defer { groupScreenStopLoops(taken); groupScreenStopLoops(ok) }
        #expect(!taken.canSubmitCompleteProfile && ok.canSubmitCompleteProfile)
        let t = try shot("profile-taken", CheckMenuView(store: taken, previewPlainTextEditors: true).environment(\.groupPlainFieldPreview, true))
        let k = try shot("profile-ok", CheckMenuView(store: ok, previewPlainTextEditors: true).environment(\.groupPlainFieldPreview, true))
        #expect(heightPt(t) <= 700 && heightPt(k) <= 700)
        #expect(!(try sameImage(t, k)))
    }

    @Test("legacy 가입 화면 — 별명 확인 상태가 남아 있어도 지금 그림 그대로(줄 자리 없음)")
    func legacySignUpIgnoresNameCheckState() throws {
        let plain = signedOut("name-render-legacy-plain", release: nil)
        let dirty = signedOut("name-render-legacy-dirty", release: #"{"status":"ok","mode":"legacy","features":{"social_login":false}}"#)
        defer { groupScreenStopLoops(plain); groupScreenStopLoops(dirty) }
        dirty.groupAccount.signupNameCheck = DisplayNameCheckLine(text: GroupAccountCopy.nameTaken, tone: .problem, blocksSubmit: true)
        let a = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: plain, initialAuthMode: .signUp).fixedSize(), scale: 2))
        let b = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: dirty, initialAuthMode: .signUp).fixedSize(), scale: 2))
        #expect(try sameImage(a, b), "legacy 가입 화면에 별명 줄이 섰다")
        #expect(dirty.canSubmitSignUp == plain.canSubmitSignUp, "legacy 가입 단추 판정이 바뀌었다")
    }
}
