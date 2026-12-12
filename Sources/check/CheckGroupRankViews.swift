import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 2) — 순위 [그룹 | 전체] 조각(RK-01 · RK-02). 판정은 `WorkTimerStoreGroupRank.swift`.
// 토큰 순위판(팝오버)은 머리 아래 한 줄(`RankScopeRow`), 미니게임 창은 순위 머리글 안의 작은 단추(`RankScopePicker`)를 쓴다.
// legacy(켜는 날 전)에는 부르는 쪽이 nil 을 넘겨 줄도 높이도 없다 — 지금 그림 그대로.

enum RankScopeLayout {
    /// 범위 줄 높이 + 위 간격(패널 VStack spacing 12). 토큰 순위판의 무스크롤 행수 예산에 더한다.
    static let rowHeight: CGFloat = 24
    static let rowChrome: CGFloat = rowHeight + 12
}

/// 범위 줄 한 벌(값 + 클로저 — 렌더 시험이 스토어 없이도 그린다).
struct RankScopeHeader {
    let scope: RankScope
    let caption: String
    /// 비었을 때 먼저 말할 한 줄(개인의 [그룹] · 스위치를 안 켠 [전체]). nil = 보통 빈 판 문구.
    let emptyNote: String?
    /// [켜기]를 세우는가(스위치를 안 켠 [전체]).
    let offersTurnOn: Bool
    let turningOn: Bool
    let onSelect: (RankScope) -> Void
    let onTurnOn: () -> Void
    /// [그룹] 칩 자리에 쓸 그룹 이름(맥 셋째 판 decl-09 — '[아잉 스터디|전체]'). nil 이면 '그룹'.
    let groupLabel: String?

    init(scope: RankScope, caption: String, emptyNote: String?, offersTurnOn: Bool, turningOn: Bool = false,
         onSelect: @escaping (RankScope) -> Void, onTurnOn: @escaping () -> Void, groupLabel: String? = nil) {
        self.groupLabel = groupLabel
        self.scope = scope
        self.caption = caption
        self.emptyNote = emptyNote
        self.offersTurnOn = offersTurnOn
        self.turningOn = turningOn
        self.onSelect = onSelect
        self.onTurnOn = onTurnOn
    }

    @MainActor
    init(store: WorkTimerStore, board: RankBoardKind) {
        let needsGroup = store.rankScopeNeedsGroup
        let needsOptIn = store.rankScopeNeedsOptIn(board)
        self.init(
            scope: store.rankScope,
            caption: store.rankScopeCaption,
            emptyNote: needsGroup ? GroupRankCopy.needsGroup : (needsOptIn ? GroupRankCopy.needsOptIn(board) : nil),
            offersTurnOn: needsOptIn,
            turningOn: store.groupRank.switchInFlight.contains(board.rawValue),
            onSelect: { store.selectRankScope($0) },
            onTurnOn: { Task { @MainActor in await store.setGlobalRankVisibility(board, on: true) } },
            // 토큰 순위판만 칩 이름을 그룹 이름으로(셋째 판 decl-09). 미니게임 쪽은 지금 글자 그대로.
            groupLabel: board == .token ? store.selectedGroup?.name : nil
        )
    }
}

/// 토큰 순위판 머리 아래 한 줄: [아잉 스터디 | 전체].
/// 맥 셋째 판(decl-09): 오른쪽 범위 글('아잉 스터디 사람끼리' · '공개를 켠 사람끼리')은 뺐다 — 고르기 칩 이름이 같은 말을 한다.
struct RankScopeRow: View {
    let header: RankScopeHeader

    var body: some View {
        HStack(spacing: 8) {
            RankScopePicker(selected: header.scope, onSelect: header.onSelect, groupLabel: header.groupLabel)
            Spacer(minLength: 4)
        }
        .frame(height: RankScopeLayout.rowHeight)
    }
}

/// [그룹 | 전체] 단추 둘(미니게임 [오늘 | 역대]와 같은 모양).
struct RankScopePicker: View {
    let selected: RankScope
    let onSelect: (RankScope) -> Void
    /// [그룹] 칩 글자(셋째 판 decl-09 — 토큰 순위판은 그룹 이름). nil 이면 '그룹'.
    var groupLabel: String? = nil

    private static let scopes: [(RankScope, String)] = [(.group, GroupRankCopy.groupTab), (.global, GroupRankCopy.globalTab)]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.scopes, id: \.0) { scope, tabLabel in
                let label = scope == .group ? (groupLabel ?? tabLabel) : tabLabel
                let isSelected = scope == selected
                Button { onSelect(scope) } label: {
                    Text(label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(isSelected ? CheckTheme.accent : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .frame(maxWidth: 150)
                        .padding(.horizontal, 9)
                        .frame(height: 20)
                        .background(Capsule().fill(isSelected ? CheckTheme.accent.opacity(0.20) : Color.clear))
                        .overlay(Capsule().stroke(isSelected ? CheckTheme.accent.opacity(0.55) : Color.clear, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(scope == .group ? "그룹 순위" : "전체 순위")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.04)))
        .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
        .fixedSize()
    }
}

/// 빈 판의 '왜 비었는가' 한 줄 + (스위치를 안 켰으면) [켜기].
struct RankScopeEmptyRow: View {
    let header: RankScopeHeader
    let note: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: header.offersTurnOn ? "eye.slash" : "person.3")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
            Text(note)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if header.offersTurnOn {
                GroupSmallButton(title: header.turningOn ? "…" : GroupRankCopy.turnOn, prominent: true,
                                 enabled: !header.turningOn, action: header.onTurnOn)
            }
        }
    }
}
