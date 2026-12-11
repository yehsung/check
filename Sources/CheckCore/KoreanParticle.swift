import Foundation

/// 한국어 조사를 앞말의 끝소리에 맞춰 고른다 — '은/는' · '이/가' · '을/를'.
/// 세 기기 같은 글(공용 코어)이 이름 · 숫자 뒤에 조사를 붙일 때 쓴다("오목은" · "체스는" · "v0.4.7이").
///  - 끝 글자가 한글 음절이면 종성(받침)이 있는지로 고른다.
///  - 끝 글자가 아라비아 숫자면 한국어로 읽은 소리로 고른다 — 0 영 · 1 일 · 3 삼 · 6 육 · 7 칠 · 8 팔은 받침, 2 이 · 4 사 · 5 오 · 9 구는 없음.
///  - 그 밖(로마자 · 기호 · 빈 글)은 받침 없는 쪽으로 본다. 앞뒤 빈칸은 떼고 본다.
package enum KoreanParticle {
    /// 끝소리에 받침이 있는가(위 규칙).
    package static func hasFinalConsonant(_ word: String) -> Bool {
        guard let last = word.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.last else { return false }
        switch last.value {
        case 0xAC00...0xD7A3: return (last.value - 0xAC00) % 28 != 0
        case 0x30...0x39: return "013678".unicodeScalars.contains(last)
        default: return false
        }
    }

    /// 보조사 '은/는' — "오목은" · "체스는".
    package static func topic(_ word: String) -> String { hasFinalConsonant(word) ? "은" : "는" }
    /// 주격 '이/가' — "v0.4.7이" · "v0.4.2가".
    package static func subject(_ word: String) -> String { hasFinalConsonant(word) ? "이" : "가" }
    /// 목적격 '을/를' — "마작을" · "알까기를".
    package static func object(_ word: String) -> String { hasFinalConsonant(word) ? "을" : "를" }
}
