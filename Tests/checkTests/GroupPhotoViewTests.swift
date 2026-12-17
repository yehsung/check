import AppKit
@testable import CheckCore
import Foundation
import SwiftUI
import Testing
@testable import check

// 그룹 사진 보기(맥 0.4.3 — 결재 #d_Wdx0CTVbxgkL "지금 나가는 아이폰 1.0.23 · 맥 0.4.3에 보기만 끼우기").
// 인계 `.claude/group-photo-1206/HANDOFF-mac.md` 4절. CheckCore 디코드 · 주소 판정 시험은 아이폰 커밋 A 의
// `Tests/CheckMobileKitTests/GroupPhotoCoreTests.swift` 가 맡는다(맥이 다시 쓰지 않는다) — 여기는 맥 쪽 배선 · 그림 · 소스 계약.
// 픽스처에 운영 주소의 그림을 받게 두지 않는다: 렌더는 file URL 이나 캐시에 미리 넣은 그림만 쓴다(메모 render-tests-hit-production).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

private enum GP {
    static let pathA = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    static let pathB = "7c9e6679-7425-40de-944b-e07fc1f90ae7.jpg"
    /// 꼴이 틀린 경로(대문자) — 주소를 지어내지 않는다.
    static let badPath = "0F8FAD5B-D9CB-469F-A165-70867728950E.jpg"

    /// `team_mine` 한 줄에 `photo_path` 를 붙인다.
    static func withPhoto(_ row: String, _ path: String) -> String {
        String(row.dropLast()) + #","photo_path":"\#(path)"}"#
    }

    /// 시험마다 새 폴더(지우지 않는다 — 임시 폴더 규칙).
    static func scratch(_ label: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("group-photo-view-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 한 가지 색으로 꽉 찬 정사각 JPEG(서버 사진처럼 정사각).
    static func solidImage(_ color: NSColor, side: Int = 96) -> NSImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: side, height: side))
        image.addRepresentation(rep)
        return image
    }

    static func jpegFile(_ color: NSColor, in dir: URL, name: String) throws -> URL {
        let image = solidImage(color)
        let rep = try #require(image.representations.first as? NSBitmapImageRep)
        let data = try #require(rep.representation(using: .jpeg, properties: [.compressionFactor: 0.95]))
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    static func rgb(_ rep: NSBitmapImageRep, x: Int, y: Int) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
        return (color.redComponent, color.greenComponent, color.blueComponent)
    }

    static func isRed(_ c: (r: CGFloat, g: CGFloat, b: CGFloat)) -> Bool { c.r > 0.8 && c.g < 0.25 && c.b < 0.25 }
    static func isBlue(_ c: (r: CGFloat, g: CGFloat, b: CGFloat)) -> Bool { c.b > 0.8 && c.r < 0.2 && c.g < 0.2 }

    static func sameBitmap(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return false }
        return a.tiffRepresentation == b.tiffRepresentation
    }

    /// 두 그림의 가장 큰 채널 차(크기가 다르면 1).
    static func maxChannelDifference(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> CGFloat {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return 1 }
        var worst: CGFloat = 0
        for y in 0..<a.pixelsHigh {
            for x in 0..<a.pixelsWide {
                guard let p = a.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), let q = b.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return 1 }
                worst = max(worst, abs(p.redComponent - q.redComponent), abs(p.greenComponent - q.greenComponent),
                            abs(p.blueComponent - q.blueComponent), abs(p.alphaComponent - q.alphaComponent))
            }
        }
        return worst
    }

    /// 렌더를 남길 폴더(없으면 남기지 않는다).
    static var renderDir: URL? {
        ProcessInfo.processInfo.environment["CHECK_GROUP_PHOTO_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = renderDir else { return }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: dir.appendingPathComponent("\(name).png"))
    }

    /// `Foo(` 부르는 글자 하나(괄호 짝까지) — 여러 줄에 걸친 부르기도 한 덩어리로.
    static func calls(of name: String, in source: String) -> [String] {
        var out: [String] = []
        var searchStart = source.startIndex
        while let found = source.range(of: name + "(", range: searchStart..<source.endIndex) {
            // 앞 글자가 이름의 일부면(예: `XGroupPhotoBadge(`) 건너뛴다.
            if found.lowerBound > source.startIndex {
                let before = source[source.index(before: found.lowerBound)]
                if before.isLetter || before.isNumber || before == "_" { searchStart = found.upperBound; continue }
            }
            var depth = 0
            var index = source.index(before: found.upperBound)
            var end = source.endIndex
            while index < source.endIndex {
                let ch = source[index]
                if ch == "(" { depth += 1 } else if ch == ")" {
                    depth -= 1
                    if depth == 0 { end = source.index(after: index); break }
                }
                index = source.index(after: index)
            }
            out.append(source[found.lowerBound..<end].split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " "))
            searchStart = end
        }
        return out
    }
}

