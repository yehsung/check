import CheckCore
import CoreGraphics
import Foundation
import ImageIO

// 그룹 만들 때 사진 필수(맥 0.4.5 — 결재 #d_m5z8s2VhxRtW "맥은 지금 만드는 0.4.5에 넣기").
// 인계 `.claude/group-photo-required-1211/HANDOFF-common.md`(정본 — §1 만들기 · §2 순서 · 실패 · §3 띠 · §4 [지우기] 뺌)
//  + `HANDOFF-mac-045.md`(맥 자리). 서버 · CheckCore 계약은 그대로 — 옛 앱은 사진 없이 계속 만든다(SERVER-NOTE).
// ★ 사진 필수는 **사진 문(`groupPhotoDoorOpen` — features.team_photo)이 열렸을 때만**이다. 운영이 문을 닫으면 사진 칸 없이
//   지금 그대로 만들고 띠도 없다(만들기가 막히지 않게 — 공통 §1).
// ★ 올리는 길은 설정 [사진 바꾸기]와 같은 `sendGroupPhoto`(begin → 올리기 → set) 하나다 — 여기서 따로 짓지 않는다.

/// 만들기 칸에서 고른 사진 한 장 — 자르기 [완료]가 만든 384 JPEG 과 칸에 그릴 미리보기.
struct GroupCreatePhoto: Equatable {
    let id: UUID
    let jpeg: Data
    let preview: MessagePhotoImageBox
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// 한 번 올리기의 결과(`sendGroupPhoto`). 화면 상태는 부르는 쪽이 자기 자리에 그린다.
enum GroupPhotoSendOutcome {
    /// set 이 ok — 응답의 그룹 줄(없을 수 있다).
    case done(GroupSummary?)
    /// begin · set 거절(`status` nil = 함수 없음).
    case refused(RPCStatus?, reason: String?)
    /// 던져진 오류(네트워크 · Storage 403/413 · 만료 등). nil = begin 이 경로 없이 왔다.
    case failed(Error?)
    /// 로그아웃 · 계정 바뀜 — 아무것도 쓰지 않는다.
    case stale
}

/// 그룹 화면(맥 홈 팀 카드) 맨 위 띠 — 그룹장 · 부그룹장에게만, 사진이 없을 때만(공통 §3).
enum GroupPhotoBand: Equatable {
    /// ① 사진 없음(지금 사진 없는 그룹 · 옛 앱으로 만든 그룹) — [올리기].
    case prompt
    /// ② 만든 직후 올리기 실패 — [다시 올리기](고른 JPEG 을 고르기 없이 올린다).
    case failed
    /// ③ 운영자가 가림 — [올리기].
    case hidden
    /// ④ 운영자가 잠금 — 단추 없음.
    case locked

    var title: String {
        switch self {
        case .prompt: return GroupPhotoCopy.bandPromptTitle
        case .failed: return GroupPhotoCopy.bandFailedTitle
        case .hidden: return GroupPhotoCopy.bandHiddenTitle
        case .locked: return GroupPhotoCopy.locked
        }
    }

    var detail: String? {
        switch self {
        case .prompt: return GroupPhotoCopy.bandPromptDetail
        case .failed: return GroupPhotoCopy.bandFailedDetail
        case .hidden: return GroupPhotoCopy.bandHiddenDetail
        case .locked: return nil
        }
    }

    var button: String? {
        switch self {
        case .prompt, .hidden: return GroupPhotoCopy.bandUpload
        case .failed: return GroupPhotoCopy.bandRetry
        case .locked: return nil
        }
    }

