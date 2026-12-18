#if os(iOS)
import SwiftUI

/// 〔1.0.25 · A04 · #d_L1GVZpIsbMRG〕 처음 쓰는 사람 첫 안내 — 넘기는 네 장(안드로이드 판 14 `FirstRunGuidePages` 와 같은 구성 · 같은 글자).
///
/// 위 오른쪽 [건너뛰기](자리는 늘 같고 마지막 장은 글자만 숨긴다) · 가운데 장(아잉 초상 132 + 기호 · 제목 · 한두 줄) · 점 넷 ·
/// 아래 [다음](손가락으로 넘겨도 된다) — 마지막 장은 [알림 켜기] · [나중에]. 아래 칸 높이는 장마다 같아 [다음]이 흔들리지 않는다.
/// 밝은 · 어두운 모드는 색만 다르고 구성이 같다(#r_HxsSbcUerv2o). 판정 · 끝내기는 앱 모델(`MobileAppModel+FirstRunGuide`).
struct MobileFirstRunGuideView: View {
    let model: MobileAppModel
    @State private var page = 0
    @State private var isFinishing = false

    private var pages: [MobileFirstRunGuideText.Page] { MobileFirstRunGuideText.pages }
    private var isLast: Bool { MobileFirstRunGuideText.isLast(page) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                // 자리는 늘 같다(마지막 장은 아래 [나중에]가 같은 일을 해서 글자만 숨긴다 — 장마다 위치가 흔들리지 않게).
                ZStack {
                    if !isLast {
                        AingButton(MobileFirstRunGuideText.skip, kind: .plain, size: .md) { finishLater() }
                            .disabled(isFinishing)
                    }
                }
                .frame(minHeight: 44)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.space2)

            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.element.key) { index, item in
                    GuidePage(page: item).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            PageDots(page: page, count: pages.count)

            VStack(spacing: MobileTheme.space1) {
                if isLast {
                    AingButton(MobileFirstRunGuideText.allow, kind: .filled, size: .lg, fillsWidth: true) { finishAllow() }
                        .disabled(isFinishing)
                    AingButton(MobileFirstRunGuideText.later, kind: .plain, size: .md, fillsWidth: true) { finishLater() }
                        .disabled(isFinishing)
                } else {
                    AingButton(MobileFirstRunGuideText.next, kind: .filled, size: .lg, fillsWidth: true) {
                        withAnimation { page = MobileFirstRunGuideText.nextPage(after: page) }
                    }
                    // 마지막 장의 두 단추와 높이를 맞춘다 — [다음]이 장마다 같은 자리에 있게.
                    Color.clear.frame(height: 44).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space4)
            .padding(.bottom, MobileTheme.space2)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .tint(MobileTheme.accent)
        #if DEBUG
        // 〔1.0.27 · 11번〕 캡처 전용(`-AingCheckDemo1027 firstrun-3`) — 셋째 장을 연다.
        .task {
            let arguments = ProcessInfo.processInfo.arguments
            guard let index = arguments.firstIndex(of: "-AingCheckDemo1027"), arguments.indices.contains(index + 1),
                  let n = Int(arguments[index + 1].replacingOccurrences(of: "firstrun-", with: "")) else { return }
            page = max(0, min(n - 1, pages.count - 1))
        }
        #endif
    }

    private func finishAllow() {
        guard !isFinishing else { return }
        isFinishing = true
        Task { await model.firstRunGuideAllow() }
    }

    private func finishLater() {
        guard !isFinishing else { return }
        isFinishing = true
        model.firstRunGuideLater()
    }
}

private struct GuidePage: View {
    let page: MobileFirstRunGuideText.Page

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    CharacterPortrait(id: "aing", mood: page.working ? .working : .plain, size: 132,
                                      badge: .symbol(page.symbol), ringGap: MobileTheme.background, framed: false)
                        .accessibilityHidden(true)
                    Text(page.title)
                        .font(MobileTheme.title(.title2))
                        .foregroundStyle(MobileTheme.label)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, MobileTheme.space6)
                    Text(page.body)
                        .font(.body)
                        .foregroundStyle(MobileTheme.label2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, MobileTheme.space3)
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                // 폭은 화면 폭으로 못 박는다(큰 글자에서 글자가 화면 밖으로 잘리지 않게 — 알림 설명 시트와 같은 까닭).
                .frame(width: min(proxy.size.width, 520))
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct PageDots: View {
    let page: Int
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == page ? MobileTheme.accent : MobileTheme.label3)
                    .frame(width: index == page ? 8 : 6, height: index == page ? 8 : 6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MobileFirstRunGuideText.pageLabel(index: page, count: count))
    }
}
#endif
