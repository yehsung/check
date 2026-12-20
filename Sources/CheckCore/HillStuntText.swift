// 언덕 묘기 코스(12-18) 글 — 맥 · 아이폰이 같이 쓴다(안드로이드 `HillStuntText.kt` 와 같은 글).

package enum HillStuntText {
    /// 끝 연출(over) 동안 차 위에 뜨는 말. 고전 코스는 까닭이 없어 맥 0.4.6 글 그대로("앗!" · 커피 · 코스 끝).
    package static func endBubble(_ game: HillGame) -> String? {
        guard case .over = game.phase else { return nil }
        switch game.endReason {
        case .crashed: return game.crashCause == .loop ? "고리에서 떨어졌어요" : "앗!"
        case .pit:
            switch game.crashCause {
            case .gap: return "으악, 떨어졌어요"
            case .loop: return "고리에서 떨어졌어요"
            case .short: return "못 넘었어요"
            default: return "풍덩!"
            }
        case .outOfCoffee: return "커피가 떨어졌어요"
        case .courseEnd: return "코스 끝까지 왔어요!"
        case .goal, .timeUp, .quit, nil: return nil
        }
    }

    /// 크게 외치는 말인가(짧은 감탄 — "앗!" · "풍덩!").
    package static func isShout(_ game: HillGame) -> Bool {
        guard let line = endBubble(game) else { return false }
        return line == "앗!" || line == "풍덩!"
    }

    /// 시작 카드 둘째 줄(묘기 코스 — 시험판 그대로). 고전 코스면 nil(앱의 원래 설명 줄).
    package static func startLine(_ course: HillGame.Course) -> String? {
        course == .stunt ? "공중에서 한 바퀴 돌면 커피 +20%" : nil
    }

    /// 판 위에 잠깐 뜨는 말(1.2초). 한 바퀴 · 느려서 튕김.
    package static func pop(_ kind: HillGame.Event.Kind) -> String? {
        switch kind {
        case .flip(let turns): return (turns >= 2 ? "두 바퀴!" : "한 바퀴!") + " 커피 +\(20 * turns)%"
        case .loopSlow: return "더 빨리!"
        default: return nil
        }
    }
}
