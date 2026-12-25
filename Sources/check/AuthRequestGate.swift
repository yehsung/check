import Foundation

/// 답을 기다리는 로그인 · 가입 요청 하나.
struct AuthRequestTicket: Equatable {
    let id = UUID()
    let generation: Int
    let startedAt: Date
}

extension WorkTimerStore {
    /// 요청의 자체 한도(30초)보다 조금 길다. 답도 오류도 못 받은 채 이 시간이 지나면 다시 누를 수 있다.
    static let authRequestLimit: TimeInterval = 35

    /// 로그인 · 가입은 한 번에 하나만 나간다(빠르게 두 번 눌러도 하나). 보내도 되면 표를 세우고 true.
    /// 표는 **답이나 오류가 온 순간** 내려가고, 로그아웃으로 세대가 바뀌었거나 한도를 넘긴 표는 막지 않는다.
    /// 화면이 아니라 스토어가 쥐므로 팝오버를 닫았다 다시 열어도 같다.
    func beginAuthRequest(now: Date = Date()) -> Bool {
        if let authRequest, authRequest.generation == sessionGeneration,
           abs(now.timeIntervalSince(authRequest.startedAt)) < Self.authRequestLimit { return false }
        authRequest = AuthRequestTicket(generation: sessionGeneration, startedAt: now)
        return true
    }

    /// 그 요청의 표만 내린다(늦게 온 옛 답이 새 요청의 표를 내리지 않는다).
    func endAuthRequest(_ ticket: AuthRequestTicket?) {
        if let ticket, authRequest == ticket { authRequest = nil }
    }
}
