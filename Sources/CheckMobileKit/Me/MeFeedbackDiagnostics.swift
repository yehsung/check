import CheckCore
import Foundation

/// 〔1.0.24 · B49 · #d_8TIkINy21S33〕 폰 제보 뒤에 자동으로 붙는 진단 줄 — 맥 제보(`FeedbackDiagnostics`, 맥 타깃)와 **같은 꼴**이다:
/// 빈 줄 + 표식 + '이름표 값' 줄들. 표식이 맥과 한 글자라도 다르면 받은 제보 화면이 사람 글과 기계 줄을 가르지 못한다(시험이 맥 원문과 견준다).
///
/// 싣는 것(폰 제보의 '알림이 안 와요'를 되묻지 않고 가르는 셋): 알림 권한 · 알림 기기(토큰 있음/없음 · 서버 등록 시각) · 초인종(실시간 연결).
/// 앱 판 · 빌드는 따로 실리는 칸(`app_version` "iOS 1.0.24 (41)")에 이미 있어 줄을 겹치지 않는다(맥도 같다).
/// ★ 토큰 값 · 기기 id · 계정 같은 개인 값은 싣지 않는다 — 모든 값이 정해진 낱말과 시각뿐이다.
enum MeFeedbackDiagnostics {
    /// 맥 `FeedbackDiagnostics.marker` 와 같은 글자.
    static let marker = "— 자동 첨부(연결 상태) —"
    static let pushAuthorizationLabel = "알림 권한"
    static let deviceLabel = "알림 기기"
    /// 맥과 같은 이름표(받은 제보 화면에서 두 기기 줄을 같은 말로 읽는다).
    static let realtimeLabel = "초인종"

    /// 진단 한 줄. 값이 비면 nil(이름표만 남은 줄은 붙이지 않는다).
    static func line(label: String, value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return "\(label) \(trimmed)"
    }

    /// 서버 제약(코드포인트)과 화면 카운터(자소 묶음) 중 큰 쪽 — 맥과 같은 까닭(이모지가 섞인 글이 진단 때문에 통째로 거절되지 않게).
    static func measured(_ text: String) -> Int { max(text.count, text.unicodeScalars.count) }

    /// 보낼 본문. **사용자 글이 먼저고 진단은 남는 자리에만** — 모자라면 뒤에서부터 한 줄씩 버리고, 한 줄도 못 들어가면 글만 보낸다.
    static func compose(body: String, lines: [String], limit: Int = FeedbackComposer.maxBodyLength) -> String {
        let text = FeedbackComposer.normalized(body)
        var kept = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let room = limit - measured(text)
        while !kept.isEmpty {
            let attachment = "\n\n" + marker + "\n" + kept.joined(separator: "\n")
            if measured(attachment) <= room { return text + attachment }
            kept.removeLast()
        }
        return text
    }

    /// 내가 보낸 제보를 다시 그릴 때의 사람 글 — 맥 `FeedbackDiagnostics.split` 과 같은 규칙(**마지막** 표식 뒤가 비지 않았을 때만 자른다 ·
    /// 표식이 없으면 통째로 사람 글). 기계가 붙인 줄이 내 글처럼 보이지 않게.
    static func userText(_ body: String) -> String {
        guard let range = body.range(of: "\n\n" + marker + "\n", options: .backwards),
              !body[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return body }
        return String(body[..<range.lowerBound])
    }

    /// 알림 권한 — 허용 · 거부 · 안 물음(그 밖은 iOS 의 다른 허용 꼴 · 아직 못 읽음).
    static func pushAuthorization(_ status: PushAuthorizationStatus?) -> String {
        switch status ?? .unknown {
        case .authorized: return "허용"
        case .denied: return "거부"
        case .notDetermined: return "안 물음"
        case .provisional: return "조용히 허용"
        case .ephemeral: return "임시 허용"
        case .unknown: return "모름"
        }
    }

    /// 초인종 — 맥과 같은 어휘(`RealtimeDiagnostics.label`). 전송자가 없으면 그 사실을 덧붙인다(가장 조용한 결말이라).
    static func realtime(_ state: RealtimeState, transportAvailable: Bool) -> String {
        let label: String
        switch state {
        case .idle(.signedOut): label = "idle(signedOut)"
        case .idle(.suspended): label = "idle(suspended)"
        case .idle(.disabled): label = "idle(disabled)"
        case .connecting(let attempt, _): label = "connecting(\(attempt))"
        case .subscribed: label = "subscribed"
        case .reconnecting(let backoff): label = "reconnecting(\(backoff.attempt))"
        case .failed(_, let reason): label = "failed(\(reason))"
        }
        return transportAvailable ? label : "\(label) · 전송자 없음"
    }

    /// 서버 등록 시각 — 운영자가 읽는 서울 시각 "12-06 03:12".
    static func registeredAt(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        return String(format: "%02d-%02d %02d:%02d", parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }
}
