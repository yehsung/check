import AppKit
import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 1) — 팝오버 안 그룹 화면들. 판정 · 흐름 · 문구는 전부 `WorkTimerStoreGroupScreens.swift` 에 있고
// 여기는 그리기만 한다. 넷:
//  · 그룹 고르기     — 팀 카드 첫 줄의 이름 ▾ 목록(12-01 — 지난 칩 줄 `GroupSwitcherBar` 를 대신한다) + 첫 줄 오른쪽 [대화방] · [설정].
//  · `PersonalHomeCard`  — 그룹 없는 개인의 홈 카드(GR-02 · DV-04 · PR-03 개인 칸) + 기다리는 요청 + 찾기/코드/만들기 입구.
//  · `GroupPanel`        — 하위 패널 한 장: 허브(내 그룹 · 기다리는 요청 · 찾기 | 코드 | 만들기) 또는 고른 그룹 설정.
//  · 작은 조각들(칩 · 줄 · 스위치 줄 · 결과 줄).
//
// ★ 문: 이 파일의 뷰는 `store.showsGroupScreens`(features.groups_ui)가 참일 때만 서도록 부르는 쪽(CheckMenuView)이 가른다.
// ★ 렌더: ImageRenderer 는 NSScrollView 안을 못 그린다 — 넘칠 수 있는 칸은 `GroupScrollArea`(넘치지 않으면 그냥 그림 ·
//   미리보기는 잘라 그림 · 통째 미리보기)를 지난다. 스위치는 순수 SwiftUI(`CheckSettingsToggleStyle`), 메뉴(Menu)는 쓰지 않는다
//   (그룹 고르기 목록도 `Menu` · 팝오버 창이 아니라 같은 창 안의 겹친 그림이다).

// MARK: - 글자 칸(렌더 대역)

private struct GroupPlainFieldPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 스냅샷 전용: 그룹 화면의 글자 칸을 순수 SwiftUI 그림으로 바꿔 그린다(ImageRenderer 는 NSTextField 를 노란 상자로 그린다 —
    /// `CheckMenuView.previewPlainTextEditors` 와 같은 사정). 앱은 언제나 false.
    var groupPlainFieldPreview: Bool {
        get { self[GroupPlainFieldPreviewKey.self] }
        set { self[GroupPlainFieldPreviewKey.self] = newValue }
    }
}

/// 그룹 화면의 글자 칸 — 앱은 `CredentialField` 그대로, 스냅샷은 같은 모양의 순수 그림.
struct GroupTextField: View {
    let title: String
    let icon: String
    @Binding var text: String
    var enforcesASCII = false
    var allowsSpace = true

    @Environment(\.groupPlainFieldPreview) private var plainPreview

    var body: some View {
        if plainPreview {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 9) {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(width: 16)
                    Text(text.isEmpty ? title : text)
                        .foregroundStyle(text.isEmpty ? CheckTheme.secondaryText : CheckTheme.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.subheadline)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(CheckTheme.fieldFill)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                )
                // `CredentialField` 의 '영어 문자만' 안내 자리(ASCII 칸만 — 높이를 같게).
                if enforcesASCII {
                    Text(" ").font(.caption2.weight(.medium)).hidden()
                }
            }
        } else {
            CredentialField(title: title, icon: icon, text: $text, enforcesASCII: enforcesASCII, allowsSpace: allowsSpace)
        }
    }
}

// MARK: - 높이 예산

enum GroupScreenBudget {
    /// 그룹 모드 홈의 팀원 목록 예산에서 빼 두는 높이(12-01). 칩 줄(26 + 간격 10)을 없앤 뒤에도 팀원 목록 상한을 칩 줄이 있던 때와 같게 둔다 —
    /// 그래서 그룹이 크든 작든 창이 그 줄만큼(36pt) 짧아진다(대표 "위에 쓸데없이 줄 하나 더 쓰는것좀 개선하자").
    /// 0 으로 두면 큰 그룹(목록이 상한에 걸리는 그룹)은 그 자리에 그룹원이 한 줄 더 보이는 대신 창이 32pt 길어진다(작은 그룹은 어느 쪽이든 36pt 짧다).
    static let homeListReserve: CGFloat = 36
    /// 그룹 패널의 스크롤 칸 상한 — 팀 카드 최대 높이(머리 27 + 간격 · 선 25 + 6행 398 + 안쪽 여백 24 = 474)와 같은 카드가 되게
    /// 398 에서 위쪽 크롬을 뺀다(팀 카드의 행수 양보보다 늘 같거나 많이 줄인다 — 창 700pt 상한).
    static let scrollMaxHeight: CGFloat = 398
    static let scrollMinHeight: CGFloat = 160
    /// 결과 한 줄(두 줄까지 — caption 2줄 30 + 위아래 여백 16) + 패널 간격 12.
    static let resultLineHeight: CGFloat = 58

    static func scrollHeight(extraChromeHeight: CGFloat) -> CGFloat {
        max(scrollMinHeight, scrollMaxHeight - max(0, extraChromeHeight))
    }
}

// MARK: - 그룹 고르기(PR-03 → 12-01 카드 이름 목록)

// 12-01 대표 "그리고 이렇게 2중으로 나누지 말고 밑에 소마 라고 나외있는 부분이 그냥 그룹 선택창이 되게끔. 저거 클릭하면 그룹들 종류 뜨는 게
// 약간 팝업처럼 쫘르륵 뜨게끔. 해서 위에 쓸데없이 줄 하나 더 쓰는것좀 개선하자" — 칩 줄(`GroupSwitcherBar`)을 지웠다.
// 판정 · 문구는 `WorkTimerStoreGroupPicker.swift`. 여기는 셋:
//  · `GroupNamePickerButton` — 팀 카드 첫 줄의 그룹 이름 + ▾(누르면 목록을 펼친다 · 펼친 동안 다시 누르면 접는다).
//  · `GroupPickerList`       — 카드 위로 아래로 펼쳐지는 목록(내 그룹 ✓ · 구분선 · '+ 그룹'). **창을 새로 띄우지 않는다** —
//    메뉴막대 팝오버 안의 겹친 그림이라(팝오버 창 · `Menu` 를 쓰면 메뉴막대 창이 키를 잃을 수 있고, ImageRenderer 는 `Menu` 를 못 그린다),
//    목록 밖 어디를 눌러도 접힌다(`TeamPanel` 의 덮개).
//  · `GroupCardHeaderButtons` — 지난 칩 줄 오른쪽 [대화방] · [설정]을 카드 첫 줄 오른쪽으로 옮긴 것. [+] 는 목록 맨 아래 '+ 그룹'.

struct GroupNamePickerButton: View {
    let name: String
    @Binding var isOpen: Bool
    /// 고른 그룹의 사진 주소(0.4.3 그룹 사진 보기 — 이름 앞 표지). nil 이면 첫 글자 네모.
    var photoURL: URL? = nil
    /// ▾ 옆 빨간 수(맥 셋째 판 §4-3-3 1 — 다른 그룹에 기다리는 가입 요청). 0 이면 없음. 맨 끝 인자다.
    var badge: Int = 0

    @State private var hovering = false

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: TeamHeaderWidthBudget.groupBadgeSpacing) {
                // 표지도 단추 안(눌러도 목록이 열린다). 줄 말은 아래 `.accessibilityLabel(name)` 그대로 — 표지는 숨김.
                // 크기는 폭 예산 상수 하나로 읽는다(14pt 로 줄일 때 한 곳만 — CONTRACT §8-3 ⑩).
                GroupPhotoBadge(name: name, url: photoURL, size: TeamHeaderWidthBudget.groupBadgeWidth, decorative: true)
                Text(name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isOpen ? CheckTheme.accent : CheckTheme.secondaryText)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    // ▾ 옆 빨간 수는 ▾ 오른쪽 위에 겹쳐 둔다 — 줄 안에 세우면 머리 줄 폭 예산(TeamHeaderWidthBudget)에서
                    // 그룹 이름이 먼저 잘린다('아잉 스…'). 겹치면 폭을 먹지 않는다.
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            GroupCountBadge(count: badge)
                                .offset(x: 13, y: -6)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(isOpen ? 0.10 : (hovering ? 0.07 : 0)))
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        // 이름 글자가 카드 왼쪽 여백에 붙어 있던 자리 그대로 서게(배경 여백만큼 당긴다).
        .padding(.leading, -5)
        .onHover { hovering = $0 }
        .checkTooltip(badge > 0 ? "\(GroupPickerText.pickerHint) · \(GroupPickerText.badgeHelp(badge))" : GroupPickerText.pickerHint)
        .accessibilityLabel(name)
        .accessibilityHint(GroupPickerText.pickerHint)
    }
}

enum GroupPickerLayout {
    static let rowHeight: CGFloat = 28
    /// 220 → 250(맥 셋째 판 §9 — '점심 독서회 · 기다리는 중 [거두기]'가 한 줄에 들어가게).
    static let width: CGFloat = 250
    /// 카드 안쪽 여백(12) + 첫 줄 높이(27) + 틈(4) — 목록이 이름 바로 아래서 펼쳐진다.
    static let topOffset: CGFloat = 12 + 27 + 4
}

