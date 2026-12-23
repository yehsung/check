import Foundation
import Testing

// 시험 자료와 데모 자료의 이름 · 번호는 지어낸 것만 쓴다(docs/test-data.md).
// 이름은 Tests/fixture-names.txt, 번호는 정해 둔 꼴이거나 Tests/fixture-ids.txt 에 있어야 한다.
struct FixtureNamesTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let folders = ["Tests/checkTests/Fixtures", "Sources/CheckMobileKit/Demo/Fixtures"]

    struct Finding: Hashable { let file: String; let kind: String }

    static func list(_ file: String) throws -> Set<String> {
        let text = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
        return Set(text.split(separator: "\n").map {
            String($0.prefix { $0 != "#" }).trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping
        }.filter { !$0.isEmpty })
    }

    /// 자료 글 하나에서 이름 칸의 값(그룹 이름 포함)과 번호를 꺼낸다.
    static func values(in text: String, isJSON: Bool) -> (names: Set<String>, ids: Set<String>) {
        let ns = text as NSString
        let whole = NSRange(location: 0, length: ns.length)
        var names = Set(nameKey.matches(in: text, range: whole).map { ns.substring(with: $0.range(at: 1)) })
        let ids = Set(uuid.matches(in: text, range: whole).map { ns.substring(with: $0.range).lowercased() })
        if isJSON, let object = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) {
            collectGroups(object, into: &names)
        }
        return (Set(names.map { $0.trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping }.filter { !$0.isEmpty }), ids)
    }

    static func collectGroups(_ object: Any, into names: inout Set<String>) {
        if let row = object as? [String: Any] {
            if let name = row["name"] as? String, !groupKeys.isDisjoint(with: row.keys) { names.insert(name) }
            row.values.forEach { collectGroups($0, into: &names) }
        } else if let rows = object as? [Any] {
            rows.forEach { collectGroups($0, into: &names) }
        }
    }

    static let groupKeys: Set<String> = ["join_code", "member_count", "members", "is_primary", "role", "owner_id", "joined_at"]
    static let nameKey = try! NSRegularExpression(pattern: #"\\*"(?:display_name|displayName|team_name|teamName|nickname|(?:peer|from|to|host|guest|reporter|target|sender|author|user|owner|opponent|winner)_name)\\*"\s*:\s*\\*"([^"\\]{1,40})\\*""#)
    static let uuid = try! NSRegularExpression(pattern: #"(?<![0-9A-Fa-f-])[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}(?![0-9A-Fa-f-])"#)

    /// 자료를 만드는 도구가 붙이는 이름(T-1a2b3c4d · bot-3 · script-…)과 채워 넣기 전의 틀.
    static func isGenerated(_ name: String) -> Bool {
        name.range(of: #"^(?:[Tt]-[0-9A-Fa-f]{8}|mjt-[0-9a-f-]{36}|bot-\d+|script-[a-z-]+|.*[%$<{(\\].*)$"#, options: .regularExpression) != nil
    }

    /// 한눈에 지어낸 것임을 아는 번호 꼴.
    static func isMadeUp(_ id: String) -> Bool {
        let digits = id.filter { $0 != "-" }
        return Set(digits).count <= 3 || digits.contains("123456789")
            || id.range(of: #"^[0-9a-f]{8}-(?:0000-[04]000-[089ab]000|0000-0000-0000|([0-9a-f])\1{3}-4([0-9a-f])\2\2-[89ab]([0-9a-f])\3\3)-"#, options: .regularExpression) != nil
    }

    static func findings(file: String, text: String, names: Set<String>, ids: Set<String>) -> Set<Finding> {
        let found = values(in: text, isJSON: file.hasSuffix(".json"))
        var out: Set<Finding> = []
        if found.names.contains(where: { !names.contains($0) && !isGenerated($0) }) { out.insert(Finding(file: file, kind: "이름")) }
        if found.ids.contains(where: { !ids.contains($0) && !isMadeUp($0) }) { out.insert(Finding(file: file, kind: "번호")) }
        return out
    }

    @Test("시험 자료와 데모 자료에는 목록에 있는 지어낸 이름과 번호만 있다")
    func fixturesUseListedValuesOnly() throws {
        let names = try Self.list("Tests/fixture-names.txt")
        let ids = try Self.list("Tests/fixture-ids.txt")
        var read = 0
        var out: Set<Finding> = []
        for folder in Self.folders {
            let base = Self.root.appendingPathComponent(folder)
            let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
            for case let url as URL in walker {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                read += 1
                out.formUnion(Self.findings(file: folder + "/" + url.lastPathComponent, text: text, names: names, ids: ids))
            }
        }
        #expect(read > 900, "자료 폴더를 못 읽었다: \(read)")
        let places = out.map { "\($0.file) (\($0.kind))" }.sorted().joined(separator: "\n")
        #expect(out.isEmpty, "목록에 없는 값이 있는 자료. 지어낸 값으로 바꾼다(docs/test-data.md):\n\(places)")
    }

    @Test("목록에 없는 이름 · 그룹 · 번호는 걸리고, 목록에 있거나 정해 둔 꼴이면 지나간다")
    func unlistedValuesAreCaught() {
        let names: Set<String> = ["구름빵", "주말 스터디"]
        func kinds(_ text: String, file: String = "a.json") -> Set<String> {
            Set(Self.findings(file: file, text: text, names: names, ids: []).map(\.kind))
        }
        #expect(kinds(#"{"display_name":"구름빵","user_id":"20000000-0000-4000-8000-0000000000a1"}"#).isEmpty)
        #expect(kinds(#"{"name":"주말 스터디","member_count":3}"#).isEmpty)
        #expect(kinds(#"{"name":"fox"}"#).isEmpty)
        #expect(kinds(#"{"display_name":"목록밖"}"#) == ["이름"])
        #expect(kinds(#""{\"display_name\":\"목록밖\"}""#, file: "a.txt") == ["이름"])
        #expect(kinds(#"{"name":"목록밖 모임","join_code":"AAAA"}"#) == ["이름"])
        #expect(kinds(#"{"user_id":"6f1c9a37-52be-4d08-9e61-b3a7c50d2f84"}"#) == ["번호"])
    }
}