    /// 실패 띠는 빨간 결(공통 §3 '실패는 danger 옅은 바탕').
    var isError: Bool { self == .failed }
}

/// 문구(공통 §1 · §3 글자 그대로 — 세 기기 같은 글자).
extension GroupPhotoCopy {
    static let createPick = "그룹 사진 고르기"
    static let createPickDetail = "사진 파일을 고르면 자르기 화면이 열려요"
    static let createPicked = "그룹 사진"
    static let createPickedDetail = "눌러서 바꾸기"
    /// 고른 뒤 사진 줄 읽는 말(공통 §6).
    static let createPickedSpoken = "그룹 사진, 눌러서 바꾸기"
    /// 사진 없이 [그룹 만들기]를 눌렀을 때 — 사진 줄 글이 빨갛게 이것으로.
    static let createNeedPhoto = "그룹 사진을 올려 주세요"
    /// 단추가 꺼진 꼴일 때 단추 아래 한 줄(사진 문이 열렸을 때만).
    static let createHint = "사진과 이름을 넣으면 만들 수 있어요"
    /// 만들기 → 사진 올리기가 도는 동안 단추 자리(맥).
    static let creating = "그룹을 만드는 중…"
    static let bandPromptTitle = "그룹 사진을 올려 주세요"
    static let bandPromptDetail = "그룹장·부그룹장에게만 보여요"
    static let bandFailedTitle = "그룹 사진을 올리지 못했어요"
    static let bandFailedDetail = "고른 사진을 다시 올릴 수 있어요"
    static let bandHiddenTitle = "운영자가 그룹 사진을 가렸어요"
    static let bandHiddenDetail = "새 사진을 올릴 수 있어요"
    static let bandUpload = "올리기"
    static let bandRetry = "다시 올리기"
    /// 이름 글자가 곁에 없는 자리의 사진 없는 표지(설정 '그룹 사진' 칸) 읽는 말(공통 §7).
    static let noPhotoSpoken = "그룹 사진 없음"
}

extension GroupPhotoDraft {
    /// 만들기 칸에서 고른 사진의 자리표(아직 그룹 id 가 없다). 설정 덮개(`visibleGroupPhotoDraft`)는 고른 그룹 id 와만 맞으므로
    /// 이 값은 설정 쪽에 서지 않는다.
    static let createTeamID = "create"
}

// MARK: - 판정(뷰와 스토어가 같은 하나를 쓴다)

extension WorkTimerStore {
    /// 만들기에 사진이 필요한가 — group 모드 ∧ 사진 문 열림. 닫혀 있으면 사진 칸 없이 지금 그대로 만든다.
    var groupCreateNeedsPhoto: Bool { isGroupMode && groupPhotoDoorOpen }

    /// 사진이 필요한데 아직 없다.
    var groupCreateMissingPhoto: Bool { groupCreateNeedsPhoto && groupPhoto.createPhoto == nil }

    /// [그룹 만들기]가 켜진 꼴인가 — 이름 있음 ∧ (문 닫힘 ∨ 사진 있음) ∧ 진행 중 아님.
    var groupCreateReady: Bool {
        !groupState.createName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !groupCreateMissingPhoto && !groupState.actionInFlight && !groupPhoto.creating
    }

    /// 사진 줄을 누를 수 있는가.
    var canPickCreateGroupPhoto: Bool {
        groupCreateNeedsPhoto && !groupPhoto.busy && !groupState.actionInFlight
    }

    /// 만들기 덮개에 그릴 사진 — 그룹 패널 · 허브 '만들기' · 만든 카드 전 · 사진이 필요할 때만.
    var visibleCreateGroupPhotoDraft: GroupPhotoDraft? {
        guard isGroupPanelVisible, case .hub(.create) = groupState.panelPage, groupCreateNeedsPhoto,
              createdTeamCode == nil, groupState.joinedGroupID == nil,
              let draft = groupPhoto.draft, draft.teamID == GroupPhotoDraft.createTeamID else { return nil }
        return draft
    }

    /// 그룹 패널이 덮을 자르기 덮개(설정 [사진 바꾸기] 또는 만들기 사진 줄).
    var visibleGroupPhotoCropDraft: GroupPhotoDraft? { visibleGroupPhotoDraft ?? visibleCreateGroupPhotoDraft }

    /// 그룹 화면 띠(공통 §3). 고른 그룹 · group 모드 · 사진 문 열림 · 내 역할 그룹장/부그룹장(`showsSelectedGroupPhotoSection`)이고
    /// **사진이 없을 때만**. 위에서부터 잠금 → 가림 → 만든 직후 실패 → 사진 없음.
    var groupPhotoBand: GroupPhotoBand? {
        guard showsSelectedGroupPhotoSection, let group = selectedGroup else { return nil }
        if GroupPhoto.url(path: group.photoPath) != nil { return nil }
        if group.photoLocked == true { return .locked }
        if group.photoHidden == true { return .hidden }
        if groupPhoto.failedCreatePhotos[group.teamId] != nil { return .failed }
        return .prompt
    }

