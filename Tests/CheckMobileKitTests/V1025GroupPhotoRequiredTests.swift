import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 그룹 만들 때 사진 필수 — 대표 #d_m5z8s2VhxRtW · #d_rHCheXp7xG1x · 인계 group-photo-required-1211 공통 §6〕
/// ① 사진 없으면 [만들기] 꺼짐 · 누르면 흔들림 ② 사진+이름이면 켜짐 ③ create → 사진 올리기 순서 ④ 올리기 실패 → 그룹 남음 + 실패 띠 + [다시 올리기]
/// ⑤ 띠는 그룹장 · 부그룹장만 · 사진 생기면 사라짐 · 가림/잠금 ⑥ 문 닫힘 → 필수 풀림 · 띠 없음 ⑦ 설정에 [지우기] 없음 · §7 사진 없는 표지 = 아잉이.
@MainActor
@Suite("1.0.25 그룹 만들 때 사진 필수")
struct V1025GroupPhotoRequiredTests {
    static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0xFF, 0xD9])
    static let photo = URL(string: "https://example.invalid/storage/v1/object/public/team-photos/g-new/a.jpg")!

    final class Recorder {
        var writes: [GroupWrite] = []
    }

    private static func store(photoOpen: Bool = true, photo: @escaping () -> GroupPhotoOutcome) -> (GroupsStore, Recorder) {
        let store = GroupsStore()
        store.setVisible(true)
        store.teamPhotoOpen = photoOpen
        let recorder = Recorder()
        store.writeCall = { write in
            recorder.writes.append(write)
            switch write {
            case .create(let draft, _):
                return .create(.created(groupID: "g-new", name: draft.name, invite: nil))
            case .setGroupPhoto:
                return .groupPhoto(photo())
            default:
                return .ok
            }
        }
        store.refreshCall = { _ in }
        return (store, recorder)
    }

    private static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
    }

    @Test("① ② [만들기] 켜짐 = 올바른 이름 ∧ 사진(문이 열렸을 때만) · 문 닫힘이면 지금 그대로 이름만")
    func submitRule() {
        #expect(!GroupsRules.canSubmitCreate(name: "새벽 커피단", photoOpen: true, hasPhoto: false))
        #expect(GroupsRules.canSubmitCreate(name: "새벽 커피단", photoOpen: true, hasPhoto: true))
        #expect(!GroupsRules.canSubmitCreate(name: "  ", photoOpen: true, hasPhoto: true), "이름 없이 켜졌다")
        #expect(GroupsRules.canSubmitCreate(name: "새벽 커피단", photoOpen: false, hasPhoto: false), "문이 닫혔는데 사진을 요구한다(⑥)")
    }

    @Test("③ 성공 순서: create → 사진 올리기(같은 JPEG) · 만든 안내가 사진 안내에 덮이지 않는다 · 띠 없음")
    func createThenUpload() async {
        let (store, recorder) = Self.store { .changed(photoURL: Self.photo, hidden: false, locked: false, mine: true) }
        let id = await store.createWithPhoto(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-1", now: Date(), jpeg: Self.jpeg)
        #expect(id == "g-new")
        #expect(recorder.writes == [.create(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-1"), .setGroupPhoto(groupID: "g-new", jpeg: Self.jpeg)])
        #expect(store.toast == GroupsText.createdToast("새벽 커피단"))
        #expect(store.cards["g-new"]?.photoURL == Self.photo && store.heldCreatePhotos.isEmpty)
        #expect(store.photoBand("g-new") == nil)
    }

    @Test("④ 올리기 실패 → 그룹은 남고(되돌리지 않음) 사진을 들어 실패 띠 · [다시 올리기]는 고르기 없이 든 사진을 올리고 띠가 사라진다")
    func uploadFailureHoldsPhoto() async {
        var answer = GroupPhotoOutcome.failed
        let (store, recorder) = Self.store { answer }
        let id = await store.createWithPhoto(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-2", now: Date(), jpeg: Self.jpeg)
        #expect(id == "g-new", "사진 실패에 만들기까지 실패로 돌렸다")
        #expect(store.cards["g-new"] != nil && store.heldCreatePhotos["g-new"] == Self.jpeg)
        #expect(store.photoBand("g-new") == .failed)
        #expect(GroupPhotoBand.failed.title == "그룹 사진을 올리지 못했어요" && GroupPhotoBand.failed.button == "다시 올리기" && GroupPhotoBand.failed.isError)

        answer = .changed(photoURL: Self.photo, hidden: false, locked: false, mine: true)
        #expect(await store.retryHeldCreatePhoto("g-new"))
        #expect(recorder.writes.last == .setGroupPhoto(groupID: "g-new", jpeg: Self.jpeg))
        #expect(store.heldCreatePhotos.isEmpty && store.photoBand("g-new") == nil, "사진이 생겼는데 띠가 남았다")
        #expect(!(await store.retryHeldCreatePhoto("g-new")), "든 사진이 없는데 보냈다")
    }

    @Test("④ 그 사이 문이 닫히면(not_enabled) 사진을 들지 않고 띠도 없다 · 만들기 실패면 사진을 보내지 않는다")
    func notEnabledAndCreateFailure() async {
        let (store, recorder) = Self.store { .notEnabled }
        let id = await store.createWithPhoto(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-3", now: Date(), jpeg: Self.jpeg)
        #expect(id == "g-new" && !store.teamPhotoOpen && store.heldCreatePhotos.isEmpty && store.photoBand("g-new") == nil)
        #expect(recorder.writes.count == 2)

        let failing = GroupsStore()
        failing.setVisible(true)
        failing.teamPhotoOpen = true
        var sent: [GroupWrite] = []
        failing.writeCall = { write in sent.append(write); return .create(.failed) }
        failing.refreshCall = { _ in }
        #expect(await failing.createWithPhoto(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-4", now: Date(), jpeg: Self.jpeg) == nil)
        #expect(sent.count == 1, "만들기가 실패했는데 사진을 보냈다")
    }

    @Test("⑥ 문 닫힘: 사진을 들고 와도 보내지 않는다 · 띠 없음")
    func gateClosed() async {
        let (store, recorder) = Self.store(photoOpen: false) { .failed }
        #expect(await store.createWithPhoto(GroupCreateDraft(name: "새벽 커피단"), requestID: "r-5", now: Date(), jpeg: Self.jpeg) == "g-new")
        #expect(recorder.writes.count == 1 && store.photoBand("g-new") == nil)
    }

    @Test("⑤ 띠 판정: 그룹장 · 부그룹장 · 문 열림 · 보이는 사진 없음 — 잠금 → 가림 → 든 사진 → 사진 없음(안드로이드 · 맥과 같은 차례)")
    func bandRule() {
        func card(_ role: GroupCardState.Role, photo: URL? = nil, hidden: Bool = false, locked: Bool = false) -> GroupCardState {
            GroupCardState(groupID: "g", name: "주말 스터디", role: role, memberCount: 6, photoURL: photo, photoHidden: hidden, photoLocked: locked)
        }
        #expect(GroupsRules.photoBand(card(.owner), photoOpen: true, holdsCreatePhoto: false) == .prompt)
        #expect(GroupsRules.photoBand(card(.deputy), photoOpen: true, holdsCreatePhoto: false) == .prompt)
        #expect(GroupsRules.photoBand(card(.member), photoOpen: true, holdsCreatePhoto: true) == nil, "멤버에게 띠를 보였다")
        #expect(GroupsRules.photoBand(card(.owner, photo: Self.photo), photoOpen: true, holdsCreatePhoto: true) == nil, "사진이 있는데 띠")
        #expect(GroupsRules.photoBand(card(.owner), photoOpen: false, holdsCreatePhoto: true) == nil, "문이 닫혔는데 띠")
        #expect(GroupsRules.photoBand(nil, photoOpen: true, holdsCreatePhoto: false) == nil)
        #expect(GroupsRules.photoBand(card(.owner), photoOpen: true, holdsCreatePhoto: true) == .failed)
        #expect(GroupsRules.photoBand(card(.owner, hidden: true), photoOpen: true, holdsCreatePhoto: true) == .hidden)
        #expect(GroupsRules.photoBand(card(.owner, hidden: true, locked: true), photoOpen: true, holdsCreatePhoto: true) == .locked)
        #expect(GroupPhotoBand.locked.button == nil && GroupPhotoBand.locked.detail == nil)
        #expect(GroupPhotoBand.prompt.button == "올리기" && GroupPhotoBand.hidden.button == "올리기")
    }

    @Test("글: 세 기기 같은 글자(안드로이드 GroupPhotoText)")
    func texts() {
        #expect(GroupsText.createPick == "그룹 사진 고르기" && GroupsText.createPicked == "그룹 사진 · 눌러서 바꾸기")
        #expect(GroupsText.createPickedSpoken == "그룹 사진, 눌러서 바꾸기" && GroupsText.createNeedPhoto == "그룹 사진을 올려 주세요")
        #expect(GroupsText.createHint == "사진과 이름을 넣으면 만들 수 있어요")
        #expect(GroupPhotoBand.prompt.title == "그룹 사진을 올려 주세요" && GroupPhotoBand.prompt.detail == "그룹장·부그룹장에게만 보여요")
        #expect(GroupPhotoBand.failed.detail == "고른 사진을 다시 올릴 수 있어요")
        #expect(GroupPhotoBand.hidden.title == "운영자가 그룹 사진을 가렸어요" && GroupPhotoBand.hidden.detail == "새 사진을 올릴 수 있어요")
        #expect(GroupPhotoBand.locked.title == "운영자가 그룹 사진 바꾸기를 잠갔어요")
        #expect(GroupsText.noPhotoSpoken == "그룹 사진 없음")
    }

    @Test("만들기 시트 자리: 사진 칸 96 · 문 열림일 때만 맨 위 · 꺼진 단추 위 누름 자리(흔들기) · 아래 안내 · 자르기는 올리지 않고 JPEG 만")
    func createSheetSource() throws {
        let sheet = try Self.code("Groups/GroupDiscoverViews.swift")
        let form = try GamesChessSpectateTests.block(of: "private var form: some View", in: sheet)
        let photoAt = try #require(form.range(of: "if photoNeeded {")?.lowerBound)
        let nameAt = try #require(form.range(of: "TextField(GroupsText.namePlaceholder")?.lowerBound)
        #expect(photoAt < nameAt, "사진 칸이 이름 칸 아래에 있다")
        #expect(form.contains("let photoNeeded = groups.teamPhotoOpen"))
        #expect(form.contains(".disabled(!ready || isSending)"))
        #expect(form.contains("Color.clear.contentShape(Rectangle()).onTapGesture(perform: nudgePhoto)"), "꺼진 [만들기]가 누름을 받지 않는다")
        #expect(form.contains("if photoNeeded, !ready {") && form.contains("GroupsText.createHint"))
        #expect(form.contains(".groupPhotoPickFlow(groups: groups, picked: $pickedPhoto)"))
        #expect(sheet.contains("static let slot: CGFloat = 96") && sheet.contains("static let radius: CGFloat = 20"))
        #expect(sheet.contains("static let shake: CGFloat = 6") && sheet.contains("static let shakeSeconds: Double = 0.35"))
        let nudge = try GamesChessSpectateTests.block(of: "private func nudgePhoto()", in: sheet)
        #expect(nudge.contains("if !reduceMotion") && nudge.contains("AccessibilityNotification.Announcement(GroupsText.createNeedPhoto).post()"),
                "동작 줄이기를 무시하거나 읽어 주지 않는다")
        let send = try GamesChessSpectateTests.block(of: "private func send()", in: sheet)
        #expect(send.contains("groups.createWithPhoto(draft, requestID: requestID, now: now(), jpeg: jpeg)"))
        #expect(!sheet.contains("colorScheme"), "두 모드가 다른 구성이 됐다(#r_HxsSbcUerv2o)")

        let editor = try Self.code("Groups/GroupPhotoEditor.swift")
        let finish = try GamesChessSpectateTests.block(of: "if let onRendered", in: editor)
        #expect(finish.contains("onRendered(jpeg)") && finish.contains("dismiss()") && finish.contains("return"))
        #expect(!finish.contains("setGroupPhoto"), "만들기 칸 자르기가 올렸다(그룹 id 가 아직 없다)")
    }

    @Test("그룹 화면 띠는 근무 보임 띠 위 · ⑦ 설정에 [지우기] 없음 · §7 사진 없는 표지 = 아잉이(첫 글자 없음) · 받는 중은 빈 네모")
    func homeSettingsCoverSource() throws {
        let home = try Self.code("Groups/GroupHomeViews.swift")
        let bandAt = try #require(home.range(of: "if let band = groups.photoBand(groupID)")?.lowerBound)
        let workAt = try #require(home.range(of: "GroupShowWorkBand(isOn:")?.lowerBound)
        #expect(bandAt < workAt, "사진 띠가 근무 보임 띠 아래에 있다")
        #expect(home.contains("Task { await groups.retryHeldCreatePhoto(groupID) }"))
        #expect(!home.contains("GroupsText.photoRemove") && !home.contains("showsRemovePhoto"), "[지우기]가 남았다")

        let cover = try Self.code("Groups/GroupNowViews.swift")
        #expect(cover.contains("AingCharacterArt.portraitImage(id: AingCharacterArt.defaultID, expression: .neutral)"))
        #expect(cover.contains(".frame(width: size * 1.18, height: size * 1.18)") && cover.contains(".offset(y: size * 0.14)"))
        #expect(cover.contains("GroupBadgePhoto(name: name, url: url, size: size) { coverSquare(showsAing: false) } failed: { coverSquare(showsAing: true) }"),
                "받는 중에 아잉이를 보였다가 사진으로 바뀐다")
        #expect(!cover.contains("name.first") && !cover.contains("letterSquare"), "첫 글자 표지가 남았다")
    }
}
