import Observation
import SwiftUI
import CheckCore

// 맥 셋째 판 — 팝오버 맨 위 띠(인계 §4-3-2 `top-banners` · §4-4-10 `decl-03` · §6 `decl-07`).
// 대표 12-12 원문 "전체적으로 지저분하게 너무 많은 정보 다 표시할려고 하는 경향이 있어" · 결재 #d_UMZl7FceLmbN.
//
// 이 파일이 지키는 것:
//  ① 받은 1:1 신청 띠 열두 개는 **한 부품**(`DuelInviteBannerCard`)이다 — 둘째 줄은 '판돈 💎 5' 하나(판돈 없는 판은 둘째 줄이 통째로
//     빠진다), 남은 시간은 '48초' 한 꼴, 셋째 단추는 모두 [보기]. 게임마다 붙던 '1분 안에 응답하세요' · '수락하면 대결 창이 열려요' ·
//     '1:1 · 판돈 없이' · '이기면 +N' 은 없다(이기면 받는 것은 판돈 시트 도움 줄 한 곳 — decl-07).
//  ② 띠는 지금처럼 한 번에 하나다. 신청이 둘 이상이면 먼저 선 신청 끝에 '외 N건'(차례는 남은 시간이 짧은 것 먼저 — `TopBannerOrder`).
//  ③ 판 계속 · 방 열어 둠 · 마작 자리 비움 띠는 한 줄(`TopLineBanner`). 설명은 띠에 마우스를 올리면 나온다.
//  ④ 새 버전 띠는 버전마다 처음 한 번만 펼치고 그다음은 접힌 한 줄(`UpdateBannerMemory` — 띠와 높이 예산이 같은 술어를 본다).
//  색은 `CheckTheme` 그대로(새 색 없음). 이 뷰들은 시계를 읽지 않는다 — 남은 초는 잎(`DuelInviteCountdownPill`)만 읽는다.

/// 맨 위 띠 글(한 곳).
enum TopBannerText {
    /// 받은 신청 띠의 셋째 단추 — 열두 게임 모두 같은 이름(decl-03 #4 — 예전 [열기]도 같은 일을 했다).
    static let view = "보기"
    static let stakeHead = "판돈"
    static func more(_ count: Int) -> String { "외 \(count)건" }
    /// 남은 시간 알약 — '48초' 한 꼴(1분이 넘으면 '9분 12초').
    static func countdown(_ seconds: Double) -> String {
        DuelLobbyText.remaining(seconds: Int(max(0, seconds).rounded(.up)))
    }

    // 판 계속 · 방 열어 둠(한 줄 띠)
    static let comeBack = "돌아가기"
    static let roomView = "방 보기"
    static let roomClose = "닫기"
    /// '민수님과 오목 대결 중'.
    static func ongoingTitle(name: String, game: String) -> String { "\(name)님과 \(game) 대결 중" }
    /// '오목 방 열어 둠'(판돈은 띠가 💎 그림과 함께 붙인다).
    static func roomTitle(game: String) -> String { "\(game) 방 열어 둠" }
    /// 방 띠 말풍선 — '12분째 · 누가 들어오면 바로 시작해요'(둘째 판의 띠 둘째 줄을 마우스 올리면 나오게 옮겼다).
    static func roomHelp(waitedSeconds: Int) -> String {
        let head = waitedSeconds < 60 ? "방금 열었어요" : "\(waitedSeconds / 60)분째"
        return "\(head) · 누가 들어오면 바로 시작해요"
    }
    /// 띠에 쓰는 게임 이름 — '1:1 길건너' 의 '1:1 ' 머리는 뗀다(띠 글이 이미 '대결 중' · '방'이라 같은 말을 두 번 하지 않는다).
    static func shortGameName(_ title: String) -> String {
        title.hasPrefix("1:1 ") ? String(title.dropFirst(4)) : title
    }
    static let someone = "상대"

    // 새 버전(접힌 한 줄)
    static let updateCollapsed = "새 버전이 나왔어요"
    static let updateNow = "지금 업데이트"
    static let updateDisclose = "버전과 바뀐 것 보기"
    static let updateFold = "접기"
}

// MARK: - 차례

/// 받은 신청 띠의 차례(순수). 남은 시간이 짧은 것(끝나는 시각이 이른 것)이 먼저 선다. 끝나는 시각을 모르는 신청은 아는 것 뒤 ·
/// 같으면 게임 차례(호출부가 넘긴 차례)를 지킨다. 시계를 읽지 않는다 — 끝나는 시각끼리만 견준다(팝오버 매초 무효화 금지).
enum TopBannerOrder {
    /// 먼저 설 후보의 자리(없으면 nil).
    static func firstIndex(expiries: [Double?]) -> Int? {
        guard !expiries.isEmpty else { return nil }
        var best = 0
        for index in expiries.indices.dropFirst() where precedes(expiries[index], expiries[best]) { best = index }
        return best
    }

