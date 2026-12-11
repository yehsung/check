import AppKit
@testable import CheckCore
import Foundation
import SwiftUI
import Testing
@testable import check

// 얼굴 규칙(맥 0.4.4 — 2026-12-06 결재 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터").
// 인계 `.claude/face-rule-1206/handoff-mac.md` — 꼭 여덟 자리 · 같이 1 · 3 · 5.
//   · 무대(게임 판 · 탁자 · 경주 띠 · 대국 중 상대 카드)는 사진을 보지 않는다 — `CheckStageFaceView`(사진 인자 없음) · `CharacterPortrait`.
//     캐릭터를 모르면 아잉(판정 J6).
//   · 줄 얼굴(로비 · 결과 줄 · 확성기)은 나도 사진 먼저.
// 무대 부품 호출 수는 여기서만 센다 — 게임 창을 더하는 팀은 `V0335` 의 줄 얼굴 숫자만 올린다(병합 때 숫자가 부딪히지 않게).

private enum FR {
    static let me = "00000000-0000-4000-8000-0000000fa001"
    static let fox = "00000000-0000-4000-8000-0000000fa002"
    static let plain = "00000000-0000-4000-8000-0000000fa003"
    static let stranger = "00000000-0000-4000-8000-0000000fa004"

    static let table = AppUserCharacterDirectory(
        knownIDs: AppUserAvatarArt.knownIDs,
        rows: [AppUserCharacterRow(userId: fox, character: "fox"), AppUserCharacterRow(userId: plain, character: nil)]
    )
    static let emptyTable = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)

    /// 번들의 아잉 '찡그림' 초상 파일을 '올린 사진'으로 쓴다(V0335 와 같은 길 — file URL 이라 바로 읽힌다).
    static func photo() throws -> URL { try #require(CheckMascotAssets.url(for: .negative)) }

    static func sources() throws -> [String: String] { try V0325TooltipTests.strippedSources() }
}

// MARK: - 소스 계약(주석 걷고)