    /// 띠의 둘째 줄 — 올리는 중 · 다시 올리기 실패 글이 있으면 그것, 아니면 띠 자기 글.
    var groupPhotoBandDetail: (text: String, isError: Bool)? {
        guard let band = groupPhotoBand else { return nil }
        if groupPhoto.uploading, band == .failed { return (GroupPhotoCopy.uploading, false) }
        if band == .failed, let notice = groupPhoto.bandNotice, groupPhoto.bandNoticeTeamID == selectedGroupID {
            return (notice.text, notice.isError)
        }
        return band.detail.map { ($0, false) }
    }
}

// MARK: - 만들기 사진 줄 · 만든 뒤 올리기 · 띠

extension WorkTimerStore {
    /// 사진 없이 [그룹 만들기]를 눌렀다 — 사진 줄이 빨갛고 한 번 흔들린다(요청 없음).
    func nudgeGroupCreatePhoto() {
        groupPhoto.createNudging = true
        groupPhoto.createNudgeCount += 1
    }

    /// 만들기 사진 줄 — 열기 창(설정 [사진 바꾸기]와 같은 `runModal` 길 · 새 창 없음) → 고른 파일 읽기 → 자르기 덮개.
    func pickCreateGroupPhoto() {
        guard canPickCreateGroupPhoto, !CheckPanelVisibility.isRunningTests else { return }
        guard let url = MessagePhotoPanels.pickFile(message: GroupPhotoCopy.pickerMessage) else { return }
        prepareCreateGroupPhoto(fileURL: url)
    }

    /// 고른 파일을 메인 밖에서 읽어(EXIF 방향 · ≤2048px) 만들기 덮개에 세운다. 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    func prepareCreateGroupPhoto(fileURL: URL) -> Task<Void, Never>? {
        guard canPickCreateGroupPhoto else { return nil }
        groupPhoto.prepareToken += 1
        let token = groupPhoto.prepareToken
        let generation = sessionGeneration
        groupPhoto.preparing = true
        groupPhoto.createNotice = nil
        groupPhoto.cropError = nil
        return Task { @MainActor in
            let box = await Task.detached(priority: .userInitiated) { () -> MessagePhotoImageBox? in
                (try? Data(contentsOf: fileURL)).flatMap(GroupPhotoRenderer.workingImage(from:)).map(MessagePhotoImageBox.init)
            }.value
            guard generation == sessionGeneration, token == groupPhoto.prepareToken else { return }
            groupPhoto.preparing = false
            guard isGroupPanelVisible, case .hub(.create) = groupState.panelPage, groupCreateNeedsPhoto else { return }
            guard let box else {
                groupPhoto.createNotice = GroupPhotoCopy.unreadable
                return
            }
            groupPhoto.draft = GroupPhotoDraft(id: UUID(), teamID: GroupPhotoDraft.createTeamID, image: box)
        }
    }

    /// 만들기 덮개 [완료] — 384 JPEG 을 만들어 **들고만 있는다**(올리지 않는다 — 그룹 id 가 아직 없다). 덮개를 닫고 칸에 미리보기.
    func commitCreateGroupPhotoCrop(_ rect: CGRect) async {
        guard let draft = visibleCreateGroupPhotoDraft else { return }
        let generation = sessionGeneration
        groupPhoto.uploading = true
        groupPhoto.cropError = nil
        defer { if generation == sessionGeneration { groupPhoto.uploading = false } }
        let image = draft.image
        let jpeg = await Task.detached(priority: .userInitiated) { GroupPhotoRenderer.render(image.image, crop: rect) }.value
        guard generation == sessionGeneration, groupPhoto.draft?.id == draft.id else { return }
        guard let jpeg, let preview = Self.groupPhotoPreview(jpeg) else {
            groupPhoto.cropError = GroupPhotoCopy.failed
            return
        }
        groupPhoto.createPhoto = GroupCreatePhoto(id: UUID(), jpeg: jpeg, preview: MessagePhotoImageBox(preview))
        groupPhoto.createNudging = false
        groupPhoto.createNotice = nil
        groupPhoto.draft = nil
    }

