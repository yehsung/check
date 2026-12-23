import CoreGraphics
import Foundation

/// 커서가 **멎은 자리**를 게임에 한 번 더 알려 준다(12-23 클라우드 실조작에서 찾은 고장).
///
/// 게임은 웹뷰가 넘기는 마우스 이동만 보고 아잉이를 움직인다. 커서가 창에 들어오는 순간 앱이 1초쯤 멎자
/// 웹뷰가 들어온 자리만 넘기고 멎은 자리는 안 넘겨, 아잉이가 커서에서 먼 곳에 6초 넘게 서 있었다(마우스를 다시 움직여야 풀린다).
/// 그래서 창이 열려 있는 동안 커서 자리를 0.1초마다 보고, 움직이다 멎으면 그 자리를 한 번만 넣는다. 제대로 왔던 때에는 같은 자리라 바뀌는 것이 없다.
struct SantaBossCursorSettle {
    static let interval: TimeInterval = 0.1

    private var last: CGPoint?
    private var moving = false

    /// 이번에 본 커서 자리 → 지금 알려 줘야 하나(움직이다 멎은 뒤 한 번만 참).
    /// 첫 번은 자리만 외운다 — 가만히 있던 커서 쪽으로 아잉이를 끌지 않는다. 게임 창이 앞이 아니거나 커서가 그 위가 아니면(`onGame` 거짓)
    /// 알릴 것을 남겨 두었다가, 창이 다시 앞에 왔을 때 알린다.
    mutating func sample(_ point: CGPoint, onGame: Bool) -> Bool {
        defer { last = point }
        guard let last else { return false }
        if point != last { moving = true; return false }
        guard moving, onGame else { return false }
        moving = false
        return true
    }

    /// 웹뷰 안 자리(왼쪽 위 원점 · pt)를 게임이 듣는 마우스 이동으로 넣는 글.
    /// 게임의 갈 곳이 비어 있으면(← → A D 로 옮기는 중 — 게임이 스스로 비운다) 넘긴다. 스페이스 · 엔터(던지기)는 갈 곳을 안 비우므로 그대로 넣는다.
    static func script(x: CGFloat, y: CGFloat) -> String {
        let px = String(format: "%.1f", Double(x)), py = String(format: "%.1f", Double(y))
        return "(()=>{if(window.__xg&&__xg.ptr()===null)return 0;const t=document.elementFromPoint(\(px),\(py))||document;"
            + "t.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerType:'mouse',pointerId:1,isPrimary:true,buttons:0,clientX:\(px),clientY:\(py)}));return 0;})()"
    }
}