@Suite("얼굴 규칙 — 무대 자리는 무대 부품(소스 계약, 12-06 #d_ZyQZSTg31DEm)")
struct FaceRuleStageSourceTests {
    @Test("무대 부품을 부르는 곳 다섯 — 큐브 · 마작 자리 카드 · 길건너 띠 둘 · 대국 중 상대 카드, 자리마다 그 사람 id 와 착용값")
    func stageCallsAreTheBoardSeats() throws {
        let calls = try V0335AvatarCharacterSourceTests.calls(of: "CheckStageFaceView")
        #expect(Set(calls.map(\.file)) == ["RummyPanelMatch.swift", "MahjongPanelTable.swift", "CrossyDuelPanelMatch.swift"],
                "\(calls.map(\.file))")
        #expect(calls.count == 5, "\(calls.map(\.text))")
        #expect(calls.allSatisfy { !$0.text.contains("avatarURL") && !$0.text.contains("photo") }, "무대 부품에 사진을 넘겼다")
        let pairs: [(String, [String])] = [
            ("RummyPanelMatch.swift", ["userID: seat.userId.uuidString.lowercased()", "characterHint: seat.character"]),
            ("MahjongPanelTable.swift", ["userID: seat.user?.userId", "characterHint: seat.user?.character", "characterID: me?.characterID"]),
            ("CrossyDuelPanelMatch.swift", ["userID: myUserID", "characterID: me.characterID"]),
            ("CrossyDuelPanelMatch.swift", ["userID: opponent.id", "characterHint: opponent.characterID"]),
            ("CrossyDuelPanelMatch.swift", ["userID: match.opponent.id", "size: 40", "characterHint: match.opponent.characterID"]),
        ]
        for (file, needles) in pairs {
            #expect(calls.contains { call in call.file == file && needles.allSatisfy { call.text.contains($0) } },
                    "\(file) 에 \(needles) 가 함께 든 무대 부품 호출이 없다")
        }
    }

    @Test("무대 파일에는 사진 얼굴(CheckAvatarView)이 없다 — 판 · 탁자 · 띠 · 관전 · 알까기 판, 테트리스 상대 열은 초상")
    func stageFilesHaveNoPhotoFace() throws {
        let sources = try FR.sources()
        for file in ["RummyPanelMatch.swift", "MahjongPanelTable.swift", "CrossyDuelPanelMatch.swift",
                     "ReversiPanelMatch.swift", "AlkkagiGameView.swift", "AlkkagiPanelWatch.swift"] {
            let code = try #require(sources[file], "\(file) 가 없다")
            #expect(V0325TooltipTests.count("CheckAvatarView(", in: code) == 0, "\(file) 무대에 사진 얼굴이 다시 들어왔다")
        }
        // 테트리스 파일엔 로비 줄 얼굴이 있으니 상대 열 본문만 본다.
        let tetris = try #require(sources["TetrisDuelPanel.swift"])
        let column = try #require(V0325TooltipTests.between(tetris, "struct TetrisDuelOpponentColumn", "struct "))
        #expect(!column.contains("CheckAvatarView("), "테트리스 대국 중 상대 열이 사진 얼굴이다")
        #expect(column.contains("CharacterPortrait(characterID: match.opponent.characterID ?? ChessPlayerFace.fallbackCharacterID)"))
    }

    @Test("무대 부품에는 사진 길이 아예 없다 — 사진 인자 · 원격 이미지 · 사진 판정 없음")
    func stageFaceHasNoPhotoInput() throws {
        let avatar = try #require(try FR.sources()["CheckAvatarView.swift"])
        let stage = try #require(V0325TooltipTests.between(avatar, "struct CheckStageFaceView", "private struct AppUserAvatarStill"))
        #expect(!stage.contains("avatarURL") && !stage.contains("RemoteAvatarView") && !stage.contains("AvatarImageCache"))
        #expect(stage.contains("photoURL: nil"), "표 판정에 사진을 넘기지 않는다는 표시가 없다")
        #expect(stage.contains("ChessPlayerFace.fallbackCharacterID"), "모르는 사람을 아잉으로 접지 않는다(판정 J6)")
    }

    @Test("줄 얼굴은 나도 사진 — 마작 내 방 내 자리 · 마작 순위 내 줄 · 마작 결과 내 줄 · 내 확성기 배너 · 알까기 판 null = 아잉의 배선")
    func rowFacesCarryMyPhotoWiring() throws {
        let sources = try FR.sources()
        // 0.4.7: 마작 빈 탁자 내 의자(큐브 탁자 그림)는 없어지고 내 방 자리 줄 · 순위 내 줄이 같은 '내 얼굴' 한 곳을 쓴다(인계 §5.4).
        let room = try #require(sources["MahjongPanelRoom.swift"])
        #expect(room.contains("mahjongMyFace(me, userID: seat.peer?.id, server: seat.peer)"), "내 방 내 자리가 내 얼굴 한 곳을 안 쓴다")
        #expect(room.contains("me.avatarURL ?? server?.avatarUrl.flatMap(URL.init(string:))"), "내 자리 사진이 내 사진 먼저가 아니다")
        #expect(!room.contains("RummyTableChair"), "옛 탁자 의자가 남았다")
        let lobby = try #require(sources["MahjongPanelLobby.swift"])
        #expect(lobby.contains("avatarURL: MahjongRoomSummary.myAvatarURL(me: me, server: server),"))
        #expect(lobby.contains("characterHint: me.characterID)"), "내 얼굴이 이 맥의 캐릭터를 안 쓴다")
        #expect(lobby.contains("mahjongMyFace(me, userID: myID)"), "순위 내 줄이 내 얼굴 한 곳을 안 쓴다")
        let result = try #require(sources["MahjongPanelResult.swift"])
        #expect(result.contains("avatarURL: Self.rowAvatarURL(seat: seat, mySeat: payload.mySeat, me: me)"))
        let table = try #require(sources["MahjongPanelTable.swift"])
        #expect(table.contains("MahjongMatchResultCard(store: store, payload: payload, onToLobby: onToLobby, onRematch: onRematch, me: me)"))
        let banner = try #require(sources["WorkTimerStoreMegaphoneBanner.swift"])
        #expect(banner.contains("senderAvatarURL: myPersonCard?.avatarUrl.flatMap(URL.init(string:))"))
        let alkkagi = try #require(sources["AlkkagiGameView.swift"])
        #expect(alkkagi.contains("CharacterPortrait(characterID: Self.portraitCharacterID(profile)) .stageFaceSpoken(role)"))
        #expect(alkkagi.contains("playerPortrait(profile, role: isMe ? .mine : .opponent)"))
        #expect(!alkkagi.contains("person.crop.circle\").resizable().scaledToFit().foregroundStyle(CheckTheme.secondaryText) } #else"),
                "알까기 판 카드가 빈 착용값에 사람 기호를 그린다")
    }

    @Test("판 위 얼굴의 읽는 말 자리 — 탁자 · 띠 · 상대 열 · 관전 카드가 내 · 상대 · 선수를 가른다, 마작 탈퇴 자리는 이니셜")
    func stageFaceWordsWired() throws {
        let sources = try FR.sources()
        let wiring: [(String, [String])] = [
            ("MahjongPanelTable.swift", ["role: isMine ? .mine : .opponent, departed: seat.deleted == true"]),
            ("RummyPanelMatch.swift", ["characterID: style == .mine ? myCharacterID : nil, role: style == .mine ? .mine : .opponent",
                                       "seat: mine, style: .mine, myCharacterID: me.characterID)"]),
            ("CrossyDuelPanelMatch.swift", ["characterID: me.characterID, role: .mine", "characterHint: opponent.characterID, role: .opponent",
                                            "characterHint: match.opponent.characterID, role: .opponent"]),
            ("TetrisDuelPanel.swift", [".frame(width: 30, height: 30) .stageFaceSpoken(.opponent)", ".frame(width: 34, height: 34) .stageFaceSpoken(.player)"]),
            ("AlkkagiPanelWatch.swift", [".stageFaceSpoken(.player)"]),
        ]
        for (file, needles) in wiring {
            let code = try #require(sources[file], "\(file) 없음")
            for needle in needles {
                #expect(code.contains(needle), "\(file): '\(needle)' 가 없다")
            }
        }
        let avatar = try #require(sources["CheckAvatarView.swift"])
        #expect(avatar.contains("if departed { AppUserAvatarStill(avatar: .initials, name: name, size: size) }"), "탈퇴 자리 갈래가 없다")
    }
}

