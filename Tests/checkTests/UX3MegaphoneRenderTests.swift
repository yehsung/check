import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 b · B1 (2026-12-12 · 대표 결재 #d_UMZl7FceLmbN — 인계 4-2-3 · 5-3 · 4-2-1 · 4-2-2).
//
// ① 받는 확성기 배너 ··· — 신고 · 차단(남의 배너만) · 그룹에서 내리기(내 그룹 모두의 그룹장 · 부그룹장) · 운영자 내리기.
//    시트는 팝오버의 1:1 대화 자리에 서고(배너 패널은 키를 안 잡는다), 메뉴가 떠 있는 동안 1분 타이머는 멈춘다.
// ② 지난 확성기 문 · 목록을 맥 어디에서도 닿지 않게 뺐다.
// ③ 확성기 쓰기 화면 — '‹ 확성기 · 💎30' 따로 된 화면 · 그룹 · 글 · 보내기만.
// ④ 콕 위 울트라 0개 '상점에서 사기 ›'(파랑 문).
//
// 렌더는 `UX3_SHOTS_DIR` 가 있을 때만 PNG 를 `<screen-id>-<상태>-dark.png` / `-light.png` 로 쓴다. 맥 테마(`CheckTheme`)는 색이 고정이라
// 두 모드의 그림은 시스템 부품 말고는 같다(구성 · 순서 · 글은 늘 같다 — 상시 규칙 1).

// MARK: - 도우미

@MainActor
private enum UX3B {
    static let schemes: [(name: String, scheme: ColorScheme, appearance: NSAppearance.Name)] = [
        ("dark", .dark, .darkAqua), ("light", .light, .aqua),
    ]

    /// 그 모드로 굳을 때까지 구운 그림(폭은 내용이 정한다).
    static func bitmap(_ view: some View, scheme: ColorScheme, appearance: NSAppearance.Name) -> NSBitmapImageRep? {
        var rep: NSBitmapImageRep?
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            rep = CheckRenderSettle.bitmap(view.environment(\.colorScheme, scheme).fixedSize(), scale: 2)
        }
        return rep
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"], !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url.appendingPathComponent(name))
    }

    /// 두 모드를 다 그리고(있으면 저장), 두 그림의 크기가 같은지(구성이 같다) 본다.
    @discardableResult
    static func shoot(_ id: String, _ state: String, _ view: some View) throws -> NSBitmapImageRep {
        var reps: [NSBitmapImageRep] = []
        for mode in schemes {
            let rep = try #require(bitmap(view, scheme: mode.scheme, appearance: mode.appearance), "\(id)-\(state)-\(mode.name) 렌더 실패")
            save(rep, "\(id)-\(state)-\(mode.name).png")
            reps.append(rep)
        }
        #expect(reps[0].pixelsWide == reps[1].pixelsWide && reps[0].pixelsHigh == reps[1].pixelsHigh,
                "\(id)-\(state): 어두운 · 밝은 그림의 크기가 다르다(구성이 갈렸다)")
        return reps[0]
    }

    static func differs(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
        guard let ia = a.cgImage, let ib = b.cgImage, let diff = CheckRenderDiff(ia, ib) else { return true }
        return diff.looksDifferent
    }

    static func source(_ name: String) throws -> String {
        let url = CheckCoreSourceLayout.macDirectory.appendingPathComponent(name)
        return V0317ShopTests.stripped(try String(contentsOf: url, encoding: .utf8))
    }

    static func banner(_ id: String = "mp-1", sender: String? = "peer-sora", messageID: String? = "msg-1",
                       own: Bool = false, body: String = "3층 라운지에 귤 한 상자 있어요 🍊 필요한 분 가져가세요") -> MegaphoneBanner {
        MegaphoneBanner(messageID: messageID, megaphoneID: id, senderID: sender, senderName: "소라", senderAvatarURL: nil,
                        body: body, createdAt: Date(timeIntervalSince1970: 1_800_000_000), isOwn: own)
    }
}

/// 배너 컨트롤러의 바깥 문(진짜 메뉴 · 진짜 상태바 단추를 누르지 않는다).
@MainActor
private final class UX3BannerWorld {
    var mouse = CGPoint(x: -500, y: -500)
    var menuCalls: [[MegaphoneFeedRowAction]] = []
    var pausedWhileMenu: [Bool] = []
    var choose: MegaphoneFeedRowAction?
    var popoverCalls = 0
    weak var store: WorkTimerStore?

