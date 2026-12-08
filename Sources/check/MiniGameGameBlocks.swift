import CheckCore
import SwiftUI

// 〔GGL — 그룹 게임 잠그기〕 미니게임 창의 자물쇠 부품 셋(대표 #d_kYCWMB54nmSW — 언덕을 게임 잠그기와 같은 판, 맥 0.4.6).
// 글은 코어 `GameBlockText`(세 기기 같은 글 — 안드로이드 글자 표)만 쓴다. 지금 쓰는 곳은 언덕 혼자 칸 · 언덕 1:1 문 · 언덕 캔버스 —
// 맥 0.4.6 GGL 이 다른 게임 칸 · 문에 그대로 달아도 된다. 색은 `CheckTheme` 만 써서 어두운 · 밝은 모드가 색만 다르고 구성은 같다.

/// 혼자 하기 칸 타일 모서리의 작은 자물쇠(14pt 동그라미).
struct MiniGameLockBadge: View {
    /// 막힌 칸 · 문 흐림(다른 게임 로비 · 아이폰 · 안드로이드 대결 카드와 같은 0.55).
    static let lockedOpacity: Double = 0.55

    var body: some View {
        Circle()
            .fill(CheckTheme.secondaryText)
            .frame(width: 14, height: 14)
            .overlay(Image(systemName: "lock.fill").font(.system(size: 7.5, weight: .bold)).foregroundStyle(CheckTheme.panel))
            .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// 대결 문 줄 끝의 칩 '잠김'(자물쇠) — '새 창' 표시 자리를 대신한다.
struct MiniGameLockedChip: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill").font(.system(size: 8.5, weight: .bold))
            Text(GameBlockText.lockedBadge).font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(CheckTheme.secondaryText)
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(Capsule().fill(CheckTheme.secondaryText.opacity(0.14)))
        .fixedSize()
    }
}

/// 막힌 혼자 게임을 고르면 판 대신 서는 캔버스 — 자물쇠 + 게임 이름 + 칩 '잠김' + 까닭 한 줄. 판을 세우지 않으므로 시작할 길이 없다.
struct MiniGameBlockedCanvas: View {
    let kind: MiniGameKind
    let reason: String

    var body: some View {
        VStack(spacing: 10) {
            Circle()
                .fill(CheckTheme.secondaryText.opacity(0.14))
                .frame(width: 56, height: 56)
                .overlay(Image(systemName: "lock.fill").font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText))
            HStack(spacing: 6) {
                Text(kind.title).font(.system(size: 15, weight: .bold)).foregroundStyle(CheckTheme.primaryText)
                MiniGameLockedChip()
            }
            Text(reason)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(CheckTheme.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
