#if os(iOS)
import SwiftUI

/// 〔1.0.25 출시 전 R07〕 구글 로그인 단추의 공식 'G' 로고(네 색). 전엔 보라 글자 'G' 였다 — 구글 로그인 단추 꾸밈 규정은 공식 로고를 쓴다.
/// 모양 = 구글 'Sign in with Google' 자료의 g-logo(48×48 판)를 그대로 옮긴 길 · 색도 공식 네 색 그대로(두 모드 같음 — 로고는 모드를 따르지 않는다).
/// 그림 파일 대신 길로 그린다(크기 자유 · 묶음 자산 없음).
struct MobileGoogleLogo: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let scale = side / 48
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }
            func paint(_ color: Color, _ build: (inout Path, (CGFloat, CGFloat) -> CGPoint) -> Void) {
                var p = Path()
                build(&p, pt)
                context.fill(p, with: .color(color))
            }
            // red #EA4335
            paint(Color(red: 0.9176, green: 0.2627, blue: 0.2078)) { p, pt in
                p.move(to: pt(24, 9.5))
                p.addCurve(to: pt(33.21, 13.1), control1: pt(27.54, 9.5), control2: pt(30.71, 10.72))
                p.addLine(to: pt(40.06, 6.25))
                p.addCurve(to: pt(24, 0), control1: pt(35.9, 2.38), control2: pt(30.47, 0))
                p.addCurve(to: pt(2.56, 13.22), control1: pt(14.62, 0), control2: pt(6.51, 5.38))
                p.addLine(to: pt(10.54, 19.41))
                p.addCurve(to: pt(24, 9.5), control1: pt(12.43, 13.72), control2: pt(17.74, 9.5))
                p.closeSubpath()
            }
            // blue #4285F4
            paint(Color(red: 0.2588, green: 0.5216, blue: 0.9569)) { p, pt in
                p.move(to: pt(46.98, 24.55))
                p.addCurve(to: pt(46.6, 20), control1: pt(46.98, 22.98), control2: pt(46.83, 21.46))
                p.addLine(to: pt(24, 20))
                p.addLine(to: pt(24, 29.02))
                p.addLine(to: pt(36.94, 29.02))
                p.addCurve(to: pt(32.16, 36.2), control1: pt(36.36, 31.98), control2: pt(34.68, 34.5))
                p.addLine(to: pt(39.89, 42.2))
                p.addCurve(to: pt(46.98, 24.55), control1: pt(44.4, 38.02), control2: pt(46.98, 31.84))
                p.closeSubpath()
            }
            // yellow #FBBC05
            paint(Color(red: 0.9843, green: 0.7373, blue: 0.0196)) { p, pt in
                p.move(to: pt(10.53, 28.59))
                p.addCurve(to: pt(9.77, 24), control1: pt(10.05, 27.14), control2: pt(9.77, 25.6))
                p.addCurve(to: pt(10.53, 19.41), control1: pt(9.77, 22.4), control2: pt(10.04, 20.86))
                p.addLine(to: pt(2.55, 13.22))
                p.addCurve(to: pt(0, 24), control1: pt(0.92, 16.46), control2: pt(0, 20.12))
                p.addCurve(to: pt(2.56, 34.78), control1: pt(0, 27.88), control2: pt(0.92, 31.54))
                p.addLine(to: pt(10.53, 28.59))
                p.closeSubpath()
            }
            // green #34A853
            paint(Color(red: 0.2039, green: 0.6588, blue: 0.3255)) { p, pt in
                p.move(to: pt(24, 48))
                p.addCurve(to: pt(39.89, 42.19), control1: pt(30.48, 48), control2: pt(35.93, 45.87))
                p.addLine(to: pt(32.16, 36.19))
                p.addCurve(to: pt(24, 38.49), control1: pt(30.01, 37.64), control2: pt(27.24, 38.49))
                p.addCurve(to: pt(10.53, 28.58), control1: pt(17.74, 38.49), control2: pt(12.43, 34.27))
                p.addLine(to: pt(2.55, 34.77))
                p.addCurve(to: pt(24, 48), control1: pt(6.51, 42.62), control2: pt(14.62, 48))
                p.closeSubpath()
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
