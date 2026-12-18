#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

// 게임 고르기(새 디자인 1단계) — 정본: .claude/mobile-design-1207/spec/GAMES-HUB.md §1 · COMPONENTS C01 · C02 · C11 · C21.
// 머리(제목 + 루비 알약) → 진행 중 내 대결 띠(있을 때만) → 무리 셋(혼자 · 1:1 대결 · 여럿이) 머리 + 옆으로 넘기는 한 줄. 무리 머리를 누르면 격자.
// 칸 목록 · 판단은 `GamesStore.hubTiles`(GamesHubTiles.swift — 맥 스위트가 잰다). 안드로이드 `PhoneGamesHub.kt` 와 같은 구성.

/// 게임 탭 첫 화면 본문(`GamesTab` 의 경로 뿌리).
struct GamesHubScreen: View {
    let store: GamesStore

    @Environment(\.dynamicTypeSize) private var typeSize
    /// 줄이 놓인 바깥 폭(GAMES-HUB §1-2 W — ScrollView 를 한 번 재서 넘긴다).
    @State private var width: CGFloat = 390
    @State private var toast = GamesHubToastState()

    var body: some View {
        let router = store.context.router
        let tiles = store.hubTiles
        let large = typeSize.isAccessibilitySize
        let tileWidth = CGFloat(GamesHubLayout.shelfTileWidth(screenWidth: Int(width), largeText: large))
        let minutesLeft = GamesHubClock.prizeMinutesLeft(store.context.clock.now())
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(GamesText.tabTitle) {
                    RubyHeaderPill(balance: store.rubyBalance, hint: GamesText.rubyPillHint) { router.open(.shop) }
                }
                if let live = store.hubLiveTile(tiles) {
                    GamesHubLiveBand(tile: live) { router.push(live.destination, on: .games) }
                        .padding(.horizontal, CGFloat(GamesHubLayout.sideMargin))
                        .padding(.top, 2)
                }
                ForEach(GamesHubGroup.allCases, id: \.self) { group in
                    let row = GamesHubTileState.ordered(tiles.filter { $0.entry.group == group }, state: \.state)
                    if !row.isEmpty {
                        GamesHubGroupHeader(group: group, count: row.count, minutesLeft: minutesLeft, boardsFailed: store.hubBoardsFailed) {
                            router.push(GamesDestination.group(group), on: .games)
                        }
                        .padding(.top, 20)
                        GamesHubShelf(group: group, tiles: row, tileWidth: tileWidth, outerWidth: width, large: large,
                                      onOpen: { router.push($0.destination, on: .games) }, onRefused: toast.show)
                            .padding(.top, 12)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .bottom) { GamesHubToastHost(state: toast) }
        // 〔B9〕 칸 그림 서버 받기 — 실행에 한 번(데모 · 시험은 안 함). 없으면 앱 안 그림 그대로.
        .task { GamesHubRemoteArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo) }
        #if DEBUG
        .task {
            // 데모 스크린샷 전용(`-AingCheckDemoHubBand chess`): 게임 고르기 위에서 체스 데모 판(내 차례)을 들어 띠(B8)를 그린다. 출시 빌드엔 없다.
            guard store.context.isDemo, let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-AingCheckDemoHubBand"),
                  ProcessInfo.processInfo.arguments.indices.contains(index + 1),
                  ProcessInfo.processInfo.arguments[index + 1] == "chess" else { return }
            store.chess.openWindow(focusMatchID: "demo-chess-my-turn")
            // 판이 들어오면 앱이 체스 화면을 연다(진행 중인 판 이어 열기) — 사람이 [뒤로]를 누른 것처럼 게임 고르기로 돌아온다.
            try? await Task.sleep(for: .seconds(2))
            store.context.router.popToRoot(.games)
        }
        .task {
            // 데모 스크린샷 전용(`-AingCheckDemoHubGroup solo|duel|multi`): 무리 머리를 누른 것처럼 무리 격자를 한 번 연다 —
            // 〔12-12 내림〕 내린 게임을 뺀 격자(혼자 넷 · 1:1 여섯)에 빈 자리가 없는지 · 〔게임 스위치〕 줄 끝에 있어 첫 화면에 안 보이는
            // 칸이 스위치로 숨는지 두 모드로 찍는 자리. 실행에 한 번만(돌아와도 다시 열지 않는다). 출시 빌드엔 없다.
            guard store.context.isDemo, !GamesHubDemoOnce.groupOpened,
                  let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-AingCheckDemoHubGroup"),
                  ProcessInfo.processInfo.arguments.indices.contains(index + 1),
                  let group = GamesHubGroup(rawValue: ProcessInfo.processInfo.arguments[index + 1]) else { return }
            GamesHubDemoOnce.groupOpened = true
            router.push(GamesDestination.group(group), on: .games)
        }
        #endif
    }
}

