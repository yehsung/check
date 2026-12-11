#if os(iOS)
import CheckCore
import SwiftUI

// 〔1.0.25 · 이모지 반응 화면 — 대표 #d_3wiDGkXmO7pY · 새 디자인 SCREENS §3 · COMPONENTS C06 `.flat`〕 그룹 대화방 · 1:1 같은 부품.
// 판정 · 글자는 공용(`ChatReactionRules` · `ChatReactionText` — 안드로이드 판 13 정본 `.claude/chat-asks-1206/android-reactions-done.md`).
// 이 파일은 그리기와 누름만 한다: 말풍선 밑 알약 줄 · 여섯 칸 고르개 · 누른 사람 시트(그룹만).

/// 말풍선 밑 반응 알약 줄 — 가로 `maxWidth` 안에서 줄바꿈 · 사이 4 · 내 말풍선은 오른쪽, 받은 말풍선은 왼쪽 맞춤.
/// 알약(C06 `.flat` 24): 바탕 `fill` + 테 `stroke` · 그림 14 + 수 `type12` 600 `label2` / 내가 누른 것 = `accentTint` + `accentLine` + 수 `accent`.
/// 누르기(`onTap` — nil 이면 누를 수 없음: 문이 닫혔거나 달 수 없는 글 · 날아가는 중) · 길게 누르기(`onShowPeople` — 그룹만).
struct ChatReactionChipRow: View {
    let chips: [ChatReactionChip]
    let isMine: Bool
    var onTap: ((ChatReactionKind) -> Void)?
    var onShowPeople: ((ChatReactionKind) -> Void)?

    /// 줄 폭 상한(안드로이드 260 과 같다).
    static let maxWidth: CGFloat = 260
    static let spacing: CGFloat = 4

    var body: some View {
        ChatReactionFlow(spacing: Self.spacing, alignTrailing: isMine) {
            ForEach(chips) { chip in
                ChatReactionChipView(chip: chip, onTap: onTap.map { tap in { tap(chip.kind) } },
                                     onShowPeople: onShowPeople.map { show in { show(chip.kind) } })
            }
        }
        .frame(maxWidth: Self.maxWidth, alignment: isMine ? .trailing : .leading)
    }
}

/// 알약 하나(보이는 높이 24 · 누르는 높이 28).
struct ChatReactionChipView: View {
    let chip: ChatReactionChip
    var onTap: (() -> Void)?
    var onShowPeople: (() -> Void)?

    static let height: CGFloat = 24
    static let touchHeight: CGFloat = 28

    var body: some View {
        let shape = Capsule()
        HStack(spacing: 4) {
            Text(chip.kind.emoji)
                .font(.system(size: 14))
            Text("\(chip.count)")
                .font(MobileTheme.type12)
                .monospacedDigit()
                .foregroundStyle(chip.mine ? MobileTheme.accent : MobileTheme.label2)
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .background(shape.fill(chip.mine ? MobileTheme.accentTint : MobileTheme.fill))
        .overlay(shape.strokeBorder(chip.mine ? MobileTheme.accentLine : MobileTheme.stroke, lineWidth: 1))
        .frame(height: Self.touchHeight)
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .onLongPressGesture(minimumDuration: 0.5) { onShowPeople?() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ChatReactionText.chipLabel(chip)))
        .accessibilityAddTraits(onTap == nil ? [] : .isButton)
        .accessibilityActions {
            if let onTap { Button(ChatReactionText.chipAction(chip), action: onTap) }
            if let onShowPeople { Button(ChatReactionText.showPeople, action: onShowPeople) }
        }
    }
}

/// 여섯 칸 고르개 — 칸 44(누름 최소) · 그림 24 · 내 반응 칸 = `accentTint` 동그라미 + `accentLine` 테. 말풍선 곁 작은 창(팝오버)으로 뜬다.
struct ChatReactionPicker: View {
    let mine: ChatReactionKind?
    let onPick: (ChatReactionKind) -> Void

    static let cell: CGFloat = 44

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ChatReactionKind.allCases, id: \.self) { kind in
                Button { onPick(kind) } label: {
                    Text(kind.emoji)
                        .font(.system(size: 24))
                        .frame(width: Self.cell, height: Self.cell)
                        .background {
                            if kind == mine {
                                Circle().fill(MobileTheme.accentTint).overlay(Circle().strokeBorder(MobileTheme.accentLine, lineWidth: 1))
                            }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(ChatReactionText.pickerLabel(kind, mine: kind == mine)))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(ChatReactionText.pickerTitle))
    }
}