@Suite("그룹 사진 보기 — 맥 배선", .serialized)
@MainActor
struct GroupPhotoWiringTests {
    @Test("맥이 기대는 기본 주소 — 운영 프로젝트 주소 그대로 · 아이폰 표에 없는 꼬리 줄바꿈 · 앞 '/' · '.JPG' 도 거절(서버 정규식과 같은 판정)")
    func defaultProjectURL() {
        #expect(GroupPhoto.url(path: GP.pathA)?.absoluteString
            == "https://xfnhfjvubetkdnfkfljg.supabase.co/storage/v1/object/public/team-photos/0f8fad5b-d9cb-469f-a165-70867728950e.jpg")
        for bad in [GP.pathA + "\n", "/" + GP.pathA, "0f8fad5b-d9cb-469f-a165-70867728950e.JPG", GP.badPath] {
            #expect(GroupPhoto.url(path: bad) == nil, "\(bad.debugDescription) 를 받았다")
        }
    }

    @Test("고르기 목록 · 대화방 묶음 줄이 team_mine 의 photo_path 를 주소로 옮긴다 — 꼴이 틀리면 nil · 없으면 nil")
    func listsCarryPhotoURL() {
        let store = groupScreenStore("group-photo-lists", bootstrap: G2.boot())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([
            GP.withPhoto(F.row(F.teamA, "아잉 스터디", role: "owner"), GP.pathA),
            GP.withPhoto(F.row(F.teamB, "소마", role: "member"), GP.badPath),
            F.row(F.teamC, "새벽 러너스", role: "member"),
        ]))
        let picker = Dictionary(uniqueKeysWithValues: store.groupPickerEntries.map { ($0.teamID, $0.photoURL) })
        #expect(picker.count == 3)
        #expect(picker[F.teamA] == GroupPhoto.url(path: GP.pathA) && picker[F.teamA] != nil)
        #expect(picker[F.teamB] == .some(nil), "꼴이 틀린 경로로 주소를 지어냈다")
        #expect(picker[F.teamC] == .some(nil))
        let rooms = Dictionary(uniqueKeysWithValues: store.groupChatRoomRows.map { ($0.teamID, $0.photoURL) })
        #expect(rooms.count == 3, "대화방 묶음이 서지 않았다(시험 전제)")
        #expect(rooms[F.teamA] == GroupPhoto.url(path: GP.pathA) && rooms[F.teamA] != nil)
        #expect(rooms[F.teamB] == .some(nil) && rooms[F.teamC] == .some(nil))
    }

    @Test("코드 초대 미리보기가 team_preview 의 사진(비공개 그룹 포함)을 옮긴다 — 꼴이 틀리면 nil")
    func previewCarriesPhotoURL() async {
        let cases: [(String, String, URL?)] = [("good", GP.pathB, GroupPhoto.url(path: GP.pathB)), ("bad", GP.badPath, nil)]
        for (label, path, expected) in cases {
            let host = "group-photo-preview-\(label)"
            let store = groupScreenStore(host, bootstrap: G2.boot()) { call, _ in
                call.rpc == "team_preview"
                    ? GroupStoreStubProtocol.Reply(body: #"{"status":"ok","team":{"id":"\#(F.teamC)","name":"새벽","member_count":4,"visibility":"private","join_policy":"approval","is_member":false,"photo_path":"\#(path)"}}"#)
                    : nil
            }
            defer { groupScreenStopLoops(store) }
            groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            await store.previewInvite(code: "DAWN0001")
            let preview = store.groupState.invitePreview
            #expect(preview?.canJoin == true, "\(label): 미리보기가 안 왔다(시험 전제)")
            #expect(preview?.photoURL == expected, "\(label): \(String(describing: preview?.photoURL))")
        }
    }
}