    var hooks: MegaphoneBannerWindowController.Hooks {
        MegaphoneBannerWindowController.Hooks(
            mouseLocation: { [unowned self] in self.mouse },
            screens: { [.init(frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                              visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875))] },
            reduceMotion: { false },
            schedule: { _, fire in fire() },
            presentMenu: { [unowned self] actions, onSelect in
                self.menuCalls.append(actions)
                self.pausedWhileMenu.append(self.store?.megaphoneBanner.isTimerPaused ?? false)
                if let choice = self.choose { onSelect(choice) }
            },
            presentPopover: { [unowned self] in self.popoverCalls += 1 }
        )
    }
}

@MainActor
private func ux3BannerStore(_ label: String, function: String = #function) -> WorkTimerStore {
    let service = SupabaseWorkService(projectURL: URL(string: "http://ux3b-\(label)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults("ux3b-" + label, function: function))
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "me")
    // 1분 타이머는 걸기만 한다(시험이 기다리지 않는다).
    store.megaphoneBanner.schedule = { _, _ in }
    return store
}

@MainActor
private func ux3Wait(_ timeout: TimeInterval = 3, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

// MARK: - ① 배너 ···

@Suite("셋째 판 b · 받는 확성기 배너 ··· — 역할별 항목 · 내 배너엔 신고 · 차단 없음 · 시트는 팝오버 1:1 자리 · 메뉴 동안 타이머 멈춤")
@MainActor
struct UX3MegaphoneBannerMenuTests {

    // 없으면: 내 배너에 '나를 신고하기'가 서거나, 일반 그룹원에게 서버가 거절할 [그룹에서 내리기]가 서는 결함이 초록.
    @Test("규칙: 남의 배너 = 신고 · 차단 · 내 배너(isOwn · 내 id) = 없음 · 보낸 사람 모름 = 신고 · 차단 없음 · 내리기는 서버 id 일 때만")
    func ruleByBanner() {
        let other = UX3B.banner()
        #expect(MegaphoneBannerSafetyRule.actions(for: other, me: "me", isAdmin: false, canGroupHide: false) == [.report, .block])
        #expect(MegaphoneBannerSafetyRule.actions(for: other, me: "me", isAdmin: true, canGroupHide: true)
                == [.report, .block, .groupHide, .adminHide])
        let own = UX3B.banner("local-abc", sender: "me", messageID: nil, own: true)
        #expect(MegaphoneBannerSafetyRule.actions(for: own, me: "me", isAdmin: true, canGroupHide: true).isEmpty,
                "내가 보낸 '이렇게 떴어요' 배너(서버 id 모름)에 항목이 섰다")
        let ownServer = UX3B.banner("mp-own", sender: "me", own: true)
        #expect(MegaphoneBannerSafetyRule.actions(for: ownServer, me: "me", isAdmin: false, canGroupHide: true) == [.groupHide],
                "내 배너에 신고 · 차단이 섰거나 그룹장 내리기가 빠졌다")
        let mine = UX3B.banner(sender: "ME")
        #expect(MegaphoneBannerSafetyRule.actions(for: mine, me: "me", isAdmin: false, canGroupHide: false).isEmpty,
                "서버가 isOwn 을 빠뜨려도 내 id 면 내 글이다")
        let unknown = UX3B.banner(sender: nil, messageID: nil)
        #expect(MegaphoneBannerSafetyRule.actions(for: unknown, me: "me", isAdmin: false, canGroupHide: false).isEmpty)
        // 신고는 그 확성기 한 건(메시지 id 를 알면 본문째) · 모르면 사람 신고.
        let report = MegaphoneBannerSafetyRule.reportTarget(for: other, me: "me")
        #expect(report?.messageID == "msg-1" && report?.messageBody == other.body && report?.peerID == "peer-sora")
        let pushOnly = MegaphoneBannerSafetyRule.reportTarget(for: UX3B.banner(messageID: nil), me: "me")
        #expect(pushOnly?.messageID == nil && pushOnly?.messageBody == nil && pushOnly?.peerID == "peer-sora")
        #expect(MegaphoneBannerSafetyRule.blockTarget(for: other, me: "me")?.messageID == nil)
    }

    // 없으면: 그룹이 여럿인 사람 중 한 그룹만 맡은 사람에게도 [그룹에서 내리기]가 서서 다른 그룹 확성기에 '권한 없음'을 받는 결함이 초록.
    @Test("역할: 일반 그룹원 = 없음 · 하나뿐인 그룹의 그룹장 · 부그룹장 = 내리기 · 둘 중 하나만 맡음 = 없음 · 둘 다 맡음 = 내리기 · 운영자 = 내리기")
    func roleGatesGroupHide() {
        typealias F = GroupScreensFixture
        func store(_ label: String, _ rows: [String]) -> WorkTimerStore {
            let store = groupScreenStore("ux3b-role-\(label)")
            groupScreenSeed(store, mine: F.mineJSON(rows))
            return store
        }
        let banner = UX3B.banner()
        let member = store("member", [F.row(F.teamA, "아잉 스터디", role: "member")])
        defer { groupScreenStopLoops(member) }
        #expect(member.megaphoneUsesGroups, "준비 실패 — 그룹 모드가 아니다")
        #expect(member.megaphoneBannerActions(for: banner) == [.report, .block])
        let owner = store("owner", [F.row(F.teamA, "아잉 스터디", role: "owner")])
        defer { groupScreenStopLoops(owner) }
        #expect(owner.megaphoneBannerActions(for: banner) == [.report, .block, .groupHide])
        let deputy = store("deputy", [F.row(F.teamA, "아잉 스터디", role: "deputy")])
        defer { groupScreenStopLoops(deputy) }
        #expect(deputy.megaphoneBannerActions(for: banner) == [.report, .block, .groupHide])
        let half = store("half", [F.row(F.teamA, "아잉 스터디", role: "owner"), F.row(F.teamB, "소마 연수생", role: "member")])
        defer { groupScreenStopLoops(half) }
        #expect(half.megaphoneBannerActions(for: banner) == [.report, .block],
                "둘 중 한 그룹만 맡았는데 [그룹에서 내리기]가 섰다(받는 확성기엔 그룹 칸이 없다)")
        let both = store("both", [F.row(F.teamA, "아잉 스터디", role: "owner"), F.row(F.teamB, "소마 연수생", role: "deputy")])
        defer { groupScreenStopLoops(both) }
        #expect(both.megaphoneBannerActions(for: banner) == [.report, .block, .groupHide])
        let admin = store("admin", [F.row(F.teamA, "아잉 스터디", role: "member")])
        defer { groupScreenStopLoops(admin) }
        admin.ultraUnlimited = true
        #expect(admin.megaphoneBannerActions(for: banner) == [.report, .block, .adminHide])
    }

    // 없으면: ··· 를 눌러도 아무 일이 없거나, 메뉴를 고르는 동안 1분이 지나 배너가 사라지거나, 시트가 키를 못 잡는 패널에 서는 결함이 초록.
    @Test("··· → 메뉴(타이머 멈춤) → [신고하기] = 팝오버를 열고 보낸 사람 1:1 자리에 신고 시트(그 확성기 한 건) · 배너는 내린다")
    func reportOpensSheetInPopover() async throws {
        let store = ux3BannerStore("report")
        let world = UX3BannerWorld()
        world.store = store
        world.choose = .report
        let controller = MegaphoneBannerWindowController(store: store, hooks: world.hooks)
        controller.start()
        defer { controller.stop() }
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-r", senderName: "소라", body: "📢 라운지에 간식 있어요",
                                              senderID: "peer-sora", messageID: "msg-r")
        #expect(await ux3Wait { controller.isOpen })
        #expect(controller.presentation.moreActions == [.report, .block], "··· 항목이 안 섰다")
        #expect(!store.megaphoneBanner.isTimerPaused)
        controller.openMoreMenu()
        #expect(world.menuCalls == [[.report, .block]], "메뉴가 안 떴다")
        #expect(world.pausedWhileMenu == [true], "메뉴가 떠 있는 동안 1분 타이머가 흘렀다")
        #expect(world.popoverCalls == 1, "팝오버를 안 열었다")
        #expect(store.isMessagePanelVisible && store.selectedMessagePeerID == "peer-sora", "보낸 사람 1:1 자리가 안 섰다")
        let sheet = try #require(store.blockReportSheet(on: .message), "신고 시트가 대화 자리에 안 섰다")
        #expect(sheet.kind == .report && sheet.target.messageID == "msg-r" && sheet.target.peerID == "peer-sora")
        #expect(store.megaphoneBanner.current == nil, "시트를 세웠는데 배너가 남았다")
        #expect(await ux3Wait { !controller.isOpen })
    }

    @Test("··· → [차단하기] = 1:1 자리에 차단 확인(바로 차단하지 않는다) · 메뉴를 그냥 닫으면 아무 일 없이 타이머가 다시 센다")
    func blockOpensConfirmAndDismissResumes() async throws {
        let store = ux3BannerStore("block")
        let world = UX3BannerWorld()
        world.store = store
        let controller = MegaphoneBannerWindowController(store: store, hooks: world.hooks)
        controller.start()
        defer { controller.stop() }
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-b", senderName: "소라", body: "📢 안녕하세요", senderID: "peer-sora")
        #expect(await ux3Wait { controller.isOpen })
        // 기준선: 아무것도 안 고르고 닫는다 — 마우스가 배너 밖이면 다시 센다.
        controller.openMoreMenu()
        #expect(world.menuCalls.count == 1 && world.pausedWhileMenu == [true])
        #expect(!store.megaphoneBanner.isTimerPaused, "메뉴를 닫았는데 타이머가 멈춘 채다")
        #expect(store.megaphoneBanner.current != nil && world.popoverCalls == 0 && !store.isMessagePanelVisible)
        world.choose = .block
        controller.openMoreMenu()
        let sheet = try #require(store.blockReportSheet(on: .message))
        #expect(sheet.kind == .blockConfirm && sheet.target.peerID == "peer-sora")
        #expect(store.blockingPeerID == nil && !store.blockHiddenPeerIDs.contains("peer-sora"), "확인 없이 차단했다")
        #expect(world.popoverCalls == 1)
    }

    @Test("내가 보낸 배너: ··· 가 서지 않고 눌러도 메뉴가 안 뜬다")
    func ownBannerHasNoMenu() async {
        let store = ux3BannerStore("own")
        let world = UX3BannerWorld()
        world.store = store
        let controller = MegaphoneBannerWindowController(store: store, hooks: world.hooks)
        controller.start()
        defer { controller.stop() }
        store.megaphoneBanner.presentOwn(body: "모두 안녕하세요", senderName: "나")
        #expect(await ux3Wait { controller.isOpen })
        #expect(controller.presentation.moreActions.isEmpty, "내 배너에 ··· 가 섰다")
        controller.openMoreMenu()
        #expect(world.menuCalls.isEmpty)
    }

    // 없으면: 그룹장이 배너에서 내렸는데 배너가 남거나, 결과가 어디에도 안 보이는 결함이 초록.
    @Test("[그룹에서 내리기] · 운영자 [내리기]: 키 하나 · 성공이면 배너를 내리고 결과 줄 · 거절이면 배너는 남고 이유 줄")
    func hideFromBanner() async throws {
        typealias F = GroupScreensFixture
        let host = "ux3b-hide"
        let store = groupScreenStore(host) { call, _ in
            switch call.rpc {
            case "team_megaphone_hide": return GroupStoreStubProtocol.Reply(body: #"{"status":"ok"}"#)
            case "megaphone_admin_hide": return GroupStoreStubProtocol.Reply(body: #"{"status":"forbidden"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        // 배너 사이 쉼(0.4초)만 바로 지나게 한다 — 1분 타이머는 걸기만 한다.
        store.megaphoneBanner.schedule = { after, fire in if after < 5 { Task { @MainActor in fire() } } }
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-h", senderName: "소라", body: "📢 공지", senderID: "peer-sora")
        let banner = try #require(store.megaphoneBanner.current)
        let task = try #require(store.hideMegaphoneFromBanner(.groupHide, banner: banner))
        await task.value
        let call = try #require(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_megaphone_hide" })
        #expect(Set(call.json.keys) == ["p_megaphone_id"] && call.json["p_megaphone_id"] as? String == "mp-h")
        #expect(store.megaphoneBanner.current == nil, "내렸는데 배너가 남았다")
        #expect(store.groupReport.notice?.text == GroupReportCopy.megaphoneHidden, "결과 줄이 안 섰다")

        // 운영자 깃발 — 서버가 거절하면 배너는 남는다.
        store.ultraUnlimited = true
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-a", senderName: "소라", body: "📢 공지 둘", senderID: "peer-sora")
        #expect(await ux3Wait { store.megaphoneBanner.current?.megaphoneID == "mp-a" }, "다음 배너가 안 떴다")
        let second = try #require(store.megaphoneBanner.current)
        let admin = try #require(store.hideMegaphoneFromBanner(.adminHide, banner: second))
        await admin.value
        #expect(store.megaphoneBanner.current?.megaphoneID == "mp-a", "거절됐는데 배너를 내렸다")
        #expect(store.groupReport.notice?.text == MegaphoneFeedText.adminForbidden)
        // 운영자 깃발이 없으면 요청이 안 나간다.
        store.ultraUnlimited = false
        #expect(store.hideMegaphoneFromBanner(.adminHide, banner: second) == nil)
    }

    // 키를 안 잡는 패널에서도 고를 수 있는 AppKit 팝업이다 — 시험은 띄우지 않고(돌아오지 않는다) 메뉴를 지어 항목 · 고르기를 잰다.
    @Test("메뉴: 지난 확성기 줄과 같은 표 · 내리기 무리 앞 가름줄 하나 · 항목을 고르면 그 동작이 온다")
    func popupMenuBuildsAndSelects() {
        var chosen: [MegaphoneFeedRowAction] = []
        let menu = MegaphoneFeedRowPopup.makeMenu([.report, .block, .groupHide, .adminHide]) { chosen.append($0) }
        #expect(menu.items.map { $0.isSeparatorItem ? "—" : $0.title }
                == [BlockReportText.reportAction, BlockReportText.blockAction, "—", GroupReportCopy.megaphoneHideAction,
                    MegaphoneFeedText.adminHideAction])
        menu.performActionForItem(at: 0)
        menu.performActionForItem(at: 3)
        #expect(chosen == [.report, .groupHide])
        // 진짜 문은 그 팝업이다(시험 실행에서는 띄우지 않는다).
        let window = (try? UX3B.source("CheckMegaphoneBannerWindow.swift")) ?? ""
        #expect(window.contains("MegaphoneFeedRowPopup.present(actions)") && window.contains("WindowTopAnchor.presentMenuPopover()"))
    }

    // 지난 확성기 목록을 뺀 뒤 신고 · 차단이 닿는 길은 배너 ··· 하나다 — 시트가 서는 데서 멈추면 '시트는 뜨는데 서버에 안 닿는' 결함이 초록.
    // 없으면: 배너에서 연 시트의 [신고 보내기]가 그 확성기 한 건(p_message_id)을 안 싣거나, 차단 확인이 block_user 를 안 부르는 결함이 초록.
    @Test("··· 끝까지: [신고하기] → [신고 보내기] = report_content(보낸 사람 · 그 확성기 한 건) · [차단하기] → [차단하기] = block_user")
    func reportAndBlockReachService() async throws {
        let host = "ux3b-chain"
        let store = groupScreenStore(host) { call, _ in
            switch call.rpc {
            case "report_content":
                return GroupStoreStubProtocol.Reply(body: #"{"status":"ok","report_id":"r-1","blocked":false,"message_attached":true}"#)
            case "block_user":
                return GroupStoreStubProtocol.Reply(status: 204, body: "")
            default:
                return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        // 배너 사이 쉼(0.4초)만 바로 지나게 한다 — 1분 타이머는 걸기만 한다.
        store.megaphoneBanner.schedule = { after, fire in if after < 5 { Task { @MainActor in fire() } } }
        let world = UX3BannerWorld()
        world.store = store
        world.choose = .report
        let controller = MegaphoneBannerWindowController(store: store, hooks: world.hooks)
        controller.start()
        defer { controller.stop() }

        // ① 신고 — 그 확성기 한 건(메시지 id)과 보낸 사람이 서버까지 간다.
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-c1", senderName: "소라", body: "📢 광고 글",
                                              senderID: "peer-sora", messageID: "msg-c1")
        #expect(await ux3Wait { controller.isOpen && controller.presentation.banner?.megaphoneID == "mp-c1" })
        controller.openMoreMenu()
        #expect(store.blockReportSheet(on: .message)?.kind == .report, "신고 시트가 안 섰다")
        store.selectReportReason(.spam)
        store.reportAlsoBlock = false
        let sent = try #require(store.sendReportFromSheet(), "[신고 보내기]가 요청을 안 띄웠다")
        #expect(await sent.value, "신고가 접수되지 않았다")
        let report = try #require(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "report_content" })
        #expect(report.json["p_target"] as? String == "peer-sora", "신고 대상이 보낸 사람이 아니다")
        #expect(report.json["p_message_id"] as? String == "msg-c1", "그 확성기 한 건(메시지 id)이 안 실렸다")
        #expect(report.json["p_reason"] as? String == ContentReportReason.spam.rawValue && report.json["p_block"] as? Bool == false)
        #expect(store.blockReportSheet(on: .message) == nil
                && store.blockReportNotice(on: .message)?.text == BlockReportText.reportSentNotice, "접수 결과 줄이 안 섰다")

        // ② 차단 — 확인 시트의 [차단하기]가 block_user 를 부르고 화면에서 걷어낸다.
        world.choose = .block
        store.megaphoneBanner.presentFromPush(megaphoneID: "mp-c2", senderName: "민지", body: "📢 또 광고",
                                              senderID: "peer-minji", messageID: "msg-c2")
        #expect(await ux3Wait { controller.isOpen && controller.presentation.banner?.megaphoneID == "mp-c2" }, "둘째 배너가 안 떴다")
        controller.openMoreMenu()
        #expect(store.blockReportSheet(on: .message)?.kind == .blockConfirm, "차단 확인이 안 섰다")
        #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "block_user" }, "확인 전에 차단했다")
        store.confirmBlockFromSheet()
        #expect(store.blockHiddenPeerIDs.contains("peer-minji"), "차단한 사람을 화면에서 안 걷었다")
        #expect(await ux3Wait { store.blockingPeerID == nil
                                && GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "block_user" } }, "block_user 가 안 나갔다")
        let block = try #require(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "block_user" })
        #expect(block.json["p_user"] as? String == "peer-minji")
        #expect(store.blockHiddenPeerIDs.contains("peer-minji"), "차단이 성공했는데 되돌렸다")
        #expect(world.popoverCalls == 2, "신고 · 차단마다 팝오버를 한 번씩 열어야 한다")
    }
}

