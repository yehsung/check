import CheckCore
import Foundation

// 〔아이폰 1.0.24 · A02 본인 루비 내역〕 결재 #d_KHHsREmO0EVL(추천 11가지) · 서버 `ruby_ledger_page` 12-06 02:38 운영(#d_SQ2C6aK6RAgR).
// 계약 `.claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md` · 글 · 줄 규칙 · 스토어는 공용 코어 `RubyLedger.swift`(맥 a308f4ec)
// 그대로 — 세 기기 같은 글. 화면 규칙은 안드로이드 판 13(`android/android-v13-A02-done.md`)과 같다:
//  · 문 = 상점 안내 글 아래 '루비 내역 ›' 줄 + 상점 오른쪽 위 잔량 알약(나 탭 머리 루비 칩은 그대로 상점으로).
//  · 잔액 칸 = 응답 balance → 없으면 앱이 아는 잔액 → 둘 다 모르면 칸을 뺀다('–' 를 보이지 않는다).
//  · 다음 쪽 = 목록 끝 칸이 **실제로 놓이면** 저절로(실패면 저절로 다시 묻지 않는다 — [다시 시도]).

/// 화면 갈래(순수 — 맥 `swift test` 가 값으로 잰다).
enum MeRubyLedgerPhase: Equatable {
    /// 첫 쪽을 아직 못 받았다.
    case loading
    /// 함수 없음(404 · PGRST202) — 실패 줄이 아니다. 다음에 열면 다시 묻는다.
    case unavailable
    /// 첫 쪽 실패 · 받아 둔 줄도 없음 — [다시 시도].
    case failed
    /// 받았는데 줄이 없다.
    case empty
    /// 줄이 있다(첫 쪽을 다시 읽다 실패하면 `refreshFailed` 가 위에 한 줄).
    case list(refreshFailed: Bool)
}

/// 목록 아래 꼬리.
enum MeRubyLedgerFooter: Equatable {
    /// 다음 쪽이 있다 — 꼬리가 놓이면 저절로 부른다.
    case more
    case loadingMore
    /// 다음 쪽 실패 — 저절로 다시 묻지 않는다.
    case moreFailed
    /// `next_before_id` null — "처음 내역까지 다 봤어요".
    case end
}

@MainActor
enum MeRubyLedgerRules {
    static func phase(_ ledger: RubyLedgerStore) -> MeRubyLedgerPhase {
        if ledger.isAvailable == false { return .unavailable }
        if !ledger.items.isEmpty { return .list(refreshFailed: ledger.loadFailed) }
        if ledger.loadFailed { return .failed }
        if ledger.hasLoaded, !ledger.isLoading { return .empty }
        return .loading
    }

    static func footer(_ ledger: RubyLedgerStore) -> MeRubyLedgerFooter {
        if ledger.isLoadingMore { return .loadingMore }
        if ledger.loadMoreFailed { return .moreFailed }
        return ledger.hasMore ? .more : .end
    }

    /// 꼬리가 놓였을 때 다음 쪽을 저절로 부를까 — 다음 쪽이 있고 · 읽는 중이 아니고 · 실패 뒤가 아닐 때만.
    static func autoLoads(_ ledger: RubyLedgerStore) -> Bool {
        footer(ledger) == .more && !ledger.isLoading
    }

    /// 꼬리 `task(id:)` 의 열쇠 — 커서와 첫 쪽 읽는 중이 바뀔 때마다 다시 잰다. 커서만 보면 다시 열기(받아 둔 줄 + 읽는 중)에서
    /// 첫 쪽이 같은 커서로 돌아왔을 때 꼬리가 '불러오는 중'인 채 멈춘다(읽는 중이라 건너뛴 뒤 다시 잴 계기가 없다).
    static func autoLoadKey(_ ledger: RubyLedgerStore) -> String {
        "\(ledger.nextBeforeID.map(String.init) ?? "end")|\(ledger.isLoading)"
    }

    /// 머리 잔액: 응답 balance → 앱이 아는 잔액(상점 · 나 탭) → nil(칸을 뺀다).
    static func balance(ledger: Int?, known: Int?) -> Int? { ledger ?? known }

    /// 줄 아래 작은 글: 덧붙임 · 시각("판돈 5 · 수수료 1 · 14:05" · 덧붙임이 없으면 시각만).
    static func subline(_ item: RubyLedgerItem, timeZone: TimeZone = .current) -> String {
        [item.detail, RubyLedgerText.time(item.at, timeZone: timeZone)].compactMap { $0 }.joined(separator: " · ")
    }

    /// 받음(+ · 0 포함)은 초록, 씀은 기본 글자색(안드로이드 · 맥과 같다).
    static func isGain(_ item: RubyLedgerItem) -> Bool { item.delta >= 0 }
}

#if os(iOS)
import SwiftUI

/// 상점 안내 글 아래 '루비 내역 ›' 한 줄(시계 되감기 기호). 미션 줄과 같은 모양 관용(`InsetGroup` + `GroupRow` + `MeRowButtonStyle`).
struct MeRubyLedgerEntryRow: View {
    let action: () -> Void

