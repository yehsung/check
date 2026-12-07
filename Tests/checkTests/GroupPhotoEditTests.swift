import AppKit
import CheckRenderTestSupport
@testable import CheckCore
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import check

// 그룹 사진 바꾸기(맥 0.4.4 — 대표 #d_yqxZzEGZ7LPn). 인계 `.claude/group-photo-1206/HANDOFF-mac.md` 7절의 맥 몫.
// 자르기 셈 · 만들기 · 전선 자체는 공용 커밋 B 의 `GroupPhotoEditCoreTests` 가 맡는다 — 여기는 맥 덧셈 · 스토어 흐름 · 판정 · 배선 · 그림.
// ★ 대표 지시: 스위치(features.team_photo)가 꺼지면 단추가 숨고 not_enabled 오류를 보지 않는다 — 두 상태를 모두 잰다.
// 스텁은 GroupStoreTests 의 `GroupStoreStubProtocol`(호스트별), 픽스처는 GroupScreensTests 의 `GroupScreensFixture`.
// 렌더는 운영 주소의 그림을 받지 않는다(캐시에 미리 넣은 그림만 — 메모 render-tests-hit-production).

private typealias F = GroupScreensFixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum GPE {
    static let pathA = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    static let pathNew = "7c9e6679-7425-40de-944b-e07fc1f90ae7.jpg"
    static let pathNew2 = "16fd2706-8baf-433b-82eb-8c7fada847da.jpg"
    static let badPath = "0F8FAD5B-D9CB-469F-A165-70867728950E.jpg"

    static func boot(teamPhoto: Bool? = true, mode: String = "group", me: String = "{}") -> AppBootstrap {
        let photo = teamPhoto.map { #","team_photo":\#($0)"# } ?? ""
        return F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":true\#(photo)},"me":\#(me),"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static let suspendedMe = #"{"suspended":{"until":"2026-12-31T00:00:00+00:00","reason":"spam"}}"#

    /// `team_mine` 한 줄 — 사진 네 칸 · 안 읽은 수를 붙인다.
    static func row(_ id: String = F.teamA, _ name: String = "아잉 스터디", role: String, admin: Bool = false, path: String? = nil,
                    hidden: Bool = false, locked: Bool = false, mine: Bool = false, unread: Int = 0) -> String {
        let base = F.row(id, name, role: role, admin: admin).replacingOccurrences(of: #""chat_unread":0"#, with: #""chat_unread":\#(unread)"#)
        let pathJSON = path.map { "\"\($0)\"" } ?? "null"
        return String(base.dropLast()) + #","photo_path":\#(pathJSON),"photo_hidden":\#(hidden),"photo_locked":\#(locked),"photo_mine":\#(mine)}"#
    }

    static func mine(_ rows: [String]) -> Reply { Reply(body: F.mineJSON(rows)) }

    static func begin(_ path: String = pathNew) -> Reply {
        Reply(body: #"{"status":"ok","path":"\#(path)","expires_at":"2026-12-07T04:00:00+00:00"}"#)
    }

    static func written(_ row: String) -> Reply { Reply(body: #"{"status":"ok","team":\#(row)}"#) }
    static func status(_ status: String, reason: String? = nil) -> Reply {
        Reply(body: #"{"status":"\#(status)"\#(reason.map { #","reason":"\#($0)""# } ?? "")}"#)
    }

    /// 사진 쪽 요청만(스토어의 다른 배경 요청은 이 시험의 몫이 아니다).
    static func photoCalls(_ host: String) -> [String] {
        GroupStoreStubProtocol.calls(host: host).compactMap { call in
            if call.path.hasPrefix("/storage/v1/object/team-photos/") { return "upload" }
            return ["team_photo_begin", "team_set_photo", "team_remove_photo", "team_mine"].contains(call.rpc) ? call.rpc : nil
        }
    }

    static func cgImage(width: Int, height: Int, color: CGColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // 왼쪽 위 1/4 을 파랑으로(방향 · 자르기가 그림에 드러나게).
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2))
        return context.makeImage()!
    }

    static func draft(teamID: String = F.teamA, width: Int = 1200, height: Int = 800) -> GroupPhotoDraft {
        GroupPhotoDraft(id: UUID(), teamID: teamID, image: MessagePhotoImageBox(cgImage(width: width, height: height)))
    }

    /// 시험마다 새 폴더(지우지 않는다 — 임시 폴더 규칙).
    static func scratch(_ label: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("group-photo-edit-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func write(_ image: CGImage, type: UTType, to url: URL, orientation: Int? = nil) throws {
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    static func sources() throws -> [String: String] { try V0325TooltipTests.strippedSources() }
}

@MainActor private func photoStore(_ host: String, boot: AppBootstrap? = GPE.boot(), function: String = #function,
                                    handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: boot, function: function, handler: handler)
    store.groupPhoto.prepareToken = 0
    return store
}

/// 목록을 넣고 그룹 설정 화면을 연다.
@MainActor private func openSettings(_ store: WorkTimerStore, _ rows: [String]) {
    groupScreenSeed(store, mine: F.mineJSON(rows))
    store.isGroupPanelVisible = true
    store.groupState.panelPage = .settings
}

@Suite(.serialized)
@MainActor
struct GroupPhotoEditTests {
    // MARK: - 맥이 기대는 값(7-1)

    @Test("맥 낱말 섞임 막기 — rate_limited 는 옛 rate_limit 과 다르다 · begin/set 응답의 실제 모양을 읽는다")
    func wordsAndResponses() {
        #expect(RPCStatus.rateLimited.rawValue == "rate_limited" && RPCStatus.rateLimited != RPCStatus.rateLimit)
        let begin = F.decode(TeamPhotoBeginResponse.self, #"{"status":"ok","path":"\#(GPE.pathNew)","expires_at":"2026-12-07T04:00:00+00:00"}"#)
        #expect(begin.status == .ok && begin.path == GPE.pathNew && begin.expiresAt != nil)
        let limited = F.decode(TeamPhotoBeginResponse.self, #"{"status":"rate_limited","retry_after_seconds":3600}"#)
        #expect(limited.status == .rateLimited && limited.retryAfterSeconds == 3600)
        let set = F.decode(TeamPhotoWriteResponse.self, #"{"status":"ok","team":\#(GPE.row(role: "owner", path: GPE.pathNew, mine: true))}"#)
        #expect(set.team?.photoPath == GPE.pathNew && set.team?.photoMine == true && set.team?.chatUnread == 0)
        let locked = F.decode(TeamPhotoWriteResponse.self, #"{"status":"forbidden","reason":"photo_locked"}"#)
        #expect(locked.status == .forbidden && locked.reason == "photo_locked")
        let expired = F.decode(TeamPhotoWriteResponse.self, #"{"status":"invalid_photo","reason":"expired"}"#)
        #expect(expired.status == .invalidPhoto && WorkTimerStore.groupPhotoRetryReasons.contains(expired.reason ?? ""))
        let badFile = F.decode(TeamPhotoWriteResponse.self, #"{"status":"invalid_photo","reason":"bad_file"}"#)
        #expect(!WorkTimerStore.groupPhotoRetryReasons.contains(badFile.reason ?? ""), "bad_file 은 다시 하지 않는다")
    }

    @Test("맥 덮개 창 변(1200×800 · S 240) — 처음 꽉 채우기 · 더블클릭 왕복 · 끌기 묶기 · 상한/하한 · 밀대 눈금 왕복 · 정사각")
    func macCropValues() {
        var crop = GroupPhotoCrop(imageSize: CGSize(width: 1200, height: 800), window: 240)
        #expect(abs(crop.scale - 0.3) < 1e-9 && crop.cropRect == CGRect(x: 200, y: 0, width: 800, height: 800))
        crop.toggleFillFit()
        #expect(abs(crop.scale - 0.2) < 1e-9)
        #expect(crop.cropRect.origin.x.isNearly(0) && crop.cropRect.origin.y.isNearly(-200) && crop.cropRect.width.isNearly(1200))
        crop.toggleFillFit()
        #expect(abs(crop.scale - 0.3) < 1e-9)
        crop.set(scale: 0.3, offset: CGSize(width: 5000, height: 5000))
        #expect(crop.offset.width.isNearly(60) && crop.offset.height.isNearly(0), "\(crop.offset)")
        crop.zoom(to: 99)
        #expect(crop.scale.isNearly(1.5) && crop.maxScale.isNearly(1.5))
        crop.zoom(to: 0.0001)
        #expect(crop.scale.isNearly(0.2))

        // 밀대 눈금(맥 덧셈): t 0 → fit · 1 → max · 왕복이 같다.
        #expect(GroupPhotoScaleSlider.scale(t: 0, fit: 0.2, upper: 1.5).isNearly(0.2))
        #expect(GroupPhotoScaleSlider.scale(t: 1, fit: 0.2, upper: 1.5).isNearly(1.5))
        for t in stride(from: 0.0, through: 1.0, by: 0.125) {
            let scale = GroupPhotoScaleSlider.scale(t: t, fit: 0.2, upper: 1.5)
            #expect(abs(GroupPhotoScaleSlider.t(scale: scale, fit: 0.2, upper: 1.5) - t) < 1e-9)
        }
        #expect(GroupPhotoScaleSlider.t(scale: 0.1, fit: 0.2, upper: 1.5) == 0 && GroupPhotoScaleSlider.t(scale: 9, fit: 0.2, upper: 1.5) == 1)

        var square = GroupPhotoCrop(imageSize: CGSize(width: 1000, height: 1000), window: 240)
        let before = square.scale
        square.toggleFillFit()
        #expect(square.scale.isNearly(before), "정사각은 더블클릭해도 그대로")

        // 덮개 배치 — 보통 240, 가장 작은 패널(H ≈ 212)에서도 창이 선다.
        #expect(GroupPhotoCropLayout.side(height: 420) == 240)
        #expect(GroupPhotoCropLayout.side(height: 212) == 104)
        #expect(GroupPhotoCropLayout.chrome == 92)
    }

    @Test("휠 판정 — 마우스 휠은 한 눈금 1.1배(자연스러운 스크롤이면 뒤집힘) · 트랙패드는 옮기기 · 값이 없으면 흘려보낸다")
    func wheelDecisions() {
        #expect(GroupPhotoWheelAction.decide(precise: false, deltaX: 0, deltaY: 1, invertedFromDevice: false) == .zoom(1.1))
        #expect(GroupPhotoWheelAction.decide(precise: false, deltaX: 0, deltaY: -1, invertedFromDevice: false) == .zoom(1 / 1.1))
        #expect(GroupPhotoWheelAction.decide(precise: false, deltaX: 0, deltaY: -1, invertedFromDevice: true) == .zoom(1.1))
        #expect(GroupPhotoWheelAction.decide(precise: false, deltaX: 3, deltaY: 0, invertedFromDevice: false) == .pass)
        #expect(GroupPhotoWheelAction.decide(precise: true, deltaX: 4, deltaY: -2, invertedFromDevice: true) == .pan(CGSize(width: 4, height: -2)))
        #expect(GroupPhotoWheelAction.decide(precise: true, deltaX: 0, deltaY: 0, invertedFromDevice: false) == .pass)
    }

    @Test("파일 읽기 길 — 투명 PNG 는 흰 바탕 · EXIF 6 JPEG 는 세로로 서서 384×384 JPEG · 깨진 파일은 '쓸 수 없어요'")
    func fileReadPath() async throws {
        let dir = try GPE.scratch("read")
        // 투명 PNG(로고) — 그림 전체가 투명.
        let clear = GPE.cgImage(width: 300, height: 300, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        let transparent = GPE.cgImage(width: 300, height: 300, color: CGColor(red: 1, green: 0, blue: 0, alpha: 0))
        _ = clear
        let pngURL = dir.appendingPathComponent("logo.png")
        try GPE.write(transparent, type: .png, to: pngURL)
        let working = try #require(GroupPhotoRenderer.workingImage(from: try Data(contentsOf: pngURL)))
        let pngJPEG = try #require(GroupPhotoRenderer.render(working, crop: CGRect(x: 0, y: 0, width: working.width, height: working.height)))
        let pngRep = try #require(NSBitmapImageRep(data: pngJPEG))
        #expect(pngRep.pixelsWide == 384 && pngRep.pixelsHigh == 384 && pngJPEG.count <= GroupPhotoRenderer.maxBytes)
        let corner = try #require(pngRep.colorAt(x: 380, y: 380)?.usingColorSpace(.sRGB))
        #expect(corner.redComponent > 0.95 && corner.greenComponent > 0.95 && corner.blueComponent > 0.95, "투명이 흰색으로 안 펴졌다 \(corner)")

        // EXIF 6(시계 방향 90°) — 가로 300×200 으로 저장해도 작업 그림은 세로(200×300).
        let jpegURL = dir.appendingPathComponent("phone.jpg")
        try GPE.write(GPE.cgImage(width: 300, height: 200), type: .jpeg, to: jpegURL, orientation: 6)
        let rotated = try #require(GroupPhotoRenderer.workingImage(from: try Data(contentsOf: jpegURL)))
        #expect(rotated.width == 200 && rotated.height == 300, "EXIF 방향이 안 섰다 \(rotated.width)×\(rotated.height)")
        let crop = GroupPhotoCrop(imageSize: CGSize(width: rotated.width, height: rotated.height), window: 240)
        let out = try #require(GroupPhotoRenderer.render(rotated, crop: crop.cropRect))
        #expect(NSBitmapImageRep(data: out)?.pixelsWide == 384)

        // 깨진 파일 — 스토어가 '쓸 수 없어요' 한 줄(1:1 메시지 문구를 쓰지 않는다).
        let broken = dir.appendingPathComponent("broken.jpg")
        try Data("not an image".utf8).write(to: broken)
        let host = "group-photo-edit-read"
        let store = photoStore(host)
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner")])
        await store.prepareGroupPhoto(fileURL: broken)?.value
        #expect(store.groupPhoto.notice == GroupPhotoNotice(text: GroupPhotoCopy.unreadable, isError: true))
        #expect(store.groupPhoto.draft == nil && !store.groupPhoto.preparing)
        // 멀쩡한 파일 — 덮개가 선다.
        await store.prepareGroupPhoto(fileURL: jpegURL)?.value
        let draft = try #require(store.visibleGroupPhotoDraft)
        #expect(draft.teamID == F.teamA && draft.pixelWidth == 200 && draft.pixelHeight == 300 && store.groupPhoto.notice == nil)
    }

    // MARK: - 칸 판정(7-2 #10 · #11 · #18 · #21)

    @Test("칸 판정 표 — 그룹장 · 부그룹장만 · 소마(깃발 켜짐 · 꺼짐) 같음 · 스위치 꺼짐 · 문 칸 없음 · legacy 는 칸 없음")
    func sectionGate() {
        func shows(_ role: String, admin: Bool = false, boot: AppBootstrap? = GPE.boot(), line: Int = #line) -> (photo: Bool, admin: Bool) {
            let store = photoStore("group-photo-edit-gate-\(line)-\(role)-\(admin)", boot: boot)
            defer { groupScreenStopLoops(store) }
            openSettings(store, [GPE.row(role: role, admin: admin)])
            return (store.showsSelectedGroupPhotoSection, store.showsSelectedGroupAdminSection)
        }
        #expect(shows("owner").photo && shows("deputy").photo && !shows("member").photo)
        // 소마(운영자 관리) — 사진 칸은 서고 그룹 관리 칸은 숨는다(두 판정이 따로 논다).
        #expect(shows("owner", admin: true) == (true, false))
        #expect(shows("deputy", admin: true).photo)
        // 깃발 꺼진 소마(§8-4) — 그룹 관리 칸이 그룹장에게 서도 사진 칸 판정은 같다.
        #expect(shows("owner", admin: false) == (true, true))
        #expect(shows("deputy", admin: false).photo && !shows("member", admin: false).photo)
        // ★ 스위치 꺼짐 · 칸 없음(옛 서버) · legacy — 칸 자체가 없다.
        #expect(!shows("owner", boot: GPE.boot(teamPhoto: false)).photo)
        #expect(!shows("owner", boot: GPE.boot(teamPhoto: nil)).photo)
        #expect(!shows("owner", boot: GPE.boot(mode: "legacy")).photo)
        #expect(!shows("owner", boot: nil).photo, "첫 부트 답 전(저장된 문만)인데 입구가 섰다")
        #expect(!GroupGates.legacy.teamPhoto)
    }

    @Test("★ 스위치가 꺼져 있으면 고르기 · 올리기 · 지우기 모두 요청 0건 · 오류 문구도 없다(그룹원 · legacy 도 같다)")
    func switchOffMakesNoRequests() async throws {
        let dir = try GPE.scratch("off")
        let file = dir.appendingPathComponent("p.png")
        try GPE.write(GPE.cgImage(width: 64, height: 64), type: .png, to: file)
        for (label, boot, role) in [("off", GPE.boot(teamPhoto: false), "owner"), ("none", GPE.boot(teamPhoto: nil), "owner"),
                                    ("member", GPE.boot(), "member"), ("legacy", GPE.boot(mode: "legacy"), "owner")] {
            let host = "group-photo-edit-off-\(label)"
            let store = photoStore(host, boot: boot)
            defer { groupScreenStopLoops(store) }
            openSettings(store, [GPE.row(role: role, path: GPE.pathA)])
            #expect(store.prepareGroupPhoto(fileURL: file) == nil, "\(label)")
            store.groupPhoto.draft = GPE.draft()
            #expect(store.visibleGroupPhotoDraft == nil, "\(label) — 덮개가 섰다")
            await store.commitGroupPhotoCrop(CGRect(x: 0, y: 0, width: 800, height: 800))
            await store.removeSelectedGroupPhoto()
            #expect(!store.canChangeSelectedGroupPhoto && !store.canRemoveSelectedGroupPhoto)
            #expect(GPE.photoCalls(host).filter { $0 != "team_mine" }.isEmpty, "\(label): \(GPE.photoCalls(host))")
            #expect(store.groupPhoto.notice == nil && store.groupPhoto.cropError == nil, "\(label) — 오류 문구를 보였다")
        }
    }

    @Test("안내 줄 — 정지 → 잠금 → 가림 순 첫 하나 · 가림은 경로와 상관없다 · 잠금 · 정지는 단추 끔 · 가림은 [사진 바꾸기]만")
    func guideLines() {
        func store(_ label: String, me: String = "{}", _ row: String) -> WorkTimerStore {
            let store = photoStore("group-photo-edit-guide-\(label)", boot: GPE.boot(me: me))
            openSettings(store, [row])
            return store
        }
        let locked = store("locked", GPE.row(role: "owner", path: GPE.pathA, locked: true))
        defer { groupScreenStopLoops(locked) }
        #expect(locked.groupPhotoGuideLine == GroupPhotoCopy.locked && !locked.canChangeSelectedGroupPhoto && !locked.canRemoveSelectedGroupPhoto)
        let hidden = store("hidden", GPE.row(role: "deputy", path: nil, hidden: true))
        defer { groupScreenStopLoops(hidden) }
        #expect(hidden.groupPhotoGuideLine == GroupPhotoCopy.hidden && hidden.canChangeSelectedGroupPhoto && !hidden.canRemoveSelectedGroupPhoto)
        let hiddenWithPath = store("hidden-path", GPE.row(role: "owner", path: GPE.pathA, hidden: true))
        defer { groupScreenStopLoops(hiddenWithPath) }
        #expect(hiddenWithPath.groupPhotoGuideLine == GroupPhotoCopy.hidden, "가림 판정이 경로를 본다")
        let plain = store("plain", GPE.row(role: "owner", path: nil))
        defer { groupScreenStopLoops(plain) }
        #expect(plain.groupPhotoGuideLine == nil && plain.canChangeSelectedGroupPhoto && !plain.canRemoveSelectedGroupPhoto)
        let suspended = store("suspended", me: GPE.suspendedMe, GPE.row(role: "owner", path: GPE.pathA, locked: true))
        defer { groupScreenStopLoops(suspended) }
        #expect(suspended.groupPhotoGuideLine == GroupPhotoCopy.suspended && !suspended.canChangeSelectedGroupPhoto)
        #expect(GroupPhotoCopy.suspended == "이용이 잠시 멈춘 계정이에요")
    }

    // MARK: - 올리기 흐름(7-2 #12 – #16 · #19)

    @Test("성공 — begin → 올리기 → set 순서 · 응답의 사진 네 칸만 옮긴다(안 읽은 수 3 은 그대로) · 덮개 닫힘 · '바꿨어요'")
    func uploadSuccess() async {
        let host = "group-photo-edit-ok"
        let store = photoStore(host) { call, _ in
            switch call.rpc {
            case "team_photo_begin": return GPE.begin()
            case "team_set_photo": return GPE.written(GPE.row(role: "owner", path: GPE.pathNew, mine: true, unread: 0))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner", unread: 3), GPE.row(F.teamB, "소마", role: "member")])
        store.groupPhoto.draft = GPE.draft()
        #expect(store.visibleGroupPhotoDraft != nil)
        await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
        #expect(GPE.photoCalls(host) == ["team_photo_begin", "upload", "team_set_photo"], "\(GPE.photoCalls(host))")
        let upload = GroupStoreStubProtocol.calls(host: host).first { $0.path.hasPrefix("/storage/v1/object/team-photos/") }
        #expect(upload?.path == "/storage/v1/object/team-photos/\(GPE.pathNew)" && upload?.method == "POST")
        #expect((upload?.body.utf8.count ?? 0) > 0 && (upload?.body.utf8.count ?? .max) <= GroupPhotoRenderer.maxBytes)
        let set = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_set_photo" }?.json ?? [:]
        #expect(set["p_team_id"] as? String == F.teamA && set["p_path"] as? String == GPE.pathNew)
        let row = store.myGroups.first { $0.teamId == F.teamA }
        #expect(row?.photoPath == GPE.pathNew && row?.photoMine == true)
        #expect(row?.chatUnread == 3, "응답의 chat_unread 0 이 안 읽은 수를 지웠다")
        #expect(store.groupPhoto.draft == nil && store.visibleGroupPhotoDraft == nil && !store.groupPhoto.uploading)
        #expect(store.groupPhoto.notice == GroupPhotoNotice(text: GroupPhotoCopy.changed, isError: false))
    }

    @Test("invalid_photo — expired 는 begin 부터 꼭 한 번 더(두 번째도 거절이면 덮개 안 한 줄 · 덮개 남음) · bad_file 은 다시 안 함")
    func invalidPhotoRetry() async {
        let host = "group-photo-edit-expired"
        let store = photoStore(host) { call, index in
            switch call.rpc {
            case "team_photo_begin": return GPE.begin(index == 0 ? GPE.pathNew : GPE.pathNew2)
            case "team_set_photo": return GPE.status("invalid_photo", reason: "expired")
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner")])
        store.groupPhoto.draft = GPE.draft()
        await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
        #expect(GPE.photoCalls(host) == ["team_photo_begin", "upload", "team_set_photo", "team_photo_begin", "upload", "team_set_photo"],
                "\(GPE.photoCalls(host))")
        #expect(store.groupPhoto.cropError == GroupPhotoCopy.failed && store.visibleGroupPhotoDraft != nil)

        let badHost = "group-photo-edit-badfile"
        let bad = photoStore(badHost) { call, _ in
            switch call.rpc {
            case "team_photo_begin": return GPE.begin()
            case "team_set_photo": return GPE.status("invalid_photo", reason: "bad_file")
            default: return nil
            }
        }
        defer { groupScreenStopLoops(bad) }
        openSettings(bad, [GPE.row(role: "owner")])
        bad.groupPhoto.draft = GPE.draft()
        await bad.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
        #expect(GPE.photoCalls(badHost) == ["team_photo_begin", "upload", "team_set_photo"], "\(GPE.photoCalls(badHost))")
        #expect(bad.groupPhoto.cropError == GroupPhotoCopy.failed && bad.visibleGroupPhotoDraft != nil)
    }

    @Test("올리기 409 는 이미 올라간 것 → set 으로 · 403 · 413 은 덮개 안 한 줄 · set 요청 없음")
    func storageReplies() async {
        func run(_ status: Int, line: Int = #line) async -> (calls: [String], store: WorkTimerStore) {
            let host = "group-photo-edit-storage-\(status)-\(line)"
            let store = photoStore(host) { call, _ in
                if call.path.hasPrefix("/storage/v1/object/team-photos/") {
                    return Reply(status: status, body: #"{"statusCode":"\#(status)","error":"x","message":"x"}"#)
                }
                switch call.rpc {
                case "team_photo_begin": return GPE.begin()
                case "team_set_photo": return GPE.written(GPE.row(role: "owner", path: GPE.pathNew, mine: true))
                default: return nil
                }
            }
            openSettings(store, [GPE.row(role: "owner")])
            store.groupPhoto.draft = GPE.draft()
            await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
            return (GPE.photoCalls(host), store)
        }
        let conflict = await run(409)
        defer { groupScreenStopLoops(conflict.store) }
        #expect(conflict.calls.last == "team_set_photo" && conflict.store.groupPhoto.notice?.text == GroupPhotoCopy.changed, "\(conflict.calls)")
        for status in [403, 413] {
            let result = await run(status)
            defer { groupScreenStopLoops(result.store) }
            #expect(!result.calls.contains("team_set_photo"), "\(status): \(result.calls)")
            #expect(result.store.groupPhoto.cropError == GroupPhotoCopy.failed && result.store.visibleGroupPhotoDraft != nil, "\(status)")
        }
    }

    @Test("거절 표 — 잠금 · 권한은 목록을 다시 읽고 덮개를 닫는다 · 정지 · 함수 없음 · not_enabled · unauthorized 도 닫는다 · 한도는 덮개 안 한 줄(아이폰 맞춤) · 서버가 닫았다면 이번 로그인 동안 칸 · 사진 신고가 숨는다 · 옛 그룹 문구 없음")
    func refusals() async {
        func run(_ label: String, begin: Reply?, reread: String? = nil) async -> (calls: [String], store: WorkTimerStore) {
            let host = "group-photo-edit-refuse-\(label)"
            let store = photoStore(host) { call, _ in
                switch call.rpc {
                case "team_photo_begin": return begin ?? GroupStoreStubProtocol.missing("team_photo_begin")
                case "team_mine": return reread.map { Reply(body: $0) }
                default: return nil
                }
            }
            openSettings(store, [GPE.row(role: "owner")])
            store.groupPhoto.draft = GPE.draft()
            await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
            return (GPE.photoCalls(host), store)
        }
        let locked = await run("locked", begin: GPE.status("forbidden", reason: "photo_locked"),
                               reread: F.mineJSON([GPE.row(role: "owner", locked: true)]))
        defer { groupScreenStopLoops(locked.store) }
        #expect(locked.calls == ["team_photo_begin", "team_mine"], "\(locked.calls)")
        #expect(locked.store.groupPhoto.notice == GroupPhotoNotice(text: GroupPhotoCopy.locked, isError: true))
        #expect(locked.store.groupPhoto.draft == nil && locked.store.groupPhotoGuideLine == GroupPhotoCopy.locked)

        let role = await run("role", begin: GPE.status("forbidden", reason: "role"), reread: F.mineJSON([GPE.row(role: "member")]))
        defer { groupScreenStopLoops(role.store) }
        #expect(role.calls == ["team_photo_begin", "team_mine"] && role.store.groupPhoto.notice?.text == GroupPhotoCopy.forbiddenRole)
        #expect(!role.store.showsSelectedGroupPhotoSection, "그룹원이 되었는데 칸이 남았다")

        let unknownReason = await run("forbidden-unknown", begin: GPE.status("forbidden"), reread: F.mineJSON([GPE.row(role: "owner")]))
        defer { groupScreenStopLoops(unknownReason.store) }
        #expect(unknownReason.store.groupPhoto.notice?.text == GroupPhotoCopy.forbiddenRole && unknownReason.calls.contains("team_mine"))

        // 한도(rate_limited) — 아이폰 1.0.24 처럼 덮개를 닫지 않고 덮개 안 한 줄. 사진 칸 줄 · 문은 그대로.
        let rate = await run("rate", begin: Reply(body: #"{"status":"rate_limited","retry_after_seconds":3600}"#))
        defer { groupScreenStopLoops(rate.store) }
        #expect(rate.store.groupPhoto.cropError == GroupPhotoCopy.rateLimited && rate.store.groupPhoto.notice == nil)
        #expect(rate.store.visibleGroupPhotoDraft != nil && !rate.calls.contains("upload") && !rate.store.groupPhoto.serverClosed)
        #expect(rate.store.showsSelectedGroupPhotoSection)

        // (이름, 답, 글자, 서버가 문을 닫았나) — 닫으면 칸 · 사진 신고가 숨고 칸 자리에 실패 한 줄만 남는다.
        let table: [(String, Reply?, String, Bool)] = [
            ("suspended", GPE.status("suspended"), "이용이 잠시 멈춘 계정이에요", false),
            ("missing", nil, GroupPhotoCopy.failed, true),
            ("not-enabled", GPE.status("not_enabled"), GroupPhotoCopy.failed, true),
            ("unauthorized", GPE.status("unauthorized"), GroupPhotoCopy.failed, true),
        ]
        for (label, reply, text, closes) in table {
            let result = await run(label, begin: reply)
            defer { groupScreenStopLoops(result.store) }
            let store = result.store
            #expect(store.groupPhoto.notice == GroupPhotoNotice(text: text, isError: true), "\(label): \(String(describing: store.groupPhoto.notice))")
            #expect(store.groupPhoto.draft == nil && !result.calls.contains("upload"), "\(label)")
            #expect(store.groupPhoto.serverClosed == closes && store.showsSelectedGroupPhotoSection == !closes, "\(label)")
            #expect(store.groupPhotoClosedLine == (closes ? text : nil), "\(label)")
            if closes {
                #expect(!store.groupPhotoDoorOpen && store.groupGates.teamPhoto, "\(label) — 부트 문은 그대로, 이번 로그인만 닫힘")
                #expect(!store.offersSelectedGroupPhotoReport && !store.offersGroupPhotoReport(teamID: F.teamB, photoPath: GPE.pathA))
                // 닫힌 뒤 [사진 바꾸기]를 다시 불러도 요청이 나가지 않는다.
                store.groupPhoto.draft = GPE.draft()
                await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800))
                #expect(GPE.photoCalls("group-photo-edit-refuse-\(label)") == result.calls, "\(label) — 닫힌 뒤 요청")
                // 패널을 닫으면 실패 줄이 지워지고, 로그아웃이 문을 다시 연다.
                store.closeGroupPanel()
                #expect(store.groupPhotoClosedLine == nil && store.groupPhoto.serverClosed)
                store.resetGroupState()
                #expect(!store.groupPhoto.serverClosed)
            }
        }
        // 옛 그룹 문구가 사진 흐름 어디에도 없다(값 · 소스).
        let old = [WorkTimerStore.groupUnavailableMessage, "이 그룹에서 할 수 있는 권한이 없어요", "잠시 후 다시 해 주세요"]
        for status in [RPCStatus.notEnabled, .unauthorized, .forbidden, .suspended, .rateLimited, .invalidPhoto, .invalid, RPCStatus(rawValue: "weird")] {
            for removing in [false, true] {
                let text = WorkTimerStore.groupPhotoRefusal(status, reason: nil,
                                                            failed: removing ? GroupPhotoCopy.removeFailed : GroupPhotoCopy.failed,
                                                            removing: removing).text
                #expect(!old.contains(text), "\(status.rawValue)")
            }
        }
    }

    @Test("올리는 중 로그아웃 — 상태를 쓰지 않는다 · resetGroupState 가 사진 상태를 비운다 · 패널 닫기가 덮개를 버린다")
    func generationAndReset() async {
        let host = "group-photo-edit-generation"
        let store = photoStore(host) { call, _ in
            switch call.rpc {
            case "team_photo_begin": return GPE.begin()
            case "team_set_photo": return GPE.written(GPE.row(role: "owner", path: GPE.pathNew, mine: true))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner")])
        store.groupPhoto.draft = GPE.draft()
        let task = Task { @MainActor in await store.commitGroupPhotoCrop(CGRect(x: 200, y: 0, width: 800, height: 800)) }
        for _ in 0..<50 where !store.groupPhoto.uploading { await Task.yield() }
        #expect(store.groupPhoto.uploading)
        store.resetGroupState()
        store.sessionGeneration += 1
        await task.value
        #expect(store.groupPhoto.notice == nil && store.groupPhoto.draft == nil && !store.groupPhoto.uploading)

        let other = photoStore("group-photo-edit-close")
        defer { groupScreenStopLoops(other) }
        openSettings(other, [GPE.row(role: "owner")])
        other.groupPhoto.draft = GPE.draft()
        other.groupPhoto.confirmingRemove = true
        other.closeGroupPanel()
        #expect(other.groupPhoto.draft == nil && !other.groupPhoto.confirmingRemove)
        other.groupPhoto.notice = GroupPhotoNotice(text: "x", isError: true)
        other.resetGroupState()
        #expect(other.groupPhoto.notice == nil)
        // 그룹을 바꾸면 덮개가 저절로 사라진다(판정이 지킨다).
        openSettings(other, [GPE.row(role: "owner"), GPE.row(F.teamB, "소마", role: "owner")])
        other.groupPhoto.draft = GPE.draft(teamID: F.teamA)
        other.currentTeamID = F.teamB
        #expect(other.visibleGroupPhotoDraft == nil)
    }

    // MARK: - 지우기(7-2 #17 · #17-1)

    @Test("지우기 — 확인 줄 → '지우는 중' → team_remove_photo → 사진 없음 · '지웠어요' · 실패는 '지우지 못했어요'(올리기 문구 없음)")
    func remove() async {
        let host = "group-photo-edit-remove"
        let store = photoStore(host) { call, _ in
            call.rpc == "team_remove_photo" ? GPE.written(GPE.row(role: "owner", path: nil)) : nil
        }
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner", path: GPE.pathA, unread: 2)])
        #expect(store.canRemoveSelectedGroupPhoto)
        store.groupPhoto.confirmingRemove = true
        store.groupPhoto.removing = true
        #expect(store.groupPhotoProgressLine == GroupPhotoCopy.removing)
        store.groupPhoto.removing = false
        await store.removeSelectedGroupPhoto()
        #expect(GPE.photoCalls(host) == ["team_remove_photo"])
        #expect(GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_remove_photo" }?.json["p_team_id"] as? String == F.teamA)
        #expect(store.selectedGroup?.photoPath == nil && store.selectedGroup?.chatUnread == 2)
        #expect(store.groupPhoto.notice == GroupPhotoNotice(text: GroupPhotoCopy.removed, isError: false) && !store.groupPhoto.confirmingRemove)

        // 넷째 칸 = 서버가 문을 닫았나(아이폰 1.0.24 지우기: not_enabled · 함수 없음만 입구를 숨긴다).
        let table: [(String, Reply?, String, Bool)] = [
            ("missing", nil, GroupPhotoCopy.removeFailed, true),
            ("not-enabled", GPE.status("not_enabled"), GroupPhotoCopy.removeFailed, true),
            ("unauthorized", GPE.status("unauthorized"), GroupPhotoCopy.removeFailed, false),
            ("invalid", GPE.status("invalid"), GroupPhotoCopy.removeFailed, false),
            ("weird", GPE.status("weird"), GroupPhotoCopy.removeFailed, false),
            ("network", Reply(status: 500, body: "oops"), GroupPhotoCopy.removeFailed, false),
            ("locked", GPE.status("forbidden", reason: "photo_locked"), GroupPhotoCopy.locked, false),
            ("role", GPE.status("forbidden", reason: "role"), GroupPhotoCopy.forbiddenRole, false),
            ("suspended", GPE.status("suspended"), "이용이 잠시 멈춘 계정이에요", false),
        ]
        for (label, reply, text, closes) in table {
            let failHost = "group-photo-edit-remove-\(label)"
            let failing = photoStore(failHost) { call, _ in
                call.rpc == "team_remove_photo" ? (reply ?? GroupStoreStubProtocol.missing("team_remove_photo")) : nil
            }
            defer { groupScreenStopLoops(failing) }
            openSettings(failing, [GPE.row(role: "owner", path: GPE.pathA)])
            await failing.removeSelectedGroupPhoto()
            #expect(failing.groupPhoto.notice == GroupPhotoNotice(text: text, isError: true), "\(label): \(String(describing: failing.groupPhoto.notice))")
            #expect(failing.groupPhoto.notice?.text != GroupPhotoCopy.failed, "\(label) — 지우기에 '올리지 못했어요'")
            #expect(failing.groupPhoto.serverClosed == closes, "\(label)")
            #expect(failing.groupPhotoClosedLine == (closes ? text : nil), "\(label)")
        }
    }

    // MARK: - 신고(7-2 #20 · #20-1)

    @Test("우클릭 [그룹 사진] — 남의 그룹 · 사진 보임만(이름 가린 줄 포함) · 내 그룹 · 사진 없음 · 꼴 틀림 · 문 꺼짐 · 입구 닫힘은 없음 · team_photo 로 보낸다")
    func rowPhotoReport() async {
        let host = "group-photo-edit-report-row"
        let store = photoStore(host) { call, _ in
            call.rpc == "report_target" ? Reply(body: #"{"status":"ok","report_id":"r1"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "member", path: GPE.pathA)])
        store.groupReport.noticeSeconds = 60
        #expect(store.offersGroupPhotoReport(teamID: F.teamC, photoPath: GPE.pathA))
        #expect(!store.offersGroupPhotoReport(teamID: F.teamA, photoPath: GPE.pathA), "내 그룹 줄에 사진 신고가 섰다")
        #expect(!store.offersGroupPhotoReport(teamID: F.teamC, photoPath: nil))
        #expect(!store.offersGroupPhotoReport(teamID: F.teamC, photoPath: GPE.badPath))
        #expect(!store.offersGroupPhotoReport(teamID: "", photoPath: GPE.pathA))
        await store.sendGroupReport(.groupPhoto(teamID: F.teamC), reason: .inappropriate)?.value
        let body = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "team_photo" && body["p_team_id"] as? String == F.teamC && body["p_target_user"] == nil)
        #expect(GroupReportTarget.groupPhoto(teamID: F.teamC).kind == .teamPhoto)

        let off = photoStore("group-photo-edit-report-row-off", boot: GPE.boot(teamPhoto: false))
        defer { groupScreenStopLoops(off) }
        openSettings(off, [GPE.row(role: "member")])
        #expect(!off.offersGroupPhotoReport(teamID: F.teamC, photoPath: GPE.pathA) && off.offersGroupNameReport(teamID: F.teamC))
        let legacy = photoStore("group-photo-edit-report-row-legacy", boot: nil)
        defer { groupScreenStopLoops(legacy) }
        #expect(!legacy.offersGroupPhotoReport(teamID: F.teamC, photoPath: GPE.pathA))
        store.groupReport.reportUnavailable = true
        #expect(!store.offersGroupPhotoReport(teamID: F.teamC, photoPath: GPE.pathA))
    }

    @Test("설정 [이 그룹 신고] — 그룹원 · 부그룹장 · 소마 누구나 · 그룹장은 이름 빼고 사진도 못 고르면 줄 숨김 · 팝업 줄 표 · 이름/사진 종류")
    func settingsReport() async {
        func store(_ label: String, role: String, admin: Bool = false, path: String? = GPE.pathA, mine: Bool = false,
                   hidden: Bool = false, boot: AppBootstrap = GPE.boot()) -> WorkTimerStore {
            let store = photoStore("group-photo-edit-report-set-\(label)", boot: boot) { call, _ in
                call.rpc == "report_target" ? Reply(body: #"{"status":"ok","report_id":"r1"}"#) : nil
            }
            openSettings(store, [GPE.row(role: role, admin: admin, path: path, hidden: hidden, mine: mine)])
            return store
        }
        let member = store("member", role: "member")
        defer { groupScreenStopLoops(member) }
        #expect(member.offersSelectedGroupReport && member.offersSelectedGroupNameReport && member.offersSelectedGroupPhotoReport)
        let deputySoma = store("deputy-soma", role: "deputy", admin: true, path: nil)
        defer { groupScreenStopLoops(deputySoma) }
        #expect(deputySoma.offersSelectedGroupReport && !deputySoma.offersSelectedGroupPhotoReport)
        // 그룹장 — 남이 올린 사진이 보이면 [그룹 사진]만, 아니면 줄이 없다(§8-7-3).
        let ownerTheirs = store("owner-theirs", role: "owner", admin: true)
        defer { groupScreenStopLoops(ownerTheirs) }
        #expect(ownerTheirs.offersSelectedGroupReport && !ownerTheirs.offersSelectedGroupNameReport && ownerTheirs.offersSelectedGroupPhotoReport)
        for (label, path, mine, hidden) in [("owner-mine", GPE.pathA, true, false), ("owner-none", nil, false, false),
                                             ("owner-hidden", nil, false, true), ("owner-bad", GPE.badPath, false, false)] {
            let owner = store(label, role: "owner", path: path, mine: mine, hidden: hidden)
            defer { groupScreenStopLoops(owner) }
            #expect(!owner.offersSelectedGroupReport, "\(label) — 고를 것이 없는 그룹장에게 줄이 섰다")
        }
        // 사진 문 꺼짐 — 그룹원은 이름만(줄은 선다 — §8-7-2), 그룹장은 줄 없음.
        let memberOff = store("member-off", role: "member", boot: GPE.boot(teamPhoto: false))
        defer { groupScreenStopLoops(memberOff) }
        #expect(memberOff.offersSelectedGroupReport && !memberOff.offersSelectedGroupPhotoReport)
        let ownerOff = store("owner-off", role: "owner", boot: GPE.boot(teamPhoto: false))
        defer { groupScreenStopLoops(ownerOff) }
        #expect(!ownerOff.offersSelectedGroupReport)
        let memberMine = store("member-mine", role: "member", mine: true)
        defer { groupScreenStopLoops(memberMine) }
        #expect(memberMine.offersSelectedGroupReport && !memberMine.offersSelectedGroupPhotoReport)
        member.groupReport.reportUnavailable = true
        #expect(!member.offersSelectedGroupReport)
        member.groupReport.reportUnavailable = false

        // 팝업 줄 표(순수) — 두 칸 / 사유 넷 바로(= 이름) / 사진 한 칸 / 없음.
        let reasons = ContentReportReason.allCases
        #expect(GroupReportPickPopup.rows(name: true, photo: true) == [
            .init(title: GroupPhotoCopy.reportNameItem, choices: reasons.map { .name($0) }),
            .init(title: GroupPhotoCopy.reportPhotoItem, choices: reasons.map { .photo($0) }),
        ])
        #expect(GroupReportPickPopup.rows(name: true, photo: false) == [.init(title: nil, choices: reasons.map { .name($0) })])
        #expect(GroupReportPickPopup.rows(name: false, photo: true) == [.init(title: GroupPhotoCopy.reportPhotoItem, choices: reasons.map { .photo($0) })])
        #expect(GroupReportPickPopup.rows(name: false, photo: false).isEmpty)
        member.groupReport.noticeSeconds = 60
        await member.sendGroupReport(.groupName(teamID: F.teamA), reason: .spam)?.value
        var body = GroupStoreStubProtocol.calls(host: "group-photo-edit-report-set-member").last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "team_name" && body["p_team_id"] as? String == F.teamA)
        await member.sendGroupReport(.groupPhoto(teamID: F.teamA), reason: .spam)?.value
        body = GroupStoreStubProtocol.calls(host: "group-photo-edit-report-set-member").last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "team_photo" && body["p_team_id"] as? String == F.teamA)
    }

    // MARK: - 글자 · 작은 칩(7-2 #21-1 · #21-2)

    @Test("문구 값 — CONTRACT §8-2 ③ · §8-3 ① ② ⑨ 와 한 글자도 다르지 않다(짧은 글자는 바이너리로 못 잰다)")
    func copyValues() {
        #expect(GroupPhotoCopy.changed == "그룹 사진을 바꿨어요")
        #expect(GroupPhotoCopy.removed == "그룹 사진을 지웠어요")
        #expect(GroupPhotoCopy.removeConfirm == "그룹 사진을 지울까요? 첫 글자 표지로 돌아가요")
        #expect(GroupPhotoCopy.removeButton == "지우기")
        #expect(GroupPhotoCopy.uploading == "사진을 올리는 중…")
        #expect(GroupPhotoCopy.removing == "사진을 지우는 중…")
        #expect(GroupPhotoCopy.unreadable == "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요")
        #expect(GroupPhotoCopy.forbiddenRole == "그룹장·부그룹장만 바꿀 수 있어요")
        #expect(GroupPhotoCopy.locked == "운영자가 그룹 사진 바꾸기를 잠갔어요")
        #expect(GroupPhotoCopy.hidden == "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요")
        #expect(GroupPhotoCopy.rateLimited == "오늘은 그룹 사진을 더 바꿀 수 없어요")
        #expect(GroupPhotoCopy.failed == "올리지 못했어요. 다시 시도해 주세요")
        #expect(GroupPhotoCopy.removeFailed == "지우지 못했어요. 다시 시도해 주세요")
        #expect(GroupPhotoCopy.cropGuide == "끌어서 옮기고, 핀치·휠·밀대로 크기를 맞춰요")
        #expect(GroupPhotoCopy.pickerMessage == "그룹 사진으로 쓸 사진을 고르세요")
        #expect(GroupPhotoCopy.reportPickTitle == "무엇을 신고할까요?")
        #expect(GroupPhotoCopy.reportNameItem == "그룹 이름 신고" && GroupPhotoCopy.reportPhotoItem == "그룹 사진 신고")
        #expect(GroupReportCopy.groupRowAction == "이 그룹 신고")
        #expect(MessagePhotoText.preparing == "사진을 준비하는 중…" && GroupPhotoCopy.sliderLabel == "크기")
        // 덮개 보이스오버 동작 — 아이폰 1.0.24 자르기 화면과 같은 이름(12-07 맞춤).
        #expect(GroupPhotoCopy.fillAction == "꽉 채우기" && GroupPhotoCopy.fitAction == "전체 보이기")
    }

    @Test("작은 칩 · 머리(6-10) — 프로필 '같이 있는 그룹' 사진 주소가 이름과 길이 · 순서가 같다 · 확성기 칩 · 지난 확성기 머리는 team_mine 의 사진")
    func smallChipsCarryPhotos() throws {
        let sources = try GPE.sources()
        let composer = try #require(sources["CheckMegaphoneComposer.swift"])
        #expect(composer.contains("GroupPhotoBadge(name: group.name ?? \"그룹\", url: GroupPhoto.url(path: group.photoPath), size: 12, decorative: true)"))
        let feed = try #require(sources["CheckMegaphoneFeedPanel.swift"])
        #expect(feed.contains("url: GroupPhoto.url(path: store.megaphoneSelectedGroup?.photoPath), size: 16, decorative: true)"))
        #expect(feed.contains("if store.megaphoneUsesGroups { GroupPhotoBadge("), "지난 확성기 머리 표지가 legacy 에도 선다")
        let profileStore = try #require(sources["WorkTimerStorePersonProfile.swift"])
        #expect(profileStore.contains("sharedGroupNames: sharedNames, sharedGroupPhotoURLs: sharedRows.map(\\.photo)"))
        #expect(profileStore.contains("return (name, GroupPhoto.url(path: group.photoPath))"))
        let card = try #require(sources["CheckPersonProfileCard.swift"])
        #expect(card.contains("PersonProfileSharedGroups(names: card.sharedGroupNames, photoURLs: card.sharedGroupPhotoURLs)"))
        #expect(card.contains("chip(PersonProfileCopy.moreGroups(names.count - shown), badge: nil)"), "+N 칩에 표지가 섰다")
    }

    // MARK: - 소스 계약(7-3)

    @Test("소스 계약 — 열기 창 한 벌 · 덮개에 메뉴/고르기/글자 칸 없음 · 휠 모니터는 교체 설치 · 주인 없으면 흘려보냄 · 사진 판정은 소마를 안 본다")
    func sourceContracts() throws {
        let sources = try GPE.sources()
        let editor = try #require(sources["CheckGroupPhotoEditor.swift"])
        let store = try #require(sources["WorkTimerStoreGroupPhoto.swift"])
        // 22 — 새 열기 창 없음.
        #expect(!editor.contains("NSOpenPanel(") && !store.contains("NSOpenPanel("))
        #expect(store.contains("MessagePhotoPanels.pickFile(message: GroupPhotoCopy.pickerMessage)"))
        #expect(!store.contains("NSApp.activate") && !editor.contains("NSApp.activate") && !editor.contains("NSWindow("))
        // 23 — ImageRenderer 가 못 그리는 것 없음.
        for banned in ["Menu(", "Picker(", "TextField("] { #expect(!editor.contains(banned), "\(banned)") }
        // 24 — 교체 설치 · 주인이 없으면 그대로 돌려준다.
        let install = try #require(V0325TooltipTests.between(editor, "func install(onAction:", "func remove()"))
        #expect(install.range(of: "remove()")!.lowerBound < install.range(of: "addLocalMonitorForEvents")!.lowerBound)
        #expect(install.contains("guard let self else { return event }"))
        #expect(editor.contains("event.window === window") && !editor.contains("isKeyWindow"))
        // 26 — 사진 칸 판정 · 사진 새 파일은 소마 표시를 보지 않는다.
        let gate = try #require(V0325TooltipTests.between(store, "var showsSelectedGroupPhotoSection: Bool {", "}"))
        #expect(gate.contains("canEditGroupPhoto") && !gate.contains("adminManaged") && !gate.contains("showsSelectedGroupAdminSection"))
        for file in ["CheckGroupPhotoBadge.swift", "CheckGroupPhotoEditor.swift", "WorkTimerStoreGroupPhoto.swift"] {
            let text = try #require(sources[file])
            for word in ["adminManaged", "somaTeamId", "soma_team_id", "isSoma"] { #expect(!text.contains(word), "\(file): \(word)") }
        }
        // 26-1 — 두 칸 꼴 하나만 · 옛 초안 글자 없음.
        let screens = try #require(sources["CheckGroupScreens.swift"])
        let contextMenu = try #require(V0325TooltipTests.between(screens, "struct GroupReportContextMenu", "enum GroupReportPickPopup"))
        #expect(contextMenu.contains("GroupPhotoCopy.reportNameItem") && contextMenu.contains("GroupPhotoCopy.reportPhotoItem"))
        #expect(!contextMenu.contains("Section("))
        #expect(!sources.values.contains { $0.contains("groupPhotoAction") })
        // 26-3 — 사진 신고는 이름 신고와 따로 · 남의 그룹 줄에만 · 이름 가린 줄은 이름 신고 없음.
        let reports = try #require(sources["WorkTimerStoreGroupReports.swift"])
        let photoReport = try #require(V0325TooltipTests.between(reports, "func offersGroupPhotoReport(", "var offersSelectedGroupNameReport"))
        #expect(!photoReport.contains("offersGroupNameReport") && photoReport.contains("isMyLeagueRow"))
        let menu = try #require(sources["CheckMenuView.swift"])
        #expect(menu.contains("onReport: !entry.name.isEmpty && offersNameReport(entry.id)"))
        #expect(screens.contains("onReport: item.name != nil && store.offersGroupNameReport(teamID: item.teamId)"))
        // 26-4 — [이 그룹 신고]는 나가기 칸 뒤 · AppKit 팝업 · 시험 실행에서 안 띄움.
        let settings = try #require(V0325TooltipTests.between(screens, "private struct GroupSettingsContent", "private var mySettings"))
        #expect(settings.range(of: "leaveSection")!.lowerBound < settings.range(of: "offersSelectedGroupReport")!.lowerBound)
        #expect(settings.range(of: "showsSelectedGroupPhotoSection")!.lowerBound < settings.range(of: "mySettings")!.lowerBound,
                "사진 칸이 맨 위가 아니다")
        let popup = try #require(V0325TooltipTests.between(screens, "enum GroupReportPickPopup", "struct GroupReportToast"))
        #expect(!popup.replacingOccurrences(of: "NSMenu(", with: "").contains("Menu(") && popup.contains("NSMenu()") && popup.contains("guard !CheckPanelVisibility.isRunningTests else { return }"))
        // 12-07 아이폰 맞춤 — 사진 칸 · 사진 신고 두 갈래가 같은 문(`groupPhotoDoorOpen`) 하나를 본다(서버가 닫으면 함께 숨는다).
        #expect(gate.contains("groupPhotoDoorOpen") && !gate.contains("groupGates.teamPhoto"))
        let selectedPhotoReport = try #require(V0325TooltipTests.between(reports, "var offersSelectedGroupPhotoReport: Bool {", "}"))
        #expect(photoReport.contains("groupPhotoDoorOpen") && selectedPhotoReport.contains("groupPhotoDoorOpen"))
        #expect(!reports.contains("groupGates.teamPhoto"))
        // 덮개 판의 보이스오버 동작 둘.
        #expect(editor.contains(".accessibilityAction(named: GroupPhotoCopy.fillAction)")
                && editor.contains(".accessibilityAction(named: GroupPhotoCopy.fitAction)"))
        // 엔타이틀먼트는 그대로(읽기 전용 사용자 선택 파일로 충분 — 6-9) — V0351MASPackagingTests 가 키 집합을 못 박는다.
    }

    // MARK: - 렌더(7-4)

    @Test("설정 칸 그림 — 사진 있음(두 단추) · 사진 없음 · 잠금 · 가림 · 지우는 중 · 지우기 실패 · 소마 그룹장/부그룹장 · 스위치 꺼짐은 칸 없음")
    func settingsRenders() throws {
        let photoURL = try #require(GroupPhoto.url(path: GPE.pathA))
        AvatarImageCache.shared.insert(Self.solid(.systemTeal), for: photoURL)
        func shot(_ label: String, boot: AppBootstrap = GPE.boot(), _ row: String, _ tweak: (WorkTimerStore) -> Void = { _ in })
            throws -> (rep: NSBitmapImageRep, store: WorkTimerStore) {
            let store = photoStore("group-photo-edit-render-\(label)", boot: boot)
            openSettings(store, [row])
            tweak(store)
            let rep = try #require(CheckRenderSettle.bitmap(Self.panel(store).fixedSize(), scale: 2))
            try Self.save(rep, "settings-\(label)")
            return (rep, store)
        }
        let owner = try shot("owner-photo", GPE.row(role: "owner", path: GPE.pathA))
        defer { groupScreenStopLoops(owner.store) }
        let deputy = try shot("deputy-none", GPE.row(role: "deputy"))
        defer { groupScreenStopLoops(deputy.store) }
        let off = try shot("owner-switch-off", boot: GPE.boot(teamPhoto: false), GPE.row(role: "owner", path: GPE.pathA))
        defer { groupScreenStopLoops(off.store) }
        #expect(off.rep.pixelsHigh < owner.rep.pixelsHigh, "스위치가 꺼졌는데 사진 칸이 섰다")
        // 서버가 이번 로그인에 문을 닫음(not_enabled · 함수 없음 — 아이폰 맞춤): 칸은 숨고 실패 한 줄만.
        let closed = try shot("owner-server-closed", GPE.row(role: "owner", path: GPE.pathA)) {
            $0.groupPhoto.serverClosed = true
            $0.groupPhoto.notice = GroupPhotoNotice(text: GroupPhotoCopy.failed, isError: true)
        }
        defer { groupScreenStopLoops(closed.store) }
        #expect(!closed.store.showsSelectedGroupPhotoSection && closed.store.groupPhotoClosedLine == GroupPhotoCopy.failed)
        #expect(off.rep.pixelsHigh < closed.rep.pixelsHigh && closed.rep.pixelsHigh < owner.rep.pixelsHigh,
                "닫힌 칸 자리: off \(off.rep.pixelsHigh) · closed \(closed.rep.pixelsHigh) · owner \(owner.rep.pixelsHigh)")
        for (label, row, tweak) in [
            ("locked", GPE.row(role: "owner", path: GPE.pathA, locked: true), { (_: WorkTimerStore) in }),
            ("hidden", GPE.row(role: "owner", path: nil, hidden: true), { _ in }),
            ("removing", GPE.row(role: "owner", path: GPE.pathA), { $0.groupPhoto.removing = true }),
            ("remove-failed", GPE.row(role: "owner", path: GPE.pathA), {
                $0.groupPhoto.notice = GroupPhotoNotice(text: GroupPhotoCopy.removeFailed, isError: true)
            }),
            ("remove-confirm", GPE.row(role: "owner", path: GPE.pathA), { $0.groupPhoto.confirmingRemove = true }),
            ("soma-owner", GPE.row(F.teamA, "소마", role: "owner", admin: true, path: GPE.pathA), { _ in }),
            ("soma-deputy", GPE.row(F.teamA, "소마", role: "deputy", admin: true, path: GPE.pathA), { _ in }),
            ("soma-flag-off-owner", GPE.row(F.teamA, "소마", role: "owner", admin: false, path: GPE.pathA), { _ in }),
            ("member", GPE.row(role: "member", path: GPE.pathA), { _ in }),
        ] as [(String, String, (WorkTimerStore) -> Void)] {
            let result = try shot(label, row, tweak)
            defer { groupScreenStopLoops(result.store) }
            #expect(result.rep.pixelsHigh > 0, "\(label)")
        }
    }

    @Test("덮개 그림 — 창 밖(왼쪽 · 오른쪽)이 창 안보다 어둡다 · 뚫린 자리가 창과 겹친다 · 흰 안내선 · 덮개를 띄워도 패널 높이는 같다")
    func cropOverlayRenders() throws {
        let store = photoStore("group-photo-edit-render-crop")
        defer { groupScreenStopLoops(store) }
        openSettings(store, [GPE.row(role: "owner")])
        let without = try #require(CheckRenderSettle.bitmap(Self.panel(store, clip: true).fixedSize(), scale: 2))
        // 고른 그림 — 가로로 긴 빨강(왼쪽 위 1/4 파랑).
        store.groupPhoto.draft = GPE.draft(width: 1200, height: 600)
        let with = try #require(CheckRenderSettle.bitmap(Self.panel(store, clip: true).fixedSize(), scale: 2))
        try Self.save(with, "crop-overlay")
        // 한도(rate_limited)는 덮개 안 한 줄로 남는다(아이폰 맞춤) — 긴 글자가 [취소] [완료] 옆에 서는지 그림으로 남긴다.
        store.groupPhoto.cropError = GroupPhotoCopy.rateLimited
        let limited = try #require(CheckRenderSettle.bitmap(Self.panel(store, clip: true).fixedSize(), scale: 2))
        try Self.save(limited, "crop-rate-limited")
        #expect(limited.pixelsHigh == without.pixelsHigh, "한도 줄이 패널 높이를 바꿨다")
        store.groupPhoto.cropError = nil
        #expect(with.pixelsHigh == without.pixelsHigh && with.pixelsWide == without.pixelsWide, "덮개가 패널 높이를 바꿨다")

        // 덮개만 따로(크기를 정해) — 창 가운데는 그림 그대로(밝은 빨강), 창 밖 그림은 어둡게.
        let size = CGSize(width: 292, height: 380)
        let overlay = GroupPhotoCropOverlay(store: store, draft: try #require(store.visibleGroupPhotoDraft))
            .frame(width: size.width, height: size.height)
            .background(CheckTheme.background)
        let rep = try #require(CheckRenderSettle.bitmap(overlay, scale: 2))
        let side = GroupPhotoCropLayout.side(height: size.height)
        let boardTop = (GroupPhotoCropLayout.headerHeight + 8) * 2
        let boardHeight = GroupPhotoCropLayout.boardHeight(height: size.height) * 2
        let centerY = Int(boardTop + boardHeight / 2)
        let centerX = Int(size.width)          // 가운데(2배 그림)
        let inside = try #require(rep.colorAt(x: centerX + 20, y: centerY + 20)?.usingColorSpace(.sRGB))
        let outsideX = Int(size.width - side) - 12   // 창 왼쪽 밖(그림은 창보다 넓다 — 꽉 채우기)
        let outside = try #require(rep.colorAt(x: outsideX, y: centerY + 20)?.usingColorSpace(.sRGB))
        #expect(inside.redComponent > 0.8, "창 안이 그림이 아니다 \(inside)")
        #expect(outside.redComponent < inside.redComponent - 0.25, "창 왼쪽 밖이 어둡지 않다 in \(inside) out \(outside)")
        // 오른쪽 밖도 — 12-07 첫 렌더에서 어둡게 층이 왼쪽으로 94pt 밀려 오른쪽 밖이 밝게 남았다(판보다 큰 그림이 ZStack 을 키움).
        let rightOutside = try #require(rep.colorAt(x: Int(size.width + side) + 12, y: centerY + 20)?.usingColorSpace(.sRGB))
        #expect(rightOutside.redComponent < inside.redComponent - 0.25, "창 오른쪽 밖이 어둡지 않다 in \(inside) out \(rightOutside)")
        // 창 안 왼쪽 끝 · 오른쪽 끝(모서리 둥근 곳 피해 가운데 높이)도 밝다 — 뚫린 자리가 창과 겹친다.
        for x in [Int(size.width - side) + 8, Int(size.width + side) - 8] {
            let edge = try #require(rep.colorAt(x: x, y: centerY + 20)?.usingColorSpace(.sRGB))
            #expect(edge.redComponent > 0.8, "창 안 끝(x \(x))이 어둡다 \(edge)")
        }
        var whiteGuide = 0
        let guideX = Int(size.width)
        for y in stride(from: Int(boardTop), to: Int(boardTop + boardHeight), by: 1) {
            if let c = rep.colorAt(x: guideX, y: y)?.usingColorSpace(.sRGB), c.redComponent > 0.85, c.greenComponent > 0.85, c.blueComponent > 0.85 {
                whiteGuide += 1
            }
        }
        #expect(whiteGuide > 0, "흰 안내선이 없다")
        try Self.save(rep, "crop-overlay-alone")
    }

    // MARK: - 렌더 도구

    private static func panel(_ store: WorkTimerStore, clip: Bool = false) -> some View {
        GroupPanel(store: store, clipsOverflowInsteadOfScroll: clip, showsFullContentForPreview: !clip, onBack: {})
            .environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
            .appUserAvatarCharacters(from: store)
    }

    private static func solid(_ color: NSColor, side: Int = 96) -> NSImage {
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

    /// CHECK_GROUP_PHOTO_RENDER_DIR 가 있으면 그림을 남긴다(대표에게 보일 그림 — 창은 띄우지 않는다).
    private static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_PHOTO_RENDER_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("edit-\(name).png"))
    }
}

private extension CGFloat {
    func isNearly(_ other: CGFloat, _ tolerance: CGFloat = 1e-9) -> Bool { abs(self - other) <= tolerance }
}