// MARK: - ② 지난 확성기 문 · 목록이 맥 어디에도 없다

@Suite("셋째 판 b · 지난 확성기 문 · 목록 빼기")
@MainActor
struct UX3MegaphoneFeedGoneTests {
    // 없으면: 작성기 · 상점 · 레일 · 대화방 머리 어디에든 '지난 확성기 ›' 문이 되살아나도 초록.
    @Test("맥 소스 어디에서도 페이지 · 문을 부르지 않는다(옛 배선 파일 둘만 남음) · 대화방 머리 '📢 확성기 ›' 없음")
    func noDoorAnywhere() throws {
        let dir = CheckCoreSourceLayout.macDirectory
        let keep: Set<String> = ["CheckMegaphoneFeedPanel.swift", "WorkTimerStoreMegaphoneFeed.swift"]
        var callers: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasSuffix(".swift") && !keep.contains(name) {
            let code = try UX3B.source(name)
            for word in ["openMegaphoneFeed(", "CheckMegaphoneFeedPanel(", "MegaphoneFeedEntryLink", "MegaphoneFeedText.entryLink",
                         "📢 확성기 ›"] where code.contains(word) {
                callers.append("\(name): \(word)")
            }
        }
        #expect(callers.isEmpty, "지난 확성기 문이 남았다: \(callers)")
    }
}

