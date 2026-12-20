import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 손으로 돌리는 시계 + 타이머(배너 스토어의 `schedule` 자리). 5초를 기다리지 않는다.
@MainActor
final class MessageBannerTimeline {
    var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var timers: [(due: Date, seq: Int, fire: @MainActor @Sendable () -> Void)] = []
    private var seq = 0

    func schedule(_ after: TimeInterval, _ fire: @escaping @MainActor @Sendable () -> Void) {
        seq += 1
        timers.append((now.addingTimeInterval(after), seq, fire))
    }

    /// 시각을 옮기며 그 안에 만기된 타이머를 만기 순으로 부른다.
    func advance(_ seconds: TimeInterval) {
        let target = now.addingTimeInterval(seconds)
        while let next = timers.filter({ $0.due <= target }).min(by: { ($0.due, $0.seq) < ($1.due, $1.seq) }) {
            timers.removeAll { $0.seq == next.seq }
            if next.due > now { now = next.due }
            next.fire()
        }
        now = target
    }
}

/// 〔1.0.25 · B10 · #d_SYtpjKuTFxfA〕 앱을 보고 있을 때 다른 대화 · 그룹 방 새 글 → 앱 안 배너.
/// 안드로이드 판 14 `MessageBannerStoreTest`(8) · `PhoneMessageBannerTest`(7)와 같은 표 — 같은 규칙 · 같은 글자.
@MainActor
@Suite("1.0.25 — 앱 안 새 글 배너(B10)", .serialized)
struct V1025MessageBannerTests {
    static func store(_ t: MessageBannerTimeline) -> MessageBannerStore {
        MessageBannerStore(clock: { t.now }, schedule: { after, fire in t.schedule(after, fire) })
    }

    static func dm(_ peer: String, _ body: String = "안녕", at: Date) -> MessageBanner {
        MessageBanner(payload: PushPayload(content: .message(peerID: peer)), title: "보낸이 \(peer)", body: body, receivedAt: at)
    }

    static func room(_ team: String, _ body: String = "민지: 점심 뭐 먹어요", at: Date) -> MessageBanner {
        MessageBanner(payload: PushPayload(content: .groupChat(teamID: team)), title: "그룹 \(team)", body: body, receivedAt: at)
    }

    // MARK: - 스토어(안드로이드 MessageBannerStoreTest 와 같은 여덟)

