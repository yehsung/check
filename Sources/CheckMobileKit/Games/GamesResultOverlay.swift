#if os(iOS)
import CheckCore
import SwiftUI

// 〔B14 · #d_9hEwOpsxynWy · 새 디자인 4단계 · SCREENS §8 결과 창〕 게임 결과 = **판 위 떠 있는 작은 유리 덮개 하나**.
// 옛 결과는 게임마다 다섯 모양 · 네 자리(판 위 카드 · 판 아래 카드 · 따로 화면 · 시트)였다. 이제 모두:
//   덮개(내 캐릭터 · 제목 type26 · 까닭 한 줄 type13 · 루비 증감) + 오른쪽 위 접기(아래로 — 마지막 수 보기 · 다시 누르면 펼침)
//   + 화면 아래 고정 단추 줄 [로비로 sec 50][다시 pri 50].
// 글 · 루비 값 · 다시 하기 흐름은 게임마다 **지금 그대로** 넘겨받는다(이 파일은 모양만 정한다).

/// 결과 갈래 — 제목 색(이김 accent)과 표정(짐 = 시무룩)을 가른다.
enum GamesResultTone: Equatable {
    case won, lost, draw
}

/// 결과 덮개 치수.
enum GamesResultOverlayMetrics {
    static let portrait: CGFloat = 56
    static let maxWidth: CGFloat = 320
    /// 가로 판(마작) 덮개 — 머리 열 + 순위 줄 열.
    static let wideMaxWidth: CGFloat = 560
    static let wideHeaderWidth: CGFloat = 190
    static let foldCircle: CGFloat = 30
    static let inset: CGFloat = 12
}

/// 데모 캡처 전용 — `-AingCheckDemoResultFolded YES` 면 덮개가 접힌 채로 선다(릴리스 판은 늘 펼침으로 시작).
enum GamesResultDemo {
    static var startsFolded: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "AingCheckDemoResultFolded")
        #else
        return false
        #endif
    }
}

/// 판 위 결과 덮개. 판 뷰에 `.overlay { GamesResultOverlay(...) }` 로 얹는다 — 판이 뒤로 비친다(유리).
/// 접으면 판 아래쪽에 작은 알약(제목 · 루비 · ⌃)만 남아 마지막 수가 보인다. 알약을 누르면 다시 펼친다.
struct GamesResultOverlay<Portrait: View, Extra: View>: View {
    let title: String
    let tone: GamesResultTone
    /// 끝난 까닭 한 줄(없으면 줄 없음).
    let reason: String?
    /// 루비 증감(값 · 화면 글자). nil 이면 루비 칸 없음(AI 판 · 판돈 0 — 그룹 개편 DU-04).
    let ruby: (delta: Int, text: String)?
    /// 까닭 밑 굵은 한 줄(뒤집기 점수 '흑 34 : 백 30' 등 — 게임 문구 그대로). 없으면 줄 없음.
    var highlight: String? = nil
    /// 루비 밑 작은 한 줄(무승부 환불 · '기록 없음' 등 — 게임 문구 그대로). 없으면 줄 없음.
    var note: String? = nil
    @Binding var isFolded: Bool
    /// 접기 단추를 둘지. 판이 가로뿐이라 결과가 따로 세로 화면인 게임(큐브)은 접을 판이 없다 — 덮개 모양 카드만 선다(판 보기는 그 게임의 [최종 판]).
    var foldable: Bool = true
    /// 가로 판(마작): 머리(캐릭터 · 제목 · 까닭 · 루비)를 왼쪽 열에, 덧붙임(순위 줄)을 오른쪽 열에 — 가로 화면 높이에 세로로 다 안 든다.
    var wide: Bool = false
    @ViewBuilder var portrait: Portrait
    /// 덮개 아래쪽 덧붙임(여럿 게임의 순위 줄 넷 — SCREENS §8 '여럿 게임은 순위 줄 넷 추가'). 없으면 `EmptyView`.
    @ViewBuilder var extra: Extra

