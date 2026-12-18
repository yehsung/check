import CheckCore
import Foundation

// MARK: - 1:1 테트리스 · 길건너 · 알까기 판에서 뒤로 가기 → '나가면 져요'를 먼저 묻기 (1.0.27 · 12-18 기능 조사 3번 · 대표 #d_hUCVFoSoK4by)
//
// 지금은 판 중에도 시스템 뒤로(단추 · 화면 가장자리 쓸기) 한 번에 판 화면을 떠나고, 떠나면 테트리스는 판 루프가 멎어 15초 침묵으로 지고
// (서버 D5) · 길건너는 연결이 끊겨 지고 · 알까기는 차례가 넘어가다 세 번이면 진다 — 판돈이 걸린 판이다. 그래서 판이 흐르는 동안에는 시스템 뒤로를
// 숨기고 같은 자리에 ‹ 를 두어(아잉 큐브 방과 같은 꼴 — `GamesRummyRoom`) 누르면 확인을 먼저 띄운다. 확인은 게임 나가기 확인과 같은
// 아래 확인 시트(`AingConfirmSheet` — 마작 나가기와 같은 부품)이고, [나가기](위험)면 게임 탭 첫 화면으로 간다
// (마작 나가기와 같은 길 — 기권이 아니다, 떠난 뒤의 판은 예전 그대로 흐른다). 글은 안드로이드 판 16 과 같다('판을 나갈까요?' ·
// '지금 나가면 이 판은 져요.' · [나가기] · [취소]). 판정 · 글은 iOS 전용 절 밖이라 맥 스위트가 잰다(`V1027DuelLeaveConfirmTests`).

package enum GamesDuelLeaveText {
    /// 안드로이드 판 16 과 같은 글(두 폰 한 벌).
    package static let title = "판을 나갈까요?"
    package static let message = "지금 나가면 이 판은 져요."
    package static let confirm = "나가기"
    package static let cancel = "취소"
    /// ‹ 단추 읽는 이름.
    package static let backLabel = "나가기"
}

/// 언제 묻나 — 사람과 하는 판이 **흐르는 중**에만. 준비 단계(나가면 '판이 열리지 않았어요 · 판돈 돌려받음') · 끝난 판 ·
/// 다른 기기가 두는 판(이 폰이 나가도 아무도 지지 않음)은 묻지 않는다. 루비를 걸지 않은 판도 같다. 세 화면은 사람 판만 그린다(연습은 다른 화면).
package enum GamesDuelLeaveRules {
    /// 테트리스 — 3-2-1 · 판 중이고 이 폰이 두는 판.
    package static func asksTetris(stage: GamesTetrisDuelChrome.Stage, playingElsewhere: Bool) -> Bool {
        (stage == .countdown || stage == .playing) && !playingElsewhere
    }

    /// 길건너 — 3-2-1 · 판 중.
    package static func asksCrossy(phase: CrossyDuelPhase) -> Bool { phase == .countdown || phase == .playing }

    /// 알까기 — 내 판이 끝나지 않았다(숨겨 놓기 · 겨누기 · 굴러감 — 준비 단계가 따로 없다).
    package static func asksAlkkagi(isFinished: Bool) -> Bool { !isFinished }
}

#if os(iOS)
import SwiftUI

/// 판이 흐르는 동안 시스템 뒤로를 숨기고 ‹ → 확인 시트 → [나가기]면 게임 탭 첫 화면. 묻지 않을 때는 아무것도 바꾸지 않는다
/// (갈래로 가르지 않는다 — 판 화면의 신원이 바뀌면 `…ScreenDidDisappear` 가 돌아 판이 접힌다. 값만 바꾼다).
struct GamesDuelLeaveGuard: ViewModifier {
    let asks: Bool
    let router: MobileRouter
    @State private var confirming = false

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(asks)
            .toolbar {
                if asks {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { confirming = true } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel(GamesDuelLeaveText.backLabel)
                    }
                }
            }
            .sheet(isPresented: $confirming) {
                AingConfirmSheet(
                    title: GamesDuelLeaveText.title,
                    message: GamesDuelLeaveText.message,
                    confirmTitle: GamesDuelLeaveText.confirm,
                    cancelTitle: GamesDuelLeaveText.cancel,
                    onConfirm: {
                        confirming = false
                        router.popToRoot(.games)
                    },
                    onCancel: { confirming = false }
                )
            }
            // 확인을 띄운 사이 판이 끝났으면 접는다(끝난 판은 묻지 않는다 — 그대로 뒤로 간다).
            .onChange(of: asks) { _, now in if !now { confirming = false } }
            #if DEBUG
            // 〔1.0.27 · 출시 전 실제 화면〕 캡처 전용(`-AingCheckDemo1027 leave`) — 판이 흐르면 ‹ 를 누른 것처럼 확인 시트를 띄운다.
            .task(id: asks) {
                guard asks, MobileDemoGroups.scene1027() == "leave" else { return }
                try? await Task.sleep(for: .seconds(2))
                confirming = true
            }
            #endif
    }
}
#endif
