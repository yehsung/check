import CheckCore
import Foundation
import Testing

// F16 대화 목록 시각 — 세 기기 공용 정답표를 CheckCore 가 그대로 따르는지(12-08 대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자").
// 정답표는 안드로이드 판 14 가 먼저 세웠다(af53418b). 맥 · 아이폰 · 안드로이드가 **같은 파일**을 읽는다 — 이 파일에 기대값을 베끼지 않는다.
//
// 기기 시간대: `ChatListTime` 은 한국 시각 달력을 못 박는다. 이 맥은 한국 시간대라 표만 돌리면 '기기 시간대를 읽는' 고장을 못 잡는다 —
// 그래서 (1) 소스에 `.current` 가 없는지 세고 (2) 표 시험을 `TZ=America/Los_Angeles swift test --filter ChatListTime` 로도 돌린다
// (결과는 `.claude/mac-044/f16-core-mac-1208.md`). 시험 안에서 `NSTimeZone.default` 를 바꾸지 않는 까닭: 같은 프로세스의 다른 시험이
// 나란히 돌며 `Calendar.current` 를 읽는다 — 잠깐이라도 바꾸면 남의 시험이 흔들린다.

private struct ChatListTimeCase {
    let id: String
    let now: Date
    let atKST: Date
    let atUTC: Date
    let expected24h: String
    let note: String
}

private enum ChatListTimeTable {
    static let relativePath = "Tests/checkTests/Fixtures/chat-list-time/cases.tsv"

    static func url() -> URL {
        // Tests/checkTests/ChatListTimeCasesTests.swift → 저장소 뿌리
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(relativePath)
    }

    static func load() throws -> [ChatListTimeCase] {
        let raw = try String(contentsOf: url(), encoding: .utf8)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        var header: [String]?
        var rows: [ChatListTimeCase] = []
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("#") { continue }
            let cells = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard let columns = header else { header = cells; continue }
            func cell(_ name: String) throws -> String {
                let index = try #require(columns.firstIndex(of: name), "정답표에 \(name) 열이 없다")
                return try #require(index < cells.count ? cells[index] : nil, "\(cells.first ?? "?"): \(name) 칸이 비었다")
            }
            rows.append(ChatListTimeCase(
                id: try cell("id"),
                now: try #require(iso.date(from: try cell("now_kst")), "now_kst 를 못 읽었다: \(line)"),
                atKST: try #require(iso.date(from: try cell("at_kst")), "at_kst 를 못 읽었다: \(line)"),
                atUTC: try #require(iso.date(from: try cell("at_utc")), "at_utc 를 못 읽었다: \(line)"),
                expected24h: try cell("expected_24h"),
                note: try cell("note")
            ))
        }
        return rows
    }
}

@Suite("F16 대화 목록 시각 — 세 기기 공용 정답표")
struct ChatListTimeCasesTests {
    @Test("정답표 18줄이 온전하다(T01~T18 · 한국 시각 열과 세계 표준시 열이 같은 순간)")
    func tableIsIntact() throws {
        let rows = try ChatListTimeTable.load()
        #expect(rows.count == 18, "정답표가 \(rows.count)줄이다 — 안드로이드 정본(18줄)과 갈렸다")
        #expect(rows.map(\.id) == (1...18).map { String(format: "T%02d", $0) })
        for row in rows {
            #expect(row.atKST == row.atUTC, "\(row.id): at_kst 와 at_utc 가 다른 순간이다")
        }
    }

