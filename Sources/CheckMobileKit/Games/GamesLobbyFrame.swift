#if os(iOS)
import CheckCore
import SwiftUI

// 〔새 디자인 4단계 · SCREENS §8 로비 틀 · B11f〕 게임 로비 틀 하나:
//   머리(뒤로 · 게임 이름 가운데 · 오른쪽 책 = 규칙 시트) → **게임 그림 띠**(이 파일) → 받은 신청 → 대기방 → 연습 상대 → 상대 줄 → 지금 대결 → 순위.
// 옛 로비는 게임마다 '전적 · 내 루비' 두 칸 요약 카드를 따로 복사해 두었다(아이폰 5벌). 이제 그 자리는 모두 이 띠다.

/// 게임 그림 띠 치수.
enum GamesLobbyHeroMetrics {
    static let height: CGFloat = 132
    static let chipInset: CGFloat = 12
}

/// 로비 맨 위 게임 그림 띠: 모서리 24 · 높이 132 · 바탕 = 그 게임 그림의 단색 바탕(`backdrop`) · 그림(정사각)은 오른쪽 끝에 높이만큼 —
/// 그림 바탕이 단색이라 띠 바탕과 이어진다(GAMES-HUB §6-2). 왼쪽 아래 유리 딱지 = 내 전적('35승 58패') · 그 옆 내 루비(옛 요약 카드의 두 값 그대로).
struct GamesLobbyHero: View {
    /// 게임 칸 id(`GamesHubCatalog` — 'gomoku' · 'chess' · 'tetris.duel' …).
    let entryID: String
    /// 전적 글(게임 문구 그대로). nil 이면 딱지 없음(아직 모름).
    let record: String?
    /// 전적 딱지 읽기 글(보이스오버 — 옛 요약 칸 글 그대로).
    var recordAccessibility: String? = nil
    /// 내 루비(nil 이면 딱지 없음 — 잔액을 모를 때).
    let ruby: Int?
    /// 루비 대신 서는 한 마디(윷놀이 '루비 없이 하는 게임' — 루비를 걸지 않는 게임). nil 이면 없음.
    var note: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
        let entry = GamesHubCatalog.entry(entryID)
        ZStack(alignment: .bottomLeading) {
            Rectangle().fill(GamesHubTileArt.color(entry?.backdrop ?? 0x1A1C26))
            if let entry {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    art(entry)
                }
            }
            HStack(spacing: 6) {
                if let record {
                    AingChip(text: record, tint: .white, size: .overlay)
                        .accessibilityLabel(Text(recordAccessibility ?? record))
                }
                if let ruby {
                    rubyChip(ruby)
                }
                if let note {
                    AingChip(text: note, tint: .white, size: .overlay)
                }
            }
            .padding(GamesLobbyHeroMetrics.chipInset)
        }
        .frame(height: GamesLobbyHeroMetrics.height)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .aingEdge(shape)
        .accessibilityElement(children: .contain)
    }

    /// 칸 그림과 같은 순서: 받은 그림 → 앱 안 그림(1:1 판은 좌우 뒤집기). 테 없음(띠가 테를 그린다).
    private func art(_ entry: GamesHubEntry) -> some View {
        let side = GamesLobbyHeroMetrics.height
        let remote = GamesHubRemoteArt.shared.image(entry.artKey)
        return ZStack {
            if let image = MobileArt.hubTile(entry.artKey) {
                Image(uiImage: image).resizable().scaledToFill()
            }
            if let remote {
                Image(decorative: remote, scale: 1).resizable().scaledToFill()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.15), value: remote != nil)
        .frame(width: side, height: side)
        .scaleEffect(x: entry.variantBadge ? -1 : 1, y: 1)
        .clipped()
        .accessibilityHidden(true)
    }

    private func rubyChip(_ balance: Int) -> some View {
        HStack(spacing: 4) {
            RubyIcon(size: 14)
            Text(balance.formatted())
                .font(MobileTheme.type12)
                .monospacedDigit()
                .foregroundStyle(Color.white)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 24)
        .background(Capsule().fill(MobileTheme.glassChip))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: MobileTheme.hairline))
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(GamesLobbyText.rubyAccessibility(balance)))
    }
}