struct GroupPickerList: View {
    let entries: [GroupPickerEntry]
    /// 아래 칸 — 기다리는 가입 요청 · 끝난 요청(맥 셋째 판 §4-3-3 3 · 6). 없으면 칸도 구분선도 없다.
    var waiting: [GroupPickerWaitingEntry] = []
    let onPick: (String) -> Void
    let onAdd: () -> Void
    /// 다른 그룹 줄의 '요청 N ›'(그 그룹 설정으로). nil 이면 칸을 그리지 않는다.
    var onOpenRequests: ((String) -> Void)? = nil
    /// 기다림 줄의 [거두기].
    var onCancelRequest: ((String) -> Void)? = nil
    var cancelEnabled: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(entries) { entry in
                GroupPickerRow(
                    isSelected: entry.isSelected,
                    action: { onPick(entry.teamID) }
                ) {
                    // 그룹 표지(사진 → 첫 글자 네모) + 이름. 줄이 단추이고 옆에 이름 글자가 보여 표지는 숨김.
                    GroupPickerRowName(name: entry.name, photoURL: entry.photoURL, bold: entry.isSelected)
                    Spacer(minLength: 4)
                    // 다른 그룹 소식(§4-3-3 1 · 2) — 할 일이 있는 것만. 근무 중 수('● 3')는 넣지 않는다.
                    if entry.chatUnread > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "bubble.left.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(min(entry.chatUnread, 99))")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(CheckTheme.accent)
                        .fixedSize()
                        .checkTooltip(GroupPickerText.chatHelp(entry.chatUnread))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(GroupPickerText.chatHelp(entry.chatUnread))
                    }
                    if entry.joinedNow {
                        Text(GroupJoinOutcomeText.joined)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(CheckTheme.working)
                            .fixedSize()
                    }
                } trailing: {
                    // '요청 N ›' — 줄 안 단추가 아니라 줄을 둘로 나눈 오른쪽 칸(단추 안 단추를 두지 않는다).
                    if entry.pendingRequests > 0, let onOpenRequests {
                        GroupPickerPillButton(title: GroupPickerText.requests(entry.pendingRequests), tint: CheckTheme.danger,
                                              help: GroupPickerText.requestsHelp(entry.pendingRequests)) {
                            onOpenRequests(entry.teamID)
                        }
                    }
                }
                .accessibilityAddTraits(entry.isSelected ? [.isSelected] : [])
            }
            if !waiting.isEmpty {
                GroupPickerDivider()
                ForEach(waiting) { item in
                    HStack(spacing: 7) {
                        Color.clear.frame(width: 12, height: 1)
                        GroupPickerRowName(name: item.name, photoURL: item.photoURL, bold: false, dimmed: !item.closed)
                        Spacer(minLength: 4)
                        if item.closed {
                            Text(GroupJoinOutcomeText.notJoined)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(CheckTheme.secondaryText)
                                .fixedSize()
                        } else {
                            Text(GroupJoinOutcomeText.waiting)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(CheckTheme.pending)
                                .fixedSize()
                            if let onCancelRequest {
                                GroupPickerPillButton(title: GroupJoinOutcomeText.cancel, tint: CheckTheme.accent,
                                                      help: GroupScreenCopy.cancelRequest, enabled: cancelEnabled) {
                                    onCancelRequest(item.teamID)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: GroupPickerLayout.rowHeight)
                }
            }
            GroupPickerDivider()
            GroupPickerRow(isSelected: false, action: onAdd) {
                Text(GroupPickerText.addGroup)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.accent)
                Spacer(minLength: 4)
            }
            .checkTooltip(GroupPickerText.addGroupHelp)
            .accessibilityHint(GroupPickerText.addGroupHelp)
        }
        .padding(5)
        .frame(width: GroupPickerLayout.width, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.background)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
        )
    }
}

private struct GroupPickerDivider: View {
    var body: some View {
        Rectangle()
            .fill(CheckTheme.border)
            .frame(height: 1)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
    }
}

/// 목록 줄의 표지 + 이름(그룹 줄 · 기다림 줄이 같은 모양 — 기다림은 표지를 흐리게).
private struct GroupPickerRowName: View {
    let name: String
    let photoURL: URL?
    let bold: Bool
    var dimmed: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            GroupPhotoBadge(name: name, url: photoURL, size: 18, decorative: true)
                .opacity(dimmed ? 0.55 : 1)
            Text(name)
                .font(.caption.weight(bold ? .bold : .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// 목록 줄 오른쪽 작은 알약 단추('요청 2 ›' · '거두기').
private struct GroupPickerPillButton: View {
    let title: String
    let tint: Color
    let help: String
    var enabled: Bool = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(tint.opacity(hovering ? 0.26 : 0.16)))
                .fixedSize()
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .onHover { hovering = $0 }
        .checkTooltip(help)
        .accessibilityLabel(help)
    }
}

/// 목록 한 줄 — 왼쪽 ✓ 자리(고른 그룹만) · 글자(줄 단추) · 오른쪽 칸(따로 누르는 단추 — 단추 안 단추를 두지 않는다).
private struct GroupPickerRow<Label: View, Trailing: View>: View {
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @ViewBuilder let trailing: () -> Trailing

    @State private var hovering = false

    init(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Label,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.isSelected = isSelected
        self.action = action
        self.label = label
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.accent)
                        .opacity(isSelected ? 1 : 0)
                        .frame(width: 12)
                    label()
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
        .padding(.horizontal, 8)
        .frame(height: GroupPickerLayout.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(hovering ? 0.10 : 0))
        )
        .onHover { hovering = $0 }
    }
}

extension GroupPickerRow where Trailing == EmptyView {
    init(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Label) {
        self.init(isSelected: isSelected, action: action, label: label, trailing: { EmptyView() })
    }
}

/// 카드 첫 줄 오른쪽 — 지난 칩 줄의 [대화방](안 읽은 수) · [설정](기다리는 요청 수).
struct GroupCardHeaderButtons: View {
    let store: WorkTimerStore

    var body: some View {
        HStack(spacing: 6) {
            // 대화방 문이 열렸을 때만(legacy · 옛 서버엔 없다).
            if store.showsGroupChat {
                GroupChatBarButton(store: store)
            }
            GroupBarIconButton(icon: "gearshape.fill", help: GroupPickerText.settingsHelp,
                               badge: store.selectedGroup.map { store.pendingRequestBadge(for: $0) } ?? 0) {
                store.openGroupPanel(.settings)
            }
        }
    }
}

struct GroupChip: View {
    let name: String
    let isSelected: Bool
    var badge: Int = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(name)
                    .font(.caption.weight(isSelected ? .bold : .semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 112)
                    .fixedSize(horizontal: true, vertical: false)
                if badge > 0 { GroupCountBadge(count: badge) }
            }
            .foregroundStyle(isSelected ? CheckTheme.primaryText : CheckTheme.secondaryText)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                Capsule().fill(isSelected ? CheckTheme.accent.opacity(0.26) : Color.white.opacity(0.06))
                    .overlay(Capsule().stroke(isSelected ? CheckTheme.accent.opacity(0.7) : CheckTheme.border, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

struct GroupCountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(minWidth: 15, minHeight: 15)
            .background(Capsule().fill(CheckTheme.danger))
            .fixedSize()
    }
}

struct GroupBarIconButton: View {
    let icon: String
    let help: String
    var badge: Int = 0
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(hovering ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06)))
                .overlay(alignment: .topTrailing) {
                    if badge > 0 { GroupCountBadge(count: badge).offset(x: 5, y: -4) }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(help)
        .accessibilityLabel(help)
    }
}

// MARK: - 개인 홈 카드(GR-02 · DV-04 · PR-03 개인)

/// '루비 N개를 받았어요 [상점 ›]'(맥 셋째 판 4-4-4 4번 — 둘째 판의 '첫 캐릭터를 골라 보세요' 줄은 뺐다, [상점 ›]이 그 일이다).
struct WelcomeRubyLine: View {
    static func text(_ amount: Int) -> String { "루비 \(amount)개를 받았어요" }
    static let shopButton = "상점 ›"
    let amount: Int
    let onShop: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            RubyIcon(size: 12)
            Text(Self.text(amount))
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button(Self.shopButton, action: onShop)
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.accent)
        }
    }
}

