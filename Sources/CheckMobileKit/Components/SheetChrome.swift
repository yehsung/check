#if os(iOS)
import SwiftUI

// 시트 머리 규칙(비평 "시트": 닫기 위치가 시트마다 왼쪽·오른쪽으로 갈리고 판돈 시트는 닫는 길이 둘이었다).
// **닫기는 왼쪽 위 유리 원형 ✕ 하나**(iOS 시트 관례 — 확인 동작이 있으면 오른쪽). 아래에 '취소' 버튼을 또 두지 않는다.

package enum SheetChromeText {
    package static let close = "닫기"
}

/// 내비게이션 스택이 없는 시트의 머리: [✕] 가운데 제목(+ 부제) [오른쪽 선택 동작].
package struct SheetHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let onClose: () -> Void
    private let closeStyle: GlassCircleStyle
    private let trailing: Trailing

    /// `closeStyle`: 〔1.0.28 맑은 유리 A〕 ✕ 원은 유리 시트(아잉이 이모티콘 고르기) 안에서만 `.liquid` — 불투명 시트 안에서는 그대로.
    package init(_ title: String, subtitle: String? = nil, closeStyle: GlassCircleStyle = .opaque,
                 onClose: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.onClose = onClose
        self.closeStyle = closeStyle
        self.trailing = trailing()
    }

    package var body: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(title)
                    .font(MobileTheme.type17)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, AingButtonMetrics.minimumTarget + MobileTheme.space3)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack {
                GlassCircleButton(systemImage: "xmark", accessibilityLabel: SheetChromeText.close, symbolSize: 17, style: closeStyle, action: onClose)
                Spacer(minLength: 0)
                trailing
            }
        }
        .frame(minHeight: 52)
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.top, MobileTheme.space3)
        .padding(.bottom, MobileTheme.space2)
    }
}

extension SheetHeader where Trailing == EmptyView {
    package init(_ title: String, subtitle: String? = nil, closeStyle: GlassCircleStyle = .opaque, onClose: @escaping () -> Void) {
        self.init(title, subtitle: subtitle, closeStyle: closeStyle, onClose: onClose) { EmptyView() }
    }
}

// MARK: - 위험한 동작 확인

/// 위험한 동작 확인(삭제 · 나가기 · 근무 종료 …)을 **불투명 시트**로 묻는다. 기권 확인만은 〔1.0.25 출시 전 · 대표 12-12〕 판 위 가운데 상자다(`AingCenterConfirm`).
///
/// 시스템 알림창(`.alert`)을 쓰지 않는 이유(w15 검증 medium 1 · 실측): 알림창 재질이 뒤 화면 색을 빨아들여 오목 나무판 위에서
/// 크림색(#D0BEA4)이 되고, 그 위 시스템 빨강 글자가 **1.9:1**(라이트) · 2.8:1(다크)까지 떨어졌다. 버튼 글자도 앱 토큰(`danger`)이
/// 아니라 시스템 빨강이라 색 뜻 규칙 밖이었다. 시트는 `presentationBackground` 로 카드 색을 불투명하게 깔 수 있어 뒤 화면과 무관하게
/// dangerTint 위 danger(4.5:1)가 보장된다.
///
/// 버튼 두 개는 세로로 쌓는다(큰 글자에서 가로 두 칸은 글자가 두 줄로 접힌다). 위가 확인 — 위험하면 `.destructive`, 아니면 주 단추 `.filled`
/// (〔B5 · C20〕 상점 사기 · 교환 · 공개 바꾸기 · 차단 풀기 · 그룹장 넘기기 길) — 아래가 취소(`.gray`). 읽는 차례도 제목 → 설명 → 확인 → 취소.
/// 뒤로(아래로 끌기) · 바깥 누름 = 취소(시트가 닫히며 `isPresented` 가 거짓이 된다 — 부르는 쪽 상태 그대로).
package struct AingConfirmSheet: View {
    private let title: String
    private let message: String?
    private let confirmTitle: String
    private let cancelTitle: String
    private let destructive: Bool
    private let onConfirm: () -> Void
    /// 〔1.0.27 · 9번〕 확인과 취소 사이 둘째 길(틴트) — 근무 중 로그아웃의 '근무는 두고 로그아웃'. 없으면 지금처럼 두 단추.
    private let secondaryTitle: String?
    private let onSecondary: (() -> Void)?
    private let onCancel: () -> Void
    @State private var measured: CGFloat = 200

    package init(
        title: String,
        message: String? = nil,
        confirmTitle: String,
        cancelTitle: String,
        destructive: Bool = true,
        secondaryTitle: String? = nil,
        onConfirm: @escaping () -> Void,
        onSecondary: (() -> Void)? = nil,
        onCancel: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
        self.destructive = destructive
        self.onConfirm = onConfirm
        self.secondaryTitle = secondaryTitle
        self.onSecondary = onSecondary
        self.onCancel = onCancel
    }

    /// 안쪽 간격(〔1.0.25 출시 전 · 대표 12-12〕 "화면 밑에 팝업창 창과 글자 간격이 왜 저따구야?" — 손잡이 바로 밑에 제목이 붙었다(위 12).
    /// 제목을 손잡이에서 떼고, 제목 · 설명은 한 덩이로 붙이고, 글과 단추 묶음은 떼어 놓는다).
    /// 값은 안드로이드 확인 시트와 같다(두 폰 한 모양 — `handoff/android-ceo-fixes-1212.md` ②). 맥 시험이 읽게 값은 `AingConfirmMetrics.swift` 에 둔다.
    package typealias Metrics = AingConfirmSheetMetrics

    package var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(MobileTheme.type17)
                .foregroundStyle(MobileTheme.label)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Metrics.titleToMessage)
            }
            VStack(spacing: Metrics.buttonGap) {
                AingButton(confirmTitle, kind: destructive ? .destructive : .filled, fillsWidth: true, action: onConfirm)
                if let secondaryTitle, let onSecondary {
                    AingButton(secondaryTitle, kind: .tinted, fillsWidth: true, action: onSecondary)
                }
                AingButton(cancelTitle, kind: .gray, fillsWidth: true, action: onCancel)
            }
            .padding(.top, Metrics.textToButtons)
        }
        .padding(.horizontal, Metrics.side)
        .padding(.top, Metrics.top)
        .padding(.bottom, Metrics.bottom)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: ConfirmSheetHeightKey.self, value: geo.size.height)
            }
        }
        .onPreferenceChange(ConfirmSheetHeightKey.self) { height in
            // 큰 글자에서 글이 접히면 시트도 그만큼 높아진다(고정 높이면 버튼이 잘린다).
            if height > 0 { measured = height }
        }
        .presentationDetents([.height(measured)])
        .presentationBackground(MobileTheme.surface)
        .presentationCornerRadius(MobileTheme.radiusCard)
        .presentationDragIndicator(.visible)
    }
}

