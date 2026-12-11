// 맥 1:1 대기창(0.4.7) — 시트 · 내 방 화면 부품(인계 §4 '시트' · §5 흐름 1 · 2 · 4).
//
// 시트 = 창 머리 바로 아래로 내려오는 판 · 폭 420 · 아래 모서리 20 · 메뉴 면 색 · 뒤 창은 흐리게(`DuelLobbyFrame` 이 흐리고 덮는다).
// 제목 16/600 · 본문 13/500 `label2` · 아래 단추 두 칸(높이 44).
//   · 판돈 = [도전]/[신청]을 누르면 '<이름>님에게 신청' 시트 하나(지금 가운데 창 · 덮개 · 로비 안 칩을 모두 이 시트로).
//   · 규칙 = 머리 책 단추 → 시트(로비에서 빼는 부제 · 안내 글을 여기로 모은다).
//   · 방 만들기 · 탁자 열기도 같은 시트 꼴.
import CheckCore
import SwiftUI

// MARK: - 시트 틀

/// 시트 한 장(머리 아래 가운데 · 폭 420 · 아래 모서리 20).
struct DuelLobbySheet<Content: View, Actions: View>: View {
    let title: String
    var subtitle: String? = nil
    var width: CGFloat = DuelLobbyLayout.sheetWidth
    /// 본문이 길면(규칙) 이 높이까지 스크롤한다. nil 이면 내용만큼.
    var maxBodyHeight: CGFloat? = nil
    /// 렌더 시험 — 스크롤 대신 잘라 그린다.
    var scrolls = true
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DuelLobbyTheme.label)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .padding(.top, 4)
            }
            Group {
                if let maxBodyHeight {
                    // 본문은 내용만큼 · 넘치면 `maxBodyHeight` 에서 멈추고 스크롤(렌더 시험은 잘라 그린다).
                    DuelCapHeight(maxHeight: maxBodyHeight) {
                        if scrolls {
                            ViewThatFits(in: .vertical) {
                                plainBody
                                ScrollView(.vertical) { plainBody }
                                    .scrollIndicators(.automatic)
                            }
                        } else {
                            plainBody
                        }
                    }
                    .clipped()
                } else {
                    plainBody
                }
            }
            .padding(.top, 12)
            actions()
                .padding(.top, 14)
        }
        .padding(18)
        .frame(width: width, alignment: .leading)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous)
                .fill(DuelLobbyTheme.menu)
                .shadow(color: .black.opacity(0.5), radius: 17, y: 12)
        )
        .overlay(
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var plainBody: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 높이 상한 — 아이에게 `min(제안, 상한)` 을 제안하고 아이 높이를 상한으로 자른 크기를 돌려준다(내용만큼 · 넘치면 상한).
struct DuelCapHeight: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let height = min(proposal.height ?? maxHeight, maxHeight)
        let size = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: height))
        return CGSize(width: size.width, height: min(size.height, maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// 시트 아래 단추 두 칸(높이 44) — 왼쪽 보조(취소) · 오른쪽 주(확인). 오른쪽이 없으면 한 칸 전체.
struct DuelLobbySheetActions: View {
    var cancelTitle: String = DuelLobbyText.cancel
    var confirmTitle: String? = nil
    var confirmKind: DuelLobbyButtonStyleKind = .primary
    var isConfirmEnabled = true
    let onCancel: () -> Void
    var onConfirm: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            DuelLobbyButton(title: cancelTitle, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                            fillsWidth: true, action: onCancel)
                .keyboardShortcut(.cancelAction)
            if let confirmTitle {
                DuelLobbyButton(title: confirmTitle, kind: confirmKind, height: DuelLobbyLayout.largeButtonHeight,
                                fillsWidth: true, isEnabled: isConfirmEnabled, action: onConfirm)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - 판돈

/// 판돈 고르기 칸 하나.
struct DuelStakeOption: Identifiable, Equatable {
    var id: Int { stake }
    /// 0 = 판돈 없이.
    let stake: Int
    /// 루비가 모자라면 false(흐리고 못 누름 — 지금 규칙 그대로).
    var isAffordable = true
}

/// 판돈 고르기(높이 44 · [판돈 없이][💎3][💎5][💎10]).
struct DuelStakePicker: View {
    let options: [DuelStakeOption]
    @Binding var selection: Int?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isOn = selection == option.stake
                Button { selection = option.stake } label: {
                    HStack(spacing: 4) {
                        if option.stake > 0 {
                            RubyIcon(size: 13)
                            Text("\(option.stake)").monospacedDigit()
                        } else {
                            Text(DuelGroupText.stakeFree)
                        }
                    }
                    .font(.system(size: 14, weight: isOn ? .semibold : .medium))
                    .foregroundStyle(isOn ? DuelLobbyTheme.accent : (option.isAffordable ? DuelLobbyTheme.label2 : DuelLobbyTheme.label3Text))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule().fill(isOn ? DuelLobbyTheme.pillOn : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!option.isAffordable)
                .opacity(option.isAffordable ? 1 : 0.55)
                .accessibilityLabel(option.stake > 0 ? DuelGroupText.rubyStake(option.stake) : DuelGroupText.stakeFree)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 44)
        .background(Capsule().fill(DuelLobbyTheme.fill2).overlay(Capsule().stroke(DuelLobbyTheme.stroke, lineWidth: 1)))
    }
}

/// 판돈 시트 — '<이름>님에게 신청' · '판돈을 고르세요' · 고르기 칸 · 요약 '판돈 5 · 이기면 +5' · 그 게임의 도움 줄 · [취소] + [확인].
/// 확인 단추 글은 게임이 준다(지금 글 — '5 걸고 도전하기' · '5 걸고 신청하기' · '판돈 없이 …').
struct DuelStakeSheet<Extra: View>: View {
    let title: String
    var subtitle: String? = DuelLobbyText.pickStake
    let options: [DuelStakeOption]
    @Binding var selection: Int?
    /// 그 게임의 도움 줄(지금 글). nil 이면 없음.
    var help: String? = nil
    /// 고른 판돈의 요약(nil 이면 기본 '판돈 5 · 이기면 +5' / '판돈 없이').
    var summary: ((Int) -> String)? = nil
    /// 확인 단추 글(고른 판돈 → 글). 아직 안 골랐으면 nil 판돈으로 부른다.
    let confirmTitle: (Int?) -> String
    var isConfirmEnabled = true
    /// 요약 아래 한 줄(모자람 · 막힘 — 지금 글).
    var warning: String? = nil
    var scrolls = true
    @ViewBuilder var extra: () -> Extra
    let onCancel: () -> Void
    let onConfirm: (Int) -> Void

    var body: some View {
        DuelLobbySheet(title: title, subtitle: subtitle, scrolls: scrolls) {
            VStack(alignment: .leading, spacing: 10) {
                DuelStakePicker(options: options, selection: $selection)
                if let stake = selection {
                    Text(summary?(stake) ?? DuelStakeSheetText.summary(stake))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DuelLobbyTheme.label)
                        .monospacedDigit()
                }
                if let help {
                    Text(help)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DuelLobbyTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                extra()
                if let warning {
                    DuelLobbyNoteLine(text: warning, isWarning: true)
                }
            }
        } actions: {
            DuelLobbySheetActions(
                confirmTitle: confirmTitle(selection),
                isConfirmEnabled: isConfirmEnabled && selection != nil && (options.first { $0.stake == selection }?.isAffordable ?? false),
                onCancel: onCancel,
                onConfirm: { if let s = selection { onConfirm(s) } }
            )
        }
    }
}

extension DuelStakeSheet where Extra == EmptyView {
    init(title: String, subtitle: String? = DuelLobbyText.pickStake, options: [DuelStakeOption], selection: Binding<Int?>,
         help: String? = nil, summary: ((Int) -> String)? = nil, confirmTitle: @escaping (Int?) -> String,
         isConfirmEnabled: Bool = true, warning: String? = nil, scrolls: Bool = true,
         onCancel: @escaping () -> Void, onConfirm: @escaping (Int) -> Void) {
        self.init(title: title, subtitle: subtitle, options: options, selection: selection, help: help, summary: summary,
                  confirmTitle: confirmTitle, isConfirmEnabled: isConfirmEnabled, warning: warning, scrolls: scrolls,
                  extra: { EmptyView() }, onCancel: onCancel, onConfirm: onConfirm)
    }
}

/// 판돈 시트 공용 글.
enum DuelStakeSheetText {
    /// '판돈 5 · 이기면 +5' / '판돈 없이'.
    static func summary(_ stake: Int) -> String {
        stake > 0 ? "\(DuelGroupText.stakeLabel(stake)) · 이기면 +\(stake)" : DuelGroupText.stakeFree
    }

    /// 화면 단추 판돈 — 그 게임의 판돈 꼴(`GomokuStake` 등)로 서버 `stakes` 를 거른다. 0 이 있을 때만 맨 앞에 '판돈 없이'
    /// (지금 조건 `DuelStakeChoice.offered`). 루비가 모자란 칸은 흐리고 못 누른다.
    static func options<Stake: DuelStakeChoice>(_ type: Stake.Type, serverStakes: [Int]?, rubyBalance: Int?) -> [DuelStakeOption] {
        Stake.offered(serverStakes: serverStakes).map { stake in
            DuelStakeOption(stake: stake.rawValue, isAffordable: stake.rawValue <= 0 || (rubyBalance ?? Int.max) >= stake.rawValue)
        }
    }
}

// MARK: - 규칙

/// 규칙 시트 — 머리 책 단추에서. 본문은 게임이 준다(지금 규칙 덮개 내용 · 부제 · 키 안내). 아래 [닫기] 한 칸.
struct DuelRulesSheet<Content: View>: View {
    let title: String
    var maxBodyHeight: CGFloat = 400
    var width: CGFloat = DuelLobbyLayout.sheetWidth
    var scrolls = true
    @ViewBuilder let content: () -> Content
    let onClose: () -> Void

    var body: some View {
        DuelLobbySheet(title: title, width: width, maxBodyHeight: maxBodyHeight, scrolls: scrolls) {
            content()
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
        } actions: {
            DuelLobbyButton(title: DuelLobbyText.close, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                            fillsWidth: true, action: onClose)
                .keyboardShortcut(.cancelAction)
        }
    }
}

/// 규칙 시트 본문 한 문단(13/500 `label2`).
struct DuelRulesParagraph: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(DuelLobbyTheme.label2)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 8)
    }
}