struct PersonalHomeCard: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CheckTheme.accent)
                Text(GroupScreenCopy.personalTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 27)
            // 설명 두 줄('그룹에 들면 …')은 뺐다(맥 셋째 판 §4-3-3 5) — 제목과 아래 세 단추가 같은 말이다(처음 켜기 카드와 같은 모양).
            // 새로 가입한 사람에게만 가입 보상 한 줄(§4-4-4 4번). 수는 서버가 준 지금 잔량이다(가입 직후 잔량 = 가입 보상 — 앱에 박지 않는다).
            if store.showsWelcomeRuby, let ruby = store.rubyBalance, ruby > 0 {
                WelcomeRubyLine(amount: ruby) { store.openShop(tab: .characters) }
            }
            let outgoing = store.outgoingJoinRequests
            // 끝난 요청은 그 줄이 있던 자리에 한 번 '들어가지 못했어요'(§4-3-3 6). 들어온 것은 그룹 카드가 대신 선다.
            let closed = store.groupJoinOutcomes.filter { !$0.joined }
            if !outgoing.isEmpty || !closed.isEmpty {
                PanelDivider()
                VStack(spacing: 8) {
                    ForEach(outgoing) { request in
                        OutgoingRequestRow(request: request, enabled: !store.groupState.actionInFlight) {
                            guard let teamID = request.teamId else { return }
                            Task { @MainActor in await store.submitCancelJoinRequest(teamID: teamID) }
                        }
                    }
                    ForEach(closed) { outcome in
                        ClosedJoinRequestRow(outcome: outcome)
                    }
                }
                // 한 번 말했으니 이 줄이 사라지면(팝오버를 닫음 · 다른 화면) 지운다.
                .onDisappear { store.acknowledgeGroupJoinOutcomes(closed.map(\.teamID)) }
            }
            PanelDivider()
            HStack(spacing: 8) {
                AuthButton(title: GroupHubMode.find.title, icon: "magnifyingglass") {
                    store.openGroupPanel(.hub(.find))
                }
                AuthButton(title: GroupHubMode.code.title, icon: "key.fill") {
                    store.openGroupPanel(.hub(.code))
                }
            }
            if store.createGroupBlockedReason == nil {
                AuthButton(title: "그룹 만들기", icon: "plus.circle.fill", prominent: true) {
                    store.openGroupPanel(.hub(.create))
                }
            }
            if let result = store.groupState.screenResult, !store.isGroupPanelVisible {
                GroupResultLine(result: result)
            }
        }
        .padding(12)
        .pagePanelStyle()
    }
}

/// 끝난 가입 요청 한 줄 — 표지 · 이름 · '들어가지 못했어요'(단추 없음, 한 번). 둘째 판의 '가입 요청이 끝났어요 ·'는 같은 말이라 뺐다.
struct ClosedJoinRequestRow: View {
    let outcome: GroupJoinOutcome

    var body: some View {
        HStack(spacing: 9) {
            GroupPhotoBadge(name: outcome.name, url: GroupPhoto.url(path: outcome.photoPath), size: 28, decorative: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(outcome.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Text(GroupJoinOutcomeText.notJoined)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            Spacer(minLength: 6)
        }
    }
}

struct OutgoingRequestRow: View {
    let request: GroupOutgoingRequest
    var enabled: Bool = true
    /// 줄 안 주황 '승인 기다리는 중'. 그룹 화면은 묶음 머리가 같은 말을 해서 끈다(셋째 판 decl-13).
    var showsWaitingLine: Bool = true
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            // 그룹 표지(흐리게 — 기다림은 아래 '승인 기다리는 중'이 말한다). 옆에 이름 글자가 보여 숨김.
            GroupPhotoBadge(name: request.name ?? "그룹", url: GroupPhoto.url(path: request.photoPath), size: 28, decorative: true)
                .opacity(0.55)
            VStack(alignment: .leading, spacing: 2) {
                Text(request.name ?? "그룹")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                if showsWaitingLine {
                    Text(GroupScreenCopy.waitingApproval)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.pending)
                }
                // 〔GGL §3-2〕 들기 전 한 줄(그 그룹이 막은 게임) — 켜짐이고 막은 게임이 있을 때만.
                if let line = MacGameBlocksTakedown.preJoinLine(request.gameBlocks?.keys) {
                    GroupGameBlocksPreJoinLine(text: line)
                }
            }
            Spacer(minLength: 6)
            GroupSmallButton(title: GroupScreenCopy.cancelRequest, enabled: enabled, action: onCancel)
        }
    }
}

// MARK: - 그룹 패널(허브 · 설정)

struct GroupPanel: View {
    let store: WorkTimerStore
    var extraChromeHeight: CGFloat = 0
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용: 스크롤 칸에 자르지 않고 내용을 통째로 그린다(대표에게 보일 화면 전체 그림). 앱은 언제나 false.
    var showsFullContentForPreview: Bool = false
    let onBack: () -> Void

    /// 결과 줄이 먹는 높이(두 줄 최악값 + 간격) — 스크롤 칸 예산에서 뺀다.
    private var resultLineHeight: CGFloat {
        guard let result = store.groupState.screenResult, result.message?.isEmpty == false else { return 0 }
        return GroupScreenBudget.resultLineHeight
    }

    private var titleHelp: String {
        if case .chat = store.groupState.panelPage { return GroupChatCopy.footnote }
        return ""
    }

    private var title: String {
        switch store.groupState.panelPage {
        case .hub: return GroupScreenCopy.hubTitle
        case .settings: return store.selectedGroup?.name ?? GroupScreenCopy.hubTitle
        case .chat: return GroupChatCopy.title(store.selectedGroup?.name)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                // 설정 · 대화방 머리는 그 그룹의 표지(사진 → 첫 글자 네모)를 이름 앞에 둔다. 허브는 제목이 '그룹'이라 넣지 않는다.
                // 옆 제목 글자가 그룹 이름이라 표지는 숨김(CONTRACT §8-5 ④).
                if case .hub = store.groupState.panelPage {} else {
                    GroupPhotoBadge(name: store.selectedGroup?.name ?? "그룹", url: GroupPhoto.url(path: store.selectedGroup?.photoPath),
                                    size: 20, decorative: true)
                }
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    // 대화방 이름 말풍선 = 30일 안내(셋째 판 4-4-6 ⑥ — 대화 아래 늘 떠 있던 줄). 다른 쪽은 빈 글이라 말풍선이 없다.
                    .checkTooltip(titleHelp)
                Spacer(minLength: 6)
                if case .settings = store.groupState.panelPage {
                    GroupRoleChip(role: store.selectedGroupRole)
                } else if case .chat = store.groupState.panelPage {
                    if let count = store.selectedGroup?.memberCount {
                        Text("\(count)명")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .monospacedDigit()
                    }
                } else if let full = GroupScreenCopy.groupFullLine(count: store.myGroups.count, max: store.groupsMax) {
                    // 셋째 판 decl-13 — '내 그룹 2/5'는 다 찼을 때만 '5/5 · 더 들어갈 수 없어요'.
                    Text(full)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .frame(minHeight: 27)
            PanelDivider()
            // 마지막 쓰기의 결과 한 줄은 스크롤 **밖**(머리 아래)에 선다 — 긴 설정 화면 어디서 눌러도 보이게.
            // 그 높이만큼 스크롤 칸을 줄인다(창 700pt 상한).
            if let result = store.groupState.screenResult, result.message?.isEmpty == false {
                GroupResultLine(result: result)
            }
            if case .chat = store.groupState.panelPage {
                // 대화방은 바닥에 붙는 글 목록 + 고정 높이 작성기(WorkTimerStoreGroupChat · CheckGroupChatView).
                GroupChatContent(store: store, extraChromeHeight: extraChromeHeight + resultLineHeight,
                                 clips: clipsOverflowInsteadOfScroll, full: showsFullContentForPreview)
            } else {
                GroupScrollArea(
                    maxHeight: GroupScreenBudget.scrollHeight(extraChromeHeight: extraChromeHeight + resultLineHeight),
                    clips: clipsOverflowInsteadOfScroll,
                    full: showsFullContentForPreview
                ) {
                    switch store.groupState.panelPage {
                    case .hub(let mode): GroupHubContent(store: store, mode: mode)
                    case .settings, .chat:
                        // 설정을 보는 동안 그 그룹에서 빠졌다(내보내짐 · 해산 — 다음 현황 박자가 알아챔) → 고를 그룹이 없으면 찾기로.
                        if store.selectedGroupID != nil {
                            GroupSettingsContent(store: store)
                        } else {
                            GroupHubContent(store: store, mode: .find)
                        }
                    }
                }
            }
        }
        // 그룹 사진 자르기 덮개(0.4.4 · 0.4.5 만들기 사진 줄도) — 패널을 통째로 덮는다. overlay 라 창 높이를 1pt 도 바꾸지 않는다.
        .opacity(store.visibleGroupPhotoCropDraft == nil ? 1 : 0)
        .accessibilityHidden(store.visibleGroupPhotoCropDraft != nil)
        .allowsHitTesting(store.visibleGroupPhotoCropDraft == nil)
        .padding(12)
        .overlay {
            if let draft = store.visibleGroupPhotoCropDraft {
                GroupPhotoCropOverlay(store: store, draft: draft)
                    .id(draft.id)
                    .padding(12)
            }
        }
        .pagePanelStyle()
    }
}

/// 넘칠 수 있는 칸. 앱은 언제나 스크롤 하나(높이 = 내용 높이, 상한 `maxHeight`), 미리보기는 잘라서 · 통째 미리보기는 다.
///
/// ★ 앱 갈래를 `ViewThatFits { 내용; ScrollView { 내용 } }` 로 두지 마라 — 글자를 치는 동안 내용이 상한을 넘는 순간(찾기 결과가
///   붙는 순간) 다른 갈래의 **다른 글자 칸**으로 바뀌어 입력 중이던 칸이 포커스를 잃는다. 스크롤 하나를 두고 높이만 내용에 맞춘다.
struct GroupScrollArea<Content: View>: View {
    let maxHeight: CGFloat
    var clips: Bool = false
    var full: Bool = false
    @ViewBuilder let content: () -> Content

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        if full {
            content().frame(maxWidth: .infinity, alignment: .top)
        } else if clips {
            content()
                .frame(maxWidth: .infinity, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: maxHeight, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                content()
                    .frame(maxWidth: .infinity, alignment: .top)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: GroupScrollContentHeightKey.self, value: proxy.size.height)
                    })
            }
            .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight) : maxHeight)
            .onPreferenceChange(GroupScrollContentHeightKey.self) { contentHeight = $0 }
        }
    }
}

