import SwiftUI
import CheckCore

// 아잉 윷놀이 말판 · 말 · 윷가락 그림(YUT/SPEC.md §4). 직접 그린 도형만 쓴다(남의 화면 · 말 그림을 쓰지 않는다).
// 말판은 한지 빛 정사각 + 먹선, 말은 편 색의 아잉이(동글 몸 · 두 눈 · 볼).

/// 색 — 두 모드는 색만 다르고 구성은 같다(대표 #r_HxsSbcUerv2o · 디자인 확정 #d_GyLV4nDDYMBE 맥 어두운 · 밝은). 창은 시스템 모드를 따른다.
enum YutPalette {
    static let window = TugPalette.window
    static let card = TugPalette.card
    static let label = TugPalette.label
    static let label2 = TugPalette.label2
    static let stroke = TugPalette.stroke
    static let accent = TugPalette.button
    static let accentInk = TugPalette.buttonInk
    static let highlight = TugPalette.highlight
    static let away = TugPalette.dyn(0xC77A1A, 0xFFB84D)
    static let done = TugPalette.dyn(0x2FA97A, 0x6BD6A8)
    static let ink = Color(red: 0.33, green: 0.27, blue: 0.22)

    /// 로비 · 방 줄의 편 색(말판의 말은 `GamesYutPalette` — 나 라벤더 · 상대 주황).
    static func side(_ side: Int) -> Color {
        switch side {
        case 0: Color(red: 0.33, green: 0.58, blue: 0.96)
        case 1: Color(red: 0.98, green: 0.58, blue: 0.27)
        case 2: Color(red: 0.36, green: 0.78, blue: 0.48)
        default: Color(red: 0.70, green: 0.48, blue: 0.93)
        }
    }
}

/// 아잉이 말 하나(편 색 · 업힌 수).
struct YutAingToken: View {
    let side: Int
    var count: Int = 1
    var size: CGFloat = 34
    var glowing = false

    var body: some View {
        ZStack {
            Ellipse()
                .fill(YutPalette.side(side))
                .frame(width: size, height: size * 0.92)
                .overlay(Ellipse().stroke(Color.black.opacity(0.25), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            HStack(spacing: size * 0.2) {
                Capsule().fill(Color.black.opacity(0.78)).frame(width: size * 0.09, height: size * 0.17)
                Capsule().fill(Color.black.opacity(0.78)).frame(width: size * 0.09, height: size * 0.17)
            }
            .offset(y: -size * 0.04)
            HStack(spacing: size * 0.38) {
                Circle().fill(Color.pink.opacity(0.55)).frame(width: size * 0.15)
                Circle().fill(Color.pink.opacity(0.55)).frame(width: size * 0.15)
            }
            .offset(y: size * 0.1)
            if count > 1 {
                Text("×\(count)")
                    .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(Capsule().fill(Color.black.opacity(0.7)))
                    .offset(x: size * 0.42, y: -size * 0.42)
            }
        }
        .overlay(
            Circle()
                .stroke(YutPalette.highlight, lineWidth: glowing ? 3 : 0)
                .frame(width: size + 10, height: size + 10)
        )
        .frame(width: size + 12, height: size + 12)
    }
}

// 말판 · 윷가락은 폰과 같은 한 벌(CheckCore `GamesYutBoardView` — 1.0.26 새 디자인).
