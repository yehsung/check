import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-01 대표 "그리고 채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐" — 그룹 대화방 보낸 사람 사진(맥).
//  · 공용 규칙(`GroupChatRuns`, CheckCore — 아이폰도 같은 한 벌): 사진 · 별명은 같은 사람 묶음의 첫 말 · 시각은 같은 사람 · 같은 분 묶음의
//    마지막 말 · 내 말은 사진 없음 · 보낸 사람을 모르는 말(탈퇴)은 늘 따로.
//  · 맥 줄: 이어 쓴 말은 사진 자리만큼 들여 첫 말풍선과 줄이 맞다 · 시각이 꺼진 줄엔 시각이 없다.
//  · 사진 받기: 같은 주소를 여러 줄이 한꺼번에 물어도 한 번만 받는다(80명 방).
//  · 렌더 한 장(CHECK_GROUP_RENDER_DIR 가 있으면 ui2-chat-avatars.png — 창은 안 띄운다).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

private func at(_ hhmmss: String) -> Date {
    // 2026-12-01 KST 의 시:분:초(시험 기계 시간대와 상관없이 같은 순간).
    let formatter = ISO8601DateFormatter()
    return formatter.date(from: "2026-12-01T\(hhmmss)+09:00")!
}

private func input(_ sender: String?, mine: Bool = false, _ time: String?) -> GroupChatRunInput {
    GroupChatRunInput(senderID: sender, isMine: mine, sentAt: time.map(at))
}

@Suite("그룹 대화방 보낸 사람 사진 — 공용 묶음 규칙")
struct GroupChatRunsRuleTests {
    @Test("카톡처럼: 같은 사람 · 같은 분이면 사진 · 별명은 첫 말 · 시각은 마지막 말에만")
    func sameMinuteRun() {
        let marks = GroupChatRuns.marks([
            input("a", "11:35:01"), input("a", "11:35:10"), input("a", "11:35:20"), input("a", "11:35:59"),
        ])
        #expect(marks.map(\.showsSender) == [true, false, false, false])
        #expect(marks.map(\.showsTime) == [false, false, false, true])
        #expect(marks.map(\.startsRun) == [true, false, false, false])
    }

    @Test("분이 바뀌면 시각은 분마다 마지막 말에 · 사진 · 별명은 다시 안 나온다(사이에 다른 사람 말이 없으면)")
    func minuteChangeKeepsRun() {
        let marks = GroupChatRuns.marks([
            input("a", "10:00:10"), input("a", "10:00:59"), input("a", "10:01:00"), input("a", "10:03:00"),
        ])
        #expect(marks.map(\.showsSender) == [true, false, false, false])
        #expect(marks.map(\.showsTime) == [false, true, true, true])
    }

    @Test("다른 사람 말이 끼면 다시 사진 · 별명 — 대소문자가 다른 같은 id 는 같은 사람")
    func interleaved() {
        let marks = GroupChatRuns.marks([
            input("A0", "09:00:00"), input("b1", "09:00:05"), input("a0", "09:00:06"), input("A0", "09:00:07"),
        ])
        #expect(marks.map(\.showsSender) == [true, true, true, false])
        #expect(marks.map(\.showsTime) == [true, true, false, true])
    }

    @Test("내 말: 사진 없음 · 같은 분 묶음의 마지막에만 시각 · 보내는 중(id · 시각 모름)인 내 말도 같은 사람")
    func mine() {
        let marks = GroupChatRuns.marks([
            input("me", mine: true, "12:00:01"), input("me", mine: true, "12:00:30"), input(nil, mine: true, nil),
            input("x", "12:00:40"),
        ])
        #expect(marks.map(\.showsSender) == [false, false, false, true])
        #expect(marks.map(\.startsRun) == [true, false, false, true])
        // 셋째(보내는 중)는 시각을 몰라 둘째와 같은 분으로 잇지 않는다 → 둘째도 셋째도 시각 자리를 갖는다.
        #expect(marks.map(\.showsTime) == [false, true, true, true])
    }

    @Test("보낸 사람을 모르는 말(탈퇴)은 앞뒤와 이어지지 않는다 — 말마다 기본 그림 · 별명 · 시각")
    func unknownSender() {
        let marks = GroupChatRuns.marks([input(nil, "08:00:00"), input(nil, "08:00:01"), input("a", "08:00:02")])
        #expect(marks.map(\.showsSender) == [true, true, true])
        #expect(marks.map(\.showsTime) == [true, true, true])
    }