// MARK: - 판정(순수)

@Suite("얼굴 규칙 — 무대 캐릭터 고르기 · 줄 사진 고르기(값)")
struct FaceRuleStageRuleTests {
    @Test("무대 캐릭터: 내 자리 고른 캐릭터 → 표 → 행 착용값 → 모르면 아잉")
    @MainActor
    func stageCharacterOrder() {
        func pick(_ user: String?, hint: String? = nil, mine: String? = nil, table: AppUserCharacterDirectory = FR.table) -> String {
            CheckStageFaceView.stageCharacterID(characters: table, userID: user, characterHint: hint, characterID: mine)
        }
        #expect(pick(FR.fox) == "fox")
        #expect(pick(FR.fox, hint: "ghost") == "fox", "표가 아는 사람은 표가 이긴다")
        #expect(pick(FR.plain) == "aing", "표의 null = 아잉")
        #expect(pick(FR.stranger, hint: "ghost") == "ghost", "표가 모르면 행 착용값")
        #expect(pick(FR.stranger) == "aing", "모르는 사람은 이니셜이 아니라 아잉(J6)")
        #expect(pick(FR.stranger, hint: "dragon") == "aing", "이 빌드가 못 그리는 착용값도 아잉")
        #expect(pick(nil) == "aing")
        #expect(pick(FR.fox, mine: "shiba") == "shiba", "내 자리는 이 맥에서 고른 캐릭터가 표보다 앞선다")
        #expect(pick(FR.fox, mine: "dragon") == "fox", "못 그리는 내 값이면 표로 내려간다")
        #expect(pick(FR.stranger, table: FR.emptyTable) == "aing")
    }