// MARK: - ③ 확성기 쓰기 화면 · ④ 콕 위 울트라 문 — 렌더

@Suite("셋째 판 b · 렌더 — 받는 배너 · 확성기 쓰기 화면 · 콕 위 울트라 0개(어두운 · 밝은)")
@MainActor
struct UX3MegaphoneRenderTests {
    typealias F = GroupScreensFixture

    private func bannerView(_ banner: MegaphoneBanner, actions: [MegaphoneFeedRowAction], width: CGFloat = 520) -> some View {
        let presentation = MegaphoneBannerPresentation()
        presentation.banner = banner
        presentation.isShown = true
        presentation.width = width
        presentation.moreActions = actions
        return MegaphoneBannerView(presentation: presentation, store: nil, onClose: {})
            .padding(14)
            .background(Color(red: 0.24, green: 0.26, blue: 0.30))
    }

    @Test("megaphone-banner: 남의 배너 = '📢 소라' · [···] [닫기] · 내 배너 = [닫기]만 · ··· 가 서도 카드 높이는 같다")
    func renderBanner() throws {
        let other = try UX3B.shoot("megaphone-banner", "group", bannerView(UX3B.banner(), actions: [.report, .block, .groupHide]))
        let own = try UX3B.shoot("megaphone-banner", "own",
                                 bannerView(UX3B.banner("local-x", sender: "me", messageID: nil, own: true, body: "모두 안녕하세요"),
                                            actions: []))
        let plain = try #require(UX3B.bitmap(bannerView(UX3B.banner(), actions: []), scheme: .dark, appearance: .darkAqua))
        #expect(other.pixelsHigh == plain.pixelsHigh, "··· 가 카드 높이를 바꿨다(1분 배너 높이 잼과 어긋난다)")
        #expect(UX3B.differs(other, plain), "··· 가 안 그려졌다")
        #expect(own.pixelsHigh > 0)
        // 그룹 이름은 붙이지 않는다 — 받는 확성기에 그룹 칸이 없다(인계 4-2-3 '못 받으면 넣지 말고').
        let window = try UX3B.source("CheckMegaphoneBannerWindow.swift")
        #expect(!window.contains("teamName") && !window.contains("groupName"), "배너가 그룹 이름을 지어 붙인다")
    }