#if DEBUG
/// 데모 무리 화면을 실행에 한 번만 연다(`-AingCheckDemoHubGroup`).
@MainActor
enum GamesHubDemoOnce {
    static var groupOpened = false
}
#endif

/// 무리 전체 화면(무리 머리를 누름 — §1-8): 시스템 내비(뒤로 + 무리 이름) · '혼자'만 상금 한 줄 · 3열(큰 글자 2열) 격자.
struct GamesHubGroupScreen: View {
    let store: GamesStore
    let group: GamesHubGroup

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 390
    @State private var toast = GamesHubToastState()

    var body: some View {
        let router = store.context.router
        let tiles = GamesHubTileState.ordered(store.hubTiles.filter { $0.entry.group == group }, state: \.state)
        let large = typeSize.isAccessibilitySize
        let cell = CGFloat(GamesHubLayout.gridTileWidth(screenWidth: Int(width), largeText: large))
        let columns = Array(repeating: GridItem(.fixed(cell), spacing: CGFloat(GamesHubLayout.tileSpacing), alignment: .top),
                            count: GamesHubLayout.gridColumns(largeText: large))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if group == .solo {
                    GamesHubPrizeLine(minutesLeft: GamesHubClock.prizeMinutesLeft(store.context.clock.now()), boardsFailed: store.hubBoardsFailed)
                        .padding(.horizontal, CGFloat(GamesHubLayout.titleMargin))
                        .padding(.bottom, 12)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: CGFloat(GamesHubLayout.gridRowSpacing)) {
                    ForEach(tiles) { tile in
                        GamesHubTile(tile: tile, width: cell, large: large,
                                     onOpen: { router.push(tile.destination, on: .games) }, onRefused: toast.show)
                    }
                }
                .padding(.horizontal, CGFloat(GamesHubLayout.sideMargin))
                .padding(.top, 4)
                .accessibilityIdentifier(GamesHubTags.grid)
            }
            .padding(.bottom, 24)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .opaqueNavigationEdge()
        .overlay(alignment: .bottom) { GamesHubToastHost(state: toast) }
        .task { GamesHubRemoteArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo) }
    }
}

// MARK: 무리 머리 · 상금 · 줄

/// 무리 머리(§1-1 #3): 이름 `type17` 700 · 개수 `type15` `label3Text` · 꺾쇠 14. 보이는 높이 24, 누름 영역 44. '혼자'는 오른쪽에 상금.
private struct GamesHubGroupHeader: View {
    let group: GamesHubGroup
    let count: Int
    let minutesLeft: Int
    let boardsFailed: Bool
    let action: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                headerButton
                Spacer(minLength: 0)
                if group == .solo { GamesHubPrizeLine(minutesLeft: minutesLeft, boardsFailed: boardsFailed) }
            }
            VStack(alignment: .leading, spacing: 4) {
                headerButton
                if group == .solo { GamesHubPrizeLine(minutesLeft: minutesLeft, boardsFailed: boardsFailed) }
            }
        }
        .padding(.horizontal, CGFloat(GamesHubLayout.titleMargin))
    }

    private var headerButton: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(group.title)
                    .font(MobileTheme.type17Bold)
                    .foregroundStyle(MobileTheme.label)
                Text("\(count)")
                    .font(MobileTheme.type15)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label3Text)
                    .padding(.leading, 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MobileTheme.label3)
                    .padding(.leading, 4)
            }
            .lineLimit(1)
            .frame(minHeight: 24)
            // 겉 자리는 24 그대로, 누름만 44(GAMES-HUB §1-1 #3).
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .padding(.vertical, -10)
        }
        .buttonStyle(PressedOpacityStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GamesHubText.groupSpoken(group, count: count))
        .accessibilityHint(GamesHubText.groupHint(group))
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityIdentifier(GamesHubTags.group(group))
    }
}

/// 상금(§1-1 #3a): 트로피 14 `accent` · "상금" · 루비 15 · "20·10·5" · "·" · "N시간 남음". 따로 한 칸으로 읽는다.
/// 오늘 순위표를 불러오지 못했으면 그 자리에 "기록을 불러오지 못했어요"(§3-2 — 당겨서 다시).
private struct GamesHubPrizeLine: View {
    let minutesLeft: Int
    let boardsFailed: Bool

