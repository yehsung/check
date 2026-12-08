import CheckCore
import SwiftUI

// 〔이모지 반응 · 맥 0.4.6〕 화면 조각 — 말풍선 밑 칩 줄 · 고르개(여섯 칸) · 누른 사람 카드(그룹만). 그룹 대화방 · 1:1 이 같은 칩 · 고르개를 쓴다.
// 모양은 안드로이드 판 13 정본(`android-reactions-done.md` '모양')을 맥 팝오버 크기로 옮겼다: 칩은 알약 `[그림 수]` · 사이 4 · 가로 260 안에서 줄바꿈 ·
// 내 반응 칩은 강조색 옅은 바탕 + 강조색 테두리 + 수 강조색 반굵게 · 남의 칩은 회색 바탕 · 수 회색. 내 말풍선은 오른쪽, 받은 말풍선은 왼쪽 맞춤.
// 어두운 · 밝은 모드는 색만 다르다(대표 상시 규칙 #r_HxsSbcUerv2o — 구성 · 글은 같다).

enum ChatReactionLayout {
    static let chipHeight: CGFloat = 24
    static let chipSpacing: CGFloat = 4
    static let maxRowWidth: CGFloat = 260
    /// 말풍선과 칩 줄 사이.
    static let gapAboveChips: CGFloat = 3
    static let pickerCell: CGFloat = 34
    static let pickerEmoji: CGFloat = 19
    static let closeLabel = "닫기"

    /// 칩 한 알의 **추정** 폭(가로 여백 8×2 + 그림 16 + 사이 3 + 숫자 자리 6.5씩) — 틀 높이 추정용(행은 실측으로 그린다).
    static func estimatedChipWidth(_ chip: ChatReactionChip) -> CGFloat {
        35 + 6.5 * CGFloat(String(chip.count).count)
    }

    /// 칩 줄 수(가로 `maxRowWidth` 안에서 줄바꿈 — `ChatReactionChipFlow` 와 같은 담기).
    static func rowCount(_ chips: [ChatReactionChip]) -> Int {
        guard !chips.isEmpty else { return 0 }
        var rows = 1
        var width: CGFloat = 0
        for chip in chips {
            let chipWidth = estimatedChipWidth(chip)
            if width > 0, width + chipSpacing + chipWidth > maxRowWidth {
                rows += 1
                width = chipWidth
            } else {
                width += (width > 0 ? chipSpacing : 0) + chipWidth
            }
        }
        return rows
    }

    /// 말풍선 밑 칩 줄이 더하는 높이(칩이 없으면 0) — 1:1 틀 높이 추정이 쓴다.
    static func rowsHeight(_ chips: [ChatReactionChip]) -> CGFloat {
        let rows = rowCount(chips)
        guard rows > 0 else { return 0 }
        return gapAboveChips + CGFloat(rows) * chipHeight + CGFloat(rows - 1) * chipSpacing
    }
}

