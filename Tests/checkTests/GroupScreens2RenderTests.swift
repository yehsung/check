import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 M4(맥 화면 2) — 대화방 · 순위 그룹/전체 · 확성기 그룹 · 가입(소셜 · 그룹 이메일) · 한 번 묻기 렌더.
// 새 화면마다 굳은 PNG(CHECK_GROUP_RENDER_DIR 가 있으면 ui2-*.png — 대표에게 보일 그림, 창은 안 띄운다) + 팝오버 700pt 상한 +
// 켜는 날 전(legacy) 그림이 새 상태와 무관하게 같은지(가입 화면 · 홈).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

@MainActor private func store2(_ host: String, bootstrap: AppBootstrap? = G2.boot(), function: String = #function,
                                handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}
@MainActor private func stop(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

private enum Render2Error: Error { case failed }

@MainActor
@discardableResult
private func shot(_ name: String, _ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw Render2Error.failed }
    if let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw Render2Error.failed }
        try png.write(to: url.appendingPathComponent("ui2-\(name).png"))
    }
    return bitmap
}

@MainActor
private func panel(_ store: WorkTimerStore) -> some View {
    GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
        .environment(\.groupPlainFieldPreview, true)
        .frame(width: CheckMenuView.contentColumnWidth)
        .padding(12)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
        .appUserAvatarCharacters(from: store)
}

@MainActor
private func column(_ view: some View) -> some View {
    view
        .environment(\.groupPlainFieldPreview, true)
        .frame(width: CheckMenuView.contentColumnWidth)
        .padding(12)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
}

private func heightPt(_ bitmap: NSBitmapImageRep) -> CGFloat { CGFloat(bitmap.pixelsHigh) / 2 }