/// 받은 신청 한 줄(SCREENS §8 '받은 신청 — 한 카드 안 줄 · [거절 sec s][수락 pri s]'): 얼굴 40 · 글 두 줄 · 오른쪽 작은 [거절][수락].
/// 큰 글자(접근성 크기)면 얼굴 → 글 → 단추 줄 위아래(옆에 두면 판돈 줄이 꺾이고 단추 글자가 낱글자로 꺾였다 — AX3 실측).
/// 단추 · 동작 · 막힘은 게임마다 넘긴다(이 부품은 자리만 정한다).
struct GamesLobbyInviteRow<Face: View, Texts: View, Decline: View, Accept: View>: View {
    @ViewBuilder var face: Face
    @ViewBuilder var texts: Texts
    @ViewBuilder var decline: Decline
    @ViewBuilder var accept: Accept

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    face
                    texts
                    HStack(spacing: 8) { decline; accept }
                }
            } else {
                HStack(spacing: MobileTheme.space3) {
                    face
                    texts
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) { decline; accept }
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, MobileTheme.cardPadding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
    }
}

/// 연습 상대 한 줄(SCREENS §8 '연습 상대(로봇 아잉)'): 카드 하나 · 로봇 아잉 얼굴 40 · 제목 type15 600 · 설명 type13 label2 · ›.
/// 못 하는 동안(판 · 신청 · 그룹 잠금)은 흐리고 › 없음 — 까닭 한 줄이 있으면 설명 자리에 자물쇠와 함께.
struct GamesLobbyPracticeCard: View {
    let title: String
    let subtitle: String
    let enabled: Bool
    /// 그룹이 막은 까닭(자물쇠 한 줄). nil 이면 설명을 그대로.
    var lockReason: String? = nil
    /// 보이스오버 힌트(게임 문구 그대로).
    var hint: String? = nil
    let action: () -> Void

    var body: some View {
        InsetGroup {
            Button(action: action) {
                HStack(spacing: MobileTheme.space3) {
                    CharacterPortrait(id: "robot", mood: .plain, size: 40)
                        .opacity(enabled ? 1 : 0.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(MobileTheme.type15Strong)
                            .foregroundStyle(enabled ? MobileTheme.label : MobileTheme.label2)
                        if let lockReason {
                            Label(lockReason, systemImage: "lock.fill")
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(subtitle)
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    if enabled {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MobileTheme.label3)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, MobileTheme.cardPadding)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityHint(Text(hint ?? ""))
        }
    }
}

/// 규칙 시트(머리 책 단추 → 아래 시트 — B11f '규칙 입구 = 머리 책'). 번호 줄 목록(오목 규칙 시트와 같은 꼴). 글은 게임 문구 그대로.
struct GamesRulesListSheet: View {
    let title: String
    var subtitle: String? = nil
    let lines: [String]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title, subtitle: subtitle, onClose: { dismiss() })
            ScrollView {
                InsetGroup {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        GroupRow(divider: index == lines.count - 1 ? .none : .inset(MobileTheme.cardPadding + 22 + MobileTheme.space3)) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(MobileTheme.accent)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(MobileTheme.accentTint))
                                .accessibilityHidden(true)
                            Text(line)
                                .font(MobileTheme.type15)
                                .foregroundStyle(MobileTheme.label)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.space4)
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

/// 머리 오른쪽 책 단추(규칙 시트 열기). 보이스오버 이름 = 게임의 '규칙' 글.
struct GamesRulesBookButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "book")
        }
        .accessibilityLabel(Text(label))
    }
}

/// 〔새 디자인 4단계 · §8 대국 머리〕 오른쪽 위 책 → 규칙 시트를 **이 화면이 스스로** 띄운다(대국 화면처럼 로비 시트에 닿지 않는 곳).
/// 판 안에서도 규칙을 읽는다 — 로비 책과 같은 시트다.
struct GamesRulesBookToolbar<Sheet: View>: ViewModifier {
    let label: String
    @ViewBuilder var sheet: () -> Sheet
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    GamesRulesBookButton(label: label) { isShown = true }
                }
            }
            .sheet(isPresented: $isShown) { sheet() }
    }
}

extension View {
    /// 머리 책 + 규칙 시트 한 쌍. ⋯(신고 · 차단)보다 **바깥**에 걸어 책이 ⋯ 와 같은 자리 관례(뒤집기 판)를 따른다.
    func gamesRulesBook<Sheet: View>(_ label: String, @ViewBuilder sheet: @escaping () -> Sheet) -> some View {
        modifier(GamesRulesBookToolbar(label: label, sheet: sheet))
    }
}