    @Test("알까기 판 옆 카드: 착용값이 비면 온라인 · 로컬 모두 아잉(사람 기호 아님 — 안드로이드 · 아이폰과 같다)")
    @MainActor
    func alkkagiNullIsAing() {
        #expect(AlkkagiGameView.portraitCharacterID(AlkkagiPlayerProfile(name: "민수")) == "aing")
        #expect(AlkkagiGameView.portraitCharacterID(AlkkagiPlayerProfile(name: "민수", characterID: "fox")) == "fox")
        #expect(AlkkagiGameView.portraitCharacterID(AlkkagiPlayerProfile(name: "플레이어 1")) == "aing")
    }

    @Test("판 위 캐릭터의 읽는 말 — 내 · 상대 · 선수 캐릭터(세 기기 같은 세 낱말 · 누구든 '내 캐릭터'가 아니다)")
    func stageFaceWords() {
        #expect(StageFaceRole.mine.spoken == "내 캐릭터")
        #expect(StageFaceRole.opponent.spoken == "상대 캐릭터")
        #expect(StageFaceRole.player.spoken == "선수 캐릭터")
    }

    @Test("마작 결과 줄: 내 줄은 내 사진 → 자리 줄 사진, 남의 줄(봇)은 자리 줄 그대로")
    func mahjongResultRowPhoto() throws {
        let mine = try #require(URL(string: "https://x.invalid/me.jpg"))
        let server = "https://x.invalid/server.jpg"
        func seat(_ no: Int, avatar: String?) throws -> MahjongStateSeat {
            MahjongStateSeat(seatNo: no, user: MahjongStateUser(userId: FR.me, displayName: "나", avatarUrl: avatar, character: nil))
        }
        let withPhoto = ChessPlayerFace(name: "나", avatarURL: mine, characterID: "fox")
        let noPhoto = ChessPlayerFace(name: "나", avatarURL: nil, characterID: "fox")
        // 연습판: 내 자리 줄엔 사진이 없다 → 앱이 아는 내 사진.
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(0, avatar: nil), mySeat: 0, me: withPhoto) == mine)
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(0, avatar: nil), mySeat: 0, me: noPhoto) == nil)
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(0, avatar: server), mySeat: 0, me: noPhoto) == URL(string: server))
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(0, avatar: server), mySeat: 0, me: nil) == URL(string: server))
        // 남의 줄 — 내 사진이 새지 않는다.
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(2, avatar: nil), mySeat: 0, me: withPhoto) == nil)
        #expect(MahjongMatchResultCard.rowAvatarURL(seat: try seat(2, avatar: server), mySeat: 0, me: withPhoto) == URL(string: server))
    }

    @Test("마작 내 방 내 자리 · 순위 내 줄: 내 id · 내 사진(없으면 서버 사진) · 이 맥의 캐릭터 · 사진 모르면 nil")
    @MainActor
    func mahjongMySeatFace() throws {
        // 0.4.7: 옛 빈 탁자 내 의자(`soloChair`)의 뜻이 내 방 자리 줄 · 순위 내 줄의 '내 얼굴'로 옮겨 왔다(판정 J1 그대로).
        let photo = try #require(URL(string: "https://x.invalid/me.jpg"))
        let server = "https://x.invalid/server.jpg"
        let withPhoto = ChessPlayerFace(name: "예성", avatarURL: photo, characterID: "shiba")
        let noPhoto = ChessPlayerFace(name: "예성", avatarURL: nil, characterID: "shiba")
        let peer = MahjongPeer(id: FR.me, displayName: "예성", avatarUrl: server, character: "fox")
        #expect(MahjongRoomSummary.myAvatarURL(me: withPhoto, server: nil) == photo)
        #expect(MahjongRoomSummary.myAvatarURL(me: withPhoto, server: peer) == photo, "서버 사진이 내 사진을 이겼다")
        #expect(MahjongRoomSummary.myAvatarURL(me: noPhoto, server: peer) == URL(string: server))
        #expect(MahjongRoomSummary.myAvatarURL(me: noPhoto, server: nil) == nil)
        let face = mahjongMyFace(withPhoto, userID: FR.me, server: peer)
        #expect(face.userID == FR.me && face.avatarURL == photo && face.name == "예성")
        #expect(face.characterHint == "shiba", "내 자리가 서버 착용값을 이 맥의 캐릭터보다 먼저 쓴다")
        let personal = mahjongMyFace(noPhoto, userID: nil)
        #expect(personal.avatarURL == nil && personal.userID == nil && personal.characterHint == "shiba")
    }
}