    @Test("남의 말과 내 말은 id 가 같아 보여도 다른 묶음 · 빈 목록은 빈 판정")
    func mineVsTheirsAndEmpty() {
        #expect(GroupChatRuns.marks([]).isEmpty)
        let marks = GroupChatRuns.marks([input("same", "07:00:00"), input("same", mine: true, "07:00:01")])
        #expect(marks.map(\.startsRun) == [true, true])
        #expect(marks.map(\.showsTime) == [true, true])
    }

    @Test("서버 글 → 재료: 탈퇴 · 내 id(대소문자) · 시각은 화면이 그리는 created_at 먼저")
    func fromServerMessages() {
        let items = [
            G2.message(1, from: F.minji, name: "민지", body: "하나", at: "2026-12-01T02:35:01+00:00"),
            G2.message(2, from: F.minji, name: "민지", body: "둘", at: "2026-12-01T02:35:40+00:00"),
            G2.message(3, from: nil, body: "먼저 갑니다", at: "2026-12-01T02:35:41+00:00", deleted: true),
            G2.message(4, from: F.me, name: "예성", body: "넵", at: "2026-12-01T02:35:42+00:00"),
        ]
        let messages = F.decode(GroupChatPage.self, G2.page(items)).items!
        let marks = GroupChatRuns.marks(messages, myUserID: F.me.uppercased())
        #expect(marks.map(\.showsSender) == [true, false, true, false])
        #expect(marks.map(\.showsTime) == [false, true, true, true])
        #expect(GroupChatRunInput(message: messages[3], myUserID: F.me).isMine)
        #expect(GroupChatRunInput(message: messages[2], myUserID: F.me).senderID == nil)
    }
}

// MARK: - 맥 줄

@MainActor
private func bitmap(_ view: some View) throws -> NSBitmapImageRep {
    try #require(CheckRenderSettle.bitmap(view.frame(width: 340).fixedSize(horizontal: false, vertical: true), scale: 2))
}

/// 왼쪽에서부터 처음으로 무언가 그려진 열(px). 투명 배경 위에 그렸다.
private func firstInkColumn(_ rep: NSBitmapImageRep, from start: Int = 0) -> Int? {
    for x in start..<rep.pixelsWide {
        for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 { return x }
    }
    return nil
}

private func lastInkColumn(_ rep: NSBitmapImageRep) -> Int? {
    for x in stride(from: rep.pixelsWide - 1, through: 0, by: -1) {
        for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 { return x }
    }
    return nil
}

private func chatMessage(_ id: Int, from: String?, name: String, body: String, at: String = "2026-12-01T02:35:00+00:00",
                         deleted: Bool = false) -> GroupChatMessage {
    F.decode(GroupChatPage.self, G2.page([G2.message(id, from: from, name: name, body: body, at: at, deleted: deleted)])).items![0]
}

@Suite("그룹 대화방 보낸 사람 사진 — 맥 줄", .serialized)
@MainActor
struct GroupChatAvatarRowTests {
    @Test("남의 말: 사진이 왼쪽에 서고, 이어 쓴 말은 사진 자리만큼 들여 첫 말풍선 · 별명과 같은 줄에서 시작한다")
    func indentMatchesFirstBubble() throws {
        let message = chatMessage(1, from: F.minji, name: "민지", body: "저는 10시부터 하려고요")
        let first = try bitmap(GroupChatMessageRow(message: message, isMine: false, senderName: "민지", showsSender: true, rendersPlainText: true))
        let next = try bitmap(GroupChatMessageRow(message: message, isMine: false, senderName: "민지", showsSender: false, rendersPlainText: true))
        let indent = Int((GroupChatRowLayout.avatarSize + GroupChatRowLayout.avatarGap) * 2)
        // 첫 말: 맨 왼쪽(사진 자리)에 무언가 그려져 있다.
        #expect(firstInkColumn(first) ?? Int.max < 4, "사진이 왼쪽 끝에 없다")
        // 이어 쓴 말: 사진 자리는 비어 있고, 말풍선은 첫 말의 별명 · 말풍선과 같은 열에서 시작한다.
        let nextStart = try #require(firstInkColumn(next))
        let firstTextStart = try #require(firstInkColumn(first, from: indent - 2))
        #expect(abs(nextStart - indent) <= 2, "이어 쓴 말이 사진 자리만큼 안 들어갔다: \(nextStart) 대 \(indent)")
        #expect(abs(nextStart - firstTextStart) <= 2, "첫 말과 이어 쓴 말의 줄이 다르다: \(firstTextStart) 대 \(nextStart)")
        // 첫 말이 더 높다(별명 한 줄).
        #expect(first.pixelsHigh > next.pixelsHigh)
    }

