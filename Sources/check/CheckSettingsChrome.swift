import AppKit
import CheckCore
import SwiftUI

// MARK: - 설정 창 왼쪽 목차 · 흑연 유리 (맥 0.4.5)
//
// 근거: 대표 결재 #d_RGxBcjgxt1Qg "왼쪽 목차 창으로"(680×480 · 흑연 유리 · 여섯 칸), 판은 #d_3pUOhGInHGC5 "0.4.5에 같이 넣기".
// 화면 정본: `.claude/mac-settings-1207/mac-settings-a-detail.html` · 그림 `shots-detail/1~15.png` · 인계 `HANDOFF-A.md`.
// 이 파일은 칸 이름 · 치수 · 색 · 유리 면 · 목차만 쥔다. 칸 안의 줄(스위치 · 입력칸 · 확인)은 `CheckSettingsView.swift` 가 그린다.
//
// ★ 앱은 어두운 외관 하나다(창이 `.darkAqua` 로 못 박힌다). 대표 상시 규칙 #r_HxsSbcUerv2o — 밝은 모드가 생겨도 바뀌는 것은
//   아래 색 값뿐이고 칸 · 줄의 자리 · 차례 · 글은 그대로다. 그래서 색은 전부 `SettingsLook` 한 곳에서만 읽는다.

/// 왼쪽 목차의 여섯 칸. 차례가 곧 목차 차례다.
enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case profile
    case work
    case rank
    case ai
    case account
    case iphone

    var id: String { rawValue }

    /// 칸 제목(목차 글 · 오른쪽 머리 글이 같다).
    var title: String {
        switch self {
        case .profile: return "프로필"
        case .work: return "근무"
        case .rank: return "순위 공개"
        case .ai: return "AI"
        case .account: return "차단 · 계정"
        // 0.4.9(기능 조사 21 · #d_bjulQAWRXGu3): 아이폰 QR 옆에 안드로이드 QR 이 서서 칸 이름이 '폰 앱'이 됐다. 칸 자리 · 짜임은 그대로.
        case .iphone: return "폰 앱 · 약관"
        }
    }

    /// 목차 아이콘(SF Symbols). 프로필은 목차 맨 위 '나' 줄이 대신한다.
    var symbol: String {
        switch self {
        case .profile: return "person.crop.circle"
        case .work: return "clock"
        case .rank: return "eye"
        case .ai: return "sparkles"
        case .account: return "shield"
        case .iphone: return "iphone"
        }
    }

    /// 로그인해야 뜻이 있는 칸(서버가 있어야 하는 칸). 로그인 전에는 목차에서 흐리게 두고 누를 수 없다.
    var needsSession: Bool {
        switch self {
        case .rank, .account: return true
        case .profile, .work, .ai, .iphone: return false
        }
    }
}

/// 칸 안에서 들어가는 화면. 오른쪽 자리만 바뀌고 목차는 그대로다. 위 ‹ 로 돌아간다.
enum SettingsSubpage: Equatable, Sendable {
    /// AI › 다른 기기 · 서버 연결(홈브루 · DMG 판).
    case remoteScanner
    /// 차단 · 계정 › 계정 삭제(로그인한 사람). 그룹 동의 덮개도 같은 화면을 쓴다.
    case accountDeletion
    /// 차단 · 계정 › 로그인한 기기(A45 12-08).
    case signedInDevices
    /// 근무 › 내 주간 목표(A48 12-08).
    case weeklyGoal
}

extension WorkTimerStore {
    /// 지금 오른쪽에 선 하위 화면. 깃발 둘(원격 · 계정 삭제)에서 읽는다 — 깃발은 스토어 로직(삭제 왕복 · 연결 코드)이 쥐고 있어서
    /// 따로 저장하면 두 원천이 갈린다.
    var settingsSubpage: SettingsSubpage? {
        if showsAccountDeletionInSettings { return .accountDeletion }
        if showsSignedInDevicesInSettings { return .signedInDevices }
        if showsWeeklyGoalInSettings { return .weeklyGoal }
        if showsRemoteScannerInSettings { return .remoteScanner }
        return nil
    }

