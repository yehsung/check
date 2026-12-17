import Foundation

/// 조건이 참이 될 때까지 기다리는 **공용** 대기(T03 · 12-18). 짧은 고정 잠(10~30ms)·작은 상한(~1초)은 바쁜 맥·병렬 전체 스위트에서
/// 이유 없이 빨개지거나(상한이 짧다) 늦게 온 잘못된 요청을 놓친다(고정 잠 뒤의 '없다' 단언). 그래서
///  · 기다림은 **조건**으로 끝낸다 — 조건이 서면 바로 돌아오므로 넉넉한 상한이 통과 시간을 늘리지 않는다.
///  · '안 됐다'로 끝내려면 **두 상한을 다** 넘어야 한다: 벽시계(`timeout`)와 재개 횟수(`minimumPolls`). 병렬 스위트에서는 렌더·탐색
///    시험이 메인 액터와 전역 큐를 수십 초씩 쥔다(오목 실측 · 이 파일을 만든 날 V0317 이 163건 병렬에서 벽시계 10초에 걸려 빨개졌다) —
///    그동안 이 루프는 거의 못 깨어나므로 벽시계만 보면 남이 쥔 시간을 내 실패로 센다. 재개 횟수는 내가 실제로 본 횟수다.
///  · 상한에 닿으면 **조건을 한 번 더 본 값**을 돌려준다(깨어난 첫 순간에 상한이 지나 있어도 그 사이 선 조건을 놓치지 않는다).
/// 돌려준 Bool 을 `#expect` 로 받아 "기다렸는데 안 됐다"를 그 자리에서 말하게 한다.
enum TestWait {
    @MainActor
    @discardableResult
    static func until(
        timeout: Duration = .seconds(30),
        minimumPolls: Int = 2_000,
        poll: Duration = .milliseconds(10),
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var polls = 0
        while !condition() {
            guard clock.now < deadline || polls < minimumPolls else { return condition() }
            try? await Task.sleep(for: poll)
            polls += 1
        }
        return true
    }
}
