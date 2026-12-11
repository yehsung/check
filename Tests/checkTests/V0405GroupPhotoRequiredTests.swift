import AppKit
import CheckRenderTestSupport
@testable import CheckCore
import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import check

// 그룹 만들 때 사진 필수 — 맥 0.4.5(결재 #d_m5z8s2VhxRtW "맥은 지금 만드는 0.4.5에 넣기" · #d_rHCheXp7xG1x 아잉이 표지).
// 인계 `.claude/group-photo-required-1211/HANDOFF-common.md` §6 시험 ①~⑦ · §7 + `HANDOFF-mac-045.md` ⑤ 렌더.
// 스텁은 `GroupStoreStubProtocol`(호스트별), 픽스처는 `GroupScreensFixture`. 렌더는 운영 주소의 그림을 받지 않는다.
// 그림은 CHECK_GROUP_PHOTO_REQUIRED_RENDER_DIR 가 있을 때만 남긴다(창은 띄우지 않는다 — 맥 팝오버는 어두운 판 하나).
//
// 골라 돌리는 필터:
//   --filter 'V0405GroupPhotoRequired|GroupPhotoEditTests|GroupPhotoSourceContractTests|GroupPhotoRenderTests|GroupScreensTests|v0405VersionAndChangelog'

private typealias F = GroupScreensFixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum GPR {
    static let pathA = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    static let pathNew = "7c9e6679-7425-40de-944b-e07fc1f90ae7.jpg"

    static func boot(teamPhoto: Bool? = true, mode: String = "group") -> AppBootstrap {
        let photo = teamPhoto.map { #","team_photo":\#($0)"# } ?? ""
        return F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":true\#(photo)},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func row(_ id: String = F.teamA, _ name: String = "새벽 커피단", role: String, path: String? = nil, hidden: Bool = false,
                    locked: Bool = false, count: Int = 5, code: String? = nil) -> String {
        let base = F.row(id, name, role: role, count: count, code: code)
        let pathJSON = path.map { "\"\($0)\"" } ?? "null"
        return String(base.dropLast()) + #","photo_path":\#(pathJSON),"photo_hidden":\#(hidden),"photo_locked":\#(locked),"photo_mine":false}"#
    }

    static func begin(_ path: String = pathNew) -> Reply {
        Reply(body: #"{"status":"ok","path":"\#(path)","expires_at":"2026-12-11T09:00:00+00:00"}"#)
    }

    static func written(_ row: String) -> Reply { Reply(body: #"{"status":"ok","team":\#(row)}"#) }
    static func status(_ status: String, reason: String? = nil) -> Reply {
        Reply(body: #"{"status":"\#(status)"\#(reason.map { #","reason":"\#($0)""# } ?? "")}"#)
    }
    static func decodeRow(_ row: String) -> GroupSummary { F.decode(GroupSummary.self, row) }
    static let created = Reply(body: #"{"status":"ok","team_id":"\#(F.teamA)","invite_code":"NEW12345"}"#)

    /// 만들기 · 사진 쪽 요청만(순서 그대로).
    static func calls(_ host: String) -> [String] {
        GroupStoreStubProtocol.calls(host: host).compactMap { call in
            if call.path.hasPrefix("/storage/v1/object/team-photos/") { return "upload" }
            return ["team_create", "team_photo_begin", "team_set_photo", "team_remove_photo"].contains(call.rpc) ? call.rpc : nil
        }
    }

    /// 하늘 → 노을 → 산(미리보기 · 렌더용 그림). 왼쪽 위가 파랑이라 자르기가 드러난다.
    static func landscape(width: Int = 1200, height: Int = 800) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [CGColor(red: 0.98, green: 0.72, blue: 0.48, alpha: 1), CGColor(red: 0.36, green: 0.42, blue: 0.82, alpha: 1)] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        context.setFillColor(CGColor(red: 0.30, green: 0.24, blue: 0.45, alpha: 1))
        context.move(to: CGPoint(x: 0, y: 0))
        context.addLine(to: CGPoint(x: 0, y: height / 3))
        context.addLine(to: CGPoint(x: width / 3, y: height / 2))
        context.addLine(to: CGPoint(x: width * 2 / 3, y: height / 4))
        context.addLine(to: CGPoint(x: width, y: height / 2))
        context.addLine(to: CGPoint(x: width, y: 0))
        context.fillPath()
        context.setFillColor(CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 1))
        context.fillEllipse(in: CGRect(x: width * 2 / 3, y: height * 2 / 3, width: height / 8, height: height / 8))
        return context.makeImage()!
    }

    static func createDraft() -> GroupPhotoDraft {
        GroupPhotoDraft(id: UUID(), teamID: GroupPhotoDraft.createTeamID, image: MessagePhotoImageBox(landscape()))
    }

    /// 자르기 [완료]가 만드는 것과 같은 사진 한 장(384 JPEG + 미리보기).
    static func picked() -> GroupCreatePhoto {
        let jpeg = GroupPhotoRenderer.render(landscape(), crop: CGRect(x: 200, y: 0, width: 800, height: 800))!
        return GroupCreatePhoto(id: UUID(), jpeg: jpeg, preview: MessagePhotoImageBox(WorkTimerStore.groupPhotoPreview(jpeg)!))
    }

    static func solid(_ color: NSColor, side: Int = 96) -> NSImage {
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

    static func sameBitmap(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return false }
        return a.tiffRepresentation == b.tiffRepresentation
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_PHOTO_REQUIRED_RENDER_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("\(name).png"))
    }
}

/// 만든 직후(실패 갈래)와 [다시 올리기](성공) 사이를 가르는 깃발(스텁 손잡이는 아무 스레드에서 불린다).
private final class GPRPhase: @unchecked Sendable {
    private let lock = NSLock()
    private var retrying = false
    var isRetrying: Bool { lock.withLock { retrying } }
    func startRetry() { lock.withLock { retrying = true } }
}

@MainActor private func gprStore(_ host: String, boot: AppBootstrap? = GPR.boot(), function: String = #function,
                                  handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: boot, function: function, handler: handler)
    store.groupPhoto.prepareToken = 0
    return store
}

/// 그룹 없는 사람이 만들기 칸을 연다.
@MainActor private func openCreate(_ store: WorkTimerStore, rows: [String] = []) {
    groupScreenSeed(store, mine: F.mineJSON(rows))
    store.openGroupPanel(.hub(.create))
}

/// 만든 뒤 서버 — team_create · team_mine(새 그룹 · 그룹장) · 현황 · 사진 begin/set 은 `photo` 가 정한다.
private func createdServer(photo: @escaping @Sendable (_ call: GroupStoreStubProtocol.Call) -> Reply?) -> GroupStoreStubProtocol.Handler {
    { call, _ in
        switch call.rpc {
        case "team_create": return GPR.created
        case "team_mine": return Reply(body: F.mineJSON([GPR.row(role: "owner", code: "NEW12345")]))
        case "team_status_board":
            return Reply(body: F.boardJSON(F.teamA, name: "새벽 커피단", goal: 40, myRole: "owner", now: Date(), members: [
                F.boardMember(F.me, "예성", role: "owner"),
            ]))
        default:
            if call.path.hasPrefix("/storage/v1/object/team-photos/") || call.rpc == "team_photo_begin" || call.rpc == "team_set_photo" {
                return photo(call)
            }
            return nil
        }
    }
}

@Suite(.serialized)
@MainActor
struct V0405GroupPhotoRequiredTests {

    // MARK: - ① ② 만들기 칸

    @Test("① 사진 문이 열리면 사진이 있어야 만든다 — 사진 없이 누르면 요청 0건 · 줄이 빨갛고 흔들림 +1 · ② 사진 + 이름이면 켜진다 · 이름만 비면 꺼짐")
    func createNeedsPhoto() async {
        let host = "gpr-needs-photo"
        let store = gprStore(host, handler: createdServer { _ in nil })
        defer { groupScreenStopLoops(store) }
        openCreate(store)
        store.groupState.createName = "새벽 커피단"
        #expect(store.groupCreateNeedsPhoto && store.groupCreateMissingPhoto && !store.groupCreateReady)
        #expect(await store.submitGroupCreate() == .failed(message: ""))
        #expect(GPR.calls(host).isEmpty, "사진 없이 요청이 나갔다: \(GPR.calls(host))")
        #expect(store.groupPhoto.createNudging && store.groupPhoto.createNudgeCount == 1)
        #expect(store.groupState.screenResult == nil, "흔들림은 결과 줄을 남기지 않는다")
        // 이름이 비어도 사진이 없으면 사진을 먼저 알린다(누를 때마다 한 번 더 흔들린다).
        store.groupState.createName = ""
        _ = await store.submitGroupCreate()
        #expect(store.groupPhoto.createNudgeCount == 2 && GPR.calls(host).isEmpty)
        // 사진을 고르면 빨간 표시가 풀리고, 이름까지 있으면 켜진다.
        store.groupPhoto.createPhoto = GPR.picked()
        store.groupPhoto.createNudging = false
        #expect(!store.groupCreateMissingPhoto && !store.groupCreateReady, "이름이 비었는데 켜졌다")
        store.groupState.createName = "  새벽 커피단 "
        #expect(store.groupCreateReady)
        // 진행 중이면 꺼진다(두 번 눌림 막기).
        store.groupPhoto.creating = true
        #expect(!store.groupCreateReady)
        #expect(await store.submitGroupCreate() == .failed(message: "") && GPR.calls(host).isEmpty)
        store.groupPhoto.creating = false
    }

    @Test("자르기 [완료]는 384 JPEG 을 들고만 있다(요청 0건) · 덮개 닫힘 · 미리보기 · [취소]는 앞 사진 그대로 · 만들기 갈래 밖에선 덮개 없음 · 패널을 닫으면 버린다")
    func cropKeepsJPEGOnly() async throws {
        let host = "gpr-crop"
        let store = gprStore(host)
        defer { groupScreenStopLoops(store) }
        openCreate(store)
        let draft = GPR.createDraft()
        store.groupPhoto.draft = draft
        #expect(store.visibleCreateGroupPhotoDraft?.id == draft.id && store.visibleGroupPhotoCropDraft?.id == draft.id)
        #expect(store.visibleGroupPhotoDraft == nil, "만들기 사진이 설정 덮개로 섰다")
        await store.commitGroupPhotoCropOverlay(draft, rect: CGRect(x: 200, y: 0, width: 800, height: 800))
        #expect(GPR.calls(host).isEmpty, "만들기 전에 올렸다: \(GPR.calls(host))")
        let photo = try #require(store.groupPhoto.createPhoto)
        #expect(photo.jpeg.count > 0 && photo.jpeg.count <= GroupPhotoRenderer.maxBytes)
        #expect(photo.preview.image.width == photo.preview.image.height && photo.preview.image.width <= 384)
        #expect(store.groupPhoto.draft == nil && store.visibleGroupPhotoCropDraft == nil && !store.groupPhoto.uploading)
        // [취소] — 앞 사진 그대로.
        store.groupPhoto.draft = GPR.createDraft()
        store.cancelGroupPhotoCrop()
        #expect(store.groupPhoto.createPhoto?.id == photo.id && store.groupPhoto.draft == nil)
        // 다른 갈래(찾기)에서는 만들기 덮개가 서지 않는다.
        store.switchGroupHubMode(.find)
        store.groupPhoto.draft = GPR.createDraft()
        #expect(store.visibleCreateGroupPhotoDraft == nil)
        store.groupPhoto.draft = nil
        store.switchGroupHubMode(.create)
        #expect(store.groupPhoto.createPhoto?.id == photo.id, "갈래를 오가며 고른 사진이 사라졌다")
        // 패널을 닫으면(만들지 않고) 버린다.
        store.groupPhoto.createNudging = true
        store.closeGroupPanel()
        #expect(store.groupPhoto.createPhoto == nil && !store.groupPhoto.createNudging)
        // 쓸 수 없는 파일 — 사진 줄 아래 한 줄(덮개 없음).
        openCreate(store)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gpr-broken-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let broken = dir.appendingPathComponent("broken.png")
        try Data("not an image".utf8).write(to: broken)
        await store.prepareCreateGroupPhoto(fileURL: broken)?.value
        #expect(store.groupPhoto.createNotice == GroupPhotoCopy.unreadable && store.groupPhoto.draft == nil && !store.groupPhoto.preparing)
    }

    // MARK: - ③ 성공 순서

    @Test("③ 성공 — team_create → begin(새 그룹 id) → 올리기(고른 JPEG 그대로) → set → 만든 카드 · 띠 없음 · 칸 비움")
    func createThenUpload() async throws {
        let host = "gpr-success"
        let store = gprStore(host, handler: createdServer { call in
            switch call.rpc {
            case "team_photo_begin": return GPR.begin()
            case "team_set_photo": return GPR.written(GPR.row(role: "owner", path: GPR.pathNew, code: "NEW12345"))
            default: return nil
            }
        })
        defer { groupScreenStopLoops(store) }
        openCreate(store)
        let photo = GPR.picked()
        store.groupPhoto.createPhoto = photo
        store.groupState.createName = "새벽 커피단"
        #expect(await store.submitGroupCreate() == .done)
        #expect(GPR.calls(host) == ["team_create", "team_photo_begin", "upload", "team_set_photo"], "\(GPR.calls(host))")
        let all = GroupStoreStubProtocol.calls(host: host)
        #expect(all.first { $0.rpc == "team_photo_begin" }?.json["p_team_id"] as? String == F.teamA)
        let set = all.first { $0.rpc == "team_set_photo" }?.json ?? [:]
        #expect(set["p_team_id"] as? String == F.teamA && set["p_path"] as? String == GPR.pathNew)
        let upload = try #require(all.first { $0.path.hasPrefix("/storage/v1/object/team-photos/") })
        #expect(upload.path == "/storage/v1/object/team-photos/\(GPR.pathNew)")
        #expect(upload.body.utf8.count == String(decoding: photo.jpeg, as: UTF8.self).utf8.count, "고른 JPEG 이 아닌 것을 올렸다")
        #expect(store.createdTeamCode == "NEW12345" && store.selectedGroupID == F.teamA)
        #expect(store.selectedGroup?.photoPath == GPR.pathNew && store.groupPhotoBand == nil)
        #expect(store.groupPhoto.createPhoto == nil && !store.groupPhoto.creating && store.groupState.createName.isEmpty)
        #expect(store.groupPhoto.failedCreatePhotos.isEmpty)
    }

    // MARK: - ④ 만든 뒤 실패

    @Test("④ 만든 뒤 begin · 올리기 · set 실패 — 그룹은 남는다(만든 카드) · 띠 ② · [다시 올리기]는 고르기 없이 같은 JPEG 을 올린다 · 성공하면 띠가 사라진다")
    func failureKeepsGroupAndRetries() async throws {
        let cases: [(String, @Sendable (GroupStoreStubProtocol.Call) -> Reply?)] = [
            ("rate", { call in call.rpc == "team_photo_begin" ? GPR.status("rate_limited") : nil }),
            ("begin-500", { call in call.rpc == "team_photo_begin" ? Reply(status: 500, body: "oops") : nil }),
            ("upload-500", { call in
                switch call.rpc {
                case "team_photo_begin": return GPR.begin()
                default: return call.path.hasPrefix("/storage/") ? Reply(status: 500, body: "oops") : nil
                }
            }),
            ("set-bad-file", { call in
                switch call.rpc {
                case "team_photo_begin": return GPR.begin()
                case "team_set_photo": return GPR.status("invalid_photo", reason: "bad_file")
                default: return nil
                }
            }),
        ]
        for (label, firstTry) in cases {
            let host = "gpr-fail-\(label)"
            let phase = GPRPhase()
            let store = gprStore(host, handler: createdServer { call in
                // 만든 직후는 실패 갈래, [다시 올리기]부터는 성공.
                if !phase.isRetrying { return firstTry(call) }
                switch call.rpc {
                case "team_photo_begin": return GPR.begin()
                case "team_set_photo": return GPR.written(GPR.row(role: "owner", path: GPR.pathNew, code: "NEW12345"))
                default: return nil
                }
            })
            defer { groupScreenStopLoops(store) }
            openCreate(store)
            let photo = GPR.picked()
            store.groupPhoto.createPhoto = photo
            store.groupState.createName = "새벽 커피단"
            #expect(await store.submitGroupCreate() == .done, "\(label) — 만들기를 되돌렸다")
            #expect(store.createdTeamCode == "NEW12345" && store.selectedGroupID == F.teamA, "\(label)")
            #expect(store.groupPhotoBand == .failed, "\(label): \(String(describing: store.groupPhotoBand))")
            #expect(store.groupPhoto.failedCreatePhotos[F.teamA] == photo.jpeg && !store.groupPhoto.serverClosed, "\(label)")
            #expect(store.groupPhoto.createPhoto == nil && store.groupState.createName.isEmpty, "\(label) — 만들기 칸을 비우지 않았다")
            // 만든 카드 [확인] → 홈. 띠 ② 는 그대로.
            store.finishGroupResultCard()
            #expect(store.groupPhotoBand == .failed && store.groupPhotoBandDetail?.text == GroupPhotoCopy.bandFailedDetail, "\(label)")
            let before = GPR.calls(host)
            phase.startRetry()
            await store.retryCreatedGroupPhoto()
            let after = Array(GPR.calls(host).dropFirst(before.count))
            #expect(after == ["team_photo_begin", "upload", "team_set_photo"], "\(label) 다시 올리기: \(after)")
            let uploads = GroupStoreStubProtocol.calls(host: host).filter { $0.path.hasPrefix("/storage/v1/object/team-photos/") }
            #expect(uploads.last?.body.utf8.count == String(decoding: photo.jpeg, as: UTF8.self).utf8.count, "\(label) — 다른 사진을 올렸다")
            #expect(store.groupPhotoBand == nil && store.groupPhoto.failedCreatePhotos.isEmpty, "\(label) — 띠가 남았다")
            #expect(store.selectedGroup?.photoPath == GPR.pathNew, "\(label)")
        }
    }

    @Test("[다시 올리기] 실패 — 한도면 띠 둘째 줄이 '오늘은…'(빨강) · 띠 ② 그대로 · JPEG 그대로 · 올리는 중엔 '사진을 올리는 중…'")
    func retryFailureShowsInBand() async {
        let host = "gpr-retry-rate"
        let store = gprStore(host) { call, _ in call.rpc == "team_photo_begin" ? GPR.status("rate_limited") : nil }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([GPR.row(role: "owner")]))
        let jpeg = GPR.picked().jpeg
        store.groupPhoto.failedCreatePhotos[F.teamA] = jpeg
        #expect(store.groupPhotoBand == .failed)
        store.groupPhoto.uploading = true
        #expect(store.groupPhotoBandDetail?.text == GroupPhotoCopy.uploading && store.groupPhotoBandDetail?.isError == false)
        #expect(!store.canChangeSelectedGroupPhoto, "올리는 중에 단추가 켜져 있다")
        store.groupPhoto.uploading = false
        await store.retryCreatedGroupPhoto()
        #expect(store.groupPhotoBand == .failed && store.groupPhoto.failedCreatePhotos[F.teamA] == jpeg)
        #expect(store.groupPhotoBandDetail?.text == GroupPhotoCopy.rateLimited && store.groupPhotoBandDetail?.isError == true)
        #expect(!GPR.calls(host).contains("upload"))
        // 그 글은 그 그룹 띠에만 — 다른 그룹(사진 없음 ①)으로 바꾸면 그 그룹 자기 글.
        groupScreenSeed(store, mine: F.mineJSON([GPR.row(role: "owner"), GPR.row(F.teamB, "별마루", role: "owner")]))
        store.currentTeamID = F.teamB
        #expect(store.groupPhotoBand == .prompt && store.groupPhotoBandDetail?.text == GroupPhotoCopy.bandPromptDetail, "\(String(describing: store.groupPhotoBandDetail))")
        // 다른 그룹도 실패 ② 여도 그 그룹 자기 글(앞 그룹의 '오늘은…'이 따라오지 않는다).
        store.groupPhoto.failedCreatePhotos[F.teamB] = jpeg
        #expect(store.groupPhotoBand == .failed && store.groupPhotoBandDetail?.text == GroupPhotoCopy.bandFailedDetail,
                "\(String(describing: store.groupPhotoBandDetail))")
        store.groupPhoto.failedCreatePhotos[F.teamB] = nil
        store.currentTeamID = F.teamA
        #expect(store.groupPhotoBandDetail?.text == GroupPhotoCopy.rateLimited)
        // 설정 [사진 바꾸기]로 사진이 생기면 들고 있던 JPEG · 띠 글이 함께 사라진다.
        await store.applyGroupPhotoTeam(GPR.decodeRow(GPR.row(role: "owner", path: GPR.pathA)), teamID: F.teamA)
        #expect(store.groupPhotoBand == nil && store.groupPhoto.failedCreatePhotos.isEmpty && store.groupPhoto.bandNotice == nil)
    }

    @Test("not_enabled · 함수 없음 · unauthorized(그 사이 문이 닫힘) — 그룹은 남고 사진 없이 홈 · 띠 없음 · 실패 사진도 들지 않음")
    func doorClosedMeanwhile() async {
        for (label, begin) in [("not-enabled", GPR.status("not_enabled")), ("missing", GroupStoreStubProtocol.missing("team_photo_begin")),
                               ("unauthorized", GPR.status("unauthorized"))] as [(String, Reply)] {
            let host = "gpr-door-\(label)"
            let store = gprStore(host, handler: createdServer { call in call.rpc == "team_photo_begin" ? begin : nil })
            defer { groupScreenStopLoops(store) }
            openCreate(store)
            store.groupPhoto.createPhoto = GPR.picked()
            store.groupState.createName = "새벽 커피단"
            #expect(await store.submitGroupCreate() == .done, "\(label)")
            #expect(GPR.calls(host) == ["team_create", "team_photo_begin"], "\(label): \(GPR.calls(host))")
            #expect(store.groupPhoto.serverClosed && store.groupPhotoBand == nil && store.groupPhoto.failedCreatePhotos.isEmpty, "\(label)")
            #expect(store.createdTeamCode == "NEW12345", "\(label)")
        }
    }

    // MARK: - ⑤ 띠 판정 · ⑥ 문 닫힘

    @Test("⑤ 띠 판정 표 — 그룹장 · 부그룹장 · 사진 없을 때만 · 그룹원 없음 · 사진 생기면 사라짐 · 가림 ③ · 잠금 ④ · 실패 ② · 문 닫힘 · legacy 없음")
    func bandTable() {
        func band(_ label: String, boot: AppBootstrap = GPR.boot(), _ row: String,
                  _ tweak: (WorkTimerStore) -> Void = { _ in }) -> GroupPhotoBand? {
            let store = gprStore("gpr-band-\(label)", boot: boot)
            defer { groupScreenStopLoops(store) }
            groupScreenSeed(store, mine: F.mineJSON([row]))
            tweak(store)
            return store.groupPhotoBand
        }
        #expect(band("owner", GPR.row(role: "owner")) == .prompt)
        #expect(band("deputy", GPR.row(role: "deputy")) == .prompt)
        #expect(band("member", GPR.row(role: "member")) == nil)
        #expect(band("member-hidden", GPR.row(role: "member", hidden: true)) == nil)
        #expect(band("owner-photo", GPR.row(role: "owner", path: GPR.pathA)) == nil)
        #expect(band("owner-bad-path", GPR.row(role: "owner", path: "../x.jpg")) == .prompt, "꼴 틀린 경로는 사진 없음")
        #expect(band("owner-hidden", GPR.row(role: "owner", hidden: true)) == .hidden)
        #expect(band("owner-locked", GPR.row(role: "owner", locked: true)) == .locked)
        #expect(band("owner-locked-photo", GPR.row(role: "owner", path: GPR.pathA, locked: true)) == nil)
        #expect(band("owner-failed", GPR.row(role: "owner")) { $0.groupPhoto.failedCreatePhotos[F.teamA] = Data([1]) } == .failed)
        #expect(band("owner-failed-other", GPR.row(role: "owner")) { $0.groupPhoto.failedCreatePhotos[F.teamB] = Data([1]) } == .prompt)
        #expect(band("owner-locked-failed", GPR.row(role: "owner", locked: true)) { $0.groupPhoto.failedCreatePhotos[F.teamA] = Data([1]) } == .locked)
        #expect(band("door-off", boot: GPR.boot(teamPhoto: false), GPR.row(role: "owner")) == nil)
        #expect(band("door-none", boot: GPR.boot(teamPhoto: nil), GPR.row(role: "owner")) == nil)
        #expect(band("legacy", boot: GPR.boot(mode: "legacy"), GPR.row(role: "owner")) == nil)
        #expect(band("server-closed", GPR.row(role: "owner")) { $0.groupPhoto.serverClosed = true } == nil)

        // 사진이 생기면 바로 사라진다(응답의 사진 칸을 옮기는 순간).
        let store = gprStore("gpr-band-appear")
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([GPR.row(role: "owner")]))
        #expect(store.groupPhotoBand == .prompt)
        groupScreenSeed(store, mine: F.mineJSON([GPR.row(role: "owner", path: GPR.pathA)]))
        #expect(store.groupPhotoBand == nil)

        // 글자 — 공통 §3 그대로.
        #expect(GroupPhotoBand.prompt.title == "그룹 사진을 올려 주세요" && GroupPhotoBand.prompt.detail == "그룹장·부그룹장에게만 보여요"
                && GroupPhotoBand.prompt.button == "올리기")
        #expect(GroupPhotoBand.failed.title == "그룹 사진을 올리지 못했어요" && GroupPhotoBand.failed.detail == "고른 사진을 다시 올릴 수 있어요"
                && GroupPhotoBand.failed.button == "다시 올리기" && GroupPhotoBand.failed.isError)
        #expect(GroupPhotoBand.hidden.title == "운영자가 그룹 사진을 가렸어요" && GroupPhotoBand.hidden.detail == "새 사진을 올릴 수 있어요"
                && GroupPhotoBand.hidden.button == "올리기")
        #expect(GroupPhotoBand.locked.title == "운영자가 그룹 사진 바꾸기를 잠갔어요" && GroupPhotoBand.locked.detail == nil
                && GroupPhotoBand.locked.button == nil)
        #expect(![GroupPhotoBand.prompt, .hidden, .locked].contains { $0.isError })
    }

    @Test("⑥ 문이 닫혀 있으면 지금 그대로 — 사진 줄 없음 · 사진 없이 만든다 · begin 없음 · 띠 없음 · '사진과 이름' 줄 없음")
    func doorClosedCreatesAsBefore() async {
        for (label, boot) in [("off", GPR.boot(teamPhoto: false)), ("none", GPR.boot(teamPhoto: nil))] {
            let host = "gpr-closed-\(label)"
            let store = gprStore(host, boot: boot, handler: createdServer { _ in nil })
            defer { groupScreenStopLoops(store) }
            openCreate(store)
            store.groupState.createName = "새벽 커피단"
            #expect(!store.groupCreateNeedsPhoto && !store.groupCreateMissingPhoto && store.groupCreateReady, "\(label)")
            #expect(await store.submitGroupCreate() == .done, "\(label)")
            #expect(GPR.calls(host) == ["team_create"], "\(label): \(GPR.calls(host))")
            #expect(store.groupPhotoBand == nil && !store.groupPhoto.createNudging, "\(label)")
        }
    }

    // MARK: - 표지(§7)

    @Test("표지 갈래 표 — 경로 없음 · 받기 실패 → 아잉이 · 받는 중 → 빈 네모 · 사진 → 사진 · 파일 주소는 읽은 것이 끝 · 첫 글자 갈래 없음")
    func badgeFaces() throws {
        let web = try #require(GroupPhoto.url(path: GPR.pathA))
        let other = try #require(GroupPhoto.url(path: GPR.pathNew))
        typealias Face = GroupPhotoBadge.Face
        #expect(Face.of(url: nil, hasImage: false, failedURL: nil) == .aing)
        #expect(Face.of(url: web, hasImage: false, failedURL: nil) == .loading)
        #expect(Face.of(url: web, hasImage: false, failedURL: web) == .aing)
        #expect(Face.of(url: web, hasImage: false, failedURL: other) == .loading, "다른 주소의 실패가 이 주소를 아잉이로 접었다")
        #expect(Face.of(url: web, hasImage: true, failedURL: web) == .photo)
        #expect(Face.of(url: URL(fileURLWithPath: "/nope.jpg"), hasImage: false, failedURL: nil) == .aing)
        #expect(GroupCoverArt.aing != nil, "번들 아잉이 그림(aing-neutral.png)을 못 읽었다")
        #expect(GroupCoverArt.artScale == 1.18 && GroupCoverArt.artDrop == 0.14)
        let badge = try #require(try V0325TooltipTests.strippedSources()["CheckGroupPhotoBadge.swift"])
        #expect(!badge.contains("prefix(1)"), "표지에 첫 글자가 남았다")
    }

    // MARK: - 렌더(검토 그림)

    @Test("만들기 칸 그림 — 빈 칸 · 사진 없이 누름 · 고른 뒤 · 만드는 중 — 높이가 같다 · '사진과 이름' 줄은 꺼진 꼴일 때만")
    func createRenders() throws {
        func shot(_ label: String, _ tweak: (WorkTimerStore) -> Void) throws -> NSBitmapImageRep {
            let store = gprStore("gpr-render-create-\(label)")
            defer { groupScreenStopLoops(store) }
            openCreate(store)
            tweak(store)
            let rep = try #require(CheckRenderSettle.bitmap(Self.panel(store).fixedSize(), scale: 2))
            try GPR.save(rep, "mac-create-\(label)")
            return rep
        }
        let empty = try shot("empty") { _ in }
        let nudge = try shot("nudge") {
            $0.groupState.createName = "새벽 커피단"
            $0.nudgeGroupCreatePhoto()
        }
        let picked = try shot("picked") {
            $0.groupState.createName = "새벽 커피단"
            $0.groupPhoto.createPhoto = GPR.picked()
        }
        let creating = try shot("creating") {
            $0.groupState.createName = "새벽 커피단"
            $0.groupPhoto.createPhoto = GPR.picked()
            $0.groupPhoto.creating = true
        }
        #expect(empty.pixelsHigh == nudge.pixelsHigh, "빨간 표시가 칸 높이를 바꿨다 \(empty.pixelsHigh) \(nudge.pixelsHigh)")
        // 켜진 꼴은 '사진과 이름…' 줄이 없다 — 그만큼만 짧다.
        #expect(picked.pixelsHigh < empty.pixelsHigh, "고른 뒤에도 '사진과 이름' 줄이 남았다")
        #expect(creating.pixelsHigh == picked.pixelsHigh, "진행 표시가 단추 높이와 다르다")
        #expect(!GPR.sameBitmap(creating, picked), "만드는 중인데 [그룹 만들기] 단추가 그대로다")
        // 단추 줄(아래에서 41pt) — 고른 뒤는 초록 단추, 만드는 중은 초록이 없다(흐린 단추로 바꿔치기해도 초록이 남는다).
        func greenAt(_ rep: NSBitmapImageRep) -> Bool {
            guard let c = rep.colorAt(x: 80, y: rep.pixelsHigh - 82)?.usingColorSpace(.sRGB) else { return false }
            return c.greenComponent - c.redComponent > 0.2
        }
        #expect(greenAt(picked) && !greenAt(creating), "만드는 중 진행 표시가 단추 자리에 서지 않았다")
        #expect(!GPR.sameBitmap(empty, nudge), "빨간 표시가 안 그려졌다")
        // 만든 뒤 사진을 올리는 동안은 만든 카드가 아니라 만들기 칸(진행 표시)이 선다 — 카드는 올리기가 끝난 뒤(공통 §2).
        let uploading = try shot("created-uploading") {
            $0.groupState.createName = "새벽 커피단"
            $0.groupPhoto.createPhoto = GPR.picked()
            $0.groupPhoto.creating = true
            $0.createdTeamCode = "NEW12345"
        }
        let card = try shot("created-card") { $0.createdTeamCode = "NEW12345" }
        #expect(GPR.sameBitmap(uploading, creating) || uploading.pixelsHigh == creating.pixelsHigh, "올리는 중에 만든 카드가 섰다")
        #expect(uploading.pixelsHigh != card.pixelsHigh || !GPR.sameBitmap(uploading, card), "올리는 중 그림이 만든 카드와 같다")
        // 문이 닫히면 사진 줄이 없다.
        let off = gprStore("gpr-render-create-off", boot: GPR.boot(teamPhoto: false))
        defer { groupScreenStopLoops(off) }
        openCreate(off)
        off.groupState.createName = "새벽 커피단"
        let offRep = try #require(CheckRenderSettle.bitmap(Self.panel(off).fixedSize(), scale: 2))
        try GPR.save(offRep, "mac-create-door-off")
        #expect(offRep.pixelsHigh < picked.pixelsHigh, "문이 닫혔는데 사진 줄이 섰다")
    }

    @Test("홈 띠 그림 — ① 사진 없음 · ② 올리기 실패 · ③ 가림 · ④ 잠금 · 그룹원은 띠 없음 · 큰 그룹에서도 창이 띠 없는 홈보다 길지 않다")
    func homeBandRenders() throws {
        let now = Date()
        func home(_ label: String, role: String, row: (String) -> String, members: Int = 3,
                  _ tweak: (WorkTimerStore) -> Void = { _ in }) throws -> (rep: NSBitmapImageRep, store: WorkTimerStore) {
            let store = gprStore("gpr-render-home-\(label)")
            var list = [F.boardMember(F.me, "예성", role: role, working: true, since: now.addingTimeInterval(-3_900), today: 3_900, week: 61_200)]
            for index in 1..<members {
                list.append(F.boardMember(String(format: "00000000-0000-0000-0000-0000000001%02d", index), "그룹원\(index)", role: "member",
                                          working: index % 2 == 0, since: now.addingTimeInterval(-600), today: 600 * index, week: 9_000 * index))
            }
            groupScreenSeed(store, mine: F.mineJSON([row(role)]),
                            board: F.boardJSON(F.teamA, name: "새벽 커피단", goal: 40, myRole: role, now: now, members: list))
            store.displayNow = now
            tweak(store)
            let rep = try #require(CheckRenderSettle.bitmap(GPRHomeForRender(store: store).fixedSize(), scale: 2))
            try GPR.save(rep, "mac-home-\(label)")
            return (rep, store)
        }
        let prompt = try home("band-prompt", role: "owner", row: { GPR.row(role: $0, count: 3) })
        defer { groupScreenStopLoops(prompt.store) }
        let failed = try home("band-failed", role: "owner", row: { GPR.row(role: $0, count: 3) }) {
            $0.groupPhoto.failedCreatePhotos[F.teamA] = Data([1])
        }
        defer { groupScreenStopLoops(failed.store) }
        let hidden = try home("band-hidden", role: "deputy", row: { GPR.row(role: $0, hidden: true, count: 3) })
        defer { groupScreenStopLoops(hidden.store) }
        let locked = try home("band-locked", role: "owner", row: { GPR.row(role: $0, locked: true, count: 3) })
        defer { groupScreenStopLoops(locked.store) }
        let member = try home("member-no-band", role: "member", row: { GPR.row(role: $0, count: 3) })
        defer { groupScreenStopLoops(member.store) }
        #expect(prompt.store.groupPhotoBand == .prompt && failed.store.groupPhotoBand == .failed)
        #expect(hidden.store.groupPhotoBand == .hidden && locked.store.groupPhotoBand == .locked && member.store.groupPhotoBand == nil)
        #expect(prompt.rep.pixelsHigh == failed.rep.pixelsHigh && failed.rep.pixelsHigh == hidden.rep.pixelsHigh
                && hidden.rep.pixelsHigh == locked.rep.pixelsHigh, "띠 갈래마다 높이가 다르다")
        #expect(member.rep.pixelsHigh < prompt.rep.pixelsHigh, "홈에 띠가 그려지지 않았다 \(member.rep.pixelsHigh) \(prompt.rep.pixelsHigh)")
        // 큰 그룹(목록이 상한에 걸림) — 띠 몫만큼 팀원 줄을 줄여 창이 띠 없는 홈보다 길지 않다(700pt 상한).
        let bigBand = try home("big-band", role: "owner", row: { GPR.row(role: $0, count: 9) }, members: 9)
        defer { groupScreenStopLoops(bigBand.store) }
        let bigPlain = try home("big-plain", role: "owner", row: { GPR.row(role: $0, path: GPR.pathA, count: 9) }, members: 9)
        defer { groupScreenStopLoops(bigPlain.store) }
        #expect(bigBand.rep.pixelsHigh <= bigPlain.rep.pixelsHigh, "띠가 큰 그룹의 창을 키웠다 \(bigBand.rep.pixelsHigh) > \(bigPlain.rep.pixelsHigh)")
        #expect(CGFloat(bigBand.rep.pixelsHigh) / 2 <= 700, "창 700pt 상한을 넘었다")
    }

    @Test("설정 사진 칸 · 표지 그림 — [사진 바꾸기]만 · 사진 없는 그룹은 아잉이 얼굴(12 · 18 · 20 · 28 · 44 · 72) · 사진이면 사진")
    func coverRenders() throws {
        let photoURL = try #require(GroupPhoto.url(path: GPR.pathA))
        AvatarImageCache.shared.insert(GPR.solid(.systemTeal), for: photoURL)
        for (label, row) in [("settings-no-photo", GPR.row(role: "owner")), ("settings-photo", GPR.row(role: "owner", path: GPR.pathA))] {
            let store = gprStore("gpr-render-\(label)")
            defer { groupScreenStopLoops(store) }
            groupScreenSeed(store, mine: F.mineJSON([row]))
            store.isGroupPanelVisible = true
            store.groupState.panelPage = .settings
            let rep = try #require(CheckRenderSettle.bitmap(Self.panel(store).fixedSize(), scale: 2))
            try GPR.save(rep, "mac-\(label)")
        }
        // 크기별 아잉이 표지 · 사진 표지 한 줄(같은 크기 · 같은 자리).
        let sizes: [CGFloat] = [12, 18, 20, 28, 44, 72]
        let strip = HStack(alignment: .bottom, spacing: 10) {
            ForEach(sizes, id: \.self) { size in
                VStack(spacing: 6) {
                    GroupPhotoBadge(name: "새벽 커피단", url: nil, size: size)
                    GroupPhotoBadge(name: "새벽 커피단", url: photoURL, size: size)
                }
            }
        }
        .padding(12)
        .background(CheckTheme.background)
        let rep = try #require(CheckRenderSettle.bitmap(strip.fixedSize(), scale: 2))
        try GPR.save(rep, "mac-cover-sizes")
        // 아잉이 표지 가운데는 바탕 틴트도 사진 청록도 아닌 그림(밝은 몸)이다.
        let aing = try #require(CheckRenderSettle.bitmap(GroupPhotoBadge(name: "x", url: nil, size: 72).fixedSize(), scale: 2))
        let center = try #require(aing.colorAt(x: 72, y: 80)?.usingColorSpace(.sRGB))
        #expect(center.redComponent + center.greenComponent + center.blueComponent > 1.8, "아잉이 몸이 안 그려졌다 \(center)")
        // 받는 중 빈 네모 · 아잉이 표지는 같은 크기.
        let loading = try #require(CheckRenderSettle.bitmap(GroupLoadingCover(size: 72).fixedSize(), scale: 2))
        #expect(loading.pixelsWide == aing.pixelsWide && loading.pixelsHigh == aing.pixelsHigh)
        #expect(!GPR.sameBitmap(loading, aing))
        // 그룹 고르기 목록 · 대화방 줄 — 사진 없는 줄은 아잉이.
        let entries = [
            GroupPickerEntry(teamID: F.teamA, name: "새벽 커피단", isSelected: true, pendingRequests: 0, photoURL: photoURL),
            GroupPickerEntry(teamID: F.teamB, name: "킹예성", isSelected: false, pendingRequests: 1, photoURL: nil),
        ]
        let picker = try #require(CheckRenderSettle.bitmap(GroupPickerList(entries: entries, onPick: { _ in }, onAdd: {}).fixedSize(), scale: 2))
        try GPR.save(picker, "mac-picker-list")
        let now = Date()
        let line = GroupChatRoomLine(row: GroupChatRoomRow(teamID: F.teamB, name: "별마루", memberCount: 1, lastLine: "민지: 7시요!",
                                                           lastAt: now.addingTimeInterval(-180), unread: 2, muted: false, photoURL: nil),
                                     now: now, onOpen: {})
        let room = try #require(CheckRenderSettle.bitmap(line.frame(width: 300).padding(8).background(CheckTheme.background).fixedSize(), scale: 2))
        try GPR.save(room, "mac-chat-room-line")
    }

    @Test("띠 그림 따로 — 네 갈래 · 다시 올리기 실패 글 · 높이 44 고정")
    func bandAloneRenders() throws {
        let store = gprStore("gpr-render-band-alone")
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([GPR.row(role: "owner")]))
        var heights: [Int] = []
        for (label, band, tweak) in [
            ("prompt", GroupPhotoBand.prompt, { (_: WorkTimerStore) in }),
            ("failed", .failed, { $0.groupPhoto.failedCreatePhotos[F.teamA] = Data([1]) }),
            ("failed-rate", .failed, {
                $0.groupPhoto.bandNotice = GroupPhotoNotice(text: GroupPhotoCopy.rateLimited, isError: true)
                $0.groupPhoto.bandNoticeTeamID = F.teamA
            }),
            ("hidden", .hidden, { _ in }),
            ("locked", .locked, { _ in }),
        ] as [(String, GroupPhotoBand, (WorkTimerStore) -> Void)] {
            tweak(store)
            let view = GroupPhotoBandView(store: store, band: band)
                .frame(width: MemberRowNameWidthBudget.contentWidth)
                .padding(12)
                .background(CheckTheme.background)
            let rep = try #require(CheckRenderSettle.bitmap(view.fixedSize(), scale: 2))
            try GPR.save(rep, "mac-band-\(label)")
            heights.append(rep.pixelsHigh)
        }
        #expect(Set(heights).count == 1 && heights.first == Int((GroupPhotoBandLayout.height + 24) * 2), "\(heights)")
    }

    // MARK: - 렌더 도구

    private static func panel(_ store: WorkTimerStore) -> some View {
        GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
            .environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
            .appUserAvatarCharacters(from: store)
    }
}

private struct GPRHomeForRender: View {
    let store: WorkTimerStore

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    }
}