    var body: some View {
        InsetGroup {
            Button(action: action) {
                GroupRow(divider: .none, minHeight: 50) {
                    AnyView(content)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MeRowButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(RubyLedgerText.entry))
            .accessibilityHint(Text(RubyLedgerText.openHint))
            .accessibilityAddTraits(.isButton)
        }
    }

    /// 〔새 디자인 2단계 · C09 ListCard 50〕 맨 기호 22 `label3`(회색 타일 없앰) · `type16` 500 · ›(강조색 없음).
    @ViewBuilder
    private var content: some View {
        Image(systemName: "clock.arrow.circlepath")
            .font(.system(size: 18, weight: .regular))
            .foregroundStyle(MobileTheme.label3)
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
        Text(RubyLedgerText.entry)
            .font(MobileTheme.type16.weight(.medium))
            .foregroundStyle(MobileTheme.label)
        Spacer(minLength: MobileTheme.space2)
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(MobileTheme.label3)
            .accessibilityHidden(true)
    }
}

/// 루비 내역 화면 — 맨 위 '지금 가진 루비' · 서울 날짜 묶음 · 줄(왼쪽 이름 · 덧붙임 · 시각 / 오른쪽 ±금액 · 잔액).
/// 설 때마다 첫 쪽부터 다시 읽는다(`open()`) · 떠나면 `close()`. 폴링 없음.
struct MeRubyLedgerView: View {
    let store: MeStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ledger = store.rubyLedger
        let phase = MeRubyLedgerRules.phase(ledger)
        let now = store.context.clock.now()
        List {
            if let balance = MeRubyLedgerRules.balance(ledger: ledger.balance, known: store.rubyBalance) {
                balanceRow(balance)
                    .cardSegmentRow(.of(index: 0, count: 1), padding: EdgeInsets(top: 14, leading: MobileTheme.cardPadding,
                                                                               bottom: 14, trailing: MobileTheme.cardPadding))
            }
            switch phase {
            case .loading:
                LoadingRow()
                    .cardListPlainRow(top: 16)
            case .unavailable:
                EmptyStateView(systemImage: "clock.arrow.circlepath", title: RubyLedgerText.unavailable, message: nil)
                    .cardListPlainRow(top: 16)
            case .failed:
                EmptyStateView(systemImage: "exclamationmark.triangle", title: RubyLedgerText.failed,
                               message: MobileLoadText.checkConnection, actionTitle: MobileLoadText.retry,
                               action: { ledger.refresh() })
                    .cardListPlainRow(top: 16)
            case .empty:
                EmptyStateView(systemImage: "clock.arrow.circlepath", title: RubyLedgerText.empty, message: nil)
                    .cardListPlainRow(top: 16)
            case .list(let refreshFailed):
                if refreshFailed {
                    LoadFailureRow(RubyLedgerText.failed, isRetrying: ledger.isLoading) { ledger.refresh() }
                        .cardListPlainRow(top: 12)
                }
                ForEach(RubyLedgerDay.sections(ledger.items)) { section in
                    Text(RubyLedgerDay.heading(section.day, now: now))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.label2)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                        .accessibilityAddTraits(.isHeader)
                        .cardListPlainRow(top: 18, bottom: 6)
                    ForEach(Array(section.items.enumerated()), id: \.element.id) { offset, item in
                        row(item)
                            .cardSegmentRow(.of(index: offset, count: section.items.count))
                    }
                }
                footer(ledger)
                    .cardListPlainRow(top: 12, bottom: 24)
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollContentBackground(.hidden)
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(RubyLedgerText.title)
        .navigationBarTitleDisplayMode(.inline)
        .hidesTabBar(for: .shop)
        .refreshable { await ledger.refresh()?.value }
        .onAppear { ledger.open() }
        .onDisappear { ledger.close() }
    }

    private func balanceRow(_ balance: Int) -> some View {
        HStack(spacing: MobileTheme.space2) {
            Text(RubyLedgerText.balanceHeading)
                .font(.body)
                .foregroundStyle(MobileTheme.label)
            Spacer(minLength: MobileTheme.space2)
            RubyIcon(size: 22)
            Text("\(balance)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RubyLedgerText.balanceSpoken(balance)))
    }

    private func row(_ item: RubyLedgerItem) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MobileTheme.space2))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.label)
                    .font(MobileTheme.type16.weight(.medium))
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                Text(MeRubyLedgerRules.subline(item))
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .monospacedDigit()
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: MobileTheme.space2) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                // 〔새 디자인 2단계〕 + = `accent` · − = `label2`(옛 근무 초록 · label — 민트는 근무 중에만).
                Text(RubyLedgerText.delta(item.delta))
                    .font(MobileTheme.type16Strong)
                    .monospacedDigit()
                    .foregroundStyle(MeRubyLedgerRules.isGain(item) ? MobileTheme.accent : MobileTheme.label2)
                Text(RubyLedgerText.balanceAfter(item.balanceAfter))
                    .font(MobileTheme.type13)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label2)
            }
        }
        // 줄 최소 56(위아래 10 + 36 — 두 줄 줄).
        .frame(minHeight: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RubyLedgerText.spoken(item)))
    }

    /// 꼬리 — 놓이면(`task(id:)`) 다음 쪽을 저절로. 커서가 바뀌면 다시 잰다(쪽이 짧아 화면이 안 차도 끝까지 잇는다).
    /// 실패 뒤에는 저절로 다시 묻지 않는다 — [다시 시도].
    @ViewBuilder
    private func footer(_ ledger: RubyLedgerStore) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            switch MeRubyLedgerRules.footer(ledger) {
            case .more, .loadingMore:
                ProgressView()
                Text(RubyLedgerText.loadingMore)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
            case .moreFailed:
                Text(RubyLedgerText.loadMoreFailed)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                Button(MobileLoadText.retry) { ledger.loadMore() }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MobileTheme.accent)
            case .end:
                Text(RubyLedgerText.reachedEnd)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label3Text)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .combine)
        .task(id: MeRubyLedgerRules.autoLoadKey(ledger)) {
            if MeRubyLedgerRules.autoLoads(ledger) { ledger.loadMore() }
        }
    }
}
#endif
