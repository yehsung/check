#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

/// 확성기 배너(폰) — 앱을 보고 있으면 어느 탭이든 위에서 내려오는 카드(계약 docs/plan/megaphone-banner-contract.md — 폰 배너).
///
/// - 자리: `MobileTabsView` 의 `TabView` 에 `.overlay(alignment: .top)` 로 붙는다. 세이프에어리어 아래에 놓인다 — 이 화면은
///   `ignoresSafeArea` 를 쓰지 않는다(상태바·다이내믹 아일랜드를 덮지 않는다). 좌우 여백 `MobileTheme.sideMargin`.
/// - 손: **카드만** 손을 받는다. 바깥은 빈 자리라 터치가 그대로 아래 화면(게임 캔버스 포함)으로 간다 — 화면 가득한 틀·바탕을 두지 마라.
///   누르고 있는 동안 보여 주는 시간(코어 `MegaphoneBannerRules.displaySeconds` — 1분) 타이머가 멈추고(`pauseTimer`),
///   놓으면 다시 센다(`resumeTimer`). 위로 쓸거나 [닫기]를 누르면 닫힌다. 아무것도 안 하면 그 시간 뒤 스스로 올라간다.
///   ★ 보이스오버가 켜져 있으면 저절로 올리지 않는다(코어 `holdsAutoDismiss` — 정해진 시간 안에 본문을 다 듣는다고 보장할 수 없다). [닫기] 동작으로만 닫힌다.
///   켬·끔은 `voiceOverStatusDidChangeNotification` 으로 다시 판단한다.
/// - 단추: [닫기] 하나뿐이다(2026-10-30 사용자 결정 — [답장]을 걷었다).
/// - 움직임: 위에서 미끄러져 내려오고 올라가며 나간다(이동만 — 불투명도는 이징하지 않는다). 동작 줄이기면 페이드만.
/// - 미룸: 시트·풀스크린 커버 · 대결 화면 · 미니게임 판(`MobileAppModel.isMegaphoneBannerDeferred`). 시트는 SwiftUI 가 알려 주지 않으므로
///   떠 있거나 기다리는 배너가 있을 때만 1초마다 다시 본다.
struct MegaphoneBannerOverlay: View {
    let model: MobileAppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardHeight: CGFloat = MegaphoneBannerPhoneRules.assumedCardHeight

    private var store: MegaphoneBannerStore { model.megaphoneBanner }

    var body: some View {
        // 〔1.0.25 · B10〕 새 글 배너가 떠 있거나 기다리는 동안도 고리를 돌린다 — 화면이 바빠지면 내리고, 확성기가 닫히면 기다리던 글을 띄운다.
        let message = model.messageBanner
        let pollKey = MegaphoneBannerPhoneRules.deferralPollKey(
            currentID: store.current?.id,
            queueCount: store.queue.count + MessageBannerRules.pollWeight(hasCurrent: message.current != nil, hasPending: message.pending != nil)
        )
        ZStack(alignment: .top) {
            if let banner = store.current {
                MegaphoneBannerInteractiveCard(
                    banner: banner,
                    store: store,
                    onClose: { store.dismissCurrent() }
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
            // 데모 장면(`-AingCheckDemoMessages banner`) — 배너 모양 캡처용. 데모가 아니면 아무것도 안 한다.
            if let body = MessagesDemoLaunch.megaphoneBannerBody(isDemo: model.context.isDemo) {
                store.presentFromPush(megaphoneID: "demo-\(UUID().uuidString)", senderName: "소라", body: body,
                                      senderID: "d0000000-0000-4000-8000-0000000000b2")
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            store.autoDismissHoldChanged()
        }
        .onChange(of: model.games.isAnyMatchScreenVisible) { _, _ in
            model.syncMegaphoneBannerDeferral()
        }
        .task(id: pollKey) {
            // 열쇠가 바뀐 그 자리에서 한 번(확성기가 닫힌 순간 기다리던 새 글이 1초를 기다리지 않게 — 안드로이드 셸과 같다).
            model.syncMegaphoneBannerDeferral()
            guard pollKey != nil else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(MegaphoneBannerPhoneRules.deferralPollSeconds))
                guard !Task.isCancelled else { return }
                model.syncMegaphoneBannerDeferral()
            }
        }
    }

    /// 들어올 때 0.25초 내려오고, 나갈 때 0.2초 올라간다. 동작 줄이기면 페이드만.
    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        let hidden = MegaphoneBannerPhoneRules.slideOutOffset(cardHeight: cardHeight)
        return .asymmetric(
            insertion: .offset(y: hidden).animation(.easeOut(duration: 0.25)),
            removal: .offset(y: hidden).animation(.easeIn(duration: 0.2))
        )
    }
}

