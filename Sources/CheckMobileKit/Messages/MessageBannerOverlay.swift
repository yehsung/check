#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

/// 〔1.0.25 · B10 · #d_SYtpjKuTFxfA〕 새 글 배너 — 앱을 보고 있을 때 다른 1:1 대화 · 그룹 방 새 글이 위에서 내려오는 카드.
/// 판정(받기 · 차례 · 5초 · 묵은 글 버리기)은 `MessageBannerStore` 에 있다 — 이 파일은 그리기와 손짓만 한다.
///
/// - 자리 · 모양 · 움직임: 확성기 배너와 같다(`MobileTabsView` 위쪽 · 세이프에어리어 아래 · 유리 둥근 카드 · 미끄러져 내려오고 올라감).
///   어두운 · 밝은 모드는 테마 색만 달라지고 구성은 같다(대표 상시 규칙 #r_HxsSbcUerv2o).
/// - 카드: 얼굴(1:1 = 상대 얼굴 · 그룹 방 = 그룹 표지, 32) · 제목(알림 제목 — 보낸 사람 또는 그룹 이름) · [닫기] / 본문 두 줄(서식 · 이모티콘 토큰 벗김).
/// - 손: 누르면 닫히고 알림을 눌렀을 때와 같은 곳이 열린다. 위로 쓸거나 [닫기]면 닫기만. 손가락을 대는 동안 5초가 멈추고 떼면 처음부터.
///   **카드만** 손을 받는다 — 바깥은 빈 자리라 터치가 아래 화면으로 간다.
/// - 보이스오버: 뜨면 한 번 읽어 주고(라벨 = 제목, 본문), 저절로 닫히지 않는다. 동작 '대화 열기' · '닫기'.
struct MessageBannerOverlay: View {
    let model: MobileAppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardHeight: CGFloat = MegaphoneBannerPhoneRules.assumedCardHeight

    private var store: MessageBannerStore { model.messageBanner }

    var body: some View {
        ZStack(alignment: .top) {
            if let banner = store.current {
                MessageBannerInteractiveCard(
                    banner: banner,
                    store: store,
                    face: { face(for: banner) }
                )
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.top, MegaphoneBannerPhoneRules.topGap)
                .transition(transition)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.25), value: store.current?.id)
        .onAppear {
            store.holdsAutoDismiss = { UIAccessibility.isVoiceOverRunning }
            #if DEBUG
            // 〔1.0.28〕 데모 장면(`-AingCheckDemoMessages msgbanner`) — 유리 띠 캡처용. 저절로 닫지 않는다. 데모가 아니면 아무것도 안 한다.
            if let banner = MessagesDemoLaunch.messageBannerDemo(isDemo: model.context.isDemo, now: model.context.clock.now()) {
                store.holdsAutoDismiss = { true }
                MessagesDemoLaunch.afterBannerSettles { store.present(banner) }
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            store.autoDismissHoldChanged()
        }
        .onChange(of: store.current?.id) { _, _ in
            guard let banner = store.current else { return }
            AccessibilityNotification.Announcement(MessageBannerText.accessibilityLabel(title: banner.title, body: banner.body)).post()
        }
    }

    /// 1:1 = 상대 얼굴(사진 → 착용 캐릭터 → 이니셜), 그룹 방 = 그룹 표지(사진 → 첫 글자 네모).
    @ViewBuilder
    private func face(for banner: MessageBanner) -> some View {
        if let team = banner.teamID {
            GroupBadgeIcon(name: banner.title, url: groupPhotoURL(team), size: MessageBannerRules.faceSize)
                .accessibilityHidden(true)
        } else {
            PersonAvatar(name: banner.title, url: banner.peerID.flatMap { model.messages.peerAvatarURL(for: $0) },
                         userID: banner.peerID, size: MessageBannerRules.faceSize, scalesWithText: false)
                .accessibilityHidden(true)
        }
    }

    private func groupPhotoURL(_ team: String) -> URL? {
        model.groups.cards[team]?.photoURL
            ?? model.groups.cards.first { $0.key.lowercased() == team.lowercased() }?.value.photoURL
    }

    /// 들어올 때 0.25초 내려오고, 나갈 때 0.2초 올라간다(확성기 배너와 같다). 동작 줄이기면 페이드만.
    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        let hidden = MegaphoneBannerPhoneRules.slideOutOffset(cardHeight: cardHeight)
        return .asymmetric(
            insertion: .offset(y: hidden).animation(.easeOut(duration: 0.25)),
            removal: .offset(y: hidden).animation(.easeIn(duration: 0.2))
        )
    }
}

/// 카드 한 장 + 손짓(누르고 있기 · 위로 쓸기 · 누르기). 끌림 상태는 카드마다 따로 쥔다(다음 장은 0 에서 시작).
private struct MessageBannerInteractiveCard<Face: View>: View {
    let banner: MessageBanner
    let store: MessageBannerStore
    @ViewBuilder let face: () -> Face
    @State private var dragOffset: CGFloat = 0
    @State private var isPressing = false

    var body: some View {
        card
            .id(banner.id)
            .contentShape(RoundedRectangle(cornerRadius: MegaphoneBannerPhoneRules.cornerRadius, style: .continuous))
            // 누르기 = 그 대화 열기. [닫기] 단추의 누름은 단추가 먼저 받는다(안의 단추가 바깥 누르기보다 앞선다).
            .onTapGesture { store.open() }
            .simultaneousGesture(pressAndSwipe)
            .offset(y: dragOffset)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(MessageBannerText.accessibilityLabel(title: banner.title, body: banner.body)))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.open() }
            .accessibilityAction(named: Text(MessageBannerText.openAction)) { store.open() }
            .accessibilityAction(named: Text(MessageBannerText.close)) { store.dismissCurrent() }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                face()
                Text(banner.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Button {
                    store.dismissCurrent()
                } label: {
                    Text(MessageBannerText.close)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Text(MessageBannerText.shownBody(banner.body))
                .font(.subheadline)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(MessageBannerRules.bodyLineLimit)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 12)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.top, 2)
        .padding(.bottom, 12)
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 떠 있는 유리(반경 그대로) — iOS 18 은 지금 불투명 바탕.
        .liquidGlass(in: RoundedRectangle(cornerRadius: MegaphoneBannerPhoneRules.cornerRadius, style: .continuous)) {
            GlassBackground(shape: RoundedRectangle(cornerRadius: MegaphoneBannerPhoneRules.cornerRadius, style: .continuous))
        }
    }

    /// 손가락이 닿는 순간 멈추고, 놓을 때 위로 쓸었으면 닫고 아니면 제자리로 돌아가 다시 센다(확성기 배너와 같은 손).
    private var pressAndSwipe: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if !isPressing {
                    isPressing = true
                    store.pauseTimer()
                }
                dragOffset = MegaphoneBannerPhoneRules.dragOffset(translation: value.translation.height)
            }
            .onEnded { value in
                isPressing = false
                if MegaphoneBannerPhoneRules.swipeDismisses(
                    translation: value.translation.height,
                    predictedEnd: value.predictedEndTranslation.height
                ) {
                    store.dismissCurrent()
                } else {
                    withAnimation(.spring(duration: 0.25)) { dragOffset = 0 }
                    store.resumeTimer()
                }
            }
    }
}
#endif
