import CheckCore
import CheckMobileShared
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CheckMobileKit

/// 〔아이폰 1.0.23 · 그룹 사진 보기〕 결재 #d_Wdx0CTVbxgkL · 인계 group-photo-1206/HANDOFF-ios.md A5-2 · A5-3.
/// 매핑 일곱 · 리그 메우기 · 리그 신고 판정 · 캐시 216 · 동기화(시험 서비스 주소) · 보낸 요청 · 로그인 전 초대 띠 · 소스 계약.
@MainActor
@Suite("1.0.23 — 그룹 사진 보기", .serialized)
struct V1023GroupPhotoViewTests {
    nonisolated static let path = "0f1e2d3c-4b5a-4c6d-8e9f-a0b1c2d3e4f5.jpg"
    nonisolated static let path2 = "1a2b3c4d-5e6f-4a7b-9c8d-0e1f2a3b4c5d.jpg"
    nonisolated static let project = URL(string: "https://example.supabase.co")!

    static func url(_ path: String, project: URL = project) -> URL {
        URL(string: project.absoluteString + "/storage/v1/object/public/team-photos/" + path)!
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static let teamMine = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-soma","name":"소마 15기","role":"member","visibility":"private","admin_managed":true,"member_count":79,
      "photo_path":"\(path)","is_soma":true},
     {"team_id":"g-w","name":"주말 스터디","role":"owner","visibility":"public","member_count":6,"photo_path":"ABC/../x.jpg"},
     {"team_id":"g-x","name":"사진 없음","role":"member","visibility":"public","member_count":3,"photo_path":null}],
     "requests_out":[{"request_id":"r-out","team_id":"g-algo","name":"알고리즘 모각코","photo_path":"\(path2)"},
                     {"request_id":"r-two","team_id":"g-run","name":"아침 달리기 반"}]}
    """

    // MARK: ① 매핑 일곱

    @Test("매핑 일곱: projectURL 이 있으면 공개 주소 · nil 이거나 꼴이 틀리면 nil(첫 글자 네모)")
    func mappings() {
        let list = Self.decode(GroupList.self, Self.teamMine)
        let soma = list.groups[0], bad = list.groups[1], none = list.groups[2]
        let expected = Self.url(Self.path)

        #expect(GroupsServerMapping.chip(soma, unread: nil, projectURL: Self.project).photoURL == expected)
        #expect(GroupsServerMapping.chip(soma, unread: nil).photoURL == nil, "프로젝트 주소 없이 주소를 지어냈다")
        #expect(GroupsServerMapping.chip(bad, unread: nil, projectURL: Self.project).photoURL == nil, "꼴이 틀린 경로로 주소를 만들었다")
        #expect(GroupsServerMapping.chip(none, unread: nil, projectURL: Self.project).photoURL == nil)

        #expect(GroupsServerMapping.card(soma, board: nil, myUserID: nil, projectURL: Self.project).photoURL == expected)
        #expect(GroupsServerMapping.card(soma, board: nil, myUserID: nil).photoURL == nil)

        let outgoing = GroupsServerMapping.outgoing(list.outgoingRequests, projectURL: Self.project)
        #expect(outgoing.map(\.photoURL) == [Self.url(Self.path2), nil])

        let chat = GroupsServerMapping.chatRows(nil, summaries: list.groups, projectURL: Self.project)
        #expect(chat.map(\.photoURL) == [expected, nil, nil])

        let item = Self.decode(PublicGroupItem.self, #"{"team_id":"g-dawn","name":"새벽 커피단","photo_path":"\#(Self.path2)"}"#)
        #expect(GroupsServerMapping.publicRow(item, projectURL: Self.project).photoURL == Self.url(Self.path2))
        #expect(GroupsServerMapping.publicRow(item).photoURL == nil)

        let preview = Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"새벽 커피단","photo_path":"\#(Self.path2)"}}"#)
        guard case .found(let row) = GroupsServerMapping.preview(preview, code: "DAWN", summaries: [], projectURL: Self.project) else {
            Issue.record("미리보기가 .found 가 아니다"); return
        }
        #expect(row.photoURL == Self.url(Self.path2))
    }

    @Test("리그: 줄 경로 우선 · 내 그룹은 team_mine 으로 메움 · name_hidden 은 남의 줄에만")
    func leagueFillAndNameHidden() {
        let list = Self.decode(GroupList.self, Self.teamMine)
        let page = Self.decode(LeaguePage.self, """
        {"status":"ok","rows":[
          {"team_id":"g-dawn","name":"새벽 커피단","visible_members":12,"photo_path":"\(Self.path2)"},
          {"team_id":"g-hidden","name":null,"name_hidden":true,"visible_members":9,"photo_path":"\(Self.path)"},
          {"team_id":"g-soma","name":"소마 15기","visible_members":64,"is_mine":true},
          {"team_id":"g-w","name":"주말 스터디","visible_members":6,"is_mine":true,"name_hidden":true}]}
        """)
        let rows = GroupsServerMapping.league(page, summaries: list.groups, projectURL: Self.project)
        #expect(rows.map(\.photoURL) == [Self.url(Self.path2), Self.url(Self.path), Self.url(Self.path), nil],
                "내 그룹(소마) 줄 사진을 team_mine 으로 메우지 않았거나 꼴 틀린 주말 경로로 주소를 만들었다")
        #expect(rows.map(\.nameHidden) == [false, true, false, false], "내 줄에 이름 가림을 세웠다")
        #expect(GroupsServerMapping.league(page, summaries: list.groups).allSatisfy { $0.photoURL == nil })
    }

    // MARK: ③ 리그 신고 판정

    /// 〔1.0.24〕 `canReportLeagueRow` 는 `leagueReport(…) == .group` 으로 갈아 끼웠다(사진만 갈래는 V1024GroupPhotoEditTests).
    @Test("리그 신고: 문 닫힘 · 내 줄 · 이름 가린 줄(사진 없음)은 입구 없음 · 남의 보통 줄만 그룹 신고")
    func leagueReportRule() {
        let other = GroupLeagueRowState(id: "a", name: "가", visibleMembers: 3, averageSeconds: 0)
        let mine = GroupLeagueRowState(id: "b", name: "나", visibleMembers: 3, averageSeconds: 0, isMine: true)
        let hidden = GroupLeagueRowState(id: "c", name: "", visibleMembers: 3, averageSeconds: 0, nameHidden: true)
        for photoOpen in [false, true] {
            #expect(GroupsRules.leagueReport(other, canReport: true, photoOpen: photoOpen) == .group)
            #expect(GroupsRules.leagueReport(other, canReport: false, photoOpen: photoOpen) == nil)
            #expect(GroupsRules.leagueReport(mine, canReport: true, photoOpen: photoOpen) == nil)
            #expect(GroupsRules.leagueReport(hidden, canReport: true, photoOpen: photoOpen) == nil)
        }
    }

    // MARK: ④ 캐시

    private static func pngData(side: Int) throws -> Data {
        let context = try #require(CGContext(data: nil, width: side, height: side / 2, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test("캐시: 그룹 사진은 216px · 사람 사진은 160 그대로 · 1000px 그림은 긴 변 216 · 같은 주소는 한 번만 받는다")
    func groupPhotoCache() async throws {
        #expect(MobileAvatarPhotoCache.groupPhotos.pixelSize == 216)
        #expect(MobileAvatarPhotoCache.shared.pixelSize == 160 && MobileAvatarPhotoCache.maxPixelSize == 160)
        let png = try Self.pngData(side: 1000)
        let decoded = try #require(MobileAvatarPhotoCache.decode(png, maxPixelSize: 216))
        #expect(max(decoded.width, decoded.height) == 216, "긴 변 \(max(decoded.width, decoded.height))")

        let host = BaseStub.makeHost("group-photo")
        defer { MobileStubURLProtocol.unregister(host: host) }
        MobileStubURLProtocol.register(host: host) { _ in MobileStubResponse(status: 200, body: png, delay: 0.05) }
        let cache = MobileAvatarPhotoCache(session: MobileStubURLProtocol.makeSession(), countLimit: 120, pixelSize: 216)
        let url = Self.url(Self.path, project: URL(string: "https://\(host)")!)
        async let first = cache.load(url)
        async let second = cache.load(url)
        let (a, b) = await (first, second)
        #expect(a != nil && b != nil)
        #expect(cache.fetchCount == 1, "같은 주소를 \(cache.fetchCount)번 받았다")
        #expect(max(a?.width ?? 0, a?.height ?? 0) == 216)
    }

    // MARK: ⑤ 동기화 — 시험 서비스 주소로

    @Test("동기화: team_mine 의 photo_path → 칩 · 카드 · 대화방 · 보낸 요청이 서비스 주소로 · 공개 목록 읽기도(:545 함정)")
    func syncCarriesProjectURL() async throws {
        let harness = PushHarness(label: "gphoto")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        let project = URL(string: "https://\(harness.host)")!
        let expected = Self.url(Self.path, project: project)

        sync.applyGroups(Self.decode(GroupList.self, Self.teamMine), unread: nil)
        #expect(groups.items.first { $0.id == "g-soma" }?.photoURL == expected)
        #expect(groups.items.first { $0.id == "g-w" }?.photoURL == nil)
        #expect(groups.cards["g-soma"]?.photoURL == expected)
        #expect(groups.chatRow("g-soma")?.photoURL == expected)
        #expect(groups.outgoingRequests.first { $0.id == "r-out" }?.photoURL == Self.url(Self.path2, project: project))

        harness.rpc.mutate {
            $0["team_public_list"] = .json(#"{"status":"ok","items":[{"team_id":"g-dawn","name":"새벽 커피단","member_count":12,"photo_path":"\#(Self.path2)"},{"team_id":"g-run","name":"아침 달리기 반"}]}"#)
        }
        let result = await sync.read(.publicList(query: "", cursor: nil))
        guard case .publicPage(let page) = result else { Issue.record("공개 목록을 읽지 못했다: \(result)"); return }
        #expect(page.rows.map(\.photoURL) == [Self.url(Self.path2, project: project), nil])
    }

    // MARK: ⑥ 보낸 요청 줄이 사진을 옮긴다

    @Test("공개 목록에서 승인제 그룹에 [가입 요청] → 보낸 요청 줄에 그 줄 사진")
    func joinPublicCarriesPhoto() async {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [], cards: [])
        store.writeCall = { _ in .join(.requested(requestID: "r-1")) }
        let row = GroupPublicRowState(id: "g-algo", name: "알고리즘 모각코", memberCount: 31, needsApproval: true, photoURL: Self.url(Self.path2))
        _ = await store.joinPublic(row, now: MobileClock.demoInstant)
        #expect(store.outgoingRequests.map(\.photoURL) == [Self.url(Self.path2)])
    }

    // MARK: ⑦ 로그인 전 초대 띠(순수)

    @Test("초대 띠: 바른 경로면 사진 표지 · 경로 없음/null/꼴 틀림/빈 이름 · 문제 답 · 답 없음은 봉투 그대로")
    func signedOutInviteBadge() {
        func resolve(_ json: String?) -> MobileSignedOutInvite {
            MobileSignedOutInvite.resolved(code: "K7Q2M9XA", response: json.map { Self.decode(GroupPreviewResponse.self, $0) },
                                           projectURL: Self.project)
        }
        let named = resolve(#"{"status":"ok","team":{"name":"주말 스터디","photo_path":"\#(Self.path)"}}"#)
        #expect(named.photoURL == Self.url(Self.path) && named.badgeName == "주말 스터디")
        #expect(named.bannerText == MobileInviteBannerText.named("주말 스터디"))

        for json in [#"{"status":"ok","team":{"name":"주말 스터디"}}"#,
                     #"{"status":"ok","team":{"name":"주말 스터디","photo_path":null}}"#,
                     #"{"status":"ok","team":{"name":"주말 스터디","photo_path":"a/b.jpg"}}"#] {
            let invite = resolve(json)
            #expect(invite.photoURL == nil && invite.badgeName == nil, "\(json)")
            #expect(invite.bannerText == MobileInviteBannerText.named("주말 스터디"))
        }
        let blank = resolve(#"{"status":"ok","team":{"name":"","photo_path":"\#(Self.path)"}}"#)
        #expect(blank.badgeName == nil)
        for json in [#"{"status":"expired"}"#, #"{"status":"not_found"}"#, #"{"status":"not_enabled"}"#] {
            let invite = resolve(json)
            #expect(invite.photoURL == nil && invite.badgeName == nil, "\(json)")
        }
        let missing = resolve(nil)
        #expect(missing.photoURL == nil && missing.badgeName == nil)
        // 프로젝트 주소를 모르면(옛 부르기) 주소를 만들지 않는다.
        let old = MobileSignedOutInvite.resolved(code: "K", response: Self.decode(GroupPreviewResponse.self,
                                                 #"{"status":"ok","team":{"name":"가","photo_path":"\#(Self.path)"}}"#))
        #expect(old.photoURL == nil && old.badgeName == nil)
    }

    @Test("소마 두 상태(계약 §8-4): 깃발 켜짐 expired → 문제 띠 · 봉투 / 깃발 꺼짐 ok + 사진 → 이름 띠 + 표지 — 같은 앱, 서버 답만 다르다")
    func somaTwoStates() {
        let on = MobileSignedOutInvite.resolved(code: "SOMA", response: Self.decode(GroupPreviewResponse.self, #"{"status":"expired"}"#),
                                                projectURL: Self.project)
        #expect(on.bannerText == GroupsText.joinExpired && on.badgeName == nil && on.photoURL == nil)
        let offJSON = #"{"status":"ok","team":{"name":"소마","member_count":79,"visibility":"private","photo_path":"\#(Self.path)"}}"#
        let off = MobileSignedOutInvite.resolved(code: "SOMA", response: Self.decode(GroupPreviewResponse.self, offJSON), projectURL: Self.project)
        #expect(off.badgeName == "소마" && off.photoURL == Self.url(Self.path))

        // 로그인한 뒤 미리보기(#6)도 같은 두 상태.
        #expect(GroupsServerMapping.preview(Self.decode(GroupPreviewResponse.self, #"{"status":"expired"}"#), code: "SOMA", summaries: [],
                                            projectURL: Self.project) == .expired)
        guard case .found(let row) = GroupsServerMapping.preview(Self.decode(GroupPreviewResponse.self, offJSON), code: "SOMA",
                                                                 summaries: [], projectURL: Self.project) else {
            Issue.record("깃발 꺼진 소마 미리보기가 .found 가 아니다"); return
        }
        #expect(row.photoURL == Self.url(Self.path) && !row.isPublic)
    }

    @Test("로그인 전 초대 띠 왕복(스텁 anon team_preview): 바른 경로 → 시험 서비스 주소 · 표지 이름")
    func signedOutInviteRoundTrip() async throws {
        let host = BaseStub.makeHost("invite-photo")
        MobileStubURLProtocol.register(host: host) { request in
            switch request.rpcName {
            case "client_release": return BaseStub.releaseOK
            case "register_device": return BaseStub.registerOK
            case "team_preview": return .json(#"{"status":"ok","team":{"name":"주말 스터디","photo_path":"\#(Self.path)"}}"#)
            default: return .missingFunction(request.path)
            }
        }
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: host, storage: storage) }
        let environment = MobileEnvironment(
            service: BaseStub.makeService(host: host), vault: InMemoryTokenVault(), storage: storage, appInfo: BaseStub.appInfo,
            clock: BaseTestClock().clock, installationID: "11111111-2222-4333-8444-555555555555", realtimeTransport: nil,
            runsTimers: false, reloadWidgetTimelines: {}
        )
        let model = MobileAppModel(environment: environment)
        model.session.clientReleaseTimeoutSeconds = 0
        model.start()
        _ = await baseWaitUntil { model.session.phase == .signedOut }
        await model.session.noteSignedOutInvite(code: "K7Q2M9XA")?.value
        #expect(model.session.signedOutInvite?.photoURL == Self.url(Self.path, project: URL(string: "https://\(host)")!))
        #expect(model.session.signedOutInvite?.badgeName == "주말 스터디")
    }

    // MARK: 소스 계약(A5-3)

    /// 〔1.0.24 · 그룹 사진 바꾸기 B5-3〕 열한 자리에 더해 칩(GroupChip) · 순위 메뉴 라벨 · 큰 표지 사진 고르기 갈래(같은 자리 둘) ·
    /// 설정 사진 칸(72 — 홀로 읽히는 유일한 자리라 숨기지 않음)이 늘었다. 프로필 · 나 탭 작은 자리는 V1024GroupPhotoEditTests 가 잰다.
    @Test("소스 계약: 표지 자리마다 url: · 표지 숨김(설정 사진 칸만 읽힘) · 사진 갈래 모양 · 리그 신고 · 초대 띠 판정")
    func wiring() throws {
        let files: [(String, calls: Int, hidden: Int)] = [
            ("Sources/CheckMobileKit/Groups/GroupNowViews.swift", 2, 2), ("Sources/CheckMobileKit/Groups/GroupHomeViews.swift", 3, 2),
            ("Sources/CheckMobileKit/Groups/GroupSheetViews.swift", 2, 2), ("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift", 2, 2),
            ("Sources/CheckMobileKit/Groups/GroupChatViews.swift", 2, 2), ("Sources/CheckMobileKit/Groups/GroupRankingViews.swift", 2, 2),
            ("Sources/CheckMobileKit/Session/MobileSessionViews.swift", 1, 1),
        ]
        let pattern = try Regex(#"GroupBadgeIcon\(name:[^()]*url:[^()]*\)(\.opacity\([^()]*\))?\.accessibilityHidden\(true\)"#)
        let withURL = try Regex(#"GroupBadgeIcon\(name:[^()]*url:[^()]*\)"#)
        var total = 0
        for (file, count, hidden) in files {
            let code = try IntegrationContractTests.code(file).filter { !$0.isWhitespace }
            let calls = code.components(separatedBy: "GroupBadgeIcon(").count - 1
            let good = code.matches(of: pattern).count
            #expect(calls == count && good == hidden && code.matches(of: withURL).count == count,
                    "\(file): 부르기 \(calls) · url+숨김 \(good) (기대 \(count) · \(hidden))")
            total += good
        }
        // 〔1.0.25 출시 전 R03 ⑧ · 시안 §1-1〕 순위 범위 칩은 글 + ▾ 만 — 칩 앞 16pt 표지 한 자리가 빠졌다(14 → 13).
        #expect(total == 13)

        let now = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupNowViews.swift").filter { !$0.isWhitespace }
        for needle in [".groupPhotos", "size*0.28", "Color.black.opacity(0.1", "photoBadgeLabel"] {
            #expect(now.contains(needle), "\(needle)")
        }
        let ranking = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift").filter { !$0.isWhitespace }
        for needle in ["contextMenu", "GroupsRules.leagueReport(", "reportTarget=.group(groupID:row.id)"] {
            #expect(ranking.contains(needle), "\(needle)")
        }
        let invite = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSignedOutInvite.swift").filter { !$0.isWhitespace }
        #expect(invite.contains("packagevarbadgeName:String?{guardproblem==nil,letgroupName,!groupName.isEmpty,photoURL!=nilelse{returnnil}"))
        // 데모 깃발 글자는 #if DEBUG 파일 안에만(릴리스 게이트가 AingCheckDemo 글자를 막는다).
        for file in ["Sources/CheckMobileKit/Groups/GroupsStore.swift", "Sources/CheckMobileKit/Groups/GroupNowViews.swift"] {
            #expect(!(try IntegrationContractTests.code(file)).contains("AingCheckDemoGroupPhotos"), "\(file)")
        }
    }
}
