import AppKit
import CoreML
import Foundation
import SwiftUI
import Testing
import Vision
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 d · D2 — 미니게임 창 같이 하기 줄 · 판 중 신청 · 그룹 순위 안내(§4-4-1 `minigame-hub`) ·
// 순위 열(§4-4-8 `decl-01-minigame-rank`) · 탱크 상태 칸(§6 decl-22).
//
// 시안: v3/ux3/mock/other/v2rest/png/hub3-fix-{a,b}_v3b.png · mock/other/sweep/png/decl01-{today,alltime}_v3b.png.
// 화면마다 어두운 · 밝은 두 장을 그린다(`UX3_SHOTS_DIR` 가 있을 때만 PNG 로 쓴다 — 없으면 그리고 단언만). 구성(뺀 글이 없다 · 있어야 할
// 글이 있다)은 이 맥 안의 글자 읽기(Vision · 네트워크 없음)로 잰다.

private enum MHRenderError: Error { case failed }

private let mhNow = Date(timeIntervalSince1970: 1_784_000_000)
private let mhShotsDir: String? = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
private let mhMe = GroupScreensFixture.me

@MainActor
private func mhBoard(count: Int) -> [MiniGameBoardEntry] {
    (0..<count).map { i in
        let isMe = i == 1
        return MiniGameBoardEntry(userID: isMe ? mhMe : "u\(i)", name: isMe ? "나야" : "멤버\(i)",
                                  avatarURL: i == 0 ? CheckMascotAssets.url(for: .neutral) : nil,
                                  bestScore: 990 - i * 37, bestAt: mhNow.addingTimeInterval(Double(i) * 60), plays: i + 1)
    }
}

@MainActor
private func mhAllTime(count: Int) -> [MiniGameAllTimeEntry] {
    (0..<count).map { i in
        let isMe = i == 2
        return MiniGameAllTimeEntry(userID: isMe ? mhMe : "a\(i)", name: isMe ? "나야" : "명예\(i)",
                                    avatarURL: i == 0 ? CheckMascotAssets.url(for: .neutral) : nil,
                                    bestScore: 1000 - i * 41, bestAt: mhNow.addingTimeInterval(Double(i) * 60), day: "2026-10-11")
    }
}

/// 옛 판(범위 단추 없음) 또는 그룹 판 스토어. 그룹 판이면 '아잉 스터디'를 고르고 내 전체 스위치는 꺼져 있다.
@MainActor
private func mhStore(_ host: String, group: Bool, players: Int = 6, function: String = #function) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: group ? GroupScreens2Fixture.boot() : nil, function: function)
    if group {
        groupScreenSeed(store, mine: GroupScreensFixture.mineJSON([GroupScreensFixture.row(GroupScreensFixture.teamA, "아잉 스터디",
                                                                                           role: "member")]))
        store.groupRank.visibility = GroupScreensFixture.decode(RankVisibility.self, GroupScreens2Fixture.rank(tokenGlobal: false))
    }
    store.isMiniGamePanelVisible = true
    store.miniGameKind = .timingBar
    store.miniGameBoard = mhBoard(count: players)
    store.miniGameBoardLoaded = true
    store.miniGameYesterdayWinner = MiniGameWinner(day: "2026-09-07", userID: "u9", name: "어제왕", avatarURL: nil, score: 977, awarded: true)
    return store
}

/// 시안 그림의 받은 신청 · 대결 중(오목 '민수 · 48초' · 체스 '대결 중' · 테트리스 둘째 줄 없음).
private let mhInvites = MiniGameDuelInvites(gomoku: true)
private let mhLines = MiniGameDoorLines([.gomoku: .invite(name: "민수", expiresAt: mhNow.addingTimeInterval(48)), .chess: .live],
                                        fixedNow: mhNow)

@MainActor
private func mhBitmap(_ view: some View, dark: Bool) throws -> NSBitmapImageRep {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light).fixedSize())
    renderer.scale = 2
    var result: NSBitmapImageRep?
    let draw = {
        // 첫 두 장은 셋째 장부터와 다르게 구워질 수 있다(ImageRenderer 첫 두 장) · 셋째 장을 쓴다.
        for _ in 0..<3 {
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation else { continue }
            result = NSBitmapImageRep(data: tiff)
        }
    }
    if let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
    guard let result else { throw MHRenderError.failed }
    return result
}

private func mhSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let dir = mhShotsDir, let data = bitmap.representation(using: .png, properties: [:]) else { return }
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
}