extension View {
    /// 말풍선에 고르개 팝오버를 단다(아이폰에서도 시트가 아니라 말풍선 곁 작은 창 — `presentationCompactAdaptation(.popover)`).
    func chatReactionPicker(isPresented: Binding<Bool>, mine: ChatReactionKind?, onPick: @escaping (ChatReactionKind) -> Void) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            ChatReactionPicker(mine: mine) { kind in
                isPresented.wrappedValue = false
                onPick(kind)
            }
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// 누른 사람 시트(그룹만 — 칩 길게 누르기). 묶음 머리 '❤️ 하트 3명' + 얼굴 · 이름 줄 · 누른 칩 묶음이 맨 위 · 덜 온 이름은 '외 N명'.
struct ChatReactionPeopleSheet: View {
    let focus: ChatReactionKind
    let load: () async -> [ChatReactionPeopleGroup]?
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [ChatReactionPeopleGroup]?
    @State private var failed = false
    @State private var loading = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(ChatReactionText.peopleTitle, onClose: { dismiss() })
            content
        }
        .background(MobileTheme.surface.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationBackground(MobileTheme.surface)
        .presentationCornerRadius(MobileTheme.radiusCard)
        .task { await reload() }
    }

    @ViewBuilder private var content: some View {
        if let groups {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        Text(ChatReactionText.peopleHeader(group.kind, count: group.count))
                            .font(MobileTheme.type15Strong)
                            .foregroundStyle(MobileTheme.label)
                            .padding(.horizontal, MobileTheme.sideMargin)
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.people, id: \.userId) { person in
                            ChatReactionPersonRow(person: person)
                        }
                        if group.hiddenCount > 0 {
                            Text(ChatReactionText.others(group.hiddenCount))
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                                .padding(.horizontal, MobileTheme.sideMargin)
                                .padding(.vertical, 8)
                        }
                    }
                }
                .padding(.bottom, MobileTheme.space6)
            }
        } else if failed {
            VStack(spacing: 12) {
                Text(ChatReactionText.peopleFailed)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .multilineTextAlignment(.center)
                AingButton(ChatReactionText.retry, kind: .gray, size: .md) { Task { await reload() } }
                    .disabled(loading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(MobileTheme.sideMargin)
        } else {
            VStack(spacing: 8) {
                ProgressView()
                Text(ChatReactionText.loading).font(MobileTheme.type13).foregroundStyle(MobileTheme.label2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        }
    }

    private func reload() async {
        guard !loading else { return }
        loading = true
        failed = false
        let result = await load()
        loading = false
        if let result { groups = result } else if groups == nil { failed = true }
    }
}

/// 누른 사람 줄 — 얼굴 32 · 이름 `type15` 500(줄 44).
private struct ChatReactionPersonRow: View {
    let person: PersonCard

    var body: some View {
        let name = person.displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? MegaphoneBanner.fallbackSenderName
        HStack(spacing: 12) {
            PersonAvatar(name: name, colorSeed: person.userId, url: GroupsServerMapping.avatarURL(person.avatarUrl), userID: person.userId,
                         size: 32, scalesWithText: false, characterHint: person.character, cachesPhoto: true)
                .accessibilityHidden(true)
            Text(name)
                .font(MobileTheme.type15)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MobileTheme.sideMargin)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// 1:1 반응 실패 한 줄(알림 끄기 한 줄과 같은 꼴 — 위 가운데 검은 알약 · 보이스오버가 읽는다).
struct ChatReactionNoticeLine: View {
    let text: String
    let serial: Int

    var body: some View {
        Text(text)
            .font(MobileTheme.type13Strong)
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.78)))
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .transition(.opacity)
            .onAppear { AccessibilityNotification.Announcement(text).post() }
            .onChange(of: serial) { _, _ in AccessibilityNotification.Announcement(text).post() }
    }
}

/// 알약 줄 흐름 배치(줄바꿈 · 사이 `spacing` · 오른쪽 맞춤이면 줄마다 오른쪽으로).
private struct ChatReactionFlow: Layout {
    let spacing: CGFloat
    let alignTrailing: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = alignTrailing ? bounds.maxX - row.width : bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let next = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, next > width {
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

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
#endif