private struct GroupScrollContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: 허브

private struct GroupHubContent: View {
    let store: WorkTimerStore
    let mode: GroupHubMode

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 만든 뒤 사진을 올리는 동안(0.4.5)은 만들기 칸에 남는다 — 만든 카드는 올리기가 끝난 뒤에 선다(공통 §2).
            if let code = store.createdTeamCode, !store.groupPhoto.creating {
                CreatedGroupCodeCard(code: code, link: store.selectedGroupInviteLink) { store.finishGroupResultCard() }
            } else if let joinedID = store.groupState.joinedGroupID {
                JoinedGroupCard(store: store, teamID: joinedID)
            } else {
                hub
            }
        }
    }

    @ViewBuilder
    private var hub: some View {
        if !store.myGroups.isEmpty {
            GroupSectionLabel(title: "내 그룹")
            VStack(spacing: 6) {
                ForEach(store.myGroups) { group in
                    MyGroupRow(group: group, isSelected: group.teamId == store.selectedGroupID,
                               badge: store.pendingRequestBadge(for: group)) {
                        Task { @MainActor in await store.chooseGroupFromHub(group.teamId) }
                    }
                }
            }
        }
        let outgoing = store.outgoingJoinRequests
        if !outgoing.isEmpty {
            GroupSectionLabel(title: GroupScreenCopy.waitingApproval)
            VStack(spacing: 8) {
                ForEach(outgoing) { request in
                    OutgoingRequestRow(request: request, enabled: !store.groupState.actionInFlight, showsWaitingLine: false) {
                        guard let teamID = request.teamId else { return }
                        Task { @MainActor in await store.submitCancelJoinRequest(teamID: teamID) }
                    }
                }
            }
        }
        GroupHubModePicker(selected: mode) { store.switchGroupHubMode($0) }
        switch mode {
        case .find: GroupFindSection(store: store)
        case .code: GroupCodeSection(store: store)
        case .create: GroupCreateSection(store: store)
        }
    }
}