@MainActor
private func sameImage(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> Bool {
    let cgA = try #require(a.cgImage)
    let cgB = try #require(b.cgImage)
    let diff = try #require(CheckRenderDiff(cgA, cgB))
    return diff.looksSame
}

@Suite(.serialized)
@MainActor
struct GroupScreens2RenderTests {
    // MARK: - 대화방

    @Test("렌더 — 대화방(남 · 나 · 이어 쓴 글 · 탈퇴 · 가린 글 · 사진 자리표) 통째 + 팝오버 안 + 빈 방 · 고르기 줄 배지")
    func renderChat() throws {
        let store = store2("group2-render-chat")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", count: 5),
                                                 F.row(F.teamB, "소마 연수생", role: "member", count: 79)]),
                        board: F.studyBoard(now: Date(), myRole: "owner"))
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        store.groupChat.messages = F.decode(GroupChatPage.self, G2.page(G2.roomItems)).items!.sorted { $0.messageId < $1.messageId }
        store.groupChat.loaded = true
        store.groupChat.olderCursor = .number(100)
        store.groupChat.draft = "점심 먹고 다시 올게요"
        try shot("chat", panel(store))
        let popover = try shot("chat-popover", CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))
        #expect(heightPt(popover) <= 700)

        store.groupChat.messages = []
        store.groupChat.olderCursor = nil
        store.groupChat.draft = ""
        store.groupChat.notice = "지금은 조용한 시간이라 보낼 수 없어요"
        try shot("chat-empty", panel(store))

        store.isGroupPanelVisible = false
        store.groupChat.closeRoom()
        store.groupChat.unread[F.teamA] = 3
        let home = try shot("home-chat-badge", CheckMenuView(store: store, previewClipsOverflowList: true))
        #expect(heightPt(home) <= 700)
    }

    // MARK: - 순위

    @Test("렌더 — 토큰 순위 [그룹] · [전체](공개를 안 켬 → 켜기) · 개인의 [그룹] — 팝오버 700pt 안")
    func renderTokenScopes() throws {
        let rows = F.decode([TokenBoardRow].self, G2.tokenRowJSON).toTokenBoardEntries().sortedByTotalDescending()
        let store = store2("group2-render-token")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.isTokenBoardVisible = true
        store.tokenBoard = rows
        store.tokenBoardLoaded = true
        let group = try shot("token-group", CheckMenuView(store: store, previewClipsOverflowList: true))
        #expect(heightPt(group) <= 700)

        store.groupRank.scope = .global
        store.groupRank.visibility = F.decode(RankVisibility.self, G2.rank(tokenGlobal: false))
        store.tokenBoard = []
        let optIn = try shot("token-global-optin", CheckMenuView(store: store, previewClipsOverflowList: true))
        #expect(heightPt(optIn) <= 700)

        let personal = store2("group2-render-token-personal")
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        personal.isTokenBoardVisible = true
        personal.tokenBoardLoaded = true
        try shot("token-personal", CheckMenuView(store: personal, previewClipsOverflowList: true))
    }

    // MARK: - 확성기

    @Test("렌더 — 확성기 작성기: 그룹 칩(둘 이상) · 개인(보낼 곳 없음) — 높이는 지금과 같다")
    func renderMegaphone() throws {
        let store = store2("group2-render-mega")
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마 연수생", role: "member")]))
        store.syncMegaphoneTeamForMode()
        let groups = try shot("megaphone-groups", column(MegaphoneComposer(store: store)))

        let personal = store2("group2-render-mega-personal")
        defer { stop(personal) }
        groupScreenSeed(personal, mine: F.mineJSON([]))
        let lone = try shot("megaphone-personal", column(MegaphoneComposer(store: personal)))

        let legacy = store2("group2-render-mega-legacy", bootstrap: nil)
        defer { stop(legacy) }
        let plain = try #require(CheckRenderSettle.bitmap(column(MegaphoneComposer(store: legacy)).fixedSize(), scale: 2))
        // 셋째 판(4-2-1): 작성기는 상점 자리의 따로 된 화면이라 상점 예산에 묶이지 않는다. 그룹이 하나 · legacy 면 칩 자리의 설명 줄을 뺐다
        // (사람 수는 보내기 판이 말한다) — 칩 줄 · 개인 막힘 줄(주황)이 선 쪽만 그 줄만큼 높다.
        // (칩 줄은 18pt · 막힘 줄은 caption2 한 줄이라 둘의 높이는 몇 pt 갈린다.)
        #expect(heightPt(plain) < heightPt(lone) && heightPt(lone) <= heightPt(groups),
                "칩 줄 · 막힘 줄 · 빈 자리 높이가 어긋났다: \(heightPt(groups)) · \(heightPt(lone)) · \(heightPt(plain))")
    }

    // MARK: - 가입 화면

    @Test("렌더 — 가입 · 로그인: 소셜(로그인 · 가입) · 그룹 이메일 가입 · legacy 는 판 정보가 와도 지금 그림 그대로")
    func renderLogin() throws {
        func signedOut(_ host: String, release: String?) -> WorkTimerStore {
            let store = store2(host, bootstrap: nil)
            store.session = nil
            store.syncMessage = "로그인 필요"
            if let release { store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, release) }
            return store
        }
        let social = signedOut("group2-render-login-social", release: #"{"status":"ok","mode":"group","features":{"social_login":true}}"#)
        defer { stop(social) }
        let signIn = try shot("login-social-signin", CheckMenuView(store: social).environment(\.groupPlainFieldPreview, true))
        #expect(heightPt(signIn) <= 700)
        social.groupAccount.signupAge14 = true
        let signUp = try shot("login-social-signup", CheckMenuView(store: social, initialAuthMode: .signUp))
        #expect(heightPt(signUp) <= 700)

        let group = signedOut("group2-render-login-group", release: #"{"status":"ok","mode":"group","features":{"social_login":false}}"#)
        defer { stop(group) }
        group.groupAccount.signupInviteCode = "AING2026"
        group.groupAccount.signupAge14 = true
        group.groupAccount.signupTermsAgreed = true
        let groupSignUp = try shot("login-group-signup",
                                   CheckMenuView(store: group, initialAuthMode: .signUp).environment(\.groupPlainFieldPreview, true))
        #expect(heightPt(groupSignUp) <= 700)

        // legacy — 판 정보(legacy · 소셜 끔)가 와도 지금 가입 화면과 같은 그림.
        let plain = signedOut("group2-render-login-plain", release: nil)
        let legacy = signedOut("group2-render-login-legacy", release: #"{"status":"ok","mode":"legacy","features":{"social_login":false}}"#)
        defer { stop(plain); stop(legacy) }
        let a = try shot("login-legacy-signup", CheckMenuView(store: plain, initialAuthMode: .signUp))
        let b = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: legacy, initialAuthMode: .signUp).fixedSize(), scale: 2))
        #expect(try sameImage(a, b), "legacy 가입 화면이 판 정보 때문에 달라졌다")
    }

    // MARK: - 한 번 묻기

    @Test("렌더 — 한 번 묻기(별명 · 나이/약관 · AI 토큰) 팀 카드 자리 · legacy 는 같은 부트 값이어도 지금 홈")
    func renderQuestions() throws {
        let profile = store2("group2-render-q-profile", bootstrap: G2.boot(me: #"{"display_name_pending":true}"#))
        defer { stop(profile) }
        groupScreenSeed(profile, mine: F.mineJSON([]))
        profile.groupAccount.profileName = "아잉러"
        profile.groupAccount.profileAge14 = true
        let p = try shot("question-profile", CheckMenuView(store: profile, previewPlainTextEditors: true))
        #expect(heightPt(p) <= 700)

        let age = store2("group2-render-q-age", bootstrap: G2.boot(me: #"{"age_confirmed":false}"#,
                                                                    release: #"{"terms_version":"2026-12-01"}"#))
        defer { stop(age) }
        groupScreenSeed(age, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]),
                        board: F.studyBoard(now: Date(), myRole: "member"))
        let a = try shot("question-age", CheckMenuView(store: age))
        #expect(heightPt(a) <= 700)

        let consent = store2("group2-render-q-consent", bootstrap: G2.boot(me: #"{"token_consent_needed":true}"#))
        defer { stop(consent) }
        groupScreenSeed(consent, mine: F.mineJSON([]))
        let c = try shot("question-consent", CheckMenuView(store: consent))
        #expect(heightPt(c) <= 700)

        // legacy: 같은 me 값(나이 미확인 · 토큰 물음)이어도 홈은 지금 그림 그대로.
        func legacyHome(_ host: String, me: String) -> WorkTimerStore {
            let store = store2(host, bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false, me: me))
            store.currentTeamID = F.teamA
            store.teamName = "아잉팀"
            store.teamMembers = [TeamMemberStatus(id: F.me, name: "예성", status: .offWork, updatedAt: nil,
                                                  currentSessionStartedAt: nil, weeklyDurationSeconds: 7_200)]
            store.syncMessage = "동기화됨"
            return store
        }
        let plain = legacyHome("group2-render-q-legacy-plain", me: "{}")
        let asked = legacyHome("group2-render-q-legacy-asked", me: #"{"age_confirmed":false,"token_consent_needed":true,"display_name_pending":true}"#)
        defer { stop(plain); stop(asked) }
        asked.groupChat.unread[F.teamA] = 5
        let x = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: plain).fixedSize(), scale: 2))
        let y = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: asked).fixedSize(), scale: 2))
        #expect(try sameImage(x, y), "legacy 홈이 한 번 묻기 · 대화방 상태 때문에 달라졌다")
    }
}
