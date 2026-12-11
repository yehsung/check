import CheckCore
import SwiftUI

// 〔GGL — 그룹 게임 잠그기〕 맥 게임 창이 같이 쓰는 값.
// v2(12-11 · 대표 #d_HrSigZXx2cNw)는 혼자 칸 · 1:1 문 · 캔버스를 잠그지 않는다 — v1 의 자물쇠 부품(칸 모서리 자물쇠 · '잠김' 칩 ·
// 잠긴 캔버스)은 없앴다. 남은 것은 로비에서 같은 그룹이라 함께 못 하는 사람 줄의 흐림 하나다.

enum MiniGameLockBadge {
    /// 로비에서 '이 게임 못 함' 줄 흐림(다른 게임 로비 · 아이폰 · 안드로이드 대결 카드와 같은 0.55).
    static let lockedOpacity: Double = 0.55
}
