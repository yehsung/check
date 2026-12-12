import SwiftUI
#if ALKKAGI_PLAYGROUND
import AlkkagiCore
#else
import CheckCore
#endif

// 맥 셋째 판 갈래 b · 콕 둘레 작은 단추들(대표 결재 #d_UMZl7FceLmbN). `CheckMenuView.swift` 밖에 두는 이유: 그 파일의
// `.focusEffectDisabled()` 는 근무 알약 한 곳뿐이어야 한다(CheckMenuRenderTests — 입력칸을 품은 컨테이너에 걸리면 커서가 죽는다).
// 여기 단추들은 입력칸을 품지 않는 낱개 단추라 팝오버가 열릴 때 첫 포커스 테만 끈다.

/// 홈 그룹 카드 '● N명 근무중 ›'(셋째 판 4-4-6 ②). 누르면 콕 목록이 [근무중] 칸 + 이 그룹 칩으로 열린다.
struct TeamWorkingCountChipButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CountChip(count: count, showsChevron: true)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .checkTooltip(TeamWorkingCountChipText.help)
        .accessibilityLabel("\(count)명 근무중")
        .accessibilityHint(TeamWorkingCountChipText.help)
    }
}

enum TeamWorkingCountChipText {
    static let help = "근무 중인 사람 보기"
}

/// 콕 머리 줄 울트라 0개 '상점에서 사기 ›'(셋째 판 4-2-2 — B1). 흐린 안내 글자 자리를 누르는 파랑 문으로.
struct PokeUltraShopLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(UltraBalanceText.empty)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.accent)
                .fixedSize()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

/// 콕 목록 그룹 칩 '<그룹> ✕'(셋째 판 4-4-6 ② — 홈 '● N명 근무중 ›'으로 들어온 때만). 그룹 작은 단추 꼴(24 캡슐 · 파랑 16%).
struct PokeGroupScopeChip: View {
    static let height: CGFloat = 24
    let scope: PokeGroupScope
    let onClear: () -> Void

    var body: some View {
        Button(action: onClear) {
            HStack(spacing: 5) {
                GroupPhotoBadge(name: scope.name, url: scope.photoURL, size: 14, decorative: true)
                Text(scope.name)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
                Image(systemName: "xmark")
                    .font(.system(size: 7, weight: .bold))
                    .opacity(0.85)
            }
            .foregroundStyle(CheckTheme.accent)
            .padding(.leading, 8)
            .padding(.trailing, 9)
            .frame(height: Self.height)
            .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .checkTooltip(PokeGroupScopeText.clearHelp)
        .accessibilityLabel(PokeGroupScopeText.accessibility(scope.name))
    }
}

enum PokeGroupScopeText {
    static let clearHelp = "그룹 거르기 풀기"
    static func accessibility(_ name: String) -> String { "\(name) 사람만 보는 중 — 눌러서 풀기" }
}