    /// 받은 신청의 끝나는 시각(epoch 초 · 모르면 nil) — 게임마다 꼴이 달라(Date · 서버 ms) 여기 한 곳에서 꺼낸다.
    static func expiry(_ i: GomokuInvite) -> Double? { i.expiresAt.timeIntervalSince1970 }
    static func expiry(_ i: ChessInvite) -> Double? { i.expiresAt.timeIntervalSince1970 }
    static func expiry(_ i: TetrisDuelInvite) -> Double? { i.expiresAt.timeIntervalSince1970 }
    static func expiry(_ i: ReversiInvite) -> Double? { i.expiresAt.timeIntervalSince1970 }
    static func expiry(_ i: CrossyDuelInvite) -> Double? { i.expiresAt.timeIntervalSince1970 }
    static func expiry(_ i: AlkkagiInvite) -> Double? { i.expiresAtMs / 1000 }
    static func expiry(_ r: RummyRoom) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: MahjongRoom) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: YutRoom) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: TugInviteRow) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: HillDuelInviteRow) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: BumpSoccerDuelInviteRow) -> Double? { r.expiresAtMs.map { $0 / 1000 } }
    static func expiry(_ r: TankDuelInviteRow) -> Double? { r.expiresAtMs.map { $0 / 1000 } }

    private static func precedes(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) {
        case let (a?, b?): return a < b
        case (_?, nil): return true
        default: return false
        }
    }
}

// MARK: - 받은 신청 띠(열두 게임 한 부품)

/// 받은 1:1 신청 띠 — 열두 게임이 이 부품 하나를 쓴다(decl-03 · pop-17). 두 줄 + 같은 폭 단추 줄(높이 28).
/// 둘째 줄은 판돈('판돈 💎 5') · 수락이 막힌 까닭 · '외 N건' 가운데 있는 것만 — 셋 다 없으면 둘째 줄이 빠져 띠가 한 줄 낮아진다
/// (`hasSecondLine` — 팝오버 높이 예산이 같은 술어를 본다).
struct DuelInviteBannerCard<Countdown: View>: View {
    let icon: String
    let title: String
    /// 판돈. 0 · nil 이면 판돈 마디가 없다('판돈 없이' · '1:1' 같은 말도 없다 — decl-03 #3).
    let stake: Int?
    var moreCount: Int = 0
    /// 〔GGL v2〕 수락이 서버에서 막혔으면 까닭 — 둘째 줄이 자물쇠 + 까닭이 되고 [수락]을 뺀다.
    var blockReason: String? = nil
    var acceptTitle: String = "수락"
    var declineTitle: String = "거절"
    var acceptHelp: String? = nil
    var openHelp: String? = nil
    var isBusy: Bool = false
    /// [수락]만 막는다(박치기 축구 — 이 앱과 엔진 판이 다른 신청 · `matchesThisApp`).
    var acceptDisabled: Bool = false
    let onAccept: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil
    @ViewBuilder var countdown: () -> Countdown

    /// 둘째 줄이 서는가 — 띠와 팝오버 높이 예산(`CheckMenuView.inviteBannerHeight`)이 함께 보는 술어(짝 게이트).
    static func hasSecondLine(stake: Int?, moreCount: Int, blockReason: String?) -> Bool {
        blockReason != nil || (stake ?? 0) > 0 || moreCount > 0
    }

    private var showsStake: Bool { (stake ?? 0) > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if Self.hasSecondLine(stake: stake, moreCount: moreCount, blockReason: blockReason) {
                        HStack(spacing: 3) {
                            if let blockReason {
                                Label(blockReason, systemImage: "lock.fill")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            } else if showsStake, let stake {
                                Text(TopBannerText.stakeHead)
                                RubyIcon(size: 11)
                                Text("\(stake)")
                            }
                            Spacer(minLength: 4)
                            if moreCount > 0 {
                                Text(TopBannerText.more(moreCount))
                                    .fontWeight(.bold)
                                    .foregroundStyle(CheckTheme.accent)
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                countdown()
            }
            .frame(minHeight: 22)
            HStack(spacing: 8) {
                if blockReason == nil {
                    DuelInviteBannerButton(title: acceptTitle, primary: true, action: onAccept)
                        .modifier(OptionalTooltip(text: acceptHelp))
                        .disabled(isBusy || acceptDisabled)
                }
                DuelInviteBannerButton(title: declineTitle, primary: false, action: onDecline)
                    .disabled(isBusy)
                if let onOpen {
                    DuelInviteBannerButton(title: TopBannerText.view, primary: false, action: onOpen)
                        .modifier(OptionalTooltip(text: openHelp))
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.accent.opacity(0.55), lineWidth: 1)
                )
        )
    }
}

private struct DuelInviteBannerButton: View {
    let title: String
    let primary: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(primary ? Color.white : CheckTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(primary ? CheckTheme.accent : CheckTheme.accent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(CheckTheme.accent.opacity(primary ? 0 : 0.45), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

private struct OptionalTooltip: ViewModifier {
    let text: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let text { content.checkTooltip(text) } else { content }
    }
}

/// 받은 신청 띠의 남은 시간 알약 — **잎**이다(팝오버가 닫혀 창이 비활성이면 멈춘다). '48초' 한 꼴(decl-03 #2).
/// 알까기처럼 서버 보정 시계를 쓰는 게임은 `now` 를 넘긴다.
struct DuelInviteCountdownPill: View {
    let expiresAt: Date
    var now: () -> Date = { Date() }
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: controlActiveState == .inactive)) { _ in
            Text(TopBannerText.countdown(expiresAt.timeIntervalSince(now())))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.pending)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(CheckTheme.pending.opacity(0.14)))
        }
    }
}

