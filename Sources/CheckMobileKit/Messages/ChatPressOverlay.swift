#if os(iOS)
import CheckCore
import SwiftUI
import Translation
import UIKit

// MARK: - 〔1.0.27 · A06 · 대표 #d_hSyK06x0Zqj9 '인스타처럼'〕 말풍선 꾹 누르기 덮개(iOS 화면)
//
// 1:1 대화 · 그룹 대화방의 모든 말풍선(글 · 이모티콘 · 사진 · 지운 글 자리표)이 같은 덮개를 연다(규칙 · 글 · 위치는 `ChatPressRules.swift`).
// - 길게 누르면(0.35초) 가벼운 햅틱 한 번 · 글 고르기(파란 선택 · 손잡이 · 시스템 편집 메뉴)는 없다.
// - 뒤: 화면 전체(머리 · 입력줄까지)를 흐린 막으로 덮는다(재질 블러 + 테마 유리색 55% — 두 모드는 색만 다르다). 빈 곳을 누르면 닫힌다.
// - 누른 말풍선: 제자리에서 1.04배로 살짝 커지며 그림자로 떠오른다(말풍선 쪽 끝 기준). 얼굴 · 이름 · 시각 · 반응 알약은 같이 뜨지 않는다.
// - 위 반응 막대(말풍선 위 8) · 아래 메뉴 카드(말풍선 아래 8 · 폭 228 · 보낸 때 + 줄들).
// - 줄을 누르면 덮개를 닫고(애니메이션 없이) 그 일을 한다 — 신고 · 차단 · 가리기 · 지우기는 각자의 확인 시트로 간다.
// 덮개는 앱 루트(탭 · 내비 머리 위)에 그린다(`ChatPressHost`) — 전체 화면 덮개로 띄우면 뒤 대화 화면이 내려가 탭이 처음으로 돌아갔다(시제품 실측).

/// 메뉴 카드 한 줄(종류 · 글 · 할 일).
struct ChatPressItem: Identifiable {
    let row: ChatPressRow
    let title: String
    let action: () -> Void
    var id: Int { row.rawValue }
}

/// 덮개 한 장 — 대화 화면이 누른 말풍선으로 짓는다.
struct ChatPressRequest: Identifiable {
    let id = UUID()
    /// 누른 말풍선의 화면 좌표(`.global`).
    let frame: CGRect
    let isMine: Bool
    /// 카드 맨 위 '오늘 13:52'.
    let sentLine: String
    /// 반응 막대(nil = 달 수 없는 글 — 막대 없음). `mine` = 내가 이미 단 반응(칸이 칠해진다).
    let reactions: (mine: ChatReactionKind?, pick: (ChatReactionKind) -> Void)?
    let items: [ChatPressItem]
    /// 떠오를 말풍선(얼굴 · 시각 · 알약 없이 말풍선만).
    let bubble: AnyView
}

/// 덮개를 띄우고 닫는 곳 — 루트가 하나 쥐고 환경으로 내려 준다(대화 화면 둘이 같은 것을 쓴다).
@MainActor
@Observable
final class ChatPressPresenter {
    private(set) var request: ChatPressRequest?
    /// 덮개가 떠 있다 — 길게 누른 손을 떼며 들어온 말풍선 안 단추 누름(사진 크게 보기 등)을 거른다.
    var isPresenting: Bool { request != nil }
    /// [번역] — 덮개를 닫은 뒤 루트가 시스템 번역 창을 띄운다.
    var translating: String?

    func present(_ request: ChatPressRequest) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeOut(duration: 0.18)) { self.request = request }
    }

    func dismiss() {
        guard request != nil else { return }
        withAnimation(.easeOut(duration: 0.15)) { request = nil }
    }

    /// 줄 누름 — 덮개를 애니메이션 없이 닫고 그 일을 한다.
    func perform(_ action: @escaping () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { request = nil }
        action()
    }
}

/// 루트가 맨 위에 그리는 덮개 자리. 덮개가 없을 때는 누름을 받지 않는다.
struct ChatPressHost: View {
    @Bindable var presenter: ChatPressPresenter