@Suite("그룹 사진 보기 — 소스 계약(주석 걷고)")
struct GroupPhotoSourceContractTests {
    private static func sources() throws -> [String: String] { try V0325TooltipTests.strippedSources() }

    @Test("그룹 표지는 모두 GroupPhotoBadge 를 거친다 — 첫 글자 네모는 없다(0.4.5 아잉이 얼굴) · 아잉이 표지는 표지 뷰 안 한 곳 · 부르는 자리 열다섯 곳(A7 두 갈래 · 0.4.4 넷) · 설정 칸 72 만 홀로 선다")
    func everyGroupFaceGoesThroughBadge() throws {
        let sources = try Self.sources()
        let roomBadge = sources.filter { $0.value.contains("GroupRoomBadge") }.map(\.key).sorted()
        #expect(roomBadge.isEmpty, "첫 글자 네모가 남았다: \(roomBadge)")
        let aingCover = sources.filter { $0.value.contains("GroupAingCover(") }.map(\.key).sorted()
        #expect(aingCover == ["CheckGroupPhotoBadge.swift"], "아잉이 표지를 직접 그리는 자리: \(aingCover)")
        #expect(V0325TooltipTests.count("GroupAingCover(", in: sources["CheckGroupPhotoBadge.swift"] ?? "") == 1)
        var calls: [(file: String, text: String)] = []
        for (file, text) in sources where file != "CheckGroupPhotoBadge.swift" {
            calls += GP.calls(of: "GroupPhotoBadge", in: text).map { (file, $0) }
        }
        // A1 대화방 묶음 · A2 패널 머리 · A3 고르기 목록 · A4 허브 내 그룹 · A5 보낸 요청 · A6 공개 줄 · A7 초대 미리보기 두 갈래 ·
        // A8 들어왔어요 · A9 리그 줄 · A10 홈 카드 머리. 0.4.4 에 설정 칸 · 칩 둘 · 지난 확성기 머리가 더해진다.
        // 0.4.4(인계 7-3 #26-2): 설정 칸 72 · 확성기 칩 · 지난 확성기 머리 · 프로필 '같이 있는 그룹' 칩이 더해져 열다섯.
        // 맥 셋째 판 §4-3-3 6: 그룹 없는 홈의 끝난 요청 줄('들어가지 못했어요' — ClosedJoinRequestRow)이 더해져 열여섯.
        // 맥 셋째 판 4-4-6: 콕 목록 그룹 칩 '<그룹> ✕'(홈 '근무중 ›'으로 들어온 때 — CheckPokeUX3Views)이 더해져 열일곱.
        #expect(calls.count == 17, "\(calls.map { "\($0.file): \($0.text)" })")
        let byFile = Dictionary(grouping: calls, by: \.file).mapValues(\.count)
        // A2 · A3 · A4 · A5 · A6 · A7×2 · A8 · A10(이름 ▾ 단추 안) = 그룹 화면 파일 아홉.
        #expect(byFile == ["CheckGroupChatRooms.swift": 1, "CheckGroupScreens.swift": 10, "CheckComponents.swift": 1,
                           "CheckGroupPhotoEditor.swift": 1, "CheckMegaphoneComposer.swift": 1, "CheckMegaphoneFeedPanel.swift": 1,
                           "CheckPersonProfileCard.swift": 1, "CheckPokeUX3Views.swift": 1], "\(byFile)")
        // 표지가 홀로 서는(읽히는) 자리는 설정 칸 72 하나뿐 — 나머지는 옆에 이름 글자가 보여 숨김(§8-3 ⑤ · §8-5 ④ · §8-7-4).
        for call in calls where call.file != "CheckGroupPhotoEditor.swift" {
            #expect(call.text.contains("decorative: true"), "\(call.file): \(call.text) — 옆에 이름 글자가 보이는 자리인데 표지를 읽힌다")
        }
        let editor = calls.filter { $0.file == "CheckGroupPhotoEditor.swift" }
        #expect(editor.count == 1 && editor.allSatisfy { !$0.text.contains("decorative") && $0.text.contains("size: 72") }, "\(editor)")
    }

    @Test("리그 줄은 사람 얼굴이 아니라 그룹 표지 — 사진 주소는 맨 끝 인자로 · 센터 배지는 overlay 그대로")
    func leagueRowUsesGroupBadge() throws {
        let sources = try Self.sources()
        let components = try #require(sources["CheckComponents.swift"])
        let row = try #require(V0325TooltipTests.between(components, "struct LeaderboardRow", "struct LongSessionBanner"))
        #expect(row.contains("GroupPhotoBadge(name: entry.name, url: photoURL, size: 30, decorative: true)"))
        #expect(!row.contains("CheckAvatarView("), "리그 줄이 아직 사람 얼굴(이니셜 원)을 그린다")
        #expect(row.contains("CenterCornerBadge(label: center, avatarSize: 30)"))
        let menu = try #require(sources["CheckMenuView.swift"])
        #expect(menu.contains("now: now, photoURL: GroupPhoto.url(path: entry.photoPath)"))
    }

    @Test("홈 카드 머리 · 패널 머리 · 들어오기 미리보기가 고른 그룹 · 받은 미리보기의 사진을 쓴다 · 표지 크기는 폭 예산 상수 하나")
    func headersReadSelectedGroup() throws {
        let sources = try Self.sources()
        let menu = try #require(sources["CheckMenuView.swift"])
        // 맥 셋째 판 §4-3-3 1: ▾ 옆 빨간 수를 맨 끝 인자(badge:)로 더했다.
        #expect(menu.contains("GroupNamePickerButton(name: store.teamName, isOpen: $groupPickerOpen, photoURL: GroupPhoto.url(path: store.selectedGroup?.photoPath),"))
        let screens = try #require(sources["CheckGroupScreens.swift"])
        #expect(screens.contains("GroupPhotoBadge(name: name, url: photoURL, size: TeamHeaderWidthBudget.groupBadgeWidth, decorative: true)"),
                "홈 카드 머리 표지 크기가 폭 예산 상수가 아니다(14pt 로 줄일 때 두 곳을 고쳐야 한다)")
        #expect(screens.contains("url: GroupPhoto.url(path: store.selectedGroup?.photoPath)"), "패널 머리가 고른 그룹 사진을 안 쓴다")
        #expect(V0325TooltipTests.count("url: preview.photoURL", in: screens) == 2, "초대 미리보기 두 갈래가 사진을 안 쓴다")
        let groups = try #require(sources["WorkTimerStoreGroups.swift"])
        #expect(groups.contains("photoURL: GroupPhoto.url(path: team?.photoPath)"))
    }

    @Test("표지 뷰 — 새 URLSession 없이 사람 사진 캐시를 같이 쓴다 · 옆에 이름이 있으면 숨김 · 받는 중 빈 네모는 늘 숨김 · 읽는 말은 세 기기 같은 글자")
    func badgeViewContracts() throws {
        let badge = try #require(try Self.sources()["CheckGroupPhotoBadge.swift"])
        #expect(!badge.contains("URLSession"))
        #expect(badge.contains("AvatarImageCache.shared.image(for: url)"))
        #expect(badge.contains(".accessibilityHidden(decorative || face == .loading)"))
        #expect(GroupPhotoCopy.spokenLabel("소마") == "소마 그룹 사진")
        #expect(GroupPhotoCopy.spokenLabel("") == "그룹 사진")
        #expect(GroupPhotoCopy.noPhotoSpoken == "그룹 사진 없음")
    }
}