private func mhRead(_ bitmap: NSBitmapImageRep) throws -> String {
    guard let image = bitmap.cgImage else { return "" }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["ko-KR", "en-US"]
    request.usesLanguageCorrection = false
    // 바쁜 맥에서 신경망 엔진 · GPU 경로가 e5rt 오류로 넘어지는 일이 있어 CPU 로 읽는다(글자 읽기 결과는 같다).
    if let cpu = MLComputeDevice.allComputeDevices.first(where: { if case .cpu = $0 { return true } else { return false } }) {
        for stage in (try? request.supportedComputeStageDevices.keys.map { $0 }) ?? [] {
            try? request.setComputeDevice(cpu, for: stage)
        }
    }
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

/// 글자 읽기는 '·' 를 '•' · '-' 로 읽기도 한다 — 빈칸 · 가운뎃점을 걷고 견준다.
private func mhSquash(_ text: String) -> String {
    text.filter { !" ·•・-\n".contains($0) }
}

@MainActor
private func mhWindow(_ store: WorkTimerStore, lines: MiniGameDoorLines = mhLines, invites: MiniGameDuelInvites = mhInvites) -> some View {
    CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true, previewInvites: invites, previewDoorLines: lines)
        .background(CheckTheme.background)
}

@MainActor
@Suite("맥 셋째 판 · 미니게임 창(minigame-hub · decl-01 · decl-22)", .serialized)
struct UX3MiniGameHubRenderTests {
    // MARK: 글 · 술어(순수)

    @Test("글 — 바닥 한 줄 · 정족수 · 말풍선 · 그룹 제목 · 역대 줄 말풍선")
    func copy() {
        #expect(CheckMiniGameWindowView.prizeCaption == "자정에 1·2·3등 루비")
        #expect(CheckMiniGameWindowView.globalPrizeCaption == "자정에 전체 순위 1·2·3등 루비")
        #expect(CheckMiniGameWindowView.quorumCaption(players: 4) == "5명부터 상금 · 지금 4명")
        #expect(CheckMiniGameWindowView.prizeHelp(players: 6) == "1·2·3등 루비 20·10·5 · 오늘 6명 참여")
        #expect(CheckMiniGameWindowView.prizeHelp(players: nil) == "1·2·3등 루비 20·10·5")
        #expect(CheckMiniGameWindowView.groupBoardTitle("아잉 스터디", scope: .today) == "아잉 스터디 · 오늘")
        #expect(CheckMiniGameWindowView.groupBoardTitle("아잉 스터디", scope: .allTime) == "아잉 스터디 · 역대")
        #expect(CheckMiniGameWindowView.firstDayHelp("2026-10-11") == "10월 11일에 처음 낸 점수예요")
        #expect(CheckMiniGameWindowView.firstDayHelp("2026-1-1") != nil)
        #expect(CheckMiniGameWindowView.firstDayHelp(nil) == nil)
        #expect(CheckMiniGameWindowView.firstDayHelp("어제") == nil)
        #expect(MiniGameHubText.inviteName("  ") == "상대")
        #expect(MiniGameHubText.remaining(47.2) == "48초")
        #expect(MiniGameHubText.lockHelp == "판 중엔 잠겨요 · 멈추면 열려요")
    }

    @Test("판 중 자물쇠는 그룹 게임 잠그기 자물쇠와 모양이 다르다")
    func lockShapeDiffersFromGameLock() {
        #expect(MiniGameDoorsLockMark.symbol != GroupLockIcon.symbol)
        #expect(MiniGameDoorsLockMark.symbol == "lock")
    }

    @Test("둘째 줄 — 받은 신청이 대결 중보다 앞선다 · 점이 선 문에만 신청 줄")
    func doorLinesFromStore() {
        let store = mhStore("ux3-hub-lines", group: false)
        defer { groupScreenStopLoops(store) }
        let none = MiniGameDoorLines(store: store, invites: MiniGameDuelInvites())
        #expect(none.lines.isEmpty, "신청 · 판이 없으면 둘째 줄이 없다")
        let dotOnly = MiniGameDoorLines(store: store, invites: MiniGameDuelInvites(tetris: true))
        #expect(dotOnly[.tetris] == .invite(name: "상대", expiresAt: nil), "점이 섰는데 줄이 없다")
        #expect(dotOnly[.gomoku] == nil)
    }

    // MARK: 렌더