    var body: some View {
        if boardsFailed {
            Text(GamesText.recordLoadFailed)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label3Text)
                .lineLimit(1)
                .accessibilityIdentifier(GamesHubTags.prize)
        } else {
            prize
        }
    }

    private var prize: some View {
        HStack(spacing: 0) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 14))
                .foregroundStyle(MobileTheme.accent)
            Text(GamesHubClock.prizeLabel)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label2)
                .padding(.leading, 4)
            RubyIcon(size: 15, scalesWithText: false)
                .padding(.leading, 3)
            Text(GamesHubClock.prizes)
                .font(MobileTheme.type13Strong)
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label)
            Text(" · ")
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label3Text)
            Text(GamesHubText.prizeRemaining(minutes: minutesLeft))
                .font(MobileTheme.type13)
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GamesHubClock.prizeSpoken(minutesLeft: minutesLeft))
        .accessibilityIdentifier(GamesHubTags.prize)
    }
}

/// 옆으로 넘기는 한 줄(§1-4): 화면 끝에서 끝 · 양끝 16 · 칸 사이 12 · 손 뗀 뒤 칸 왼쪽 끝이 16 에 선다. 다 들어가면 넘기지 않는다.
private struct GamesHubShelf: View {
    let group: GamesHubGroup
    let tiles: [PhoneHubTile]
    let tileWidth: CGFloat
    let outerWidth: CGFloat
    let large: Bool
    let onOpen: (PhoneHubTile) -> Void
    let onRefused: (String) -> Void

    var body: some View {
        let spacing = CGFloat(GamesHubLayout.tileSpacing)
        let side = CGFloat(GamesHubLayout.sideMargin)
        let count = CGFloat(tiles.count)
        let fits = side * 2 + tileWidth * count + spacing * max(count - 1, 0) <= outerWidth
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: spacing) {
                ForEach(tiles) { tile in
                    GamesHubTile(tile: tile, width: tileWidth, large: large, onOpen: { onOpen(tile) }, onRefused: onRefused)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, side, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollIndicators(.hidden)
        .scrollDisabled(fits)
        .accessibilityIdentifier(GamesHubTags.shelf(group))
    }
}

// MARK: 칸

/// C01 게임 칸: 정사각 그림(반지름 22 · 테 + 위 빛) + 이름 한 줄(큰 글자 두 줄) + 딱지 하나 · '1:1' 딱지.
/// 눌림 0.96배(공통 눌림의 유일한 예외 — '동작 줄이기'면 불투명도 .75). 막힌 칸은 흐림 .45 + 누르면 토스트.
struct GamesHubTile: View {
    let tile: PhoneHubTile
    let width: CGFloat
    let large: Bool
    let onOpen: () -> Void
    let onRefused: (String) -> Void

    var body: some View {
        let state = tile.state
        let refusal = tile.refusal
        let dim = state.dimmed ? 0.45 : 1
        Button {
            if let refusal { onRefused(refusal) } else { onOpen() }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                GamesHubTileArt(entry: tile.entry, side: width, radius: CGFloat(GamesHubLayout.tileRadius))
                    .opacity(dim)
                    .overlay(alignment: .topTrailing) {
                        if tile.entry.variantBadge {
                            GamesHubDuelBadge().padding(CGFloat(GamesHubLayout.badgeInset))
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let badge = state.badge, let text = tile.badgeShort {
                            GamesHubBadgeChip(badge: badge, text: text)
                                .frame(maxWidth: max(width - CGFloat(GamesHubLayout.badgeInset) * 2, 0), alignment: .leading)
                                .padding(CGFloat(GamesHubLayout.badgeInset))
                        }
                    }
                Text(tile.entry.tileName)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(large ? 2 : 1, reservesSpace: large)
                    .truncationMode(.tail)
                    .padding(.horizontal, 4)
                    .padding(.top, CGFloat(GamesHubLayout.nameGap))
                    .opacity(dim)
            }
            .frame(width: width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GamesHubTilePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.spoken)
        .accessibilityHint(refusal ?? GamesHubText.tileHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(GamesHubTags.tile(tile.entry.id))
    }
}

/// 칸 눌림: 0.96배 · 120ms. 불투명도는 이징으로 깎지 않는다(동작 줄이기의 .75 는 바로).
private struct GamesHubTilePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .opacity(reduceMotion && configuration.isPressed ? 0.75 : 1)
    }
}

/// 칸 그림(〔B9〕 차례): 받은 그림(`GamesHubRemoteArt` — 서버 `game-art/hub/`) → 앱 안 `hub-<artKey>.webp` → `backdrop` 단색.
/// 받은 그림은 앱 안 그림 위로 150ms 겹쳐 바뀐다(동작 줄이기면 바로). 1:1 판은 좌우 뒤집기. 테 1 `stroke` + 위 빛(`aingEdge`).
struct GamesHubTileArt: View {
    let entry: GamesHubEntry
    let side: CGFloat
    let radius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let remote = GamesHubRemoteArt.shared.image(entry.artKey)
        ZStack {
            Rectangle().fill(GamesHubTileArt.color(entry.backdrop))
            if let image = MobileArt.hubTile(entry.artKey) {
                art(Image(uiImage: image))
            }
            if let remote {
                art(Image(decorative: remote, scale: 1))
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.15), value: remote != nil)
        .frame(width: side, height: side)
        .clipShape(shape)
        .aingEdge(shape)
        .accessibilityHidden(true)
    }

