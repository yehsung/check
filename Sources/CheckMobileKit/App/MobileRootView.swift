#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 폰 앱의 루트 화면. 앱 타깃(`ios/App`)은 `MobileRootView(model:)` 하나만 본다.
///
/// 세션 단계로 가른다: 실행 중 → 업데이트 필요 → 로그인 → 탭 5개(지금 · 메시지 · 순위 · 게임 · 나, 배지 = 메시지·게임).
/// scenePhase 는 여기서 모델로 넘기고(active / background), 딥링크(`aingcheck://`)는 `onOpenURL` 로 라우터에 넘긴다.
public struct MobileRootView: View {
    private let model: MobileAppModel
    @Environment(\.scenePhase) private var scenePhase
    /// 〔1.0.27 · A06〕 말풍선 꾹 누르기 덮개 — 탭 · 내비 머리까지 덮어야 해서 루트가 쥔다(대화 화면 둘이 환경으로 받아 띄운다).
    @State private var press = ChatPressPresenter()

    public init(model: MobileAppModel) {
        self.model = model
    }

    public var body: some View {
        content
            // 〔1.0.27 · A06〕 덮개는 맨 위(탭 · 머리 · 입력줄 위)에 — 전체 화면 덮개(fullScreenCover)로 띄우면 뒤 대화가 내려간다.
            .overlay { ChatPressHost(presenter: press) }
            .environment(press)
            .tint(MobileTheme.accent)
            // 스크롤한 내용이 접힌 내비 머리 뒤로 비치지 않게 — 앱 전체에 한 번 건다(스크롤 뷰로 내려간다).
            .opaqueNavigationEdge()
            // 아잉 큐브 판 화면의 방향을 시스템에 알리는 자리 — 세션 단계와 무관하게 늘 살아 있어야 한다(가로에 남는 길을 막는다).
            .background(GamesRummyOrientationDriver(games: model.games))
            .onAppear {
                // 화면 모드는 앱 델리게이트가 창이 생기기 전에 걸었다 — 여기서 한 번 더(앱 타깃이 빠뜨려도 첫 화면에서 걸린다).
                model.installAppearance()
                // 구글 로그인 브라우저 창(시스템 시트 — 사람이 단추를 눌렀을 때만 뜬다).
                if model.social.web == nil { model.social.web = MobileWebAuthenticator() }
                if model.social.apple == nil { model.social.apple = MobileAppleAuthorizer() }
                model.start()
                // 〔1.0.25 · B44〕 망 어댑터(한 번) — 끊기면 탭 화면 위 한 줄 · 돌아오면 실시간 · 지금 탭 바로.
                model.installNetworkMonitor()
                applyScenePhase(scenePhase)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { press.dismiss() }
                applyScenePhase(phase)
            }
            .onOpenURL { url in
                press.dismiss()
                model.handleOpenURL(url)
            }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        // w15 기반: 부품 견본(데모 라우트 `components/…` — `MobileComponentsGallery`). Release 에는 이 갈래가 없다.
        if let route = model.environment.demoRoute, route.hasPrefix("components") {
            MobileComponentsGallery(route: route)
        } else {
            phases
        }
        #else
        phases
        #endif
    }

    @ViewBuilder
    private var phases: some View {
        switch model.session.phase {
        case .launching:
            MobileLaunchingView()
        case .needsUpdate(let minBuild):
            MobileUpdateRequiredView(minBuild: minBuild, currentBuild: model.session.appInfo.build,
                                     serverMessage: model.session.updateMessage,
                                     isRechecking: model.session.isRecheckingServerGate) {
                model.session.recheckServerGate(.manual)
            }
        case .signedOut:
            // w16: 데모 라우트 `signup` · `signup/create` · `reset` 은 로그인 아래 화면을 바로 연다(앱스토어 스크린샷). 실제 실행은 nil.
            MobileLoginView(session: model.session, social: model.social, initialRoute: MobileAuthRoute.demo(model.environment.demoRoute))
        case .signedIn:
            if model.profileCompletion.needsProfile {
                // 소셜 첫 로그인 — 별명 · 나이 · 약관을 정하기 전엔 탭을 열지 않는다(명세 14-3).
                MobileProfileCompletionView(store: model.profileCompletion)
            } else if model.showsFirstRunGuide {
                // 〔1.0.25 · A04〕 이 기기에서 새로 가입한 계정에게 한 번 — 넘기는 네 장, 끝나면 탭.
                MobileFirstRunGuideView(model: model)
            } else {
                MobileTabsView(model: model)
            }
        }
    }