    @Test("시각이 꺼진 줄에는 시각이 없다(남의 말 · 내 말)")
    func timeHidden() throws {
        let theirs = chatMessage(2, from: F.minji, name: "민지", body: "ㅋㅋ")
        let withTime = try bitmap(GroupChatMessageRow(message: theirs, isMine: false, senderName: "민지", showsSender: false, showsTime: true, rendersPlainText: true))
        let noTime = try bitmap(GroupChatMessageRow(message: theirs, isMine: false, senderName: "민지", showsSender: false, showsTime: false, rendersPlainText: true))
        #expect((lastInkColumn(withTime) ?? 0) > (lastInkColumn(noTime) ?? 0) + 10, "남의 말: 시각을 꺼도 오른쪽에 무언가 남았다")

        let mine = chatMessage(3, from: F.me, name: "예성", body: "넵")
        let mineTime = try bitmap(GroupChatMessageRow(message: mine, isMine: true, senderName: "예성", showsTime: true, rendersPlainText: true))
        let mineNoTime = try bitmap(GroupChatMessageRow(message: mine, isMine: true, senderName: "예성", showsTime: false, rendersPlainText: true))
        #expect((firstInkColumn(mineTime) ?? Int.max) + 10 < (firstInkColumn(mineNoTime) ?? 0), "내 말: 시각을 꺼도 왼쪽에 무언가 남았다")
    }

    @Test("내 말에는 사진이 없다 — 오른쪽 말풍선만")
    func mineHasNoAvatar() throws {
        let mine = chatMessage(4, from: F.me, name: "예성", body: "넵")
        let rep = try bitmap(GroupChatMessageRow(message: mine, isMine: true, senderName: "예성", showsSender: true, rendersPlainText: true))
        #expect((firstInkColumn(rep) ?? 0) > rep.pixelsWide / 2, "내 말 왼쪽에 무언가 그려졌다")
    }

    @Test("화면이 공용 규칙을 그대로 쓴다 — 스토어 판정 = GroupChatRuns · 대화방 뷰가 그 두 칸을 넘긴다")
    func viewUsesSharedRule() throws {
        let store = groupScreenStore("group-chat-avatar-rule")
        defer { groupScreenStopLoops(store) }
        let messages = F.decode(GroupChatPage.self, G2.page(G2.roomItems)).items!.sorted { $0.messageId < $1.messageId }
        #expect(store.groupChatRunMarks(messages) == GroupChatRuns.marks(messages, myUserID: F.me))
        let sources = try V0325TooltipTests.strippedSources()
        let view = try #require(sources["CheckGroupChatView.swift"])
        #expect(view.contains("showsSender: mark.showsSender"))
        #expect(view.contains("showsTime: mark.showsTime"))
        #expect(!view.contains("sameSender("), "옛 맥 전용 판정이 남았다")
    }
}

// MARK: - 사진 받기 한 번

/// URLSession.shared 로 가는 `avatar-dedupe.test` 요청만 받는 가짜 서버(받은 수를 센다).
private final class AvatarDedupeStub: URLProtocol, @unchecked Sendable {
    static let host = "avatar-dedupe.test"
    nonisolated(unsafe) static var hits = 0
    static let lock = NSLock()
    nonisolated(unsafe) static var png = Data()

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == host }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.withLock { Self.hits += 1 }
        // 일부러 늦게 답해 여러 줄의 물음이 겹치게 한다.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { [self] in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "image/png"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Self.png)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@Suite("그룹 대화방 보낸 사람 사진 — 받기 한 번", .serialized)
struct AvatarImageCacheDedupeTests {
    @Test("같은 주소를 다섯 줄이 한꺼번에 물어도 한 번만 받고, 그 뒤는 캐시")
    func concurrentSameURL() async throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        AvatarDedupeStub.png = try #require(rep.representation(using: .png, properties: [:]))
        AvatarDedupeStub.hits = 0
        URLProtocol.registerClass(AvatarDedupeStub.self)
        defer { URLProtocol.unregisterClass(AvatarDedupeStub.self) }
        let url = URL(string: "http://\(AvatarDedupeStub.host)/avatars/\(UUID().uuidString).png")!
        let cache = AvatarImageCache.shared
        let images = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<5 { group.addTask { await cache.image(for: url) != nil } }
            var got: [Bool] = []
            for await image in group { got.append(image) }
            return got
        }
        #expect(images == Array(repeating: true, count: 5))
        #expect(AvatarDedupeStub.lock.withLock { AvatarDedupeStub.hits } == 1)
        #expect(cache.synchronousImage(for: url) != nil)
        _ = await cache.image(for: url)
        #expect(AvatarDedupeStub.lock.withLock { AvatarDedupeStub.hits } == 1)
        #expect(cache.inFlightCount == 0)
    }
}

