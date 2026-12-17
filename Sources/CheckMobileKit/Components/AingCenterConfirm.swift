#if os(iOS)
import SwiftUI

// MARK: - 판 위 가운데 확인 상자(기권 확인)

/// 기권 확인을 **판 위 가운데 상자**로 묻는다 — 〔1.0.25 출시 전 · 대표 12-12〕.
///
/// 대표 원문: "기권창 저거는 하단에서 올라오는 박스가 아니라 그냥 안드로이드 고치기 전 처럼 가운데 팝업 창으로 하는게 자연스러워."
/// 그래서 예전 결정 B5('확인 창은 모두 아래 확인 시트로')를 **기권 확인에서만** 바꾼다. 게임 나가기 · 근무 종료 · 삭제 같은 다른 확인은
/// 그대로 아래 확인 시트(`AingConfirmSheet`)다. 고르는 것 · 결과 · 문구는 시트 때와 같다.
///
/// 모양은 안드로이드가 R02 로 바꾸기 전 가운데 상자(`BoardConfirmCard`)와 같은 값이다: 막 검정 32% · 상자 `surface` 불투명(뒤 색을 빨아들이지
/// 않는다 — 알림창 1.9:1 의 교훈은 그대로) · 모서리 28 · 폭 최대 420 · 바깥 24 · 안쪽 24 · 사이 12 · 제목 17 굵게 `label` ·
/// 설명 15 `label2` · 설명 → 첫 단추 28 · 단추 사이 12 · [확인](위험 색) 위 · [취소](회색) 아래. 글은 왼쪽 정렬.
/// 대상: 오목 · 체스(로봇 포함) · 뒤집기 · 테트리스 · 알까기 · 길 건너기 · 박치기 축구 · 언덕 1:1(안드로이드와 같은 곳 — 윷 · 줄다리기는 그대로).
/// 막 누름 · 보이스오버 닫기 몸짓 = 취소. 읽는 차례는 제목 → 설명 → 확인 → 취소.
package struct AingCenterConfirm: View {
    private let title: String
    private let message: String?
    private let confirmTitle: String
    private let cancelTitle: String
    private let destructive: Bool
    private let onConfirm: () -> Void
    private let onCancel: () -> Void

    /// 상자 값(안드로이드 옛 `BoardConfirmCard` 와 같은 수 — 두 폰이 같은 모양). 맥 시험이 읽게 값은 `AingConfirmMetrics.swift` 에 둔다.
    package typealias Metrics = AingCenterConfirmMetrics

    package init(
        title: String,
        message: String? = nil,
        confirmTitle: String,
        cancelTitle: String,
        destructive: Bool = true,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
        self.destructive = destructive
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(title)
                .font(MobileTheme.type17)
                .foregroundStyle(MobileTheme.label)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            AingButton(confirmTitle, kind: destructive ? .destructive : .filled, fillsWidth: true, action: onConfirm)
                .padding(.top, Metrics.buttonsExtraTop)
            AingButton(cancelTitle, kind: .gray, fillsWidth: true, action: onCancel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Metrics.padding)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                .fill(MobileTheme.surface)
        )
        // 상자 바탕이 누름을 받으므로 상자 안 누름은 막(취소)으로 새지 않는다. 바깥 여백 24 는 막 누름과 같다(안드로이드 옛 상자와 같다).
        .frame(maxWidth: Metrics.maxWidth)
        .padding(Metrics.outerMargin)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onCancel)
    }
}

extension View {
    /// 판 위 가운데 확인 상자(`AingCenterConfirm`)를 띄운다 — `.sheet(isPresented:)` 자리에 그대로 바꿔 끼운다.
    ///
    /// 화면 맨 위(내비 머리 · 상태 막대)까지 막으로 덮어야 해서 **투명한 전체 화면 덮개**에 그린다(화면 안 덮개는 시스템 내비 머리 아래에만
    /// 깔린다 — 뒤로 · ⋯ 이 밝은 채 눌린다). 덮개는 미끄러져 올라오지 않게 애니메이션 없이 세우고, 막 · 상자는 그 위에서 옅게 나타난다.
    /// 막을 누르면 `isPresented` 가 거짓이 된다(시트를 끌어내린 것과 같다 — 부르는 쪽 상태 그대로).
    package func aingCenterConfirm<Card: View>(isPresented: Binding<Bool>, @ViewBuilder card: @escaping () -> Card) -> some View {
        modifier(AingCenterConfirmPresenter(isPresented: isPresented, card: card))
    }
}

private struct AingCenterConfirmPresenter<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    let card: () -> Card
    /// 투명 덮개가 서 있는가(애니메이션 없이 바뀐다).
    @State private var coverUp = false
    /// 막 · 상자가 보이는가(옅게 나타나고 사라진다).
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, want in sync(want) }
            .fullScreenCover(isPresented: $coverUp) {
                AingCenterConfirmBackdrop(shown: shown, onScrimTap: { isPresented = false }, card: card)
                    .presentationBackground(.clear)
                    .onAppear {
                        guard isPresented else { return }
                        withAnimation(.easeOut(duration: 0.2)) { shown = true }
                    }
            }
    }

    private func sync(_ want: Bool) {
        var still = Transaction()
        still.disablesAnimations = true
        if want {
            if coverUp {
                withAnimation(.easeOut(duration: 0.2)) { shown = true }
            } else {
                withTransaction(still) { coverUp = true }
            }
        } else if coverUp {
            withAnimation(.easeIn(duration: 0.15)) {
                shown = false
            } completion: {
                // 사라지는 사이에 다시 열렸으면 덮개를 둔다.
                guard !isPresented else { return }
                withTransaction(still) { coverUp = false }
            }
        }
    }
}

private struct AingCenterConfirmBackdrop<Card: View>: View {
    let shown: Bool
    let onScrimTap: () -> Void
    let card: () -> Card

    var body: some View {
        ZStack {
            Color.black.opacity(AingCenterConfirm.Metrics.scrimOpacity)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onScrimTap)
                .accessibilityHidden(true)
            card()
                .scaleEffect(shown ? 1 : 0.96)
        }
        .opacity(shown ? 1 : 0)
    }
}
#endif
