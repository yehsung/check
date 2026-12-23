import AppKit
import Observation
import ServiceManagement
import SwiftUI
import os
import CheckCore

@main
struct CheckApp: App {
    // 앱 종료 시점을 가로채기 위해 AppDelegate를 붙인다. store는 델리게이트가 단일 인스턴스로 소유해
    // 메뉴바 라벨·팝오버와 종료 훅이 같은 상태를 공유한다(생성이 두 번 되지 않게 하는 지점).
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        #if CHECK_MAS
        MenuBarExtra {
            menuContent
        } label: {
            menuLabel
        }
        .menuBarExtraStyle(.window)
        #else
        // ★ 물러남(v0.3.53): 같은 맥에 **설치된 앱스토어 판**이 있으면 아이콘을 **넣지 않는다**(첫 렌더부터). 팝오버를 열면
        //   `CheckMenuView` 의 `.task { await store.activateStoredSession() }` 이 세션을 살린다 — 아이콘이 있으면 그 길이 열린다.
        //   값은 델리게이트가 만들어지는 순간 정해진다(`AppStoreRetirementState.live()`). 실행 중 물러남이 값을 내리면 아이콘도
        //   곧바로 내려간다(2026-10-15 실측 — 읽기 클로저 안의 관찰 값도 추적된다). 앱스토어 판은 위 갈래다(이 판정이 없다).
        //   쓰기는 **사용자가 ⌘-끌기로 아이콘을 뺀 것**뿐이다. 이 갈래의 상태 항목은 빼낼 수 있는데 빼도 앱이 안 끝나서(위 갈래는
        //   빼면 끝난다 — 실측), 그대로 두면 아이콘 없는 앱이 남는다. 그래서 위 갈래와 같은 결과(종료)를 낸다.
        // ★ 하나만 실행(v0.3.69): 같은 앱이 이미 떠 있으면 판정을 실행에 옮기는 동안(양보·교체 대기) 아이콘을 넣지 않는다 — 이 실행이
        //   남게 되면(상대가 마침 끝났다 · 읽기 전용 자리 사본을 끝냈다) 그때 들어간다(`SingleInstanceState.menuBarInserted`).
        //   양보로 끝나는 실행은 끝까지 아이콘이 없다. 이 값도 델리게이트가 만들어지는 순간 정해진다(물러남과 같은 까닭).
        //   쓰기도 같이 거른다 — 아이콘을 빼 둔 대기 중에 온 쓰기는 사용자가 뺀 것이 아니다(그 실행은 판정대로 남거나 끝난다).
        MenuBarExtra(isInserted: Binding(get: { appDelegate.retirement.menuBarInserted && appDelegate.singleInstance.menuBarInserted }, set: { inserted in
            guard appDelegate.singleInstance.menuBarInserted, appDelegate.retirement.shouldQuitAfterMenuBarWrite(inserted: inserted) else { return }
            // 메인 큐 블록(`DispatchQueue.main.async`) 안에서 끝내면 근무 중 퇴근 정리가 교착한다 — 런루프 블록으로 미룬다(`AppTerminationRequest`).
            AppTerminationRequest.terminate()
        })) {
            menuContent
        } label: {
            menuLabel
        }
        .menuBarExtraStyle(.window)
        #endif
    }

    /// 팝오버 본문. 두 판의 `MenuBarExtra` 가 같은 본문을 쓴다(판마다 한 벌씩 적으면 언젠가 갈린다).
    private var menuContent: some View {
        // 옛 판 막기(판 1 §7-2 — WorkTimerStoreBootstrap): 막혔으면 본문 대신 막기 화면 하나만(다른 화면으로 못 감).
        UpdateGatedMenuContent(store: appDelegate.store) {
            CheckMenuView(store: appDelegate.store, updateCheck: appDelegate.updateCheck)
        }
            // ★ 폭을 여기서 씌우지 않는다(v0.2.48). 팝오버는 화면에 따라 자기 폭을 스스로 정한다 —
            // 메인(레일 있음) 414 / 로그인·무소속 340. 예전처럼 `.frame(width: 340)` 으로 감싸면
            // MenuBarExtra 창이 340 에 갇히고 414 짜리 내용이 가운데 정렬로 넘쳐 오른쪽 레일이
            // 창 밖으로 잘린다(테스트는 자연 폭으로 그려서 못 잡는다 — 실앱에서만 보이는 결함).
            // 폭의 근거는 CheckMenuView.mainWindowWidth 주석에 있다.
            // 팝오버 창의 위쪽 모서리를 고정 — 콘텐츠 높이 변화 시 위로 튀어 상단이 잘리는 것을 막는다
            // (동적 높이는 유지, 창은 아래로만 성장/수축). 그림은 그리지 않는 배경 뷰.
            // 창 키 획득/상실도 setMenuPresented 로 흘려 티커/폴링 게이팅의 이중 안전망을 만든다.
            .background(WindowAnchorAccessor(onVisibilityChange: { presented in
                appDelegate.store.setMenuPresented(presented)
                // 맥 셋째 판(§4-4-7 2): 새 버전 띠를 팝오버에서 한 번 봤으면 메뉴바 점을 끈다.
                if presented { appDelegate.updateCheck.markMenuBarDotSeen() }
            }))
            // 팝오버가 열린 채 새 버전이 잡혔다 — 띠가 지금 보이니 본 것으로 친다.
            .onChange(of: appDelegate.updateCheck.latestVersion) { _, _ in
                if appDelegate.store.isMenuPresented { appDelegate.updateCheck.markMenuBarDotSeen() }
            }
    }

    /// 메뉴바 라벨(아이콘 + 글자). 두 판의 `MenuBarExtra` 가 같은 라벨을 쓴다.
    private var menuLabel: some View {
        // 아이콘 판정만 스냅샷을 읽고, 글자는 스토어의 파생 저장값(menuBarTitle)을 그대로 그린다.
        // 업데이트 점: 근무를 안 하면 캐릭터 말풍선이 뜰 자리가 없고, 팝오버를 안 열면 배너도 못 본다 — 그런 사람에게
        // 새 버전을 알릴 곳은 늘 떠 있는 이 아이콘뿐이다. 업데이트 스토어가 @Observable 이라 여기서 읽는 것만으로
        // 새 릴리스가 잡힌 순간 라벨이 다시 그려진다.
        // v0.3.30: 같은 점이 **안 읽은 메시지**와 **받은 오목 신청**에도 켜진다 — 둘 다 근무 밖에서 오게 됐고(서버가 근무
        // 조건을 지웠다), 캐릭터가 없는 사람에게 알릴 곳이 여기뿐인 사정이 업데이트와 같다. 두 스토어 모두 @Observable 이라
        // 읽는 것만으로 값이 바뀐 순간 라벨이 다시 그려진다(신청 만료는 오목 스토어의 타이머가 `incoming` 을 비워서 내린다).
        MenuBarStatusLabel(
            snapshot: appDelegate.store.snapshot,
            // 맥 셋째 판(§4-4-7 1): 로그인이 풀렸으면 '로그인'.
            title: appDelegate.store.menuBarLabelTitle,
            // 새 버전은 팝오버에서 한 번 보면 끈다(맥 셋째 판 §4-4-7 2). 막힌 동안(판 1 §7-2)은 아래 `updateRequired` 가 늘 켠다 —
            // 팝오버를 안 여는 사람에게 '업데이트해야 써요'를 알릴 곳이 이 아이콘뿐이다.
            updateAvailable: appDelegate.updateCheck.isUpdateAvailable && !appDelegate.updateCheck.menuBarDotSeen,
            hasUnreadMessages: appDelegate.store.hasUnreadMessages,
            hasGomokuInvite: !appDelegate.store.gomoku.pendingIncomingInvites.isEmpty,
            // v0.3.34: 운영자에게 미해결 신고가 있으면 같은 점. 건수는 서버가 운영자에게만 준다(판정은 여기서 하지 않는다).
            hasOpenReports: appDelegate.store.reportOpenCount > 0,
            // v0.3.44: 받은 **체스** 신청도 같은 점. 체스 창을 여는 길은 미니게임 창의 문(v0.3.69 부터 사이드바) 하나뿐이고 체스 폴링은
            // 창이 보일 때만 돌아서, 창을 안 연 사람에게 이 점은 신청을 아는 세 표면(점·팝오버 배너·말풍선) 중 하나다.
            hasChessInvite: appDelegate.store.chess.visibleIncoming != nil,
            // v0.3.60: 받은 **테트리스** 신청도 같은 점(체스와 같은 사정 — 창을 여는 길이 미니게임 창의 문 하나뿐이고
            // 테트리스 폴링은 창이 보일 때만 돈다). 만료는 스토어 타이머가 걷어 이 값을 내린다(라벨은 시계를 안 읽는다).
            hasTetrisInvite: appDelegate.store.tetris.visibleIncoming != nil,
            // v0.3.69: 받은 **아잉 큐브** 초대도 같은 점(테트리스와 같은 사정). 만료·차단은 스토어가 걷어 이 값을 내린다.
            hasRummyInvite: appDelegate.store.rummy.hasIncomingInvite,
            // 받은 **아잉 뒤집기** 신청도 같은 점(체스와 같은 사정 — 창을 여는 길이 미니게임 창의 문 하나뿐이고 폴링은 창이 보일
            // 때만 돈다). 만료·차단은 스토어가 걷어 이 값을 내린다(라벨은 시계를 안 읽는다).
            hasReversiInvite: appDelegate.store.reversi.visibleIncoming != nil,
            // 받은 **아잉 마작** 초대도 같은 점(큐브와 같은 사정). 만료·차단은 스토어가 걷어 이 값을 내린다.
            hasMahjongInvite: appDelegate.store.mahjong.hasIncomingInvite,
            // 아잉 마작 **자리 비움**(이 기기가 연 판)도 같은 점 — 판은 자동으로 흐르니 돌아갈 길을 창 밖에서 알린다.
            hasMahjongAway: appDelegate.store.mahjong.hasAwaySeatHere,
            // 받은 **1:1 길건너** 신청도 같은 점(테트리스와 같은 사정 — 창을 여는 길이 미니게임 창의 문 하나뿐이고 폴링은 창이 보일
            // 때만 돈다). 만료·차단은 스토어가 걷어 이 값을 내린다(라벨은 시계를 안 읽는다).
            hasCrossyDuelInvite: appDelegate.store.crossyDuel.visibleIncoming != nil,
            // 받은 **1:1 알까기** 신청도 같은 점(길건너와 같은 사정). 만료·차단·내 판은 스토어가 걷어 이 값을 내린다(라벨은 시계를 안 읽는다).
            hasAlkkagiInvite: appDelegate.store.alkkagi.visibleIncoming != nil,
            // 받은 **아잉 윷놀이** 초대도 같은 점(마작과 같은 사정). 만료 · 내가 앉은 방은 스토어가 걷어 이 값을 내린다.
            hasYutInvite: appDelegate.store.yut.hasIncomingInvite,
            // 받은 **아잉 줄다리기** 신청도 같은 점(길건너 · 알까기와 같은 사정). 만료 · 차단 · 내 판은 스토어가 걷어 이 값을 내린다.
            hasTugInvite: appDelegate.store.tug.hasIncomingInvite,
            // 받은 **언덕 드라이브 1:1** 신청도 같은 점(알까기 · 줄다리기와 같은 사정). 만료 · 차단 · 내 판은 스토어가 걷어 이 값을 내린다.
            hasHillDuelInvite: appDelegate.store.hillDuel.hasIncomingInvite,
            // 받은 **박치기 축구 1:1** 신청도 같은 점(알까기 · 언덕과 같은 사정). 만료 · 차단 · 내 판 · 닫힌 문은 스토어가 걷어 이 값을 내린다.
            hasBumpSoccerInvite: appDelegate.store.bumpSoccerDuel.hasIncomingInvite,
            // 맥 셋째 판(§4-4-7 2): 로그아웃 · 꼭 해야 하는 업데이트 · 가입 요청 · 가입 결과 · 콕도 같은 점.
            isSignedOut: appDelegate.store.menuBarSignedOut,
            updateRequired: appDelegate.store.updateGate.isBlocked,
            joinRequestCount: appDelegate.store.menuBarJoinRequestCount,
            hasJoinOutcome: !appDelegate.store.groupJoinOutcomes.isEmpty,
            hasUnreadPokes: !appDelegate.store.unreadPokePeerIDs.isEmpty,
            hasTankDuelInvite: appDelegate.store.tankDuel.hasIncomingInvite
        )
    }
}

