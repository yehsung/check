import AppKit
import SwiftUI
import CheckCore

// 〔윷놀이 · 줄다리기 대기창〕 0.4.7 공용 대기창 부품(DuelLobbyKit · #d_OXH1glyynva3)에 없는 것 한 가지 — 연습 줄의 로봇 아잉 얼굴.
// 폰 연습 카드와 같은 그림(로봇 아잉 초상)이다. 나머지 부품은 모두 공용(`DuelLobby*`).

/// 연습 줄 얼굴 — 로봇 아잉(얼굴 40 · 공용 얼굴 자리 크기).
struct YutTugRobotFace: View {
    var body: some View {
        HillDuelCharacterFace(characterID: "robot", size: DuelLobbyLayout.faceSize, ring: .clear)
    }
}
