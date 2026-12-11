import AppKit
import SwiftUI
import CheckCore

// 〔윷놀이 · 줄다리기 새 로비 12-11 — 대표 결재 #d_SsvLtxgNl7Wz "이 시안대로 세 기기에 만들기"〕 맥 창 로비 부품.
// 폰 로비 틀(새 디자인 4단계 §2-2 · 아이폰 GamesLobbyFrame)과 같은 부품 · 같은 순서를 창 폭에 맞춰 두 열로 놓는다:
// 왼쪽 = 그림 띠 · 받은 신청/초대 · (보낸 신청) · 연습 / 오른쪽 = 상대 · 방 · 순위. 글은 코어 `YutTugLobbyText` 한 표(폰과 같은 글).
// 두 모드는 색만 다르다(대표 #r_HxsSbcUerv2o) — 색은 `YutTugLobbyColors` 한 곳.

enum YutTugLobbyColors {
    static let card = TugPalette.dyn(0xFFFFFF, 0x262833, alpha: 0.86, darkAlpha: 1)
    static let edge = TugPalette.dyn(0x241F30, 0xFFFFFF, alpha: 0.06, darkAlpha: 0.08)
    static let separator = TugPalette.dyn(0x241F30, 0xFFFFFF, alpha: 0.08, darkAlpha: 0.08)
    static let label = TugPalette.label
    static let label2 = TugPalette.label2
    static let label3 = TugPalette.dyn(0x241F30, 0xFFFFFF, alpha: 0.42, darkAlpha: 0.38)
    static let accent = TugPalette.dyn(0x6346C4, 0xC9B8FF)
    static let tint = TugPalette.dyn(0x6346C4, 0xC9B8FF, alpha: 0.10, darkAlpha: 0.14)
    static let tintEdge = TugPalette.dyn(0x6346C4, 0xC9B8FF, alpha: 0.20, darkAlpha: 0.24)
    static let fill = TugPalette.dyn(0x241F30, 0xFFFFFF, alpha: 0.06, darkAlpha: 0.08)
    static let tabPill = TugPalette.dyn(0xE4DCF6, 0xFFFFFF, alpha: 1, darkAlpha: 0.12)
    static let primary = TugPalette.dyn(0xC9B8FF, 0xC9B8FF)
    static let primaryInk = TugPalette.dyn(0x2A2244, 0x221C38)
    static let working = TugPalette.dyn(0x2FA97A, 0x6BD6A8)
    static let mine = TugPalette.dyn(0x6346C4, 0xFFFFFF, alpha: 0.06, darkAlpha: 0.05)
    static let chip = Color(red: 30 / 255, green: 32 / 255, blue: 42 / 255).opacity(0.72)
}

// MARK: 머리 · 칸 머리 · 카드

/// 로비 머리: 게임 이름 + 오른쪽 책(규칙 — 누르면 규칙 목록이 뜬다). 판 화면 머리는 확인받은 그대로 둔다.
struct YutTugLobbyHeader: View {
    let title: String
    var subtitle: String? = nil
    let rulesTitle: String
    let rules: [String]
    var notice: String? = nil
    @State private var showsRules = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 18, weight: .bold, design: .rounded))
                if let subtitle {
                    Text(subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2).monospacedDigit()
                }
            }
            Spacer()
            if let notice {
                Text(notice).font(.system(size: 13, weight: .medium)).foregroundStyle(TugPalette.highlight).lineLimit(1)
            }
            Button { showsRules = true } label: {
                Image(systemName: "book")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(YutTugLobbyColors.fill))
                    .overlay(Circle().strokeBorder(YutTugLobbyColors.edge))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(rulesTitle))
            .popover(isPresented: $showsRules, arrowEdge: .bottom) { YutTugRulesList(title: rulesTitle, lines: rules) }
        }
        .frame(height: 34)
    }
}

/// 규칙 목록(머리 책) — 번호 원 + 글(폰 규칙 시트와 같은 꼴).
struct YutTugRulesList: View {
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 15, weight: .bold))
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)").font(.system(size: 11, weight: .bold)).monospacedDigit()
                        .foregroundStyle(YutTugLobbyColors.accent)
                        .frame(width: 20, height: 20).background(Circle().fill(YutTugLobbyColors.tint))
                    Text(line).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
    }
}

