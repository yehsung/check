import AppKit
import Foundation
import SwiftUI
import Testing
import Vision
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 d · D1 — 팝오버 맨 위 띠 넷(top-banners) · 받은 1:1 신청 띠(decl-03) · 판돈 글(decl-07) · 마작 띠 N(§3 h1).
//
// 시안: v3/ux3/mock/home/png/banner-{update,invite,duel-ongoing,room-open}_v3b.png · mock/other/sweep/png/decl03-{stake,nostake}_v3b.png.
// 화면마다 어두운 · 밝은 두 장을 그린다(`UX3_SHOTS_DIR` 가 있을 때만 PNG 로 쓴다 — 없으면 그리고 단언만). 구성(뺀 글이 없다 · 있어야 할
// 글이 있다)은 이 맥 안의 글자 읽기(Vision · 네트워크 없음)로 잰다 · 높이는 팝오버 높이 예산과 대조한다.

private enum UX3RenderError: Error { case failed }

private let ux3Now = Date(timeIntervalSince1970: 1_784_000_000)
private let ux3ShotsDir: String? = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]

private func ux3Defaults(_ suiteName: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: suiteName)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func ux3TeamStore() -> WorkTimerStore {
    let tmp = FileManager.default.temporaryDirectory
    let tokens = TokenUsageStore(
        defaults: ux3Defaults("check-ux3-top-banner-token-tests"),
        homeDirectory: tmp.appendingPathComponent("check-ux3-top-banner-token-home", isDirectory: true),
        cacheURL: tmp.appendingPathComponent("check-ux3-top-banner-token-cache.json", isDirectory: false)
    )
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: ux3Defaults("check-ux3-top-banner-tests"),
        tokenUsage: tokens
    )
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.displayNow = ux3Now
    store.teamMembers = [
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000002", name: "영식", status: .working, updatedAt: nil,
                         currentSessionStartedAt: ux3Now.addingTimeInterval(-3_905), weeklyDurationSeconds: 65_100,
                         avatarURL: CheckMascotAssets.url(for: .neutral)),
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000003", name: "민수", status: .working,
                         updatedAt: ux3Now.addingTimeInterval(-420), currentSessionStartedAt: ux3Now.addingTimeInterval(-7_620),
                         weeklyDurationSeconds: 28_800, lastSeenAt: ux3Now.addingTimeInterval(-420))
    ]
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    return store
}

private func ux3GomokuUser(_ name: String) -> GomokuUser {
    GomokuUser(id: "00000000-0000-0000-0000-000000000011", displayName: name, avatarURL: nil, characterID: "fox",
               isWorking: true, isCapable: true, inMatch: false)
}

private func ux3ChessUser(_ name: String) -> ChessUser {
    ChessUser(id: "00000000-0000-0000-0000-000000000012", displayName: name, avatarURL: nil, characterID: "shiba",
              isWorking: true, isCapable: true, inMatch: false)
}

/// 한 장을 그린다 — 어두운 · 밝은 외관을 둘 다 입힌다(NSAppearance 그리기 외관 + SwiftUI colorScheme).
@MainActor
private func ux3Bitmap(_ view: some View, dark: Bool) throws -> NSBitmapImageRep {
    let scheme: ColorScheme = dark ? .dark : .light
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme).fixedSize())
    renderer.scale = 2
    var result: NSBitmapImageRep?
    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let draw = {
        // 첫 두 장은 셋째 장부터와 다르게 구워질 수 있다(기억 — ImageRenderer 첫 두 장) · 셋째 장을 쓴다.
        for _ in 0..<3 {
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation else { continue }
            result = NSBitmapImageRep(data: tiff)
        }
    }
    if let appearance { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
    guard let result else { throw UX3RenderError.failed }
    return result
}

private func ux3Save(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let dir = ux3ShotsDir, let data = bitmap.representation(using: .png, properties: [:]) else { return }
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
}