    private func screenStore(_ label: String, groups: [String]) -> WorkTimerStore {
        let store = groupScreenStore("ux3b-screen-\(label)")
        groupScreenSeed(store, mine: F.mineJSON(groups))
        store.syncMegaphoneTeamForMode()
        store.megaphone.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 0,
                                                       recipients: 46, maxLength: 198, rubyBalance: 120))
        store.megaphone.setDraft("오늘 저녁 7시 라운지에서 보드게임 해요! 누구나 와도 돼요")
        return store
    }

    private func column(_ view: some View) -> some View {
        view.environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
    }

    @Test("megaphone: '‹ 확성기 · 💎30' · 그룹 칩 · 글 칸(글자 수 안쪽) · '46명의 화면에 떠요 [보내기]' 한 줄 · 그룹 하나 · 확인 단계 · 개인 막힘")
    func renderMegaphoneScreen() throws {
        let two = screenStore("two", groups: [F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마 연수생", role: "member")])
        defer { groupScreenStopLoops(two) }
        #expect(two.showsMegaphoneGroupPicker)
        #expect(MegaphoneComposer.barTitle(two.megaphone, now: Date()) == "46명의 화면에 떠요")
        #expect(MegaphoneComposer.barDetail(two.megaphone) == nil, "평소에 둘째 줄이 섰다")
        let groups = try UX3B.shoot("megaphone", "groups", column(CheckMegaphonePanel(store: two, onBack: {})))

        let one = screenStore("one", groups: [F.row(F.teamA, "아잉 스터디", role: "member")])
        defer { groupScreenStopLoops(one) }
        #expect(!one.showsMegaphoneGroupPicker)
        let single = try UX3B.shoot("megaphone", "one-group", column(CheckMegaphonePanel(store: one, onBack: {})))
        // 그룹 하나면 칩 줄 · 설명 줄이 없다 — 칩 줄(18 + 8)만큼 낮다.
        #expect(single.pixelsHigh < groups.pixelsHigh, "그룹 하나인데 칩 자리에 무언가 섰다")

        two.megaphone.requestSend()
        #expect(two.megaphone.isConfirming)
        #expect(MegaphoneComposer.barTitle(two.megaphone, now: Date()) == "루비 30개로 46명에게 보낼까요?")
        #expect(MegaphoneComposer.barDetail(two.megaphone) == "보내면 되돌릴 수 없어요")
        let confirm = try UX3B.shoot("megaphone", "confirm", column(CheckMegaphonePanel(store: two, onBack: {})))
        #expect(confirm.pixelsHigh == groups.pixelsHigh, "확인 단계가 화면 높이를 바꿨다")

        let personal = screenStore("personal", groups: [])
        defer { groupScreenStopLoops(personal) }
        #expect(personal.megaphoneBlockedForPersonal)
        try UX3B.shoot("megaphone", "personal", column(CheckMegaphonePanel(store: personal, onBack: {})))

        // 뺀 글이 없다: 설명 줄 · '지금 보내면' · '…에 보내기' · 지난 확성기 문.
        let composer = try UX3B.source("CheckMegaphoneComposer.swift")
        for word in ["megaphoneGroupBarTitle", "MegaphoneFeedEntryLink", "mega.infoLine(now: mega.clock())", "\"모두에게 보내기\""] {
            #expect(!composer.contains(word), "쓰기 화면에 뺀 것('\(word)')이 남았다")
        }
        #expect(!MegaphoneComposer.reach(recipients: 46).contains("지금 보내면"))
    }

    @Test("megaphone: 상점 자리 디스패치 — 작성기를 열면 상점 대신 쓰기 화면 · ‹ 는 상점으로(쓰던 글은 남는다) · 팝오버 700pt 안")
    func dispatchAndBack() async throws {
        let store = V0317ShopTests.teamStore(members: 8)
        store.isShopPanelVisible = true
        store.applyShopState(ShopStateResponse(rubyBalance: 120, ultraBalance: 3, ultraPrice: 3,
                                               characters: V0317ShopTests.rows(ownedIDs: [])))
        store.shopLoaded = true
        store.megaphone.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 0,
                                                       recipients: 46, maxLength: 198, rubyBalance: 120))
        let saved = store.session
        store.session = nil
        store.megaphone.open()
        store.session = saved
        store.megaphone.setDraft("라운지 간식")
        #expect(store.isMegaphoneScreenShowing)
        let view = CheckMenuView(store: store, previewClipsOverflowList: true, characterDefaults: V0317ShopTests.isolatedDefaults("ux3b-mega"))
        let height = try #require(V0317ShopTests.popoverHeight(view))
        #expect(height <= 700, "쓰기 화면을 연 팝오버가 \(height)pt")
        for mode in UX3B.schemes {
            if let rep = UX3B.bitmap(CheckMenuView(store: store, previewClipsOverflowList: true,
                                                   characterDefaults: V0317ShopTests.isolatedDefaults("ux3b-mega-\(mode.name)")),
                                     scheme: mode.scheme, appearance: mode.appearance) {
                UX3B.save(rep, "megaphone-popover-\(mode.name).png")
            }
        }
        store.closeMegaphoneScreen()
        #expect(!store.isMegaphoneScreenShowing && store.isShopPanelVisible && store.megaphone.draft == "라운지 간식")
    }

    @Test("poke-doors: 울트라 0개 = 파랑 '상점에서 사기 ›'(누르면 상점) · 1개 이상 = 발견성 글 · 폭은 안내 글자 예산 안")
    func renderPokeUltraZero() throws {
        func pokeStore(_ label: String, balance: Int) -> WorkTimerStore {
            let store = groupScreenStore("ux3b-poke-\(label)")
            groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
            store.pokeDirectory = [PokeDirectoryEntry(userID: F.haneul, name: "하늘", avatarURL: nil, isWorking: true)]
            store.pokeDirectoryLoaded = true
            store.ultraBalance = balance
            store.isPokePanelVisible = true
            return store
        }
        let zero = pokeStore("zero", balance: 0)
        defer { groupScreenStopLoops(zero) }
        #expect(UltraBalanceText.showsShopLink(balance: 0) && !UltraBalanceText.showsShopLink(balance: 3)
                && !UltraBalanceText.showsShopLink(balance: 0, unlimited: true) && !UltraBalanceText.showsShopLink(balance: nil))
        #expect(UltraBalanceText.empty == "상점에서 사기 ›")
        let shotZero = try UX3B.shoot("poke-doors", "ultra-zero",
                                      CheckMenuView(store: zero, previewClipsOverflowList: true,
                                                    characterDefaults: V0317ShopTests.isolatedDefaults("ux3b-poke0")))
        let some = pokeStore("some", balance: 3)
        defer { groupScreenStopLoops(some) }
        let shotSome = try #require(UX3B.bitmap(CheckMenuView(store: some, previewClipsOverflowList: true,
                                                              characterDefaults: V0317ShopTests.isolatedDefaults("ux3b-poke3")),
                                                scheme: .dark, appearance: .darkAqua))
        #expect(UX3B.differs(shotZero, shotSome), "0개 · 3개 그림이 같다")
        // 폭: caption2 semibold 실측 ≤ 상수 ≤ 한 자리 배지일 때 안내 글자 자리.
        let font = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption2).pointSize, weight: .semibold)
        let measured = (UltraBalanceText.empty as NSString).size(withAttributes: [.font: font]).width
        #expect(measured <= PokeTitleRowWidthBudget.shopLinkWidth, "'상점에서 사기 ›' 실측 \(measured)pt")
        #expect(PokeTitleRowWidthBudget.shopLinkWidth <= PokeTitleRowWidthBudget.hintWidth(digits: 1))
        // 문: 상점이 열리고 콕은 내려간다(통합 때 [소모품] · 울트라 고름 · ‹ = 콕으로 — a 갈래 openShop).
        zero.openShopForUltraFromPoke()
        #expect(zero.isShopPanelVisible && !zero.isPokePanelVisible)
        let menu = try UX3B.source("CheckMenuView.swift")
        #expect(menu.contains("onOpenShopForUltra: { store.openShopForUltraFromPoke() }"), "콕 위 문이 상점으로 안 간다")
    }
}