/// 카드 한 장 + 손짓(누르고 있기 · 위로 쓸기). 끌림 상태는 카드마다 따로 쥔다(다음 장은 0 에서 시작).
private struct MegaphoneBannerInteractiveCard: View {
    let banner: MegaphoneBanner
    let store: MegaphoneBannerStore
    let onClose: () -> Void
    @State private var dragOffset: CGFloat = 0
    @State private var isPressing = false

    var body: some View {
        MegaphoneBannerCard(banner: banner, onClose: onClose)
            .id(banner.id)
            .contentShape(RoundedRectangle(cornerRadius: MegaphoneBannerPhoneRules.cornerRadius, style: .continuous))
            .simultaneousGesture(pressAndSwipe)
            .offset(y: dragOffset)
            .accessibilityAction(named: Text(MegaphoneBannerPhoneText.close)) { onClose() }
    }

    /// 손가락이 닿는 순간 멈추고, 놓을 때 위로 쓸었으면 닫고 아니면 제자리로 돌아가 다시 센다.
    /// 전역 좌표로 잰다 — 카드가 손을 따라 움직여도 끌린 양이 흔들리지 않는다. 안의 버튼 탭과 함께 산다(`simultaneousGesture`).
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

/// 카드 모양(새 디자인 SCREENS §3 확성기 띠 · 대표 #d_4ipI2nzxoLHP): 떠 있는 유리 카드(모서리 24 · 그림자 없음 · 안쪽 16) ·
/// 윗줄 = 얼굴 32 · 이름 `type15` 600 · 확성기 선 기호 16 `accent` · 오른쪽 ✕ 원 30(누름 44) /
/// 본문 `type16` 600(최대 4줄 — 넘치면 [더 보기] 작은 보조 단추로 같은 자리에서 펼친다). 표시 규칙 · 자리 · 시간은 그대로.
private struct MegaphoneBannerCard: View {
    let banner: MegaphoneBanner
    let onClose: () -> Void
    /// [더 보기]를 눌러 전체 글로 펼쳤다. 카드는 배너마다 새로 서므로(`.id(banner.id)`) 다음 배너는 다시 접힌다.
    @State private var isExpanded = false
    /// 같은 폭 · 같은 글꼴로 잰 전체 글 높이와 접힌(4줄) 높이 — 넘침 판정(`MegaphoneBannerPhoneRules.needsMore`).
    @State private var fullHeight: CGFloat = 0
    @State private var foldedHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PersonAvatar(name: banner.senderName, url: banner.senderAvatarURL, userID: banner.senderID, size: 32)
                Text(banner.senderName)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                Image(systemName: "megaphone")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(MobileTheme.accent)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                MegaphoneBannerCloseButton(action: onClose)
            }
            // 서식 기호 · 이모티콘 토큰을 벗긴 글(1.0.17 — 맥 배너와 같은 `ChatMarkdown.plainPreview`). 링크는 누를 수 없는 글자다(맥과 같다).
            // 보이스오버 라벨(아래)도 같은 함수를 지난다.
            Text(MegaphoneBannerPhoneText.shownBody(banner.body))
                .font(MobileTheme.type16Strong)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(isExpanded ? nil : MegaphoneBannerPhoneRules.bodyLineLimit)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    if !isExpanded { foldedHeight = height }
                }
                // 같은 폭 · 같은 글꼴의 줄 제한 없는 글을 숨겨 깔아 전체 높이를 잰다(넘치는지 알 길이 SwiftUI 엔 이것뿐이다).
                .background(alignment: .topLeading) {
                    Text(MegaphoneBannerPhoneText.shownBody(banner.body))
                        .font(MobileTheme.type16Strong)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hidden()
                        .accessibilityHidden(true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                }
            // 단추는 넘칠 때의 [더 보기] 하나(Btn.sec.s) — 닫기는 윗줄 ✕ 가 맡는다.
            if !isExpanded && MegaphoneBannerPhoneRules.needsMore(fullHeight: fullHeight, foldedHeight: foldedHeight) {
                AingButton(MegaphoneBannerPhoneText.more, kind: .gray, size: .sm) {
                    withAnimation(.spring(duration: 0.25)) { isExpanded = true }
                }
            }
        }
        .padding(16)
        .background(GlassBackground(shape: RoundedRectangle(cornerRadius: MegaphoneBannerPhoneRules.cornerRadius, style: .continuous)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(MegaphoneBannerPhoneText.accessibilityLabel(name: banner.senderName, body: banner.body)))
        .accessibilityHint(Text(MegaphoneBannerPhoneText.accessibilityHint))
    }
}
/// 배너 오른쪽 위 ✕(보이는 원 30 · `fill` 바탕 · 기호 13 `label2` — 누르는 자리는 44). 배치는 30 으로 잡아 윗줄 높이가 얼굴(32)을 넘지 않게 한다.
private struct MegaphoneBannerCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 30, height: 30)
                .background(Circle().fill(MobileTheme.fill))
                .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-(AingButtonMetrics.minimumTarget - 30) / 2)
        .accessibilityLabel(Text(MegaphoneBannerPhoneText.close))
    }
}
#endif