    @Test("렌더 — 시작 화면(그룹 순위): 오목 '민수 · 48초' · 체스 '대결 중' · 그룹 제목 · 전체 순위 상금 한 줄 + [켜기]")
    func hubStartGroup() throws {
        let store = mhStore("ux3-hub-start", group: true)
        defer { groupScreenStopLoops(store) }
        #expect(store.showsRankScopePicker, "그룹 판이 아니다")
        for dark in [true, false] {
            let bitmap = try mhBitmap(mhWindow(store), dark: dark)
            mhSave(bitmap, "minigame-hub-start-\(dark ? "dark" : "light").png")
            #expect(bitmap.pixelsWide == Int(MiniGameWindowLayout.contentSize.width) * 2)
            #expect(bitmap.pixelsHigh == Int(MiniGameWindowLayout.contentSize.height) * 2)
            let text = mhSquash(try mhRead(bitmap))
            for word in ["민수48초", "대결중", "아잉스터디오늘", "자정에전체순위", "전체순위공개를켜야받아요", "켜기", "최고953점"] {
                #expect(text.contains(word), "\(dark ? "어두운" : "밝은") 시작 화면에 '\(word)' 가 없다 — 읽은 글: \(text)")
            }
            for gone in ["받음", "지급조건", "오늘2위", "6명참여", "보낸신청", "내방", "내차례"] {
                #expect(!text.contains(gone), "\(dark ? "어두운" : "밝은") 시작 화면에 뺀 글 '\(gone)' 이 남았다")
            }
        }
    }

    @Test("렌더 — 혼자 판이 도는 동안(사이드바만): 제목 옆 자물쇠 · 신청 온 오목 줄만 밝게")
    func hubPlayingSidebar() throws {
        func sidebar(playing: Bool) -> some View {
            MiniGameSidebar(
                selected: .flappy, isPlaying: playing, isFrozen: false, invites: mhInvites,
                onSelect: { _ in }, onGomoku: {}, onChess: {}, onTetrisDuel: {}, onRummy: {}, onReversi: {}, onMahjong: {},
                onCrossyDuel: {}, onAlkkagi: {}, clipsOverflowInsteadOfScroll: true, doorLines: mhLines
            )
            .frame(width: MiniGameWindowLayout.sidebarWidth, height: MiniGameWindowLayout.contentSize.height)
            .background(CheckTheme.background)
        }
        for dark in [true, false] {
            let playing = try mhBitmap(sidebar(playing: true), dark: dark)
            mhSave(playing, "minigame-hub-playing-\(dark ? "dark" : "light").png")
            let idle = try mhBitmap(sidebar(playing: false), dark: dark)
            let text = mhSquash(try mhRead(playing))
            for word in ["같이하기", "민수48초", "대결중"] {
                #expect(text.contains(word), "판 중 사이드바에 '\(word)' 가 없다 — 읽은 글: \(text)")
            }
            #expect(!text.contains("판중엔잠겨요"), "까닭 글이 말풍선 밖에 있다")
            // 오목 줄(신청 옴)은 판 중에도 그대로 밝고, 체스 줄은 흐려진다 — 쉴 때 그림과 견준다.
            let rowTop = MiniGameWindowLayout.contentPadding + MiniGameWindowLayout.sidebarSoloGroupHeight
                + MiniGameWindowLayout.sidebarGroupSpacing + MiniGameWindowLayout.sidebarGroupTitleHeight
                + MiniGameWindowLayout.sidebarGroupTitleSpacing
            let gomokuRow = CGRect(x: 12, y: rowTop, width: 140, height: MiniGameWindowLayout.sidebarRowHeight)
            let chessRow = gomokuRow.offsetBy(dx: 0, dy: MiniGameWindowLayout.sidebarRowHeight + MiniGameWindowLayout.sidebarRowSpacing)
            #expect(mhInk(playing, gomokuRow) > mhInk(idle, gomokuRow) * 0.9, "신청 온 오목 줄이 판 중에 흐려졌다")
            #expect(mhInk(playing, chessRow) < mhInk(idle, chessRow) * 0.8, "신청 없는 체스 줄이 판 중에 안 흐려졌다")
        }
    }