/// 〔새 디자인 4단계 · §8 판돈 시트〕 판돈 칸 하나 — 오목 · 체스 · 뒤집기 · 1:1 테트리스 판돈 시트 칸과 같은 꼴.
/// 고른 칸 = 라벤더 옅은 바탕 + 라벤더 테 2 + 오른쪽 위 체크 · 모자라면 흐린 가격(RubyPrice 짧음) + 비활성.
/// **고르기만** 한다 — 신청은 시트 아래 주 단추 하나(Btn.pri).
struct GamesStakeCell: View {
    let stake: Int
    let isSelected: Bool
    let affordable: Bool
    var enabled: Bool = true
    /// 가격 아래 작은 줄(1:1 은 "이기면 +N"). 없으면(여럿 탁자 — 나눠 받는 판) 가격만 · 칸 높이 56.
    var gainLine: String? = nil
    var shortfall: String = GomokuPhoneText.stakeShortfall
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
        Button(action: action) {
            VStack(spacing: 2) {
                if stake <= 0 {
                    // 판돈 없는 판(그룹 개편 DU-04): 루비 그림 없이 "판돈 없이" 한 낱말 · "이기면 +0" 줄 없음.
                    Text(DuelGroupText.stakeFree)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(MobileTheme.label)
                } else {
                    RubyPrice(stake, isShort: !affordable, gemSize: 20, style: .title3)
                    if let gainLine {
                        Text(gainLine)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(affordable ? MobileTheme.label2 : MobileTheme.label3Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: gainLine == nil ? 56 : 72)
            .background(shape.fill(isSelected ? MobileTheme.accentTint : MobileTheme.surface))
            .overlay(shape.strokeBorder(isSelected ? MobileTheme.accent : Color.clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MobileTheme.accent)
                        .padding(7)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!(affordable && enabled))
        .accessibilityLabel(stake <= 0 ? DuelGroupText.stakeFree : "판돈 루비 \(stake)")
        .accessibilityValue(isSelected ? "선택됨" : (affordable ? "" : shortfall))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 〔새 디자인 4단계 · §8 관전 줄〕 두 얼굴 겹침 32 — 'A vs B' 는 옆 이름 줄이 말하므로 얼굴 사이 "vs" 글자는 없다.
/// 뒤 얼굴이 앞 얼굴을 10 덮고, 카드 바탕 테 2 로 둘을 가른다. 보이스오버는 이름 줄만 읽는다(얼굴은 숨김).
struct GamesLiveFace {
    let name: String
    let id: String
    let url: URL?
    let characterID: String?
}

struct GamesLiveFaces: View {
    let a: GamesLiveFace
    let b: GamesLiveFace

    static let size: CGFloat = 32
    static let overlap: CGFloat = 10

    var body: some View {
        HStack(spacing: -Self.overlap) {
            face(a)
            face(b)
                .background(Circle().fill(MobileTheme.surface).padding(-2))
        }
        .accessibilityHidden(true)
    }

    private func face(_ face: GamesLiveFace) -> some View {
        PersonAvatar(name: face.name, colorSeed: face.id, url: face.url, userID: face.id, size: Self.size,
                     characterHint: face.characterID)
    }
}

/// 〔새 디자인 4단계 · §8 게임 안 순위〕 순위 한 줄 — 순위 탭 · 오목 · 체스 · 뒤집기 · 1:1 테트리스 · 큐브와 같은 공용 부품
/// (`RankRow` · `RankRowBody` · 순위 숫자 · 얼굴 30 · 이름 + 센터 · 오른쪽 값). 내 행은 공용 '나' 칠 + '나' 칩.
/// 순위를 모르는 줄(서버가 nil — 마작)은 숫자 자리에 "—".
struct GamesSimpleRankRow: View {
    let rank: Int?
    let name: String
    let id: String
    let url: URL?
    let characterID: String?
    var center: String? = nil
    let value: String
    var detail: String? = nil
    let isMe: Bool
    let isLast: Bool

    private let metrics = RankRowScaledMetrics()

    var body: some View {
        RankRow(isMine: isMe, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: 30),
                minHeight: 48, verticalPadding: (7, 7)) {
            if let rank {
                RankRowBody(rank: rank, alignment: .center) { face } content: { content }
            } else {
                HStack(spacing: RankRowMetrics.gap) {
                    Text("—")
                        .font(MobileTheme.type15Strong)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(minWidth: metrics.rankSide)
                    face
                    content.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var face: some View {
        PersonAvatar(name: name, colorSeed: id, url: url, userID: id, size: 30, characterHint: characterID)
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 8) {
            PersonName(name, center: CenterLabel.serverValue(forDisplay: center), isMe: isMe, onTint: true)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(value)
                    .font(MobileTheme.number(.callout, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label)
                if let detail {
                    Text(detail)
                        .font(MobileTheme.rowSubtitle)
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.label2)
                }
            }
            .fixedSize()
        }
    }
}

package enum GamesLobbyText {
    package static func rubyAccessibility(_ balance: Int) -> String { "내 루비 \(balance)" }
}
#endif
