import CheckCore
import Foundation
import SwiftUI

// 맥 셋째 판 · 팝오버 첫 화면(인계 §4-3-1 home · §4-3-4 goal-edit · §4-4-9 decl-02 · §6 decl-09).
// 대표 원문(12-12 6번): "팝오버 화면에서 근무전, 근무 끝 잠자기로 자동종료 등등 이런거 표시하니까 너무 지저분해."
// 상시 규칙 #r_eoxzJ — 화면에 정보를 늘어놓지 않는다. 뺀 정보는 말풍선(마우스를 올리면)이나 한 단계 안으로만 간다.
//
// 이 파일은 셋째 판이 새로 세운 판정만 모은다(공유 파일을 덜 건드려 다른 갈래와 합칠 때 부딪히지 않게).

// MARK: - 시간 글자

/// 첫 화면의 '몇 시간 몇 분'. 0분이면 ' 00분'을 뗀다(인계 §4-3-1 3 · 5 — '이번 주 17시간 / 40시간' · '주 17시간').
/// 분이 있으면 지금처럼 두 자리('18시간 05분')다 — 시안 그대로.
enum HomeHoursText {
    static func hours(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        let hours = safe / 3600
        let minutes = (safe % 3600) / 60
        return minutes == 0 ? "\(hours)시간" : "\(hours)시간 \(String(format: "%02d", minutes))분"
    }
}

// MARK: - 아래 줄(문제가 있을 때만)

/// 아래 줄 왼쪽 글(인계 §4-3-1 8 · 9). **잘 될 때는 아무것도 없다** — 점도 글도 없다.
/// 문제가 있을 때만 점 + 글: 동기화 실패 같은 고장 글 · 찌르기 연결 끊김 · 동기화 대기(근무 시작 · 종료가 아직 서버에 안 닿음).
///
/// '잘 됐다'는 글(동기화됨 · 별명 변경됨 · 프로필 사진 변경됨 · 근무 재개됨 · 주간 목표 변경됨)과 자동 종료 알림은 아래 줄에 쓰지 않는다
/// — 자동 종료 까닭은 시간 말풍선(`WorkEndNote`)이 다음 근무 시작까지 말한다.
@MainActor
enum FooterStatusRule {
    /// 시간 위에 있던 '동기화 대기'가 옮겨 온 글(메뉴바의 '대기'는 그대로).
    static let pendingText = "동기화 대기"

    /// 아래 줄에 쓰지 않는 글(잘 됨 · 알림). 여기 없는 글은 고장으로 보고 점과 함께 쓴다(모르는 글을 숨기지 않는다).
    static let quietMessages: Set<String> = [
        "",
        "동기화됨",
        "별명 변경됨",
        "프로필 사진 변경됨",
        "근무 재개됨",
        "주간 목표 변경됨",
        "잠자기로 자동 근무종료됨",
        "자리 비움으로 자동 근무종료됨",
        "장시간 미확인으로 자동 근무종료됨",
        WorkTimerStore.remoteAbandonedCloseNotice,
        WorkTimerStore.remoteEndedElsewhereNotice,
        WorkTimerStore.quickResumeNotice,
    ]

    enum Tone: Equatable { case pending, danger }

    struct Line: Equatable {
        let text: String
        let tone: Tone
    }

    /// nil = 아래 줄 왼쪽은 비어 있다(잘 되는 중).
    /// 순서: 고장 글이 먼저(더 급하다 — 그때 찌르기 끊김은 점 색만 바꾼다) → 찌르기 연결 끊김 → 동기화 대기.
    static func line(message: String, pendingSync: Bool, pokeDisconnected: Bool) -> Line? {
        if !quietMessages.contains(message) {
            return Line(text: message, tone: pokeDisconnected ? .danger : .pending)
        }
        if pokeDisconnected { return Line(text: PokeConnectionNotice.footerText, tone: .danger) }
        if pendingSync { return Line(text: pendingText, tone: .pending) }
        return nil
    }
}

// MARK: - AI 카드(토큰 줄 + 리밋)

extension AILimitStore {
    /// 첫 화면 AI 카드에 세울 도구(인계 §4-4-9 decl-02 3). **한 번도 못 읽은 도구는 뺀다** — 들고 있는 값이 없는데
    /// '한 번 실행해 주세요'만 매일 첫 화면에 뜨던 줄이다(그 도구를 안 쓰는 사람도 봤다). 그 줄은 설정 창 AI 칸에 남는다.
    /// 읽은 적이 있는 도구(값을 들고 있음)는 지금 못 읽어도 줄이 남는다(두 칸 '—' · 할 일은 마크 말풍선).
    /// 카드(`CheckAILimitsCard(embedded:)`)와 팝오버 높이 예산이 이 한 목록을 센다(짝 게이트).
    var homeListedProviders: [AILimitProvider] {
        let held = Set((bundle?.visibleProviders ?? []).map(\.provider))
        return listedProviders.filter { held.contains($0) }
    }
}

/// 첫 화면 AI 카드 한 장(인계 §4-4-9 decl-02 1): 맨 위 줄이 토큰 줄(누르면 순위 ›), 그 아래 AI 리밋.
/// 예전엔 'AI 토큰 소모량' 줄과 'AI 리밋' 카드가 따로 두 장이라 그룹원이 아래로 밀렸다.
/// 대표 원문(2026-10-07) '메인 화면 자체에 다 뜨게끔 … 다만 너무 길어지진 않게'대로 카드는 첫 화면에 남기고 줄만 덜어 낸다.
struct HomeAICard: View {
    let tokenRow: CheckTokenUsageRow
    /// 리밋을 그릴 스토어(그릴 근거가 없으면 nil — 토큰 줄만 선다).
    let limits: AILimitStore?
    let clock: () -> Date

    var body: some View {
        VStack(spacing: 0) {
            tokenRow
            if let limits {
                CheckAILimitsCard(store: limits, clock: clock, embedded: true)
            }
        }
        .frame(maxWidth: .infinity)
        .panelStyle()
    }

    /// 팝오버 높이 예산(카드 + VStack 간격 10). 토큰 줄은 예전 줄과 같은 높이(53 = 43 + 간격 10)이고,
    /// 리밋은 위 여백 없이 붙는다(`AILimitRowWidthBudget.embeddedHeight`). 두 장일 때보다 20pt 낮다.
    static func budgetHeight(limitProviders: Int) -> CGFloat {
        CheckMenuView.tokenUsageRowHeight + AILimitRowWidthBudget.embeddedHeight(providers: limitProviders)
    }
}
