#if os(iOS)
import SwiftUI

extension View {
    /// 〔새 디자인 · 밝은 모드 — 12-11 시뮬레이터 실측〕 쌓인 화면의 시스템 막대(상태 막대 글자 · 가운데 제목 · 막대 안 글자)를 지금 앱 모드에 맞춘다.
    /// 실행 중에 모드를 바꾸면(설정 화면 · 데모 알림) iOS 26 막대가 옛 모드에 남아 시계 · 제목이 흰 글자로 라벤더 바탕에 묻혔다
    /// (탭 첫 화면은 막대를 숨겨 멀쩡했다). 색만 넘긴다 — 화면 구성은 두 모드가 같다(상시 규칙 #r_HxsSbcUerv2o).
    /// 쌓는 자리(`navigationDestination`)마다 한 번. 게임 판은 걸지 않는다 — 마작처럼 어두운 판을 고정한 화면이 있다(4단계에서 판마다 본다).
    package func pushedBarFollowsAppScheme() -> some View {
        modifier(PushedBarFollowsAppScheme())
    }
}

private struct PushedBarFollowsAppScheme: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.toolbarColorScheme(colorScheme, for: .navigationBar)
    }
}
#endif