private struct MyGroupRow: View {
    let group: GroupSummary
    let isSelected: Bool
    var badge: Int = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                // 그룹 표지(사진 → 첫 글자 네모). 고른 그룹 표시는 '보는 중' 글자와 배경이 맡는다. 줄이 단추 · 옆에 이름 글자라 숨김.
                GroupPhotoBadge(name: group.name ?? "그룹", url: GroupPhoto.url(path: group.photoPath), size: 28, decorative: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name ?? "그룹")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                    Text(GroupScreenCopy.summaryLine(group))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if badge > 0 { GroupCountBadge(count: badge) }
                if isSelected {
                    Text("보는 중")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(CheckTheme.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(isSelected ? CheckTheme.accent.opacity(0.10) : Color.white.opacity(0.04))
                    .overlay(RoundedRectangle(cornerRadius: 9)
                        .stroke(isSelected ? CheckTheme.accent.opacity(0.35) : CheckTheme.border, lineWidth: 1))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 찾기 · 코드 · 만들기 갈래 고르기(순수 SwiftUI — 시스템 분할 컨트롤은 렌더가 노란 상자다).
private struct GroupHubModePicker: View {
    let selected: GroupHubMode
    let onSelect: (GroupHubMode) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(GroupHubMode.allCases, id: \.self) { mode in
                Button { onSelect(mode) } label: {
                    Text(mode.title)
                        .font(.caption.weight(mode == selected ? .bold : .semibold))
                        .foregroundStyle(mode == selected ? CheckTheme.primaryText : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(mode == selected ? CheckTheme.accent.opacity(0.26) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == selected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(CheckTheme.fieldFill)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(CheckTheme.border, lineWidth: 1))
        )
    }
}

private struct GroupFindSection: View {
    @Bindable var state: GroupStoreState
    let store: WorkTimerStore
    @State private var debounceTask: Task<Void, Never>?

    init(store: WorkTimerStore) {
        self.store = store
        self.state = store.groupState
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupTextField(title: "그룹 이름으로 찾기", icon: "magnifyingglass", text: $state.findDraft)
                .onChange(of: state.findDraft) { _, _ in
                    debounceTask?.cancel()
                    debounceTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(0.5))
                        guard !Task.isCancelled else { return }
                        await store.submitGroupFind()
                    }
                }
                .onDisappear { debounceTask?.cancel() }
            if let reason = store.joinGroupBlockedReason {
                GroupInfoLine(text: reason)
            }
            if state.publicGroups.isEmpty {
                Text(state.publicLoading || !state.publicLoaded ? GroupScreenCopy.findLoading : GroupScreenCopy.findEmpty)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(state.publicGroups) { item in
                        PublicGroupRow(
                            item: item,
                            state: rowState(for: item),
                            enabled: !state.actionInFlight && store.joinGroupBlockedReason == nil,
                            // 이름 가린 남의 줄(이름 null)은 [그룹 이름]을 달지 않는다(CONTRACT §8-3 ④ · §8-5 ③).
                            onReport: item.name != nil && store.offersGroupNameReport(teamID: item.teamId)
                                ? { store.sendGroupReport(.groupName(teamID: item.teamId), reason: $0) } : nil,
                            photoURL: GroupPhoto.url(path: item.photoPath),
                            photoOnReport: store.offersGroupPhotoReport(teamID: item.teamId, photoPath: item.photoPath)
                                ? { store.sendGroupReport(.groupPhoto(teamID: item.teamId), reason: $0) } : nil
                        ) {
                            Task { @MainActor in await store.submitGroupJoinPublic(item.teamId) }
                        }
                    }
                }
                if state.publicNext != nil {
                    GroupSmallButton(title: "더 보기", enabled: !state.publicLoading) {
                        Task { @MainActor in await store.loadPublicGroups(more: true) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func rowState(for item: PublicGroupItem) -> PublicGroupRow.RowState {
        if store.myGroupIDs.contains(item.teamId) { return .member }
        if store.outgoingJoinRequests.contains(where: { $0.teamId == item.teamId }) { return .waiting }
        return item.joinPolicy == .approval ? .request : .join
    }
}

private struct PublicGroupRow: View {
    enum RowState { case join, request, waiting, member }

    let item: PublicGroupItem
    let state: RowState
    var enabled: Bool = true
    /// 우클릭 [그룹 이름 신고하기 ▸ 사유](GR-09). nil 이면 메뉴가 없다(내 그룹 · 문이 닫힘 · 서버에 함수 없음).
    var onReport: ((ContentReportReason) -> Void)? = nil
    /// 그룹 사진 주소(`team_public_list.photo_path` — 0.4.3 그룹 사진 보기). nil 이면 첫 글자 네모(이름 가린 줄은 빈 네모).
    var photoURL: URL? = nil
    /// 우클릭 [그룹 사진 신고 ▸ 사유](0.4.4 — 남의 그룹 · 사진이 보일 때만). nil 이면 그 칸이 없다.
    var photoOnReport: ((ContentReportReason) -> Void)? = nil
    let action: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            // 그룹 표지. 이름 가린 줄도 숨김(CONTRACT §8-7-4 — 사진 신고는 0.4.4 의 우클릭이 맡는다).
            GroupPhotoBadge(name: item.name ?? "", url: photoURL, size: 28, decorative: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name ?? "그룹")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Text(GroupScreenCopy.publicLine(item))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                // 〔GGL §3-2〕 들기 전 한 줄 — 아직 안 든 그룹 줄만(내 그룹 줄은 설정 칸이 말한다).
                if state != .member, let line = MacGameBlocksTakedown.preJoinLine(item.gameBlocks?.keys) {
                    GroupGameBlocksPreJoinLine(text: line)
                }
            }
            Spacer(minLength: 6)
            switch state {
            case .join: GroupSmallButton(title: "들어가기", prominent: true, enabled: enabled, action: action)
            case .request: GroupSmallButton(title: "요청하기", enabled: enabled, action: action)
            case .waiting:
                Text("기다리는 중").font(.caption2.weight(.semibold)).foregroundStyle(CheckTheme.pending)
            case .member:
                Text("든 그룹").font(.caption2.weight(.semibold)).foregroundStyle(CheckTheme.secondaryText)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color.white.opacity(0.04))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(CheckTheme.border, lineWidth: 1))
        )
        .modifier(GroupReportContextMenu(title: GroupReportCopy.groupNameAction, onPick: onReport, photoOnPick: photoOnReport))
    }
}

/// 우클릭 신고 메뉴 — [제목 ▸ 사유 넷]. 사유를 고르는 그 순간이 보내기다(사유 없이 보내는 길이 없다). `onPick` 이 nil 이면 메뉴를 달지 않는다
/// (빈 우클릭 메뉴를 세우지 않는다). 그림에는 아무것도 더하지 않는다 — 우클릭 메뉴는 자리를 차지하지 않는다.
///
/// 0.4.4 그룹 사진(CONTRACT §8-3 ⑨ — 두 칸 꼴): `photoOnPick` 이 있으면 [그룹 이름 신고 ▸] · [그룹 사진 신고 ▸](이름 가린 줄은 사진 칸만).
/// 머리글('무엇을 신고할까요?') 꼴은 쓰지 않는다 — 우클릭 메뉴 머리글이 실기에서 글자로 서는지 확인하지 못해, 어느 맥에서도 글자로 서는
/// 두 칸 꼴 하나만 남겼다(계약이 허락한 꼴 · 설정 줄 팝업 `GroupReportPickPopup` 도 같은 꼴). 사진 칸이 없으면 지금 그대로 한 칸.
struct GroupReportContextMenu: ViewModifier {
    let title: String
    let onPick: ((ContentReportReason) -> Void)?
    /// 그룹 사진 신고(0.4.4). **맨 끝 · 기본값** — 지금 부르는 곳(대화방 글 등)은 그대로 컴파일된다.
    var photoOnPick: ((ContentReportReason) -> Void)? = nil

    func body(content: Content) -> some View {
        if onPick == nil, photoOnPick == nil {
            content
        } else {
            content.contextMenu {
                if let photoOnPick {
                    if let onPick { reasonMenu(GroupPhotoCopy.reportNameItem, onPick) }
                    reasonMenu(GroupPhotoCopy.reportPhotoItem, photoOnPick)
                } else if let onPick {
                    reasonMenu(title, onPick)
                }
            }
        }
    }

    private func reasonMenu(_ title: String, _ pick: @escaping (ContentReportReason) -> Void) -> some View {
        Menu(title) {
            ForEach(ContentReportReason.allCases) { reason in
                Button(reason.label) { pick(reason) }
            }
        }
    }
}

/// 그룹 설정 맨 아래 [이 그룹 신고]의 고르기 — **AppKit 팝업**(SwiftUI `Menu` 는 ImageRenderer 가 노란 상자로 그린다).
/// 사진을 고를 수 있으면 [그룹 이름 신고 ▸] · [그룹 사진 신고 ▸](우클릭과 같은 두 칸 꼴), 이름만이면 고르기 없이 사유 넷이 곧 이름 신고,
/// 사진만이면(그룹장 — §8-7-3) [그룹 사진 신고 ▸] 한 칸. 사유를 고른 순간 보낸다.
enum GroupReportPickPopup {
    enum Choice: Equatable {
        case name(ContentReportReason)
        case photo(ContentReportReason)
    }

    /// 팝업 줄 하나(시험이 읽는다). `title` 이 nil 이면 하위 메뉴 없이 사유가 바로 선다.
    struct Row: Equatable {
        let title: String?
        let choices: [Choice]
    }

    static func rows(name: Bool, photo: Bool) -> [Row] {
        let reasons = ContentReportReason.allCases
        switch (name, photo) {
        case (true, true):
            return [Row(title: GroupPhotoCopy.reportNameItem, choices: reasons.map { .name($0) }),
                    Row(title: GroupPhotoCopy.reportPhotoItem, choices: reasons.map { .photo($0) })]
        case (true, false): return [Row(title: nil, choices: reasons.map { .name($0) })]
        case (false, true): return [Row(title: GroupPhotoCopy.reportPhotoItem, choices: reasons.map { .photo($0) })]
        case (false, false): return []
        }
    }

    static func label(_ choice: Choice) -> String {
        switch choice {
        case .name(let reason), .photo(let reason): return reason.label
        }
    }

    private final class Target: NSObject {
        let choices: [Choice]
        let onSelect: (Choice) -> Void

        init(choices: [Choice], onSelect: @escaping (Choice) -> Void) {
            self.choices = choices
            self.onSelect = onSelect
        }

        @objc func choose(_ sender: NSMenuItem) {
            guard choices.indices.contains(sender.tag) else { return }
            onSelect(choices[sender.tag])
        }
    }

    @MainActor private static var retained: Target?

    @MainActor
    static func present(name: Bool, photo: Bool, onSelect: @escaping (Choice) -> Void) {
        // 시험 실행에서는 띄우지 않는다 — 팝업은 사용자가 고를 때까지 돌아오지 않는다(스위트가 멈춘다).
        guard !CheckPanelVisibility.isRunningTests else { return }
        let rows = rows(name: name, photo: photo)
        guard !rows.isEmpty else { return }
        var choices: [Choice] = []
        var items: [NSMenuItem] = []
        func item(_ choice: Choice) -> NSMenuItem {
            let entry = NSMenuItem(title: label(choice), action: #selector(Target.choose(_:)), keyEquivalent: "")
            entry.tag = choices.count
            choices.append(choice)
            items.append(entry)
            return entry
        }
        let popup = NSMenu()
        popup.autoenablesItems = false
        for row in rows {
            if let title = row.title {
                let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                let sub = NSMenu(title: title)
                sub.autoenablesItems = false
                for choice in row.choices { sub.addItem(item(choice)) }
                entry.submenu = sub
                popup.addItem(entry)
            } else {
                for choice in row.choices { popup.addItem(item(choice)) }
            }
        }
        let target = Target(choices: choices, onSelect: onSelect)
        for entry in items { entry.target = target }
        retained = target
        popup.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

/// 신고 · 그룹에서 내리기 결과 한 줄 — 팝오버 아래쪽에 잠깐 떠 있다가 걷힌다(덧그림이라 창 높이 예산을 바꾸지 않는다).
struct GroupReportToast: View {
    let store: WorkTimerStore

    var body: some View {
        if let notice = store.groupReport.notice {
            HStack(spacing: 7) {
                Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(notice.text)
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(notice.isError ? CheckTheme.danger : CheckTheme.working)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(CheckTheme.background)
                    .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
            )
            .padding(.bottom, 18)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct GroupCodeSection: View {
    @Bindable var state: GroupStoreState
    let store: WorkTimerStore
    @State private var debounceTask: Task<Void, Never>?

    init(store: WorkTimerStore) {
        self.store = store
        self.state = store.groupState
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(GroupScreenCopy.codeHint)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
            GroupTextField(title: GroupScreenCopy.inviteCodeLabel, icon: "key.fill", text: $state.codeDraft,
                           enforcesASCII: true, allowsSpace: false)
                .onChange(of: state.codeDraft) { _, _ in
                    debounceTask?.cancel()
                    debounceTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(0.5))
                        guard !Task.isCancelled else { return }
                        await store.previewInviteDraft()
                    }
                }
                .onDisappear { debounceTask?.cancel() }
            GroupInvitePreviewSlot(preview: state.invitePreview, message: state.invitePreviewMessage)
            // 〔GGL §3-2〕 들기 전 한 줄 — 들어갈 수 있는 미리보기에만(이미 든 그룹 · 실패 줄에는 없다). 고정 높이 칸 아래 따로 선다.
            if let preview = state.invitePreview, preview.canJoin, let line = preview.gameBlocksLine {
                GroupGameBlocksPreJoinLine(text: line)
            }
            if let reason = store.joinGroupBlockedReason, state.invitePreview?.isAlreadyMember != true {
                GroupInfoLine(text: reason)
            }
            if state.invitePreview?.isAlreadyMember == true {
                // 이미 든 그룹(G04b `is_member`) — 들어가기 대신 그 그룹 id 로 연다(만료 · 가득이어도 ok 로 온다). 그룹 수 상한과 무관.
                AuthButton(title: GroupScreenCopy.openJoinedGroup, icon: "arrow.right.circle.fill", prominent: true) {
                    Task { @MainActor in await store.openAlreadyJoinedGroupFromPreview() }
                }
                .disabled(state.actionInFlight)
            } else {
                AuthButton(
                    title: GroupScreenCopy.joinButtonTitle(needsApproval: state.invitePreview?.needsApproval == true),
                    icon: state.invitePreview?.needsApproval == true ? "paperplane.fill" : "person.badge.plus",
                    prominent: true
                ) {
                    Task { @MainActor in await store.submitGroupJoinByCode() }
                }
                .disabled(GroupInviteInput.code(from: state.codeDraft).isEmpty || state.actionInFlight
                          || store.joinGroupBlockedReason != nil)
                .opacity(GroupInviteInput.code(from: state.codeDraft).isEmpty ? 0.55 : 1)
            }
        }
    }
}

/// 코드 미리보기 한 줄(높이 고정 — 입력 중 카드가 튀지 않게, `TeamCodePreviewSlot` 과 같은 규약).
struct GroupInvitePreviewSlot: View {
    let preview: GroupInvitePreview?
    let message: String

    var body: some View {
        HStack(spacing: 6) {
            if let preview, preview.isAlreadyMember {
                // 그룹 표지(옆 글에 "그룹 <이름>"이 보여 숨김).
                GroupPhotoBadge(name: preview.name ?? "그룹", url: preview.photoURL, size: 18, decorative: true)
                Text("\(GroupScreenCopy.alreadyMemberLine) · \(GroupScreenCopy.previewLine(preview))")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            } else if let preview, preview.canJoin {
                GroupPhotoBadge(name: preview.name ?? "그룹", url: preview.photoURL, size: 18, decorative: true)
                Text(GroupScreenCopy.previewLine(preview))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                if preview.needsApproval {
                    Text("승인제")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CheckTheme.pending)
                }
            } else if !message.isEmpty {
                Image(systemName: message == "확인 중" ? "arrow.triangle.2.circlepath" : "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(message)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(slotTint)
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
    }

    private var slotTint: Color {
        if let preview, preview.canJoin || preview.isAlreadyMember { return CheckTheme.working }
        return message == "확인 중" ? CheckTheme.secondaryText : CheckTheme.danger
    }
}

private struct GroupCreateSection: View {
    @Bindable var state: GroupStoreState
    let store: WorkTimerStore

    init(store: WorkTimerStore) {
        self.store = store
        self.state = store.groupState
    }

    private var nameIsEmpty: Bool { state.createName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reason = store.createGroupBlockedReason {
                GroupInfoLine(text: reason)
            } else {
                // 0.4.5 그룹 사진 필수 — 이름 칸 위 사진 줄(사진 문이 열렸을 때만 · 인계 HANDOFF-mac-045 ①).
                if store.groupCreateNeedsPhoto {
                    GroupCreatePhotoRow(store: store)
                }
                GroupTextField(title: "그룹 이름", icon: "person.3.fill", text: $state.createName)
                WeeklyGoalStepper(hours: $state.createGoalHours)
                Text("주간 목표는 그룹원 한 사람이 일주일에 채울 시간이에요")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                GroupToggleRow(title: "공개 그룹", detail: "그룹 찾기에 보여요. 끄면 코드와 링크로만 들어와요",
                               isOn: $state.createPublic)
                GroupToggleRow(title: "승인 받고 들이기", detail: "들어오려는 사람을 그룹장과 부그룹장이 승인해요",
                               isOn: $state.createNeedsApproval)
                if store.groupPhoto.creating {
                    // 만들기 → 사진 올리기가 도는 동안 단추 자리(같은 높이 34 — 칸이 흔들리지 않게).
                    GroupCreateProgressRow()
                } else {
                    AuthButton(title: "그룹 만들기", icon: "flag.fill", prominent: true) {
                        FeedbackReplySend.commitThenSend(slot: .authForm) {
                            Task { @MainActor in await store.submitGroupCreate() }
                        }
                    }
                    // 사진이 없으면 꺼진 꼴이어도 눌린다 — 누르면 사진 줄이 흔들리고 빨갛게 '그룹 사진을 올려 주세요'(공통 §1).
                    .disabled(state.actionInFlight || (nameIsEmpty && !store.groupCreateMissingPhoto))
                    .opacity(store.groupCreateReady ? 1 : 0.55)
                }
                if store.groupCreateNeedsPhoto, !store.groupCreateReady, !store.groupPhoto.creating {
                    Text(GroupPhotoCopy.createHint)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// 만들었어요 카드 — 코드(크게) + 링크(있으면) + [복사] + [확인].
private struct CreatedGroupCodeCard: View {
    let code: String
    let link: String?
    let onConfirm: () -> Void

    @State private var copied = false

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Image(systemName: "party.popper.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(CheckTheme.working)
                // 셋째 판 decl-13 — 제목 한 줄 '그룹이 만들어졌어요 · 이 코드를 알려 주세요'(주소 글 줄 · 아래 안내 줄을 뺌).
                Text(GroupScreenCopy.createdHeadline)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(code)
                .font(.system(size: 28, weight: .heavy, design: .monospaced))
                .foregroundStyle(CheckTheme.primaryText)
                .tracking(4)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(CheckTheme.fieldFill)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(CheckTheme.border, lineWidth: 1))
                )
            HStack(spacing: 8) {
                Button {
                    CheckPasteboard.copy(link ?? code)
                    copied = true
                } label: {
                    Label(copied ? "복사됨" : (link == nil ? "코드 복사" : "링크 복사"), systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.06))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                AuthButton(title: "확인", icon: "checkmark.circle.fill", prominent: true, action: onConfirm)
            }
        }
    }
}

/// 들어왔어요 카드 + '이 그룹에 내 근무가 보여요 [끄기]'(PR-02 — 공개 그룹에 낯선 사람도 내 근무를 본다).
private struct JoinedGroupCard: View {
    let store: WorkTimerStore
    let teamID: String

    var body: some View {
        let group = store.myGroups.first { $0.teamId == teamID }
        let showsWork = GroupPrefField.showWork.isOn(group?.prefs)
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                // 카드 머리 = 들어온 그룹의 표지(바로 아래 제목에 이름이 보여 숨김). 제목 문장 안에는 넣지 않는다(CONTRACT §8-3 ③).
                GroupPhotoBadge(name: group?.name ?? "그룹", url: GroupPhoto.url(path: group?.photoPath), size: 44, decorative: true)
                Text(GroupScreenCopy.joinedTitle(group?.name))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .multilineTextAlignment(.center)
                if let group {
                    Text(GroupScreenCopy.summaryLine(group))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: showsWork ? "eye.fill" : "eye.slash.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(showsWork ? CheckTheme.accent : CheckTheme.secondaryText)
                Text(showsWork ? GroupScreenCopy.joinedVisibleLine : GroupScreenCopy.joinedHiddenLine)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(CheckTheme.primaryText)
                Spacer(minLength: 6)
                if showsWork {
                    GroupSmallButton(title: "끄기", enabled: !store.groupState.actionInFlight) {
                        Task { @MainActor in await store.hideMyWorkInJoinedGroup() }
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(CheckTheme.accent.opacity(0.10))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
            )
            AuthButton(title: "확인", icon: "checkmark.circle.fill", prominent: true) { store.finishGroupResultCard() }
        }
    }
}

// MARK: 설정(고른 그룹)

private struct GroupSettingsContent: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 그룹 사진(0.4.4) — 맨 위. 그룹장 · 부그룹장(소마도 같다 — #d_juIw4xHqPWH9)이고 사진 문이 열렸을 때만.
            if store.showsSelectedGroupPhotoSection {
                GroupPhotoSection(store: store)
            } else if let closed = store.groupPhotoClosedLine {
                // 서버가 사진 쓰기를 닫았다고 답한 뒤(아이폰 1.0.24 와 같은 반응) — 칸은 숨고 실패 한 줄만 남는다.
                Text(closed)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            mySettings
            inviteSection
            if store.canManageSelectedGroupRequests { requestsSection }
            // 셋째 판 4-4-3 ③ — 그룹 관리 · 막은 게임 · 그룹원은 순서 그대로 '제목 · 개수 · ⌄' 한 줄로 접어 두고, 누르면 그 자리에서 펼친다.
            if store.selectedGroup?.adminManaged == true, store.canEditSelectedGroupSettings {
                fold(.admin, title: "그룹 관리") { GroupInfoLine(text: GroupScreenCopy.adminManaged) }
            } else if store.showsSelectedGroupAdminSection {
                fold(.admin, title: "그룹 관리") { GroupAdminSection(store: store) }
            }
            // 〔GGL §3 · 맥 0.4.6〕 '막은 게임' — 스위치가 켜졌고 칸이 온 그룹만. 그룹장 · 부그룹장 = 고르기, 나머지 = 읽기만.
            if store.showsSelectedGroupGameBlocks {
                fold(.gameBlocks, title: GroupScreenCopy.gameBlocksFoldTitle(
                    MacGameBlocksTakedown.namedBlockKeys(store.selectedGroupSavedGameBlocks))) {
                    GroupGameBlocksSection(store: store)
                }
            }
            if store.canManageSelectedGroupRequests {
                fold(.roster, title: GroupScreenCopy.foldTitle("그룹원", count: store.groupManagementRoster.count)) { rosterSection }
            }
            leaveSection
            // 그룹원의 자기 그룹 신고(0.4.4 — CONTRACT §8-5 ② · §8-7-2 ③). 맨 아래 한 줄.
            if store.offersSelectedGroupReport { reportRow }
        }
    }

    /// 접은 칸 하나 — 머리 줄(제목 · 개수 · ⌄) + 펼쳤을 때만 내용.
    private func fold<Content: View>(_ fold: GroupSettingsFold, title: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        let open = store.groupState.openSettingsFolds.contains(fold)
        return VStack(alignment: .leading, spacing: 8) {
            GroupFoldHeader(title: title, isOpen: open) { store.toggleGroupSettingsFold(fold) }
            if open { content() }
        }
    }

    // 내 설정 넷(PR-02 · NT-01 · MS-06) — 대화방 칸은 대화방 문이 열렸을 때만.
    // 셋째 판 4-4-3 ① — 스위치 이름만 두고 설명은 이름의 말풍선 안으로.
    private var mySettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupSectionLabel(title: "내 설정")
            let prefs = store.selectedGroupID.flatMap { store.groupPrefs(for: $0) }
            ForEach(store.shownGroupPrefFields, id: \.self) { field in
                GroupToggleRow(
                    title: field.title,
                    detail: field.detail,
                    isOn: Binding(
                        get: { field.isOn(prefs) },
                        set: { on in Task { @MainActor in await store.setSelectedGroupPref(field, on: on) } }
                    ),
                    detailInTooltip: true
                )
                .disabled(store.groupState.actionInFlight)
            }
        }
    }

    @ViewBuilder
    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupSectionLabel(title: "초대")
            if let code = store.selectedGroupInviteCode {
                InviteCodeInlineRow(code: code, label: GroupScreenCopy.inviteCodeLabel)
                // 셋째 판 4-4-3 ② — 주소 글 줄은 뺐다([링크 복사]가 같은 주소를 복사). 단추 둘은 한 줄에.
                let link = store.selectedGroupInviteLink
                let rotates = store.canManageSelectedGroupRequests
                let confirming = store.groupState.pendingConfirm == .rotateCode
                if link != nil || (rotates && !confirming) {
                    HStack(spacing: 8) {
                        if let link { GroupCopyButton(text: link, title: "링크 복사") }
                        if rotates && !confirming {
                            GroupSmallButton(title: "새 코드로 바꾸기", enabled: !store.groupState.actionInFlight) {
                                store.groupState.pendingConfirm = .rotateCode
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                if rotates && confirming {
                    GroupConfirmRow(store: store, confirm: .rotateCode, name: nil)
                }
            } else {
                GroupInfoLine(text: GroupScreenCopy.codeOnlyForManagers)
            }
        }
    }

    private var requestsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            let requests = store.selectedGroupID.flatMap { store.groupState.joinRequests[$0] } ?? []
            GroupSectionLabel(title: requests.isEmpty ? "가입 요청" : "가입 요청 \(requests.count)")
            if requests.isEmpty {
                Text(GroupScreenCopy.noRequests)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            } else {
                ForEach(requests) { request in
                    HStack(spacing: 9) {
                        CheckAvatarView(name: request.user?.displayName ?? "?", userID: request.user?.userId,
                                        avatarURL: nil, size: 24, characterHint: request.user?.character)
                        Text(request.user?.displayName ?? "알 수 없는 사람")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CheckTheme.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        GroupSmallButton(title: "거절", enabled: !store.groupState.actionInFlight) {
                            Task { @MainActor in await store.submitDecideJoinRequest(requestID: request.requestId, approve: false) }
                        }
                        GroupSmallButton(title: "승인", prominent: true, enabled: !store.groupState.actionInFlight) {
                            Task { @MainActor in await store.submitDecideJoinRequest(requestID: request.requestId, approve: true) }
                        }
                    }
                }
            }
        }
    }

    private var rosterSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(store.groupManagementRoster) { member in
                GroupRosterRow(store: store, member: member)
            }
        }
    }

    private var leaveSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupSectionLabel(title: "나가기")
            // 셋째 판 4-4-3 ④ — 그룹장 안내 두 줄은 늘 띄우지 않고 [그룹 나가기] 확인 창 안으로.
            if store.groupState.pendingConfirm == .leave {
                GroupConfirmRow(store: store, confirm: .leave, name: nil,
                                note: GroupScreenCopy.confirmNote(.leave, isOwner: store.selectedGroupRole == .owner))
            } else {
                GroupDangerButton(title: "그룹 나가기", icon: "rectangle.portrait.and.arrow.right",
                                  enabled: !store.groupState.actionInFlight) {
                    store.groupState.pendingConfirm = .leave
                }
            }
            if store.canEditSelectedGroupSettings, store.selectedGroup?.adminManaged != true {
                if store.groupState.pendingConfirm == .disband {
                    GroupConfirmRow(store: store, confirm: .disband, name: nil)
                } else {
                    GroupDangerButton(title: "그룹 해산", icon: "trash", enabled: !store.groupState.actionInFlight) {
                        store.groupState.pendingConfirm = .disband
                    }
                }
            }
        }
    }
}

extension GroupSettingsContent {
    /// [이 그룹 신고] — 누른 자리에 AppKit 팝업(이름 · 사진 고르기). 보내는 그룹은 누른 때의 고른 그룹.
    fileprivate var reportRow: some View {
        GroupSmallButton(title: GroupReportCopy.groupRowAction, danger: true, enabled: !store.groupReport.sending) {
            guard let teamID = store.selectedGroupID else { return }
            GroupReportPickPopup.present(name: store.offersSelectedGroupNameReport,
                                         photo: store.offersSelectedGroupPhotoReport) { choice in
                switch choice {
                case .name(let reason): store.sendGroupReport(.groupName(teamID: teamID), reason: reason)
                case .photo(let reason): store.sendGroupReport(.groupPhoto(teamID: teamID), reason: reason)
                }
            }
        }
    }
}

private struct GroupAdminSection: View {
    @Bindable var state: GroupStoreState
    let store: WorkTimerStore

    init(store: WorkTimerStore) {
        self.store = store
        self.state = store.groupState
    }

    var body: some View {
        let group = store.selectedGroup
        // 제목('그룹 관리')은 접은 칸 머리 줄이 맡는다(셋째 판 4-4-3 ③).
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                GroupTextField(title: "그룹 이름", icon: "pencil", text: $state.renameDraft)
                let unchanged = state.renameDraft.trimmingCharacters(in: .whitespacesAndNewlines) == (group?.name ?? "")
                GroupSmallButton(title: "바꾸기", prominent: true, enabled: !unchanged && !state.actionInFlight) {
                    Task { @MainActor in await store.submitRenameSelectedGroup() }
                }
            }
            GroupToggleRow(
                title: "공개 그룹", detail: "그룹 찾기에 보여요. 끄면 코드와 링크로만 들어오고 리그에서도 빠져요",
                isOn: Binding(get: { group?.visibility != .private },
                              set: { on in Task { @MainActor in await store.setSelectedGroupPublic(on) } })
            )
            GroupToggleRow(
                title: "승인 받고 들이기", detail: "들어오려는 사람을 그룹장과 부그룹장이 승인해요",
                isOn: Binding(get: { group?.joinPolicy == .approval },
                              set: { on in Task { @MainActor in await store.setSelectedGroupApproval(on) } })
            )
            GroupToggleRow(
                title: "그룹원도 초대 코드 보기", detail: "켜면 그룹원 누구나 코드와 링크를 꺼내 초대해요",
                isOn: Binding(get: { group?.inviteByMembers == true },
                              set: { on in Task { @MainActor in await store.setSelectedGroupInviteByMembers(on) } })
            )
        }
        .disabled(state.actionInFlight)
    }
}