    @Test("모든 줄이 expected_24h 와 같다(서버가 주는 세계 표준시 꼴로 넣는다)")
    func everyRowMatchesThe24HourColumn() throws {
        for row in try ChatListTimeTable.load() {
            #expect(ChatListTime.text(date: row.atUTC, now: row.now) == row.expected24h,
                    "\(row.id) \(row.note): '\(ChatListTime.text(date: row.atUTC, now: row.now))' ≠ '\(row.expected24h)' (기기 시간대 \(TimeZone.current.identifier))")
        }
    }

    @Test("오늘 꼴은 말풍선 곁 시각과 같은 함수다(같은 꼴 · 같은 달력)")
    func todayFormIsTheBubbleClock() throws {
        let rows = try ChatListTimeTable.load().filter { $0.expected24h.contains(":") }
        #expect(rows.count >= 8, "오늘 줄이 \(rows.count)개뿐이다")
        for row in rows {
            #expect(ChatListTime.text(date: row.atUTC, now: row.now)
                    == MessageThreadBuilder.clockText(row.atUTC, calendar: ChatListTime.calendar), "\(row.id)")
        }
    }

    @Test("달력은 한국 시각으로 못 박혀 있고, 규칙 안에서 기기 시간대를 읽지 않는다")
    func calendarIsPinnedToSeoul() throws {
        #expect(ChatListTime.calendar.timeZone.identifier == "Asia/Seoul")
        #expect(ChatListTime.calendar.identifier == .gregorian)

        // 소스 계약(주석 걷고): `ChatListTime` 본문에 `.current` · `autoupdatingCurrent` 가 없다.
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CheckCore/MessageRules.swift")
        let raw = try String(contentsOf: source, encoding: .utf8)
        let start = try #require(raw.range(of: "package enum ChatListTime {"), "ChatListTime 이 MessageRules.swift 에 없다")
        let tail = raw[start.lowerBound...]
        let end = try #require(tail.range(of: "\n}\n"), "ChatListTime 의 끝 괄호를 못 찾았다")
        let body = tail[..<end.upperBound]
            .split(separator: "\n")
            .map { line -> Substring in
                guard let comment = line.range(of: "//") else { return line }
                return line[..<comment.lowerBound]
            }
            .joined(separator: "\n")
        #expect(!body.contains(".current"), "대화 목록 시각이 기기 달력(.current)을 읽는다 — 미국에 있는 사람의 '어제'가 갈린다")
        #expect(!body.contains("autoupdatingCurrent"))
    }
}

@Suite("F16 탈퇴한 사람 얼굴 — 사진 · 캐릭터 표를 보지 않는다(세 기기 '탈' 이니셜 원)")
struct DeletedPersonFaceRuleTests {
    private static let gone = "00000000-0000-4000-8000-0000000f1601"
    private static let table = AppUserCharacterDirectory(
        knownIDs: ["fox"], rows: [AppUserCharacterRow(userId: gone, character: "fox")]
    )

    @Test("탈퇴한 사람은 표가 옛 착용값을 알아도 이니셜 · 사진이 있어도 이니셜(기준선: 탈퇴 전이면 캐릭터 · 사진)")
    func deletedPersonIsInitialsEvenWhenTheTableRemembers() throws {
        let photo = try #require(URL(string: "https://example.invalid/a.png"))
        let deleted = Self.table.avatar(
            for: DeletedPersonFace.lookupUserID(Self.gone, deleted: true),
            photoURL: DeletedPersonFace.photoURL(photo, deleted: true),
            characterHint: nil
        )
        #expect(deleted == .initials)
        // 기준선 — 같은 사람이 탈퇴 전이면 표의 캐릭터 · 올린 사진이 선다(위 단언이 우연히 초록이 아님).
        #expect(Self.table.avatar(for: DeletedPersonFace.lookupUserID(Self.gone, deleted: false),
                                  photoURL: nil, characterHint: nil) == .character("fox"))
        #expect(Self.table.avatar(for: DeletedPersonFace.lookupUserID(Self.gone, deleted: false),
                                  photoURL: DeletedPersonFace.photoURL(photo, deleted: false), characterHint: nil)
                == .photo(photo, fallbackCharacterID: "fox"))
    }

    @Test("이름은 '탈퇴한 사용자' — 글자 '탈' · 1:1 줄의 이름과 같은 상수")
    func nameIsTheDeletedPeerName() {
        #expect(DeletedPersonFace.name == "탈퇴한 사용자")
        #expect(DeletedPersonFace.name == MessageNoticeText.peerName("민수", peerDeleted: true))
        #expect(DeletedPersonFace.name.first == "탈")
    }
}
