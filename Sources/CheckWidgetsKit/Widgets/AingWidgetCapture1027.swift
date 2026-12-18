#if os(iOS) && DEBUG
import CheckMobileShared
import SwiftUI
import WidgetKit

/// 〔1.0.27 · 출시 전 실제 화면 캡처 전용 — DEBUG〕 위젯을 앱 안에서 **진짜 위젯 뷰**로 그린 합성 그림.
/// 잠금 화면(A10)과 홈 화면 위젯이 멈춘 뒤 모습(5번)을 시뮬레이터 캡처로 대표에게 보이려고 둔다(값은 지어낸 것).
/// 앱 껍데기가 이 모듈을 싣는 것은 캡처 때만의 로컬 설정이다(ios/project.yml 은 커밋하지 않는다).
public struct AingWidgetCapture1027: View {
    @Environment(\.colorScheme) private var scheme
    private let scene: String

    public init(scene: String) { self.scene = scene }

    private var dark: Bool { scheme == .dark }
    private var ink: Color { dark ? .white : Color(red: 0.13, green: 0.12, blue: 0.22) }
    private var plate: Color { dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08) }

    public var body: some View {
        let now = Date()
        ZStack {
            wallpaper
            if scene == "widget-stale" { home(now: now) } else { lock(now: now) }
        }
        .ignoresSafeArea()
    }

    /// 잠금 화면: 네모 '내 오늘' · 동그라미 '이번 주 목표' · 동그라미 '지금 근무 중'(+ 날짜 옆 한 줄).
    private func lock(now: Date) -> some View {
        var snapshot = AingWidgetSamples.snapshot(now: now)
        snapshot.generatedAt = now.addingTimeInterval(-60)
        snapshot.groupWording = true
        let entry = AingWidgetEntry(date: now, snapshot: snapshot)
        return VStack(spacing: 0) {
            Image(systemName: "lock.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink).padding(.top, 58)
            HStack(spacing: 6) {
                Text("12월 18일 금요일")
                AingLockMyTodayContent(entry: entry, family: .accessoryInline).foregroundStyle(ink.opacity(0.85))
            }
            .font(.system(size: 18, weight: .semibold)).foregroundStyle(ink).padding(.top, 18)
            Text("9:41").font(.system(size: 104, weight: .bold, design: .rounded)).foregroundStyle(ink).padding(.top, -6)
            HStack(spacing: 10) {
                AingLockMyTodayContent(entry: entry, family: .accessoryRectangular).padding(.horizontal, 2).frame(width: 158, height: 72)
                AingLockMyTodayContent(entry: entry, family: .accessoryCircular).frame(width: 72, height: 72)
                AingLockGroupWorkingCircular(entry: entry).frame(width: 72, height: 72).background(Circle().fill(plate))
            }
            .foregroundStyle(ink).tint(ink).padding(.top, 4)
            Spacer()
            caption("잠금 화면 위젯(앱 안에서 그린 합성 그림)").padding(.bottom, 60)
        }
    }

    /// 홈 화면: 앱을 오래 안 연 뒤(스냅숏 3시간 전) '내 오늘'(작게) · '지금 근무 중'(중간).
    private func home(now: Date) -> some View {
        var snapshot = AingWidgetSamples.snapshot(now: now)
        snapshot.generatedAt = now.addingTimeInterval(-3 * 3600)
        snapshot.groupWording = true
        let entry = AingWidgetEntry(date: now, snapshot: snapshot)
        return VStack(spacing: 22) {
            Spacer().frame(height: 90)
            tile(AingMyTodayContent(entry: entry), size: AingWidgetPreviewCatalog.smallSize)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 19)
            tile(AingWorkingNowContent(entry: entry, family: .systemMedium), size: AingWidgetPreviewCatalog.mediumSize)
            Spacer()
            caption("홈 화면 위젯 · 앱을 3시간 넘게 안 연 뒤(합성 그림)").padding(.bottom, 60)
        }
    }

    private func tile(_ content: some View, size: CGSize) -> some View {
        content
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(16)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(AingWidgetColors.background)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.opacity(0.7))
            .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(plate))
    }

    private var wallpaper: some View {
        let colors: [Color] = dark
            ? [Color(red: 0.07, green: 0.08, blue: 0.16), Color(red: 0.16, green: 0.13, blue: 0.33), Color(red: 0.30, green: 0.20, blue: 0.45)]
            : [Color(red: 0.93, green: 0.91, blue: 1.0), Color(red: 0.84, green: 0.86, blue: 0.99), Color(red: 0.78, green: 0.74, blue: 0.96)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}
#endif
