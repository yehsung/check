import AppKit
import CheckCore
import SwiftUI

// MARK: - 루비 내역 페이지 (0.4.4 · 기능 조사 A02)
//
// 문은 상점 머리의 '내역 ›' 하나다(`CheckShopPanel`). 이 페이지는 **상점 패널 자리**에 선다 — `CheckMenuView` 의 상점 갈래가
// `store.isRubyLedgerShowing` 이면 상점 대신 이것을 그린다. [뒤로]는 상점 첫 화면으로 간다.
// 판정 · 문구는 전부 코어(`RubyLedgerStore` · `RubyLedgerText` · `RubyLedgerDay`)에 있고, 이 파일은 그리기만 한다.
//
// ── 높이 ── 지난 확성기 페이지와 같은 예산(`MegaphoneFeedLayout.listCap`)을 쓴다 — 같은 디스패치 자리 · 같은 고정 크롬이다.
// ── 줄 ── 왼쪽: 서버 글자(label) · 덧붙임(판돈 · 등수 …) · 시각(24시간제 "14:05" — 세 기기 같음). 오른쪽: +받음(초록) / −씀 · 그 뒤 잔액. 날짜(서울)마다 머리.

enum RubyLedgerLayout {
    static let spacing: CGFloat = MegaphoneFeedLayout.spacing
    static let headerHeight: CGFloat = MegaphoneFeedLayout.headerHeight
    static let rowVerticalPadding: CGFloat = 7
    static let dayHeaderHeight: CGFloat = 22

    static func listCap(extraChromeHeight: CGFloat) -> CGFloat {
        MegaphoneFeedLayout.listCap(extraChromeHeight: extraChromeHeight, hasNotice: false)
    }
}

struct CheckRubyLedgerPanel: View {
    @Bindable var store: WorkTimerStore
    /// 스냅샷 전용: 넘치는 목록을 스크롤 대신 클립으로 그린다. 앱은 언제나 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    var extraChromeHeight: CGFloat = 0
    /// 날짜 머리의 '지금'(스냅샷이 고정한다). 앱은 그리는 순간의 시각이다.
    var now: () -> Date = { Date() }
    /// 시각 글자의 시간대(스냅샷이 고정한다).
    var timeZone: TimeZone = .current
    let onBack: () -> Void

    private typealias Layout = RubyLedgerLayout

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.spacing) {
            header
            PanelDivider()
            content(cap: Layout.listCap(extraChromeHeight: extraChromeHeight))
        }
        .padding(12)
        .pagePanelStyle()
    }

    private var header: some View {
        HStack(spacing: 8) {
            IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
            Text(RubyLedgerText.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 6)
            // 첫 쪽이 말한 지금 잔액 → 없으면 앱이 아는 잔액(상점) → 둘 다 모르면 칩을 뺀다('—' 를 보이지 않는다 · 세 기기 같은 규칙).
            if let balance = store.rubyLedger.balance ?? store.rubyBalance {
                RubyBalanceChip(balance: balance, highlighted: true, large: true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(RubyLedgerText.balanceSpoken(balance))
            }
        }
        .frame(height: Layout.headerHeight)
    }

    @ViewBuilder
    private func content(cap: CGFloat) -> some View {
        let ledger = store.rubyLedger
        if ledger.isAvailable == false {
            stateLine(RubyLedgerText.unavailable, retry: false)
        } else if ledger.items.isEmpty {
            if ledger.loadFailed && !ledger.isLoading {
                stateLine(RubyLedgerText.failed, retry: true)
            } else if !ledger.hasLoaded || ledger.isLoading {
                stateLine(RubyLedgerText.loading, retry: false)
            } else {
                stateLine(RubyLedgerText.empty, retry: false)
            }
        } else {
            let today = now()
            listBox(cap: cap) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(RubyLedgerDay.sections(ledger.items)) { section in
                        dayHeader(RubyLedgerDay.heading(section.day, now: today))
                        ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                            if index > 0 {
                                Rectangle().fill(CheckTheme.border.opacity(0.6)).frame(height: 1)
                            }
                            row(item)
                        }
                    }
                    footer(ledger)
                }
            }
        }
    }

    private func dayHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(CheckTheme.secondaryText)
            .frame(maxWidth: .infinity, minHeight: Layout.dayHeaderHeight, alignment: .bottomLeading)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ item: RubyLedgerItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text([item.detail, RubyLedgerText.time(item.at, timeZone: timeZone)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text(RubyLedgerText.delta(item.delta))
                    .font(.callout.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(item.delta >= 0 ? CheckTheme.working : CheckTheme.primaryText)
                Text(RubyLedgerText.balanceAfter(item.balanceAfter))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
            .fixedSize()
        }
        .padding(.vertical, Layout.rowVerticalPadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RubyLedgerText.spoken(item, timeZone: timeZone))
    }

    /// 빈 · 실패 · 불러오는 중 · 닫힘 한 줄(실패면 [다시 시도]).
    private func stateLine(_ text: String, retry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if retry {
                PanelRetryButton { store.rubyLedger.refresh() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func footer(_ ledger: RubyLedgerStore) -> some View {
        if !ledger.hasMore && !ledger.loadMoreFailed && ledger.hasLoaded {
            // 다음 쪽이 없다(next_before_id null) — 목록 끝(안드로이드와 같은 글).
            Text(RubyLedgerText.reachedEnd)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 2)
        } else if ledger.hasMore || ledger.loadMoreFailed {
            VStack(spacing: 4) {
                if ledger.loadMoreFailed {
                    Text(RubyLedgerText.loadMoreFailed)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.danger)
                        .lineLimit(1)
                }
                if ledger.hasMore {
                    Button {
                        ledger.loadMore()
                    } label: {
                        Text(ledger.isLoadingMore ? RubyLedgerText.loadingMore : RubyLedgerText.loadMore)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CheckTheme.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(RoundedRectangle(cornerRadius: 7).fill(CheckTheme.accent.opacity(0.12)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .disabled(ledger.isLoadingMore)
                }
            }
            .padding(.top, 6)
        }
    }

    /// 목록 상자 — 지난 확성기와 같은 규약(앱: 내용 높이를 따르다 상한에서 스크롤 · 스냅샷: 같은 상한에서 자른다).
    @ViewBuilder
    private func listBox<Content: View>(cap: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        if clipsOverflowInsteadOfScroll {
            content()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .top)
                .frame(maxHeight: cap, alignment: .top)
                .clipped()
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                content().frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: cap)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
