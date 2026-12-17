import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 얼굴 규칙〕 대표 결정 #d_ZyQZSTg31DEm(12-06) "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터" — 인계
/// `.claude/face-rule-1206/handoff-ios.md` 꼭 아홉 · 같이 넷 · 문구. 판정 J1~J5 그대로. 안드로이드 판 13 과 같은 모양.
/// 화면 파일 대부분이 `#if os(iOS)` 라 맥 스위트는 소스 계약으로 잰다(값으로 잴 수 있는 매핑 · 글자는 값으로).
@MainActor
@Suite("1.0.24 — 얼굴 규칙: 줄은 사진(나도) · 판 위 선수는 캐릭터")
struct V1024FaceRuleTests {
    static func code(_ path: String) throws -> String { try IntegrationContractTests.code(path) }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    /// `PersonAvatar(` 호출마다 닫는 괄호까지의 글자(중첩 괄호를 센다).
    static func calls(_ name: String, in source: String) -> [String] {
        var result: [String] = []
        var rest = source[...]
        while let hit = rest.range(of: name + "(") {
            var depth = 0
            var end = hit.upperBound
            var index = source.index(before: hit.upperBound)
            while index < source.endIndex {
                let ch = source[index]
                if ch == "(" { depth += 1 }
                if ch == ")" { depth -= 1; if depth == 0 { end = source.index(after: index); break } }
                index = source.index(after: index)
            }
            result.append(String(source[hit.lowerBound..<end]))
            rest = source[end...]
        }
        return result
    }

    // MARK: 꼭-1 · 꼭-2 — 순위 내 줄도 사진 먼저

    @Test("꼭-1 · 2: 순위 줄 얼굴 부품에 캐릭터 초상 갈래가 없다 · 토큰/미니게임/게임 탭 순위는 내 줄도 줄의 사진을 넘긴다 · 내 초상 값은 걷었다")
    func rankRowsUsePhotoForMe() throws {
        let parts = try Self.code("Sources/CheckMobileKit/Components/RankBoardParts.swift")
        #expect(!parts.contains("CharacterPortrait("), "순위 줄 얼굴이 다시 내 줄만 캐릭터로 그린다")
        let face = Self.calls("PersonAvatar", in: parts)
        // 〔1.0.25 출시 전 R04 · 시안 §1-8〕 순위 탭 어제 1등 새 꼴도 같은 `PersonAvatar` 로 사진 먼저(둘째 부르기 — 승자 사진 · 사용자 id).
        #expect(face.count == 2 && face[0].contains("url: url") && face[0].contains("characterHint: characterHint"))
        #expect(face.count == 2 && face[1].contains("url: face.url") && face[1].contains("userID: face.userID"))

        let sections = try Self.code("Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift")
        #expect(!sections.contains("myCharacterID") && !sections.contains("myCharacterMood") && !sections.contains("me: isMe"),
                "순위 판이 아직 내 착용 캐릭터를 줄에 넘긴다")
        let rows = Self.calls("RankingsFace", in: sections).filter { $0.contains("entry.userID") }
        #expect(rows.count == 2 && rows.allSatisfy { $0.contains("url: entry.avatarURL") }, "토큰 · 미니게임 줄이 사진을 안 넘긴다: \(rows)")
        let tab = try Self.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift")
        #expect(!tab.contains("var myCharacterID") && !tab.contains("var myCharacterMood"))