@Suite("그룹 사진 보기 — 렌더", .serialized)
@MainActor
struct GroupPhotoRenderTests {
    private func badgeOnBlue(_ url: URL?, name: String = "소마", size: CGFloat = 30) throws -> NSBitmapImageRep {
        try #require(CheckRenderSettle.bitmap(
            GroupPhotoBadge(name: name, url: url, size: size).padding(4).background(Color(red: 0, green: 0, blue: 1)).fixedSize(),
            scale: 2))
    }

    @Test("표지 — 사진이면 가운데가 사진 · 네 모서리는 바탕(둥근 네모 28%) · 주소 없음 · 깨진 파일은 아잉이 얼굴(같은 그림 · 같은 크기)")
    func badgeShapes() throws {
        let dir = try GP.scratch("badge")
        let red = try GP.jpegFile(.red, in: dir, name: "red.jpg")
        let broken = dir.appendingPathComponent("broken.jpg")
        try Data("not a jpeg".utf8).write(to: broken)

        let photo = try badgeOnBlue(red)
        let none = try badgeOnBlue(nil)
        let failed = try badgeOnBlue(broken)
        // 30pt 표지 + 안쪽 여백 4 → 38pt × 2배.
        #expect(photo.pixelsWide == 76 && photo.pixelsHigh == 76)
        #expect(none.pixelsWide == photo.pixelsWide && none.pixelsHigh == photo.pixelsHigh, "사진 유무로 자리가 흔들린다")
        #expect(GP.isRed(GP.rgb(photo, x: 38, y: 38)), "가운데가 사진이 아니다: \(GP.rgb(photo, x: 38, y: 38))")
        // 표지는 (8,8)~(68,68) 픽셀. 모서리 반지름 8.4pt = 16.8px — 각 모서리 바로 안쪽 한 점은 바탕(파랑)이어야 한다.
        for (x, y) in [(9, 9), (66, 9), (9, 66), (66, 66)] {
            #expect(GP.isBlue(GP.rgb(photo, x: x, y: y)), "모서리 (\(x),\(y)) 가 둥글게 잘리지 않았다: \(GP.rgb(photo, x: x, y: y))")
        }
        // 가장자리 가운데는 사진(선 1px 은 검정 10% — 빨강 위라 여전히 붉다).
        #expect(GP.rgb(photo, x: 12, y: 38).r > 0.7)
        #expect(!GP.isRed(GP.rgb(none, x: 38, y: 38)))
        // 아잉이 그림은 고화질 줄이기라 같은 뷰를 두 번 구워도 몇 픽셀이 1/255 다르다(12-11 실측 14px · Δ 0.004) — 거의 같음으로 잰다.
        // (첫 글자 네모 · 사진과는 수십 % 차이라 이 허용치가 결함을 덮지 않는다.)
        #expect(GP.maxChannelDifference(none, failed) <= 2.0 / 255, "깨진 사진이 아잉이 얼굴로 떨어지지 않았다")
        #expect(!GP.sameBitmap(none, photo))
        // 대조군 — 아잉이 표지도 모서리는 둥글다(0.4.5 — 첫 글자 네모 자리).
        #expect(GP.isBlue(GP.rgb(none, x: 9, y: 9)))
        try GP.save(photo, "badge-photo")
        try GP.save(none, "badge-aing")
    }

    @Test("고르기 목록 · 대화방 묶음 줄 — 사진이 있어도 없어도 높이가 같다")
    func rowsKeepHeight() throws {
        let dir = try GP.scratch("rows")
        let red = try GP.jpegFile(.systemRed, in: dir, name: "room.jpg")
        let entries = [
            GroupPickerEntry(teamID: F.teamA, name: "아잉 스터디", isSelected: true, pendingRequests: 0, photoURL: red),
            GroupPickerEntry(teamID: F.teamB, name: "소마", isSelected: false, pendingRequests: 2, photoURL: nil),
        ]
        var plain = entries
        for index in plain.indices { plain[index].photoURL = nil }
        let withPhoto = try #require(CheckRenderSettle.bitmap(GroupPickerList(entries: entries, onPick: { _ in }, onAdd: {}).fixedSize(), scale: 2))
        let without = try #require(CheckRenderSettle.bitmap(GroupPickerList(entries: plain, onPick: { _ in }, onAdd: {}).fixedSize(), scale: 2))
        #expect(withPhoto.pixelsHigh == without.pixelsHigh && withPhoto.pixelsWide == without.pixelsWide)
        #expect(!GP.sameBitmap(withPhoto, without), "사진이 목록에 안 그려졌다")
        try GP.save(withPhoto, "picker-list")

        let now = Date()
        func line(_ url: URL?) throws -> NSBitmapImageRep {
            let row = GroupChatRoomRow(teamID: F.teamA, name: "아잉 스터디", memberCount: 5, lastLine: "민지: 7시요!",
                                       lastAt: now.addingTimeInterval(-180), unread: 2, muted: false, photoURL: url)
            return try #require(CheckRenderSettle.bitmap(
                GroupChatRoomLine(row: row, now: now, onOpen: {}).frame(width: 300).fixedSize(), scale: 2))
        }
        let roomPhoto = try line(red), roomPlain = try line(nil)
        #expect(roomPhoto.pixelsHigh == roomPlain.pixelsHigh)
        #expect(CGFloat(roomPhoto.pixelsHigh) / 2 <= GroupChatRoomsLayout.rowHeight, "대화방 줄이 정한 높이를 넘는다")
        #expect(!GP.sameBitmap(roomPhoto, roomPlain))
        try GP.save(roomPhoto, "chat-room-line")
    }

    @Test("리그 줄 — 사진이 있으면 사진 네모 · 없으면 아잉이 얼굴 · 센터 배지는 그대로 붙고 줄 높이는 같다")
    func leagueRow() throws {
        let dir = try GP.scratch("league")
        let red = try GP.jpegFile(.systemRed, in: dir, name: "league.jpg")
        let entry = TeamLeaderboardEntry(id: F.teamA, name: "아잉 스터디", weeklyGoalHours: 40, totalSeconds: 36_000, workingCount: 2, memberCount: 5)
        func render(_ url: URL?) throws -> NSBitmapImageRep {
            try #require(CheckRenderSettle.bitmap(
                LeaderboardRow(entry: entry, center: "서울", now: Date(), photoURL: url).frame(width: 300).fixedSize(), scale: 2))
        }
        let photo = try render(red), plain = try render(nil)
        #expect(photo.pixelsHigh == plain.pixelsHigh && photo.pixelsWide == plain.pixelsWide)
        #expect(!GP.sameBitmap(photo, plain))
        try GP.save(photo, "league-row-photo")
        try GP.save(plain, "league-row-initial")
    }

    @Test("홈 카드 머리(그룹 모드 · 키 + 대화방 + 설정) — 한글 8자 이름 · 사진 있음/없음 · 머리 높이는 짧은 이름과 같다(16 → 14 판정용 그림을 남긴다)")
    func homeHeaderLongName() throws {
        let now = Date()
        func store(_ host: String, name: String, photo: String?) -> WorkTimerStore {
            let store = groupScreenStore(host, bootstrap: G2.boot())
            var row = F.row(F.teamA, name, role: "owner", count: 3, code: "AING2026")
            if let photo { row = GP.withPhoto(row, photo) }
            groupScreenSeed(store, mine: F.mineJSON([row, F.row(F.teamB, "소마", role: "member", count: 80)]),
                            board: F.boardJSON(F.teamA, name: name, goal: 40, myRole: "owner", now: now, members: [
                                F.boardMember(F.me, "예성", role: "owner", working: true, since: now.addingTimeInterval(-3_900), today: 3_900, week: 61_200),
                                F.boardMember(F.minji, "민지", role: "member", working: true, since: now.addingTimeInterval(-1_800), today: 1_800, week: 20_000),
                            ]))
            store.myTeamInviteCode = "AING2026"
            store.displayNow = now
            return store
        }
        // 사진 있음 — 운영 주소를 받지 않게 캐시에 그림을 미리 넣는다(같은 주소면 받기 없이 그린다).
        let photoURL = try #require(GroupPhoto.url(path: GP.pathA))
        AvatarImageCache.shared.insert(GP.solidImage(.systemTeal), for: photoURL)
        let longName = "아잉체크개발모임"
        #expect(longName.count == 8)
        let withPhoto = store("group-photo-home-photo", name: longName, photo: GP.pathA)
        defer { groupScreenStopLoops(withPhoto) }
        let without = store("group-photo-home-plain", name: longName, photo: nil)
        defer { groupScreenStopLoops(without) }
        let short = store("group-photo-home-short", name: "소마", photo: nil)
        defer { groupScreenStopLoops(short) }
        #expect(withPhoto.teamName == longName && withPhoto.showsGroupSwitcher, "그룹 모드 머리가 아니다(시험 전제)")
        func render(_ store: WorkTimerStore) throws -> NSBitmapImageRep {
            try #require(CheckRenderSettle.bitmap(GroupPhotoHomeForRender(store: store).fixedSize(), scale: 2))
        }
        let a = try render(withPhoto), b = try render(without), c = try render(short)
        #expect(a.pixelsHigh == b.pixelsHigh && b.pixelsHigh == c.pixelsHigh, "표지 · 긴 이름이 홈 높이를 바꿨다 \(a.pixelsHigh) \(b.pixelsHigh) \(c.pixelsHigh)")
        #expect(!GP.sameBitmap(a, b), "홈 카드 머리에 사진이 안 그려졌다")
        try GP.save(a, "home-header-8-photo-\(Int(TeamHeaderWidthBudget.groupBadgeWidth))")
        try GP.save(b, "home-header-8-initial-\(Int(TeamHeaderWidthBudget.groupBadgeWidth))")
    }
}

private struct GroupPhotoHomeForRender: View {
    let store: WorkTimerStore

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    }
}
