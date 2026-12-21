#if os(iOS)
import CheckCore
import SwiftUI

/// 〔1.0.27 · 16번 · 대표 #d_T8pL8z38PPG8〕 판 결과 뒤 오늘 순위에서 앞질렀을 때만: 한 줄 + 작은 [자랑하기](→ 보냈어요 · 실패면 다시 보내기).
/// 판 결과는 캔버스가 그려 단추를 못 얹는다 — 미니게임 화면 머리의 '최고 기록 · 오늘 순위' 줄 바로 아래에 둔다.
/// 보내는 중 · 보낸 뒤에는 단추가 꺼지고, 새 판이 돌면 화면이 줄을 안 그린다(`GamesMiniGameHub.bragLine(for:)`).
/// 미니게임 화면 파일과 따로 둔다 — 그 파일은 테트리스 홀드 단추 때문에 `.disabled(` 를 쓰지 않는 계약이 있다(조각마다 깜빡임).
struct GamesMiniGameBragRow: View {
    let brag: MiniGameBrag
    let send: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(brag.line)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                AingButton(brag.buttonTitle, kind: .tinted, size: .sm, isBusy: brag.phase == .sending) {
                    send()
                }
                .disabled(!brag.canSend)
            }
            if let failure = brag.failureNotice {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
#endif
