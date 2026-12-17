import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 관전 — 관전 줄 = 두 얼굴 겹침 32 + 'A vs B' type15 600 · [관전] 보조 작은 단추 + 눈.
@MainActor
@Suite("1.0.25 관전 줄 — 얼굴 겹침 32 · [관전] 회색 + 눈")
struct V1025WatchRowTests {
    static func code(_ file: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift") }

    @Test("공용 얼굴 겹침: 32 · 10 겹침 · 카드 바탕 테 · 보이스오버는 이름 줄만")
    func faces() throws {
        let block = try GamesChessSpectateTests.block(of: "struct GamesLiveFaces: View", in: try Self.code("GamesLobbyFrame"))
        #expect(block.contains("static let size: CGFloat = 32") && block.contains("HStack(spacing: -Self.overlap)"))
        #expect(block.contains(".accessibilityHidden(true)"))
    }

    @Test("다섯 게임 '지금 대결' 줄: 공용 얼굴 · 이름 줄 type15 600 · [관전] = 회색 작은 단추 + 눈 · 옛 vs 글자 · 틴트 칩 없음")
    func rows() throws {
        let rows: [(String, String)] = [
            ("GamesComponents", "GomokuPhoneText.watchChip"), ("GamesChessWatch", "GamesChessText.watch"),
            ("GamesReversiWatch", "ReversiPhoneText.watch"), ("GamesTetrisWatch", "TetrisPhoneText.watchChip"),
            ("GamesAlkkagiScreen", "AlkkagiPhoneText.watch"),
        ]
        for (file, label) in rows {
            let code = try Self.code(file)
            #expect(code.contains("AingButton(\(label), systemImage: \"eye\", kind: .gray, size: .sm)"), "\(file): [관전] 모양")
            #expect(!code.contains("AingButton(\(label), kind: .tinted"), "\(file): 옛 틴트 칩이 남았다")
            #expect(!code.contains("Text(\"vs\")"), "\(file): 얼굴 사이 vs 글자가 남았다")
        }
        for file in ["GamesComponents", "GamesChessWatch", "GamesReversiWatch", "GamesTetrisDuelScreen", "GamesAlkkagiScreen"] {
            #expect(try Self.code(file).contains("GamesLiveFaces(a: GamesLiveFace("), "\(file): 공용 얼굴이 아니다")
        }
    }
}
