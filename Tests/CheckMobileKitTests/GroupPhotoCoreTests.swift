@testable import CheckCore
import Foundation
import Testing

/// 〔그룹 사진 · CheckCore 커밋 A〕 디코드 칸과 공개 주소 판정(계약 group-photo-1206 §2-1 · §2-4 · §8-1-10 · §8-6).
/// 맥 0.4.3 이 같은 커밋을 cherry-pick 한다 — 맥 쪽 시험은 따로 만들지 않는다.
@Suite("그룹 사진 — CheckCore 디코드 · 주소")
struct GroupPhotoCoreTests {
    static let path = "0f1e2d3c-4b5a-4c6d-8e9f-a0b1c2d3e4f5.jpg"
    static let project = URL(string: "https://example.supabase.co")!

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try decoder().decode(T.self, from: Data(json.utf8))
    }

    @Test("team_mine 한 줄: 키 없음 · null · 바른 값 — photo_path · photo_hidden · photo_locked · photo_mine · is_soma")
    func groupSummaryFields() throws {
        let missing = try Self.decode(GroupList.self, #"{"status":"ok","teams":[{"team_id":"g1","name":"가"}]}"#)
        let a = try #require(missing.groups.first)
        #expect(a.photoPath == nil && a.photoHidden == nil && a.photoLocked == nil && a.photoMine == nil && a.isSoma == nil)

        let nulls = try Self.decode(GroupList.self, #"{"status":"ok","teams":[{"team_id":"g1","photo_path":null,"photo_hidden":null,"photo_locked":null,"photo_mine":null,"is_soma":null}]}"#)
        let b = try #require(nulls.groups.first)
        #expect(b.photoPath == nil && b.photoHidden == nil && b.photoLocked == nil && b.photoMine == nil && b.isSoma == nil)

        let values = try Self.decode(GroupList.self, """
        {"status":"ok","teams":[{"team_id":"g1","name":"가","photo_path":"\(Self.path)","photo_hidden":false,"photo_locked":true,"photo_mine":true,"is_soma":true}],
         "requests_out":[{"request_id":"r1","team_id":"g2","name":"나","photo_path":"\(Self.path)"},{"request_id":"r2","team_id":"g3","photo_path":null},{"request_id":"r3"}]}
        """)
        let c = try #require(values.groups.first)
        #expect(c.photoPath == Self.path && c.photoHidden == false && c.photoLocked == true && c.photoMine == true && c.isSoma == true)
        #expect(values.outgoingRequests.map(\.photoPath) == [Self.path, nil, nil])
    }

    @Test("틀린 타입(photo_path: 12)이면 team_mine 디코드가 던진다 — 엄격 디코드(계약 §8-3-13)")
    func wrongTypeThrows() {
        #expect(throws: DecodingError.self) {
            _ = try Self.decode(GroupList.self, #"{"status":"ok","teams":[{"team_id":"g1","photo_path":12}]}"#)
        }
    }

    @Test("team_preview: photo_path 가 손으로 쓴 키 목록을 지나 읽히고 id · is_member 도 그대로")
    func previewPhotoPath() throws {
        let response = try Self.decode(GroupPreviewResponse.self, """
        {"status":"ok","team":{"id":"g-x","name":"소마","member_count":12,"is_member":false,"visibility":"private","photo_path":"\(Self.path)"}}
        """)
        #expect(response.team?.photoPath == Self.path)
        #expect(response.team?.id == "g-x" && response.team?.isMember == false && response.team?.name == "소마")
        let none = try Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"가","photo_path":null}}"#)
        #expect(none.team?.photoPath == nil)
        #expect(GroupPreview(name: "가", photoPath: Self.path).photoPath == Self.path)
    }

    @Test("team_public_list · team_league: 없음 · null · 값, 리그 name_hidden")
    func publicAndLeague() throws {
        let page = try Self.decode(PublicGroupPage.self, """
        {"status":"ok","items":[{"team_id":"a","name":"가","photo_path":"\(Self.path)"},{"team_id":"b","photo_path":null},{"team_id":"c"}]}
        """)
        #expect(page.items?.map(\.photoPath) == [Self.path, nil, nil])
        let league = try Self.decode(LeaguePage.self, """
        {"status":"ok","week_start":"2026-12-07","rows":[
          {"team_id":"a","name":"가","photo_path":"\(Self.path)","is_mine":true},
          {"team_id":"b","name":null,"name_hidden":true,"photo_path":null},
          {"team_id":"c","name":"다","name_hidden":false}]}
        """)
        let rows = try #require(league.rows)
        #expect(rows.map(\.photoPath) == [Self.path, nil, nil])
        #expect(rows.map(\.nameHidden) == [nil, true, false])
    }

    @Test("옛 리그 매핑이 photoPath 를 옮긴다 · 옛 memberwise 부르기는 그대로")
    func legacyEntryCarriesPhoto() throws {
        let row = try Self.decode(LeagueRow.self, #"{"team_id":"a","name":"가","visible_members":3,"photo_path":"\#(Self.path)"}"#)
        let entry = TeamLeaderboardEntry(groupLeagueRow: row, weekStart: "2026-12-07")
        #expect(entry.photoPath == Self.path && entry.name == "가")
        let old = TeamLeaderboardEntry(id: "x", name: "옛", weeklyGoalHours: 40, totalSeconds: 0, workingCount: 0, memberCount: 1)
        #expect(old.photoPath == nil)
    }

    @Test("경로 꼴: 소문자 v4 .jpg 만 · 주소는 프로젝트 주소 + 공개 머리 + 경로(끝 / 겹치지 않음)")
    func pathAndURL() {
        #expect(GroupPhoto.isValidPath(Self.path))
        let rejects = [
            Self.path.uppercased().replacingOccurrences(of: ".JPG", with: ".jpg"),   // 대문자
            "abc/\(Self.path)",                                                       // 폴더
            "../\(Self.path)",
            Self.path.replacingOccurrences(of: ".jpg", with: ".png"),
            "0f1e2d3c-4b5a-1c6d-8e9f-a0b1c2d3e4f5.jpg",                                // 버전 1
            "0f1e2d3c-4b5a-4c6d-ce9f-a0b1c2d3e4f5.jpg",                                // 변종 c
            "",
            Self.path + "?x",
            "0f1e2d3c-4b5a-4c6d-8e9f-a0b1c2d3e4f5.jpg.jpg",
        ]
        for bad in rejects { #expect(!GroupPhoto.isValidPath(bad), "\(bad)") }
        #expect(GroupPhoto.url(path: nil, projectURL: Self.project) == nil)
        #expect(GroupPhoto.url(path: "abc/\(Self.path)", projectURL: Self.project) == nil)
        #expect(GroupPhoto.url(path: Self.path, projectURL: Self.project)?.absoluteString
                == "https://example.supabase.co/storage/v1/object/public/team-photos/\(Self.path)")
        #expect(GroupPhoto.url(path: Self.path, projectURL: URL(string: "https://example.supabase.co/")!)?.absoluteString
                == "https://example.supabase.co/storage/v1/object/public/team-photos/\(Self.path)")
        #expect(GroupPhoto.url(path: Self.path)?.absoluteString
                == "https://xfnhfjvubetkdnfkfljg.supabase.co/storage/v1/object/public/team-photos/\(Self.path)")
        #expect(GroupPhoto.publicPathPrefix == "/storage/v1/object/public/\(GroupPhoto.bucket)/")
    }

    @Test("CheckCore 그룹 코드에 photoURL · photoUrl 칸 이름이 없다(.convertFromSnakeCase 함정 — 늘 nil)")
    func noCamelCaseURLKeys() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("Sources/CheckCore/Group")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("photoURL") && !text.contains("photoUrl"), "\(file.lastPathComponent)")
        }
    }
}