/// 그림의 글자를 읽는다(한국어 · 정확 모드 · 이 맥 안에서만).
private func ux3Read(_ bitmap: NSBitmapImageRep) throws -> String {
    guard let image = bitmap.cgImage else { return "" }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["ko-KR", "en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

/// 띠 하나만(팝오버 본문 열 폭).
@MainActor
private func ux3Alone(_ view: some View) -> some View {
    view.frame(width: CheckMenuView.contentColumnWidth).padding(12).background(CheckTheme.background)
}

@MainActor
@Suite("맥 셋째 판 · 팝오버 맨 위 띠(top-banners · decl-03)", .serialized)
struct UX3TopBannerRenderTests {
    // MARK: 차례 · 술어(순수)

    @Test("받은 신청 차례: 끝나는 시각이 이른 것 먼저 · 모르는 것은 뒤 · 같으면 게임 차례")
    func orderPicksTheSoonestExpiry() {
        #expect(TopBannerOrder.firstIndex(expiries: []) == nil)
        #expect(TopBannerOrder.firstIndex(expiries: [100, 50, 70]) == 1)
        #expect(TopBannerOrder.firstIndex(expiries: [nil, 90, nil]) == 1)
        #expect(TopBannerOrder.firstIndex(expiries: [nil, nil]) == 0)
        #expect(TopBannerOrder.firstIndex(expiries: [60, 60]) == 0)
    }

    @Test("신청 띠 둘째 줄: 판돈 · 막힌 까닭 · 외 N건 가운데 하나라도 있을 때만(decl-03 #3)")
    func secondLineOnlyWhenItSaysSomething() {
        typealias Card = DuelInviteBannerCard<EmptyView>
        #expect(Card.hasSecondLine(stake: 5, moreCount: 0, blockReason: nil))
        #expect(!Card.hasSecondLine(stake: 0, moreCount: 0, blockReason: nil))
        #expect(!Card.hasSecondLine(stake: nil, moreCount: 0, blockReason: nil))
        #expect(Card.hasSecondLine(stake: 0, moreCount: 1, blockReason: nil))
        #expect(Card.hasSecondLine(stake: 0, moreCount: 0, blockReason: "같은 그룹"))
        #expect(TopBannerText.countdown(47.2) == "48초")
        #expect(TopBannerText.countdown(-3) == "0초")
        #expect(TopBannerText.more(1) == "외 1건")
        #expect(TopBannerText.view == "보기")
        #expect(TopBannerText.shortGameName("1:1 알까기") == "알까기")
        #expect(TopBannerText.roomHelp(waitedSeconds: 725) == "12분째 · 누가 들어오면 바로 시작해요")
    }

    @Test("마작 판 나눔 글에 글자 N 이 남지 않는다(§3 h1)")
    func mahjongSubtitleHasNoLetterN() {
        let line = MahjongInviteText.bannerSubtitle(stake: 5)
        #expect(line == "4인 · 1위 +10 · 2위 본전 · 3·4위 −5")
        #expect(!line.contains("N"))
    }

    @Test("새 버전 띠: 버전마다 처음 한 번만 펼침 — 펼친 팝오버가 닫히면 그 버전을 봤다로 적고, ▾ 펼침은 닫히면 풀린다")
    func updateBannerExpandsOncePerVersion() {
        let defaults = ux3Defaults("check-ux3-update-banner-memory")
        let memory = UpdateBannerMemory(defaults: defaults)
        #expect(memory.isExpanded(version: "v0.4.7"))
        memory.notePresented(version: "v0.4.7")
        #expect(memory.isExpanded(version: "v0.4.7"), "보여 주는 팝오버 안에서는 펼친 채로 남는다")
        memory.popoverDidClose()
        #expect(!memory.isExpanded(version: "v0.4.7"))
        #expect(defaults.string(forKey: UpdateBannerMemory.defaultsKey) == "v0.4.7")
        memory.disclosure = true
        #expect(memory.isExpanded(version: "v0.4.7"))
        memory.popoverDidClose()
        #expect(!memory.isExpanded(version: "v0.4.7"), "▾ 펼침은 다음에 열면 다시 접힌다")
        #expect(memory.isExpanded(version: "v0.4.8"), "새 버전은 다시 한 번 펼친다")
        #expect(UpdateBannerMemory(defaults: defaults).shownVersion == "v0.4.7", "적은 값은 다시 켜도 남는다")
    }

    // MARK: ⑤ 팝오버 맨 위 띠 넷

    @Test("새 버전 띠: 접힌 한 줄 — 버전 번호 · 노트가 없고 높이는 한 줄 예산")
    func updateBannerCollapsed() throws {
        let plain = try ux3Bitmap(CheckMenuView(store: ux3TeamStore()), dark: true)
        for dark in [true, false] {
            let view = CheckMenuView(store: ux3TeamStore(), previewUpdateBanner: true,
                                     previewUpdateNotes: ["1:1 신청 띠를 한 줄로 줄였어요", "새 버전 띠를 접었어요"],
                                     previewUpdateBannerExpanded: false)
            let bitmap = try ux3Bitmap(view, dark: dark)
            ux3Save(bitmap, "top-banners-update-\(dark ? "dark" : "light").png")
            let grown = Double(bitmap.pixelsHigh - plain.pixelsHigh) / 2
            #expect(abs(grown - Double(CheckMenuView.updateBannerCollapsedHeight)) <= 1,
                    "접힌 새 버전 띠가 팝오버를 \(grown)pt 늘렸는데 예산은 \(CheckMenuView.updateBannerCollapsedHeight)pt")
            let text = try ux3Read(bitmap)
            #expect(text.contains("새 버전이 나왔어요"), "접힌 줄 글이 없다: \(text)")
            #expect(text.contains("지금 업데이트"))
            #expect(!text.replacingOccurrences(of: "O", with: "0").contains("v0.3.0"), "접힌 줄에 버전 번호가 남았다")
            #expect(!text.contains("한 줄로 줄였어요"), "접힌 줄에 노트가 남았다")
            #expect(!text.contains("명령 복사") && !text.contains("직접 받기"), "접힌 줄에 폴백 단추가 남았다")
        }
        // 펼친 모습(처음 한 번)은 예전 산식 그대로다 — 짝 게이트.
        let expanded = try ux3Bitmap(CheckMenuView(store: ux3TeamStore(), previewUpdateBanner: true,
                                                   previewUpdateBannerExpanded: true), dark: true)
        let grownExpanded = Double(expanded.pixelsHigh - plain.pixelsHigh) / 2
        #expect(abs(grownExpanded - Double(CheckMenuView.updateBannerHeight)) <= 1,
                "펼친 새 버전 띠가 \(grownExpanded)pt 인데 예산은 \(CheckMenuView.updateBannerHeight)pt")
        ux3Save(expanded, "top-banners-update-expanded-dark.png")
        // 글자 읽기는 'v0.3.0' 의 0 을 영문 O 로 읽기도 한다(그림은 같다) — 숫자 자리의 O 를 0 으로 맞춰 견준다.
        let expandedText = try ux3Read(expanded).replacingOccurrences(of: "O", with: "0")
        #expect(expandedText.contains("v0.3.0"), "펼친 모습(▾ 안)에 버전 번호가 없다: \(expandedText)")
    }

    @Test("1:1 신청이 둘: 남은 시간이 짧은 것이 먼저 서고 '외 1건' · 둘째 줄은 판돈만")
    func twoInvitesShowSoonestWithMore() throws {
        let plain = try ux3Bitmap(CheckMenuView(store: ux3TeamStore()), dark: true)
        let gomoku = GomokuInvite(id: "in-g", peer: ux3GomokuUser("민수"), stake: 5, expiresAt: Date().addingTimeInterval(48))
        let chess = ChessInvite(id: "in-c", peer: ux3ChessUser("서연"), stake: 3, expiresAt: Date().addingTimeInterval(55))
        for dark in [true, false] {
            let view = CheckMenuView(store: ux3TeamStore(), previewGomokuInvite: gomoku, previewChessInvite: chess)
            let bitmap = try ux3Bitmap(view, dark: dark)
            ux3Save(bitmap, "top-banners-invite-\(dark ? "dark" : "light").png")
            let grown = Double(bitmap.pixelsHigh - plain.pixelsHigh) / 2
            #expect(abs(grown - Double(CheckMenuView.gomokuInviteBannerHeight)) <= 1, "신청 띠 \(grown)pt ≠ 예산")
            #expect(Double(bitmap.pixelsHigh) / 2 <= 700)
            let text = try ux3Read(bitmap)
            #expect(text.contains("오목 대결을 신청했어요"), "먼저 끝나는 오목 신청이 서야 한다: \(text)")
            #expect(!text.contains("체스 대결을 신청했어요"), "띠는 한 번에 하나다")
            #expect(text.contains("외 1건"), "'외 1건' 이 없다: \(text)")
            #expect(text.contains("판돈"))
            #expect(!text.contains("수락하면") && !text.contains("응답하세요") && !text.contains("이기면"), "덜어 낸 설명이 남았다: \(text)")
        }
        // 차례가 바뀌면(체스가 먼저 끝남) 체스가 선다.
        let soonChess = ChessInvite(id: "in-c", peer: ux3ChessUser("서연"), stake: 3, expiresAt: Date().addingTimeInterval(20))
        let flipped = try ux3Bitmap(CheckMenuView(store: ux3TeamStore(), previewGomokuInvite: gomoku, previewChessInvite: soonChess),
                                    dark: true)
        #expect(try ux3Read(flipped).contains("체스 대결을 신청했어요"), "남은 시간이 짧은 체스 신청이 먼저 서지 않았다")
    }

    @Test("1:1 창을 닫았는데 판이 계속: 한 줄 '민수님과 오목 대결 중 [돌아가기]'")
    func ongoingDuelOneLine() throws {
        let plain = try ux3Bitmap(CheckMenuView(store: ux3TeamStore()), dark: true)
        let item = OngoingDuelBannerItem(icon: "circle.grid.3x3.fill", game: "오목", peerName: "민수", open: {})
        for dark in [true, false] {
            let bitmap = try ux3Bitmap(CheckMenuView(store: ux3TeamStore(), previewOngoingDuel: item), dark: dark)
            ux3Save(bitmap, "top-banners-duel-ongoing-\(dark ? "dark" : "light").png")
            let grown = Double(bitmap.pixelsHigh - plain.pixelsHigh) / 2
            #expect(abs(grown - Double(CheckMenuView.topLineBannerHeight)) <= 1, "판 계속 띠 \(grown)pt ≠ 한 줄 예산")
            let text = try ux3Read(bitmap)
            #expect(text.contains("민수님과 오목 대결 중"), "판 계속 띠 글이 없다: \(text)")
            #expect(text.contains("돌아가기"))
            #expect(!text.contains("계속돼요"), "덜어 낸 설명이 남았다")
        }
    }

    @Test("내 1:1 방을 열어 둔 동안: 한 줄 '오목 방 열어 둠 · 💎 5 [방 보기][닫기]' · 기다린 시간은 말풍선에만")
    func roomOpenOneLine() throws {
        let plain = try ux3Bitmap(CheckMenuView(store: ux3TeamStore()), dark: true)
        let room = DuelRoom(id: "room-1", game: .gomoku, stake: 5, createdMs: ux3Now.timeIntervalSince1970 * 1000 - 725_000)
        let item = OpenDuelRoomBannerItem(icon: "circle.grid.3x3.fill", game: "오목", stake: 5, room: room)
        for dark in [true, false] {
            let bitmap = try ux3Bitmap(CheckMenuView(store: ux3TeamStore(), previewOpenDuelRoom: item), dark: dark)
            ux3Save(bitmap, "top-banners-room-open-\(dark ? "dark" : "light").png")
            let grown = Double(bitmap.pixelsHigh - plain.pixelsHigh) / 2
            #expect(abs(grown - Double(CheckMenuView.topLineBannerHeight)) <= 1, "방 띠 \(grown)pt ≠ 한 줄 예산")
            let text = try ux3Read(bitmap)
            #expect(text.contains("오목 방 열어 둠"), "방 띠 글이 없다: \(text)")
            #expect(text.contains("방 보기") && text.contains("닫기"))
            #expect(!text.contains("분째") && !text.contains("바로 시작"), "말풍선으로 옮긴 글이 띠에 남았다")
        }
    }

    // MARK: ① ② 받은 신청 띠(decl-03)

    @Test("판돈이 있는 신청(알까기): 둘째 줄 '판돈 💎 5' 만 · '48초' · 셋째 단추 [보기]")
    func stakeInviteBanner() throws {
        let invite = AlkkagiInvite(id: "in-a", opponent: AlkkagiPeer(id: "u-11", displayName: "민수"),
                                   expiresAtMs: 1_000_048_000, stake: 5)
        for dark in [true, false] {
            let banner = AlkkagiInviteBanner(invite: invite, isBusy: false, serverNowMs: { 1_000_000_100 },
                                             onAccept: {}, onDecline: {}, onOpen: {})
            let bitmap = try ux3Bitmap(ux3Alone(banner), dark: dark)
            ux3Save(bitmap, "decl-03-invite-banner-stake-\(dark ? "dark" : "light").png")
            let text = try ux3Read(bitmap)
            #expect(text.contains("알까기 대결을 신청했어요"), "\(text)")
            #expect(text.contains("판돈") && text.contains("48초"), "판돈 · 48초 가 없다: \(text)")
            #expect(text.contains("보기"), "셋째 단추 [보기] 가 없다")
            #expect(!text.contains("응답하세요") && !text.contains("이기면") && !text.contains("0:48"), "덜어 낸 글이 남았다: \(text)")
        }
    }

    @Test("판돈이 없는 신청(박치기 축구): 둘째 줄이 통째로 빠져 한 줄 낮고 셋째 단추는 [보기]")
    func noStakeInviteBanner() throws {
        let room = BumpSoccerDuelInviteRow(matchId: "m-1", from: BumpSoccerDuelPeerRow(id: "u-12", displayName: "도전자"), stake: 0)
        var heights: [Double] = []
        for dark in [true, false] {
            let banner = BumpSoccerInviteBanner(room: room, onJoin: {}, onDecline: {}, onOpen: {})
            let bitmap = try ux3Bitmap(ux3Alone(banner), dark: dark)
            ux3Save(bitmap, "decl-03-invite-banner-nostake-\(dark ? "dark" : "light").png")
            heights.append(Double(bitmap.pixelsHigh) / 2)
            let text = try ux3Read(bitmap)
            #expect(text.contains("보기") && !text.contains("열기"), "셋째 단추가 [보기] 가 아니다: \(text)")
            #expect(!text.contains("판돈 없이") && !text.contains("1:1 ·"), "판돈 없는 판의 둘째 줄이 남았다: \(text)")
        }
        // 두 줄 띠보다 낮다 — 예산(`inviteBannerOneLineHeight`)과 같은 차이.
        let twoLine = BumpSoccerDuelInviteRow(matchId: "m-2", from: BumpSoccerDuelPeerRow(id: "u-12", displayName: "도전자"), stake: 5)
        let tall = try ux3Bitmap(ux3Alone(BumpSoccerInviteBanner(room: twoLine, onJoin: {}, onDecline: {}, onOpen: {})), dark: true)
        let diff = Double(tall.pixelsHigh) / 2 - heights[0]
        let budgetDiff = Double(CheckMenuView.gomokuInviteBannerHeight - CheckMenuView.inviteBannerOneLineHeight)
        #expect(abs(diff - budgetDiff) <= 1, "한 줄 띠가 \(diff)pt 낮은데 예산 차이는 \(budgetDiff)pt")
        #expect(heights[0] == heights[1], "어두운 · 밝은 모드의 띠 높이가 다르다(구성이 같아야 한다)")
    }

    @Test("판돈 없는 신청을 팝오버에 얹으면 한 줄 낮은 예산만큼 자란다(줄다리기 · 판돈 0)")
    func noStakeInviteFitsPopoverBudget() throws {
        let plain = try ux3Bitmap(CheckMenuView(store: ux3TeamStore()), dark: true)
        let row = TugInviteRow(matchId: "t-1", from: TugPeerRow(id: "u-13", displayName: "지수"), stake: 0)
        let bitmap = try ux3Bitmap(CheckMenuView(store: ux3TeamStore(), previewTugInvite: row), dark: true)
        let grown = Double(bitmap.pixelsHigh - plain.pixelsHigh) / 2
        #expect(abs(grown - Double(CheckMenuView.inviteBannerOneLineHeight)) <= 1,
                "판돈 없는 신청 띠가 \(grown)pt 늘렸는데 예산은 \(CheckMenuView.inviteBannerOneLineHeight)pt")
    }
}