    @Test("렌더 — 순위 열 ① 오늘(그룹 없음 · 6명): 머리는 제목과 [오늘|역대]만 · 빈 자리 줄 없음 · 바닥 한 줄 · 판 아래 '최고'만")
    func rankToday() throws {
        let store = mhStore("ux3-rank-today", group: false)
        defer { groupScreenStopLoops(store) }
        #expect(!store.showsRankScopePicker)
        for dark in [true, false] {
            let bitmap = try mhBitmap(mhWindow(store, lines: MiniGameDoorLines(), invites: MiniGameDuelInvites()), dark: dark)
            mhSave(bitmap, "decl-01-minigame-rank-today-\(dark ? "dark" : "light").png")
            let text = mhSquash(try mhRead(bitmap))
            for word in ["오늘순위", "역대", "어제1등", "자정에123등루비", "최고953점"] {
                #expect(text.contains(word), "오늘 순위에 '\(word)' 가 없다 — 읽은 글: \(text)")
            }
            for gone in ["6명", "받음", "루비2010", "지급조건", "오늘2위"] {
                #expect(!text.contains(gone), "오늘 순위에 뺀 글 '\(gone)' 이 남았다")
            }
        }
    }

    @Test("렌더 — 순위 열 오늘(4명): 바닥이 '5명부터 상금 · 지금 4명' 한 줄")
    func rankTodayUnderQuorum() throws {
        let store = mhStore("ux3-rank-quorum", group: false, players: 4)
        defer { groupScreenStopLoops(store) }
        let bitmap = try mhBitmap(mhWindow(store, lines: MiniGameDoorLines(), invites: MiniGameDuelInvites()), dark: true)
        let text = mhSquash(try mhRead(bitmap))
        #expect(text.contains("5명부터상금지금4명"), "정족수 줄이 없다 — 읽은 글: \(text)")
        #expect(!text.contains("자정에123등루비"))
    }

    @Test("렌더 — 순위 열 ② 역대: 날짜 칸 · 바닥 풀이 두 줄이 없다")
    func rankAllTime() throws {
        let store = mhStore("ux3-rank-alltime", group: false)
        defer { groupScreenStopLoops(store) }
        store.miniGameBoardScope = .allTime
        store.miniGameAllTimeBoard = mhAllTime(count: 7)
        store.miniGameAllTimeLoaded = true
        for dark in [true, false] {
            let bitmap = try mhBitmap(mhWindow(store, lines: MiniGameDoorLines(), invites: MiniGameDuelInvites()), dark: dark)
            mhSave(bitmap, "decl-01-minigame-rank-alltime-\(dark ? "dark" : "light").png")
            let text = mhSquash(try mhRead(bitmap))
            for word in ["역대순위", "명예6", "최고953점"] {
                #expect(text.contains(word), "역대 순위에 '\(word)' 가 없다 — 읽은 글: \(text)")
            }
            for gone in ["10/11", "사람마다", "날짜는", "자정에"] {
                #expect(!text.contains(mhSquash(gone)), "역대 순위에 뺀 글 '\(gone)' 이 남았다")
            }
        }
    }

    @Test("소스 계약 — 창 몸은 시계를 읽지 않는다 · 같이 하기는 통째로 막지 않는다")
    func sourceContract() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/check/MiniGamePanel.swift")
        let panel = try String(contentsOf: url, encoding: .utf8)
        #expect(!panel.contains("Date()"), "창 콘텐츠가 시계를 읽는다")
        #expect(panel.contains(".environment(\\.miniGameDoorsLocked, !doorsOpen)"))
        #expect(!panel.contains(".disabled(!doorsOpen)"), "판 중 같이 하기가 다시 통째로 막혔다")
        #expect(!panel.contains("MiniGameRankPlaceholderRow"), "빈 자리 줄이 돌아왔다")
        #expect(!panel.contains("awardedChip"), "'루비 +20 받음' 칩이 돌아왔다")
    }
}

/// 사각형 안 '잉크'(바탕보다 밝은 정도의 합) — 흐린 줄은 줄어든다.
private func mhInk(_ bitmap: NSBitmapImageRep, _ rect: CGRect) -> Double {
    let scale = CGFloat(bitmap.pixelsWide) / MiniGameWindowLayout.sidebarWidth
    var total = 0.0
    var count = 0.0
    let x0 = Int(rect.minX * scale), x1 = min(bitmap.pixelsWide, Int(rect.maxX * scale))
    let y0 = Int(rect.minY * scale), y1 = min(bitmap.pixelsHigh, Int(rect.maxY * scale))
    guard x0 < x1, y0 < y1 else { return 0 }
    let base = bitmap.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB)
    let baseLum = base.map { Double($0.redComponent + $0.greenComponent + $0.blueComponent) } ?? 0
    for y in stride(from: y0, to: y1, by: 2) {
        for x in stride(from: x0, to: x1, by: 2) {
            guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            total += abs(Double(c.redComponent + c.greenComponent + c.blueComponent) - baseLum)
            count += 1
        }
    }
    return count == 0 ? 0 : total / count
}