        let mini = try Self.code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(!mini.contains("rankFace") && !mini.contains("me: isMe"), "게임 탭 미니게임 순위의 내 줄이 캐릭터다")
        #expect(Self.calls("RankRowFace", in: mini).allSatisfy { $0.contains("url: entry.avatarURL") })
        let games = try Self.code("Sources/CheckMobileKit/Games/GamesComponents.swift")
        #expect(!games.contains("rankFace"), "쓸 곳이 없어진 rankFace 가 남았다")
    }

    // MARK: 꼭-3 · 4 · 5 · 같이-3 — 그룹 줄이 서버 사진 · 캐릭터를 지킨다

    @Test("꼭-3: 그룹 멤버 줄 — 보드의 avatar_url · character 를 지킨다(빈 글자 사진은 nil) · 나도 같다")
    func groupMemberKeepsPhoto() throws {
        let board = try Self.decode(GroupBoard.self, """
        {"status":"ok","members":[
          {"user_id":"u-me","display_name":"나","avatar_url":"https://x.test/me.jpg","character":"fox"},
          {"user_id":"u-b","display_name":"비","avatar_url":"","character":"shiba"},
          {"user_id":"u-c","display_name":"씨"}]}
        """)
        let members = try #require(board.members).map { GroupsServerMapping.member($0, myUserID: "u-me") }
        #expect(members[0].isMe && members[0].avatarURL == URL(string: "https://x.test/me.jpg") && members[0].character == "fox", "내 줄 사진을 버렸다")
        #expect(members[1].avatarURL == nil && members[1].character == "shiba", "빈 글자 사진이 주소가 됐거나 캐릭터를 버렸다")
        #expect(members[2].avatarURL == nil && members[2].character == nil)
    }

    @Test("꼭-4: 사람별 순위 줄 — person 의 사진 · 캐릭터(없으면 보드 값)를 지킨다 · 중첩 꼴과 펼친 꼴 둘 다")
    func personRankKeepsPhoto() throws {
        let board = try Self.decode(GroupBoard.self, """
        {"status":"ok","members":[{"user_id":"u-b","display_name":"비","avatar_url":"https://x.test/b-board.jpg","character":"shiba"}]}
        """)
        let nested = try Self.decode(PersonRankPage.self, """
        {"status":"ok","rows":[{"person":{"user_id":"u-me","display_name":"나","avatar_url":"https://x.test/me.jpg","character":"fox"},"week_seconds":3600,"rank":1},
                               {"person":{"user_id":"u-b","display_name":"비"},"week_seconds":60,"rank":2}]}
        """)
        let rows = GroupsServerMapping.personRows(nested, board: board, myUserID: "u-me", now: Date(), live: false)
        #expect(rows[0].isMe && rows[0].avatarURL == URL(string: "https://x.test/me.jpg") && rows[0].character == "fox", "내 순위 줄 사진을 버렸다")
        #expect(rows[1].avatarURL == URL(string: "https://x.test/b-board.jpg") && rows[1].character == "shiba", "줄에 없을 때 보드 값으로 채우지 않았다")

        let flat = try Self.decode(PersonRankPage.self, """
        {"status":"ok","rows":[{"user_id":"u-c","display_name":"씨","avatar_url":"https://x.test/c.jpg","character":"ghost","week_seconds":10,"rank":1}]}
        """)
        let flatRows = GroupsServerMapping.personRows(flat, board: nil, myUserID: "u-me", now: Date(), live: false)
        #expect(flatRows.first?.avatarURL == URL(string: "https://x.test/c.jpg") && flatRows.first?.character == "ghost")
    }

    @Test("같이-3: 가입 요청 줄은 캐릭터 힌트만 지킨다(그룹 밖 사람 — 사진은 서버가 안 준다)")
    func joinRequestKeepsCharacter() throws {
        let request = try Self.decode(GroupJoinRequest.self, """
        {"request_id":"r1","user":{"user_id":"u-x","display_name":"엑스","character":"robot"},"created_at":"2026-12-06T00:00:00Z"}
        """)
        #expect(GroupsServerMapping.request(request)?.character == "robot")
    }

    @Test("꼭-3 · 4 · 5 화면: 그룹 화면 얼굴마다 사진 · 힌트를 넘긴다 · 그룹 순위 줄에 url: nil 이 없다 · 가입 요청 · 프로필 작은 얼굴은 힌트")
    func groupViewsPassPhoto() throws {
        let home = try Self.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift")
        let homeCalls = Self.calls("PersonAvatar", in: home)
        #expect(homeCalls.count >= 2 && homeCalls.allSatisfy { $0.contains("url:") && $0.contains("characterHint:") },
                "그룹 화면 줄 얼굴이 사진 없이 그린다: \(homeCalls)")
        let ranking = try Self.code("Sources/CheckMobileKit/Groups/GroupRankingViews.swift")
        #expect(!ranking.contains("url: nil"), "그룹 사람별 순위 줄이 사진을 안 넘긴다")
        #expect(ranking.contains("url: row.avatarURL") && ranking.contains("characterHint: row.character"))
        let sheet = try Self.code("Sources/CheckMobileKit/Groups/GroupSheetViews.swift")
        #expect(sheet.contains("characterHint: request.character"))
        let person = try Self.code("Sources/CheckMobileKit/Groups/GroupPersonSheet.swift")
        #expect(person.contains("characterHint: state.characterID"), "프로필 아래 작은 얼굴이 무대와 다른 얼굴(이니셜)로 갈린다")
    }

    // MARK: 꼭-6 · 7 · 8 · 9 — 판 · 탁자 위 선수는 캐릭터

    @Test("꼭-6 · 7 · 8: 알까기 · 마작 · 큐브 판 선수는 캐릭터(무표정) · 마작 탈퇴 자리만 지금 모양(J3)")
    func boardSeatsAreCharacters() throws {
        let alkkagi = try Self.code("Sources/CheckMobileKit/Games/GamesAlkkagiMatch.swift")
        #expect(!alkkagi.contains("PersonAvatar("), "알까기 판 선수가 사진이다")
        // 1.0.25(새 디자인 4단계): 크기는 선수 띠 공용 값(32 그대로 — `GamesPlayerBandMetrics.face`).
        #expect(alkkagi.contains("CharacterPortrait(id: characterID, mood: .plain, size: GamesPlayerBandMetrics.face, badge: .stone(isBlack: color == .black), subject: subject)"))
        #expect(alkkagi.contains("subject: .opponent") && alkkagi.contains("subject: .mine") && alkkagi.contains("subject: .player"))

        let mahjong = try Self.code("Sources/CheckMobileKit/Games/GamesMahjongTable.swift")
        let mahjongFaces = Self.calls("PersonAvatar", in: mahjong)
        #expect(mahjongFaces.count == 1, "마작 탁자에 사진 얼굴이 남았다: \(mahjongFaces)")
        let deletedBranch = try #require(mahjong.range(of: "if seat.deleted == true {"))
        #expect(mahjong.range(of: "PersonAvatar(")!.lowerBound > deletedBranch.lowerBound, "이니셜 얼굴이 탈퇴 자리 밖에도 선다")
        #expect(mahjong.contains("CharacterPortrait(id: mine ? (me?.characterID ?? seat.user?.character) : seat.user?.character, mood: .plain"))

        let rummy = try Self.code("Sources/CheckMobileKit/Games/GamesRummyMatchChrome.swift")
        #expect(!rummy.contains("PersonAvatar("), "큐브 판 자리 카드가 사진이다")
        #expect(rummy.contains("CharacterPortrait(id: characterID, mood: .plain, size: ringDiameter - 7"))
        #expect(rummy.contains("characterID: isMine ? (myCharacterID ?? seat.character) : seat.character"))
        let rummyMatch = try Self.code("Sources/CheckMobileKit/Games/GamesRummyMatch.swift")
        #expect(rummyMatch.contains("myCharacterID: GamesMeIdentity.current(store.context).characterID"))
    }

    @Test("꼭-9: 체스 로봇 판의 나 = 착용 캐릭터 + 돌 배지(색 점 아님) · 로비가 내 정체를 클로저로 넘긴다")
    func chessRobotMeIsCharacter() throws {
        let views = try Self.code("Sources/CheckMobileKit/Games/GamesChessAIViews.swift")
        #expect(!views.contains("GamesChessAIColorDot(color: color, size: 32)"), "로봇 판 내 카드가 아직 말 색 점이다")
        #expect(views.contains("CharacterPortrait(id: identity.characterID, mood: identity.mood, size: 44, badge: .stone(isBlack: color == .black))"))
        #expect(views.contains("GamesChessAIScreen(store: store, me: me)"))
        let lobby = try Self.code("Sources/CheckMobileKit/Games/GamesChessScreen.swift")
        #expect(lobby.contains("GamesChessAISection(store: chess, me: { GamesMeIdentity.current(store.context) })"))
    }

    @Test("J1: 큐브 대기방의 내 의자는 내 사진(나 탭 값)을 넘긴다 — 방을 만들기 전에도")
    func rummyRoomMyChairPhoto() throws {
        let room = try Self.code("Sources/CheckMobileKit/Games/GamesRummyRoom.swift")
        #expect(room.contains("myAvatarURL: store.context.links.me?.avatarURL?.absoluteString"), "대기방 내 의자가 늘 캐릭터다")
        #expect(!room.contains("myAvatarURL: nil"))
    }

    @Test("읽는 말: 판 위 남의 초상은 '상대 캐릭터' · 관전은 '선수 캐릭터' — 누구든 '내 캐릭터'로 읽지 않는다")
    func portraitSubjects() throws {
        let portrait = try Self.code("Sources/CheckMobileKit/Components/CharacterPortrait.swift")
        for word in ["\"내 캐릭터\"", "\"상대 캐릭터\"", "\"선수 캐릭터\""] { #expect(portrait.contains(word)) }
        #expect(portrait.contains("return state.isEmpty ? subject.label : \"\\(subject.label), \\(state)\""))
        for file in ["GamesGomokuMatch", "GamesReversiMatch", "GamesChessMatch"] {
            let source = try Self.code("Sources/CheckMobileKit/Games/\(file).swift")
            #expect(source.contains("subject: isMySeat ? .mine : .opponent") && source.contains("isMySeat: true"), "\(file) 상대 초상이 '내 캐릭터'로 읽힌다")
        }
        for file in ["GamesGomokuWatch", "GamesReversiWatch", "GamesChessWatch", "GamesTetrisWatch"] {
            #expect(try Self.code("Sources/CheckMobileKit/Games/\(file).swift").contains("subject: .player"), "\(file) 관전 선수가 '내 캐릭터'로 읽힌다")
        }
        #expect(try Self.code("Sources/CheckMobileKit/Games/GamesTetrisDuelMatch.swift").contains("subject: .opponent"))
    }

    // MARK: 같이-2 — 오목 줄 얼굴 힌트

    @Test("같이-2: 오목 사람(GomokuUser) 줄 얼굴은 모두 착용값 힌트를 넘긴다(표가 비었을 때 이니셜 깜박임 없음)")
    func gomokuHints() throws {
        let files = ["GamesGomokuScreen", "GamesGomokuSheets", "GamesGomokuMatch", "GamesComponents"]
        var checked = 0
        for file in files {
            let source = try Self.code("Sources/CheckMobileKit/Games/\(file).swift")
            for call in Self.calls("PersonAvatar", in: source) where call.contains("avatarLink") {
                checked += 1
                #expect(call.contains("characterHint:"), "\(file): \(call)")
            }
        }
        // 1.0.25 B14: 결과 카드의 '상대 · 이름' 줄 얼굴(20)이 빠졌다 — 결과는 대국과 같은 상대 띠(캐릭터 초상)를 쓴다. 7 → 6.
        // 1.0.25 4단계 관전 줄: '지금 대결' 줄 얼굴 둘은 공용 겹침 얼굴(GamesLiveFaces)로 — 6 → 4, 힌트는 아래에서 따로 본다.
        #expect(checked >= 4, "오목 얼굴 호출을 \(checked)곳만 찾았다")
        let row = try Self.code("Sources/CheckMobileKit/Games/GamesComponents.swift")
        #expect(row.contains("characterID: live.a.characterID") && row.contains("characterID: live.b.characterID"), "관전 줄 얼굴 힌트")
        let faces = try Self.code("Sources/CheckMobileKit/Games/GamesLobbyFrame.swift")
        #expect(faces.contains("characterHint: face.characterID"), "공용 겹침 얼굴이 착용값 힌트를 안 넘긴다")
    }

    // MARK: 문구

    @Test("문구: 프로필 고치기 설명 세 줄이 새 규칙(안드로이드 판 13 과 같은 글)")
    func wording() {
        #expect(MeText.avatarRoleNote == "사진과 별명은 목록·순위·대화에 나와요. 사진이 없거나 같은 그룹이 아닌 사람에게는 착용 캐릭터가 대신 보여요.")
        #expect(MeText.characterRoleTitle == "크게 보이는 자리에는 캐릭터가 나와요")
        #expect(MeText.characterRoleNote == "지금 탭 카드·나 탭·프로필 위·게임 판, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요.")
    }
}
