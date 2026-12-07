#if os(iOS)
import SwiftUI
import UIKit

// 〔1.0.24 · 대표 #72E864D8 "채팅창 올라왔을때 손으로 드래그 하거나 위에 채팅창 빈곳 누르면 채팅창 내려가게"〕
// 안드로이드 판 13(a6679032 · `.claude/chat-keyboard-1206/android-keyboard-dismiss.md`)과 같은 규칙 — 1:1 · 그룹 대화방 둘 다.
//  · 끌기: 목록에 `.scrollDismissesKeyboard(.interactively)`(아래로 끄는 손을 따라 키보드가 내려간다).
//  · 빈 곳 짧게 누르기: 글 목록 **뒤**에 누름 칸을 깐다 — 말풍선(글 칸) · 사진 · 얼굴 · 이름 · 단추 · 날짜 줄처럼 앞에 있는 칸이 먼저 받으므로
//    그 위의 누름 · 길게 누르기 · 글자 고르기는 그대로다. 말풍선 옆 여백 · 줄 사이 · 글이 적을 때의 빈 자리(보이는 높이만큼 깐다)만 내린다.
//  · 내리기 = 지금 첫 응답자(입력칸)를 놓기. 쓰던 글은 그대로 남는다. 지난 글 저절로 부르기는 목록 자리만 보므로 겹치지 않는다.
@MainActor
enum ChatKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    /// 대화 목록 내용에 붙인다. `minHeight` = 보이는 높이(글이 적어도 빈 자리 전체가 누름 칸), `alignment` = 짧은 대화가 붙는 쪽(지금 모습 그대로).
    func chatEmptySpaceDismissesKeyboard(minHeight: CGFloat, alignment: Alignment) -> some View {
        frame(maxWidth: .infinity, minHeight: minHeight, alignment: alignment)
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { ChatKeyboard.dismiss() }
                    .accessibilityHidden(true)
            }
    }
}
#endif