    /// 목차를 눌렀다. 로그인 전에 서버 칸은 열지 않는다. 하위 화면은 닫는다(칸을 옮기면 칸 첫 화면부터).
    func selectSettingsPane(_ pane: SettingsPane) {
        guard !pane.needsSession || session != nil else { return }
        if settingsSubpage != nil { closeSettingsSubpages() }
        if settingsPane != pane { settingsPane = pane }
        if pane == .account {
            openBlockedPeopleSettings()
            // A45(12-08): '로그인한 기기 · N대' 줄은 목록을 받은 뒤에만 선다 — 이 칸을 열 때 한 번 묻는다.
            loadSignedInDevices()
        }
        // A48(12-08): '내 주간 목표' 줄은 응답을 받은 뒤에만 선다 — 근무 칸을 열 때, 아직 못 받았으면 한 번.
        if pane == .work, personalWeeklyGoal == nil { loadPersonalWeeklyGoal() }
    }

    /// 하위 화면 둘을 닫는다(창을 열 때 · 닫을 때 · 칸을 옮길 때).
    func closeSettingsSubpages() {
        closeRemoteScannerSettings()
        closeAccountDeletionSettings()
        closeSignedInDevicesSettings()
        closeWeeklyGoalSettings()
    }
}

/// 설정 창의 치수와 색. **강조색은 `accent` 한 자리**다 — 바꿀 날이 오면 이 값만 바꾼다(인계 §4).
enum SettingsLook {
    // ── 창 · 자리 ──
    static let windowSize = CGSize(width: 680, height: 480)
    static let sidebarWidth: CGFloat = 196
    static let sidebarMargin: CGFloat = 8
    /// 오른쪽 칸 안쪽 여백(위 · 옆 · 아래).
    static let paneTop: CGFloat = 24
    static let paneSide: CGFloat = 26
    static let paneBottom: CGFloat = 24
    /// 칸 글이 놓이는 폭: 680 − 목차(8 + 196) − 양옆 26×2 = 424.
    static var paneContentWidth: CGFloat { windowSize.width - sidebarMargin - sidebarWidth - paneSide * 2 }
    /// 칸 높이 계약: 480 − 위아래 24×2 = **432**. 칸마다 가장 높은 상태가 이 안에 든다(스크롤 없음 — 차단 목록 여섯 명 넘을 때만 예외).
    static var paneHeightBudget: CGFloat { windowSize.height - paneTop - paneBottom }

    static let rowHeight: CGFloat = 44
    static let rowSide: CGFloat = 14
    static let groupRadius: CGFloat = 12
    static let groupGap: CGFloat = 12
    static let titleGap: CGFloat = 14
    static let fieldWidth: CGFloat = 250
    static let fieldHeight: CGFloat = 28

    // ── 색 ──
    /// 강조색 하나. 모바일 디자인 방향 결재 #d_YPZvkdjdFjHE 답 "A 밤 유리로, 강조색은 라벤더"(12-07) — `BRIEF.md` 의 라벤더 #C9B8FF.
    static let accent = Color(settingsHex: 0xC9B8FF)
    static let background = Color(settingsHex: 0x141517)
    static let primaryText = Color(settingsHex: 0xF1F1F3)
    static let secondaryText = Color(settingsHex: 0x9C9DA5)
    static let navText = Color(settingsHex: 0xC3C4CA)
    static let buttonText = Color(settingsHex: 0xD7D8DD)
    static let hairline = Color.white.opacity(0.065)
    static let ok = Color(settingsHex: 0x7BE3B8)
    static let warn = Color(settingsHex: 0xFFC46B)
    static let error = Color(settingsHex: 0xFF8A80)
    /// 위험 단추 첫 단계(테두리형)와 되돌릴 수 없는 마지막 단계(채움).
    static let dangerOutline = Color(settingsHex: 0xFF8A70)
    static let dangerOutlineText = Color(settingsHex: 0xFFB3A1)
    static let dangerFill = Color(settingsHex: 0xE5534B)
    /// 표지 둘(소마만 · 관리자만).
    static let tagSoma = Color(settingsHex: 0xA8ECFF)
    static let tagAdmin = Color(settingsHex: 0xFFC46B)

    // ── 글자 ──
    static let titleFont = Font.system(size: 20, weight: .semibold)
    static let rowFont = Font.system(size: 13)
    static let smallFont = Font.system(size: 11.5)
    static let buttonFont = Font.system(size: 12)
}