/// 칸 머리: 제목 13/600 `label2` + 오른쪽 보조 글 또는 글 단추('+ 방 만들기').
struct YutTugSectionHead<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(YutTugLobbyColors.label2)
            Spacer()
            trailing
        }
        .padding(.horizontal, 4)
    }
}

extension YutTugSectionHead where Trailing == Text {
    init(_ title: String, note: String?) {
        self.title = title
        self.trailing = Text(note ?? "").font(.system(size: 13, weight: .medium)).foregroundStyle(YutTugLobbyColors.label3)
    }
}

/// 한 카드 안 줄 묶음(모서리 20 · 테 · 줄 사이 머리카락 선은 줄이 그린다).
struct YutTugCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(YutTugLobbyColors.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(YutTugLobbyColors.edge))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// 줄 사이 선(글자 시작에서).
struct YutTugRowDivider: View {
    var inset: CGFloat = 14 + 40 + 12

    var body: some View {
        Rectangle().fill(YutTugLobbyColors.separator).frame(height: 1).padding(.leading, inset)
    }
}

// MARK: 단추

/// 알약 단추 — 주(라벤더 채움) · 틴트(옅은 라벤더 + 테) · 회색. 꺼지면 회색 바탕 + 흐린 글.
struct YutTugPill: View {
    enum Kind { case primary, tinted, gray }
    let title: String
    var kind: Kind = .tinted
    var enabled = true
    var wide = false
    var height: CGFloat = 30
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: height >= 40 ? 14 : 13, weight: .semibold))
                .foregroundStyle(ink)
                .padding(.horizontal, 14)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: height)
                .background(Capsule().fill(fill))
                .overlay(Capsule().strokeBorder(edge))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .fixedSize(horizontal: !wide, vertical: false)
    }

    private var fill: Color {
        guard enabled else { return YutTugLobbyColors.fill }
        switch kind {
        case .primary: return YutTugLobbyColors.primary
        case .tinted: return YutTugLobbyColors.tint
        case .gray: return YutTugLobbyColors.fill
        }
    }
    private var edge: Color {
        guard enabled else { return .clear }
        switch kind {
        case .primary: return .clear
        case .tinted: return YutTugLobbyColors.tintEdge
        case .gray: return YutTugLobbyColors.edge
        }
    }
    private var ink: Color {
        guard enabled else { return YutTugLobbyColors.label3 }
        switch kind {
        case .primary: return YutTugLobbyColors.primaryInk
        case .tinted: return YutTugLobbyColors.accent
        case .gray: return YutTugLobbyColors.label
        }
    }
}

// MARK: 그림 띠

/// 로비 맨 위 게임 그림 띠: 높이 132 · 모서리 24 · 바탕 = 그 게임 칸 그림의 단색 바탕 · 그림(정사각)은 오른쪽 끝(서버 `game-art/hub/<게임>.webp`,
/// 없으면 바탕만) · 왼쪽 아래 유리 딱지 = 내 전적 · 내 루비(없으면 '루비 없이 하는 게임' 같은 한 마디).
struct YutTugLobbyBand: View {
    let art: GamesYutTugArt.Kind
    let backdrop: UInt32
    let record: String?
    var ruby: Int? = nil
    var note: String? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            Rectangle().fill(Color(red: Double((backdrop >> 16) & 0xFF) / 255, green: Double((backdrop >> 8) & 0xFF) / 255,
                                   blue: Double(backdrop & 0xFF) / 255))
            if let image = GamesYutTugArt.shared.image(art) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
                        .frame(width: 132, height: 132).clipped()
                }
            }
            HStack(spacing: 6) {
                if let record { chip { Text(record) } }
                if let ruby {
                    chip {
                        HStack(spacing: 4) {
                            RubyIcon(size: 13)
                            Text(ruby.formatted()).monospacedDigit()
                        }
                    }
                }
                if let note { chip { Text(note) } }
            }
            .padding(12)
        }
        .frame(height: 132)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.10)))
        .accessibilityElement(children: .combine)
    }

    private func chip(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 9)
            .frame(minHeight: 24)
            .background(Capsule().fill(YutTugLobbyColors.chip))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
    }
}

// MARK: 줄