/// 〔GGL §3 · 맥 0.4.6〕 그룹 설정 '막은 게임' 칸. 글자는 안드로이드 판 14 정본(`GameBlockText`) 그대로.
///  - 그룹장 · 부그룹장(운영자 관리 그룹 아님): 안내 · '모두 막기' · §2 열다섯(세 칸씩) · [막은 게임 저장] · 저장 결과 한 줄.
///    '모두 막기'면 낱개는 모두 켠 채 흐리게(풀려면 '모두 막기'를 먼저 끈다). 같은 값이면 저장 단추가 꺼진다(서버를 부르지 않는다).
///  - 그 밖(그룹원 · 운영자 관리 그룹): 요약 한 줄(없음 · 모두 · 이름들) + 그룹원 안내.
struct GroupGameBlocksSection: View {
    /// 고르기 줄 — 공용 목록 차례 그대로, 내린 게임(윷놀이 · 줄다리기 — `MiniGameDuelDoor.hiddenGameBlockKeys`)만 뺀다.
    static var pickableGames: [(key: String, name: String)] {
        GameBlockKey.ordered.filter { !MiniGameDuelDoor.hiddenGameBlockKeys.contains($0.key) }
    }

    let store: WorkTimerStore

    static let columns = 3

    var body: some View {
        // 제목('막은 게임 N')은 접은 칸 머리 줄이 맡는다(셋째 판 4-4-3 ③).
        VStack(alignment: .leading, spacing: 8) {
            if store.canEditSelectedGroupGameBlocks {
                editor
            } else {
                Text(GameBlockText.settingsSummary(MacGameBlocksTakedown.namedBlockKeys(store.selectedGroupSavedGameBlocks)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(GameBlockText.settingsMemberNote)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: store.selectedGroupSavedGameBlocks) {
            // 저장된 값이 바뀌었다(다른 사람이 바꿈 · 다시 읽음) — 그 값에서 다시 시작한다(아이폰 · 안드로이드와 같다).
            store.groupState.gameBlocksDraft = nil
        }
    }

    @ViewBuilder
    private var editor: some View {
        let shown = store.selectedGroupGameBlocksShown
        let allOn = shown.contains(GameBlockKey.all)
        let busy = store.groupState.actionInFlight
        Text(GameBlockText.settingsLeaderNote)
            .font(.caption2)
            .foregroundStyle(CheckTheme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        GroupGameBlockCheck(title: GameBlockText.settingsAll, detail: GameBlockText.settingsAllDetail,
                            checked: allOn, enabled: !busy) {
            store.toggleSelectedGroupGameBlocksAll()
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .leading), count: Self.columns),
                  alignment: .leading, spacing: 4) {
            ForEach(Self.pickableGames, id: \.key) { item in
                GroupGameBlockCheck(title: item.name, detail: nil, checked: allOn || shown.contains(item.key),
                                    enabled: !busy && !allOn) {
                    store.toggleSelectedGroupGameBlock(item.key)
                }
            }
        }
        HStack(spacing: 8) {
            if let notice = store.groupState.gameBlocksNotice {
                Text(notice)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(notice == GameBlockText.saved ? CheckTheme.working : CheckTheme.danger)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            GroupSmallButton(title: GameBlockText.settingsSave, prominent: true, enabled: store.canSaveSelectedGroupGameBlocks) {
                Task { @MainActor in await store.saveSelectedGroupGameBlocks() }
            }
        }
    }
}

/// 〔GGL §3-2〕 들기 전 한 줄 — 자물쇠 + "오목·체스 게임을 막아 둔 그룹이에요"(미리보기 · 공개 목록 · 보낸 요청 같은 꼴).
struct GroupGameBlocksPreJoinLine: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold))
            Text(text).font(.caption2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(CheckTheme.secondaryText)
        .accessibilityElement(children: .combine)
    }
}