extension Color {
    /// 0xRRGGBB → Color(설정 창 색표 전용).
    init(settingsHex hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - 유리 면

/// 흑연 유리 면(html `.glass`). 아주 옅은 흰 막 + 위에서 비스듬히 밝아지는 1pt 테두리 + 아래 그림자.
struct SettingsGlass: ViewModifier {
    var radius: CGFloat = SettingsLook.groupRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(Color.white.opacity(0.045))
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.40), location: 0),
                                    .init(color: .white.opacity(0.15), location: 0.12),
                                    .init(color: .white.opacity(0.06), location: 0.38),
                                    .init(color: .white.opacity(0.045), location: 0.70),
                                    .init(color: .white.opacity(0.16), location: 1),
                                ],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                    )
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            }
    }
}

extension View {
    func settingsGlass(radius: CGFloat = SettingsLook.groupRadius) -> some View {
        modifier(SettingsGlass(radius: radius))
    }
}

/// 묶음 하나(유리 카드). 안의 줄 사이에는 `SettingsHairline()` 을 직접 넣는다 — 줄이 조건에 따라 생기고 사라져서다.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .settingsGlass()
    }
}

/// 줄 사이 머리카락 선(좌우 14 들임).
struct SettingsHairline: View {
    var body: some View {
        Rectangle()
            .fill(SettingsLook.hairline)
            .frame(height: 1)
            .padding(.horizontal, SettingsLook.rowSide)
            .accessibilityHidden(true)
    }
}

/// 묶음 위 작은 머리 글(html `.gh`) — 예: '차단한 사람 2 (?)' · '계정'.
struct SettingsGroupHeader: View {
    let title: String
    var tip: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SettingsLook.secondaryText)
            if let tip { SettingsTipMark(tip: tip) }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 6)
    }
}

/// (?) 표 — 설명 글은 여기 말풍선으로 옮겼다(인계 §3). 접근성 힌트는 부르는 줄이 따로 단다.
struct SettingsTipMark: View {
    let tip: String

    var body: some View {
        Text("?")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(SettingsLook.secondaryText)
            .frame(width: 15, height: 15)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            .contentShape(Circle())
            .checkTooltip(tip)
            .accessibilityHidden(true)
    }
}

/// 줄 왼쪽 이름(13pt) + (?) 표.
struct SettingsRowLabel: View {
    let title: String
    var tip: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(SettingsLook.rowFont)
                .foregroundStyle(SettingsLook.primaryText)
                .lineLimit(1)
            if let tip { SettingsTipMark(tip: tip) }
        }
    }
}

/// 작은 표지(소마만 · 관리자만).
struct SettingsTag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .frame(height: 16)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }
}

extension View {
    /// 묶음 안 한 줄: 좌우 14 · 최소 44(html `.ar`). 안내 줄이 붙는 줄은 위아래 여백을 준다(html `.ar.st`).
    func settingsRow(vertical: CGFloat = 0) -> some View {
        padding(.horizontal, SettingsLook.rowSide)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, minHeight: SettingsLook.rowHeight, alignment: .leading)
    }
}

// MARK: - 단추 · 스위치

/// 유리 알약 단추(html `.gb`) — 기본으로 · 취소 · 차단 해제 · 복사 · 끊기 등.
struct SettingsPillButton: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(SettingsLook.buttonFont)
                .foregroundStyle(SettingsLook.buttonText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(
                    Capsule().fill(Color.white.opacity(0.07))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// 채움 알약 단추 — 강조(저장 · 차단 해제 확인) 또는 위험 마지막 단계(되돌리기 · 영구 삭제).
struct SettingsFilledButton: View {
    let title: String
    var fill: Color = SettingsLook.accent
    var textColor: Color = SettingsLook.background
    var enabled: Bool = true
    var height: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 13)
                .frame(height: height)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// 테두리형 위험 단추(첫 단계) — 계정 삭제….
struct SettingsDangerOutlineButton: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(SettingsLook.buttonFont)
                .foregroundStyle(SettingsLook.dangerOutlineText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(SettingsLook.dangerOutline, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// 설정 창 스위치(32×19 · 켜면 강조색). 팝오버의 큰 스위치(`CheckSwitchTrack`)와 따로 둔다.
struct SettingsSwitchTrack: View {
    let isOn: Bool
    var reduceMotion: Bool = false

    static let width: CGFloat = 32
    static let height: CGFloat = 19
    static let knob: CGFloat = 15

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? SettingsLook.accent : Color.white.opacity(0.16))
            Circle()
                .fill(isOn ? Color.white : SettingsLook.navText)
                .frame(width: Self.knob, height: Self.knob)
                .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
                .padding(2)
        }
        .frame(width: Self.width, height: Self.height)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8), value: isOn)
    }
}