/// 규칙 시트 키 줄('→ · D   가속').
struct DuelRulesKeyLine: View {
    let keys: String
    let meaning: String

    var body: some View {
        HStack(spacing: 12) {
            Text(keys)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DuelLobbyTheme.label)
                .frame(minWidth: 30, alignment: .leading)
            Text(meaning)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
        }
        .padding(.bottom, 6)
    }
}

/// 규칙 시트 작은 머리(문단 묶음 제목).
struct DuelRulesHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(DuelLobbyTheme.label)
            .padding(.top, 4)
            .padding(.bottom, 6)
    }
}

// MARK: - 내 방 화면(마작 · 큐브 · 윷)

/// 방 사람 자리 하나.
enum DuelSeatState: Equatable {
    /// 방장(나일 수도).
    case host
    /// 들어옴.
    case joined
    /// 부른 사람(답을 기다림 — 흐리게).
    case invited
    /// 빈 자리(점선 원).
    case empty
}

/// 내 방 자리 줄 — 방장 '방장' · 들어옴 '참가' · 부른 사람 '초대 중'(흐리게) · 빈 자리 점선 원 '빈 자리'.
struct DuelSeatRow<Face: View>: View {
    let state: DuelSeatState
    let name: String
    var isMe = false
    /// 둘째 줄(지금 글 — '방장 · 들어옴' · '들어옴' · '부르는 중 · 답을 기다려요' · '부르거나 누가 들어오길 기다려요').
    let line: String
    /// 오른쪽 딱지 글(지금 글).
    var badge: String? = nil
    @ViewBuilder let face: () -> Face

