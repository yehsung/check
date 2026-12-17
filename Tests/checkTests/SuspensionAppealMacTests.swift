import AppKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 A15 — 이용 정지 이의 신청(대표 #d_OMdWyn3EUDJx "막힐 때 뜨는 한 줄 옆과 제보 화면 맨 위에만" · 서버 그대로).
// 글은 아이폰이 정한 공용 SuspensionAppeal(d18ff46ea 를 가져옴) — 세 기기 같은 글.
@MainActor
@Suite("맥 0.4.9 — 이용 정지 이의 신청(A15)", .serialized)
struct SuspensionAppealMacTests {
    private func store(_ label: String) -> WorkTimerStore {
        let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "anon"],
                                   defaults: CheckTestScratch.defaults("suspension-appeal-\(label)"))
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "me")
        return store
    }

    @Test("막힘 줄 — 메시지 · 대결 8종 · 그룹 사진 · 대화방 가리기 정지 글만, 다른 글은 아님")
    func blockedLines() {
        #expect(SuspensionAppealMac.isBlockedLine(MessageNoticeText.suspended))
        #expect(SuspensionAppealMac.isBlockedLine(DuelGroupText.suspended))
        #expect(SuspensionAppealMac.isBlockedLine(GroupPhotoCopy.suspended))
        #expect(SuspensionAppealMac.isBlockedLine(GroupChatHideCopy.suspended))
        #expect(!SuspensionAppealMac.isBlockedLine(GroupChatHideCopy.hideFailed))
        #expect(!SuspensionAppealMac.isBlockedLine(WorkTimerStore.messageSentNotice))
        #expect(!SuspensionAppealMac.isBlockedLine(nil))
    }

    @Test("[이의 신청] — 제보 보내기 화면 · 종류 '요청' · 글 머리 하나 · 쓰던 글은 머리 뒤에 남음 · 로그아웃이면 아무 일 없음")
    func opensFeedbackPrefilled() {
        let store = store("open")
        store.feedbackKind = .bug
        store.feedbackDraft = "  잘못 막힌 것 같아요 "
        store.ultraUnlimited = true
        store.feedbackShowsInbox = true
        store.openSuspensionAppeal()
        #expect(store.isFeedbackPanelVisible)
        #expect(!store.feedbackShowsInbox)
        #expect(store.feedbackKind == .request)
        #expect(store.feedbackDraft == "이용 정지 이의: 잘못 막힌 것 같아요")
        store.openSuspensionAppeal()
        #expect(store.feedbackDraft == "이용 정지 이의: 잘못 막힌 것 같아요", "두 번 눌러도 머리는 하나")

        let signedOut = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "anon"],
                                       defaults: CheckTestScratch.defaults("suspension-appeal-out"))
        signedOut.openSuspensionAppeal()
        #expect(!signedOut.isFeedbackPanelVisible)
        #expect(signedOut.feedbackDraft.isEmpty)
    }

    @Test("단추는 문이 있을 때만 · 대기창 알약은 정지 줄이면 누름을 받고 머문다 · 다른 줄은 그대로")
    func toastAndButtonGate() {
        let saved = SuspensionAppealMac.open
        defer { SuspensionAppealMac.open = saved }
        SuspensionAppealMac.open = nil
        #expect(!DuelLobbyToastHost.appealable(DuelLobbyNotice(text: DuelGroupText.suspended, kind: .warning)))
        var opened = 0
        SuspensionAppealMac.open = { opened += 1 }
        #expect(DuelLobbyToastHost.appealable(DuelLobbyNotice(text: DuelGroupText.suspended, kind: .warning)))
        #expect(!DuelLobbyToastHost.appealable(DuelLobbyNotice(text: "상대가 나갔어요", kind: .info)))
        SuspensionAppealMac.open?()
        #expect(opened == 1)
    }

    @Test("그림 — 메시지 막힘 줄 · 대기창 알약 · 제보 맨 위 줄(두 외양 같은 크기)")
    func renders() throws {
        let saved = SuspensionAppealMac.open
        defer { SuspensionAppealMac.open = saved }
        SuspensionAppealMac.open = {}
        let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
        func save(_ rep: NSBitmapImageRep, _ name: String) throws {
            guard let dir else { return }
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try #require(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        // 대기창 알약(게임 창은 늘 어둡다).
        let toast = try #require(PopoverGiftScreensTests.bitmap(
            DuelLobbyToast(notice: DuelLobbyNotice(text: DuelGroupText.suspended, kind: .warning)).padding(20)
                .background(DuelLobbyTheme.background), dark: true))
        try save(toast, "appeal-lobby-toast.png")
        // 제보 화면 맨 위 줄 — 팝오버는 늘 어둡지만 두 외양 크기가 같은지 잰다.
        var sizes: [CGSize] = []
        for dark in [true, false] {
            let rep = try #require(PopoverGiftScreensTests.bitmap(
                SuspensionAppealFeedbackLine(onAppeal: {}).frame(width: 300).padding(12).background(CheckTheme.background), dark: dark))
            sizes.append(rep.size)
            try save(rep, "appeal-feedback-line-\(dark ? "dark" : "light").png")
        }
        #expect(sizes[0] == sizes[1])
        // 제보 화면 전체(정지 중).
        let suspended = self.store("render")
        let json = #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true},"me":{"suspended":{"until":"2026-12-31T00:00:00+00:00","reason":"spam"}},"limits":{"teams_max":5,"team_member_cap_default":50}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        suspended.appBootstrap = try decoder.decode(AppBootstrap.self, from: Data(json.utf8))
        suspended.openSuspensionAppeal()
        #expect(suspended.isAccountSuspended)
        let panel = try #require(PopoverGiftScreensTests.bitmap(
            CheckFeedbackView(store: suspended, rendersPlainTextEditor: true, clipsOverflowInsteadOfScroll: true,
                              now: Date(timeIntervalSince1970: 1_797_660_000), onBack: {})
                .frame(width: FeedbackPanelLayout.contentWidth + 24)
                .background(CheckTheme.background), dark: true))
        try save(panel, "appeal-feedback-panel.png")
        // 정지 줄은 제 높이(32 + 간격 8)만 더한다 — 목록이 길면 그만큼 깎여 창 상한은 그대로(extraChromeHeight 규약).
        let plain = self.store("render-plain")
        plain.openFeedbackPanel()
        let plainPanel = try #require(PopoverGiftScreensTests.bitmap(
            CheckFeedbackView(store: plain, rendersPlainTextEditor: true, clipsOverflowInsteadOfScroll: true,
                              now: Date(timeIntervalSince1970: 1_797_660_000), onBack: {})
                .frame(width: FeedbackPanelLayout.contentWidth + 24)
                .background(CheckTheme.background), dark: true))
        let lineBudget = Int((SuspensionAppealFeedbackLine.height + FeedbackPanelLayout.blockSpacing) * 2) + 2
        #expect(panel.pixelsHigh - plainPanel.pixelsHigh <= lineBudget,
                "정지 줄 \(panel.pixelsHigh) vs 보통 \(plainPanel.pixelsHigh) — 줄이 제 높이보다 더 밀었다")
    }
}
