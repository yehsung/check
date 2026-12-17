#if DEBUG
import CheckCore
import Foundation

/// 〔1.0.25 · B15〕 데모 캡처 전용(`-AingCheckDemoFeedbackThread on`) — 픽스처(운영 지금 모습: 이어 쓰기 꺼짐 · 옮긴 운영자 줄)를
/// 스위치가 켜진 모습으로 바꾼다: fb02 에 내가 이어 쓴 줄 + 운영자 답 한 줄, 모든 제보 이어 쓰기 열림(fb01 은 다시 열림 안내).
enum MeDemoFeedbackThread {
    static var isOn: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "-AingCheckDemoFeedbackThread"), args.indices.contains(flag + 1) else { return false }
        return args[flag + 1].lowercased() == "on"
    }

    static func adjust(_ book: FeedbackThreadBook) -> FeedbackThreadBook {
        guard isOn else { return book }
        var next = book
        next.followUpOn = true
        for key in next.threads.keys {
            next.threads[key]?.canFollowUp = true
            next.threads[key]?.block = nil
        }
        let fb02 = FeedbackThreadWire.reportKey("d0000000-0000-4000-8000-00000000fb02")
        if var thread = next.threads[fb02] {
            thread.lines += [
                FeedbackLine(id: 9202, from: .reporter, body: "다시 열어 봐도 오늘 아침에 또 비어 있었어요. 앱을 껐다 켜면 돌아와요.",
                             createdAt: Date(timeIntervalSince1970: 1_789_607_400)), // 09-17 01:10Z
                FeedbackLine(id: 9203, from: .admin, body: "확인했어요! 순위를 받는 차례가 꼬이는 경우였어요. 다음 판에서 고쳐요.",
                             createdAt: Date(timeIntervalSince1970: 1_789_615_200)), // 09-17 03:20Z
            ]
            next.threads[fb02] = thread
        }
        return next
    }
}
#endif