    var body: some View {
        ZStack {
            if let request = presenter.request {
                ChatPressOverlay(request: request, presenter: presenter)
                    .transition(.opacity)
                    .id(request.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(presenter.request != nil)
        .translationPresentation(isPresented: Binding(get: { presenter.translating != nil },
                                                      set: { if !$0 { presenter.translating = nil } }),
                                 text: presenter.translating ?? "")
    }
}

/// 덮개 한 장(흐린 막 · 떠오른 말풍선 · 반응 막대 · 메뉴 카드).
struct ChatPressOverlay: View {
    let request: ChatPressRequest
    let presenter: ChatPressPresenter
    @State private var lifted = false

    private var cardHeight: CGFloat { ChatPressLayout.cardHeight(rows: request.items.count) }

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let bubble = request.frame.offsetBy(dx: -origin.x, dy: -origin.y)
            let width = geo.size.width
            let barSpace = request.reactions == nil ? 0 : ChatPressLayout.barHeight + ChatPressLayout.gap
            let cardSpace = request.items.isEmpty ? 0 : ChatPressLayout.gap + cardHeight
            let shift = ChatPressLayout.shift(barTop: bubble.minY - barSpace, cardBottom: bubble.maxY + cardSpace,
                                              top: geo.safeAreaInsets.top, bottom: geo.size.height - geo.safeAreaInsets.bottom)
            ZStack(alignment: .topLeading) {
                // 뒤 흐린 막 — 빈 곳을 누르면 닫힌다.
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(MobileTheme.glass.opacity(0.55))
                    .contentShape(Rectangle())
                    .onTapGesture { presenter.dismiss() }
                    .accessibilityElement()
                    .accessibilityLabel(Text(ChatPressText.close))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { presenter.dismiss() }
                if let reactions = request.reactions {
                    ChatReactionPicker(mine: reactions.mine) { kind in
                        presenter.perform { reactions.pick(kind) }
                    }
                    .background(Capsule().fill(MobileTheme.surface).aingEdge(Capsule()))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 4)
                    .frame(width: ChatPressLayout.barWidth, height: ChatPressLayout.barHeight)
                    .position(x: ChatPressLayout.alignedCenter(width: ChatPressLayout.barWidth, bubble: bubble, isMine: request.isMine, screenWidth: width),
                              y: bubble.minY + shift - ChatPressLayout.gap - ChatPressLayout.barHeight / 2)
                }
                request.bubble
                    .frame(width: bubble.width, height: bubble.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .scaleEffect(lifted ? ChatPressLayout.liftScale : 1, anchor: request.isMine ? .trailing : .leading)
                    .shadow(color: .black.opacity(lifted ? 0.22 : 0), radius: 12, y: 6)
                    .position(x: bubble.midX, y: bubble.midY + shift)
                if !request.items.isEmpty {
                    card
                        .frame(width: ChatPressLayout.cardWidth)
                        .position(x: ChatPressLayout.alignedCenter(width: ChatPressLayout.cardWidth, bubble: bubble, isMine: request.isMine, screenWidth: width),
                                  y: bubble.maxY + shift + ChatPressLayout.gap + cardHeight / 2)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { presenter.dismiss() }
        .onAppear {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) { lifted = true }
        }
    }

    /// 메뉴 카드: 맨 위 보낸 때(12 · `label2`) · 줄(높이 46 · 그림 18 · 글 16 · 사이 14).
    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            Text(request.sentLine)
                .font(MobileTheme.type12)
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
                .frame(height: ChatPressLayout.timeHeight, alignment: .bottom)
                .padding(.horizontal, 16)
                .padding(.bottom, 2)
            ForEach(request.items) { item in
                Button {
                    presenter.perform(item.action)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: item.row.symbol)
                            .font(.system(size: 18, weight: .regular))
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(MobileTheme.type16)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(item.row.isDestructive ? MobileTheme.danger : MobileTheme.label)
                    .padding(.horizontal, 16)
                    .frame(height: ChatPressLayout.rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, ChatPressLayout.cardBottomPadding)
        .frame(height: cardHeight, alignment: .top)
        .background(shape.fill(MobileTheme.surface).aingEdge(shape))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        // 카드 글은 자라지 않는 칸(높이 46)에 있다 — 아주 큰 글자에서 넘치지 않게 위를 막는다.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

extension View {
    /// 말풍선의 화면 좌표를 재 둔다(덮개가 같은 자리에 떠오른다).
    func chatPressFrame(_ frame: Binding<CGRect>) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame.wrappedValue = $0 }
    }

    /// 이모티콘 · 사진 · 자리표 말풍선의 길게 누르기(0.35초 — 글 말풍선은 글 칸(UIKit)이 받는다 · `MessagesBubbleTextUIView.onLongPress`).
    /// 안에 누름 단추가 있는 사진은 단추와 함께 돈다 — 덮개가 열린 뒤 손을 떼며 들어온 단추 누름은 부르는 쪽이 거른다(`isPresenting`).
    /// nil = 길게 눌러도 아무것도 열지 않는다(내 지운 글 자리표 · 보내는 중).
    func chatPressGesture(_ onPress: (() -> Void)?) -> some View {
        simultaneousGesture(LongPressGesture(minimumDuration: ChatPressTiming.minimumDuration).onEnded { _ in onPress?() },
                            isEnabled: onPress != nil)
    }
}

/// 지운 글 자리표 — 그룹 '가린 글'과 같은 꼴(각주 기울임 · `label2` · 테두리 `separator` · 반경 18). 1:1 · 그룹이 같이 쓴다.
struct ChatUnsentPlaceholder: View {
    var body: some View {
        Text(ChatUnsendRules.placeholder)
            .font(.footnote.italic())
            .foregroundStyle(MobileTheme.label2)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MobileTheme.separator))
    }
}

/// [번역] — 글 말풍선에 늘 세운다(시스템 번역 창이 지원 안 되는 말을 스스로 알린다 · 1.0.17 편집 메뉴의 '번역'과 같은 자리).
enum ChatPressTranslation {
    static let isAvailable = true
}

enum ChatPressTiming {
    /// 길게 누르기(인계 A06 1 — 0.35초).
    static let minimumDuration: Double = 0.35
}
#endif