    private func art(_ image: Image) -> some View {
        image
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .scaleEffect(x: entry.variantBadge ? -1 : 1, y: 1)
    }

    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

/// '1:1' 딱지: 오른쪽 위 · 높이 22 · 안쪽 8 · 11/700 흰 · `glassChip` 캡슐 + 흰 14% 테.
private struct GamesHubDuelBadge: View {
    var body: some View {
        Text(GamesHubText.duelBadge)
            .font(MobileTheme.type11)
            .tracking(0.22)
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(Capsule().fill(MobileTheme.glassChip))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: MobileTheme.hairline))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }
}

/// 상태 딱지(§1-3): 왼쪽 아래 · 최소 24 · 12/600 흰 · 할 일은 라벤더 글 + 점 6 · 여럿이 인원은 사람 기호(13). 〔GGL v2〕 그룹 잠김 딱지는 없앴다.
private struct GamesHubBadgeChip: View {
    let badge: GamesHubBadge
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            if badge.isTodo {
                Circle().fill(MobileTheme.accentOnGlass).frame(width: 6, height: 6)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(text)
                .font(MobileTheme.type12)
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(badge.isTodo ? MobileTheme.accentOnGlass : Color.white)
        .padding(.horizontal, 8)
        .frame(minHeight: 24)
        .background(Capsule().fill(MobileTheme.glassChip))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: MobileTheme.hairline))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    private var symbol: String? {
        switch badge {
        case .players: "person.fill"
        default: nil
        }
    }
}

// MARK: 띠 · 토스트

/// 진행 중 내 대결 띠(§1-9 · C21). 〔B8〕 상대를 알면 상대 얼굴 32(사진 우선 — 얼굴 규칙 #d_ZyQZSTg31DEm) + 칸 이름 + "{상대}과/와 대결 중"
/// · 내 차례면 끝에 점 + '내 차례'(accent). 상대를 모르면(판을 아직 안 들었음) · 여럿이는 그 게임 그림 32 + "대결 중"/"방에 있어요". 누르면 그 판.
private struct GamesHubLiveBand: View {
    let tile: PhoneHubTile
    let action: () -> Void

    var body: some View {
        let myTurn = tile.bandMyTurn
        InfoBand(tile.entry.tileName, detail: tile.bandDetail, trailingText: myTurn ? GamesHubText.myTurn : nil, trailingDot: myTurn, action: action) {
            if let rival = tile.bandRival {
                // 이름은 띠 읽는 말에 이미 있다 — 얼굴은 읽지 않는다.
                PersonAvatar(name: rival.name, url: rival.avatarURL.flatMap { URL(string: $0) }, userID: rival.userID, size: 32,
                             scalesWithText: false, characterHint: rival.characterID)
                    .accessibilityHidden(true)
            } else {
                GamesHubTileArt(entry: tile.entry, side: 32, radius: MobileTheme.radiusThumb)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.bandSpoken)
        .accessibilityHint(GamesHubText.bandHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(GamesHubTags.band)
    }
}

/// 막힌 칸을 눌렀을 때 2.5초 토스트(잠김 까닭 · 다른 판 두 줄). 같은 글을 다시 눌러도 시계를 새로 잰다(`serial`).
@MainActor
@Observable
final class GamesHubToastState {
    private(set) var text: String?
    private(set) var serial = 0

    func show(_ text: String) {
        self.text = text
        serial += 1
    }

    func clear(_ serial: Int) {
        guard serial == self.serial else { return }
        text = nil
    }
}

private struct GamesHubToastHost: View {
    let state: GamesHubToastState

    var body: some View {
        if let text = state.text {
            AingToast(text)
                .padding(.horizontal, CGFloat(GamesHubLayout.sideMargin))
                .padding(.bottom, 12)
                .accessibilityIdentifier(GamesHubTags.toast)
                .task(id: state.serial) {
                    let serial = state.serial
                    try? await Task.sleep(for: .milliseconds(2_500))
                    state.clear(serial)
                }
        }
    }
}
#endif