/// 종료(⌘Q·푸터 종료 버튼의 NSApplication.terminate 포함)를 가로채 근무중이면 퇴근 동기화를 끝낸 뒤 종료한다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// 스토어 하나. **리얼타임 전송자를 여기서만 만든다** — 저장소 전체에서 `LiveRealtimeTransport(` 가
    /// 나타나는 프로덕션 지점은 이 줄 하나이고, 그 사실을 소스 계약 테스트가 되묻는다.
    ///
    /// 킬스위치가 꺼져 있으면(출시 기본값) 전송자가 nil 이라 링은 `.idle(.disabled)` 로 태어나
    /// 한 발짝도 움직이지 않고, 찌르기는 예전 그대로 15초 폴링으로 온다(사장님 확정 ②).
    /// 켜는 법은 `RealtimeFeature` 주석에 있다. `LiveRealtimeTransport.init?` 는 테스트 프로세스에서
    /// **nil 을 돌려주므로**, 이 줄이 그대로 있어도 `swift test` 는 소켓을 하나도 열지 않는다.
    ///
    /// Codex 계정 프로브도 여기서만 라이브로 만든다(`CodexAccountUsageStore.live()` 는 저장소에서 이 줄 하나). 기본값은
    /// 무해 인스턴스라 테스트가 실제 `codex app-server` 를 띄우는 일이 없다 — 이 사실도 소스 계약 테스트가 되묻는다.
    /// AI 리밋 리더도 여기서만 라이브로 만든다(`AILimitStore.live()` 는 저장소에서 이 줄 하나). 기본값은
    /// 무해 인스턴스라 테스트가 실제 키체인(`security`)·`agy`·제공자 네트워크를 건드리는 일이 없다 —
    /// `CodexAccountUsageStore.live()` 와 같은 규약이고, 소스 계약 테스트가 이 사실을 되묻는다.
    let store = WorkTimerStore(
        codexAccount: CodexAccountUsageStore.live(),
        aiLimits: AILimitStore.live(appVersion: UpdateCheckStore.bundleShortVersion()),
        realtimeTransport: RealtimeFeature.isEnabled() ? LiveRealtimeTransport() : nil
    )
    // 업데이트 감지 스토어(1개). 팝오버 배너(CheckMenuView)와 근무중 오버레이 말풍선(컨트롤러)이 같은
    // 상태를 공유하도록 델리게이트가 단일 소유한다 — 서버 감시·GitHub 하루 1회 폴백·버전당 1회 말풍선 기록이 모든 표면에 일관된다.
    // 서버 감시는 여기서 켜지 않는다(applicationDidFinishLaunching 에서 조회기와 말풍선 콜백을 물린 뒤에 켠다).
    let updateCheck = UpdateCheckStore()
    // 근무중 3D 캐릭터 오버레이. 패널은 여기서 1회 생성하고 숨김으로 시작하며, 루트 뷰가
    // store.snapshot.isWorking을 관찰해 표시/숨김을 전환한다(store는 읽기 전용으로만 참조).
    private var overlayController: CheckOverlayController?
    // 확성기 배너 창(2026-10-30). 배너 스토어의 `current` 를 지켜보다 띄우고 내린다 — 앱 수명 동안 살아 있어야 한다.
    private var megaphoneBannerController: MegaphoneBannerWindowController?
    /// 보이스오버 켬·끔 감시(확성기 배너 저절로 닫기 붙들기 — `wireMegaphoneBanner`).
    private var megaphoneVoiceOverObservation: NSKeyValueObservation?
    // 할 일 한 벌(목록·투명도 설정·보드 창). 오버레이와 **형제**다 — 캐릭터 패널을 키워 보드를 담으면
    // 울트라 프레임 복귀·드래그 위치 영속·클릭통과 기계가 전부 얽힌다.
    // 셋을 낱개가 아니라 한 묶음으로 드는 이유는 TodoBoardWiring.Board 주석 참고(스토어 중복 생성 방지).
    private var todoBoard: TodoBoardWiring.Board?
    // 할 일 서버 동기화(v0.3.30). 보드의 목록을 계정에 맞추고, 계정이 바뀌면 파일을 갈아 끼운다. 조정자가 깨어남 구독과
    // 주기 타이머를 들고 있으므로 이 참조가 앱 수명 동안 살아 있어야 한다.
    private var todoSync: TodoSyncCoordinator?
    // 근무 시작·종료 전역 단축키(v0.3.23). 조정자가 등록기를 붙들고, 등록기는 Carbon 처리기에 자기 주소를 소유권 없이
    // 넘긴다 — 그래서 이 참조가 **앱 수명 동안** 살아 있어야 한다(CarbonWorkShortcutRegistrar 주석).
    private var workShortcut: WorkShortcutCoordinator?
    private var popoverShortcut: PopoverShortcutCoordinator?
    // 맥 앱스토어 판의 첫 실행 안내·다른 판 경고(v0.3.51). 창 델리게이트라 앱 수명 동안 붙든다.
    private var masOnboarding: MacAppStoreOnboardingController?
    #if !CHECK_MAS
    /// 앱스토어 판이 설치된 맥에서 이 판이 물러나는가(v0.3.53). **델리게이트가 만들어지는 순간** 정한다 — 메뉴바 아이콘
    /// (`CheckApp.body` 의 `isInserted`)이 첫 렌더부터 이 값을 읽어야 해서 `applicationDidFinishLaunching` 까지 기다릴 수 없다.
    let retirement = AppStoreRetirementState.live()
    /// 같은 앱(`kingcheck`)이 이미 떠 있는가(v0.3.69 — 하나만 실행). 물러남과 같은 까닭으로 **델리게이트가 만들어지는 순간** 정한다
    /// (메뉴바 아이콘이 첫 렌더부터 읽는다). 판정은 `SingleInstanceGuard.decide`, 실행에 옮기는 것은 `applicationDidFinishLaunching` 이다.
    ///
    /// 스토어(`store`)는 이보다 **먼저** 만들어진다(선언 순서). 그 init 의 부수 효과는 남는 실행을 해치지 않는다 —
    ///  · 저장 세션·기기 식별자는 읽기만 한다(기기 식별자는 없을 때만 만든다 — 남는 실행이 이미 만들었다). 옛 평문 토큰 이행은 멱등이다.
    ///  · 토큰 행 캐시(`myTokenRowKey`)는 이번 달 · 저장 세션 계정의 것이 아닐 때만 지운다. 저장 세션은 남는 실행이 쓴 그대로라
    ///    지워지는 것은 남는 실행의 다음 실행도 버릴 값이고, 남는 실행은 메모리의 값을 계속 쓰다가 다음 조회에 다시 적는다.
    ///  · 자동 시작 억제 재무장은 마지막 생존 스탬프가 1시간 넘게 낡았을 때만이다 — 억제 중인 남는 실행은 매 tick 스탬프를 찍는다.
    ///  · 서버를 치는 것(세션 활성화 · 단축키 · 폴링)은 init 에 없다 — 전부 `applicationDidFinishLaunching` 의 배선이고, 그 앞에서 멈춘다.
    ///    예외는 init 이 단 깨어남 관찰과 앱 활성화다 — 기다리는 동안 스토어의 대기 표식(`awaitingAnotherInstance`)과 활성화 훅이 막는다.
    /// 거꾸로 **이 실행이 남게 되면**(상대가 마침 끝났다 · 교체했다) init 이 읽은 저장 상태는 상대가 끝나기 전 것이다 — 상대가 끝나며
    /// 넣은 퇴근 항목 · 돌린 토큰을 놓치지 않게 시작을 잇기 전에 다시 읽는다(`resumeAfterAnotherInstance`).
    let singleInstance = SingleInstanceState.live()
    /// 물러남 창(물러남 모드에서만). 창 델리게이트라 앱 수명 동안 붙든다.
    private var retireWindow: AppStoreRetireWindowController?
    /// 실행 중에 앱스토어 판이 켜지는지 보는 감시자(물러나지 않은 실행에서만). 앱 수명 동안 붙든다.
    private var appStoreLaunchWatcher: AppStoreEditionLaunchWatcher?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ★ 가장 먼저 SIGTERM 을 평소 종료 절차로 잇는다(v0.3.49). DMG 로 설치한 사람의 [지금 업데이트]는
        //   번들을 갈아치우기 전에 이 앱을 끝내야 하는데, 기본 처분으로 받으면 즉사해서
        //   `applicationShouldTerminate` → `finishWorkBeforeQuit` 이 돌지 않고 열린 근무 세션이 서버에 남는다
        //   (왜 신호인지·왜 AppleScript 가 아닌지는 `GracefulTerminationSignal` 주석에 있다).
        //   로그아웃·시스템 종료의 SIGTERM 도 같은 길로 들어와 근무가 마무리된다.
        GracefulTerminationSignal.install()
        #if !CHECK_MAS
        // ★ 하나만 실행(v0.3.69) — 같은 앱이 이미 떠 있으면 여기서 멈춘다. 아래 배선(물러남 창 · 오버레이 · 단축키 · 로그인 항목 ·
        //   세션 활성화 …)을 **하나도** 하지 않고 판정만 실행에 옮긴다: 양보면 먼저 뜬 쪽 팝오버를 열어 달라 알리고 끝나며, 교체면
        //   읽기 전용 자리 사본을 끝낸다. 그러다 이 실행이 남게 되면(상대가 마침 종료 중이었다 · 교체가 끝났다) 이 함수를 **처음부터
        //   다시** 탄다 — 그때는 대기가 아니라서 그대로 아래로 내려간다(신호 설치는 멱등이다). SIGTERM 마무리보다는 뒤여야 한다
        //   (기다리는 동안 온 SIGTERM 도 평소 종료로 받아 곧바로 끝난다 — `applicationShouldTerminate`). 소스 계약이 이 순서를 되묻는다.
        if singleInstance.isPending {
            resolveAnotherInstance(then: { [weak self] in self?.applicationDidFinishLaunching(notification) })
            return
        }
        // 남는 실행은 나중에 뜬 사본의 "팝오버를 열어 달라"를 받는다(물러남 모드에서도 듣되 그때는 답하지 않는다).
        listenForAnotherLaunch()
        // ★ 물러남(v0.3.53) — 같은 맥에 **설치된 앱스토어 판**이 있으면 여기서 멈춘다. 아래 배선(오버레이 · 할 일 · 오목/체스 ·
        //   단축키 · 업데이트/공지 감시 · 로그인 항목 · 세션 활성화 · 첫 실행 안내)을 **하나도** 하지 않고 물러남 창 하나만 띄운다.
        //   그래서 이 갈래는 그 어느 배선보다 앞이어야 한다(뒤에 두면 세션이 살아난 뒤에 멈춘다 — V0353 이 순서를 되묻는다).
        if let appStoreEdition = retirement.launchAppStoreEdition {
            enterRetiredMode(appStoreEdition: appStoreEdition)
            return
        }
        // 물러나지 않은 실행은 실행 중에 앱스토어 판이 켜지는지 본다(켜지면 근무를 마무리하고 물러남 모드로 다시 뜬다).
        startWatchingForAppStoreEdition()
        // DMG·임시 자리에서 켜졌으면 응용 프로그램 폴더로 옮기기를 묻는다(v0.3.69 — `MoveToApplications` 머리 주석). 남기로 정해진
        // 뒤 · 물러남이 아닐 때만 여기 온다. 묻는 것은 런루프 다음 바퀴다 — 모달이 아래 배선을 붙잡지 않게.
        offerMoveToApplicationsIfNeeded()
        #endif
        // 오버레이 컨트롤러를 **먼저** 만든다. 바로 아래 실행 킥이 서버에 열려 있던 세션을 흡수해 곧장 근무중으로
        // 복구할 수 있는데, 그 순간 표시 전환과 리액션/찔림 싱크(store.onReactionTrigger / onPokesReceived)가
        // 이미 배선돼 있어야 캐릭터 등장과 밀린 찔림이 통째로 유실되지 않는다.
        overlayController = CheckOverlayController(store: store, updateCheck: updateCheck)
        // 열린 대화에 도착한 메시지를 곧바로 그리려면 "대화가 보이는가"를 알아야 한다(v0.3.31 M4). 팝오버 표시 칸(`isMenuPresented`)은
        // 두 출처가 겹쳐 써서 떠 있는데 false 로 남는 순서가 있다 — 창 서버에 직접 묻는 문을 **여기서만** 꽂는다(스토어 기본값은 "모름").
        // 이 줄이 빠져도 컴파일과 스토어 테스트는 초록이다: 판정은 대화 뷰의 생명주기로 내려가 대부분 맞지만, 앱 비활성으로 팝오버가 화면에서만
        // 사라진 동안 읽음 처리를 막는 거부권이 사라진다 — 그래서 V0331MessageArrivalTests 의 소스 계약이 이 배선을 글자로 되묻는다.
        store.menuPopoverOnScreenProbe = { WindowTopAnchor.menuPopoverOnScreen() }
        wireTodoBoard()
        wireSettingsWindow()
        // 1:1 오목(v0.3.27) — 창 여는 문 · 받은 신청 말풍선 · 로그아웃 닫기. **오버레이 컨트롤러를 만든 뒤에** 잇는다
        // (신청 말풍선 큐가 그 컨트롤러에 산다 — 먼저 이으면 첫 신청이 받을 곳 없이 사라진다).
        wireGomoku()
        // 1:1 체스(v0.3.44) — 창 여는 문 · 순위·관전 주 스위치 · 로그아웃 닫기 · **받은 신청·내 차례 말풍선**.
        // 오목과 **같은 순서 제약**이 있다: 말풍선 큐가 오버레이 컨트롤러에 살아서, 먼저 이으면 첫 신청이 받을 곳 없이 사라진다.
        wireChess()
        // 1:1 테트리스(v0.3.60) — 체스와 **같은 순서 제약**이다(말풍선 큐가 오버레이 컨트롤러에 산다).
        wireTetrisDuel()
        // 아잉 큐브(v0.3.69) — 테트리스와 **같은 순서 제약**이다(말풍선 큐가 오버레이 컨트롤러에 산다).
        wireRummy()
        // 아잉 뒤집기 — 큐브와 **같은 순서 제약**이다(말풍선 큐가 오버레이 컨트롤러에 산다).
        wireReversi()
        // 아잉 마작 — 뒤집기와 **같은 순서 제약**이다(말풍선 큐가 오버레이 컨트롤러에 산다).
        wireMahjong()
        // 1:1 길건너 — 마작과 **같은 순서 제약**이다(말풍선 큐가 오버레이 컨트롤러에 산다).
        wireCrossyDuel()
        // 1:1 알까기(외부 기여 PR #9) — 길건너와 **같은 순서 제약**이다(초대 말풍선 · 창 · 계정 전환 정리).
        wireAlkkagi()
        // 아잉 윷놀이 — 창 · 닫기 복귀 · 계정 전환 정리(초대 말풍선은 다음 몫).
        wireYut()
        // 아잉 줄다리기 — 창 · 닫기 복귀 · 계정 전환 정리(신청 말풍선은 다음 몫).
        wireTug()
        // 언덕 드라이브 1:1 — 알까기와 **같은 순서 제약**이다(신청 · 시작 말풍선 큐가 오버레이 컨트롤러에 산다).
        wireHillDuel()
        // 아잉 박치기 축구(12-06) — 지금은 연습뿐(서버 · 말풍선 없음). 사이드바 문 고리 · 닫힘 되돌아오기 · 계정 전환 닫기.
        wireBumpSoccer()
        // 확성기 배너(2026-10-30) — 받은 확성기를 화면 위 배너로. **오버레이 컨트롤러를 만든 뒤에** 잇는다: 배너는 캐릭터 패널 한 칸 위에
        // 서고, 대결 미룸(위 세 판의 단계)이 이미 배선돼 있어야 첫 확성기가 제자리에 뜬다.
        wireMegaphoneBanner()
        // 아잉 탱크 1:1(12-18) — 축구 1:1 과 같은 고리(신청 · 시작 말풍선 큐가 오버레이 컨트롤러에 산다).
        wireTankDuel()
        // 전역 단축키도 **오버레이 컨트롤러를 만든 뒤에** 잇는다 — 단축키로 시작한 근무도 알약으로 시작한 근무와 똑같이
        // 캐릭터가 나와야 하는데, 그 표시 전환이 위에서 배선된다.
        // ★ 진짜 Carbon 등록기는 **여기서만** 만든다. 테스트 프로세스가 실제 전역 키를 잡으면 스위트를 도는 동안
        //   개발자 맥의 ⌃⌥⌘Space 를 훔친다(테스트는 가짜 등록기만 쓴다 — V0323WorkShortcutTests 가 센다).
        // `apply()` 가 저장된 설정(켜짐·조합)대로 첫 등록을 한다. 빠지면 설정 스위치를 한 번 건드리기 전까지 키가 죽어 있다.
        workShortcut = WorkShortcutCoordinator(store: store, registrar: CarbonWorkShortcutRegistrar())
        workShortcut?.apply()
        // 0.4.9 A14 '팝업 열기' 단축키(#d_VM4YJpeQ0ITm) — 같은 서명 · 다른 id(2)의 두 번째 등록기. 처음엔 조합이 없어 걸지 않는다(.off).
        popoverShortcut = PopoverShortcutCoordinator(
            store: store,
            registrar: CarbonWorkShortcutRegistrar(hotKeyIdentifier: CarbonWorkShortcutRegistrar.popoverHotKeyIdentifier),
            onToggle: { [store] in PopoverShortcutAction.toggle(store: store) }
        )
        popoverShortcut?.apply()
        // 0.4.9 A15 [이의 신청](#d_OMdWyn3EUDJx) — 어느 창(대결 대기창 등)에서 눌러도 팝오버 제보 화면이 열린다.
        SuspensionAppealMac.open = { [store] in SuspensionAppealMac.present(store: store) }
        // 캐릭터 머리 위 '메시지 도착' 말풍선 → 그 사람과의 1:1 대화(v0.2.50). **이 한 줄이 없으면 말풍선은
        // 눌러도 아무 일이 없다** — 오버레이는 배선 전(nil)이면 클릭 자리를 아예 만들지 않는 계약이라,
        // 배선을 잊어도 조용히 예전 동작(캐릭터가 아파하기)으로만 남아 결함이 눈에 안 띈다.
        //
        // ★ **갈 곳이 창에서 팝오버 안으로 바뀌었다.** 그래서 두 가지가 따라온다:
        //   ① **상대를 함께 넘긴다.** 대화 화면은 상대 없이 열 수 없다(`openMessagePanel(peer:)` 의 인자가 `String`).
        //      말풍선이 나르는 그 한 건이 곧 상대이고, 고르는 규칙은 `store.arrivalBubbleSenderID` 한 곳에 있다.
        //      **보낸이를 모르면 대화 패널 대신 콕찌르기 목록을 연다**(2026-09-11 지적: "애초에 대화상대를
        //      고르지 않고 대화창에 진입할 수가 없어야되잖아"). 옛 배선은 `??` 끝의 nil 을 그대로 넘겨
        //      "대화 상대를 고르지 않았어요" 화면을 열었다 — nil 을 대화 패널로 흘리는 모양으로 되돌리지 마라.
        //   ② **팝오버를 연다.** 프로그램으로 여는 수단은 닫을 때 쓰는 상태바 버튼 클릭과 **같은 문**이고
        //      (`WindowTopAnchor.presentMenuPopover` — 판정도 그 문 하나를 방향만 바꿔 쓴다), 그 문이
        //      실패해도 손해가 없다: 패널 상태는 위 줄에서 이미 세워져 있어, 사용자가 다음에 아이콘을
        //      누르면 그 대화가 그 자리에 서 있다.
        //   ③ 진입 맥락은 `.overlay` 다 — [뒤로]를 콕찌르기 목록으로 보내면 **가 본 적 없는 화면으로**
        //      돌아가게 된다(그 목록을 지나온 것이 아니다). 홈(팀 목록)으로 나간다.
        overlayController?.onOpenMessages = { [weak store] in
            guard let store else { return }
            if let peer = store.arrivalBubbleSenderID {
                store.openMessagePanel(peer: peer, from: .overlay)
            } else {
                store.openPokeListToPickAPeer()
            }
            WindowTopAnchor.presentMenuPopover()
        }
        // 새 버전 알림(v0.3.20). 서버(`app_latest_release`)를 실행 5초 뒤·5분마다·깨어날 때 본다 — **이 배선이 없으면**
        // 감지는 예전처럼 팝오버를 열 때 하루 1회 GitHub 을 치는 것뿐이라, 아이콘을 안 누르는 사용자는 릴리스를 하루 늦게
        // 알거나 끝내 모른다. 조회기가 nil 인 채로 두면 서버 메서드는 전부 no-op 이라 컴파일도 테스트도 조용히 초록이다.
        //   ① **조회기는 스토어의 서비스를 그대로 쓴다.** 서비스를 하나 더 만들면 anon 키 읽기·URLSession 구성이 두 벌이 된다.
        //      anon Bearer 라 로그인 전·로그아웃 상태에서도 동작한다.
        //   ② **새 버전을 안 그 순간 캐릭터 말풍선을 시도한다.** 없으면 말풍선은 40~80분 졸기 tick 에만 편승해 뜬다.
        //      캐릭터가 안 보이는 때(근무 전)는 컨트롤러가 false 로 돌려보내고, 근무를 시작하면 졸기 tick 이 버전당 1회를 챙긴다.
        //   ③ **컨트롤러를 만든 뒤에** 켠다 — 첫 조회가 새 버전을 들고 와도 받아 줄 말풍선 자리가 있어야 한다.
        //   ④ **맥 앱스토어 판(v0.3.51)에는 ①②가 없다** — 업데이트는 앱스토어가 한다(심사 지침 2.4.5(vii)). 그 판은 새 버전을
        //      묻지도 알리지도 않고(스토어도 `isUpdateAvailable` 을 늘 거짓으로 둔다), 아래 공지 조회만 같은 주기로 돈다.
        let releaseService = store.service
        #if !CHECK_MAS
        updateCheck.serverFetcher = { try await releaseService.fetchLatestRelease() }
        updateCheck.onNewVersionAvailable = { [weak self] _ in _ = self?.overlayController?.showUpdateBubbleIfNeeded() }
        // 업데이트 단추가 띄운 업데이트가 앱을 끄면, 끝나는 근무에 그 표식을 남긴다 — 새 판이 켜지며 저절로 이어 간다(0.4.7).
        store.updateQuitProbe = { UpdateRunner.upgradeSpawnedRecently(now: Date()) }
        #endif
        // 서버 공지(v0.3.40). 릴리스 조회와 **같은 주기·같은 Task** 에 얹는다 — 새 타이머가 아니다(무료 플랜 · 사용자 46명).
        // 조회기는 ①과 같은 서비스, 결과는 스토어가 받아 닫음 표식(기기별)을 판정한다. 이 두 줄이 없으면 공지 경로는 no-op 이라
        // 컴파일도 테스트도 조용히 초록이다 — 그래서 소스 계약 테스트(V0340)가 이 배선을 되묻는다.
        updateCheck.noticeFetcher = { try await releaseService.appCurrentNotice() }
        updateCheck.onNoticeFetched = { [weak self] notice in self?.store.applyAppNotice(notice) }
        updateCheck.startServerWatch()
        // 로그인 시 자동 실행은 **전원의 기본값**이다. 매 실행마다 판단해서 등록이 사라져 있으면(brew 로
        // .app 번들이 교체되면 실제로 사라진다) 되살린다. 사용자가 끈 것은 두 갈래 모두 존중한다 —
        // 앱 토글로 끈 것은 userTurnedOffKey 로, 시스템 설정에서 끈 것은 .requiresApproval 상태로 걸러진다.
        // 실패를 삼키지 않는다: 로그 + 진단 키에 남기고, 플래그가 없으니 다음 실행에서 자동으로 재시도된다.
        // ★ 맥 앱스토어 판(v0.3.51)은 반대로 **기본 꺼짐**이다(심사 지침 2.4.5(iii)) — 사용자가 첫 실행 안내나 설정에서 켠 적이
        //   있을 때만(`userOptedInKey`) 되살린다. 판정은 `registerIfNeeded` 의 `edition`(이 바이너리의 판)이 한다.
        LoginItemRegistrar.registerIfNeeded(
            defaults: .standard,
            status: { SMAppService.mainApp.status },
            register: {
                do {
                    try SMAppService.mainApp.register()
                    return true
                } catch {
                    Logger(subsystem: "kingcheck", category: "loginItem")
                        .error("로그인 자동 실행 등록 실패: \(error.localizedDescription, privacy: .public)")
                    return false
                }
            }
        )
        // D1 실행 킥: 저장 세션을 실행당 1회 활성화한다(팝오버를 한 번도 열지 않아도).
        //
        // **이 한 줄이 없으면 무슨 일이 났는가**: MenuBarExtra(.window) 의 콘텐츠 뷰는 팝오버를 처음 열기 전까지
        // 생성되지 않는다(최소 재현 앱으로 실증). 저장 세션 활성화의 유일한 진입점이 CheckMenuView 의
        // `.task { await store.activateStoredSession() }` 였으므로, 메뉴바 아이콘을 한 번도 누르지 않으면 그 실행
        // 내내 토큰 회전·팀 확정·상태 폴링·하트비트·자동 근무 시작(넛지)이 전부 0회였다. 바로 위 LoginItemRegistrar
        // 로 로그인 자동 실행은 이미 켜져 있으니, 부팅 후 아이콘을 안 누르는 사용자에게는 "앱은 떠 있는데 근무가
        // 하나도 기록되지 않는" 상태가 하루 종일 지속된다.
        store.activateStoredSessionOnLaunch()
        // 판 1 부트 주기 · 옛 판 막기(계약 §7-2 — WorkTimerStoreBootstrap). 로그인 전에도 돈다(그땐 client_release('macos')).
        // 실행 킥 **뒤**다 — 첫 조회가 킥의 토큰 돌리기를 기다린다. 물러남 · 양보 실행은 위에서 이미 돌아갔으니 여기 안 온다.
        store.startClientGateCycle()
        // 맥 셋째 판 4-4-4 1번: 처음 켠 사람(세션 없음)에게 **한 번만** 팝오버를 저절로 연다 — 메뉴 막대 앱이라 아무 창도 안 떠
        // '안 켜진 줄' 알았다. 앱스토어 판의 첫 실행 안내 창이 뜨는 실행은 그 창이 같은 말을 하니 건너뛴다(다음 실행도 묻지 않는다).
        let masFirstRunWindow = MacAppStoreOnboarding.shouldShowFirstRun(edition: store.macEdition, defaults: .standard)
        if masFirstRunWindow { FirstRunPopover.markShown(defaults: .standard) }
        if FirstRunPopover.shouldOpen(defaults: .standard, hasSession: store.session != nil,
                                      masFirstRunWindow: masFirstRunWindow) {
            FirstRunPopover.markShown(defaults: .standard)
            DispatchQueue.main.asyncAfter(deadline: .now() + FirstRunPopover.delay) { [weak self] in
                guard let self, self.store.session == nil else { return }
                self.store.showsFirstRunMenuBarHint = true
                WindowTopAnchor.presentMenuPopover()
            }
        }
        // 케이크 아잉이 장식 원본(v0.3.66)을 시작 뒤 한가할 때 **메인 밖에서** 미리 굽는다. 처음 굽기는 무겁다(딸기 release ~78ms) —
        // 미리 안 구우면 케이크를 입은 사람의 첫 오버레이나, 케이크를 안 입은 사람이 울트라로 남의 케이크를 맞는 순간 메인이 그만큼 멎는다.
        // 조건 없이 누구에게나 한 번이다(`CakeAingFinish.prewarmDecorTemplates` 주석).
        CakeAingFinish.prewarmDecorTemplates(after: 5)
        // 빼빼로 아잉이 장식(v0.3.77 — 상자 2048×768 + 막대 셋 ≈ 13MB · release ~0.7초)은 **입었거나 가진 사람만** 같은 때 메인 밖에서 미리 굽는다
        // (조정자 결정 11-04 — `PeperoPrewarmGate`). 시작 직후엔 상점 상태가 없어 보유를 모를 수 있다 — 로컬 저장 선택값(지금 입은 캐릭터)으로 먼저
        // 가르고, 가진 것은 상점 상태(`applyShopState`) · 선물 받기(`applyCakeGiftClaim`)가 문을 다시 두드린다(한 번만 굽는다).
        PeperoPrewarmGate.shared.arm(after: 5,
                                     wornID: CheckCharacter3DScene.selectedCharacter(defaults: store.characterDefaults).id,
                                     ownedIDs: store.ownedCharacterIDs)
        // 맥 앱스토어 판(v0.3.51): 첫 실행 안내(로그인 시 자동 실행 · AI 기록 읽기 동의를 한 화면에서 — 한 번만)와
        // 다른 판(brew·DMG) 동시 실행 경고(한 번만). Developer ID 판에서는 `start()` 가 아무 창도 만들지 않는다.
        masOnboarding = MacAppStoreOnboardingController(store: store)
        masOnboarding?.start()
    }

    /// 할 일 보드를 만들고 오버레이 훅에 잇는다. **판단은 전부 배선(TodoBoardWiring)이** 하고 오버레이는
    /// 사실만 알린다. 여기서는 소유(수명)만 갖는다.
    ///
    /// 목록 파일은 계정별로 나눈다 — 한 맥을 여러 사람이 쓰거나 계정을 갈아탔을 때 남의 할 일이 보이면 안 된다.
    /// 로그인 전에는 `todos.local.json` 을 쓰고, 이 실행에서 세션이 이미 복구돼 있으면 그 계정 파일로 연다.
    /// **실행 중에 계정이 바뀌면 파일도 바뀐다**(v0.3.30 — 예전에는 실행 때 고른 파일을 끝까지 썼다). 그 전환과 서버 동기화
    /// (실행·로그인 직후 · 보드 열기 · 고친 뒤 1.5초 · 5분마다 · 깨어날 때)는 `TodoSyncWiring.live` 가 건다.
    /// 로그아웃 상태의 `todos.local.json` 은 동기화하지 않는다.
    ///
    /// **투명도는 반대로 계정별이 아니다.** 목록은 '내가 쓴 내용'이라 남에게 보이면 안 되지만, 투명도는
    /// 이 맥의 화면 사정(바탕화면 밝기·모니터·주변 조명)에 대한 답이라 계정과 아무 상관이 없고 새는 정보도
    /// 없다(숫자 하나다). 계정을 갈아탈 때마다 0.55 로 돌아가면 사용자는 원인 모를 설정 초기화로 읽는다 —
    /// 그래서 UserDefaults 한 키(check.todoBoardOpacity)에 **맥 단위**로 남긴다.
    ///
    /// 조립은 `TodoBoardWiring.assemble` 이 한다(여기서 `new` 를 흩뿌리면 투명도 스토어가 둘이 되는
    /// 사고를 아무도 못 막는다 — 그 함수 주석 참고). 이 메서드는 실행당 1회, 수명 소유만 갖는다.
    /// 미션 줄 › 로 할 일 보드를 연다(셋째 판 4-4-5 2번). 캐릭터가 화면에 있으면 클릭으로 열 때와 같은 자리, 없으면(근무 밖)
    /// 메뉴바 아래 화면 오른쪽 위 — 앵커를 오른쪽 위 구석 한 점으로 주면 보드가 그 왼쪽 · 위 정렬로 선다(`TodoBoardAnchor`).
    private func openTodoBoardFromMission() {
        guard let board = todoBoard?.board, let overlay = overlayController else { return }
        if overlay.panel.isVisible {
            board.open(anchor: overlay.panel.frame, screenVisibleFrame: TodoBoardWiring.screenVisibleFrame(for: overlay.panel))
        } else if let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            let corner = NSRect(x: visible.maxX - 12, y: visible.maxY - 12, width: 1, height: 1)
            board.open(anchor: corner, screenVisibleFrame: visible)
        }
    }

    private func wireTodoBoard() {
        guard let overlay = overlayController else { return }
        let board = TodoBoardWiring.assemble(
            overlay: overlay,
            listFileURL: TodoFileStore.defaultURL(userID: store.session?.userID),
            defaults: .standard,
            isTodoEnabled: { [weak self] in self?.store.isTodoEnabled ?? false }
        )
        todoBoard = board
        // 미션 줄 › '할 일'(맥 셋째 판 4-4-5 2번): 근무 밖에서도 보드를 연다 — 캐릭터가 떠 있으면 그 옆, 없으면 화면 오른쪽 위.
        store.onOpenTodoBoard = { [weak self] in self?.openTodoBoardFromMission() }
        // 파일 결정자는 위 목록 파일과 **같은 함수**여야 한다(다르면 조정자가 실행 직후 "계정이 바뀌었다"로 읽고 파일을 갈아 끼운다).
        // 깨어남 통지는 NSWorkspace 의 센터에서만 온다 — 기본 센터(NotificationCenter.default)로는 didWake 가 안 온다.
        todoSync = TodoSyncWiring.live(
            board: board,
            store: store,
            fileURL: { TodoFileStore.defaultURL(userID: $0) },
            wakeNotifications: NSWorkspace.shared.notificationCenter
        )
    }

    /// 설정 창을 배선한다(실행당 1회). **창의 수명은 컨트롤러가 들고, 여는 경로는 세 갈래로 모인다**:
    /// 팝오버의 기어 버튼(`CheckSettingsWindowController.shared.show()`), ⌘,, 그리고 아래 `@objc` 액션.
    ///
    /// 담는 뷰는 컨트롤러의 기본값(`CheckSettingsView`)이다 — 여기서 다시 적으면 조립 지점이 둘이 된다.
    private func wireSettingsWindow() {
        CheckSettingsWindowController.shared.configure(store: store)
        CheckSettingsShortcut.install { CheckSettingsWindowController.shared.show() }
        // 대화 글자 크기 ⌘+ · ⌘− · ⌘0(0.4.5) — 팝오버에서 1:1 대화 · 그룹 대화방이 보일 때만 삼킨다(`ChatTextSizeShortcut`).
        ChatTextSizeShortcut.install(store: store)
        // 미니게임 창도 같은 자리에서 배선한다(v0.2.46). 창 자체는 첫 `show()` 에 만들어지므로 여기서는
        // 스토어만 물린다 — 게임을 한 번도 안 여는 실행에서는 창이 아예 생기지 않는다.
        CheckMiniGameWindowController.shared.configure(store: store)
        // 1:1 오목 창(v0.3.27)도 같은 자리에서 배선한다. 창은 첫 `show()` 에 만들어진다.
        // 미니게임 창과 달리 **키를 잃거나 닫혀도 대국을 끝내지 않는다**(시간은 서버가 잰다 — CheckGomokuWindow.swift 머리 주석).
        // 오목 스토어는 상대만 들고 있어서 내 이름·캐릭터는 `me` 문으로 이 스토어에서 읽어 넘긴다.
        CheckGomokuWindowController.shared.configure(store: store.gomoku, me: { [weak self] in
            guard let self else { return GomokuPlayerFace.fallback }
            return GomokuPlayerFace.me(from: self.store)
        }, safety: store)
        // 1:1 체스 창(v0.3.44)도 같은 자리에서 배선한다 — 오목 창과 형제다(키를 잃거나 닫혀도 대국을 끝내지 않는다).
        CheckChessWindowController.shared.configure(store: store.chess, me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, safety: store)
        // 1:1 테트리스 창(v0.3.60)도 같은 자리에서 배선한다 — 체스 창의 형제다(키를 잃거나 닫혀도 판을 끝내지 않는다).
        CheckTetrisDuelWindowController.shared.configure(store: store.tetris, me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, safety: store)
        // 아잉 큐브 창(v0.3.69)도 같은 자리에서 배선한다 — 테트리스 창의 형제다(키를 잃거나 닫혀도 판을 끝내지 않는다).
        CheckRummyWindowController.shared.configure(store: store.rummy, me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, safety: store)
        // 아잉 뒤집기 창도 같은 자리에서 배선한다 — 체스 창의 형제다(키를 잃거나 닫혀도 판을 끝내지 않는다). 내 얼굴은
        // `ReversiPlayerFace`(순위표의 내 줄을 가리려고 user id 를 함께 싣는다)로 읽는다.
        CheckReversiWindowController.shared.configure(store: store.reversi, me: { [weak self] in
            guard let self else { return ReversiPlayerFace.fallback }
            return ReversiPlayerFace.me(from: self.store)
        }, safety: store)
        // 아잉 마작 창도 같은 자리에서 배선한다 — 큐브 창의 형제다(닫아도 판은 자동으로 끝까지 — 닫기 ≠ 기권).
        CheckMahjongWindowController.shared.configure(store: store.mahjong, me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, safety: store)
        // 1:1 길건너 창도 같은 자리에서 배선한다 — 테트리스 창의 형제다(키를 잃거나 닫혀도 판을 끝내지 않는다).
        CheckCrossyDuelWindowController.shared.configure(store: store.crossyDuel, me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, safety: store)
        // 캐릭터 뽑기 창(v0.3.54 — 캡슐 기계)도 같은 자리에서 배선한다. 창은 첫 `show()` 에 만들어진다(상점 뽑기 패널의 [뽑기 · 50] ·
        // 캐릭터 고르기의 잠긴 황금 아잉이). 로그아웃은 스토어가 닫는다(`resetGachaState`).
        CheckGachaWindowController.shared.configure(store: store)
        // 생일 축하 창(v0.3.66 — 케이크 아잉이 선물)도 같은 자리에서 배선한다. 창은 첫 `show()` 에 만들어진다(열린 선물이 있으면 실행당 한 번
        // 스스로 · 메뉴 팝오버의 '다시 열기' 카드). 로그아웃은 스토어가 닫는다(`resetCakeGiftState`).
        CheckCakeGiftWindowController.shared.configure(store: store)
        // ★ **AI 리밋 창은 v0.3.46 에 사라졌다.** 카드가 팝오버 안으로 들어왔다(사용자 지시: "메인 화면
        //   자체에 다 뜨게끔") — 그리는 것은 `CheckAILimitsCard` 이고 배선할 창 수명이 없다. 여기에
        //   `CheckAILimitsWindowController` 를 다시 더하지 마라.
        //   갱신을 당기는 자리는 **팝오버 열림**이다(`WorkTimerStore.isMenuPresented` 쪽의
        //   `refreshAILimitsIfNeeded(force: true)`) — 창이 있던 동안에도 그 길이 이미 있었고, 스토어의 5분
        //   하한이 난사를 막는다(Claude 는 5분에 5회로 막는다).
        // ★ **제보·메시지 창은 v0.2.50 에 사라졌다.** 둘 다 팝오버 하위 패널로 내려왔고(사용자 지시:
        //   "제보창도 팝오버 창 안에서만 뜨게", "그 창 안에서 그 사람과의 1대1 메시지 화면으로만"),
        //   패널은 배선할 창 수명이 없다 — 그리는 것은 `CheckMenuView` 이고 상태는 스토어 깃발 하나다.
        //   여기에 `configure(store:)` 를 다시 더하지 마라. 남은 별도 창은 설정·미니게임·1:1 오목·1:1 체스·1:1 테트리스·캐릭터 뽑기 여섯이다.
        // 실행 중인 앱에서 창이 **실제로** 떴는지 밖에서 재기 위한 문(인자가 없으면 아무 일도 안 한다).
        // 이 저장소에서 창 검증은 CGWindowList 실측 없이는 성립하지 않는다 — 근거는 그 타입 주석 참고.
        CheckSettingsWindowProbe.startIfRequested()
        // 클라우드 맥 '실제 조작 한 판' 시험의 문(인자가 없으면 아무 일도 안 한다 · 맥 앱스토어 판엔 없다 — 그 타입 주석).
        CheckPlayProbe.startIfRequested(store: store)
    }

    /// 1:1 오목(v0.3.27)의 문들을 잇는다(실행당 1회). **넷 다 빠져도 컴파일·테스트는 조용히 초록이다** —
    /// 스토어 쪽 문이 전부 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 테스트(V0327GomokuWindowTests)가 줄마다 되묻는다.
    ///   ① `presentWindow` — 스토어의 `openWindow(focusMatchID:)` 가 창을 띄우는 유일한 문. 없으면 미니게임 입구 ·
    ///      배너 [수락] · 말풍선 클릭이 전부 상태만 불러오고 창은 안 뜬다.
    ///   ② `onInviteArrived` — 처음 본 받은 신청을 캐릭터 말풍선 **큐**에 넣는다(못 띄우면 큐가 기다린다).
    ///   ③ 말풍선 클릭 → 그 대국 id 로 창 열기. 팝오버를 거치지 않은 길이라 팝오버 닫기를 부르지 않는다.
    ///   ④ 로그아웃·계정 전환 → 창 닫기 + 말풍선 큐 비우기. 깃발만 비우면 내용이 빈 창이 화면에 남는다.
    private func wireGomoku() {
        let gomoku = store.gomoku
        // 순위표·관전(0.3.41)은 **맥만** 켠다. 스토어는 폰과 공용이라 기본이 꺼짐이고, 이 한 줄이 없으면 순위 열은
        // 영영 로딩이고 [관전] 은 아무 요청도 안 낸다 — 폰이 같은 조회를 헛되이 당기지 않게 하는 대가다.
        gomoku.spectatorFeaturesEnabled = true
        gomoku.presentWindow = { CheckGomokuWindowController.shared.show() }
        // 로그아웃·계정 전환의 reset() 이 부르는 닫기 문. 아래 계정 감시자와 겹쳐도 close() 는 멱등이다 — 둘 중 하나만 살아도 창이 남지 않게.
        gomoku.dismissWindow = { CheckGomokuWindowController.shared.close() }
        // 사람이 오목 창을 닫았다 — 미니게임 창에서 들어온 창이면 미니게임 창이 다시 선다(2026-11-03 대표 요청 ⑧ · `duelWindowDidClose`).
        CheckGomokuWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.gomoku, byUser: byUser)
        }
        gomoku.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueGomokuInvite(invite)
        }
        // 판이 막 시작됐다(신청자는 상대가 수락한 순간을 모른다). 스토어가 창을 띄운 직후 부르고, 앱이 앞에 없으면 주의를 끈다.
        gomoku.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        // 창이 안 보이거나 가려진 동안 내 차례가 왔다 → 캐릭터 말풍선("○○님이 뒀어요 · 내 차례예요"). 누르면 위 onOpenGomoku 로 창이 열린다.
        gomoku.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueGomokuAttention(attention)
        }
        overlayController?.onOpenGomoku = { [weak self] matchID in
            self?.store.gomoku.openWindow(focusMatchID: matchID)
        }
        GomokuAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckGomokuWindowController.shared.close()
            self?.overlayController?.clearGomokuInvites()
        }.start()
    }

    /// 확성기 배너 창(2026-10-30 — `CheckMegaphoneBannerWindow.swift`). 컨트롤러가 배너 스토어의 `current` 와 미룸(대결 단계 · 미니게임 창)을
    /// 지켜본다. 이 한 줄이 없으면 컴파일도 스토어 시험도 초록이지만 확성기는 **메시지함에서 빠지기만 하고 어디에도 안 뜬다**
    /// — 그래서 `MegaphoneBannerPanelTests` 의 소스 계약이 이 배선과 그 순서(오버레이 컨트롤러 뒤)를 글자로 되묻는다.
    private func wireMegaphoneBanner() {
        let controller = MegaphoneBannerWindowController(store: store)
        controller.start()
        megaphoneBannerController = controller
        // 보이스오버가 켜져 있으면 배너를 저절로 올리지 않는다 — 5초 안에 본문을 다 못 듣는다([닫기] 로만). 켬·끔은 KVO 로 다시 판단한다.
        store.megaphoneBanner.holdsAutoDismiss = { NSWorkspace.shared.isVoiceOverEnabled }
        megaphoneVoiceOverObservation = NSWorkspace.shared.observe(\.isVoiceOverEnabled) { [weak store] _, _ in
            Task { @MainActor in store?.megaphoneBanner.autoDismissHoldChanged() }
        }
    }

    /// 1:1 체스(v0.3.44)의 문들을 잇는다(실행당 1회). **전부 빠져도 컴파일·테스트는 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 테스트(V0344ChessWindowTests)가 줄마다 되묻는다.
    ///   ① `spectatorFeaturesEnabled` — 순위·관전의 **주 스위치**. 스토어는 폰과 공용이라 기본이 꺼짐이고
    ///      이 한 줄이 없으면 순위 열은 영영 "불러오고 있어요" 이고 [관전] 은 아무 요청도 안 낸다.
    ///   ② `presentWindow` — 스토어의 `openWindow(focusMatchID:)` 가 창을 띄우는 유일한 문. 없으면
    ///      미니게임 입구가 상태만 불러오고 창은 안 뜬다.
    ///   ③ `dismissWindow` — 로그아웃·계정 전환의 `reset()` 이 부르는 닫기 문(아래 감시자와 겹쳐도 멱등이다).
    ///   ④ `requestAttention` — 판이 막 시작됐는데 앱이 뒤에 있을 때 주의를 끈다.
    ///   ⑤ ★ `onInviteArrived`·`onAttention` — **창 밖에서 체스를 아는 유일한 길**이다. 스토어는 이 문 둘을
    ///      부르는데(ChessStore.applyInvite · noteMatchProgress) 0.3.44 초안은 어디에도 물리지 않아, 받은 신청은
    ///      TTL 60초 안에 아무 데도 전달되지 않고(서버는 '맥에서 근무 중' 이면 폰 푸시를 suppressed 로 적는다)
    ///      진행 중 판에서 창을 닫으면 "내 차례" 가 한 번도 안 와 **판돈이 걸린 판을 조용히 시간패**했다
    ///      (체스는 오목의 자동 착수 장치를 전부 버렸다 — DECISIONS B4).
    ///   ⑥ `onOpenChess` — 그 말풍선을 눌렀을 때 그 대국의 창. 빠지면 말풍선에 화살표도 안 붙는다.
    private func wireChess() {
        let chess = store.chess
        chess.spectatorFeaturesEnabled = true
        chess.presentWindow = { CheckChessWindowController.shared.show() }
        chess.dismissWindow = { CheckChessWindowController.shared.close() }
        CheckChessWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.chess, byUser: byUser)
        }
        chess.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        chess.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueChessInvite(invite)
        }
        chess.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueChessAttention(attention)
        }
        overlayController?.onOpenChess = { [weak self] matchID in
            self?.store.chess.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckChessWindowController.shared.close()
            self?.overlayController?.clearChessInvites()
        }.start()
    }

    /// 1:1 테트리스(v0.3.60)의 문들을 잇는다(실행당 1회). **전부 빠져도 컴파일·스토어 테스트는 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 테스트(V0360TetrisDuelWindowTests)가 줄마다 되묻는다.
    ///   ① `rankingEnabled` — 순위의 **주 스위치**. 스토어는 폰과 공용이라 기본이 꺼짐이고, 없으면 순위 탭은 영영 로딩이다.
    ///   ② `presentWindow` — `openWindow(focusMatchID:)` 와 **판 시작**이 창을 앞으로 띄우는 유일한 문. 없으면 상대가
    ///      수락해도 신청자 화면에는 아무것도 안 뜨고, 창을 못 띄운 사람은 준비하지 못해 30초 뒤 판이 무산된다(no_show).
    ///   ③ `dismissWindow` — 로그아웃·계정 전환의 `reset()` 이 부르는 닫기 문(아래 감시자와 겹쳐도 멱등이다).
    ///   ④ `requestAttention` — 판이 막 시작됐는데 앱이 뒤에 있을 때 주의를 끈다.
    ///   ⑤ `onInviteArrived`·`onAttention` — **창 밖에서 테트리스를 아는 길**(받은 신청 · "대결이 시작됐어요" 말풍선).
    ///   ⑥ `onOpenTetrisDuel` — 그 말풍선을 눌렀을 때 그 판의 창.
    ///   ⑦ `spectatorFeaturesEnabled`(v0.3.65) — **관전의 주 스위치**. 오목·체스와 같은 까닭으로 스토어 기본이 꺼짐이고,
    ///      이 한 줄이 없으면 로비 줄에 [관전] 칩이 아예 안 서고 `tetris_watch` 요청도 **한 번도** 안 나간다
    ///      (`rankingEnabled` 와 **따로** 둔다 — 순위 없이 관전만 여는 날이 온다).
    ///   ⑧ `framesEnabled` — **판 표시 프레임의 주 스위치**(명세 docs/plan/tetris-broadcast/SPEC.md). 스토어 기본이 꺼짐이라 이 한 줄이
    ///      없으면 `tetris_report` 가 언제나 `p_protocol` 1 이고 판 전용 소켓을 한 번도 안 연다(보고는 지금처럼 1초). 켜도 출시를 가르는
    ///      것은 서버 스위치(`tetris_frames_enabled()`)다 — 서버가 두 자리 모두 켰다고 말한 판에서만 소켓이 열린다.
    private func wireTetrisDuel() {
        let tetris = store.tetris
        tetris.rankingEnabled = true
        tetris.spectatorFeaturesEnabled = true
        tetris.framesEnabled = true
        tetris.presentWindow = { CheckTetrisDuelWindowController.shared.show() }
        tetris.dismissWindow = { CheckTetrisDuelWindowController.shared.close() }
        CheckTetrisDuelWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.tetris, byUser: byUser)
        }
        tetris.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        tetris.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueTetrisInvite(invite)
        }
        tetris.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueTetrisAttention(attention)
        }
        overlayController?.onOpenTetrisDuel = { [weak self] matchID in
            self?.store.tetris.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckTetrisDuelWindowController.shared.close()
            self?.overlayController?.clearTetrisInvites()
        }.start()
    }

    /// 아잉 큐브(v0.3.69)의 문들을 잇는다(실행당 1회). 테트리스와 같은 까닭으로 **전부 빠져도 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 시험(V0369RummyWiringTests)이 줄마다 되묻는다.
    ///   ① `rankingEnabled` — 순위의 **주 스위치**(스토어는 폰과 공용이라 기본이 꺼짐). 없으면 순위 탭은 영영 로딩이다.
    ///   ② `presentWindow` — `openWindow(focusMatchID:)` 와 판 시작이 창을 띄우는 유일한 문. 없으면 방장이 시작해도
    ///      참가자 화면에 아무것도 안 뜨고, 첫 차례 60초가 그대로 흘러 시간 초과 벌칙을 받는다.
    ///   ③ `dismissWindow` — 로그아웃·계정 전환의 `reset()` 이 부르는 닫기 문(아래 감시자와 겹쳐도 멱등이다).
    ///   ④ `requestAttention` — 내 차례인데 앱이 뒤에 있을 때 독 주의(테트리스 판 시작과 같은 길).
    ///   ⑤ `onInviteArrived`·`onAttention` — **창 밖에서 아잉 큐브를 아는 길**(받은 초대 · "내 차례예요" 말풍선).
    ///   ⑥ `onOpenRummy` — 그 말풍선을 눌렀을 때 그 방·판의 창.
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다 — 오목·체스·테트리스와 같은 자리다.
    private func wireRummy() {
        let rummy = store.rummy
        rummy.rankingEnabled = true
        rummy.presentWindow = { CheckRummyWindowController.shared.show() }
        rummy.dismissWindow = { Self.closeRummyWindow() }
        CheckRummyWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.rummy, byUser: byUser)
        }
        rummy.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        rummy.onInviteArrived = { [weak self] room in
            self?.overlayController?.enqueueRummyInvite(room)
        }
        rummy.onAttention = { [weak self] text in
            self?.overlayController?.enqueueRummyAttention(text)
        }
        overlayController?.onOpenRummy = { [weak self] matchID in
            self?.store.rummy.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            Self.closeRummyWindow()
            self?.overlayController?.clearRummyInvites()
        }.start()
        // 2판(§2.3): 받침대 자리는 판마다 이 맥에 남긴다 — 앱을 다시 켜도 내가 놓은 자리 그대로(판이 끝나면 코어가 지운다).
        // 시험은 앱 델리게이트를 거치지 않아 Preferences 를 더럽히지 않는다(코어 기본은 nil = 저장 안 함).
        rummy.rackDefaults = .standard
        // 2판 §6: 이 맥이 손댄 판(create·join·start·draft·play·draw·react 를 보낸 판)만 하트비트·이탈을 보낸다 —
        // 같은 계정의 놀던 맥을 끄거나 로그아웃해도 다른 맥의 판이 기권되지 않게. 앱을 다시 켜도 이어지도록 이 맥에 남긴다.
        rummy.engagedDefaults = .standard
        // 2판 §6 후속: 이 맥이 쥔 판 동안 App Nap 을 막는다(창이 가려져도 하트비트 10초가 밀리지 않게). 놓기는 코어가 알린다.
        let rummyActivity = RummyActivityHold()
        rummy.onHoldingMatchChange = { holding in rummyActivity.set(holding) }
        // 2판(§1.2) 하트비트는 코어가 판·방 동안 10초마다 스스로 보낸다(창과 무관). 앱 수명에 잇는 것은 하나 —
        // 잠에서 깨면 다음 10초를 기다리지 않고 **바로 한 번** 보낸다(잠든 사이 쌓인 공백을 90초 끊김 판정 전에 메운다).
        _ = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                rummy.heartbeatNow()
            }
        }
    }

    /// 아잉 뒤집기(1:1 리버시)의 문들을 잇는다(실행당 1회). 체스와 같은 까닭으로 **전부 빠져도 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 시험(V03xxReversiWiringTests)이 줄마다 되묻는다.
    ///   ① `rankingEnabled` · `spectatorFeaturesEnabled` — 순위·관전의 **주 스위치**(스토어는 폰과 공용이라 기본이 꺼짐).
    ///   ② `presentWindow` — `openWindow(focusMatchID:)` 와 판 시작이 창을 띄우는 유일한 문.
    ///   ③ `dismissWindow` — 로그아웃·계정 전환의 `reset()` 이 부르는 닫기 문(아래 감시자와 겹쳐도 멱등이다).
    ///   ④ `requestAttention` — 판이 막 시작됐는데 앱이 뒤에 있을 때 주의를 끈다.
    ///   ⑤ `onInviteArrived`·`onAttention` — **창 밖에서 아잉 뒤집기를 아는 길**(받은 신청 · "내 차례예요" 말풍선).
    ///      한 수 30초라 창을 닫아 둔 사람에게 이 길이 없으면 자동 착수 3번으로 **판돈을 잃는다**.
    ///   ⑥ `onOpenReversi` — 그 말풍선을 눌렀을 때 그 판의 창.
    ///   ⑦ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만 · duelWindowDidClose).
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다 — 다른 1:1 게임과 같은 자리다.
    private func wireReversi() {
        let reversi = store.reversi
        reversi.rankingEnabled = true
        reversi.spectatorFeaturesEnabled = true
        reversi.presentWindow = { CheckReversiWindowController.shared.show() }
        reversi.dismissWindow = { CheckReversiWindowController.shared.close() }
        // 사람이 아잉 뒤집기 창을 닫았다 — 미니게임 창에서 들어온 창이면 미니게임 창이 다시 선다(2026-11-03 대표 요청 ⑧ · `duelWindowDidClose`).
        CheckReversiWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.reversi, byUser: byUser)
        }
        reversi.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        reversi.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueReversiInvite(invite)
        }
        reversi.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueReversiAttention(attention)
        }
        overlayController?.onOpenReversi = { [weak self] matchID in
            self?.store.reversi.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckReversiWindowController.shared.close()
            self?.overlayController?.clearReversiInvites()
        }.start()
    }

    /// 아잉 마작(4인 리치 마작)의 문들을 잇는다(실행당 1회). 뒤집기와 같은 까닭으로 **전부 빠져도 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 시험(V03xxMahjongWiringTests)이 줄마다 되묻는다.
    ///   ① `rankingEnabled` — 순위의 주 스위치(스토어는 폰과 공용이라 기본이 꺼짐). 관전은 없다(대표 답).
    ///   ② `presentWindow` · ③ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ④ `requestAttention` — 모양만(메뉴바 앱이라 독 주의는 거의 안 보인다 — 완화책은 말풍선·점·배너).
    ///   ⑤ `onInviteArrived`·`onAttention` — **창 밖에서 아잉 마작을 아는 길**(받은 초대 · 판 시작·국마다 첫 차례·자리 비움·닫기 안내).
    ///   ⑥ `onOpenMahjong` — 그 말풍선을 눌렀을 때 그 방·판의 창.
    ///   ⑦ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만). 닫기 안내 말풍선은 창 컨트롤러가
    ///      스토어(`windowDidClose(byUser:)`)에 직접 알린다 — 여기서 또 부르면 한 번 닫기에 두 번 알린다.
    ///   ⑧ App Nap — 이 기기가 연 방·판(room·active) 동안 붙든다(5초 깨우기가 밀리면 판이 멎는다). 연습판은 빼다.
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다 — 다른 게임과 같은 자리다.
    private func wireMahjong() {
        let mahjong = store.mahjong
        mahjong.rankingEnabled = true
        mahjong.presentWindow = { CheckMahjongWindowController.shared.show() }
        mahjong.dismissWindow = { CheckMahjongWindowController.shared.close() }
        CheckMahjongWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.mahjong, byUser: byUser)
        }
        mahjong.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        mahjong.onInviteArrived = { [weak self] room in
            self?.overlayController?.enqueueMahjongInvite(room)
        }
        mahjong.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueMahjongAttention(attention)
        }
        overlayController?.onOpenMahjong = { [weak self] matchID in
            self?.store.mahjong.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckMahjongWindowController.shared.close()
            self?.overlayController?.clearMahjongInvites()
        }.start()
        let mahjongActivity = MahjongActivityHold()
        mahjong.onHoldingActivityChange = { holding in mahjongActivity.set(holding) }
    }

    /// 1:1 길건너의 문들을 잇는다(실행당 1회). 테트리스·마작과 같은 까닭으로 **전부 빠져도 조용히 초록이다** —
    /// 스토어 쪽 문이 옵셔널이라 `?.` 가 삼킨다. 그래서 소스 계약 시험(V03xxCrossyDuelWiringTests)이 줄마다 되묻는다(CD/SPEC.md §9.5 #13).
    ///   ① `rankingEnabled` — 순위의 주 스위치(스토어는 폰과 공용이라 기본이 꺼짐). 관전은 없다.
    ///   ② `presentWindow` · ③ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ④ `requestAttention` — 모양만(메뉴바 앱이라 독 주의는 거의 안 보인다 — 완화책은 말풍선·점·배너).
    ///   ⑤ `onInviteArrived`·`onAttention` — **창 밖에서 1:1 길건너를 아는 길**(받은 신청 · 판 시작).
    ///   ⑥ `onOpenCrossyDuel` — 그 말풍선을 눌렀을 때 그 판의 창.
    ///   ⑦ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만).
    ///   ⑧ App Nap — 카운트다운·판 중(이 기기가 연 판) 붙든다. 보고가 밀리면 서버가 15초 침묵 패를 낸다.
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다 — 다른 게임과 같은 자리다.
    private func wireCrossyDuel() {
        let crossyDuel = store.crossyDuel
        crossyDuel.rankingEnabled = true
        crossyDuel.presentWindow = { CheckCrossyDuelWindowController.shared.show() }
        crossyDuel.dismissWindow = { CheckCrossyDuelWindowController.shared.close() }
        CheckCrossyDuelWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.crossyDuel, byUser: byUser)
        }
        crossyDuel.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        crossyDuel.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueCrossyDuelInvite(invite)
        }
        crossyDuel.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueCrossyDuelAttention(attention)
        }
        overlayController?.onOpenCrossyDuel = { [weak self] matchID in
            self?.store.crossyDuel.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckCrossyDuelWindowController.shared.close()
            self?.overlayController?.clearCrossyDuelInvites()
        }.start()
        let crossyDuelActivity = CrossyDuelActivityHold()
        crossyDuel.onHoldingActivityChange = { holding in crossyDuelActivity.set(holding) }
    }

    /// 1:1 알까기의 문들을 잇는다(실행당 1회 — 길건너 꼴, alkkagi/v2 SPEC §6 #1). 스토어 쪽 문이 옵셔널이라 **전부 빠져도 조용히
    /// 초록이다** — 그래서 소스 계약 시험(V03xxAlkkagiWiringTests)이 줄마다 되묻는다.
    ///   ① `rankingEnabled` · `spectatorFeaturesEnabled` — 순위 · 관전의 주 스위치(스토어 기본은 꺼짐 — 시험 · 미리보기 조립).
    ///   ② 창 `configure(store:safety:)` — `safety` 는 창 루트의 아바타 캐릭터 표(`appUserAvatarCharacters(from:)`)를 흘린다.
    ///   ③ `presentWindow` · ④ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ⑤ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만).
    ///   ⑥ `requestAttention` — 모양만(메뉴바 앱이라 독 주의는 거의 안 보인다 — 완화책은 말풍선·점·배너).
    ///   ⑦ `onInviteArrived` · `onAttention` — **창 밖에서 1:1 알까기를 아는 길**(받은 신청 · 판 시작 · 내 차례). 한 수 30초라 창을
    ///      닫아 둔 사람에게 차례 말풍선이 없으면 세 번 넘겨 판돈을 잃는다.
    ///   ⑧ `onOpenAlkkagi` — 그 말풍선을 눌렀을 때 그 판의 창.
    ///   ⑨ 계정 감시자 — 로그아웃 · 계정 전환에 창을 닫고 말풍선 큐를 비운다.
    /// App Nap 붙들기는 없다(차례제 다수 — SPEC §2.2). `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다.
    private func wireAlkkagi() {
        let alkkagi = store.alkkagi
        alkkagi.rankingEnabled = true
        alkkagi.spectatorFeaturesEnabled = true
        CheckAlkkagiWindowController.shared.configure(store: alkkagi, safety: store)
        alkkagi.presentWindow = { CheckAlkkagiWindowController.shared.show() }
        alkkagi.dismissWindow = { CheckAlkkagiWindowController.shared.close() }
        CheckAlkkagiWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.alkkagi, byUser: byUser)
        }
        alkkagi.requestAttention = {
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
        }
        alkkagi.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueAlkkagiInvite(invite)
        }
        alkkagi.onAttention = { [weak self] attention in
            self?.overlayController?.enqueueAlkkagiAttention(attention)
        }
        overlayController?.onOpenAlkkagi = { [weak self] matchID in
            self?.store.alkkagi.openWindow(focusMatchID: matchID)
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckAlkkagiWindowController.shared.close()
            self?.overlayController?.clearAlkkagiInvites()
        }.start()
    }

    /// 아잉 윷놀이의 문들을 잇는다(실행당 1회 — 마작 꼴). 스토어 쪽 문이 옵셔널이라 **전부 빠져도 조용히 초록이다** — 그래서 소스 계약
    /// 시험(V03xxYutWiringTests)이 줄마다 되묻는다.
    ///   ① 창 `configure(store:)` · ② `presentWindow` · ③ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ④ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만).
    ///   ⑤ `onInviteArrived` — **창 밖에서 초대를 아는 길**(캐릭터 말풍선). 폴링은 창이 보일 때만 돌아서 창을 안 연 사람에게는
    ///      이 말풍선 · 팝오버 배너 · 메뉴바 점이 초대(방 TTL 10분)를 아는 세 표면이다.
    ///   ⑥ `onOpenYut` — 그 말풍선을 눌렀을 때 윷놀이 창(로비의 받은 초대 줄이 그 방을 보인다).
    ///   ⑦ 계정 감시자 — 로그아웃 · 계정 전환에 창을 닫고 말풍선 큐를 비운다.
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다.
    private func wireYut() {
        let yut = store.yut
        CheckYutWindowController.shared.configure(store: yut, safety: store)
        yut.presentWindow = { CheckYutWindowController.shared.show() }
        yut.dismissWindow = { CheckYutWindowController.shared.close() }
        CheckYutWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.yut, byUser: byUser)
        }
        yut.onInviteArrived = { [weak self] room in
            self?.overlayController?.enqueueYutInvite(room)
        }
        yut.onAttention = { [weak self] attention in self?.overlayController?.enqueueYutAttention(attention) }
        overlayController?.onOpenYut = { [weak self] _ in
            self?.store.yut.openWindow()
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckYutWindowController.shared.close()
            self?.overlayController?.clearYutInvites()
        }.start()
    }
    /// 아잉 줄다리기의 문들을 잇는다(실행당 1회 — 윷 · 알까기 꼴). 스토어 쪽 문이 옵셔널이라 **전부 빠져도 조용히 초록이다** — 그래서 소스 계약
    /// 시험(V03xxTugWiringTests)이 줄마다 되묻는다.
    ///   ① 창 `configure(store:)` · ② `presentWindow` · ③ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ④ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만).
    ///   ⑤ `onInviteArrived` — **창 밖에서 신청을 아는 길**(캐릭터 말풍선). 폴링은 창이 보일 때만 돌아서 창을 안 연 사람에게는
    ///      이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청(1분)를 아는 세 표면이다.
    ///   ⑥ `onOpenTug` — 그 말풍선을 눌렀을 때 줄다리기 창(로비의 받은 신청 줄에서 수락 · 거절).
    ///   ⑦ 계정 감시자 — 로그아웃 · 계정 전환에 창을 닫고 말풍선 큐를 비운다.
    /// `onMatchFinished`(일일 미션 진행)는 소유자(WorkTimerStore)가 잇는다.
    private func wireTug() {
        let tug = store.tug
        CheckTugWindowController.shared.configure(store: tug, safety: store)
        tug.presentWindow = { CheckTugWindowController.shared.show() }
        tug.dismissWindow = { CheckTugWindowController.shared.close() }
        CheckTugWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.tug, byUser: byUser)
        }
        tug.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueTugInvite(invite)
        }
        // 판이 섰다(내가 보낸 신청을 상대가 수락 · 앱을 다시 켜 진행 중 판을 찾음) — 창을 띄운다. 준비 보고는 창이 보일 때만 나가므로
        // 창이 안 뜨면 판이 서지 않고 30초 뒤 무효(no_show · 루비 환불)가 된다.
        tug.onMatchStarted = { [weak tug] _ in tug?.openWindow() }
        overlayController?.onOpenTug = { [weak self] _ in
            self?.store.tug.openWindow()
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckTugWindowController.shared.close()
            self?.overlayController?.clearTugInvites()
        }.start()
    }

    /// 아잉 큐브 창을 닫는다(멱등 — 창이 아직 없으면 아무것도 안 한다). 창 컨트롤러의 공개 표면은 `configure`·`show` 뿐이라
    /// (설계 §5 — 창 수명은 창 갈래 몫) 창 식별자(`frameAutosaveName`)로 찾아 표준 닫기를 보낸다. 닫기 통지(`windowWillClose`)는
    /// 창 컨트롤러가 받아 스토어에 '안 보임'을 알린다 — 빨간 점과 같은 길이다.
    static func closeRummyWindow() {
        let id = CheckRummyWindowController.frameAutosaveName
        for window in NSApp.windows where window.frameAutosaveName == id && window.isVisible {
            window.close()
        }
    }

    /// 언덕 드라이브 1:1 의 문들을 잇는다(실행당 1회 — 줄다리기 · 알까기 꼴). 스토어 쪽 문이 옵셔널이라 **전부 빠져도 조용히 초록이다** —
    /// 그래서 소스 계약 시험(V04xxHillDuelWiringTests)이 줄마다 되묻는다.
    ///   ① 창 `configure(store:)` · ② `presentWindow` · ③ `dismissWindow` — 창을 띄우고 닫는 유일한 문.
    ///   ④ 창의 onClosed — 사람이 닫으면 미니게임 창으로 돌아온다(미니게임 창에서 들어온 창만).
    ///   ⑤ `onInviteArrived` — **창 밖에서 신청을 아는 길**(캐릭터 말풍선). 폴링은 창이 보일 때만 돌아서 창을 안 연 사람에게는
    ///      이 말풍선 · 팝오버 배너 · 메뉴바 점이 신청(1분)을 아는 세 표면이다.
    ///   ⑥ `onMatchStarted` — 판이 섰다(상대가 수락 · 방 판 · 앱을 다시 켜 진행 중 판을 찾음) → 창을 띄운다. 준비 보고는 창이 보일 때만
    ///      나가므로 창이 안 뜨면 판이 서지 않고 30초 뒤 무효(no_show · 루비 환불)가 된다.
    ///   ⑦ `onAttention` — 창이 안 보이거나 가려졌을 때만 오는 시작 주의(스토어 규칙 1) → 말풍선 + 독 튐.
    ///   ⑧ `onOpenHillDuel` — 말풍선을 눌렀을 때 1:1 창. ⑨ 계정 감시자 — 로그아웃 · 계정 전환에 창을 닫고 말풍선 큐를 비운다.
    ///   ⑩ App Nap — 이 기기가 두는 진행 중 판 동안 붙든다(`holdsActivity`). 창을 가린 채 보고가 밀리면 서버가 15초 침묵 패를 낸다.
    /// `onMatchFinished`(미션 목록 새로 읽기)는 소유자(WorkTimerStore)가 잇는다.
    private func wireHillDuel() {
        let hillDuel = store.hillDuel
        CheckHillDuelWindowController.shared.configure(store: hillDuel)
        hillDuel.presentWindow = { CheckHillDuelWindowController.shared.show() }
        hillDuel.dismissWindow = { CheckHillDuelWindowController.shared.close() }
        CheckHillDuelWindowController.shared.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.hillDuel, byUser: byUser)
        }
        hillDuel.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueHillDuelInvite(invite)
        }
        hillDuel.onMatchStarted = { [weak hillDuel] _ in hillDuel?.openWindow() }
        hillDuel.onAttention = { [weak self] attention in
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            self?.overlayController?.enqueueHillDuelAttention(attention)
        }
        overlayController?.onOpenHillDuel = { [weak self] _ in
            self?.store.hillDuel.openWindow()
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckHillDuelWindowController.shared.close()
            self?.overlayController?.clearHillDuelBubbles()
        }.start()
        let hillDuelActivity = HillDuelActivityHold()
        hillDuel.onHoldingActivityChange = { holding in hillDuelActivity.set(holding) }
    }

    // (박치기 축구 배선은 `closeRummyWindow` 뒤에 둔다 — 앞 1:1 게임 배선 시험들이 `wireX() {` ~ `closeRummyWindow() {` 를 그 게임 몸으로 읽는다.)
    /// 아잉 박치기 축구 창 배선(연습 12-06 · 1:1 12-07 — 언덕 1:1 `wireHillDuel` 꼴). 스토어 쪽 문이 옵셔널이라 **전부 빠져도 조용히
    /// 초록이다** — 그래서 소스 계약 시험(V04xxBumpSoccerDuelWiringTests)이 줄마다 되묻는다.
    ///   ① 창 `configure(me:duel:)` · 사이드바 문 → `BumpSoccerWindowDoor.present` → 창 · 사람이 닫으면 미니게임 창으로 되돌아오기.
    ///   ② 1:1 칸 = 서버 문(`BumpSoccerDuelSlot.isOpen` ← `doorOpen`). 연습(컴퓨터 상대)은 그룹이 막지 않는다(GGL v2 · 12-11).
    ///   ③ `presentWindow` · `dismissWindow` — 1:1 스토어가 창을 띄우고 닫는 유일한 문.
    ///   ④ `onInviteArrived` — **창 밖에서 신청을 아는 길**(캐릭터 말풍선 · 팝오버 배너 · 메뉴바 점 · 사이드바 점).
    ///   ⑤ `onMatchStarted` — 판이 섰다 → 연습을 접고 창을 띄운다(준비 보고는 창이 보일 때만 나가 창이 안 뜨면 30초 뒤 no_show).
    ///   ⑥ `onAttention` — 창이 안 보이거나 가려졌을 때만 오는 시작 주의 → 말풍선 + 독 튐. ⑦ `onOpenBumpSoccer` — 말풍선 → 창.
    ///   ⑧ 계정 감시자 — 로그아웃 · 계정 전환에 창을 닫고 말풍선 큐를 비운다(스토어 `reset` 은 소유자가 부른다).
    ///   ⑨ App Nap — 이 기기가 두는 진행 중 1:1 판 동안 붙든다(`holdsActivity`). 연습 판은 창 컨트롤러가 모델 신호에 직접 잇는다.
    /// `onMatchFinished`(미션 목록 새로 읽기)는 소유자(WorkTimerStore)가 잇는다.
    private func wireBumpSoccer() {
        let controller = CheckBumpSoccerWindowController.shared
        let duel = store.bumpSoccerDuel
        controller.configure(me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, duel: duel)
        BumpSoccerWindowDoor.present = { CheckBumpSoccerWindowController.shared.show() }
        controller.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.bumpSoccer, byUser: byUser)
        }
        BumpSoccerDuelSlot.isOpen = { [weak duel] in duel?.doorOpen ?? false }
        duel.presentWindow = { CheckBumpSoccerWindowController.shared.show() }
        duel.dismissWindow = { CheckBumpSoccerWindowController.shared.close() }
        duel.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueBumpSoccerInvite(invite)
        }
        duel.onMatchStarted = { [weak duel] _ in
            CheckBumpSoccerWindowController.shared.model.quit()
            duel?.openWindow()
        }
        duel.onAttention = { [weak self] attention in
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            self?.overlayController?.enqueueBumpSoccerAttention(attention)
        }
        overlayController?.onOpenBumpSoccer = { [weak self] _ in
            self?.store.bumpSoccerDuel.openWindow()
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckBumpSoccerWindowController.shared.close()
            self?.overlayController?.clearBumpSoccerBubbles()
        }.start()
        let duelActivity = BumpSoccerActivityHold()
        duel.onHoldingActivityChange = { holding in duelActivity.set(holding) }
    }

    /// 아잉 탱크 1:1(12-18 · #d_n2D4WxXkAbNo) — 축구 1:1 배선과 같은 아홉 고리에서 연습 몫만 뺐다.
    private func wireTankDuel() {
        let controller = CheckTankDuelWindowController.shared
        let duel = store.tankDuel
        controller.configure(me: { [weak self] in
            guard let self else { return ChessPlayerFace.fallback }
            return ChessPlayerFace.me(from: self.store)
        }, duel: duel)
        TankDuelWindowDoor.present = { CheckTankDuelWindowController.shared.show() }
        controller.onClosed = { [weak self] byUser in
            self?.store.duelWindowDidClose(.tankDuel, byUser: byUser)
        }
        TankDuelSlot.isOpen = { [weak duel] in duel?.doorOpen ?? false }
        duel.presentWindow = { CheckTankDuelWindowController.shared.show() }
        duel.dismissWindow = { CheckTankDuelWindowController.shared.close() }
        duel.onInviteArrived = { [weak self] invite in
            self?.overlayController?.enqueueTankDuelInvite(invite)
        }
        duel.onMatchStarted = { [weak duel] _ in
            duel?.openWindow()
        }
        duel.onAttention = { [weak self] attention in
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            self?.overlayController?.enqueueTankDuelAttention(attention)
        }
        overlayController?.onOpenTankDuel = { [weak self] _ in
            self?.store.tankDuel.openWindow()
        }
        ChessAccountWatcher(userID: { [weak self] in self?.store.session?.userID }) { [weak self] in
            CheckTankDuelWindowController.shared.close()
            self?.overlayController?.clearTankDuelBubbles()
        }.start()
        let duelActivity = BumpSoccerActivityHold()
        duel.onHoldingActivityChange = { holding in duelActivity.set(holding) }
    }

    /// 설정 창을 여는 표준 AppKit 액션. `NSApp.sendAction(#selector(...), to: nil, from: nil)` 로
    /// 반응 체인을 타고 닿을 수 있어야, 나중에 메뉴 항목이나 다른 표면이 붙을 때 배선이 하나로 남는다.
    @objc func showSettingsWindow(_ sender: Any?) {
        CheckSettingsWindowController.shared.show()
    }

    /// 앱이 다시 활성화됐다(다른 앱에 있다가 돌아옴 · 게임 창을 클릭). 미니게임 제출 인편이 있으면 **같은 토큰으로**
    /// 한 번 더 보낸다(v0.3.39) — 폰이 "앱이 다시 active 가 될 때 `retryPendingSubmitIfAny()`" 하는 자리와 같다.
    /// 인편이 없으면 no-op 이라 활성화마다 비용이 없고, 같은 토큰이라 두 번 올라가지도 않는다(서버가 `token_used`).
    func applicationDidBecomeActive(_ notification: Notification) {
        #if !CHECK_MAS
        // 물러난 실행(v0.3.53)은 물러남 창을 띄우며 앱이 활성화된다 — 그때 인편을 밀면 서버에 점수가 간다.
        guard !store.retiredForAppStoreEdition else { return }
        // 하나만 실행(v0.3.69): 두 번째 사본은 실행되며 활성화된다. 그 실행이 저장 세션으로 인편을 밀면 남는 실행과 같은 갱신 토큰을
        // 돌려 쓰게 된다(재사용으로 읽히면 둘 다 로그아웃) — 남기로 정해지기 전에는 서버를 치지 않는다.
        guard singleInstance.hasProceeded else { return }
        #endif
        store.retryMiniGamePendingSubmitIfAny()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        #if !CHECK_MAS
        // 하나만 실행(v0.3.69): 종료가 시작되면 다른 사본의 "팝오버를 열어 달라"에 더는 답하지 않는다(그 사본은 내가 끝나는 것을 보고 남는다).
        // 남지 않은 실행(양보·교체를 기다리던 실행)은 세션을 살린 적이 없다 — 곧바로 끝낸다. 평소 종료를 타면 저장 세션으로
        // 남는 실행이 하고 있는 근무를 이 실행이 닫는다.
        singleInstance.beginTerminating()
        if singleInstance.terminatesImmediately { return .terminateNow }
        // 물러난 실행(v0.3.53)은 퇴근 동기화를 하지 않는다 — 실행 시점 물러남은 세션을 살린 적이 없고, 실행 중 물러남은
        // 근무를 이미 마무리한 뒤에 이 표식을 세운다(`retireMidRun`).
        if store.retiredForAppStoreEdition { return .terminateNow }
        #endif
        // 아잉 큐브 판·방 중이면 의도적 이탈(`rummy_leave` — 판은 기권, 방은 나가기)을 **지금** 띄운다(2판 §3 ⑨ · 최대 2초).
        // 근무 마무리(최대 3초)와 나란히 돌아 종료가 늘지 않는다. 아무 판도 없으면 nil.
        let rummyExit = RummyExitPolicy.startQuitLeave(store.rummy)
        // 로그인 안 됨/키 없음/근무중 아님 → 지연할 이유가 없으므로 즉시 종료(아잉 큐브 이탈이 떠 있으면 그것만 기다린다).
        // 흡수 세션(다른 맥이 연 세션)도 즉시 종료다: finishWorkBeforeQuit 이 같은 표식을 보고 즉시 반환하므로
        // 여기서 걸러 내지 않으면 .terminateLater 를 돌려놓고 아무것도 안 하는 헛왕복이 되어 종료만 한 틱 늦는다.
        guard store.isSignedIn, store.startedAt != nil, !store.adoptedRemoteSession else {
            guard let rummyExit else { return .terminateNow }
            Task { @MainActor in
                _ = await rummyExit.value
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        // 근무중이면 종료 동기화를 시작하고, 마무리(최대 3초)될 때까지 종료를 늦춘다.
        // 타임아웃이 걸려도 finishWorkBeforeQuit가 리턴하므로 반드시 종료로 이어진다.
        Task { @MainActor in
            await store.finishWorkBeforeQuit()
            _ = await rummyExit?.value
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    #if !CHECK_MAS
    // MARK: 하나만 실행 (v0.3.69 — 같은 앱이 이미 떠 있다)

    /// 첫 판정(`singleInstance.launchDecision`)을 실행에 옮긴다. 남게 되면 저장 상태를 다시 읽고 `continueLaunching`(시작 처리를
    /// 처음부터 다시)을 부르며, 양보로 끝나면 이 실행을 끝낸다(`applicationShouldTerminate` 가 곧바로 받아들인다 — 마무리할 것이 없다).
    /// 기다리는 동안은 스토어도 대기 표식을 든다 — 덮개를 여닫아도 깨어남 처리가 서버를 치지 않는다.
    private func resolveAnotherInstance(then continueLaunching: @escaping @MainActor () -> Void) {
        let state = singleInstance
        let store = store
        store.awaitingAnotherInstance = true
        Task { @MainActor in
            if await state.resolve(effects: .live()) {
                store.resumeAfterAnotherInstance()
                continueLaunching()
            } else {
                NSApp.terminate(nil)
            }
        }
    }

    /// DMG·임시 자리에서 돌면 옮기기를 묻는다. 테스트 프로세스는 묻지 않는다(모달이 스위트를 멈춘다).
    private func offerMoveToApplicationsIfNeeded() {
        guard !CheckPanelVisibility.isRunningTests else { return }
        let plan = MoveToApplications.currentPlan()
        guard plan != .none else { return }
        let bundleURL = Bundle.main.bundleURL
        Task { @MainActor in
            await MoveToApplications.run(plan: plan, bundleURL: bundleURL, effects: .live)
        }
    }

    /// 나중에 뜬 사본이 보내는 "팝오버를 열어 달라"를 듣는다(대상이 이 pid 일 때만). 메뉴바 앱은 늘 비활성이라 분산 알림이 보류된다 —
    /// 보내는 쪽의 `deliverImmediately: true` 와 받는 쪽의 `.deliverImmediately` 가 짝이다.
    private func listenForAnotherLaunch() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(anotherLaunchAskedToPresent(_:)),
            name: SingleInstanceGuard.presentRequestNotification,
            object: SingleInstanceGuard.notificationObject(for: ProcessInfo.processInfo.processIdentifier),
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func anotherLaunchAskedToPresent(_ notification: Notification) {
        presentForAnotherLaunch()
    }

    /// 같은 사본을 다시 열었다(Finder 더블클릭 · `open`). 예전에는 구현이 없어 **화면에 아무 변화가 없었고** — Dock 아이콘도 창도
    /// 없는 메뉴바 앱이라 — 사용자는 "안 열렸다"고 읽고 다른 사본(DMG 안 · 다운로드 폴더)을 또 열었다. 이제 팝오버를 연다.
    /// 단 남은 지 `SingleInstanceGuard.reopenGraceSeconds` 안이면 열지 않는다 — brew 원클릭 끝의 `open -a` 가 cask 가 이미 띄운 새 판에
    /// 다시 열기로 닿는다(팝오버가 키보드를 가져가므로, 업데이트를 눌러 두고 다른 일을 하던 사람의 입력을 뺏는다).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if singleInstance.acceptsReopen(now: Date()) { presentForAnotherLaunch() }
        return false
    }

    /// 다른 실행(또는 다시 열기)이 이 앱을 찾았다 — 팝오버를 연다. 종료 중이면 답하지 않는다(판정문 B — 곧 사라질 팝오버를 띄우지
    /// 않는다. 나중에 뜬 사본은 내가 끝나는 것을 보고 스스로 남는다). 물러난 실행은 아이콘이 없다(물러남 창이 이미 떠 있다).
    private func presentForAnotherLaunch() {
        guard singleInstance.isServing, !store.retiredForAppStoreEdition else { return }
        WindowTopAnchor.presentMenuPopover()
    }

    // MARK: 물러남 (v0.3.53 — 같은 맥에 설치된 앱스토어 판이 있다)

    /// 실행 시점 물러남(B). 스토어 게이트를 세우고(저장 세션 활성화 · 근무 시작 · AI 기록 읽기·업로드 · 깨어남이 전부 no-op)
    /// 물러남 창 하나만 띄운다. 메뉴바 아이콘은 이미 없다(`retirement.menuBarInserted` 가 첫 렌더부터 거짓).
    private func enterRetiredMode(appStoreEdition: URL) {
        store.retiredForAppStoreEdition = true
        let window = AppStoreRetireWindowController(
            appStoreEdition: appStoreEdition,
            finishedWork: retirement.finishedWorkBeforeRelaunch,
            previousRemovalFailed: AppStoreRetireRemoval.previousBrewUninstallFailed()
        )
        retireWindow = window
        window.present()
    }

    /// 실행 중 감지(C)를 건다 — 판정은 `AppStoreEditionRetirement.midRunDecision`(설치된 앱스토어 판일 때만 · 탈출구 키).
    /// ★ `workspace:` 가 **주 경로**다(실행 중 앱 목록 KVO). 앱스토어 판은 LSUIElement 라 켜짐 통지가 오지 않는다(2026-10-15 실측).
    private func startWatchingForAppStoreEdition() {
        appStoreLaunchWatcher = AppStoreEditionLaunchWatcher(
            center: NSWorkspace.shared.notificationCenter,
            workspace: NSWorkspace.shared,
            decide: { bundleIdentifier, bundleURL in
                AppStoreEditionRetirement.midRunDecision(
                    launchedBundleIdentifier: bundleIdentifier,
                    launchedBundleURL: bundleURL,
                    edition: .current,
                    defaults: .standard
                )
            },
            onAppStoreEditionLaunched: { [weak self] appStoreEdition in
                Task { @MainActor in await self?.retireMidRun(appStoreEdition: appStoreEdition) }
            }
        )
    }

    /// 실행 중 물러남(C): 내가 연 근무면 평소 종료처럼 마무리하고(`applicationShouldTerminate` 와 같은 조건 · 같은 함수),
    /// 스토어 게이트를 세운 뒤, 자기를 **새 인스턴스로** 다시 띄워 물러남 모드로 들어가게 하고 이 인스턴스는 끝난다.
    /// 같은 프로세스에서 루프를 하나씩 멈추는 길은 스토어가 커서 누락 위험이 크다. 재실행이 실패해도 종료는 한다.
    private func retireMidRun(appStoreEdition: URL) async {
        guard retirement.beginMidRunRetirement() else { return }
        // 근무 시작부터 막는다 — 아래 마무리 동기화(최대 3초)를 기다리는 동안 단축키·넛지가 새 근무를 열면 그 세션은 곧 버려진다.
        store.retiringForAppStoreEdition = true
        let finishedWork = AppStoreEditionRetirement.shouldFinishWorkBeforeRetiring(
            isSignedIn: store.isSignedIn,
            startedAt: store.startedAt,
            adoptedRemoteSession: store.adoptedRemoteSession
        )
        if finishedWork { await store.finishWorkBeforeQuit() }
        store.retiredForAppStoreEdition = true
        appStoreLaunchWatcher?.stop()
        await AppStoreRetireEffects.relaunchSelf(
            arguments: AppStoreEditionRetirement.relaunchArguments(finishedWork: finishedWork, appStoreEdition: appStoreEdition)
        )
        NSApp.terminate(nil)
    }
    #endif
}

// MARK: - 캐릭터 ↔ 할 일 보드 배선

/// 캐릭터가 보드 쪽을 볼 때의 방향(순수 함수). -1 왼쪽 / +1 오른쪽.
///
/// 보드는 기본이 캐릭터 **왼쪽**이지만 화면 왼쪽 가장자리에서는 오른쪽으로 뒤집힌다(TodoBoardAnchor).
/// 그래서 방향을 -1 로 못 박으면 그 순간 캐릭터가 정확히 반대쪽을 본다 — 실제로 놓인 자리에서만 뽑는다.
/// 두 중심이 같으면(보드가 캐릭터를 덮도록 클램프된 극단) 오른쪽으로 본다 — 뒤집기가 실패해 왼쪽으로
/// 클램프된 경우는 보드 중심이 캐릭터보다 왼쪽이라 -1 이 나오므로, 이 동률은 사실상 겹침뿐이다.
enum BoardFacing {
    static func direction(boardMidX: CGFloat, characterMidX: CGFloat) -> Int {
        boardMidX < characterMidX ? -1 : 1
    }
}

/// 오버레이(캐릭터)와 할 일 보드를 잇는 **유일한** 배선. AppDelegate 안의 private 메서드로 두었더니
/// 앱을 실제로 띄우지 않고는 한 줄도 검증할 수 없었고, 테스트가 같은 규약을 **다시 써서** 통과시키는
/// 최악(뮤테이션이 하나도 안 죽는 거울 테스트)이 됐다. 그래서 밖으로 꺼냈다 — 테스트는 이 함수를 그대로
/// 부르고, AppDelegate 는 여기에 실제 store/보드를 물리기만 한다.
enum TodoBoardWiring {
    /// 보드 한 벌(목록 · 투명도 설정 · 창). AppDelegate 는 이 묶음 **하나만** 붙들면 된다.
    ///
    /// 낱개로 들지 않는 이유는 정리정돈이 아니라 **투명도 스토어가 둘이 되는 사고를 구조로 막기 위해서**다.
    /// `CheckTodoBoardController` 의 `appearance` 인자에는 기본값이 있다(컨트롤러는 설정의 주인이 아니라
    /// 소비자라서 그렇게 뒀다). 그래서 조립 지점이 여러 곳으로 흩어지면 누군가는 인자를 빠뜨리고, 그 순간
    /// 컨트롤러가 자기 스토어를 하나 더 만든다 — 슬라이더는 움직이는데 블러는 꿈쩍도 않고, 껐다 켜면
    /// 저장된 값과 화면이 어긋난다. 만드는 자리를 `assemble` 한 곳으로 못 박고 결과를 묶어서 넘긴다.
    @MainActor
    struct Board {
        let list: TodoListStore
        let appearance: TodoBoardAppearanceStore
        let board: CheckTodoBoardController
    }

    /// 보드를 조립하고 오버레이에 잇는다. AppDelegate 안 private 메서드로 두면 앱을 띄우지 않고는 한 줄도
    /// 검증할 수 없다 — `connect` 를 밖으로 꺼낸 것과 같은 이유이고, 테스트는 이 함수를 그대로 부른다.
    ///
    /// - Parameters:
    ///   - listFileURL: 할 일 파일(계정별로 갈린다 — 결정은 호출자가 한다).
    ///   - defaults: 투명도가 사는 저장소. 목록과 달리 **계정이 아니라 이 맥에 붙는다**(wireTodoBoard 주석).
    @MainActor
    static func assemble(
        overlay: CheckOverlayController,
        listFileURL: URL,
        defaults: UserDefaults = .standard,
        isTodoEnabled: @escaping () -> Bool,
        visibleFrame: @escaping @MainActor (NSPanel) -> NSRect = TodoBoardWiring.screenVisibleFrame(for:)
    ) -> Board {
        let list = TodoListStore(fileURL: listFileURL)
        let appearance = TodoBoardAppearanceStore(defaults: defaults)
        let board = CheckTodoBoardController(store: list, appearance: appearance)
        connect(overlay: overlay, board: board, isTodoEnabled: isTodoEnabled, visibleFrame: visibleFrame)
        return Board(list: list, appearance: appearance, board: board)
    }

    /// - Parameters:
    ///   - isTodoEnabled: 할 일 기능을 켠 사용자인가(store 를 직접 잡지 않기 위한 주입).
    ///   - visibleFrame: 캐릭터가 놓인 화면의 visibleFrame(클릭으로 보드를 여는 순간에만 쓴다 —
    ///     드래그/재배치 경로는 오버레이가 자기가 쓴 값을 함께 넘겨 준다). 테스트가 실제 모니터 배치에
    ///     의존하지 않도록 주입 지점을 남긴다.
    @MainActor
    static func connect(
        overlay: CheckOverlayController,
        board: CheckTodoBoardController,
        isTodoEnabled: @escaping () -> Bool,
        visibleFrame: @escaping @MainActor (NSPanel) -> NSRect = TodoBoardWiring.screenVisibleFrame(for:)
    ) {
        // 클로저는 오버레이가 소유하므로 overlay/board 를 강하게 잡으면 그대로 순환 참조다(앱 수명 내내
        // 사는 객체라 실사용에선 안 드러나지만, 테스트마다 패널이 살아남는다).
        overlay.onCharacterTapped = { [weak overlay, weak board] in
            guard let overlay, let board, isTodoEnabled() else { return false }
            board.toggle(anchor: overlay.panel.frame, screenVisibleFrame: visibleFrame(overlay.panel))
            faceTheBoard(overlay: overlay, board: board)
            return true
        }
        // 격발은 전체화면 연출이라 보드가 겹칠 수 없고, 방향도 정면이어야 한다(40° 돌아본 채로 화면을 덮으면
        // 캐릭터가 옆을 보고 서 있다). 닫은 뒤 faceTheBoard 를 태우면 '닫혔으니 정면'이 한 곳에서 나온다.
        overlay.onUltraBegan = { [weak overlay, weak board] in
            guard let overlay, let board else { return }
            board.close()
            faceTheBoard(overlay: overlay, board: board)
        }
        overlay.onUltraEnded = { _ in }   // 격발 뒤 자동 복원은 하지 않는다 — 사용자가 다시 열면 된다.
        overlay.onWorkEnded = { [weak overlay, weak board] in
            guard let overlay, let board else { return }
            board.close()
            faceTheBoard(overlay: overlay, board: board)
        }
        overlay.onCharacterFrameChanged = { [weak overlay, weak board] frame, visible in
            guard let overlay, let board else { return }
            board.reposition(anchor: frame, screenVisibleFrame: visible)
            // 보드가 반대편으로 뒤집혔을 수 있다(화면 가장자리로 끌고 가면 왼쪽↔오른쪽이 바뀐다).
            // 캐릭터가 계속 엉뚱한 쪽을 보지 않도록 옮길 때마다 방향을 다시 계산한다.
            faceTheBoard(overlay: overlay, board: board)
        }
        overlay.isBoardOpen = { [weak board] in board?.isBoardOpen ?? false }
        // 할 일 스위치를 끄는 순간 열려 있던 보드를 놓아준다(아래 감시자 주석 참고 — 안 하면 보드가 갇힌다).
        TodoDisableWatcher(overlay: overlay, board: board, isTodoEnabled: isTodoEnabled).start()
    }

    /// 캐릭터가 보드 쪽을 바라보게 한다(드래그 방향 전환 기계를 그대로 재사용). 보드가 닫혀 있으면 정면.
    ///
    /// `hasPanel` 을 함께 보는 이유: `board.panel` 은 **읽는 순간 지연 생성**되므로, 열지도 않은 보드의
    /// 위치를 물어보려다 창을 만들어 버리는 일이 없어야 한다.
    @MainActor
    static func faceTheBoard(overlay: CheckOverlayController, board: CheckTodoBoardController) {
        guard board.isBoardOpen, board.hasPanel else {
            overlay.engine.setDragFacing(0)
            return
        }
        overlay.engine.setDragFacing(
            BoardFacing.direction(boardMidX: board.panel.frame.midX, characterMidX: overlay.panel.frame.midX)
        )
    }

    /// 그 패널이 놓인 화면의 visibleFrame. 캐릭터를 끌어다 둔 화면이 기준이다 —
    /// NSScreen.main 은 키 윈도우가 없는 메뉴바 앱에서 무엇을 돌려줄지 계약이 불분명하다.
    @MainActor
    static func screenVisibleFrame(for panel: NSPanel) -> NSRect {
        let screens = NSScreen.screens
        func overlap(_ screen: NSScreen) -> CGFloat {
            let r = screen.frame.intersection(panel.frame)
            return r.isNull ? 0 : r.width * r.height
        }
        let best = screens.max { overlap($0) < overlap($1) }
        return (best ?? NSScreen.main ?? screens.first)?.visibleFrame ?? .zero
    }
}

/// 할 일 스위치가 **꺼지는 순간**만 지켜보다가, 열려 있던 보드를 닫고 캐릭터를 정면으로 되돌린다.
///
/// **왜 필요한가 — 안 하면 보드가 갇힌다.** 캐릭터 클릭 경로(`onCharacterTapped`)는 맨 앞에
/// `isTodoEnabled()` 가드가 있어서, 보드를 열어 둔 채 팝오버에서 할 일을 끄면 `board.toggle()` 이
/// **아예 안 불린다**. 그 순간부터 보드는 화면에 남고, 캐릭터는 계속 보드 쪽을 보고 서 있고,
/// ⌥+스크롤 로컬 모니터는 앱 전체 스크롤을 계속 들여다보고, 졸기는 `canEnterDrowsy` 의 `!isBoardOpen`
/// 때문에 **영구히 막힌다**. 탈출로는 보드 헤더 ✕ 나 근무 종료뿐이다. 원래 있던 결함이지만 이번 릴리스가
/// 그 스위치를 숨은 전원 메뉴에서 상시 보이는 캡션 행 버튼으로 끌어올려 도달 확률을 크게 높였다.
///
/// **왜 스토어가 아니라 배선에서 보는가**: `WorkTimerStore` 는 설정의 주인일 뿐 보드를 몰라야 한다.
/// `@Observable` 이므로 배선이 값 하나만 뒤에서 추적할 수 있다 — 스토어에 콜백 구멍을 뚫지 않는다.
///
/// **켜는 방향은 아무 일도 하지 않는다.** 보드는 사용자가 캐릭터를 눌러 여는 것이지, 설정을 켰다고
/// 저절로 튀어나오면 안 된다.
@MainActor
final class TodoDisableWatcher {
    private weak var overlay: CheckOverlayController?
    private weak var board: CheckTodoBoardController?
    private let isTodoEnabled: () -> Bool

    init(
        overlay: CheckOverlayController,
        board: CheckTodoBoardController,
        isTodoEnabled: @escaping () -> Bool
    ) {
        self.overlay = overlay
        self.board = board
        self.isTodoEnabled = isTodoEnabled
    }

    /// 감시를 건다. **수명은 호출자가 들지 않아도 된다** — 등록된 onChange 가 자신을 강하게 붙들기
    /// 때문이다. 대신 오버레이나 보드가 사라지면 다시 걸지 않으므로 그 시점에 스스로 풀린다.
    func start() { arm() }

    private func arm() {
        withObservationTracking {
            _ = isTodoEnabled()
        } onChange: { [self] in
            // Observation 의 onChange 는 값이 **바뀌기 직전**(willSet)에 온다 — 여기서 읽으면 옛 값이다.
            // 게다가 스위치를 누른 그 프레임의 SwiftUI 갱신 한가운데라, 창을 내리는 일은 한 틱 미룬다.
            Task { @MainActor in self.applyThenRearm() }
        }
    }

    private func applyThenRearm() {
        // 주인이 사라졌으면 다시 걸지 않는다 — 이 감시자를 붙들던 마지막 참조가 그 자리에서 함께 풀린다.
        guard let overlay, let board else { return }
        if !isTodoEnabled() {
            board.close()
            TodoBoardWiring.faceTheBoard(overlay: overlay, board: board)
        }
        arm()
    }
}

/// 로그인 자동 실행(SMAppService.mainApp)을 **매 실행마다** 되살리는 결정부.
///
/// **왜 매번인가**: 예전 구현은 `check.loginItemRegistered` 플래그를 한 번 찍고 두 번 다시 시도하지 않았다.
/// 그런데 이 앱은 brew cask 로 배포되고 `brew upgrade` 는 `.app` 번들을 통째로 갈아 끼운다(8월에만 8번).
/// 번들이 교체되면 BTM(백그라운드 작업 관리) 레코드가 사라져 상태가 `.notRegistered` 로 떨어지는데,
/// 플래그 때문에 복구가 영원히 일어나지 않았다 — 이 맥에서 실측한 그림이 정확히 그것이다:
/// `backgroundtaskmanagementd` 가 `effectiveItemDisposition: record not found: appURL=/Applications/aing-check.app`
/// 를 돌려주는데 `defaults read kingcheck check.loginItemRegistered` 는 1 이었다. 그래서 플래그를 버린다.
///
/// **그럼 사용자가 끈 건 어떻게 존중하나**: 두 갈래로 나눈다.
/// - 앱 토글로 끈 것 → `userTurnedOffKey` 에 남기고, 그게 true 면 두 번 다시 자동 등록하지 않는다.
/// - 시스템 설정에서 끈 것 → 레코드는 남고 상태가 `.requiresApproval` 이 된다(BTM disposition `[disabled, ...]`).
///   `.notRegistered` 하고만 등록하므로 이 경우도 건드리지 않는다. **잃어버린 것과 일부러 끈 것을 가르는 건
///   이 상태값이다** — 상태를 Bool 로 뭉개면 둘이 같아져 사용자와 싸우게 된다.
///
/// SMAppService 호출은 전부 주입 클로저 뒤에 둔다 — 판단부(`shouldRegister`)는 순수 함수라
/// 실제 시스템 등록을 건드리지 않고 네 상태 전부를 검증할 수 있다.
enum LoginItemRegistrar {
    /// **폐기된** 옛 1회성 플래그 키. 더 이상 **읽지 않는다** — 이 값이 1 로 박힌 기존 사용자 전원이
    /// 다음 실행에서 복구돼야 하는 게 이 변경의 요점이다. 죽은 키가 `defaults read` 에서 거짓말을
    /// 하지 않도록 매 실행 한 번 지운다(멱등).
    static let legacyRegisteredKey = "check.loginItemRegistered"

    /// 사용자가 **앱 토글로** 자동 실행을 끈 적이 있으면 true. 이게 없으면 끈 사용자를 다음 실행에서
    /// 되살려 무한히 싸운다. 켤 때 false 로 되돌려 다시 자동 복구 대상이 된다.
    static let userTurnedOffKey = "check.launchAtLogin.userTurnedOff"

    /// 마지막 자동 등록 판단의 결과(진단용). `try?` 로 실패를 삼키던 자리의 대체물 —
    /// `defaults read kingcheck check.launchAtLogin.lastAutoRegister` 한 줄로 무슨 일이 있었는지 보인다.
    static let lastAutoRegisterKey = "check.launchAtLogin.lastAutoRegister"

    /// 사용자가 **직접 켰다**(맥 앱스토어 판 v0.3.51 — 첫 실행 안내의 체크 또는 설정 스위치). 그 판은 이 값이 참일 때만 자동
    /// 복구(재등록)를 한다: 심사 지침 2.4.5(iii) "동의 없이 로그인 때 자동 실행하지 않는다". Developer ID 판은 이 키를 쓰지도
    /// 읽지도 않는다(그 판의 기본값은 지금처럼 켜짐이다).
    static let userOptedInKey = "check.launchAtLogin.userOptedIn"

    /// 자동 등록 판단의 결말.
    enum Outcome: String, Sendable {
        /// 사용자가 앱 토글로 껐다 — 되살리지 않는다.
        case skippedUserTurnedOff
        /// `.enabled`(정상) / `.requiresApproval`(시스템 설정에서 끔) / `.notFound`(오류) — 손댈 이유가 없다.
        case skippedByStatus
        /// `.notRegistered` 였고 등록에 성공했다.
        case registered
        /// `.notRegistered` 였는데 등록이 실패했다. 플래그가 없으므로 **다음 실행에서 다시 시도된다.**
        case registerFailed
        /// 맥 앱스토어 판: 사용자가 아직 켜지 않았다(기본 꺼짐) — 묻지 않고는 등록하지 않는다(v0.3.51).
        case skippedAwaitingConsent
    }

    /// 현재 로그인 자동 실행 상태(주입 가능 — 테스트/프리뷰가 실제 SMAppService 를 건드리지 않게).
    /// 푸터의 전원 메뉴가 읽는다. "껐는데 다시 켜진다"는 불만의 절반은 자동 실행을 끄는 수단이
    /// 시스템 설정 깊숙이 숨어 있던 것이라, 앱 안에서 켜고 끌 수 있어야 한다.
    @MainActor static var isLaunchAtLoginEnabled: () -> Bool = {
        SMAppService.mainApp.status == .enabled
    }

    /// 로그인 자동 실행을 켜거나 끈다. 성공하면 true. 실패는 조용히 false(다음 열람 때 실상태가 다시 읽힌다).
    @MainActor static var setLaunchAtLoginEnabled: (Bool) -> Bool = { enabled in
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }

    /// **순수 판단부.** 자동 등록을 시도해야 하는가? 오직 "앱 토글로 끈 적 없음 + `.notRegistered`" 뿐이다.
    static func shouldRegister(userTurnedOff: Bool, status: SMAppService.Status) -> Bool {
        guard !userTurnedOff else { return false }
        return status == .notRegistered
    }

    /// 판(v0.3.51)까지 보는 판단부. Developer ID 판은 위 두 인자 판단과 **똑같다**. 맥 앱스토어 판은 그 위에
    /// "사용자가 직접 켰다"(`userOptedIn`)가 하나 더 붙는다 — 켠 적이 없으면 `.notRegistered` 여도 등록하지 않는다.
    static func shouldRegister(
        edition: MacEdition, userTurnedOff: Bool, userOptedIn: Bool, status: SMAppService.Status
    ) -> Bool {
        if edition.asksBeforeLaunchAtLogin, !userOptedIn { return false }
        return shouldRegister(userTurnedOff: userTurnedOff, status: status)
    }

    /// 매 실행 1회 호출. 판단해서 필요하면 등록하고, 결과를 진단 키에 남긴다(성공/실패 모두).
    /// 옛 1회성 플래그는 여기서 정리한다 — 읽지 않는 키가 남아 다음 사람을 헷갈리게 하지 않도록.
    ///
    /// 맥 앱스토어 판(v0.3.51)은 **기본 꺼짐**이다: 사용자가 첫 실행 안내나 설정에서 켠 적이 있을 때만(`userOptedInKey`)
    /// 사라진 등록을 되살린다. `edition` 기본값은 이 바이너리의 판이다(테스트는 두 판을 다 넣어 돌린다).
    @discardableResult
    static func registerIfNeeded(
        defaults: UserDefaults,
        status: () -> SMAppService.Status,
        register: () -> Bool,
        edition: MacEdition = .current
    ) -> Outcome {
        defaults.removeObject(forKey: legacyRegisteredKey)

        let current = status()
        let userTurnedOff = defaults.bool(forKey: userTurnedOffKey)
        let userOptedIn = edition.asksBeforeLaunchAtLogin && defaults.bool(forKey: userOptedInKey)
        let outcome: Outcome
        if !shouldRegister(edition: edition, userTurnedOff: userTurnedOff, userOptedIn: userOptedIn, status: current) {
            if userTurnedOff {
                outcome = .skippedUserTurnedOff
            } else if edition.asksBeforeLaunchAtLogin, !userOptedIn {
                outcome = .skippedAwaitingConsent
            } else {
                outcome = .skippedByStatus
            }
        } else {
            outcome = register() ? .registered : .registerFailed
        }
        defaults.set("\(outcome.rawValue):\(label(for: current))", forKey: lastAutoRegisterKey)
        return outcome
    }

    /// 사용자가 앱 토글을 움직였다. 의도를 **먼저** 남기고(쓰기가 실패해도 "껐다"는 사실은 남아야 한다)
    /// 실제 상태를 적용한 뒤, 토글이 표시할 **실상태**를 돌려준다.
    /// 맥 앱스토어 판은 "직접 켰다/껐다"도 함께 남긴다(`userOptedInKey` — 다음 실행의 자동 복구가 이 값만 본다).
    @MainActor
    @discardableResult
    static func applyUserToggle(_ enabled: Bool, defaults: UserDefaults = .standard, edition: MacEdition = .current) -> Bool {
        defaults.set(!enabled, forKey: userTurnedOffKey)
        if edition.asksBeforeLaunchAtLogin { defaults.set(enabled, forKey: userOptedInKey) }
        guard setLaunchAtLoginEnabled(enabled) else { return isLaunchAtLoginEnabled() }
        return enabled
    }

    /// 진단 문자열용 상태 이름. `SMAppService.Status` 는 `CustomStringConvertible` 이 아니라 숫자로 찍힌다.
    static func label(for status: SMAppService.Status) -> String {
        switch status {
        case .notRegistered: return "notRegistered"
        case .enabled: return "enabled"
        case .requiresApproval: return "requiresApproval"
        case .notFound: return "notFound"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }
}
