import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔새 로비 12-11 — 대표 결재 #d_SsvLtxgNl7Wz〕 맥 줄다리기 · 윷놀이 로비 · 내 방 그림(창은 늘 어둡게 — #d_OXH1glyynva3). 그림은 CHECK_SNAPSHOT_DIR/yuttug-lobby/ 에 남는다.
// 사람 · 기록은 폰 데모와 같은 지어낸 픽스처(`Fixtures/yuttug-lobby/*.json` = 아이폰 Demo/Fixtures/games/_games-* 사본)라 세 기기 그림이 같은 장면이다.
// 0.4.7 대기창 공용 부품(DuelLobbyKit · 820×600 · #d_OXH1glyynva3)으로 그린다 — 띠 그림은 공용 부품의 게임 칸 그림(hub-yut · hub-tug).

private let ytlFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/yuttug-lobby")
private let ytlNow = Date(timeIntervalSince1970: 1_800_000_000)
private let ytlMe = "d0000000-0000-4000-8000-000000000001"

private func ytlDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(contentsOf: ytlFolder.appendingPathComponent("\(name).json")))
}

private struct YTLError: Error {}

@MainActor
private final class YTLHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init() {
        let host = "yuttug-lobby-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in nil }
        service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: ytlMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw YTLError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum YTLRetention { static var hosts: [YTLHost] = [] }

@MainActor
private func ytlHost() -> YTLHost {
    let host = YTLHost()
    YTLRetention.hosts.append(host)
    return host
}

@MainActor
private func ytlTug() throws -> TugStore {
    let store = TugStore()
    store.attach(host: ytlHost())
    store.loopStepSeconds = 3_600
    store.makeFrameChannel = { nil }
    store.clock = { ytlNow }
    store.lobby = try ytlDecode(TugLobbyResponse.self, "tug_lobby")
    store.ranking = try ytlDecode(TugRankingResponse.self, "tug_ranking")
    return store
}

@MainActor
private func ytlYut(room: Bool) throws -> YutStore {
    let store = YutStore()
    store.attach(host: ytlHost())
    store.pollStepSeconds = 3_600
    store.practiceDelaySeconds = 3_600
    store.clock = { ytlNow }
    store.lobby = try ytlDecode(YutLobbyResponse.self, room ? "yut_room_lobby" : "yut_lobby")
    store.ranking = try ytlDecode(YutRankingResponse.self, "yut_ranking")
    if room { _ = store.applyState(try #require(try ytlDecode(YutActionResponse.self, "yut_state").state)) }
    return store
}

@MainActor
private func ytlBitmap(_ view: some View, scheme: ColorScheme) throws -> NSBitmapImageRep {
    // 앱 창 루트는 스토어의 캐릭터 한 표를 건다(`configure(store:safety:)`) — 시험은 픽스처 사람들이 입은 캐릭터를 아는 표로.
    let characters = AppUserCharacterDirectory(knownIDs: ["aing", "fox", "squirrel", "ghost", "jellyfish", "shiba", "robot"])
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize().environment(\.colorScheme, scheme).environment(\.appUserCharacters, characters),
                                                scale: 2) else { throw YTLError() }
    return bitmap
}

@MainActor
@Suite("맥 줄다리기 · 윷놀이 새 로비 렌더(12-11)", .serialized)
struct V0407YutTugLobbyMacRenderTests {
    @Test("세 화면(맥은 늘 어두운 모드 — #d_OXH1glyynva3) — 폰과 같은 장면 · 같은 순서")
    func lobbiesInBothModes() throws {
        let sub = "yuttug-lobby"
        let tug = try ytlTug()
        #expect(tug.visibleInvites.count == 1 && tug.visibleUsers.count == 4 && tug.ranking?.rows?.count == 3)
        let yut = try ytlYut(room: false)
        #expect(yut.screen == .lobby && yut.visibleInvites.count == 1 && yut.visiblePublicRooms.count == 2)
        let room = try ytlYut(room: true)
        #expect(room.screen == .room && room.isHostOfRoom)
        for (scheme, name) in [(ColorScheme.dark, "dark")] {
            let tugShot = try ytlBitmap(TugPanel(store: tug, clipsListInsteadOfScroll: true), scheme: scheme)
            #expect(tugShot.pixelsWide == Int(DuelLobbyLayout.contentSize.width) * 2 && tugShot.pixelsHigh == Int(DuelLobbyLayout.contentSize.height) * 2)
            MiniGameSnapshots.save(tugShot, name: "mac-tug-\(name).png", sub: sub)
            let yutShot = try ytlBitmap(YutPanel(store: yut, fixedNow: ytlNow, clipsForRender: true), scheme: scheme)
            #expect(yutShot.pixelsWide == Int(DuelLobbyLayout.contentSize.width) * 2 && yutShot.pixelsHigh == Int(DuelLobbyLayout.contentSize.height) * 2)
            MiniGameSnapshots.save(yutShot, name: "mac-yut-\(name).png", sub: sub)
            MiniGameSnapshots.save(try ytlBitmap(YutPanel(store: room, fixedNow: ytlNow, clipsForRender: true), scheme: scheme),
                                   name: "mac-yut-room-\(name).png", sub: sub)
        }
    }

    @Test("두 창은 늘 어둡게 — 시스템 모드를 따르지 않는다(대표 #d_OXH1glyynva3 '게임 창은 어둡게')")
    func windowsStayDark() {
        #expect(CheckTugWindowController.makeWindow().appearance?.name == .darkAqua)
        #expect(CheckYutWindowController.makeWindow().appearance?.name == .darkAqua)
    }

    @Test("글은 코어 한 표 — 방 부제 · 기다린 시간 · 신청 남은 초")
    func wordsComeFromTheSharedTable() throws {
        let room = try ytlYut(room: true)
        let state = try #require(room.shownRoom)
        let joined = (state.members ?? []).filter { $0.state == "joined" }.count
        #expect(YutTugLobbyText.roomSubtitle(isMine: room.isHostOfRoom, hostName: "지우", joined: joined, max: state.seatsMax ?? 2) == "내 방 · 1/2")
        #expect(YutTugLobbyText.yutRoomLine(waitedMs: 125_000) == "1:1 · 2분째 기다림")
        let tug = try ytlTug()
        let invite = try #require(tug.visibleInvites.first)
        let left = Int((((invite.expiresAtMs ?? 0) - tug.estimatedServerNowMs) / 1000).rounded(.up))
        #expect(left == 42)
    }

    @Test("옛 로비의 판돈 줄 · '하는 법' · '내 전적' 카드가 없고 공용 대기창 · 판돈 시트를 쓴다(0.4.7 #d_OXH1glyynva3)")
    func oldCardsAreGone() throws {
        let tugSource = try String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/checkTests/V0407YutTugLobbyMacRenderTests.swift",
                                                                                  with: "Sources/check/TugPanel.swift"), encoding: .utf8)
        let yutSource = try String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/checkTests/V0407YutTugLobbyMacRenderTests.swift",
                                                                                  with: "Sources/check/YutPanel.swift"), encoding: .utf8)
        #expect(!tugSource.contains("TugNoticeText.stakeHeading"))
        #expect(!tugSource.contains("Text(TugNoticeText.howTo)"))
        #expect(!tugSource.contains("Text(\"내 전적\")") && !yutSource.contains("Text(\"내 전적\")"))
        #expect(tugSource.contains("DuelStakeSheet(") && tugSource.contains("DuelLobbyFrame(title: TugNoticeText.title"))
        #expect(yutSource.contains("case .makeRoom:") && yutSource.contains("DuelLobbyFrame(title: YutNoticeText.title"))
    }
}