/// 스위치 줄의 Toggle 모양. 이름(라벨)은 왼쪽, 스위치는 오른쪽 — 줄 전체가 한 접근성 요소다.
struct SettingsToggleStyle: ToggleStyle {
    var reduceMotion: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                configuration.isOn.toggle()
            } label: {
                SettingsSwitchTrack(isOn: configuration.isOn, reduceMotion: reduceMotion)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits([.isButton, .isToggle])
        .accessibilityValue(configuration.isOn ? "켜짐" : "꺼짐")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

// MARK: - 왼쪽 목차

struct SettingsSidebar: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            meRow
                .padding(.bottom, 10)
            ForEach(SettingsPane.allCases.filter { $0 != .profile }) { pane in
                navRow(pane)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 40)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(width: SettingsLook.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .settingsGlass()
        .padding([.top, .leading, .bottom], SettingsLook.sidebarMargin)
    }

    private var meRow: some View {
        let selected = store.settingsPane == .profile
        let signedIn = store.session != nil
        return Button {
            store.selectSettingsPane(.profile)
        } label: {
            HStack(spacing: 9) {
                if signedIn {
                    CheckAvatarView(
                        name: store.displayName,
                        userID: store.session?.userID,
                        avatarURL: store.settingsMyAvatarURL,
                        size: 34
                    )
                } else {
                    Image(systemName: "person")
                        .font(.system(size: 14))
                        .foregroundStyle(SettingsLook.navText)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(settingsHex: 0x26272B)))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(signedIn ? store.displayName : "로그인 전")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsLook.primaryText)
                        .lineLimit(1)
                    let sub = signedIn ? (store.myStatusMessage ?? "") : "팝오버에서 로그인"
                    if !sub.isEmpty {
                        Text(sub)
                            .font(.system(size: 11))
                            .foregroundStyle(SettingsLook.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(SettingsPane.profile.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func navRow(_ pane: SettingsPane) -> some View {
        let selected = store.settingsPane == pane
        let enabled = !pane.needsSession || store.session != nil
        return Button {
            store.selectSettingsPane(pane)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: pane.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? SettingsLook.accent : SettingsLook.secondaryText)
                    .frame(width: 18)
                Text(pane.title)
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? SettingsLook.primaryText : SettingsLook.navText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(pane.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func selectionBackground(_ selected: Bool) -> some View {
        if selected {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                        .mask(alignment: .top) { Rectangle().frame(height: 2) }
                }
        }
    }
}

extension WorkTimerStore {
    /// 목차 맨 위 '나' 줄의 사진 주소(그룹원 목록의 내 줄에서 읽는다 — 따로 받지 않는다).
    var settingsMyAvatarURL: URL? {
        guard let me = session?.userID else { return nil }
        return teamMembers.first { $0.id == me }?.avatarURL
    }
}

/// 하위 화면 머리 줄(html `.subh`): ‹ 둥근 단추 + 칸 제목 크기의 제목.
struct SettingsSubpageHeader: View {
    let title: String
    var backHelp: String = "돌아가기"
    var backEnabled: Bool = true
    let back: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SettingsLook.buttonText)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(Color.white.opacity(0.07))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(!backEnabled)
            .opacity(backEnabled ? 1 : 0.5)
            .checkTooltip(backHelp)
            .accessibilityLabel(backHelp)
            Text(title)
                .font(SettingsLook.titleFont)
                .foregroundStyle(SettingsLook.primaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 칩 흐름 배치

/// 칩을 왼쪽부터 놓다가 폭이 모자라면 다음 줄로 넘긴다(계정 삭제 '지워지는 것' 칩). 줄 사이 · 칩 사이 간격은 같다.
struct SettingsChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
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