// MARK: - 스토어(내 확성기 배너)

@MainActor
@Suite("얼굴 규칙 — 내 확성기 배너는 내 사진(스토어 경로)")
struct FaceRuleMegaphoneTests {
    private typealias F = GroupScreensFixture

    private func store(myAvatar: String?, function: String = #function) -> WorkTimerStore {
        let store = groupScreenStore("face-rule-megaphone-\(myAvatar == nil ? "none" : "photo")", function: function)
        store.megaphoneBanner.schedule = { _, _ in }
        let now = Date(timeIntervalSince1970: 1_795_000_000)
        var me = F.boardMember(F.me, "예성", role: "owner")
        if let myAvatar { me = me.replacingOccurrences(of: #""avatar_url":null"#, with: #""avatar_url":"\#(myAvatar)""#) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]),
                        board: F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "owner", now: now,
                                           members: [me, F.boardMember(F.minji, "민지", role: "member")]))
        return store
    }

    @Test("보낸 직후 '이렇게 떴어요' 배너에 내가 올린 사진이 실린다 · 사진이 없으면 nil(캐릭터)")
    func ownBannerCarriesMyPhoto() throws {
        let url = "https://xfnhfjvubetkdnfkfljg.supabase.co/storage/v1/object/public/avatars/me.jpg"
        let withPhoto = store(myAvatar: url)
        #expect(withPhoto.myPersonCard?.avatarUrl == url, "전제: 내 칸에 사진이 있다")
        withPhoto.presentOwnMegaphoneBanner(body: "📢 간식 있어요", megaphoneID: "mp-own-1")
        let banner = try #require(withPhoto.megaphoneBanner.current)
        #expect(banner.isOwn && banner.senderAvatarURL == URL(string: url))

        let noPhoto = store(myAvatar: nil)
        noPhoto.presentOwnMegaphoneBanner(body: "📢 간식 있어요", megaphoneID: "mp-own-2")
        let plain = try #require(noPhoto.megaphoneBanner.current)
        #expect(plain.isOwn && plain.senderAvatarURL == nil, "사진 없는 사람에게 사진을 지어냈다")
    }
}

// MARK: - 그림

@MainActor
@Suite("얼굴 규칙 — 무대 얼굴 그림(사진을 줘도 캐릭터 · 모르면 아잉)")
struct FaceRuleStageRenderTests {
    private typealias R = V0335AvatarCharacterRenderTests

    @Test("무대 얼굴: 모르는 사람은 아잉(이니셜이 아니다) · 아는 사람은 그 캐릭터")
    func unknownIsAingOnStage() throws {
        let stranger = try R.bitmap(CheckStageFaceView(name: "민수", userID: FR.stranger, size: 26, role: .opponent).environment(\.appUserCharacters, FR.table))
        let aing = try R.bitmap(CheckStageFaceView(name: "민수", userID: FR.plain, size: 26, role: .opponent).environment(\.appUserCharacters, FR.table))
        let initials = try R.bitmap(CheckAvatarView(name: "민수", userID: FR.stranger, size: 26).environment(\.appUserCharacters, FR.table))
        let fox = try R.bitmap(CheckStageFaceView(name: "민수", userID: FR.fox, size: 26, role: .opponent).environment(\.appUserCharacters, FR.table))
        #expect(R.meanDifference(stranger, aing) < 3, "모르는 사람이 아잉으로 안 섰다")
        #expect(R.meanDifference(stranger, initials) > 20, "무대에 이니셜이 섰다(기준선: 줄 얼굴은 이니셜)")
        #expect(R.share(aing, where: R.isLavender) > 0.2)
        #expect(R.share(fox, where: R.isOrange) > 0.2, "아는 사람의 캐릭터를 안 그린다")
    }