    var body: some View {
        DuelLobbyRow(title: name, isMe: isMe, line: .plain(line), dimmed: state == .invited, face: {
            if state == .empty { DuelLobbyEmptySeatFace() } else { face() }
        }) {
            if let badge { DuelLobbyBadge(text: badge, muted: state == .invited) }
        }
    }
}

/// 판돈 카드(내 방) — '판돈 💎5 · 동풍전 · 초대한 사람만' + 오른쪽 나눔 줄('1위 +10 · 2위 본전 · 3·4위 −5').
struct DuelRoomStakeCard: View {
    let stake: Int
    /// 판돈 옆 작은 글(판 길이 · 공개 — 지금 글).
    var detail: String? = nil
    /// 오른쪽 나눔 줄(지금 글).
    var split: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            Text(DuelLobbyText.stakeWord).font(.system(size: 15, weight: .semibold))
            if stake > 0 {
                RubyIcon(size: 14)
                Text("\(stake)").font(.system(size: 15, weight: .semibold)).monospacedDigit()
            } else {
                Text(DuelGroupText.stakeFree).font(.system(size: 15, weight: .semibold))
            }
            if let detail {
                Text("· \(detail)").font(.system(size: 12, weight: .medium)).foregroundStyle(DuelLobbyTheme.label2).lineLimit(1)
                    .padding(.leading, 3)
                    .layoutPriority(1)
            }
            Spacer(minLength: 8)
            if let split {
                Text(split).font(.system(size: 12, weight: .medium)).foregroundStyle(DuelLobbyTheme.label2)
                    .monospacedDigit().lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .background(DuelLobbyCardBackground(radius: 22))
    }
}

/// 글 단추(강조색 글 — '기다리며 혼자 연습').
struct DuelLobbyTextButton: View {
    let title: String
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? DuelLobbyTheme.accent : DuelLobbyTheme.label3Text)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(DuelLobbyPressStyle())
        .disabled(!isEnabled)
    }
}

extension DuelLobbyText {
    static let stakeWord = "판돈"
    static let roomPeople = "방 사람"
    static let invitePeople = "부를 사람"
    static let leaveRoom = "나가기"
    static let startRoom = "시작"
    static let invite = "초대"
    static func myRoomTitle(_ game: String) -> String { "\(game) · 내 방" }
}