/// 칩 줄 — 가로 `maxRowWidth` 안에서 줄바꿈(오른쪽 맞춤이면 줄마다 오른쪽부터).
struct ChatReactionChipFlow: Layout {
    var spacing: CGFloat = ChatReactionLayout.chipSpacing
    var trailing = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limit = min(proposal.width ?? ChatReactionLayout.maxRowWidth, ChatReactionLayout.maxRowWidth)
        let rows = arrange(width: limit, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: min(bounds.width, ChatReactionLayout.maxRowWidth), subviews: subviews) {
            var x = trailing ? bounds.maxX - row.width : bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty && needed > width {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

/// 말풍선 밑 칩 줄. `onTap` 이 nil 이면 누를 수 없다(문이 닫힘 · 달 수 없는 사이 · 날아가는 중) — 그림은 그대로.
/// `onPeople` 은 그룹만(칩 우클릭 [누른 사람 보기]).
struct ChatReactionChipRow: View {
    let chips: [ChatReactionChip]
    let isMine: Bool
    var onTap: ((ChatReactionKind) -> Void)? = nil
    var onPeople: ((ChatReactionKind) -> Void)? = nil

    var body: some View {
        ChatReactionChipFlow(trailing: isMine) {
            ForEach(chips) { chip in
                chipView(chip)
            }
        }
        .frame(maxWidth: ChatReactionLayout.maxRowWidth, alignment: isMine ? .trailing : .leading)
    }

    @ViewBuilder
    private func chipView(_ chip: ChatReactionChip) -> some View {
        let face = ChatReactionChipFace(chip: chip, enabled: onTap != nil)
        Group {
            if let onTap {
                Button { onTap(chip.kind) } label: { face }
                    .buttonStyle(.plain)
            } else {
                face
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChatReactionText.chipLabel(chip))
        .modifier(ChatReactionChipActions(chip: chip, onTap: onTap, onPeople: onPeople))
    }
}

/// 칩 한 알의 그림(누를 수 있든 없든 같은 모양 — 누를 수 없으면 조금 흐리다).
struct ChatReactionChipFace: View {
    let chip: ChatReactionChip
    var enabled = true

    var body: some View {
        HStack(spacing: 3) {
            Text(chip.kind.emoji)
                .font(.system(size: 13))
            Text("\(chip.count)")
                .font(.caption2.monospacedDigit().weight(chip.mine ? .semibold : .regular))
                .foregroundStyle(chip.mine ? CheckTheme.accent : CheckTheme.secondaryText)
        }
        .padding(.horizontal, 8)
        .frame(height: ChatReactionLayout.chipHeight)
        .background(
            Capsule().fill(chip.mine ? CheckTheme.accent.opacity(0.18) : CheckTheme.secondaryText.opacity(0.14))
        )
        .overlay(
            Capsule().stroke(chip.mine ? CheckTheme.accent : Color.clear, lineWidth: 1)
        )
        .opacity(enabled ? 1 : 0.85)
        .contentShape(Capsule())
    }
}

/// 칩의 읽어 주기 동작 · 우클릭 메뉴(그룹만 [누른 사람 보기]).
private struct ChatReactionChipActions: ViewModifier {
    let chip: ChatReactionChip
    let onTap: ((ChatReactionKind) -> Void)?
    let onPeople: ((ChatReactionKind) -> Void)?

    func body(content: Content) -> some View {
        content
            .modifier(TapAction(chip: chip, onTap: onTap))
            .modifier(PeopleAction(chip: chip, onPeople: onPeople))
    }

    private struct TapAction: ViewModifier {
        let chip: ChatReactionChip
        let onTap: ((ChatReactionKind) -> Void)?
        func body(content: Content) -> some View {
            if let onTap {
                content.accessibilityAction(named: ChatReactionText.chipAction(chip)) { onTap(chip.kind) }
            } else {
                content
            }
        }
    }

    private struct PeopleAction: ViewModifier {
        let chip: ChatReactionChip
        let onPeople: ((ChatReactionKind) -> Void)?
        func body(content: Content) -> some View {
            if let onPeople {
                content
                    .accessibilityAction(named: ChatReactionText.showPeople) { onPeople(chip.kind) }
                    .contextMenu {
                        Button(ChatReactionText.showPeople, systemImage: "person.2") { onPeople(chip.kind) }
                    }
            } else {
                content
            }
        }
    }
}

/// 고르개 — 여섯 칸 한 줄(표 차례). 내 반응 칸은 강조색 동그라미. 대화 목록 아래쪽 덮개로 선다(바깥을 누르거나 ⎋ 면 닫힘).
struct ChatReactionPicker: View {
    let mine: ChatReactionKind?
    let onPick: (ChatReactionKind) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            // 바깥 막(투명 — 누르면 닫힘). 뒤 목록을 누르지 못하게 받는다.
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            HStack(spacing: 2) {
                ForEach(ChatReactionKind.allCases, id: \.self) { kind in
                    Button { onPick(kind) } label: {
                        Text(kind.emoji)
                            .font(.system(size: ChatReactionLayout.pickerEmoji))
                            .frame(width: ChatReactionLayout.pickerCell, height: ChatReactionLayout.pickerCell)
                            .background(Circle().fill(kind == mine ? CheckTheme.accent.opacity(0.28) : Color.clear))
                            .overlay(Circle().stroke(kind == mine ? CheckTheme.accent : Color.clear, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ChatReactionText.pickerLabel(kind, mine: kind == mine))
                }
                Button(action: onClose) { Color.clear.frame(width: 0, height: 0) }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityHidden(true)
            }
            .padding(5)
            .background(
                Capsule().fill(CheckTheme.panelElevated)
                    .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(ChatReactionText.pickerTitle)
            .padding(.bottom, 10)
        }
    }
}

/// 누른 사람 카드(그룹만) — 대화 목록 가운데. 묶음 머리 '❤️ 하트 3명' + 이름 줄 · 덜 온 이름은 '외 N명'. 읽는 중 · 실패([다시 불러오기]).
struct GroupChatReactionPeopleCard: View {
    let sheet: GroupChatReactionPeopleSheet
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .clipShape(RoundedRectangle(cornerRadius: MessagePanelLayout.corner, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(ChatReactionText.peopleTitle)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                    Spacer(minLength: 8)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(ChatReactionLayout.closeLabel)
                }
                content
            }
            .padding(14)
            .frame(maxWidth: 272, maxHeight: 300, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(CheckTheme.panelElevated)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            )
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch sheet.phase {
        case .loading:
            Text(ChatReactionText.loading)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
        case .failed:
            VStack(alignment: .leading, spacing: 6) {
                Text(ChatReactionText.peopleFailed)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                GroupSmallButton(title: ChatReactionText.retry, action: onRetry)
            }
        case .loaded(let groups):
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ChatReactionText.peopleHeader(group.kind, count: group.count))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(CheckTheme.primaryText)
                            ForEach(Array(group.people.enumerated()), id: \.offset) { _, person in
                                HStack(spacing: 6) {
                                    CheckAvatarView(name: Self.name(person), userID: person.userId,
                                                    avatarURL: person.avatarUrl.flatMap(URL.init(string:)), size: 18,
                                                    characterHint: person.character)
                                        .accessibilityHidden(true)
                                    Text(Self.name(person))
                                        .font(.caption)
                                        .foregroundStyle(CheckTheme.primaryText)
                                        .lineLimit(1)
                                }
                            }
                            if group.hiddenCount > 0 {
                                Text(ChatReactionText.others(group.hiddenCount))
                                    .font(.caption2)
                                    .foregroundStyle(CheckTheme.secondaryText)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 220)
        }
    }

    /// 사람 이름(비면 그룹 대화방 기본 이름).
    static func name(_ person: PersonCard) -> String {
        let trimmed = person.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? GroupChatCopy.unknownSender : trimmed
    }
}