/// '막은 게임' 한 줄(체크 동그라미 + 이름). 줄 전체가 누름 자리 · 흐린 줄은 안 눌린다.
private struct GroupGameBlockCheck: View {
    let title: String
    let detail: String?
    let checked: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(checked ? CheckTheme.accent : CheckTheme.secondaryText)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption.weight(detail == nil ? .regular : .semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if let detail {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 22)
            .opacity(enabled ? 1 : MiniGameLockBadge.lockedOpacity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(checked ? [.isSelected] : [])
    }
}

private struct GroupRosterRow: View {
    let store: WorkTimerStore
    let member: GroupBoardMember

    var body: some View {
        let actions = store.groupMemberActions(for: member)
        let expanded = store.groupState.expandedMemberID == member.userId && !actions.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            // 왼쪽(얼굴 · 이름 · '나' · 역할)은 사람 프로필 카드 열기, 오른쪽 chevron 은 따로 둔 관리 단추 펼치기(2026-12-05 인계 3-2 —
            // 단추 안에 단추를 넣지 않는다). 펼친 줄은 그대로다.
            HStack(spacing: 9) {
                Button {
                    store.openPersonProfile(
                        userID: member.userId, at: .screen(store.personProfileCurrentGroupReturn),
                        seed: PersonProfileSeed(name: member.displayName, avatarURL: member.avatarUrl.flatMap(URL.init(string:)),
                                                character: member.character)
                    )
                } label: {
                    HStack(spacing: 9) {
                        CheckAvatarView(name: member.displayName ?? "?", userID: member.userId,
                                        avatarURL: member.avatarUrl.flatMap(URL.init(string:)), size: 24,
                                        characterHint: member.character)
                        Text(member.displayName ?? "알 수 없는 사람")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CheckTheme.primaryText)
                            .lineLimit(1)
                        if member.userId == store.session?.userID {
                            Text("나").font(.caption2.weight(.bold)).foregroundStyle(CheckTheme.accent)
                        }
                        Spacer(minLength: 6)
                        GroupRoleChip(role: member.role)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(PersonProfileCopy.openProfile(member.displayName ?? "알 수 없는 사람"))
                if !actions.isEmpty {
                    Button {
                        store.toggleGroupMemberRow(member.userId)
                    } label: {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .frame(width: 16, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "관리 단추 접기" : "관리 단추 펼치기")
                }
            }
            if expanded {
                if let confirm = store.groupState.pendingConfirm, confirm == .kick(userID: member.userId)
                    || confirm == .transfer(userID: member.userId) {
                    GroupConfirmRow(store: store, confirm: confirm, name: member.displayName)
                } else {
                    HStack(spacing: 6) {
                        ForEach(actions, id: \.self) { action in
                            GroupSmallButton(title: action.title, danger: action == .kick,
                                             enabled: !store.groupState.actionInFlight) {
                                Task { @MainActor in await store.performGroupMemberAction(action, userID: member.userId) }
                            }
                        }
                    }
                    .padding(.leading, 33)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// 한 번 더 묻는 줄 — 문장 + [취소] [확인].
private struct GroupConfirmRow: View {
    let store: WorkTimerStore
    let confirm: GroupConfirm
    let name: String?
    /// 확인 창 안 안내(그룹장의 나가기 — 셋째 판 4-4-3 ④). nil 이면 줄 없음.
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(GroupScreenCopy.confirmTitle(confirm, name: name))
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                GroupSmallButton(title: "취소", enabled: true) { store.cancelPendingGroupAction() }
                GroupSmallButton(title: GroupScreenCopy.confirmButton(confirm), danger: confirm != .rotateCode,
                                 prominent: confirm == .rotateCode, enabled: !store.groupState.actionInFlight) {
                    Task { @MainActor in await store.confirmPendingGroupAction() }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(CheckTheme.danger.opacity(confirm == .rotateCode ? 0.0 : 0.08))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .stroke(confirm == .rotateCode ? CheckTheme.border : CheckTheme.danger.opacity(0.45), lineWidth: 1))
        )
    }
}

// MARK: - 작은 조각

struct GroupSectionLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(CheckTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GroupRoleChip: View {
    let role: GroupRole?

    var body: some View {
        let tint: Color = role == .owner ? CheckTheme.pending : (role == .deputy ? CheckTheme.accent : CheckTheme.secondaryText)
        Text(GroupScreenCopy.roleLabel(role))
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(Capsule().fill(tint.opacity(0.16)))
            .fixedSize()
    }
}

/// 설정 스위치 한 줄(제목 + 한 줄 설명 + 스위치) — 설정 창과 같은 그림(`CheckSettingsToggleStyle`), 팝오버 폭에 맞춘 글자.
struct GroupToggleRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    /// 참이면 설명 줄을 그리지 않고 이름의 말풍선에 넣는다(셋째 판 4-4-3 ① — 그룹 설정 '내 설정' 넷).
    var detailInTooltip: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Toggle(isOn: $isOn) {
            if detailInTooltip {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .checkTooltip(detail)
                    .accessibilityHint(detail)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .toggleStyle(CheckSettingsToggleStyle(reduceMotion: reduceMotion))
    }
}

/// 접은 칸 머리 한 줄 — '제목 · 개수 · ⌄'(셋째 판 4-4-3 ③ · 시안 .fold). 줄 전체가 단추, 펼치면 ⌃.
private struct GroupFoldHeader: View {
    let title: String
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .padding(.trailing, 4)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 시안처럼 머리 줄 사이가 여느 칸 사이(14)와 같게 — 누르는 자리는 24pt 그대로.
        .padding(.vertical, -5.5)
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? "펼침" : "접힘")
    }
}

struct GroupSmallButton: View {
    let title: String
    var danger: Bool = false
    var prominent: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(background))
                .fixedSize()
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    private var foreground: Color {
        if prominent { return .white }
        return danger ? CheckTheme.danger : CheckTheme.accent
    }

    private var background: Color {
        if prominent { return CheckTheme.accent.opacity(0.85) }
        return (danger ? CheckTheme.danger : CheckTheme.accent).opacity(0.16)
    }
}

private struct GroupDangerButton: View {
    let title: String
    let icon: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.danger)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(CheckTheme.danger.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.danger.opacity(0.45), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

private struct GroupCopyButton: View {
    let text: String
    let title: String
    @State private var copied = false

    var body: some View {
        GroupSmallButton(title: copied ? "복사됨" : title) {
            CheckPasteboard.copy(text)
            copied = true
        }
    }
}

struct GroupInfoLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(CheckTheme.secondaryText)
    }
}

/// 마지막 그룹 쓰기의 결과 한 줄 — 승인 대기는 주황(기다림), 거절 · 실패는 빨강.
struct GroupResultLine: View {
    let result: GroupActionResult

    var body: some View {
        if let message = result.message, !message.isEmpty {
            let waiting = result == .requested
            HStack(spacing: 7) {
                Image(systemName: waiting ? "hourglass" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(message)
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(waiting ? CheckTheme.pending : CheckTheme.danger)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill((waiting ? CheckTheme.pending : CheckTheme.danger).opacity(0.12))
            )
        }
    }
}