private struct ConfirmSheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    /// `NavigationStack` 안 시트의 닫기: 왼쪽 위(`cancellationAction`) 유리 ✕ — `SheetHeader` 와 같은 자리·모양.
    package func sheetCloseButton(_ action: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: action) {
                    // 〔새 디자인 §10 · C12〕 기호 17 `label`(SheetHeader 유리 원과 같은 크기).
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(MobileTheme.label)
                }
                .accessibilityLabel(Text(SheetChromeText.close))
            }
        }
    }
}

// MARK: - 내비 머리

extension View {
    /// 스크롤한 내용이 **접힌 내비 머리 뒤로 비치지 않게** 한다 — 스크롤 뷰에 건다.
    ///
    /// 실측 결함(w15 검증 medium 5 · 낮음 4): iOS 26 기본 머리는 가장자리 효과가 물러서 제목·부제 뒤로 내용이 또렷하게 읽혔다.
    /// 오목 로비에서는 부제 '한 수 30초'가 밑으로 지나가는 파랑 [수락] 버튼 위에 얹혀 4.0:1 로 떨어졌고, 지금·설정·제보에서는
    /// 할 일 한 줄이 제목 옆에 그대로 겹쳐 보였다. `.hard` 는 머리 아래를 불투명하게 끊는다(시안 b2 의 머리도 불투명이다).
    /// iOS 18 에는 그 효과가 없어 `toolbarBackground(.visible)` 로 접는다.
    package func opaqueNavigationEdge() -> some View {
        modifier(AingHardScrollEdge())
    }
}

private struct AingHardScrollEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // iOS 26 에서는 `toolbarBackground(.visible)` 이 더해도 달라지지 않는다(실측: 같은 픽셀) — 가장자리 효과가 주인이다.
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content.toolbarBackground(.visible, for: .navigationBar)
        }
    }
}

// MARK: - 탭 막대 숨김

extension View {
    /// 이 화면이 떠 있는 동안 탭 막대를 숨긴다. **내비게이션 목적지(push 된 화면)의 루트 뷰**에 건다 — 탭 루트에 걸면 탭 막대가 통째로 사라진다.
    ///
    ///     GomokuMatchScreen(…)
    ///         .hidesTabBar(for: .gomokuMatch)
    ///
    /// 실체는 `.toolbar(.hidden, for: .tabBar)` 한 줄이다(뒤로 가면 시스템이 되살린다). 공용 수단으로 둔 이유는 숨기는 화면 목록을
    /// 한 곳에서 말하기 위해서다. 시뮬레이터 실측(w15 기반 부품 견본 `components/tabbar`): push 하면 숨고, 그 화면에서 시트를 띄웠다
    /// 닫아도 숨은 채이고, 뒤로 가면 다시 보인다.
    package func hidesTabBar(for screen: TabBarPolicy.Screen) -> some View {
        // 숨길지는 **정책이 답한다**(`TabBarPolicy.hidesTabBar(on:)`) — 그래서 그 답이 맥 스위트에서
        // 값으로 재는 자리가 되고, 폰 뷰를 못 보는 테스트도 "이 화면이 숨는가" 를 되물을 수 있다.
        toolbar(TabBarPolicy.hidesTabBar(on: screen) ? .hidden : .automatic, for: .tabBar)
    }
}
#endif