// MARK: - 한 줄 띠(판 계속 · 방 열어 둠 · 마작 자리 비움)

/// 한 줄 띠 — `InlineActionBanner` 와 같은 틀(높이 54 = 팝오버 예산 `inlineBannerHeight`)에 둘째 단추를 둘 수 있다.
/// 설명은 띠에 두지 않고 `help`(마우스를 올리면 나오는 말풍선)로만 둔다.
struct TopLineBanner<Title: View>: View {
    let icon: String
    var tint: Color = CheckTheme.accent
    let actionTitle: String
    let action: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil
    var help: String? = nil
    @ViewBuilder var title: () -> Title

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            title()
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            Button(action: action) {
                Text(actionTitle)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(Capsule().fill(tint))
                    .fixedSize()
            }
            .buttonStyle(.plain)
            if let secondaryTitle, let secondaryAction {
                Button(action: secondaryAction) {
                    Text(secondaryTitle)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background(Capsule().fill(tint.opacity(0.14)))
                        .fixedSize()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(tint.opacity(0.38), lineWidth: 1)
                )
        )
        .contentShape(Rectangle())
        .modifier(OptionalTooltip(text: help))
    }
}

/// 판 계속 띠의 재료 — 1:1 창을 닫았는데(창이 안 보임) 끝나지 않은 내 판이 있을 때(top-banners #3).
struct OngoingDuelBannerItem {
    let icon: String
    let game: String
    let peerName: String
    let open: () -> Void
}

/// 방 띠의 재료 — 내 1:1 방이 열려 있는 동안(top-banners #4 · `DuelRoomStore.myRoom` — 새 조회 없음).
struct OpenDuelRoomBannerItem {
    let icon: String
    let game: String
    let stake: Int
    let room: DuelRoom
}

/// 방 띠 — '오목 방 열어 둠 · 💎 5 [방 보기][닫기]'. 기다린 시간은 말풍선에만(시계는 그릴 때 한 번 — 관찰하지 않는다).
struct OpenDuelRoomBanner: View {
    let item: OpenDuelRoomBannerItem
    let waitedSeconds: () -> Int
    let onView: () -> Void
    let onClose: () -> Void

    var body: some View {
        TopLineBanner(
            icon: item.icon,
            tint: CheckTheme.accent,
            actionTitle: TopBannerText.roomView,
            action: onView,
            secondaryTitle: TopBannerText.roomClose,
            secondaryAction: onClose,
            help: TopBannerText.roomHelp(waitedSeconds: waitedSeconds())
        ) {
            HStack(spacing: 3) {
                Text(TopBannerText.roomTitle(game: item.game))
                if item.stake > 0 {
                    Text("·")
                    RubyIcon(size: 11)
                    Text("\(item.stake)")
                }
            }
        }
    }
}

// MARK: - 새 버전 띠 펼침 기억

/// 새 버전 띠를 **버전마다 처음 한 번만** 펼치는 기억(top-banners #1). 팝오버가 펼친 띠를 그린 뒤 닫히는 순간 그 버전을 '봤다'로
/// 적는다 — 그다음부터는 접힌 한 줄이다. 띠(`UpdateBanner`)와 높이 예산(`CheckMenuView.topBannerHeight`)이 `isFirstShow` 하나를 본다.
@MainActor
@Observable
final class UpdateBannerMemory {
    static let defaultsKey = "updateBanner.expandedShownVersion"
    static let shared = UpdateBannerMemory()

    /// 펼쳐 보여 준 마지막 버전(저장값).
    private(set) var shownVersion: String?
    /// 사람이 ▾ · ▴ 로 고른 펼침(nil = 기본 — 처음 한 번이면 펼침). 팝오버가 닫히면 기본으로 돌아간다(다음에 열면 다시 접힌 한 줄).
    var disclosure: Bool?
    @ObservationIgnored private var pendingVersion: String?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shownVersion = defaults.string(forKey: Self.defaultsKey)
    }

    func isFirstShow(version: String) -> Bool { shownVersion != version }

    /// 띠를 펼쳐 그리는가 — 띠와 팝오버 높이 예산이 함께 보는 술어(짝 게이트).
    func isExpanded(version: String) -> Bool { disclosure ?? isFirstShow(version: version) }

    /// 펼친 띠를 그렸다(아직 적지 않는다 — 팝오버가 닫힐 때 적는다).
    func notePresented(version: String) {
        guard isFirstShow(version: version) else { return }
        pendingVersion = version
    }

    /// 팝오버가 닫혔다(`WorkTimerStore.setMenuPresented(false)`).
    func popoverDidClose() {
        disclosure = nil
        guard let version = pendingVersion else { return }
        pendingVersion = nil
        shownVersion = version
        defaults.set(version, forKey: Self.defaultsKey)
    }
}
