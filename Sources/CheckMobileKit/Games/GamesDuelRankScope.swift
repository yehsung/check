import CheckCore
import Foundation
#if os(iOS)
import SwiftUI
#endif

// 〔1.0.24 · F06 · 대표 #d_jQ7S9XzwRvQy〕 대결 8종 순위의 [내 그룹 | 전체].
// group 모드에서만 선다(legacy 는 아무것도 그리지 않는다 = 지금 화면 · 지금 본문). 고르면 스토어 `selectRankQuery` 가 그 범위로 다시 읽는다.
//  · 내 그룹 = `.group()`(p_team_id 없음 — 내 그룹 전부). 처음 값(범위 안 실음 = legacy 본문)도 서버가 내 그룹 전부로 보므로 '내 그룹'에 둔다.
//  · 전체 = `.global`. 내 '대결 전체 순위 공개'가 꺼져 있으면 빈 표 대신 '전체 순위 공개를 켜면 보여요'(`DuelGroupState.needsRankOptIn`).

package enum DuelRankScopeChoice: Hashable, Sendable {
    case myGroups, everyone
}

package enum DuelRankScopeRules {
    package static let myGroupsLabel = "내 그룹"
    package static let everyoneLabel = "전체"
    package static let pickerLabel = "순위 범위"

    package static func choice(_ query: DuelRankQuery) -> DuelRankScopeChoice {
        query.scope == .global ? .everyone : .myGroups
    }

    package static func query(_ choice: DuelRankScopeChoice) -> DuelRankQuery {
        switch choice {
        case .myGroups: return .group()
        case .everyone: return .global
        }
    }
}

#if os(iOS)
/// 순위 머리 아래 한 줄: [내 그룹 | 전체] + (전체인데 내 스위치가 꺼졌으면) 안내 한 줄. legacy 면 비어 있다.
struct DuelRankScopeBar: View {
    let duelGroup: DuelGroupState
    let select: (DuelRankQuery) -> Void

    var body: some View {
        if duelGroup.isGroupMode {
            VStack(alignment: .leading, spacing: 6) {
                Picker(DuelRankScopeRules.pickerLabel, selection: Binding(
                    get: { DuelRankScopeRules.choice(duelGroup.rankQuery) },
                    set: { select(DuelRankScopeRules.query($0)) }
                )) {
                    // 〔새 디자인 4단계 · §8 · C23〕 범위 순서 [전체 │ 내 그룹] 하나(05·R02 — 옛 반대 순서). 고른 값 · 처음 값 그대로.
                    Text(DuelRankScopeRules.everyoneLabel).tag(DuelRankScopeChoice.everyone)
                    Text(DuelRankScopeRules.myGroupsLabel).tag(DuelRankScopeChoice.myGroups)
                }
                .pickerStyle(.segmented)
                if duelGroup.needsRankOptIn {
                    Text(DuelGroupText.rankNeedOptIn)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .padding(.bottom, 8)
        }
    }
}
#endif
