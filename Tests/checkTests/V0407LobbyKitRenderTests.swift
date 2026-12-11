import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 공용 부품 그림(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/` 와 나란히 보려고 부품만으로 대기창 한 장 · 판돈 시트 · 규칙 시트 · 내 방을 그린다.
// 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다(창은 띄우지 않는다). 단언은 크기 · 두 칸 폭 · 창 틀 산식.

enum LobbyKitRender {
    static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHECK_LOBBY_RENDER_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("\(name).png"))
    }

    @MainActor
    static func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        try #require(CheckRenderSettle.bitmap(view.environment(\.colorScheme, .dark), scale: 2))
    }

    @MainActor
    static func face(_ name: String, _ character: String? = nil, working: Bool = false) -> DuelLobbyFace {
        DuelLobbyFace(name: name, userID: nil, characterHint: character, isWorking: working)
    }
}

/// 부품만으로 짠 오목 대기창(시안 m-gomoku 와 같은 칸 · 같은 글).
@MainActor
private struct KitDemoLobby: View {
    var sheet: AnyView? = nil
    var notice: DuelLobbyNotice? = nil
    @State var level = 1
    @State var side = 0

    var body: some View {
        DuelLobbyFrame(title: "1:1 오목", onRules: {}, notice: notice, sheet: sheet, scrolls: false, drawsWindowDots: true,
                       noticeStays: true) {
            DuelLobbyHeroBand(art: .gomoku, record: "7승 3패 1무 · 4위", trailing: .ruby(42))
            DuelLobbySectionHeader(title: DuelLobbyText.received)
            DuelLobbyCard {
                DuelLobbyRow(title: "민수", line: .ruby(stake: 5, text: "5 · 이기면 +5 · 48초"),
                             face: { LobbyKitRender.face("민수") }) {
                    HStack(spacing: 6) {
                        DuelLobbyButton(title: DuelLobbyText.decline, kind: .secondary) {}
                        DuelLobbyButton(title: DuelLobbyText.accept, kind: .primary) {}
                    }
                }
            }
            DuelLobbySectionHeader(title: DuelLobbyText.practice)
            DuelLobbyPracticeCard(
                title: "AI와 두기", line: "루비·전적·순위에 남지 않아요",
                levels: [.init(title: "쉬움", detail: "2수 앞까지"), .init(title: "보통", detail: "6수 앞까지"),
                         .init(title: "어려움", detail: "끝까지 계산")],
                level: $level,
                sides: [.init(title: "흑", detail: "먼저 둬요"), .init(title: "백", detail: "나중에 둬요")],
                side: $side,
                face: { DuelLobbySymbolFace(systemImage: "cpu") },
                onStart: {}
            )
        } right: {
            DuelLobbySectionHeader(title: DuelLobbyText.waitingRooms,
                                   trailing: .action(title: DuelLobbyText.createRoom, action: {}), isFirst: true)
            DuelLobbyCard {
                DuelLobbyRow(title: "달토끼", line: .plain("판돈 없이 · 2분째 기다림"), face: { LobbyKitRender.face("달토끼", "ghost") }) {
                    DuelLobbyButton(title: DuelLobbyText.join, kind: .tint) {}
                }
                DuelLobbyRowDivider()
                DuelLobbyRow(title: "민수", line: .ruby(stake: 3, text: "3 · 방금"), face: { LobbyKitRender.face("민수") }) {
                    DuelLobbyButton(title: DuelLobbyText.join, kind: .tint) {}
                }
            }
            DuelLobbySectionHeader(title: DuelLobbyText.opponents, trailing: .caption(DuelLobbyText.count(people: 9)))
            DuelLobbyCard {
                DuelLobbyRow(title: "솜사탕", tag: "서울", line: .working("근무 중"),
                             face: { LobbyKitRender.face("솜사탕", "fox", working: true) }) {
                    DuelLobbyButton(title: "도전", kind: .tint) {}
                }
                DuelLobbyRowDivider()
                DuelLobbyRow(title: "구름빵", line: .plain("근무 안 함"), face: { LobbyKitRender.face("구름빵") }) {
                    DuelLobbyButton(title: "도전", kind: .tint) {}
                }
                DuelLobbyRowDivider()
                DuelLobbyRow(title: "해파리", line: .plain("대국 중 · 달토끼와"), face: { LobbyKitRender.face("해파리", "jellyfish") }) {
                    DuelLobbyButton(title: "대국 중", kind: .tint, isEnabled: false) {}
                }
                DuelLobbyRowDivider()
                DuelLobbyRow(title: "하늘", line: .muted(DuelLobbyText.blockedStatus), dimmed: true, face: { LobbyKitRender.face("하늘") }) {
                    DuelLobbyButton(title: "도전", kind: .tint, isEnabled: false) {}
                }
            }
            DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            DuelLobbySectionHeader(title: DuelLobbyText.liveMatches, trailing: .caption(DuelLobbyText.count(matches: 1)))
            DuelLobbyCard {
                DuelLobbyWatchRow(title: DuelLobbyText.versus("해파리", "달토끼"), line: .ruby(stake: 10, text: "10 · 1분 35초째 · 관전 3"),
                                  faceA: { LobbyKitRender.face("해파리", "jellyfish") }, faceB: { LobbyKitRender.face("달토끼", "fox") },
                                  onWatch: {})
            }
        }
    }
}

@Suite("맥 0.4.7 · 대기창 공용 부품", .serialized)
@MainActor
struct V0407LobbyKitRenderTests {
    @Test("대기창 한 장은 820×600 이고 칸 하나는 383(폰 화면 폭)")
    func lobbySizeAndColumns() throws {
        #expect(DuelLobbyLayout.contentSize == CGSize(width: 820, height: 600))
        #expect(DuelLobbyLayout.columnWidth == 383)
        #expect(DuelLobbyLayout.rowTextInset == 68)
        let rep = try LobbyKitRender.bitmap(KitDemoLobby())
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "kit-lobby")
    }

    @Test("판돈 시트 · 규칙 시트 · 알림 · 내 방 그림")
    func sheetsAndRoom() throws {
        var selection: Int? = 5
        let stake = DuelStakeSheet(
            title: DuelLobbyText.challengeTitle("솜사탕"),
            options: [.init(stake: 0), .init(stake: 3), .init(stake: 5), .init(stake: 10)],
            selection: Binding(get: { selection }, set: { selection = $0 }),
            help: "수락하는 순간 두 사람 모두 걸고, 이기면 판돈만큼 더 받아요",
            confirmTitle: { s in (s ?? 0) > 0 ? "\(s!) 걸고 도전하기" : "판돈 없이 도전하기" },
            scrolls: false, onCancel: {}, onConfirm: { _ in }
        )
        try LobbyKitRender.save(try LobbyKitRender.bitmap(KitDemoLobby(sheet: AnyView(stake))), "kit-stake")
        let rules = DuelRulesSheet(title: "이기는 법", scrolls: false, content: {
            DuelRulesParagraph(text: "같은 길을 동시에 출발해요. 1,000 m에 먼저 닿거나, 3분이 지났을 때 더 멀리 간 사람이 이겨요. 상대 차는 반투명 유령으로 보여요.")
            DuelRulesKeyLine(keys: "→ · D", meaning: "가속")
            DuelRulesKeyLine(keys: "← · A", meaning: "브레이크")
        }, onClose: {})
        try LobbyKitRender.save(try LobbyKitRender.bitmap(KitDemoLobby(sheet: AnyView(rules))), "kit-rules")
        let warn = DuelLobbyNotice.warning("소마 그룹 사람끼리는 할 수 없는 게임이에요")
        try LobbyKitRender.save(try LobbyKitRender.bitmap(KitDemoLobby(notice: warn)), "kit-toast")
        let room = DuelLobbyFrame(title: DuelLobbyText.myRoomTitle("아잉 마작"), onRules: {}, scrolls: false, drawsWindowDots: true) {
            DuelLobbySectionHeader(title: DuelLobbyText.roomPeople, trailing: .caption("2/4명 · 남은 4분 12초"), isFirst: true)
            DuelLobbyCard {
                DuelSeatRow(state: .host, name: "지우", isMe: true, line: "방장 · 들어옴", badge: "방장", face: { LobbyKitRender.face("지우", "aing") })
                DuelLobbyRowDivider()
                DuelSeatRow(state: .joined, name: "솜사탕", line: "들어옴", badge: "참가", face: { LobbyKitRender.face("솜사탕", "fox") })
                DuelLobbyRowDivider()
                DuelSeatRow(state: .invited, name: "구름빵", line: "부르는 중 · 답을 기다려요", badge: "초대 중", face: { LobbyKitRender.face("구름빵") })
                DuelLobbyRowDivider()
                DuelSeatRow(state: .empty, name: "빈 자리", line: "부르거나 누가 들어오길 기다려요", face: { EmptyView() })
            }
            DuelRoomStakeCard(stake: 5, detail: "동풍전 · 초대한 사람만", split: "1위 +10 · 2위 본전 · 3·4위 −5")
                .padding(.top, 12)
            DuelLobbyNoteLine(text: "4명이 모여야 시작해요 · 앱을 끈 사람은 시작할 때 빠져요")
            HStack(spacing: 10) {
                DuelLobbyButton(title: DuelLobbyText.leaveRoom, kind: .secondary, height: 44, fillsWidth: true) {}
                DuelLobbyButton(title: DuelLobbyText.startRoom, kind: .primary, height: 44, fillsWidth: true, isEnabled: false) {}
            }
            .padding(.top, 14)
            DuelLobbyTextButton(title: "기다리며 혼자 연습") {}
                .padding(.top, 6)
        } right: {
            DuelLobbySectionHeader(title: DuelLobbyText.invitePeople, trailing: .caption("4명"), isFirst: true)
            DuelLobbyCard {
                DuelLobbyRow(title: "바다", line: .working("근무 중"), face: { LobbyKitRender.face("바다", "shiba", working: true) }) {
                    DuelLobbyButton(title: DuelLobbyText.invite, kind: .tint) {}
                }
                DuelLobbyRowDivider()
                DuelLobbyRow(title: "하늘", line: .muted(DuelLobbyText.blockedStatus), dimmed: true, face: { LobbyKitRender.face("하늘") }) {
                    DuelLobbyButton(title: DuelLobbyText.invite, kind: .tint, isEnabled: false) {}
                }
            }
            DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
        }
        try LobbyKitRender.save(try LobbyKitRender.bitmap(room), "kit-room")
    }

    @Test("대기창 강조색은 한 줄 — 공용 부품은 CheckTheme.accent 를 DuelLobbyTheme.accent 한 곳에서만 읽는다")
    func lobbyAccentIsOneToken() throws {
        // 맥 강조색 결재(#d_JTV8OcqTqBOn — 맥을 파랑 그대로 둘지) 답에 따라 대기창 강조색을 한 줄로 바꿀 수 있어야 한다(총괄 12-12).
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var hits: [String] = []
        for name in ["DuelLobbyKit", "DuelLobbySheets", "DuelLobbyRooms", "DuelWindowStage"] {
            let text = try String(contentsOf: root.appendingPathComponent("Sources/check/\(name).swift"), encoding: .utf8)
            for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                guard !code.hasPrefix("//") else { continue }   // 주석은 세지 않는다
                if code.contains("CheckTheme.accent") { hits.append("\(name):\(index + 1)") }
            }
        }
        let tokenLine = try #require(try Self.accentTokenLine(root))
        #expect(hits == ["DuelLobbyKit:\(tokenLine)"], "대기창 강조색을 읽는 곳: \(hits)")
    }

    private static func accentTokenLine(_ root: URL) throws -> Int? {
        let text = try String(contentsOf: root.appendingPathComponent("Sources/check/DuelLobbyKit.swift"), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false).firstIndex { $0.contains("static var accent: Color {") }.map { $0 + 1 }
    }

    @Test("창 단계가 바뀌면 위 가운데 점을 그대로 두고 화면 안으로 밀어 넣는다")
    func stageFrameKeepsTopCenter() {
        let old = NSRect(x: 100, y: 200, width: 820, height: 600)   // 위 가운데 = (510, 800)
        let grown = DuelWindowChrome.frame(for: CGSize(width: 1240, height: 728), keepingTopCenterOf: old, in: nil)
        #expect(grown.midX == old.midX && grown.maxY == old.maxY)
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let pushed = DuelWindowChrome.frame(for: CGSize(width: 1240, height: 728), keepingTopCenterOf: old, in: visible)
        #expect(pushed.minX >= 0 && pushed.maxX <= 1440 && pushed.minY >= 0 && pushed.maxY <= 875)
        #expect(pushed.maxY == old.maxY, "위 가장자리는 화면 안이면 그대로")
        let back = DuelWindowChrome.frame(for: CGSize(width: 820, height: 600), keepingTopCenterOf: pushed, in: visible)
        #expect(back.midX == pushed.midX && back.maxY == pushed.maxY)
    }
}