    /// 덮개 [완료] 한 곳 — 만들기 사진이면 들고만 있고, 설정 사진이면 바로 올린다.
    func commitGroupPhotoCropOverlay(_ draft: GroupPhotoDraft, rect: CGRect) async {
        if draft.teamID == GroupPhotoDraft.createTeamID {
            await commitCreateGroupPhotoCrop(rect)
        } else {
            await commitGroupPhotoCrop(rect)
        }
    }

    /// JPEG → 칸 미리보기 그림(384px).
    nonisolated static func groupPhotoPreview(_ jpeg: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// 만든 직후 새 그룹에 사진을 올린다(공통 §2 ②~④). 실패하면 **그룹은 그대로** 두고 JPEG 을 그 그룹 id 로 들고 있는다 —
    /// 그룹 화면 띠가 [다시 올리기]로 고르기 없이 올린다. 문이 그 사이 닫혔으면(not_enabled · 함수 없음 · unauthorized) 띠도 없다.
    func uploadCreatedGroupPhoto(_ jpeg: Data, teamID: String) async {
        let generation = sessionGeneration
        switch await sendGroupPhoto(jpeg, teamID: teamID) {
        case .stale:
            return
        case .done(let team):
            groupPhoto.failedCreatePhotos[teamID] = nil
            await applyGroupPhotoTeam(team, teamID: teamID)
        case .refused(let status, let reason):
            let decision = Self.groupPhotoRefusal(status, reason: reason, failed: GroupPhotoCopy.failed)
            if decision.closesDoor {
                groupPhoto.serverClosed = true
                return
            }
            groupPhoto.failedCreatePhotos[teamID] = jpeg
            if decision.rereadMembership {
                await confirmGroupMembership()
                guard generation == sessionGeneration else { return }
            }
        case .failed:
            groupPhoto.failedCreatePhotos[teamID] = jpeg
        }
    }

    /// 띠 [다시 올리기] — 만든 직후 실패해 들고 있던 JPEG 을 고르기 없이 올린다. 결과 글은 띠 둘째 줄.
    func retryCreatedGroupPhoto() async {
        guard canChangeSelectedGroupPhoto, session != nil, let teamID = selectedGroupID,
              let jpeg = groupPhoto.failedCreatePhotos[teamID] else { return }
        let generation = sessionGeneration
        groupPhoto.uploading = true
        groupPhoto.bandNotice = nil
        groupPhoto.bandNoticeTeamID = teamID
        defer { if generation == sessionGeneration { groupPhoto.uploading = false } }
        switch await sendGroupPhoto(jpeg, teamID: teamID) {
        case .stale:
            return
        case .done(let team):
            groupPhoto.failedCreatePhotos[teamID] = nil
            await applyGroupPhotoTeam(team, teamID: teamID)
        case .refused(let status, let reason):
            let decision = Self.groupPhotoRefusal(status, reason: reason, failed: GroupPhotoCopy.failed)
            if decision.closesDoor { groupPhoto.serverClosed = true }
            if decision.rereadMembership {
                await confirmGroupMembership()
                guard generation == sessionGeneration else { return }
            }
            groupPhoto.bandNotice = GroupPhotoNotice(text: decision.text, isError: true)
        case .failed(let error):
            if let error, case .cancelled = classifyAuthError(error) { return }
            let text = error.map { Self.groupPhotoErrorText($0, fallback: GroupPhotoCopy.failed) } ?? GroupPhotoCopy.failed
            groupPhoto.bandNotice = GroupPhotoNotice(text: text, isError: true)
        }
    }

    /// 띠 [올리기] — 설정의 [사진 바꾸기]와 같은 길(고르기 → 자르기 → 올리기). 자르기 덮개가 그룹 설정 화면에 서므로 그 화면을 먼저 연다.
    func uploadGroupPhotoFromBand() {
        guard canChangeSelectedGroupPhoto else { return }
        groupPhoto.bandNotice = nil
        openGroupPanel(.settings)
        pickGroupPhoto()
    }

    /// 띠 단추 하나(갈래에 따라 [올리기] · [다시 올리기]).
    func tapGroupPhotoBandButton() {
        switch groupPhotoBand {
        case .failed: Task { @MainActor in await retryCreatedGroupPhoto() }
        case .prompt, .hidden: uploadGroupPhotoFromBand()
        case .locked, nil: return
        }
    }
}