    var body: some View {
        if foldable {
            ZStack(alignment: isFolded ? .bottom : .center) {
                Color.clear
                if isFolded {
                    foldedPill
                } else {
                    card
                }
            }
            .padding(GamesResultOverlayMetrics.inset)
        } else {
            card
        }
    }

    private var titleTint: Color { tone == .won ? MobileTheme.accent : MobileTheme.label }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
        return Group {
            if wide {
                HStack(alignment: .center, spacing: 20) {
                    header
                        .frame(width: GamesResultOverlayMetrics.wideHeaderWidth)
                    extra
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, 30)  // 오른쪽 위 접기(⌄ 30 + 여백)가 첫 줄 루비를 덮지 않게
                }
            } else {
                VStack(spacing: 10) {
                    header
                    extra
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: wide ? GamesResultOverlayMetrics.wideMaxWidth : GamesResultOverlayMetrics.maxWidth)
        .background(FloatingGlassBackground(shape: shape))
        .overlay(alignment: .topTrailing) {
            if foldable {
                GamesResultFoldButton(isFolded: $isFolded)
                    .padding(10)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// 머리 — 캐릭터 · 제목 · 까닭 · 굵은 한 줄 · 루비 · 작은 한 줄.
    private var header: some View {
        VStack(spacing: 10) {
            portrait
                .frame(width: GamesResultOverlayMetrics.portrait, height: GamesResultOverlayMetrics.portrait)
            VStack(spacing: 4) {
                Text(title)
                    .aingType26()
                    .foregroundStyle(titleTint)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let reason {
                    Text(reason)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let highlight {
                    Text(highlight)
                        .font(MobileTheme.type15Strong)
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.label)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let ruby {
                GamesResultRubyDelta(delta: ruby.delta, text: ruby.text, iconSize: 20, font: MobileTheme.type17)
            }
            if let note {
                Text(note)
                    .font(MobileTheme.type12Regular)
                    .foregroundStyle(MobileTheme.label2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var foldedPill: some View {
        Button {
            isFolded = false
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(titleTint)
                    .lineLimit(1)
                if let ruby {
                    GamesResultRubyDelta(delta: ruby.delta, text: ruby.text, iconSize: 16, font: MobileTheme.type15Strong)
                }
                Image(systemName: "chevron.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MobileTheme.label2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: AingButtonMetrics.minimumTarget)
            .background(FloatingGlassBackground(shape: Capsule()))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(GamesResultText.expandHint))
        .accessibilityAddTraits(.isButton)
    }
}

extension GamesResultOverlay where Extra == EmptyView {
    /// 두 사람 게임 — 덧붙임 없음.
    init(title: String, tone: GamesResultTone, reason: String?, ruby: (delta: Int, text: String)?,
         highlight: String? = nil, note: String? = nil, isFolded: Binding<Bool>, @ViewBuilder portrait: () -> Portrait) {
        self.init(title: title, tone: tone, reason: reason, ruby: ruby, highlight: highlight, note: note,
                  isFolded: isFolded, portrait: portrait, extra: { EmptyView() })
    }
}

/// 여럿 게임 결과 덮개의 순위 줄 하나(RankRow 문법 — 등수 숫자 · 얼굴 28 · 이름 · 점수 · 루비 증감). 내 줄은 mineHighlight.
struct GamesResultRankLine<Face: View>: View {
    let rank: String
    let isTop: Bool
    let name: String
    let detail: String?
    let isMine: Bool
    /// 루비 증감(값 · 글자). nil 이면 칸 없음(연습 · 무효 판).
    let ruby: (delta: Int, text: String)?
    /// 이름 옆 위험 딱지(마작 '탈퇴' 등 — 게임 문구 그대로). 없으면 nil.
    var chip: String? = nil
    @ViewBuilder var face: Face

    var body: some View {
        HStack(spacing: 10) {
            Text(rank)
                .font(MobileTheme.type15Strong)
                .monospacedDigit()
                .foregroundStyle(isTop ? MobileTheme.accent : MobileTheme.label3Text)
                .frame(minWidth: 28, alignment: .leading)
            face
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(name)
                        .font(MobileTheme.type15Strong)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                    if let chip {
                        Text(chip)
                            .font(MobileTheme.type12)
                            .foregroundStyle(MobileTheme.danger)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(MobileTheme.dangerTint))
                            .fixedSize()
                    }
                }
                if let detail {
                    Text(detail)
                        .font(MobileTheme.type12Regular)
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.label2)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let ruby {
                GamesResultRubyDelta(delta: ruby.delta, text: ruby.text, iconSize: 14, font: MobileTheme.type15Strong)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background {
            if isMine {
                RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous).fill(MobileTheme.mineHighlight)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 덮개 오른쪽 위 접기(⌄ 30 원 · 누름 44). 확성기 띠의 ✕ 원과 같은 꼴.
private struct GamesResultFoldButton: View {
    @Binding var isFolded: Bool

    var body: some View {
        Button {
            isFolded = true
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: GamesResultOverlayMetrics.foldCircle, height: GamesResultOverlayMetrics.foldCircle)
                .background(Circle().fill(MobileTheme.fill))
                .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-(AingButtonMetrics.minimumTarget - GamesResultOverlayMetrics.foldCircle) / 2)
        .accessibilityLabel(Text(GamesResultText.fold))
        .accessibilityHint(Text(GamesResultText.foldHint))
    }
}

/// 루비 증감 — 얻으면 `accent` · 잃으면 `label2`(빨강 없음 — 진 것은 제목이 말한다) · 비기면 `label`.
struct GamesResultRubyDelta: View {
    let delta: Int
    let text: String
    var iconSize: CGFloat = 20
    var font: Font = MobileTheme.type17

    var body: some View {
        HStack(spacing: 4) {
            RubyIcon(size: iconSize)
                .opacity(delta < 0 ? 0.5 : 1)
            Text(text)
                .font(font)
                .monospacedDigit()
                .foregroundStyle(delta > 0 ? MobileTheme.accent : (delta < 0 ? MobileTheme.label2 : MobileTheme.label))
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(GamesResultText.rubyAccessibility(text)))
    }
}

/// 게임 화면 아래 고정 막대(대국 중 [기권] 줄 · 끝나면 [로비로][다시] 줄 — SCREENS §8 아래 단추 줄은 **같은 자리**).
/// 화면 바탕을 깔아 스크롤한 판이 단추 밑으로 비치지 않게 한다(옛 체스 막대의 '불투명 바닥'과 같은 까닭 — 글자가 겹쳐 읽힌다).
struct GamesBottomBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(MobileTheme.background)
    }
}

/// 끝난 판 단추 줄 — [로비로 sec 50][다시 pri 50]. 긴 [다시] 글은 제 폭을 갖고 [로비로]가 남은 폭을 채운다
/// (반반으로 나누면 두 줄로 꺾였다 — 비평 26). 한 줄에 안 들어가면 위아래로([다시]가 위). [다시]가 없는 판(사람 체스 등)은 [로비로]만.
struct GamesResultActions: View {
    /// nil 이면 [다시] 없음.
    let againTitle: String?
    var againSymbol: String? = "arrow.clockwise"
    var againDisabled: Bool = false
    var lobbyTitle: String = GamesResultText.backToLobby
    let onLobby: () -> Void
    var onAgain: () -> Void = {}

    var body: some View {
        if let againTitle {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    lobby
                    again(againTitle, fillsWidth: false).fixedSize()
                }
                VStack(spacing: 10) {
                    again(againTitle, fillsWidth: true)
                    lobby
                }
            }
        } else {
            lobby
        }
    }

    private var lobby: some View {
        AingButton(lobbyTitle, kind: .gray, size: .lg, fillsWidth: true, action: onLobby)
    }

    private func again(_ title: String, fillsWidth: Bool) -> some View {
        AingButton(title, systemImage: againSymbol, kind: .filled, size: .lg, fillsWidth: fillsWidth, action: onAgain)
            .disabled(againDisabled)
    }
}
#endif
