#if os(iOS)
import SwiftUI

/// 지금 탭 제목 아래 그룹 칩 줄(1.0.20 B안 그림 ①). 그룹이 많으면(보완 (6)) 고른 그룹 이름 한 줄 + 펼침 메뉴.
/// 그룹이 0개면 [개인][+ 그룹] — 그룹이 있을 때는 '개인' 칩이 없다(보완 (5)).
struct GroupChipBar: View {
    let store: GroupsStore
    var onAddGroup: () -> Void = {}

    var body: some View {
        Group {
            if GroupsRules.usesMenu(chipCount: store.items.count) {
                menu
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if store.items.isEmpty {
                            GroupChip(title: GroupsText.personalChip, count: nil, isSelected: true) {}
                        }
                        ForEach(store.items) { item in
                            GroupChip(title: item.name, count: item.memberCount, isSelected: item.id == store.selectedID) {
                                store.select(item.id)
                            }
                        }
                        GroupChip(title: GroupsText.addGroupChip, count: nil, isSelected: false, isAccent: true, action: onAddGroup)
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var menu: some View {
        Menu {
            ForEach(store.items) { item in
                Button {
                    store.select(item.id)
                } label: {
                    if item.id == store.selectedID { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                }
            }
            Divider()
            Button(GroupsText.manageGroups, systemImage: "person.2", action: onAddGroup)
        } label: {
            HStack(spacing: 6) {
                Text(store.selectedCard?.name ?? GroupsText.menuTitle(count: store.items.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MobileTheme.label)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(MobileTheme.label2)
                Text(GroupsText.menuTitle(count: store.items.count)).font(.caption).foregroundStyle(MobileTheme.label2)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(MobileTheme.fill))
        }
        .padding(.horizontal, MobileTheme.sideMargin)
    }
}

/// 그룹 칩 한 개 — 지금 탭과 순위 탭이 같은 모양을 쓴다(명세 12-1 '지금 탭과 같은 칩 모양').
struct GroupChip: View {
    let title: String
    let count: Int?
    let isSelected: Bool
    var isAccent = false
    /// 순위 탭 [전체]의 지구 아이콘.
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.footnote.weight(.semibold)) }
                Text(title).font(.subheadline.weight(isSelected ? .semibold : .regular)).lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(isSelected ? MobileTheme.onAccentFill.opacity(0.25) : MobileTheme.fill2))
                }
            }
            .foregroundStyle(isSelected ? MobileTheme.onAccentFill : (isAccent ? MobileTheme.accent : MobileTheme.label))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(isSelected ? MobileTheme.accentFill : (isAccent ? MobileTheme.accentTint : MobileTheme.surface)))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : MobileTheme.separator, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 고른 그룹 카드(그림 ①): 그룹 그림 · 이름 · 역할 · 둘째 줄 · 근무 중 줄 · [대화방][초대][순위].
struct GroupNowCard: View {
    let card: GroupCardState
    /// [초대] 단추 — 서버가 초대 코드를 준 사람만(`GroupsRules.showsInvite`).
    var showsInvite = true
    var onOpen: () -> Void = {}
    var onChat: () -> Void = {}
    var onInvite: () -> Void = {}
    var onRanking: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    GroupBadgeIcon(name: card.name)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(card.name).font(.headline).foregroundStyle(MobileTheme.label).lineLimit(1)
                            if let badge = GroupsRules.roleBadge(card.role) {
                                Text(badge).font(.caption2.weight(.semibold)).foregroundStyle(MobileTheme.accent)
                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                    .overlay(Capsule().strokeBorder(MobileTheme.accentLine, lineWidth: 1))
                            }
                        }
                        Text(GroupsRules.cardSubtitle(card)).font(.footnote).foregroundStyle(MobileTheme.label2).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Circle().fill(card.workingNames.isEmpty ? MobileTheme.offWorkDot : MobileTheme.workingDot).frame(width: 8, height: 8)
                Text(GroupsRules.workingLine(card)).font(.subheadline).foregroundStyle(MobileTheme.label).lineLimit(1)
            }

            HStack(spacing: 8) {
                GroupCardButton(title: GroupsText.chatButton, systemImage: "bubble.left", count: card.chatUnread, action: onChat)
                if card.canInvite && showsInvite {
                    GroupCardButton(title: GroupsText.inviteButton, systemImage: "person.badge.plus", count: card.pendingRequests, action: onInvite)
                }
                GroupCardButton(title: GroupsText.rankingButton, systemImage: "trophy", count: 0, action: onRanking)
            }
        }
        .cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: MobileTheme.cardPadding, bottom: 14, trailing: MobileTheme.cardPadding))
    }
}

private struct GroupCardButton: View {
    let title: String
    let systemImage: String
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).font(.footnote.weight(.semibold))
                Text(title).font(.footnote.weight(.semibold))
                if count > 0 {
                    Text("\(count)").font(.caption2.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(MobileTheme.badge))
                }
            }
            .foregroundStyle(MobileTheme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MobileTheme.accentTint))
        }
        .buttonStyle(.plain)
    }
}

/// 그룹은 둥근 네모(사람은 동그라미 — B안 그림 규칙). 이름 첫 글자.
struct GroupBadgeIcon: View {
    let name: String
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(MobileTheme.accentFill)
            .frame(width: size, height: size)
            .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(MobileTheme.onAccentFill))
            .accessibilityHidden(true)
    }
}

/// 그룹이 0개일 때 그룹 카드 자리(보완 (2)): '혼자서도 돼요' · 코드 넣기 · 공개 그룹 찾기 · 새 그룹 만들기 · '근태 관리용이 아니에요'.
struct GroupSoloCard: View {
    var onEnterCode: () -> Void = {}
    /// nil 이면 '공개 그룹 찾기' 단추를 두지 않는다(목록 함수가 없음 — 명세 7-1).
    var onFind: (() -> Void)?
    var onCreate: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(GroupsText.soloTitle).font(.headline).foregroundStyle(MobileTheme.label)
            ForEach(GroupsText.soloLines, id: \.self) { line in
                Label(line, systemImage: "checkmark").font(.footnote).foregroundStyle(MobileTheme.label2)
            }
            VStack(spacing: 8) {
                soloButton(GroupsText.enterCode, systemImage: "number", action: onEnterCode)
                if let onFind { soloButton(GroupsText.findGroup, systemImage: "magnifyingglass", action: onFind) }
                soloButton(GroupsText.createGroup, systemImage: "plus", action: onCreate)
            }
            .padding(.top, 2)
            Text(GroupsText.notAttendance).font(.caption).foregroundStyle(MobileTheme.label3Text)
        }
        .cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: MobileTheme.cardPadding, bottom: 14, trailing: MobileTheme.cardPadding))
    }

    private func soloButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MobileTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MobileTheme.accentTint))
        }
        .buttonStyle(.plain)
    }
}
#endif