// MARK: - 렌더(대표에게 보일 한 장)

/// 사진을 올린 사람의 '사진'(파일 주소 — 망 없이 그린다). 색 바탕 + 그림 글자.
private func fakePhoto(_ name: String, color: NSColor, glyph: String, in dir: URL) throws -> String {
    let size = NSSize(width: 128, height: 128)
    let image = NSImage(size: size, flipped: false) { rect in
        color.setFill()
        rect.fill()
        let font = NSFont.systemFont(ofSize: 74)
        let text = NSAttributedString(string: glyph, attributes: [.font: font])
        let bounds = text.size()
        text.draw(at: NSPoint(x: (rect.width - bounds.width) / 2, y: (rect.height - bounds.height) / 2 - 2))
        return true
    }
    let tiff = try #require(image.tiffRepresentation)
    let png = try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
    let url = dir.appendingPathComponent("\(name).png")
    try png.write(to: url)
    return url.absoluteString
}

private func person(_ id: String, _ name: String, photo: String?, character: String) -> String {
    let photoJSON = photo.map { "\"\($0)\"" } ?? "null"
    return #"{"user_id":"\#(id)","display_name":"\#(name)","avatar_url":\#(photoJSON),"character":"\#(character)","status_message":null,"focus_mode":null,"center":null,"badge":null}"#
}

private func line(_ id: Int, _ from: String?, body: String, at time: String, deleted: Bool = false) -> String {
    #"{"message_id":\#(id),"from":\#(from ?? "null"),"from_deleted":\#(deleted),"body":"\#(body)","photo":null,"created_at":"2026-12-01T\#(time)+09:00","hidden":false}"#
}

@Suite("그룹 대화방 보낸 사람 사진 — 렌더", .serialized)
@MainActor
struct GroupChatAvatarRenderTests {
    @Test("렌더 — 카톡처럼(사진 · 별명 · 이어 쓴 말 들여쓰기 · 분마다 시각 · 내 말 · 탈퇴) 대화방 통째")
    func renderChatAvatars() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("group-chat-avatars-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let minji = person(F.minji, "민지", photo: try fakePhoto("minji", color: NSColor(red: 0.98, green: 0.80, blue: 0.55, alpha: 1), glyph: "🐱", in: dir), character: "aing")
        let junho = person(F.junho, "블럭을 무너트리는 준호", photo: nil, character: "aing_gold")
        let haneul = person(F.haneul, "하늘", photo: try fakePhoto("haneul", color: NSColor(red: 0.55, green: 0.78, blue: 0.98, alpha: 1), glyph: "🐶", in: dir), character: "aing")
        let seoyeon = person(F.seoyeon, "서연", photo: nil, character: "aing")
        let me = person(F.me, "예성", photo: nil, character: "aing")
        let items = [
            line(201, minji, body: "오늘 다들 몇 시에 시작해요?", at: "11:30:05"),
            line(202, minji, body: "저는 10시부터 하려고요", at: "11:30:40"),
            line(203, junho, body: "저 지금 센터 도착했어요", at: "11:31:02"),
            line(204, junho, body: "자리 많아요", at: "11:31:30"),
            line(205, junho, body: "커피 사 갈 사람?", at: "11:32:10"),
            line(206, me, body: "저요!", at: "11:32:20"),
            line(207, me, body: "아아 한 잔 부탁해요", at: "11:32:45"),
            line(208, nil, body: "먼저 갑니다", at: "11:33:00", deleted: true),
            line(209, haneul, body: "점심 같이 드실 분 🙋", at: "11:34:00"),
            line(210, seoyeon, body: "저요 ㅎㅎ", at: "11:34:30"),
            line(211, seoyeon, body: "1층에서 봬요", at: "11:34:50"),
        ]
        let store = groupScreenStore("group-chat-avatars-render", bootstrap: G2.boot())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "소마 연수생", role: "member", count: 80)]),
                        board: F.studyBoard(now: Date(), myRole: "member"))
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        store.groupChat.messages = F.decode(GroupChatPage.self, G2.page(items)).items!
        store.groupChat.loaded = true
        let view = GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
            .environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
            .appUserAvatarCharacters(from: store)
        let rep = try #require(CheckRenderSettle.bitmap(view.fixedSize(), scale: 2))
        if let out = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
            let url = URL(fileURLWithPath: out, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("ui2-chat-avatars.png"))
        }
        #expect(rep.pixelsHigh > 200)
    }
}