/// 사람 · 방 한 줄: 얼굴 40 · 이름(+ '나') · 둘째 줄(근무 중이면 초록 점 + 초록 글) · 오른쪽 단추.
struct YutTugPersonRow<Trailing: View>: View {
    let name: String
    let userID: String?
    var avatarURL: URL? = nil
    var character: String? = nil
    var isMe = false
    let line: String
    /// 신청 줄의 판돈 — 있으면 둘째 줄 앞에 루비 그림 + 숫자(폰 `GamesStakeLine` 꼴). 0 이하 · nil 이면 글만.
    var stake: Int? = nil
    var working = false
    var dimmed = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                CheckAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: 40, characterHint: character)
                if working {
                    Circle().fill(YutTugLobbyColors.working).frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(YutTugLobbyColors.card, lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if isMe {
                        Text(TugNoticeText.me).font(.system(size: 11, weight: .semibold)).foregroundStyle(YutTugLobbyColors.accent)
                            .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(YutTugLobbyColors.tint))
                    }
                }
                HStack(spacing: 5) {
                    if working { Circle().fill(YutTugLobbyColors.working).frame(width: 6, height: 6) }
                    if let stake, stake > 0 {
                        HStack(spacing: 2) {
                            RubyIcon(size: 12)
                            Text("\(stake) · " + line).monospacedDigit()
                        }
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2).lineLimit(1)
                    } else {
                        Text(line).font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(working ? YutTugLobbyColors.working : YutTugLobbyColors.label2).lineLimit(1)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 60)
        .opacity(dimmed ? MiniGameLockBadge.lockedOpacity : 1)
    }
}

/// 순위 한 줄: 순위 숫자(1~3 `accent`) · 얼굴 36 · 이름(+ '나') · 둘째 줄 · 오른쪽 값. 내 줄은 옅은 칠.
struct YutTugRankRow: View {
    let rank: Int
    let name: String
    let userID: String?
    var avatarURL: URL? = nil
    var character: String? = nil
    let isMe: Bool
    let detail: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(rank <= 3 ? YutTugLobbyColors.accent : YutTugLobbyColors.label2)
                .frame(width: 22)
            CheckAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: 36, characterHint: character)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name).font(.system(size: 14.5, weight: .semibold)).lineLimit(1)
                    if isMe {
                        Text(TugNoticeText.me).font(.system(size: 11, weight: .semibold)).foregroundStyle(YutTugLobbyColors.accent)
                            .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(YutTugLobbyColors.tint))
                    }
                }
                Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2).monospacedDigit()
            }
            Spacer(minLength: 8)
            Text(value).font(.system(size: 16, weight: .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .background(isMe ? YutTugLobbyColors.mine : Color.clear)
        .accessibilityElement(children: .combine)
    }
}

/// 난이도 세 칸(폰 연습 카드와 같은 꼴): 모서리 16 · `fill` 바탕 · 칸마다 이름 14/600 + 설명 11 · 고른 칸 = `tabPill` + 이름 `accent`.
struct YutTugLevelPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> String
    let hint: (Option) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let picked = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 1) {
                        Text(name(option)).font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(picked ? YutTugLobbyColors.accent : YutTugLobbyColors.label)
                        Text(hint(option)).font(.system(size: 11, weight: .medium)).foregroundStyle(YutTugLobbyColors.label3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(picked ? YutTugLobbyColors.tabPill : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(YutTugLobbyColors.fill))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(YutTugLobbyColors.edge))
    }
}

/// 연습 줄(로봇 아잉 40 · 제목 · 설명). 누르는 줄이면 오른쪽 ›.
struct YutTugPracticeLine: View {
    let title: String
    let line: String
    var lock: String? = nil
    var chevron = false

    var body: some View {
        HStack(spacing: 12) {
            HillDuelCharacterFace(characterID: "robot", size: 40, ring: .clear)
                .opacity(lock == nil ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                if let lock {
                    Label(lock, systemImage: "lock.fill").font(.system(size: 12.5, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2)
                } else {
                    Text(line).font(.system(size: 12.5, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2)
                }
            }
            Spacer(minLength: 0)
            if chevron && lock == nil {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(YutTugLobbyColors.label3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 두 열 한쪽 — 앱은 넘기는 칸, 렌더 시험은 자르는 칸(ImageRenderer 는 ScrollView 안쪽을 못 그린다).
struct YutTugColumn<Content: View>: View {
    var clips = false
    @ViewBuilder var content: Content

    var body: some View {
        if clips {
            VStack(alignment: .leading, spacing: 10) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content }
                    .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        }
    }
}
