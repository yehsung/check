import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔아이폰 1.0.24 · 그룹 사진 바꾸기〕 결재 #d_Wdx0CTVbxgkL(바꾸기는 1.0.24) · #d_juIw4xHqPWH9(소마 예외 없음) ·
/// 인계 `.claude/group-photo-1206/HANDOFF-ios.md` B5-2 · B5-3 · 계약 CONTRACT.md §2 · §8-3 · §8-5 · §8-7.
/// 스위치(`app_config.team_photo_enabled`)는 새 웹 관리 뒤에 켠다(#d_7oTkpPLM8cQ6) — 꺼진 동안 입구 · 요청 · 문구가 없음을 함께 잰다.
@MainActor
@Suite("1.0.24 — 그룹 사진 바꾸기", .serialized)
struct V1024GroupPhotoEditTests {
    nonisolated static let path = V1023GroupPhotoViewTests.path
    nonisolated static let path2 = V1023GroupPhotoViewTests.path2
    nonisolated static let project = V1023GroupPhotoViewTests.project
    static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0xFF, 0xD9])

    static func url(_ path: String, project: URL = project) -> URL { V1023GroupPhotoViewTests.url(path, project: project) }

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static func boot(photo: String?) -> AppBootstrap {
        let field = photo.map { #","team_photo":\#($0)"# } ?? ""
        return decode(AppBootstrap.self, """
        {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true\(field)},
         "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":true,"age_confirmed":true,"terms_version":"2026-12-01"},
         "limits":{"teams_max":4}}
        """)
    }

    /// `team__mine_row` 한 줄(응답의 `team`).
    static func teamRow(path: String?, hidden: Bool = false, locked: Bool = false, mine: Bool = false) -> String {
        let photo = path.map { "\"\($0)\"" } ?? "null"
        return #"{"team_id":"g-w","name":"주말 스터디","role":"owner","visibility":"public","member_count":6,"photo_path":\#(photo),"photo_hidden":\#(hidden),"photo_locked":\#(locked),"photo_mine":\#(mine)}"#
    }

    static let teamMine = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-soma","name":"소마 15기","role":"owner","visibility":"private","admin_managed":true,"member_count":79,"photo_path":"\(path)"},
     {"team_id":"g-w","name":"주말 스터디","role":"deputy","visibility":"public","member_count":6,"photo_path":null,"photo_hidden":true},
     {"team_id":"g-x","name":"잠긴 그룹","role":"member","visibility":"public","member_count":3,"photo_path":"\(path2)","photo_locked":true}]}
    """

    private static func launched(_ label: String) async -> PushHarness {
        let harness = PushHarness(label: label)
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    private static func uploads(_ harness: PushHarness) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.path.hasPrefix("/storage/v1/object/team-photos/") }
    }

    private static func begin(_ path: String) -> MobileStubResponse {
        .json(#"{"status":"ok","path":"\#(path)","expires_at":"2026-12-07T10:00:00Z"}"#)
    }

    /// 그룹 둘 — 주말 스터디(내가 그룹장 · 사진 있음) · 소마(운영자 관리 · 내가 부그룹장). 문 열림.
    private static func store(_ answer: @escaping (GroupWrite) -> GroupWriteResult) -> (GroupsStore, Recorder) {
        let store = GroupsStore()
        store.setVisible(true)
        store.teamPhotoOpen = true
        store.apply(items: [GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6, photoURL: url(path)),
                            GroupChipItem(id: "g-soma", name: "소마 15기", memberCount: 79)],
                    cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", role: .owner, memberCount: 6, photoURL: url(path)),
                            GroupCardState(groupID: "g-soma", name: "소마 15기", role: .deputy, adminManaged: true, memberCount: 79)])
        store.applyChat(rows: [GroupChatRowState(id: "g-w", name: "주말 스터디", memberCount: 6, unread: 0, photoURL: url(path))])
        let recorder = Recorder()
        store.writeCall = { write in
            recorder.writes.append(write)
            return answer(write)
        }
        store.refreshCall = { refresh in recorder.refreshes.append(refresh) }
        return (store, recorder)
    }

    @MainActor
    final class Recorder {
        var writes: [GroupWrite] = []
        var refreshes: [GroupRefresh] = []
    }

    // MARK: ① 서버 답 → 갈래(B3-5 표)

    @Test("답 → 갈래: ok = 바뀜(사진 · 가림 · 잠금 · 내가 올림) · forbidden{photo_locked} = 잠김 · forbidden{role} · suspended · rate_limited · not_enabled · unauthorized · invalid_photo 다섯 · invalid · 망 · 모르는 값")
    func mapsPhotoOutcome() {
        let team = Self.decode(GroupSummary.self, Self.teamRow(path: Self.path, mine: true))
        #expect(GroupsServerMapping.photoOutcome(status: .ok, reason: nil, team: team, projectURL: Self.project)
                == .changed(photoURL: Self.url(Self.path), hidden: false, locked: false, mine: true))
        let removed = Self.decode(GroupSummary.self, Self.teamRow(path: nil, locked: true))
        #expect(GroupsServerMapping.photoOutcome(status: .ok, reason: nil, team: removed, projectURL: Self.project)
                == .changed(photoURL: nil, hidden: false, locked: true, mine: false))
        #expect(GroupsServerMapping.photoOutcome(status: .forbidden, reason: "photo_locked", team: nil, projectURL: nil) == .locked)
        #expect(GroupsServerMapping.photoOutcome(status: .forbidden, reason: "role", team: nil, projectURL: nil) == .forbidden)
        #expect(GroupsServerMapping.photoOutcome(status: .forbidden, reason: nil, team: nil, projectURL: nil) == .forbidden)
        #expect(GroupsServerMapping.photoOutcome(status: .suspended, reason: nil, team: nil, projectURL: nil) == .suspended)
        #expect(GroupsServerMapping.photoOutcome(status: .rateLimited, reason: nil, team: nil, projectURL: nil) == .rateLimited)
        #expect(GroupsServerMapping.photoOutcome(status: .notEnabled, reason: nil, team: nil, projectURL: nil) == .notEnabled)
        #expect(GroupsServerMapping.photoOutcome(status: .unauthorized, reason: nil, team: nil, projectURL: nil) == .notEnabled)
        for reason in ["bad_path", "missing", "used", "expired", "bad_file"] {
            #expect(GroupsServerMapping.photoOutcome(status: .invalidPhoto, reason: reason, team: nil, projectURL: nil) == .failed, "\(reason)")
        }
        #expect(GroupsServerMapping.photoOutcome(status: .invalid, reason: nil, team: nil, projectURL: nil) == .failed)
        #expect(GroupsServerMapping.photoOutcome(status: .rateLimit, reason: nil, team: nil, projectURL: nil) == .failed,
                "신고 한도 낱말(rate_limit)을 사진 한도(rate_limited)로 읽었다")
        #expect(GroupsServerMapping.photoOutcome(status: nil, reason: nil, team: nil, projectURL: nil) == .failed)
        #expect(GroupsServerMapping.photoOutcome(status: RPCStatus(rawValue: "weird"), reason: nil, team: nil, projectURL: nil) == .failed)
    }

    @Test("글자: 바꿈 · 지움 성공 · 거절 셋은 같은 글자 · 실패는 올리기 · 지우기가 다른 글자(계약 §8-3-1) · 한도 · 정지")
    func photoTexts() {
        let changed = GroupPhotoOutcome.changed(photoURL: nil, hidden: false, locked: false, mine: false)
        #expect(GroupsRules.photoText(changed, removing: false) == "그룹 사진을 바꿨어요")
        #expect(GroupsRules.photoText(changed, removing: true) == "그룹 사진을 지웠어요")
        for removing in [false, true] {
            #expect(GroupsRules.photoText(.forbidden, removing: removing) == "그룹장·부그룹장만 바꿀 수 있어요")
            #expect(GroupsRules.photoText(.locked, removing: removing) == "운영자가 그룹 사진 바꾸기를 잠갔어요")
            #expect(GroupsRules.photoText(.suspended, removing: removing) == "이용이 정지된 계정이라 할 수 없어요")
        }
        #expect(GroupsRules.photoText(.rateLimited, removing: false) == "오늘은 그룹 사진을 더 바꿀 수 없어요")
        for outcome in [GroupPhotoOutcome.failed, .notEnabled] {
            #expect(GroupsRules.photoText(outcome, removing: false) == "올리지 못했어요. 다시 시도해 주세요")
            #expect(GroupsRules.photoText(outcome, removing: true) == "지우지 못했어요. 다시 시도해 주세요")
        }
        #expect(GroupsText.photoUploading == "사진을 올리는 중…" && GroupsText.photoRemoving == "사진을 지우는 중…")
        #expect(GroupsText.photoCropHint == "끌어서 옮기고, 두 손가락으로 크기를 맞춰요" && GroupsText.photoCropTitle == "사진 맞추기")
        #expect(GroupsText.photoHiddenNote == "운영자가 그룹 사진을 가렸어요. 새 사진을 올릴 수 있어요")
        #expect(GroupsText.photoUnreadable == "이 사진은 쓸 수 없어요. 다른 사진을 골라 주세요")
        #expect(GroupsText.reportWhichTitle == "무엇을 신고할까요?" && GroupsText.reportPhotoTitle == "그룹 사진을 신고할까요?")
        #expect(GroupsText.reportGroupFlag == "그룹 신고" && GroupsText.reportPhotoFlag == "그룹 사진 신고")
    }

    // MARK: ② 판정(순수)

    @Test("바꾸기 역할: 그룹장 · 부그룹장 참 · 그룹원 거짓 · 운영자 관리(소마) 그룹장 · 부그룹장도 참 — canManage 와 다르다")
    func editRole() {
        func card(_ role: GroupCardState.Role, soma: Bool = false) -> GroupCardState {
            GroupCardState(groupID: "g", name: "가", role: role, adminManaged: soma, memberCount: 3)
        }
        #expect(GroupsRules.canEditGroupPhoto(card(.owner)) && GroupsRules.canEditGroupPhoto(card(.deputy)))
        #expect(!GroupsRules.canEditGroupPhoto(card(.member)))
        #expect(GroupsRules.canEditGroupPhoto(card(.owner, soma: true)) && GroupsRules.canEditGroupPhoto(card(.deputy, soma: true)))
        #expect(!GroupsRules.canEditGroupPhoto(card(.member, soma: true)))
        #expect(!GroupsRules.canManage(card(.owner, soma: true)), "기준선: 소마 관리 칸은 여전히 닫혀 있어야 한다")
        #expect(GroupRole.owner.canEditGroupPhoto && GroupRole.deputy.canEditGroupPhoto && !GroupRole.member.canEditGroupPhoto)
    }

    @Test("안내 줄: 잠금이 가림보다 앞선다 · 가림은 경로와 상관없다(§8-3-12) · 둘 다 아니면 없음")
    func photoNote() {
        #expect(GroupsRules.photoNote(locked: true, hidden: true) == .locked)
        #expect(GroupsRules.photoNote(locked: true, hidden: false) == .locked)
        #expect(GroupsRules.photoNote(locked: false, hidden: true) == .hidden)
        #expect(GroupsRules.photoNote(locked: false, hidden: false) == nil)
    }

    @Test("신고 고르기: 문 · 사진 · photo_mine · 그룹장(§8-7-3 — 자기 그룹 이름 신고 없음) — 그룹원은 자기 그룹 사진을 고른다(§8-3-17)")
    func reportChoices() {
        func card(_ role: GroupCardState.Role, mine: Bool = false) -> GroupCardState {
            GroupCardState(groupID: "g", name: "가", role: role, memberCount: 3, photoMine: mine)
        }
        // 남의 그룹(카드 없음)
        #expect(GroupsRules.reportChoices(card: nil, photoOpen: true, hasPhoto: true) == [.name, .photo])
        #expect(GroupsRules.reportChoices(card: nil, photoOpen: false, hasPhoto: true) == [.name], "문이 닫혔는데 사진을 골랐다")
        #expect(GroupsRules.reportChoices(card: nil, photoOpen: true, hasPhoto: false) == [.name])
        // 그룹원 · 부그룹장 — 남이 올린 사진
        #expect(GroupsRules.reportChoices(card: card(.member), photoOpen: true, hasPhoto: true) == [.name, .photo])
        #expect(GroupsRules.reportChoices(card: card(.deputy), photoOpen: true, hasPhoto: true) == [.name, .photo])
        #expect(GroupsRules.reportChoices(card: card(.member, mine: true), photoOpen: true, hasPhoto: true) == [.name])
        // 그룹장 — 이름은 없고, 부그룹장이 올린 사진이면 사진만 · 사진 없음 · 내가 올림 · 문 닫힘이면 아무것도(줄 숨김)
        #expect(GroupsRules.reportChoices(card: card(.owner), photoOpen: true, hasPhoto: true) == [.photo])
        #expect(GroupsRules.reportChoices(card: card(.owner), photoOpen: true, hasPhoto: false).isEmpty)
        #expect(GroupsRules.reportChoices(card: card(.owner, mine: true), photoOpen: true, hasPhoto: true).isEmpty)
        #expect(GroupsRules.reportChoices(card: card(.owner), photoOpen: false, hasPhoto: true).isEmpty)
        #expect(GroupsRules.photoReportable(photoMine: false, hasPhoto: true, gateOpen: true))
        #expect(!GroupsRules.photoReportable(photoMine: true, hasPhoto: true, gateOpen: true))
        #expect(!GroupsRules.photoReportable(photoMine: false, hasPhoto: false, gateOpen: true))
        #expect(!GroupsRules.photoReportable(photoMine: false, hasPhoto: true, gateOpen: false))
    }

    @Test("리그 줄: 문 닫힘 · 내 줄 → 없음 · 이름 보임 → 그룹 신고(사진 상관없음) · 이름 가림 + 사진 + 사진 문 → 사진만 · 사진 없음 · 문 닫힘 → 없음")
    func leagueReport() {
        let other = GroupLeagueRowState(id: "a", name: "가", visibleMembers: 3, averageSeconds: 0)
        let otherPhoto = GroupLeagueRowState(id: "a", name: "가", visibleMembers: 3, averageSeconds: 0, photoURL: Self.url(Self.path))
        let mine = GroupLeagueRowState(id: "b", name: "나", visibleMembers: 3, averageSeconds: 0, isMine: true, photoURL: Self.url(Self.path))
        let hidden = GroupLeagueRowState(id: "c", name: "", visibleMembers: 3, averageSeconds: 0, nameHidden: true)
        let hiddenPhoto = GroupLeagueRowState(id: "c", name: "", visibleMembers: 3, averageSeconds: 0, photoURL: Self.url(Self.path), nameHidden: true)
        #expect(GroupsRules.leagueReport(other, canReport: true, photoOpen: false) == .group)
        #expect(GroupsRules.leagueReport(otherPhoto, canReport: true, photoOpen: true) == .group)
        #expect(GroupsRules.leagueReport(other, canReport: false, photoOpen: true) == nil)
        #expect(GroupsRules.leagueReport(mine, canReport: true, photoOpen: true) == nil, "내 그룹 줄에 신고를 달았다(§8-7-1)")
        #expect(GroupsRules.leagueReport(hidden, canReport: true, photoOpen: true) == nil)
        #expect(GroupsRules.leagueReport(hiddenPhoto, canReport: true, photoOpen: true) == .photoOnly)
        #expect(GroupsRules.leagueReport(hiddenPhoto, canReport: true, photoOpen: false) == nil, "스위치가 꺼졌는데 사진 신고를 열었다")
        #expect(GroupsRules.leagueReport(hiddenPhoto, canReport: false, photoOpen: true) == nil)
    }

    @Test("공개 줄: 매핑 name null → 이름 가림 · 판정 — 문 닫힘 · 내 그룹 줄 없음(§8-7-1) · 이름 보임 → 그룹 신고 · 이름 가림 + 사진 + 문 → 사진만 · 그 밖 없음")
    func publicReport() {
        let items = Self.decode(PublicGroupPage.self, """
        {"status":"ok","items":[{"team_id":"g-a","name":null,"name_hidden":true,"member_count":3,"photo_path":"\(Self.path)"},
                                {"team_id":"g-b","name":"새벽 커피단","member_count":12}]}
        """).items ?? []
        let rows = items.map { GroupsServerMapping.publicRow($0, projectURL: Self.project) }
        #expect(rows.map(\.nameHidden) == [true, false] && rows[0].name == "" && rows[0].photoURL == Self.url(Self.path))
        let hidden = rows[0]
        var hiddenNoPhoto = rows[0]
        hiddenNoPhoto.photoURL = nil
        var hiddenMine = rows[0]
        hiddenMine.isMember = true
        var namedMine = rows[1]
        namedMine.isMember = true
        #expect(GroupsRules.publicReport(rows[1], canReport: true, photoOpen: false) == .group)
        #expect(GroupsRules.publicReport(rows[1], canReport: false, photoOpen: true) == nil)
        #expect(GroupsRules.publicReport(hidden, canReport: true, photoOpen: true) == .photoOnly)
        #expect(GroupsRules.publicReport(hidden, canReport: true, photoOpen: false) == nil)
        #expect(GroupsRules.publicReport(hiddenNoPhoto, canReport: true, photoOpen: true) == nil)
        #expect(GroupsRules.publicReport(hiddenMine, canReport: true, photoOpen: true) == nil)
        #expect(GroupsRules.publicReport(namedMine, canReport: true, photoOpen: true) == nil, "자기 그룹 신고는 그룹 설정으로만(§8-7-1)")
    }

    // MARK: ③ 문 · 매핑

    @Test("문: groups_ui ∧ team_photo == true 만 연다 · 칸 없음 · false · 로그아웃은 닫는다 — team_mine 의 가림(경로 null) · 잠금 · 내가 올림을 카드에")
    func bootAndMapping() async throws {
        let harness = await Self.launched("gpedit-boot")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        sync.apply(Self.boot(photo: "true"))
        #expect(groups.teamPhotoOpen)
        sync.apply(Self.boot(photo: "false"))
        #expect(!groups.teamPhotoOpen)
        sync.apply(Self.boot(photo: nil))
        #expect(!groups.teamPhotoOpen, "스위치 칸이 없는 서버(지금 운영)에서 입구를 열었다")
        sync.apply(Self.boot(photo: "true"))

        sync.applyGroups(Self.decode(GroupList.self, Self.teamMine), unread: nil)
        let soma = try #require(groups.cards["g-soma"])
        #expect(soma.adminManaged && soma.role == .owner && groups.canEditGroupPhoto("g-soma"), "소마 그룹장에게 사진 칸을 닫았다")
        let weekend = try #require(groups.cards["g-w"])
        #expect(weekend.photoURL == nil && weekend.photoHidden && !weekend.photoLocked)
        #expect(GroupsRules.photoNote(locked: weekend.photoLocked, hidden: weekend.photoHidden) == .hidden, "경로가 없어서 가림 안내를 뺐다")
        #expect(groups.cards["g-x"]?.photoLocked == true && !groups.canEditGroupPhoto("g-x"), "그룹원에게 사진 칸을 열었다")

        groups.reset()
        #expect(!groups.teamPhotoOpen)
    }

    // MARK: ④ 사슬 begin → 올리기 → set (시험 서비스)

    @Test("사슬: begin → 올리기(team-photos/<path> · image/jpeg · x-upsert · cache-control 없음) → set(p_team_id · p_path) → 바뀜 · 내가 올림")
    func chainHappy() async throws {
        let harness = await Self.launched("gpedit-chain")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate {
            $0["team_photo_begin"] = Self.begin(Self.path)
            $0["team_set_photo"] = .json(#"{"status":"ok","team":\#(Self.teamRow(path: Self.path, mine: true))}"#)
        }
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"Key":"team-photos/x"}"#) }
        let result = await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg))
        let project = URL(string: "https://\(harness.host)")!
        #expect(result == .groupPhoto(.changed(photoURL: Self.url(Self.path, project: project), hidden: false, locked: false, mine: true)))

        let all = baseRequests(host: harness.host)
        let order = all.compactMap { request -> String? in
            if request.rpcName == "team_photo_begin" { return "begin" }
            if request.rpcName == "team_set_photo" { return "set" }
            if request.path.hasPrefix("/storage/v1/object/team-photos/") { return "upload" }
            return nil
        }
        #expect(order == ["begin", "upload", "set"])
        let upload = try #require(Self.uploads(harness).first)
        #expect(upload.method == "POST" && upload.path == "/storage/v1/object/team-photos/\(Self.path)")
        let headers = Dictionary(uniqueKeysWithValues: upload.headers.map { ($0.key.lowercased(), $0.value) })
        #expect(headers["content-type"] == "image/jpeg")
        #expect(headers["x-upsert"] == nil && headers["cache-control"] == nil, "덮어쓰기 · 긴 캐시 머리를 실었다")
        // 시험 호스트는 빌드를 몰라 x-aing-client 를 싣지 않는다 — 머리는 authorizedRequest 한 곳에서(아래 소스 계약 · URLRequest( 없음).
        let rpcHeaders = Dictionary(uniqueKeysWithValues: (Self.requests(harness, "team_photo_begin").first?.headers ?? [:]).map { ($0.key.lowercased(), $0.value) })
        #expect(headers["authorization"]?.hasPrefix("Bearer ") == true && headers["authorization"] == rpcHeaders["authorization"],
                "올리기가 로그인 토큰을 싣지 않았다")
        #expect(headers["x-aing-client"] == rpcHeaders["x-aing-client"])
        #expect(Self.requests(harness, "team_photo_begin").first?.bodyText.contains(#""p_team_id":"g-w""#) == true)
        let set = try #require(Self.requests(harness, "team_set_photo").first)
        #expect(set.bodyText.contains(#""p_team_id":"g-w""#) && set.bodyText.contains(#""p_path":"\#(Self.path)""#))
    }

    @Test("사슬 뒤: 바뀜 · 잠김 · 권한 거절은 team_mine 을 한 번 다시 읽는다(역할 · 잠금 · 입구를 서버 값으로) · 한도 · 실패는 읽지 않는다")
    func chainRefreshesGroups() async throws {
        let harness = await Self.launched("gpedit-refresh")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.model.groups.setVisible(true)
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_photo_begin"] = Self.begin(Self.path)
        }
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"Key":"ok"}"#) }
        await baseYield(turns: 30)
        func mine() -> Int { Self.requests(harness, "team_mine").count }
        let table: [(String, Bool)] = [
            (#"{"status":"ok","team":\#(Self.teamRow(path: Self.path, mine: true))}"#, true),
            (#"{"status":"rate_limited"}"#, false),
            (#"{"status":"forbidden","reason":"photo_locked"}"#, true),
            (#"{"status":"invalid"}"#, false),
            (#"{"status":"forbidden","reason":"role"}"#, true),
        ]
        for (json, reads) in table {
            harness.rpc.mutate { $0["team_set_photo"] = .json(json) }
            let before = mine()
            _ = await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg))
            if reads {
                #expect(await baseWaitUntil { mine() == before + 1 }, "\(json) 뒤에 team_mine 을 다시 읽지 않았다")
            } else {
                await baseYield(turns: 60)
                #expect(mine() == before, "\(json) 뒤에 team_mine 을 읽었다")
            }
        }
    }

    @Test("사슬: 올리는 동안 계정이 바뀌면(로그아웃 → 다시 로그인) set 을 보내지 않는다 — 새 계정 토큰으로 앞 계정 경로를 적지 않게")
    func chainDropsAfterAccountSwitch() async throws {
        let harness = await Self.launched("gpedit-switch")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate {
            $0["team_photo_begin"] = Self.begin(Self.path)
            $0["team_set_photo"] = .json(#"{"status":"ok","team":\#(Self.teamRow(path: Self.path))}"#)
        }
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = MobileStubResponse.json(#"{"Key":"ok"}"#, delay: 0.5) }
        let task = Task { await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) }
        #expect(await baseWaitUntil { !Self.uploads(harness).isEmpty })
        await harness.model.session.signOut()
        await harness.model.session.signIn(email: "push@aing-check.invalid", password: "pw")
        #expect(harness.model.session.phase != .signedOut)
        #expect(await task.value == .groupPhoto(.failed))
        #expect(Self.requests(harness, "team_set_photo").isEmpty, "계정이 바뀐 뒤 set 을 보냈다")
    }

    @Test("사슬: set 이 expired 면 begin 부터 한 번만 다시(새 경로) · 두 번째도 expired 면 실패(세 번째 없음) · used 도 같다")
    func chainRetriesOnce() async throws {
        let harness = await Self.launched("gpedit-retry")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"Key":"ok"}"#) }
        harness.firstCallOverride.mutate {
            $0["team_photo_begin"] = Self.begin(Self.path)
            $0["team_set_photo"] = .json(#"{"status":"invalid_photo","reason":"expired"}"#)
        }
        harness.rpc.mutate {
            $0["team_photo_begin"] = Self.begin(Self.path2)
            $0["team_set_photo"] = .json(#"{"status":"ok","team":\#(Self.teamRow(path: Self.path2, mine: true))}"#)
        }
        let first = await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg))
        guard case .groupPhoto(.changed) = first else { Issue.record("한 번 다시 해서 바뀌어야 한다: \(first)"); return }
        #expect(Self.requests(harness, "team_photo_begin").count == 2 && Self.requests(harness, "team_set_photo").count == 2)
        #expect(Self.uploads(harness).map(\.path) == ["/storage/v1/object/team-photos/\(Self.path)", "/storage/v1/object/team-photos/\(Self.path2)"],
                "다시 할 때 같은 경로를 썼다")

        // 계속 expired → 두 번째에서 멈춘다.
        harness.rpc.mutate { $0["team_set_photo"] = .json(#"{"status":"invalid_photo","reason":"used"}"#) }
        let second = await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg))
        #expect(second == .groupPhoto(.failed))
        #expect(Self.requests(harness, "team_photo_begin").count == 4 && Self.requests(harness, "team_set_photo").count == 4
                && Self.uploads(harness).count == 4, "다시 하기를 한 번보다 많이 했다")
    }

    @Test("사슬: bad_file · bad_path · missing 은 다시 하지 않는다 · 올리기 409 는 set 으로 · 올리기 403 은 실패(set 없음)")
    func chainNoRetry() async throws {
        let harness = await Self.launched("gpedit-noretry")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate { $0["team_photo_begin"] = Self.begin(Self.path) }
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"Key":"ok"}"#) }
        var sets = 0
        for reason in ["bad_file", "bad_path", "missing"] {
            harness.rpc.mutate { $0["team_set_photo"] = .json(#"{"status":"invalid_photo","reason":"\#(reason)"}"#) }
            #expect(await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) == .groupPhoto(.failed), "\(reason)")
            sets += 1
            #expect(Self.requests(harness, "team_set_photo").count == sets, "\(reason) 를 다시 했다")
        }
        #expect(Self.requests(harness, "team_photo_begin").count == 3 && Self.uploads(harness).count == 3)

        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"statusCode":"409","error":"Duplicate"}"#, status: 409) }
        harness.rpc.mutate { $0["team_set_photo"] = .json(#"{"status":"ok","team":\#(Self.teamRow(path: Self.path))}"#) }
        guard case .groupPhoto(.changed) = await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) else {
            Issue.record("409(우리 앞 시도)에서 set 으로 가지 않았다"); return
        }
        #expect(Self.requests(harness, "team_set_photo").count == 4)

        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"statusCode":"403","error":"Unauthorized"}"#, status: 403) }
        #expect(await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) == .groupPhoto(.failed))
        #expect(Self.requests(harness, "team_set_photo").count == 4, "올리기가 거절됐는데 set 을 불렀다")
    }

    @Test("사슬: begin 잠김 · 한도 · 정지 → 올리기 0건 · 함수 없음(404) → 입구 닫기 갈래 · 망 → 실패 · 로그아웃(세대 바뀜) → 실패 · 올리기 없음")
    func chainBeginRefusals() async throws {
        let harness = await Self.launched("gpedit-begin")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.pathPrefixes.mutate { $0["/storage/v1/object/team-photos/"] = .json(#"{"Key":"ok"}"#) }
        let table: [(String, GroupPhotoOutcome)] = [
            (#"{"status":"forbidden","reason":"photo_locked"}"#, .locked),
            (#"{"status":"forbidden","reason":"role"}"#, .forbidden),
            (#"{"status":"rate_limited","retry_after_seconds":3600}"#, .rateLimited),
            (#"{"status":"suspended"}"#, .suspended),
            (#"{"status":"not_enabled"}"#, .notEnabled),
            (#"{"status":"ok","path":"a/b.jpg"}"#, .failed),
        ]
        for (json, outcome) in table {
            harness.rpc.mutate { $0["team_photo_begin"] = .json(json) }
            #expect(await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) == .groupPhoto(outcome), "\(json)")
        }
        #expect(Self.uploads(harness).isEmpty && Self.requests(harness, "team_set_photo").isEmpty)

        harness.rpc.mutate { $0.removeValue(forKey: "team_photo_begin") }
        #expect(await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) == .groupPhoto(.notEnabled), "함수 없는 서버를 실패로 읽었다")
        harness.rpc.mutate { $0["team_photo_begin"] = .networkFailure() }
        #expect(await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) == .groupPhoto(.failed), "망 오류를 함수 없음으로 읽었다")

        harness.rpc.mutate { $0["team_photo_begin"] = MobileStubResponse.json(#"{"status":"ok","path":"\#(Self.path)"}"#, delay: 0.4) }
        let task = Task { await sync.write(.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)) }
        try await Task.sleep(for: .milliseconds(100))
        await harness.model.session.signOut()
        #expect(await task.value == .groupPhoto(.failed))
        #expect(Self.uploads(harness).isEmpty, "로그아웃한 뒤에 올렸다")
    }

    @Test("지우기: team_remove_photo(p_team_id) → 첫 글자(경로 null) · 함수 없음 → 입구 닫기 갈래 · 망 → 실패")
    func removeChain() async throws {
        let harness = await Self.launched("gpedit-remove")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate { $0["team_remove_photo"] = .json(#"{"status":"ok","team":\#(Self.teamRow(path: nil))}"#) }
        #expect(await sync.write(.removeGroupPhoto(groupID: "g-w")) == .groupPhoto(.changed(photoURL: nil, hidden: false, locked: false, mine: false)))
        #expect(Self.requests(harness, "team_remove_photo").first?.bodyText.contains(#""p_team_id":"g-w""#) == true)
        #expect(Self.uploads(harness).isEmpty, "지우기에서 Storage 를 건드렸다(파일은 청소가 지운다)")
        harness.rpc.mutate { $0.removeValue(forKey: "team_remove_photo") }
        #expect(await sync.write(.removeGroupPhoto(groupID: "g-w")) == .groupPhoto(.notEnabled))
        harness.rpc.mutate { $0["team_remove_photo"] = .networkFailure() }
        #expect(await sync.write(.removeGroupPhoto(groupID: "g-w")) == .groupPhoto(.failed))
    }

    @Test("신고: 그룹 사진 → report_target(p_kind team_photo · p_team_id) · 그룹 이름은 그대로 team_name")
    func reportKind() async throws {
        let harness = await Self.launched("gpedit-report")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate { $0["report_target"] = .json(#"{"status":"ok","report_id":"r-1"}"#) }
        #expect(await sync.write(.report(.groupPhoto(groupID: "g-a"), .inappropriate, detail: nil)) == .ok)
        #expect(await sync.write(.report(.group(groupID: "g-a"), .spam, detail: nil)) == .ok)
        let bodies = Self.requests(harness, "report_target").map(\.bodyText)
        #expect(bodies.count == 2)
        #expect(bodies.first?.contains(#""p_kind":"team_photo""#) == true && bodies.first?.contains(#""p_team_id":"g-a""#) == true)
        #expect(bodies.last?.contains(#""p_kind":"team_name""#) == true)
    }

    // MARK: ⑤ 스토어

    @Test("스토어 바꾸기: 카드 · 칩 · 대화방 줄 표지가 곧바로 · '그룹 사진을 바꿨어요' · photo_mine · 올리는 동안 올리는 중 상태")
    func storeChange() async {
        var during: Set<String> = []
        var storeRef: GroupsStore?
        let (store, recorder) = Self.store { _ in
            during = storeRef?.photoUploadingIDs ?? []
            return .groupPhoto(.changed(photoURL: Self.url(Self.path2), hidden: false, locked: false, mine: true))
        }
        storeRef = store
        #expect(await store.setGroupPhoto("g-w", jpeg: Self.jpeg))
        #expect(during == ["g-w"] && store.photoUploadingIDs.isEmpty)
        #expect(store.cards["g-w"]?.photoURL == Self.url(Self.path2) && store.cards["g-w"]?.photoMine == true)
        #expect(store.items.first { $0.id == "g-w" }?.photoURL == Self.url(Self.path2))
        #expect(store.chatRow("g-w")?.photoURL == Self.url(Self.path2))
        #expect(store.toast == "그룹 사진을 바꿨어요")
        #expect(recorder.writes == [.setGroupPhoto(groupID: "g-w", jpeg: Self.jpeg)])
    }

    @Test("스토어 지우기: 확인 뒤 지움 · '그룹 사진을 지웠어요' · photo_mine 거짓 · 지우는 동안 지우는 중 상태 · 사진이 없으면 보내지 않는다")
    func storeRemove() async {
        var during: Set<String> = []
        var storeRef: GroupsStore?
        let (store, recorder) = Self.store { _ in
            during = storeRef?.photoRemovingIDs ?? []
            return .groupPhoto(.changed(photoURL: nil, hidden: false, locked: false, mine: false))
        }
        storeRef = store
        #expect(await store.removeGroupPhoto("g-w"))
        #expect(during == ["g-w"] && store.photoRemovingIDs.isEmpty)
        #expect(store.cards["g-w"]?.photoURL == nil && store.items.first?.photoURL == nil && store.toast == "그룹 사진을 지웠어요")
        #expect(!(await store.removeGroupPhoto("g-w")), "사진이 없는데 지우기를 보냈다")
        #expect(recorder.writes.count == 1)
    }

    @Test("스토어 실패: 올리기 실패와 지우기 실패 글자가 다르다 · 표지 그대로 · 함수 없음이면 입구를 닫는다 · 잠김은 잠금 칸 · 권한은 목록 다시 읽기")
    func storeFailures() async {
        var answer = GroupWriteResult.groupPhoto(.failed)
        let (store, recorder) = Self.store { _ in answer }
        #expect(!(await store.setGroupPhoto("g-w", jpeg: Self.jpeg)))
        #expect(store.toast == "올리지 못했어요. 다시 시도해 주세요")
        #expect(!(await store.removeGroupPhoto("g-w")))
        #expect(store.toast == "지우지 못했어요. 다시 시도해 주세요", "지우기 실패에 올리기 실패 글자를 썼다(§8-3-1)")
        #expect(store.cards["g-w"]?.photoURL == Self.url(Self.path) && store.teamPhotoOpen)

        answer = .groupPhoto(.locked)
        #expect(!(await store.setGroupPhoto("g-w", jpeg: Self.jpeg)))
        #expect(store.cards["g-w"]?.photoLocked == true && store.toast == "운영자가 그룹 사진 바꾸기를 잠갔어요")
        #expect(!store.canChangeGroupPhoto("g-w") && store.canEditGroupPhoto("g-w"), "잠겨도 칸은 남고 단추만 꺼진다")

        answer = .groupPhoto(.forbidden)
        #expect(!(await store.setGroupPhoto("g-soma", jpeg: Self.jpeg)))
        #expect(recorder.refreshes.contains(.groups) && store.toast == "그룹장·부그룹장만 바꿀 수 있어요")

        answer = .groupPhoto(.notEnabled)
        _ = await store.setGroupPhoto("g-soma", jpeg: Self.jpeg)
        #expect(!store.teamPhotoOpen && store.toast == "올리지 못했어요. 다시 시도해 주세요", "함수 없음에 입구를 열어 두었다")
        let sent = recorder.writes.count
        let closedSent = await store.setGroupPhoto("g-soma", jpeg: Self.jpeg)
        #expect(!closedSent && recorder.writes.count == sent, "문이 닫혔는데 보냈다")

        // 데모(writeCall 없음 → .ok)는 바뀐 것으로 보지 않는다.
        #expect(GroupsStore.photoOutcome(.ok) == .failed)
    }

    @Test("스토어 지우기 함수 없음: '지우지 못했어요' + 입구 닫기 · 정지 계정은 보내지 않는다")
    func storeRemoveNotEnabledAndSuspended() async {
        let (store, recorder) = Self.store { _ in .groupPhoto(.notEnabled) }
        #expect(!(await store.removeGroupPhoto("g-w")))
        #expect(store.toast == "지우지 못했어요. 다시 시도해 주세요" && !store.teamPhotoOpen)

        let (suspended, record2) = Self.store { _ in .groupPhoto(.failed) }
        suspended.applyLimits(createAbility: .suspended)
        let setSent = await suspended.setGroupPhoto("g-w", jpeg: Self.jpeg)
        let removeSent = await suspended.removeGroupPhoto("g-w")
        #expect(!setSent && !removeSent)
        #expect(record2.writes.isEmpty && recorder.writes.count == 1)
    }

    @Test("신고 재료: 내 카드 · 공개 목록 · 리그 줄 사진 · 스토어 고르기는 사진 문을 따른다(스위치 꺼짐 = 이름만)")
    func storeReportChoices() {
        let (store, _) = Self.store { _ in .ok }
        store.applyRankings(league: [0: [GroupLeagueRowState(id: "g-l", name: "리그", visibleMembers: 3, averageSeconds: 0, photoURL: Self.url(Self.path2))]])
        #expect(store.groupPhotoURL("g-w") == Self.url(Self.path) && store.groupPhotoURL("g-l") == Self.url(Self.path2))
        #expect(store.groupPhotoURL("g-none") == nil)
        #expect(store.reportChoices("g-w") == [.photo], "그룹장에게 자기 그룹 이름 신고를 열었다")
        #expect(store.reportChoices("g-l") == [.name, .photo])
        store.teamPhotoOpen = false
        #expect(store.reportChoices("g-l") == [.name] && store.reportChoices("g-w").isEmpty)
    }

    // MARK: ⑥ 소스 계약(B5-3 — 주석 걷기)

    @Test("소스 계약: 사진 칸 자리 · 판정 · 자르기 화면 · 서비스 머리 · 작은 칩 · 리그 · 공개 줄 · 신고 시트 · 글자 한 번")
    func wiring() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code(path).filter { !$0.isWhitespace } }
        let home = try code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift")
        #expect(home.contains("importPhotosUI"))
        // 사진 칸은 내 설정 칸 · 소마 갈래 앞(맨 위)에 있고 판정은 canEditGroupPhoto 하나.
        let photoAt = try #require(home.range(of: "ifeditsPhoto{photoSection(card)}")?.lowerBound)
        let mineAt = try #require(home.range(of: "SectionHeaderBar(GroupsText.sectionMine")?.lowerBound)
        let somaAt = try #require(home.range(of: "ifcard.adminManaged{Text(GroupsText.adminManagedNote)")?.lowerBound)
        #expect(photoAt < mineAt && mineAt < somaAt)
        #expect(home.contains("leteditsPhoto=groups.canEditGroupPhoto(groupID)"))
        let store = try code("Sources/CheckMobileKit/Groups/GroupsStore.swift")
        #expect(store.contains("guardteamPhotoOpen,letcard=cards[groupID]else{returnfalse}returnGroupsRules.canEditGroupPhoto(card)"))
        let rules = try code("Sources/CheckMobileKit/Groups/GroupsRules.swift")
        let edit = try #require(rules.range(of: "packagestaticfunccanEditGroupPhoto(_card:GroupCardState)->Bool{")?.upperBound)
        let body = String(rules[edit...].prefix(60))
        #expect(body.hasPrefix("card.role==.owner||card.role==.deputy}"), "\(body)")
        #expect(home.contains("GroupBadgeIcon(name:card.name,url:card.photoURL,size:72)Spacer"), "설정 72 표지를 숨겼다(홀로 읽히는 유일한 자리)")
        #expect(home.contains("showsReportRow=groups.canReport&&!groups.reportChoices(groupID).isEmpty"))
        #expect(home.contains(".groupPhotoFlow(groups:groups,groupID:groupID,picked:$pickedPhoto)"))

        let editor = try code("Sources/CheckMobileKit/Groups/GroupPhotoEditor.swift")
        for needle in ["MagnifyGesture()", "DragGesture()", "onTapGesture(count:2)", "dim:Double=0.45", "corner:CGFloat=0.28",
                       "GroupsText.photoCropHint", "Color.white.opacity(0.9),lineWidth:1.5", "FillStyle(eoFill:true)", "picked=nil",
                       "GroupPhotoRenderer.render(", "GroupPhotoRenderer.workingImage(", ".accessibilityAdjustableAction", "resized(window:"] {
            #expect(editor.contains(needle), "\(needle)")
        }
        #expect(!editor.contains("MagnificationGesture"))

        let wire = try IntegrationContractTests.code("Sources/CheckCore/Group/GroupPhotoWire.swift")
        for needle in ["x-upsert", "cache-control", "uploadPrivateObject", "URLRequest("] { #expect(!wire.contains(needle), "\(needle)") }

        let now = try code("Sources/CheckMobileKit/Groups/GroupNowViews.swift")
        #expect(now.contains("GroupBadgeIcon(name:badgeName,url:badgeURL,size:16,outlined:true).accessibilityHidden(true)"))
        #expect(now.contains("ifoutlined{RoundedRectangle(cornerRadius:size*0.28,style:.continuous).strokeBorder(Color.black.opacity(0.10),lineWidth:1)"))
        let ranking = try code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        // 〔B11d〕 칩 줄이 머리 '전체 ▾' 메뉴로 접혔다 — 고른 그룹 이름 앞 16pt 표지는 메뉴 알약에 선다.
        #expect(ranking.contains("GroupBadgeIcon(name:picked.name,url:picked.photoURL,size:16,outlined:true).accessibilityHidden(true)"))
        #expect(!ranking.contains("GroupChip(title:GroupsText.rankingsAllChip,count:nil,isSelected:isSelected,systemImage:\"globe\",badgeName"))
        for needle in ["GroupsRules.leagueReport(", "GroupsText.reportPhotoFlag", ".groupPhoto(groupID:row.id)"] {
            #expect(ranking.contains(needle), "\(needle)")
        }
        #expect(!ranking.contains("canReportLeagueRow"))
        let mega = try code("Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift")
        #expect(mega.contains("badgeName:group.name,badgeURL:group.photoURL"))

        let discover = try code("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift")
        for needle in ["GroupsRules.publicReport(", ".groupPhoto(groupID:row.id)", "GroupsText.reportPhotoFlag", "GroupsText.reportWhichTitle",
                       "case.groupPhoto?:returnGroupsText.reportPhotoTitle", "groups.report(resolved,"] {
            #expect(discover.contains(needle), "\(needle)")
        }
        #expect(!discover.contains("showsReport:groups.canReport"))

        // 작은 자리는 모두 표지 숨김 · 뺀 자리(초대 시트 머리 · 명단 요약)에는 표지 없음(§8-3-3).
        for file in ["Sources/CheckMobileKit/Groups/GroupPersonSheet.swift", "Sources/CheckMobileKit/Me/MeTab.swift"] {
            let text = try code(file)
            let calls = text.components(separatedBy: "GroupBadgeIcon(").count - 1
            let hidden = text.matches(of: try Regex(#"GroupBadgeIcon\([^()]*\)\.accessibilityHidden\(true\)"#)).count
            #expect(calls > 0 && calls == hidden, "\(file): \(calls) / \(hidden)")
        }
        #expect(!(try code("Sources/CheckMobileKit/Now/NowTeamRosterScreen.swift")).contains("GroupBadgeIcon("))
        let sheets = try code("Sources/CheckMobileKit/Groups/GroupSheetViews.swift")
        let chrome = try #require(sheets.range(of: "structGroupSheetChrome"))
        let rest = sheets[chrome.upperBound...]
        let end = rest.range(of: "struct")?.lowerBound ?? rest.endIndex
        #expect(!rest[..<end].contains("GroupBadgeIcon("), "시트 머리(GroupSheetChrome)에 표지를 넣었다")

        let text = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsText.swift")
        #expect(text.components(separatedBy: "\"지우지 못했어요. 다시 시도해 주세요\"").count - 1 == 1)
        #expect(text.components(separatedBy: "\"사진을 지우는 중…\"").count - 1 == 1)
    }
}
