#if os(iOS)
import Network
import SwiftUI

/// 〔1.0.25 · B44〕 iOS 망 어댑터 — 기기의 지금 경로 하나를 `NWPathMonitor` 로 본다. `status == .satisfied` 를 이어짐으로
/// (안드로이드는 기본 망 + 인터넷 능력 — 확인(validated)을 기다리지 않는 것과 같은 뜻). 메인 큐에서 받아 같은 칸에 넘긴다.
/// 시작하면 지금 경로를 곧바로 한 번 알린다(첫 보고 — '돌아옴'이 아니다).
@MainActor
final class MobileNetworkMonitor {
    private let monitor = NWPathMonitor()

    init(connectivity: MobileConnectivity) {
        monitor.pathUpdateHandler = { [weak connectivity] path in
            let online = path.status == .satisfied
            MainActor.assumeIsolated {
                connectivity?.networkDidChange(online: online)
            }
        }
        monitor.start(queue: .main)
    }
}

extension MobileAppModel {
    /// 루트 화면이 처음 설 때 한 번(앱 조립 — 시험 프로세스는 부르지 않는다). 데모(스크린샷)에는 걸지 않는다.
    func installNetworkMonitor() {
        guard networkMonitor == nil, !context.isDemo else { return }
        networkMonitor = MobileNetworkMonitor(connectivity: connectivity)
    }
}

/// 탭 화면 위 '연결 끊김' 한 줄(안드로이드 `ConnectionLostLine` 과 같은 모양): 둥근 칸(12) · 채움색 · 구름 끊김 기호(16, label2) + 글자(굵게, label)
/// 가운데 한 줄. 손을 받지 않는다(누를 것이 없다). 보이스오버는 뜰 때 한 번 읽는다. 두 모드 구성 같음(#r_HxsSbcUerv2o).
struct ConnectionLostLine: View {
    var body: some View {
        HStack(spacing: MobileTheme.space2) {
            Image(systemName: "icloud.slash.fill")
                .font(.system(size: 16))
                .foregroundStyle(MobileTheme.label2)
                .accessibilityHidden(true)
            Text(MobileConnectivityText.offline)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MobileTheme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, MobileTheme.space4)
        .padding(.vertical, MobileTheme.space2)
        .frame(maxWidth: .infinity)
        .background(MobileTheme.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.vertical, MobileTheme.space1)
        .frame(maxWidth: .infinity)
        .background(MobileTheme.background)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(MobileConnectivityText.offline)
        .onAppear {
            AccessibilityNotification.Announcement(MobileConnectivityText.offline).post()
        }
    }
}
#endif