    private func applyScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            model.sceneDidBecomeActive()
        case .background:
            model.sceneDidEnterBackground()
        case .inactive:
            // inactive(알림 센터 내리기 · 앱 전환 중)는 연결을 끊지 않는다 — 곧 active 로 돌아오는 일이 대부분이다.
            // 미니게임 판만 얼린다: 앱 전환기 스냅숏에 판이 찍히기 전에 가려야 한다.
            model.sceneWillResignActive()
        @unknown default:
            break
        }
    }
}

/// 탭 막대. 각 탭 화면이 자기 NavigationStack 을 쥔다(경로는 라우터).
///
/// '나' 탭 기호만 SF 기호가 아니라 **착용 캐릭터 초상 + 근무 상태 링**이다(시안 b2 — "나 = 착용 캐릭터"가 탭 막대에서도 보인다).
/// 그림이 없는 빌드(리소스 누락)에서는 SF 기호로 접는다.
struct MobileTabsView: View {
    let model: MobileAppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        @Bindable var router = model.router
        let badges = model.badges
        // 문이 탭을 막으면(큐브 방의 방장 — `MobileRouter.departureGuard`) 이 본문을 다시 돌려 막대를 원래 탭으로 되돌린다.
        let _ = router.tabRefusalSerial
        TabView(selection: $router.tabBarSelection) {
            NowTab(store: model.now)
                .tabItem { tabLabel(.now, selected: router.tabBarSelection) }
                .tag(AingTab.now)
            MessagesTab(store: model.messages)
                .tabItem { tabLabel(.messages, selected: router.tabBarSelection) }
                .badge(badges.badge(for: .messages) ?? 0)
                .tag(AingTab.messages)
            RankingsTab(store: model.rankings)
                .tabItem { tabLabel(.rankings, selected: router.tabBarSelection) }
                .tag(AingTab.rankings)
            GamesTab(store: model.games)
                .tabItem { tabLabel(.games, selected: router.tabBarSelection) }
                .badge(badges.badge(for: .games) ?? 0)
                .tag(AingTab.games)
            MeTab(store: model.me)
                .tabItem { meLabel(selected: router.tabBarSelection == .me) }
                // 받을 보상 수(도전 미션 + 이번 주 근무 단계 — v0.3.58). 앱 아이콘 배지에는 더하지 않는다(`appBadgeTotal`).
                .badge(badges.badge(for: .me) ?? 0)
                .tag(AingTab.me)
        }
        // 〔1.0.25 · B44〕 끊긴 지 2초가 지나면 탭 화면 맨 위(상태 막대 바로 아래) 한 줄 — 내용을 가리지 않고 그 높이만큼 내린다.
        // 탭 뿌리 · 쌓인 화면 · 게임 판 모두 이 안이다. 위에 따로 뜨는 시트 · 전체 화면 덮개(뽑기 기계 포함)는 그 위에 선다.
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.connectivity.showsOfflineLine {
                ConnectionLostLine()
            }
        }
        // 확성기 배너(계약 docs/plan/megaphone-banner-contract.md — 폰 배너): 어느 탭이든 위쪽, 세이프에어리어 아래. 카드만 손을 받는다.
        // 아래 `.environment` 보다 **먼저** 건다 — 그래야 배너 아바타도 캐릭터 한 표를 이어받는다.
        .overlay(alignment: .top) {
            MegaphoneBannerOverlay(model: model)
        }
        // 〔1.0.25 · B10〕 새 글 배너도 같은 자리 · 같은 환경(캐릭터 표) 안쪽 — 확성기 배너와 차례로 뜬다(둘이 함께 서지 않는다).
        .overlay(alignment: .top) {
            MessageBannerOverlay(model: model)
        }
        // 〔1.0.24 · B43〕 내보내짐 · 해산 한 줄 — 그룹 화면은 그 순간 닫히므로 탭 막대 위에서 어느 화면이든 한 번.
        .overlay(alignment: .bottom) {
            GroupDepartureNoticeOverlay(groups: model.groups)
        }
        // 〔1.0.26 · 배너 ···〕 받은 확성기 배너에서 한 신고 · 차단의 결과 한 줄 — 배너가 어느 탭 위에나 뜨므로 결과도 어느 탭에서든 아래에.
        .overlay(alignment: .bottom) {
            MegaphoneBannerResultOverlay(messages: model.messages)
        }
        // 사람 아바타(사진 → 착용 캐릭터 → 이니셜)가 찾는 캐릭터 한 표 — 탭 다섯과 그 위에 뜨는 시트가 모두 이어받는다.
        .environment(\.appUserCharacters, model.characters.directory)
        // 〔1.0.27 · A15〕 정지로 막혔다는 한 줄 옆 [이의 신청] — 탭 다섯과 그 위 시트가 이어받는다(`InlineNotice` 가 읽는다).
        .environment(\.suspensionAppeal, SuspensionAppealAction { [model] in model.openSuspensionAppeal() })
        // 탭을 바꿀 때 표를 60초 스로틀로 다시 묻는다(새 폴링 없음 — 기존 갱신 시점에 얹는다).
        .onChange(of: router.selectedTab) { _, _ in
            model.tabDidChange()
        }
        // 생일 선물 축하 시트(v0.3.66 · 폰 1.0.14) — 탭 막대 위에서 띄워 어느 탭에 있든 뜬다. 상태는 나 탭 스토어가 쥔다
        // (`MeStoreCakeGift.swift` — 실행당 한 번 · 대국 중엔 미룸 · 닫으면 나 탭 '다시 열기' 줄).
        // ★ 내용은 **클로저가 받은 item** 으로 그린다: 닫을 때 스토어 값은 곧바로 nil 이 되지만 SwiftUI 는 내려가는 애니메이션 동안
        //   마지막 item 을 쥐고 있다 — 스토어 값으로 그리면 내려가는 판이 텅 빈다. 떠 있는 동안의 단계 변화(받는 중 → 받은 뒤)는 뷰가
        //   같은 선물의 스토어 값을 먼저 본다(`MeCakeGiftSheetView.sheet`).
        .sheet(item: cakeGiftSheet) { item in
            MeCakeGiftSheetView(store: model.me, item: item)
        }
        // 1.0.20 나이 · 약관 한 번 확인(SF-09) — 그룹 모드에서만(값이 들어오는 조건) · 대결 중이면 판이 끝난 뒤로 미룬다(세 기기 같은 규칙,
        // `GroupConsentRules.shouldPresent`). 닫을 수 없는 전체 화면이라 set 은 받지 않는다.
        .fullScreenCover(isPresented: consentCover) {
            GroupConsentScreen(groups: model.groups, me: model.me)
        }
        // 〔12-21〕 산타 보스전 판(미션 화면 산타 줄 [도전] — 가로 · 웹뷰). 열고 닫는 값은 게임 스토어 하나(`isSantaBossScreenVisible`).
        // 판이 떠 있는 동안은 위 확인 덮개가 서지 않는다(`isAnyMatchScreenVisible` 에 산타 화면이 든다).
        .fullScreenCover(isPresented: santaBossCover) {
            SantaBossScreen(me: model.me, games: model.games)
        }
        // 대국·관전 화면을 떠나 **다른 탭으로** 갔다 — 미뤄 둔 축하 시트의 다음 기회다(요청 없음). 게임 탭 안의 이동(화면이 잠깐
        // 내려갔다 서는 것 포함)은 기다린다 — 그건 판을 떠난 것이 아니다.
        .onChange(of: model.games.isAnyMatchScreenVisible) { _, visible in
            if !visible, router.selectedTab != .games { model.me.presentCakeGiftIfDue() }
        }
        // 못 띄운 시트 거두기: 스토어가 시트를 세웠는데 2초 안에 화면에 안 섰으면(다른 시트 · 덮개가 떠 있어 SwiftUI 가 조용히 못 띄웠다 ·
        // 알림 설명 시트가 떠 있다 · 대국 화면이 섰다) 내린다 — 그러면 나 탭 '다시 열기' 줄이 서서 수령 길이 막히지 않는다. 실행당 한 번은
        // **화면에 선 때** 세므로(`cakeGiftSheetDidAppear`) 이렇게 내린 선물은 다음 기회(앞으로 올 때 · 탭을 옮길 때)에 다시 뜬다.
        .task(id: model.me.cakeGiftSheet?.id) {
            guard model.me.cakeGiftSheet != nil, !model.me.cakeGiftSheetOnScreen else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, model.me.cakeGiftSheet != nil, !model.me.cakeGiftSheetOnScreen else { return }
            model.me.dismissCakeGiftSheet()
        }
    }

    /// 산타 보스전 판 덮개 바인딩. 시스템이 내리면(set false) 스토어 값도 내린다.
    private var santaBossCover: Binding<Bool> {
        Binding(
            get: { model.games.isSantaBossScreenVisible },
            set: { if !$0 { model.games.dismissSantaBoss() } }
        )
    }

    /// 나이 · 약관 확인 덮개 바인딩. 판이 흐르는 동안(대결 화면 · 화면 꺼짐 방지가 걸린 판)은 세우지 않고, 판이 끝나면 다시 계산돼 선다.
    private var consentCover: Binding<Bool> {
        Binding(
            get: {
                GroupConsentRules.shouldPresent(
                    pending: model.groups.consent != nil,
                    onScreen: model.groups.consentOnScreen,
                    matchScreenVisible: model.games.isAnyMatchScreenVisible,
                    liveMatch: model.games.wantsIdleTimerDisabled
                )
            },
            set: { _ in }
        )
    }

    /// 축하 시트 바인딩. **아직 화면에 서기 전에만** 알림 설명 시트(UIKit — `PushNotificationCenterAdapter`)와 대국·관전 화면을 피한다 —
    /// 같은 화면이 이미 무엇을 띄우고 있으면 SwiftUI 시트는 조용히 안 뜨고, 판 위에 뜨면 수 시계를 가린다. 이미 서 있으면 내리지 않는다.
    private var cakeGiftSheet: Binding<MeCakeGiftSheet?> {
        Binding(
            get: {
                guard let sheet = model.me.cakeGiftSheet else { return nil }
                if model.me.cakeGiftSheetOnScreen { return sheet }
                guard !model.push.isPrimerPresented, !model.games.isAnyMatchScreenVisible,
                      model.games.rummyInterfaceOrientation != .landscape else { return nil }
                #if DEBUG
                // 데모 `me/gift/dismissed`: 띄우지 않는다 — 위 거두기가 닫은 것으로 쳐 나 탭 '다시 열기' 줄이 선다(스크린샷).
                if MeDemoHooks.cakeGiftAction() == "dismissed" { return nil }
                #endif
                return sheet
            },
            set: { value in
                if value == nil { model.me.dismissCakeGiftSheet() }
            }
        )
    }

    /// 탭 기호(새 디자인 C13 기호 규칙): 고른 칸 = 채움꼴(`clock.fill`), 안 고른 칸 = 선꼴(`clock`). 시스템 탭 막대는 고름과 상관없이
    /// 채움꼴을 입히므로 `symbolVariants` 를 끄고 이름을 직접 바꿔 끼운다.
    private func tabLabel(_ tab: AingTab, selected: AingTab) -> some View {
        Label(tab.title, systemImage: MobileTabSymbol.name(tab, selected: selected == tab))
            .environment(\.symbolVariants, .none)
    }

    /// '나' 탭 이름 + 초상 기호. 착용 캐릭터·근무 상태·고름·화면 모드가 바뀌면 이 본문이 다시 돌아 새 이미지를 받는다
    /// (`displayedCharacterID`·`displayedMood` 는 관찰되는 값이라 스토어가 바뀌면 탭 막대도 따라 바뀐다).
    @ViewBuilder
    private func meLabel(selected: Bool) -> some View {
        if let icon = CharacterTabIcon.image(
            id: model.now.displayedCharacterID,
            mood: model.now.displayedMood,
            selected: selected,
            isDark: colorScheme == .dark,
            scale: displayScale
        ) {
            Label { Text(AingTab.me.title) } icon: { Image(uiImage: icon) }
        } else {
            Label(AingTab.me.title, systemImage: MobileTabSymbol.name(.me, selected: selected))
                .environment(\.symbolVariants, .none)
        }
    }
}
#endif