    @Test("마작 탈퇴 자리(J3): 아잉으로 접지 않고 지금 모양(이니셜) 그대로 — 아는 착용값이 남아 있어도")
    func departedSeatKeepsInitials() throws {
        let departed = try R.bitmap(CheckStageFaceView(name: "탈퇴", userID: nil, size: 26, characterHint: "fox", role: .opponent,
                                                       departed: true).environment(\.appUserCharacters, FR.table))
        let initials = try R.bitmap(CheckAvatarView(name: "탈퇴", userID: nil, size: 26).environment(\.appUserCharacters, FR.table))
        let aing = try R.bitmap(CheckStageFaceView(name: "탈퇴", userID: nil, size: 26, role: .opponent).environment(\.appUserCharacters, FR.table))
        #expect(R.meanDifference(departed, initials) < 3, "탈퇴 자리가 옛 이니셜 모양이 아니다")
        #expect(R.meanDifference(departed, aing) > 20, "탈퇴 자리에 아잉이 섰다(기준선: 같은 자리 departed 없음 = 아잉)")
        #expect(R.share(departed, where: R.isOrange) < 0.02, "탈퇴 자리가 남은 착용값(여우)을 그렸다")
    }

    /// 경주 띠(620pt · @2x)의 얼굴 칸 하나를 자른다 — 점 가운데 = 트랙 위 점수 자리, 띠 높이 44 의 가운데.
    private func bandFace(_ band: NSBitmapImageRep, score: Int) throws -> NSBitmapImageRep {
        let x = CrossyDuelRaceTrackLayout.centerX(score: score, goal: 100, bandWidth: CrossyDuelWindowLayout.innerWidth)
        let mid = CrossyDuelWindowLayout.raceBandHeight / 2
        let rect = CGRect(x: (x - 13) * 2, y: (mid - 13) * 2, width: 52, height: 52)
        let crop = try #require(band.cgImage?.cropping(to: rect))
        return NSBitmapImageRep(cgImage: crop)
    }

    private func band(photo: URL?) throws -> NSBitmapImageRep {
        let me = ChessPlayerFace(name: "영식", avatarURL: photo, characterID: "shiba")
        let opponent = CrossyDuelUser(id: FR.fox, displayName: "민수", avatarURL: photo?.absoluteString, characterID: "fox",
                                      isWorking: true, isCapable: true, inMatch: true, isFocused: false)
        let view = CrossyDuelRaceBand(
            snapshot: CrossyDuelRaceSnapshot(myScore: 20, opponentScore: 70, goal: 100, myDeaths: 0, opponentDeaths: 0, remaining: 161),
            me: me, myUserID: FR.me, opponent: opponent, isFinished: false)
            .background(CheckTheme.background)
            .environment(\.appUserCharacters, FR.table)
            .environment(\.colorScheme, .dark)
        return try #require(CheckRenderSettle.bitmap(view, scale: 2))
    }

    @Test("길건너 경주 띠: 나와 상대에게 사진을 줘도 얼굴 칸은 사진 없을 때와 같다 · 같은 사진은 줄 얼굴에선 갈린다(기준선)")
    func crossyBandIgnoresPhotos() throws {
        let photo = try FR.photo()
        let plain = try band(photo: nil)
        let photographed = try band(photo: photo)
        for score in [20, 70] {
            let a = try bandFace(plain, score: score)
            let b = try bandFace(photographed, score: score)
            #expect(R.meanDifference(a, b) < 3, "점수 \(score) 점의 얼굴이 사진을 그렸다")
        }
        // 내 점은 이 맥에서 고른 시바, 상대 점은 여우 — 두 점이 같은 그림이면 자르기가 헛돈다.
        #expect(R.meanDifference(try bandFace(plain, score: 20), try bandFace(plain, score: 70)) > 20)
        // 기준선: 같은 사진을 줄 얼굴(로비 줄과 같은 부품)에 주면 사진 없을 때와 갈린다.
        let rowPlain = try R.bitmap(CheckAvatarView(name: "민수", userID: FR.fox, size: 26).environment(\.appUserCharacters, FR.table))
        let rowPhoto = try R.bitmap(CheckAvatarView(name: "민수", userID: FR.fox, avatarURL: photo, size: 26)
            .environment(\.appUserCharacters, FR.table))
        #expect(R.meanDifference(rowPlain, rowPhoto) > 20, "기준선이 갈리지 않는다 — 사진이 안 그려지는 시험이면 위 단언이 헛돈다")
    }
}