    @Test("5초 떠 있다 · 누르고 있으면 멈춤 · 놓으면 다시 5초 · 닫히면 확성기에 알림")
    func fiveSecondsAndHold() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        var cleared = 0
        s.onCleared = { cleared += 1 }
        s.present(Self.dm("p1", at: t.now))
        #expect(s.current?.peerID == "p1")
        t.advance(4.9)
        #expect(s.current?.peerID == "p1", "5초 전에는 떠 있다")
        s.pauseTimer()
        #expect(s.isTimerPaused)
        t.advance(30)
        #expect(s.current?.peerID == "p1", "누르고 있는 동안은 닫히지 않는다")
        s.resumeTimer()
        t.advance(4.9)
        #expect(s.current?.peerID == "p1", "놓으면 다시 5초")
        t.advance(0.2)
        #expect(s.current == nil)
        #expect(cleared == 1, "닫히면 확성기 배너에 알린다")
    }

    @Test("보이스오버가 켜져 있으면 닫힐 때까지 둔다 · 끄면 다시 5초")
    func voiceOverHolds() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        s.holdsAutoDismiss = { true }
        s.present(Self.dm("p1", at: t.now))
        t.advance(60)
        #expect(s.current?.peerID == "p1")
        s.holdsAutoDismiss = { false }
        s.autoDismissHoldChanged()
        t.advance(5.1)
        #expect(s.current == nil, "보이스오버를 끄면 다시 5초")
    }

    @Test("더 새 글이 오면 갈아 끼우고 5초를 새로 센다")
    func newerReplaces() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        s.present(Self.dm("p1", at: t.now))
        let first = s.current?.id
        t.advance(4)
        s.present(Self.room("t1", at: t.now))
        #expect(s.current?.teamID == "t1", "다른 대화의 새 글로 갈아 끼운다")
        #expect(s.current?.id != first, "뷰가 새 카드로 알아보는 열쇠가 그대로다")
        t.advance(4)
        #expect(s.current?.teamID == "t1", "갈아 끼우면 5초를 새로 센다")
        t.advance(1.1)
        #expect(s.current == nil)
    }

    @Test("확성기 뒤에서 기다림 — 가장 새 것 하나만 · 그 대화를 열었거나 60초 넘으면 버림")
    func waitsBehindMegaphone() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        var megaphone = true
        var viewing: String?
        s.isBlocked = { megaphone }
        s.isViewing = { $0.peerID == viewing }
        s.present(Self.dm("p1", at: t.now))
        s.present(Self.dm("p2", "둘째", at: t.now))
        #expect(s.current == nil, "확성기가 떠 있으면 기다린다")
        #expect(s.pending?.peerID == "p2", "가장 새 글 하나만")
        s.sync()
        #expect(s.current == nil, "확성기가 아직 떠 있다")
        megaphone = false
        s.sync()
        #expect(s.current?.peerID == "p2", "확성기가 닫히면 이어서")
        #expect(s.pending == nil)

        s.dismissCurrent()
        megaphone = true
        s.present(Self.dm("p3", at: t.now))
        viewing = "p3"
        megaphone = false
        s.sync()
        #expect(s.current == nil, "기다리는 동안 그 대화를 열었는데 띄웠다")
        #expect(s.pending == nil)

        megaphone = true
        s.present(Self.dm("p4", at: t.now))
        t.advance(60.5)
        megaphone = false
        s.sync()
        #expect(s.current == nil, "묵은 글은 늦게 띄우지 않는다")
        #expect(s.pending == nil)
        // 기준선: 60초 안이면 띄운다.
        megaphone = true
        s.present(Self.dm("p5", at: t.now))
        t.advance(59)
        megaphone = false
        s.sync()
        #expect(s.current?.peerID == "p5")
    }

    @Test("화면이 바쁘면 받지 않고(시스템 알림) · 바빠지면 떠 있던 배너를 내린다")
    func busyScreen() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        var busy = false
        s.isScreenBusy = { busy }
        #expect(s.accepts())
        s.present(Self.dm("p1", at: t.now))
        busy = true
        #expect(!s.accepts(), "시트 · 대결 판 위에서는 받지 않는다(시스템 알림)")
        s.sync()
        #expect(s.current == nil, "바빠지면 떠 있던 배너를 내린다")
    }

    @Test("누르면 닫고 그 대화를 연다 · 닫힌 뒤 누름은 아무 일 없음")
    func tapOpens() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        var opened: [PushPayload] = []
        s.onOpen = { opened.append($0) }
        s.present(Self.room("t9", at: t.now))
        s.open()
        #expect(s.current == nil)
        #expect(opened == [PushPayload(content: .groupChat(teamID: "t9"))])
        s.open()
        #expect(opened.count == 1, "닫힌 뒤 누름은 아무 일도 없다")
    }

    @Test("reset 은 떠 있는 것 · 기다리는 것 모두 비우고 낡은 타이머는 아무것도 안 한다")
    func resetClears() {
        let t = MessageBannerTimeline()
        let s = Self.store(t)
        var blocked = false
        var cleared = 0
        s.isBlocked = { blocked }
        s.onCleared = { cleared += 1 }
        s.present(Self.dm("p1", at: t.now))
        blocked = true
        s.present(Self.dm("p2", at: t.now))
        s.reset()
        #expect(s.current == nil && s.pending == nil)
        t.advance(10)
        #expect(cleared == 0, "reset 뒤 낡은 타이머가 닫기를 불렀다")
    }

    @Test("글자 · 시간 — 안드로이드와 같은 값")
    func words() {
        #expect(MessageBannerText.close == "닫기")
        #expect(MessageBannerText.openAction == "대화 열기")
        #expect(MessageBannerText.accessibilityLabel(title: "민지", body: "**굵게** 글") == "민지, 굵게 글")
        #expect(MessageBannerRules.displaySeconds == 5)
        #expect(MessageBannerRules.freshnessSeconds == 60)
        #expect(MessageBannerRules.bodyLineLimit == 2)
        #expect(MessageBannerRules.faceSize == 32)
    }

    @Test("배너가 되는 알림: 1:1(확성기 아님) · 그룹 방 + 제목 · 본문 둘 다 — 나머지는 nil(시스템 알림)")
    func whichPushes() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let alert = PushAlert(title: "하늘", body: "오늘 저녁")
        #expect(MessageBanner.make(payload: PushPayload(content: .message(peerID: "p")), alert: alert, receivedAt: now)?.peerID == "p")
        #expect(MessageBanner.make(payload: PushPayload(content: .groupChat(teamID: "t")), alert: alert, receivedAt: now)?.teamID == "t")
        #expect(MessageBanner.make(payload: PushPayload(content: .message(peerID: "p"), megaphoneID: "mg"), alert: alert, receivedAt: now) == nil, "확성기")
        #expect(MessageBanner.make(payload: PushPayload(content: .message(peerID: "p")), alert: nil, receivedAt: now) == nil, "알림 글 없음")
        #expect(MessageBanner.make(payload: PushPayload(content: .message(peerID: "p")), alert: PushAlert(title: "하늘", body: " "), receivedAt: now) == nil, "본문 없음")
        #expect(MessageBanner.make(payload: PushPayload(content: .groupJoinRequest(teamID: "t")), alert: alert, receivedAt: now) == nil)
        #expect(MessageBanner.make(payload: PushPayload(content: .duelInvite(game: .chess, matchID: "m")), alert: alert, receivedAt: now) == nil)
        #expect(MessageBanner.make(payload: PushPayload(content: .workCheck(sessionID: nil)), alert: alert, receivedAt: now) == nil)
    }

    // MARK: - 앱 배선(안드로이드 PhoneMessageBannerTest 와 같은 일곱)

    static let dmPayload = PushPayload(content: .message(peerID: "peer-2"))
    static let dmAlert = PushAlert(title: "하늘", body: "오늘 저녁 같이 먹어요")
    static let roomPayload = PushPayload(content: .groupChat(teamID: "team-7"))
    static let roomAlert = PushAlert(title: "점심 모임", body: "민지: 12시에 봐요")

    /// 확성기 배너 타이머(1분 표시 · 닫은 뒤 0.4초 쉼)도 손으로 — 닫은 뒤 `megaphoneGap` 으로 쉼을 넘긴다.
    static var megaphoneTimeline = MessageBannerTimeline()

    static func megaphoneGap() { megaphoneTimeline.advance(0.5) }

    static func rig(_ label: String) async -> (PushHarness, MessageBannerTimeline) {
        let h = PushHarness(label: label)
        h.system.status = .authorized
        await h.launchSignedIn()
        let t = MessageBannerTimeline()
        h.model.messageBanner.schedule = { after, fire in t.schedule(after, fire) }
        // 확성기 배너 타이머는 손으로 — 이 시험이 1분 표시 · 0.4초 쉼을 제멋대로 지나치지 않게.
        let mt = MessageBannerTimeline()
        megaphoneTimeline = mt
        h.model.megaphoneBanner.schedule = { after, fire in mt.schedule(after, fire) }
        h.model.megaphoneModalProbe = { false }
        return (h, t)
    }

    @Test("앞: 다른 1:1 · 그룹 방 새 글은 시스템 알림 대신 앱 안 배너 · 기준선: 알림 글이 없으면 시스템 알림")
    func foregroundGoesInApp() async {
        let (h, _) = await Self.rig("b10-fg")
        defer { h.tearDown() }
        #expect(h.model.links.messageBanner === h.model.messageBanner, "링크가 앱 모델의 새 글 배너를 안 가리킨다")
        #expect(h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert) == .hidden)
        let shown = h.model.messageBanner.current
        #expect(shown?.title == "하늘")
        #expect(shown?.body == "오늘 저녁 같이 먹어요")
        #expect(shown?.peerID == "peer-2")
        #expect(h.model.megaphoneBanner.current == nil, "확성기 배너로 갔다")

        #expect(h.push.presentation(for: Self.roomPayload, alert: Self.roomAlert) == .hidden)
        #expect(h.model.messageBanner.current?.teamID == "team-7", "다른 방의 새 글로 갈아 끼운다")

        #expect(h.push.presentation(for: PushPayload(content: .message(peerID: "peer-3"))) == .banner, "알림 글이 없으면 예전처럼 시스템 알림")
        #expect(h.push.presentation(for: PushPayload(content: .groupJoinRequest(teamID: "team-7")), alert: Self.roomAlert) == .banner, "가입 요청은 배너가 아니다")
    }

    @Test("보고 있는 대화는 조용 · 시트 위 · 대결 화면 위 · 뒤에 있으면 시스템 알림")
    func visibleBusyBackground() async {
        let (h, _) = await Self.rig("b10-busy")
        defer { h.tearDown() }
        h.model.router.visibleConversationPeerID = "PEER-2"
        #expect(h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert) == .hidden)
        #expect(h.model.messageBanner.current == nil, "보고 있는 대화의 글은 배너도 띄우지 않는다")
        h.model.router.visibleConversationPeerID = nil

        h.model.megaphoneModalProbe = { true }
        #expect(h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert) == .banner, "시트 위에서는 시스템 알림 그대로")
        #expect(h.model.messageBanner.current == nil)
        h.model.megaphoneModalProbe = { false }

        h.model.sceneDidEnterBackground()
        #expect(h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert) == .banner, "뒤에 있으면 시스템 알림")
        #expect(h.model.messageBanner.current == nil)
    }

    @Test("확성기와 차례로: 확성기가 떠 있으면 기다리고, 닫히면 이어 뜬다")
    func takesTurnsWithMegaphone() async {
        let (h, _) = await Self.rig("b10-turns")
        defer { h.tearDown() }
        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-1", senderName: "보낸이", body: "📢 모두 안녕", senderID: "peer-9")
        #expect(h.model.megaphoneBanner.current?.megaphoneID == "g-1")
        #expect(h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert) == .hidden)
        #expect(h.model.messageBanner.current == nil, "확성기가 떠 있으면 기다린다")
        #expect(h.model.messageBanner.pending?.peerID == "peer-2")
        h.model.megaphoneBanner.dismissCurrent()
        h.model.syncMegaphoneBannerDeferral()
        #expect(h.model.messageBanner.current?.peerID == "peer-2", "확성기가 닫히면 이어 뜬다")
    }

    @Test("기다리는 동안 그 대화 · 방을 열었으면 버린다 · 기준선: 다른 방을 보고 있으면 띄운다")
    func waitingDroppedWhenOpened() async {
        let (h, _) = await Self.rig("b10-opened")
        defer { h.tearDown() }
        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-1", senderName: "보낸이", body: "📢 모두 안녕", senderID: "peer-9")
        _ = h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert)
        #expect(h.model.messageBanner.pending?.peerID == "peer-2", "전제: 확성기 뒤에서 기다린다")
        h.model.router.visibleConversationPeerID = "PEER-2"
        h.model.megaphoneBanner.dismissCurrent()
        h.model.syncMegaphoneBannerDeferral()
        #expect(h.model.messageBanner.current == nil, "보고 있는 대화의 글을 배너로 띄웠다")
        h.model.router.visibleConversationPeerID = nil
        Self.megaphoneGap()

        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-2", senderName: "보낸이", body: "📢 둘째", senderID: "peer-9")
        _ = h.push.presentation(for: Self.roomPayload, alert: Self.roomAlert)
        h.model.router.visibleGroupChatID = "TEAM-7"
        h.model.megaphoneBanner.dismissCurrent()
        h.model.syncMegaphoneBannerDeferral()
        #expect(h.model.messageBanner.current == nil, "보고 있는 방의 글을 배너로 띄웠다")

        Self.megaphoneGap()
        h.model.router.visibleGroupChatID = "team-8"
        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-3", senderName: "보낸이", body: "📢 셋째", senderID: "peer-9")
        _ = h.push.presentation(for: Self.roomPayload, alert: Self.roomAlert)
        h.model.megaphoneBanner.dismissCurrent()
        h.model.syncMegaphoneBannerDeferral()
        #expect(h.model.messageBanner.current?.teamID == "team-7", "기준선: 다른 방을 보고 있으면 띄운다")
    }

    @Test("새 글 배너가 떠 있으면 확성기가 기다리고, 닫는 그 자리에서 이어 뜬다(1초 다시 보기를 안 기다림)")
    func megaphoneWaitsForChatBanner() async {
        let (h, _) = await Self.rig("b10-mega-waits")
        defer { h.tearDown() }
        #expect(!h.model.isMegaphoneBannerDeferred, "기준선: 아무것도 없으면 미루지 않는다")
        _ = h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert)
        #expect(h.model.isMegaphoneBannerDeferred, "새 글 배너가 떠 있으면 확성기를 미룬다")
        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-2", senderName: "보낸이", body: "📢 둘째", senderID: "peer-9")
        #expect(h.model.megaphoneBanner.current == nil)
        h.model.messageBanner.dismissCurrent()
        #expect(!h.model.isMegaphoneBannerDeferred)
        #expect(h.model.megaphoneBanner.current?.megaphoneID == "g-2", "새 글 배너가 닫히면 확성기가 바로 이어 뜬다")
    }

    @Test("누르면 알림을 눌렀을 때와 같은 곳 · 로그아웃하면 떠 있는 것 · 기다리는 것 모두 비움")
    func tapRouteAndSignOut() async {
        let (h, _) = await Self.rig("b10-tap")
        defer { h.tearDown() }
        await h.push.handleResponse(Self.roomPayload, action: .open)
        let notificationTap = h.model.router.lastOpenedRoute
        #expect(notificationTap != nil)
        h.model.router.open(.message(peerID: "someone-else"))
        _ = h.push.presentation(for: Self.roomPayload, alert: Self.roomAlert)
        h.model.messageBanner.open()
        #expect(h.model.messageBanner.current == nil)
        #expect(h.model.router.lastOpenedRoute == notificationTap, "알림을 눌렀을 때와 다른 곳을 열었다")

        _ = h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert)
        h.model.messageBanner.open()
        #expect(h.model.router.lastOpenedRoute == .message(peerID: "peer-2"))

        _ = h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert)
        #expect(h.model.messageBanner.current != nil)
        h.model.megaphoneBanner.presentFromPush(megaphoneID: "g-9", senderName: "보낸이", body: "📢 아홉", senderID: "peer-9")
        _ = h.push.presentation(for: PushPayload(content: .message(peerID: "peer-4")), alert: Self.dmAlert)
        await h.model.session.signOut()
        #expect(h.model.messageBanner.current == nil, "로그아웃하면 앞 계정의 배너를 내린다")
        #expect(h.model.messageBanner.pending == nil, "앞 계정의 기다리던 글이 남았다")
    }

    @Test("5초 뒤 저절로 닫힌다")
    func closesAfterFive() async {
        let (h, t) = await Self.rig("b10-five")
        defer { h.tearDown() }
        _ = h.push.presentation(for: Self.dmPayload, alert: Self.dmAlert)
        t.advance(4.9)
        #expect(h.model.messageBanner.current != nil)
        t.advance(0.2)
        #expect(h.model.messageBanner.current == nil)
    }

    // MARK: - 화면 소스 계약(뷰는 맥 스위트가 못 그린다)

    @Test("화면: 루트에 확성기 배너 다음 한 곳 · 캐릭터 표 안쪽 · 확성기와 같은 카드 · 본문 두 줄 · 누르기 = 열기 · 보이스오버 알림")
    func viewContract() throws {
        let root = MegaphoneBannerPhoneViewTests.squashed(try IntegrationContractTests.code(MegaphoneBannerPhoneViewTests.rootPath))
        let megaphone = try MegaphoneBannerPhoneViewTests.offset(of: ".overlay(alignment:.top){MegaphoneBannerOverlay(model:model)}", in: root)
        let mine = try MegaphoneBannerPhoneViewTests.offset(of: ".overlay(alignment:.top){MessageBannerOverlay(model:model)}", in: root)
        let characters = try MegaphoneBannerPhoneViewTests.offset(of: ".environment(\\.appUserCharacters,model.characters.directory)", in: root)
        #expect(megaphone < mine && mine < characters, "새 글 배너 자리가 틀렸다")
        let mounts = try IntegrationContractTests.files(containing: ["MessageBannerOverlay(model:"], under: "Sources/CheckMobileKit")
        #expect(mounts == [MegaphoneBannerPhoneViewTests.rootPath], "새 글 배너를 붙인 곳: \(mounts)")

        let view = MegaphoneBannerPhoneViewTests.squashed(try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessageBannerOverlay.swift"))
        #expect(!view.contains("ignoresSafeArea"))
        #expect(view.contains(".padding(.horizontal,MobileTheme.sideMargin)"))
        #expect(view.contains(".liquidGlass(in:RoundedRectangle(cornerRadius:MegaphoneBannerPhoneRules.cornerRadius,style:.continuous)){GlassBackground(shape:RoundedRectangle(cornerRadius:MegaphoneBannerPhoneRules.cornerRadius"))
        #expect(view.contains(".lineLimit(MessageBannerRules.bodyLineLimit)"))
        #expect(view.contains("Text(MessageBannerText.shownBody(banner.body))"))
        #expect(view.contains(".onTapGesture{store.open()}"))
        #expect(view.contains(".simultaneousGesture(pressAndSwipe)"))
        #expect(view.contains("GroupBadgeIcon(name:banner.title,url:groupPhotoURL(team),size:MessageBannerRules.faceSize)"))
        #expect(view.contains("PersonAvatar(name:banner.title"))
        #expect(view.contains("AccessibilityNotification.Announcement(MessageBannerText.accessibilityLabel("))
        #expect(view.contains("store.holdsAutoDismiss={UIAccessibility.isVoiceOverRunning}"))
        // 확성기 배너 다시 보기 고리가 새 글 배너도 센다(바빠지면 내리고, 확성기가 닫히면 이어 띄운다).
        let megaphoneView = MegaphoneBannerPhoneViewTests.squashed(try IntegrationContractTests.code(MegaphoneBannerPhoneViewTests.overlayPath))
        #expect(megaphoneView.contains("MessageBannerRules.pollWeight(hasCurrent:message.current!=nil,hasPending:message.pending!=nil)"))
        #expect(MessageBannerRules.pollWeight(hasCurrent: false, hasPending: false) == 0)
        #expect(MessageBannerRules.pollWeight(hasCurrent: true, hasPending: true) == 2)
    }
}
