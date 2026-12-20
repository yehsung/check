#if canImport(CryptoKit)
import CryptoKit
#else
// 리눅스 스캐너(aing-scan): CryptoKit 과 같은 API 의 swift-crypto.
import Crypto
#endif
import Foundation
#if os(macOS)
import AppKit
#endif
// AING_SCAN: 원격 기계 스캐너(aing-scan)가 이 파일을 함께 컴파일할 때 정의된다 — 아래 스토어(화면·앱 종료 훅)는 빠진다.
#if !AING_SCAN
import Observation
import OSLog
import SwiftUI
#endif

// MARK: - 집계 모델 (월 단위)

/// KST 달력 '한 달' 치 AI CLI 토큰 사용량. 롤링 30일 창이 아니라 **현재 KST 월**(1일 0시부터)의 누적이며,
/// 달이 바뀌면(예: 8월 1일) 0부터 다시 쌓인다. 두 트랙이 공유하는 계약 타입이라 필드 이름·시그니처는 고정이다.
///
/// 프라이버시: 여기 담기는 값은 usage 숫자와 귀속 월(month)뿐이다. 대화 본문·프롬프트·파일 경로 등 내용 필드는
/// 스캔 단계에서 읽지도 보관하지도 않는다(아래 TokenUsageIncrementalScanner 주석 참고).
package struct TokenUsageMonthly: Codable, Equatable, Sendable {
    /// 이 집계가 귀속된 KST 달력 월 'YYYY-MM'. 복원 시 이 값이 현재 월과 다르면 표시하지 않고 재스캔한다(월 리셋).
    package var month: String
    package var claudeInput: Int = 0
    package var claudeOutput: Int = 0
    package var claudeCacheRead: Int = 0
    package var claudeCacheCreation: Int = 0
    /// Codex 입력 델타 합(**캐시 포함** — rollout 의 `input_tokens` 가 캐시 히트를 포함한 값이다).
    package var codexInput: Int = 0
    /// Codex 출력 델타 합. v0.2.40 까지는 입력+출력을 합쳐 codexInput 에 몰아넣고 이 필드는 항상 0 이었다(v0.2.41 에 분리, issue #2).
    package var codexOutput: Int = 0
    /// Codex 캐시 히트 델타 합(`cached_input_tokens`). **codexInput 의 부분집합**이라 `total` 에는 더하지 않는다 —
    /// 더하면 캐시분이 두 번 계상된다(Claude 의 cache_read 는 input_tokens 와 배타라 더하지만, Codex 는 포함 관계다).
    /// 툴팁·서버 컬럼(codex_cache_read)에 "얼마나 캐시로 처리됐나"를 보여 주기 위한 값(issue #2).
    package var codexCacheRead: Int = 0

    // ── 안티그래비티(Antigravity CLI, `agy`) — v0.3.12 ─────────────────────────────────────
    //
    // 네 값을 쪼개 드는 이유: 서버 컬럼이 넷이고(antigravity_input/output/thinking/cache_read, 20260911120000),
    // 합은 언제든 더해 만들 수 있지만 쪼갠 값은 되살릴 수 없다. 출처는 대화 하나당 sqlite 파일 하나
    // (`~/.gemini/antigravity-cli/conversations/*.db`)의 gen_metadata 블롭이고, 파싱은 CheckAntigravityUsage.swift 가 한다.
    //
    // ★ 캐시읽기가 합에 **들어간다**(antigravityTotal) — Codex 의 codexCacheRead 와 정반대 규약이라 헷갈리기 쉽다.
    //   Codex 의 input_tokens 는 캐시 히트를 **포함**하므로 따로 더하면 이중 계상이지만, agy 의 두 값은 서로 겹치지
    //   않는다(2026-09-11 실측: input 5282 · cache_read 8128 — 캐시가 입력보다 커서 부분집합일 수 없다).
    //   agy 자신의 total_tokens 는 5283(= 입력+출력)이라 캐시를 빼지만, 우리 합은 **넣는다** — 서버 순위판 산식이
    //   claude_total 과 같은 규약으로 네 컬럼을 다 더하기 때문이다(20260911120000). 둘이 갈리면 캡션 합 ≠ 총합이 된다.
    package var antigravityInput: Int = 0
    package var antigravityOutput: Int = 0
    package var antigravityThinking: Int = 0
    package var antigravityCacheRead: Int = 0

    /// 오늘(KST 자정 이후) 늘어난 토큰량 = "오늘 +N" 표시의 원천. 각 앱이 자기 로컬 로그에서 계산해 서버 행에 함께 올린다.
    /// v0.2.41 부터 두 일별 맵(claudeDaily/codexDaily)의 **오늘 키 값의 합으로 파생**된다 — 값은 예전과 같다:
    /// Claude 는 엔트리 ts14 의 KST 날짜 == 오늘인 것의 (입력+출력+캐시읽기+캐시생성) 합, Codex 는 token_count 이벤트마다
    /// 그 이벤트 timestamp(→KST)가 오늘인 delta(=Σ max(0, 현재누적 − 직전누적), 입력+출력)의 합. total 의 부분집합.
    package var todayTotal: Int = 0
    /// todayTotal 이 귀속된 KST 날짜 'YYYY-MM-DD'. 표시 측이 현재 KST 날짜와 다르면(어제 이후 안 연 스냅샷) 오늘분을 0 으로 본다.
    package var todayDate: String = ""
    /// KST 'YYYY-MM-DD' → 그 날 Claude 4필드 합(**12주 잔디 창 안의 날짜** — v0.2.43 부터 현재 월이 아니라 windowStart 이후 전부).
    /// 일별 추이(잔디)의 원천이며 todayTotal 의 Claude 몫이다. 월 합계(claudeInput 등)는 여전히 현재 월만이다.
    package var claudeDaily: [String: Int] = [:]
    /// KST 'YYYY-MM-DD' → 그 날 Codex 입력+출력 델타 합(현재 월 안의 날짜만). todayTotal 의 Codex 몫.
    package var codexDaily: [String: Int] = [:]
    /// **UTC** 'YYYY-MM-DD' → 그 UTC 하루(= KST 오전 9시 ~ 다음날 오전 9시)의 Codex 입력+출력 델타 합(v0.2.43, 계정 우선 산식 검토 P1).
    /// 계정 버킷(`account/usage/read`)이 UTC 날짜 키라, 산식의 꼬리(`day > lastDay`)와 마지막 날 차분은 **이 맵**과 견줘야 한다 —
    /// KST 맵(codexDaily)을 같은 문자열 키로 견주면 KST 0~9시 몫이 전날 UTC 버킷과 겹쳐 항상 더해진다(운영자 5월: UTC 정렬
    /// 오차 0.1M vs KST 키 28.6M(37%); 조영서 +41% 실례). 키 범위는 현재 월이 아니라 **UTC 일 ≥ KST 월 시작 − 1일**
    /// (`TokenUsageIncrementalScanner.utcRetainFromKey`) — 전월 마지막 UTC 일은 이번 달 첫 9시간을 담고 있어 월초에 버리면
    /// 마지막 날 차분이 0 으로 떨어진다. 같은 이벤트가 두 맵에 **한 번씩** 들어가므로 두 맵의 합은 같다(KST 월 밖 키 제외).
    /// 표시(사용자 결정 2026-09-06)는 "9시 경계 하루": 반영된 날은 계정 버킷 그대로, 날짜 라벨은 이 키를 KST 날짜로 그대로 읽는다.
    package var codexDailyUTC: [String: Int] = [:]
    /// KST 'YYYY-MM-DD' → 그 날 안티그래비티 기여(현재 월 안의 날짜만, v0.3.12). 일별 표의 `antigravity_total` 로 올라간다.
    ///
    /// ★ **월 합계(antigravityTotal)와 같은 정의다**: 네 값 전부(입력+출력+생각+**캐시읽기**).
    ///   그래서 같은 달 안이면 `antigravityDaily.values.reduce(0,+) == antigravityTotal` 이 **항등식**이고,
    ///   잔디(일별)와 순위판(월)이 같은 숫자를 말한다. v0.3.12 초안은 파서의 `dayContrib` 가 세 값만 쌓아
    ///   38% 작았다(실측 26,422 vs 42,676) — 잔디를 붙이는 날 그 차이가 그대로 화면에 나왔을 것이다.
    ///   한쪽만 되돌리지 마라: V0312 테스트가 이 항등식을 스캐너 쪽과 스토어 쪽 양쪽에서 못 박는다.
    package var antigravityDaily: [String: Int] = [:]
    /// 일별 맵의 창 시작 'YYYY-MM-DD'(v0.2.43). Claude 일별 맵은 현재 월이 아니라 **12주 잔디 창**([이번 주 월요일 − 12주, 오늘])을
    /// 담고, 그 창의 첫 날이 이 값이다. 일별 업로드(TokenUsageDailyUpload.values)가 "창 안의 날만 보낸다"는 필터의 기준으로 쓴다 —
    /// 창 앞 이틀(straddle 보관분)은 부분값이라 서버의 온전한 값을 덮으면 안 된다. 옛 스냅샷엔 없으므로 빈 문자열이면
    /// `windowStartDay` 가 월 1일로 대신한다(옛 동작과 같다). Codex 일별 맵은 여전히 현재 월뿐이다(7일 지난 rollout 은 `.zst` 라
    /// 못 읽고 계정 버킷이 70일을 채운다 — CodexFileProgress 의 월 상태 모델을 바꾸지 않는다).
    package var windowStart: String = ""
    /// **이 기기의 Claude 로그가 온전한 첫 날** 'YYYY-MM-DD'(v0.2.43) = 스캔에서 본 가장 오래된 Claude transcript 의 mtime(KST 일자) 다음 날
    /// — 단 그 파일이 **정리 기간(29일) 보다 오래됐을 때만**. Claude Code 는 transcript 를 mtime 기준 30일(기본) 지나면 지우므로, 그보다
    /// 앞선 날의 로컬 일별 값은 **부분값**일 수 있다 — 어떤 날 D 의 엔트리를 담은 파일은 mtime ≥ D 이므로, 남아 있는 가장 오래된
    /// 파일의 날짜 이후는 전부 남아 있다(온전), 그 앞은 지워졌을 수 있다(부분). 가장 오래된 파일이 29일 안이면 정리가 닿은 파일이
    /// 없으니 하한도 없다(빈 문자열) — 조건 없이 +1일을 세우면 첫 설치일의 오늘이 영구 누락된다(코드 리뷰 P1).
    /// 일별 업로드는 이 날 앞의 Claude 값을 보내지 않는다(캐시 재구성·재설치 뒤 옛 완전값을 부분값으로 덮지 않게 —
    /// TokenUsageDailyUpload.values). 빈 문자열 = 제한 없음. 잔디 표시는 이 값과 무관하다(서버 행과 날짜별 max 라 부분값이 화면을 깎지 못한다).
    package var claudeCompleteFrom: String = ""

    /// **업로드값** `total` = 클로드 4필드 + Codex 2필드의 단순 합. **codexCacheRead 는 넣지 않는다**(codexInput 의 부분집합).
    ///
    /// ★ 안티그래비티도 **넣지 마라**(v0.3.12, 서버 컬럼 주석 20260911120000). 이 값은 옛 표(token_usage_monthly.total)와
    ///   '같은 단위끼리' 견주는 자리이고(legacy_live·prefer_device) `token_scan_health` 의 '집계 0' 판정 근거다 —
    ///   안티그래비티를 섞으면 그 비교가 조용히 어긋난다(옛 표엔 그 컬럼이 영원히 없다). 순위판 총합은 서버가
    ///   antigravity_* 네 컬럼에서 직접 더한다.
    /// 화면에 굵게 뜨는 표시 총합은 `displayTotal(account:)` 이 따로 만든다(세 종류).
    package var total: Int {
        claudeInput + claudeOutput + claudeCacheRead + claudeCacheCreation + codexInput + codexOutput
    }

    /// Claude 소계(입력+출력+캐시읽기+캐시생성) — 툴팁 표기용.
    package var claudeTotal: Int { claudeInput + claudeOutput + claudeCacheRead + claudeCacheCreation }
    /// Codex 소계(입력+출력) — 툴팁 표기용. 의미 불변: 캐시는 입력에 이미 들어 있다.
    package var codexTotal: Int { codexInput + codexOutput }
    /// 안티그래비티 소계 = **네 값 전부**(입력+출력+생각+캐시읽기). 서버 순위판이 antigravity_* 네 컬럼을 그대로 더하는
    /// 것과 **같은 정의**다(20260911120000) — 여기서 캐시읽기를 빼면 화면의 굵은 총합이 순위판의 내 숫자와 어긋난다.
    /// 파서 쪽(`AntigravityGenRow.total`·`AntigravityUsageTotals.total`·`AntigravityFileProgress.monthTotal`)도
    /// **같은 네 값 합**이다(v0.3.12 에 통일). 정의가 한 벌이라 `antigravityDaily` 의 합이 이 값과 같다 —
    /// 한쪽만 고치면 V0312 테스트가 빨개진다. (agy 자신의 stdout `total_tokens` 만 캐시읽기를 뺀 다른 수다.)
    package var antigravityTotal: Int { antigravityInput + antigravityOutput + antigravityThinking + antigravityCacheRead }

    /// 일별 맵 창의 첫 날. windowStart 가 비어 있으면(옛 스냅샷·손으로 만든 값) 월 1일 — 그러면 일별 업로드 필터가 옛 월 접두어 규칙과 같아진다.
    package var windowStartDay: String { windowStart.isEmpty ? month + "-01" : windowStart }

    /// 계정 버킷과 같은 축(UTC 날짜)의 로컬 Codex 일별 맵 — 산식 호출측(내 박스 `TokenUsageDisplay`·잔디 `TokenDailyMerge`)이 쓴다.
    /// UTC 맵이 비어 있으면 KST 맵으로 후퇴한다: 이 빌드 이전에 저장된 스냅샷(UTC 맵 없음)을 첫 스캔 전에 복원한 순간뿐이고,
    /// 첫 스캔(캐시 v2/v5 전체 재파싱)이 끝나면 두 맵이 함께 채워진다. Codex 를 안 쓰면 둘 다 비어 있어 어느 쪽이든 같다.
    package var codexDailyOnAccountAxis: [String: Int] { codexDailyUTC.isEmpty ? codexDaily : codexDailyUTC }

    /// 라벨 "N월 …"에 쓰는 월 숫자. 'YYYY-MM' 의 뒤 두 자리를 정수로(선행 0 제거). 파싱 실패 시 0.
    package var monthNumber: Int { Int(month.split(separator: "-").last ?? "") ?? 0 }

    /// 하루의 뜻을 밝히는 한 줄 — **잔디 헤더 `.help` 전용**(v0.2.45). Codex 잔디 칸은 계정 버킷과 같은 UTC 하루(= KST 오전 9시 ~
    /// 다음날 오전 9시)를 KST 날짜 라벨로 읽으므로 새벽 사용이 전날 칸에 들어간다 — 그것만 짧게 알린다. 내 박스·순위판 툴팁에는
    /// 붙이지 않는다(v0.2.43 에 세 곳에 붙였더니 "유저에게 너무 과하다"는 지적 — 2026-09-06). 자정 분할(로컬 시간 분포로 나누기)은
    /// 하지 않는다 — 로컬이 검증되기 전엔 로컬의 시간 분포를 근거로 쓰지 않는다.
    package static let tokenDayAxisNote = "Codex 는 오전 9시 기준 하루예요"

    /// .help 툴팁(계정 스냅샷 없이). 형식은 `detailTooltip(account:)` 과 같다.
    package var detailTooltip: String { detailTooltip(account: nil) }

    /// 내 박스 툴팁: **굵은 총합을 이루는 값들의 정확한 숫자만** — `Claude 4,280,667,571 · Codex 145,691,467 · 안티그래비티 42,676`.
    /// 0 인 쪽은 뺀다.
    /// Codex 는 `TokenUsageDisplay.codexEffective`(계정 우선 규칙 — 굵은 총합과 같은 값)다.
    ///
    /// v0.2.45 에 이렇게 줄였다(사용자 지적 "유저들한테 너무 과하게 다 표시한다"). 그 전엔 입력·출력·캐시 내역, 로컬/계정 구분,
    /// "총합은 계정 집계 기준", 포크 복사본 의심, 하루 축 설명까지 한 줄에 실렸는데 전부 **운영자 진단**이지 사용자 정보가 아니다 —
    /// 진단은 서버 `token_scan_health` 에 있다. "오늘 +N" 도 행 자체가 보여 주므로(CheckMenuView 의 "오늘 +N 토큰") 여기 다시 적지 않는다.
    /// 순위판 툴팁(TokenBoardEntry.detailTooltip)과 같은 모양이어야 한다 — 같은 숫자를 두 어휘로 부르지 않기 위해.
    package func detailTooltip(account: CodexAccountUsage?) -> String {
        var parts: [String] = []
        if claudeTotal > 0 {
            parts.append("Claude \(TokenNumberFormatter.grouped(claudeTotal))")
        }
        let codex = TokenUsageDisplay.codexEffective(local: self, account: account)
        if codex > 0 {
            parts.append("Codex \(TokenNumberFormatter.grouped(codex))")
        }
        // v0.3.12 세 번째 종류. **0 이면 줄을 만들지 않는다** — 안티그래비티를 안 쓰는 사람(현재 절대다수)의
        // 툴팁은 이 줄이 붙기 전과 글자 하나 다르지 않다. 이름은 한글로 적는다: 캡션(좁은 폭)은 "AG" 로 줄이지만
        // 툴팁은 폭 제한이 없고, 줄인 표기의 뜻을 풀어 주는 자리가 여기뿐이다.
        if antigravityTotal > 0 {
            parts.append("안티그래비티 \(TokenNumberFormatter.grouped(antigravityTotal))")
        }
        return parts.joined(separator: " · ")
    }

    /// 화면에 **굵게 뜨는 표시 총합**(세 종류 = 클로드 + Codex 유효값 + 안티그래비티).
    ///
    /// 서버 순위판 RPC(20260911120000)의 `total = claude_total + codex_effective + antigravity_total` 과 같은 **모양**이지만,
    /// 공유 Codex 계정에서는 **같은 답이 아니다** — 서버 `codex_effective` 에는 분배(`codex_account_share`)·축소율
    /// (`tail_factor`)·미로그인 기기 몫(`offline_local`)·그룹 버킷 화해가 들어가는데 이 함수엔 그 개념이 없다.
    /// 그래서 팝오버는 서버 행이 있으면 그 `total` 을 그대로 그린다(`TokenRowDisplayRule.resolve`). 이 함수는 서버 행이
    /// 없을 때의 폴백이고, **비공유·단일 맥 사용자에 한해** 두 값이 실측으로 일치한다(2026-09-22: 기기 15대 전원 차 0).
    /// 그 '쌍둥이' 관계를 비공유에서만 못 박는 테스트가 V0312, 공유에서 갈라짐과 수리 후 일치를 못 박는 것이 V0336 이다.
    ///
    /// 왜 `TokenUsageDisplay.effectiveTotal` 자체를 고치지 않았나: 그 타입은 이 단계의 소유 파일이 아니다
    /// (CheckCodexAccountUsage.swift). 그래서 **감싸는 자리**를 여기 두고, 표시 호출측은 전부 이 함수를 부른다.
    /// 그쪽을 언젠가 손대게 되면 이 함수를 지우고 그리로 합쳐라 — 두 벌로 남으면 한쪽만 고치는 날이 온다.
    package func displayTotal(account: CodexAccountUsage?) -> Int {
        TokenUsageDisplay.effectiveTotal(local: self, account: account) + antigravityTotal
    }
}

// TokenUsageMonthly Codable 하위호환: 옛 영속 스냅샷엔 today 필드가 없다 — decodeIfPresent 로 0/"" 폴백해
// 디코드 실패(nil 처리 → 재스캔) 없이 우아하게 복원한다. 키는 옛 스냅샷과 동일한 프로퍼티명(camelCase, 스네이크 변환 없음).
extension TokenUsageMonthly {
    package enum CodingKeys: String, CodingKey {
        case month
        case claudeInput, claudeOutput, claudeCacheRead, claudeCacheCreation
        case codexInput, codexOutput, codexCacheRead
        // v0.3.12. 옛 스냅샷엔 없다 → 아래 init 이 0/빈 맵으로 본다(하위호환 규약: 새 키는 언제나 decodeIfPresent).
        case antigravityInput, antigravityOutput, antigravityThinking, antigravityCacheRead
        case todayTotal, todayDate
        case claudeDaily, codexDaily, codexDailyUTC, antigravityDaily
        case windowStart, claudeCompleteFrom
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        month = try c.decode(String.self, forKey: .month)
        claudeInput = try c.decodeIfPresent(Int.self, forKey: .claudeInput) ?? 0
        claudeOutput = try c.decodeIfPresent(Int.self, forKey: .claudeOutput) ?? 0
        claudeCacheRead = try c.decodeIfPresent(Int.self, forKey: .claudeCacheRead) ?? 0
        claudeCacheCreation = try c.decodeIfPresent(Int.self, forKey: .claudeCacheCreation) ?? 0
        codexInput = try c.decodeIfPresent(Int.self, forKey: .codexInput) ?? 0
        codexOutput = try c.decodeIfPresent(Int.self, forKey: .codexOutput) ?? 0
        // 하위호환 핵심: 옛 스냅샷엔 없는 필드 — 없으면 0/""/빈 맵으로 본다(오늘분 미상 → 표시 0, 일별 미상 → 빈 추이).
        codexCacheRead = try c.decodeIfPresent(Int.self, forKey: .codexCacheRead) ?? 0
        // v0.3.12: 안티그래비티 네 값. 옛 스냅샷엔 없다 → 0. 첫 스캔이 끝나면 제자리에 채워진다(캐시가 비어 있어 전량 파싱).
        antigravityInput = try c.decodeIfPresent(Int.self, forKey: .antigravityInput) ?? 0
        antigravityOutput = try c.decodeIfPresent(Int.self, forKey: .antigravityOutput) ?? 0
        antigravityThinking = try c.decodeIfPresent(Int.self, forKey: .antigravityThinking) ?? 0
        antigravityCacheRead = try c.decodeIfPresent(Int.self, forKey: .antigravityCacheRead) ?? 0
        todayTotal = try c.decodeIfPresent(Int.self, forKey: .todayTotal) ?? 0
        todayDate = try c.decodeIfPresent(String.self, forKey: .todayDate) ?? ""
        claudeDaily = try c.decodeIfPresent([String: Int].self, forKey: .claudeDaily) ?? [:]
        codexDaily = try c.decodeIfPresent([String: Int].self, forKey: .codexDaily) ?? [:]
        // v0.2.43: UTC 축 일별 맵. 옛 스냅샷엔 없다 → 빈 맵(codexDailyOnAccountAxis 가 KST 맵으로 후퇴).
        codexDailyUTC = try c.decodeIfPresent([String: Int].self, forKey: .codexDailyUTC) ?? [:]
        antigravityDaily = try c.decodeIfPresent([String: Int].self, forKey: .antigravityDaily) ?? [:]
        // v0.2.43: 창 시작. 옛 스냅샷엔 없다 → 빈 문자열(windowStartDay 가 월 1일로 해석).
        windowStart = try c.decodeIfPresent(String.self, forKey: .windowStart) ?? ""
        claudeCompleteFrom = try c.decodeIfPresent(String.self, forKey: .claudeCompleteFrom) ?? ""
    }

    package func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(month, forKey: .month)
        try c.encode(claudeInput, forKey: .claudeInput)
        try c.encode(claudeOutput, forKey: .claudeOutput)
        try c.encode(claudeCacheRead, forKey: .claudeCacheRead)
        try c.encode(claudeCacheCreation, forKey: .claudeCacheCreation)
        try c.encode(codexInput, forKey: .codexInput)
        try c.encode(codexOutput, forKey: .codexOutput)
        try c.encode(codexCacheRead, forKey: .codexCacheRead)
        try c.encode(antigravityInput, forKey: .antigravityInput)
        try c.encode(antigravityOutput, forKey: .antigravityOutput)
        try c.encode(antigravityThinking, forKey: .antigravityThinking)
        try c.encode(antigravityCacheRead, forKey: .antigravityCacheRead)
        try c.encode(todayTotal, forKey: .todayTotal)
        try c.encode(todayDate, forKey: .todayDate)
        try c.encode(claudeDaily, forKey: .claudeDaily)
        try c.encode(codexDaily, forKey: .codexDaily)
        try c.encode(codexDailyUTC, forKey: .codexDailyUTC)
        try c.encode(antigravityDaily, forKey: .antigravityDaily)
        try c.encode(windowStart, forKey: .windowStart)
        try c.encode(claudeCompleteFrom, forKey: .claudeCompleteFrom)
    }
}

// MARK: - 숫자 포맷 (순수 함수)

/// 토큰 수를 콤마 천 단위 구분의 **전체 숫자**로 만든다(축약 B/M/K 없음, 1의 자리까지). 예: 4_564_338_243 → "4,564,338,243".
/// 로케일 의존을 피하려 수동으로 3자리마다 콤마를 넣는다(NumberFormatter 의 지역별 구분자 차이 회피 — 결정적).
/// 음수는 방어적으로 0 으로 클램프한다(토큰 수는 음이 될 수 없다).
package enum TokenNumberFormatter {
    package static func grouped(_ value: Int) -> String {
        let digits = String(max(0, value))
        var out = ""
        var count = 0
        // 뒤에서부터 3자리마다 콤마를 끼운다.
        for ch in digits.reversed() {
            if count > 0, count % 3 == 0 { out.append(",") }
            out.append(ch)
            count += 1
        }
        return String(out.reversed())
    }

    /// 좁은 보조 캡션 전용 축약 표기(순위판 이름 밑 "Claude 196.6억 · Codex 254만" 한 줄).
    ///
    /// 왜 축약을 허용하나: 이 저장소는 "축약 B/M/K 없음"을 규칙으로 못 박았다(grouped 주석 참고). 근거는
    /// **헤드라인 숫자의 크기를 왜곡하지 않기 위해서**였다 — 45억을 "4.5B" 로 줄이면 자릿수 감각이 통째로 사라진다.
    /// 그 규칙은 여기서도 유효하다: 헤드라인 총합과 툴팁은 여전히 grouped 로 1의 자리까지 전부 쓴다.
    /// 순위판 행의 이름 밑 캡션에 실제로 남는 폭은 100pt 안팎이다(292pt 행에서 좌측 악센트바+아바타 53pt 와
    /// 우측 숫자 열이 먼저 가져간다 — ImageRenderer 실측). "Claude 19,658,964,272 · Codex 2,543,110"(39자)는
    /// 애초에 들어가지 않는다. 그래서 **이 한 줄에서만** 축약하고,
    /// 정확한 값은 카드 툴팁(.help, grouped)으로 한 번에 볼 수 있게 한다 — 규칙의 근거와 충돌하지 않는 자리다.
    ///
    /// 규약(로케일 비의존 · 수동 조립 · 정수 연산만 — Double 반올림 오차로 경계가 흔들리지 않게):
    /// - 1억 이상: 억 단위. 1000억 미만은 소수 첫째 자리까지(196.6억), 1000억 이상은 소수 없이 천단위 콤마(1,234억).
    ///   소수 첫째 자리가 0 이면 소수를 뗀다(200억 — "200.0억" 금지).
    /// - 1만 이상: 만 단위 정수 반올림 + 천단위 콤마(254만, 1,234만).
    /// - 그 미만: grouped 그대로(8,432). 0 이하는 "0".
    package static func compactKorean(_ value: Int) -> String {
        // 토큰 수는 음수가 될 수 없다 — grouped 와 같은 방어적 클램프.
        guard value > 0 else { return "0" }
        let eok = 100_000_000      // 1억
        let man = 10_000           // 1만
        if value >= eok {
            // 1000억 이상은 소수를 붙일 자리도 의미도 없다(1,234.5억은 폭만 먹는다) — 억 단위 정수 반올림.
            if value >= 1_000 * eok {
                return grouped((value + eok / 2) / eok) + "억"
            }
            // 소수 첫째 자리까지 반올림한다. 10배 후 정수 나눗셈이라 Double 경계 오차가 없다.
            let tenths = (value * 10 + eok / 2) / eok
            let whole = tenths / 10
            let frac = tenths % 10
            // 소수가 0 이면 떼어 "200억"으로 — 0 을 남기면 좁은 캡션에서 두 글자를 헛되이 먹는다.
            return frac == 0 ? grouped(whole) + "억" : grouped(whole) + ".\(frac)억"
        }
        if value >= man {
            let rounded = (value + man / 2) / man
            // 반올림이 1억(=10,000만)에 닿으면 억 표기로 올린다 — 같은 크기를 "10,000만"과 "1억" 두 어휘로 쓰지 않는다.
            return rounded >= man ? "1억" : grouped(rounded) + "만"
        }
        return grouped(value)
    }
}

// MARK: - 증분 캐시 (영속 · 파일 저장)

/// 증분 스캔의 상태를 담는 영속 캐시. Application Support 에 컴팩트 JSON 으로 저장한다(UserDefaults 에 수 MB 금지).
///
/// 세 축:
/// - claudeFileStates: 경로 → (size, mtime, consumedOffset). 파일이 안 변했는지(스킵)·어디까지 읽었는지(이어읽기) 판단.
/// - claudeEntries: dedupe 키(ClaudeEntryKey = "id\0requestId" 의 128비트 해시) → 엔트리. 라인 단위 usage 를 dedupe 해
///   월 필터로 합계를 낸다. append-only 로그라 파일이 커져도 새 바이트만 이어읽어 엔트리를 추가한다.
/// - codexFileStates: 경로 → (offset, size, mtime, 필드별 기준선 prev*, 월 기여 month*, 일별 맵 dayContrib). rollout 은
///   token_count 이벤트마다 그 이벤트 timestamp(→KST)로 delta 를 월/일에 정확히 귀속한다(파일 mtime 월에 세션 누적치를
///   통째 귀속하던 옛 근사 폐기). 경로는 `~/.codex/sessions` 와 `~/.codex/archived_sessions` 두 루트에서 온다(v0.2.41).
///
/// 압축: 엔트리/상태는 이름키 대신 배열 튜플로 인코딩한다(3만 엔트리 ≈ 수 MB → 이름키면 배로 커진다).
///
/// 상주 크기(v0.2.38 계측 후 개편): v0.2.37 은 문자열 키 딕셔너리가 ≈16MB 상주했다 — `[String: ClaudeEntry]` 7.67MB
/// (70,766 엔트리) + 키 문자열 저장소 74,431 개 8.0MB. 그중 73% 가 지난달 엔트리였다(보관 경계가 직전 월 1일).
/// 그래서 (1) 키를 16바이트 인라인 해시로(문자열 힙 객체 0), (2) 보관 경계를 월 시작 − 48h 로 당겨(월 경계 straddle 만 남김)
/// 엔트리 맵을 ≈1/5 로 줄인다. 두 변경 모두 합계 산식(현재 월 필터)은 건드리지 않는다.
///
/// 핫/콜드 분리(디스크): 파일 진행 상태(핫 — 파일이 자랄 때마다 바뀌는 수백 KB)와 엔트리(콜드 — 수 MB)를 별도 파일로
/// 쓴다. 저장은 스토어의 스로틀(≥5분 / 팝오버 닫힘 / 종료)을 타고, 그때도 더러워진 쪽만 다시 쓴다. 레이아웃은
/// TokenUsageCacheStore 참고.
///
/// 하위호환: codexSchemaVersion 으로 codex 상태의 스키마 세대를 표기한다. 이벤트-귀속 재설계로 옛 codexFileStates 는
/// 델타 이력이 없어 재활용 불가 — 로드 시 버전이 현재와 다르면 codexFileStates 만 버리고(Claude 상태는 유지) 전체 재파싱을
/// 1회 유발한다(과거 귀속이 소급 교정된다). 아래 커스텀 Codable 이 이 게이트를 수행한다.
package struct TokenUsageCache: Equatable, Sendable {
    package var claudeFileStates: [String: FileProgress] = [:]
    package var claudeEntries: [ClaudeEntryKey: ClaudeEntry] = [:]
    /// 접힌 날(KST 'YYYY-MM-DD' → 그 날 합 + 키) — 12-18. `claudeFoldAfterDays` 보다 오래된 엔트리가 스캔 끝에 여기로 옮겨진다
    /// (`ClaudeFrozenDay` 주석). 엔트리와 함께 **콜드 파일**에만 산다 — 아래 모놀리식 Codable(핫 파일의 본문)에는 넣지 않는다.
    package var claudeFrozenDays: [String: ClaudeFrozenDay] = [:]
    package var codexFileStates: [String: CodexFileProgress] = [:]
    /// codex 상태 스키마 버전. 로드 시 currentCodexSchemaVersion 과 다르면 codexFileStates 를 폐기해 재파싱을 유발한다.
    package var codexSchemaVersion: Int = TokenUsageCache.currentCodexSchemaVersion
    /// 안티그래비티 대화 db 경로 → 증분 진행 상태(v0.3.12). 모양·규약은 CheckAntigravityUsage.swift 의 AntigravityFileProgress 참고.
    ///
    /// **스키마 버전을 새로 두지 않았고, 레이아웃 버전(TokenUsageCacheStore.currentSchemaVersion)도 올리지 않았다.**
    /// 그럴 필요가 없기 때문이다: 옛 캐시 파일엔 이 키가 아예 없어 decodeIfPresent 가 빈 맵으로 떨어뜨리고,
    /// 빈 맵이면 안티그래비티만 1회 전량 파싱된다(대화 db 수십 개 · 수백 KB — Claude/Codex 와 비교가 안 되게 싸다).
    /// 반대로 레이아웃 버전을 올렸다면 **그 순간 Claude 엔트리 + Codex 상태까지 통째로 버려져 전체 재파싱 1회**가
    /// 유발된다(내 맥 실측 기준 1,892파일/1.2GB). 새 소스 하나를 더하려고 치를 값이 아니다.
    package var antigravityFileStates: [String: AntigravityFileProgress] = [:]

    /// 현재 codex 상태 스키마 버전(이벤트-타임스탬프 귀속).
    ///
    /// 2 → 3: "파일의 첫 관측 누적치는 델타가 아니라 기준선" 규칙 도입(근거는 CodexFileProgress 주석의 프로덕션 실측).
    /// 버전이 오르면 로드 시 옛 codexFileStates 가 폐기되고 codex 전체 재파싱이 1회 일어나는데,
    /// **이미 부풀어 박힌 이번 달 값이 그 재파싱으로 재계산되는 것이 이 변경의 정정 메커니즘이다.**
    /// (버전을 그대로 두면 캐시에 남은 옛 monthContribTotal 이 그대로 살아 있어 산식만 고쳐도 숫자가 안 고쳐진다.)
    /// 옛 mtime-월/dayBaseline 캐시는 이 키가 없어 버전 0 으로 취급된다.
    ///
    /// 3 → 4(v0.2.41): 기준선·월 기여를 입력/출력/캐시 세 필드로 쪼개고(issue #2), 일키+일합 한 쌍을 일별 맵으로 바꿨다
    /// (과제 E 선행). 튜플 인코딩 형태가 달라졌으므로 옛 8원소 튜플은 재활용하지 않고 폐기 → codex 1회 전체 재파싱.
    /// 이 재파싱이 곧 **보관/압축 유실의 소급 정정**이기도 하다 — archived_sessions 를 처음 읽고, 옛 캐시가 버린 기여를 다시 쌓는다.
    ///
    /// 4 → 5(v0.2.43): 포크 복사 구간 규칙(CodexForkRule) + 12번째 원소(forkCopyDeadlineMicros). v4 상태는 포크 복사본을 새 소비로
    /// 센 채 굳어 있고 오프셋이 복사 구간을 지나 있어 재활용할 수 없다 — 통째로 버려 전체 재파싱(= 이미 올라간 달의 소급 정정).
    package static let currentCodexSchemaVersion = 5
}

extension TokenUsageCache {
    /// 이 키를 안다 — 살아 있는 엔트리이거나 접힌 날의 키(12-18). 보관·퇴거를 접기와 무관하게 볼 때 쓴다(시험·진단).
    package func claudeKnows(_ key: ClaudeEntryKey) -> Bool {
        claudeEntries[key] != nil || claudeFrozenDays.containsFrozenKey(key.hi)
    }

    /// 옛 dedupe 문자열("id\0requestId")로.
    package func claudeKnows(_ dedupeString: String) -> Bool {
        claudeKnows(ClaudeEntryKey(dedupeString: dedupeString))
    }

    /// 아는 키 수(살아 있는 엔트리 + 접힌 키).
    package var claudeKnownKeyCount: Int { claudeEntries.count + claudeFrozenDays.frozenKeyCount }
}

/// Claude 엔트리의 dedupe 키. 옛 문자열 키 "message.id\0requestId" 의 **SHA-256 앞 16바이트**를 빅엔디언 UInt64 두 개로
/// 든다 — 정의가 "그 문자열의 해시"라 (id, requestId) 로 만들든 옛 문자열로 만들든 같은 키다.
///
/// 왜 해시인가: 문자열 키는 엔트리마다 힙 객체 하나(≈96B)를 더 들고, 딕셔너리 슬롯도 16B 포인터+길이 대신 그 문자열을
/// 비교한다. 16바이트 인라인 키는 힙 객체 0, 해시/비교가 정수 연산이고, JSON 으로도 32자 16진(옛 키 ≈60자+`\0`)이라
/// 콜드 파일도 준다.
///
/// 충돌: 128비트라 생일 경계가 2^64 개 키다. 한 달 치 10^5 개 키에서 충돌 확률 ≈ n²/2^129 ≈ 10^-29 — 실질 0
/// (SHA-256 절단이라 입력 편향에도 균일하다). 두 요청이 한 엔트리로 합쳐지려면 이 확률을 뚫어야 한다.
package struct ClaudeEntryKey: Hashable, Sendable {
    package let hi: UInt64
    package let lo: UInt64

    /// 두 반쪽에서 그대로(이진 콜드 파일 읽기 — `ClaudeColdFile`).
    package init(hi: UInt64, lo: UInt64) {
        self.hi = hi
        self.lo = lo
    }

    /// 옛 dedupe 문자열("id\0requestId")에서. 캐시의 옛 세대 키를 그대로 해시하면 새 키가 된다(정의 그 자체).
    package init(dedupeString: String) {
        self.init(hashing: Array(dedupeString.utf8))
    }

    /// 프로덕션 ingest 경로. NUL 구분자(둘 다 NUL 을 못 담으므로 ("ab","") 와 ("a","b") 가 다른 키다).
    package init(messageID: String, requestID: String) {
        var bytes = Array(messageID.utf8)
        bytes.append(0)
        bytes.append(contentsOf: requestID.utf8)
        self.init(hashing: bytes)
    }

    private init(hashing bytes: [UInt8]) {
        let digest = SHA256.hash(data: bytes)
        (hi, lo) = digest.withUnsafeBytes { raw in
            (raw.loadUnaligned(fromByteOffset: 0, as: UInt64.self).bigEndian,
             raw.loadUnaligned(fromByteOffset: 8, as: UInt64.self).bigEndian)
        }
    }

    /// 32자 소문자 16진(hi 16자 + lo 16자). 캐시 JSON 의 오브젝트 키가 이 문자열이다.
    package var hex: String {
        var out = [UInt8](repeating: 0, count: 32)
        let digits = Array("0123456789abcdef".utf8)
        var h = hi, l = lo
        for i in stride(from: 15, through: 0, by: -1) {
            out[i] = digits[Int(h & 0xF)]; h >>= 4
            out[16 + i] = digits[Int(l & 0xF)]; l >>= 4
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// 32자 16진에서. 자릿수가 다르거나 16진이 아닌 문자가 있으면 nil(옛 문자열 키는 항상 NUL 을 담으므로 여기서 걸러진다).
    package init?(hex: String) {
        let b = Array(hex.utf8)
        guard b.count == 32 else { return nil }
        var acc: [UInt64] = [0, 0]
        for (i, c) in b.enumerated() {
            let v: UInt64
            switch c {
            case 48...57: v = UInt64(c - 48)
            case 97...102: v = UInt64(c - 87)
            case 65...70: v = UInt64(c - 55)
            default: return nil
            }
            acc[i / 16] = (acc[i / 16] << 4) | v
        }
        hi = acc[0]; lo = acc[1]
    }
}

// 단일값 16진 문자열로 왕복한다. 딕셔너리는 (Swift 의 비-String 키 딕셔너리가 평면 배열로 인코드되는 함정을 피해)
// 아래 헬퍼로 `[String: ClaudeEntry]` 오브젝트로 명시 변환해 쓴다.
extension ClaudeEntryKey: Codable {
    package init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let key = ClaudeEntryKey(hex: s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "ClaudeEntryKey 16진 32자가 아님"))
        }
        self = key
    }
    package func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }
}

extension Dictionary where Key == ClaudeEntryKey, Value == ClaudeEntry {
    /// 옛 dedupe 문자열("id\0requestId")로 조회/대입. 키의 정의가 그 문자열의 해시라 프로덕션 ingest 가 넣은 엔트리에
    /// 그대로 닿는다 — 우회가 아니라 정의를 쓰는 것이다(테스트·진단용, 스캔 경로는 (id, requestId) 이니셜라이저를 쓴다).
    package subscript(_ dedupeString: String) -> ClaudeEntry? {
        get { self[ClaudeEntryKey(dedupeString: dedupeString)] }
        set { self[ClaudeEntryKey(dedupeString: dedupeString)] = newValue }
    }

    /// JSON 오브젝트(16진 키)로. 콜드 파일과 모놀리식 인코딩이 공유한다.
    package var hexKeyed: [String: ClaudeEntry] {
        var out: [String: ClaudeEntry] = [:]
        out.reserveCapacity(count)
        for (k, v) in self { out[k.hex] = v }
        return out
    }

    /// JSON 오브젝트에서. strict 면 16진이 아닌 키 하나라도 있으면 nil(콜드 파일 손상 → 폐기). lenient 면 옛 문자열 키를
    /// 해시해 받아들인다(옛 모놀리식 캐시를 디코드하는 경로 — 스토어는 그 세대를 로드하지 않지만 디코더는 전 세대를 읽는다).
    package static func fromHexKeyed(_ raw: [String: ClaudeEntry], strict: Bool) -> [ClaudeEntryKey: ClaudeEntry]? {
        var out: [ClaudeEntryKey: ClaudeEntry] = [:]
        out.reserveCapacity(raw.count)
        for (s, v) in raw {
            if let k = ClaudeEntryKey(hex: s) {
                out[k] = v
            } else if strict {
                return nil
            } else {
                out[ClaudeEntryKey(dedupeString: s)] = v
            }
        }
        return out
    }
}

// TokenUsageCache 커스텀 Codable(스키마 게이트 + 압축 딕셔너리 왕복). 옛 캐시(codexSchemaVersion 부재/불일치)는
// codexFileStates 를 통째로 버려(Claude 상태는 보존) 다음 스캔에서 codex 를 전체 재파싱하게 만든다. 이렇게 하면 옛 6/8필드
// codex 튜플(숫자열)을 새 8필드(문자열 섞임) 형식으로 억지 디코드하다 던지는 실패(→ 전체 캐시 폐기, Claude 재스캔)를 피한다.
//
// 이 인코딩은 "캐시 전체 한 덩어리"(모놀리식)다. 스토어(TokenUsageCacheStore)는 이걸 핫 파일의 본문으로 쓰되 엔트리를
// 비워 넣고, 엔트리는 콜드 파일에 따로 쓴다. 디코더는 옛 문자열 키 엔트리도(해시해서) 받아들이므로 어느 세대의 모놀리식
// JSON 도 읽히지만, 스토어의 레이아웃 버전 게이트는 v0.2.37 이하 파일을 로드하지 않는다(그쪽 주석 참고).
extension TokenUsageCache: Codable {
    package enum CodingKeys: String, CodingKey {
        case claudeFileStates, claudeEntries, codexFileStates, codexSchemaVersion
        case antigravityFileStates
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        claudeFileStates = try c.decodeIfPresent([String: FileProgress].self, forKey: .claudeFileStates) ?? [:]
        let rawEntries = try c.decodeIfPresent([String: ClaudeEntry].self, forKey: .claudeEntries) ?? [:]
        claudeEntries = Dictionary.fromHexKeyed(rawEntries, strict: false) ?? [:]
        let version = try c.decodeIfPresent(Int.self, forKey: .codexSchemaVersion) ?? 0
        if version == Self.currentCodexSchemaVersion {
            codexFileStates = try c.decodeIfPresent([String: CodexFileProgress].self, forKey: .codexFileStates) ?? [:]
        } else {
            // 스키마 불일치(옛 세대): 델타 이력 없는 codex 상태는 재활용 불가 — 버리고(빈 맵) 전체 재파싱 유발. Claude 는 위에서 이미 유지.
            codexFileStates = [:]
        }
        // 인메모리 버전은 항상 현재로. 다음 저장 시 새 형식·현재 버전으로 기록된다(1회 재파싱 후 정착).
        codexSchemaVersion = Self.currentCodexSchemaVersion
        // v0.3.12: 옛 캐시엔 이 키가 없다 → 빈 맵 = 안티그래비티만 1회 전량 파싱(위 프로퍼티 주석).
        antigravityFileStates = try c.decodeIfPresent([String: AntigravityFileProgress].self, forKey: .antigravityFileStates) ?? [:]
    }

    package func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(claudeFileStates, forKey: .claudeFileStates)
        try c.encode(claudeEntries.hexKeyed, forKey: .claudeEntries)
        try c.encode(codexFileStates, forKey: .codexFileStates)
        try c.encode(codexSchemaVersion, forKey: .codexSchemaVersion)
        try c.encode(antigravityFileStates, forKey: .antigravityFileStates)
    }
}

/// Claude/Codex 공통 파일 진행 상태. consumedOffset 은 "마지막 완결 라인의 끝"(개행 다음 바이트) — 이어읽기 시작점.
package struct FileProgress: Equatable, Sendable {
    package var size: Int
    package var mtimeMicros: Int   // mtime 을 마이크로초 정수로(부동소수 왕복 오차 없이 == 비교하기 위해).
    package var consumedOffset: Int
}

/// Claude 한 라인의 집계값 + 월 판정용 타임스탬프(YYYYMMDDHHMMSS 정수 = 고정폭 UTC 라 사전식==시간순).
package struct ClaudeEntry: Equatable, Sendable {
    /// 월/퇴거 판정용 ts14 = 이 dedupe 키에서 '관측한 최대 ts14'. max-output 이 이긴 레코드의 ts 가 아니라
    /// 관측 최대치를 유지해, 지난달의 옛 큰-output 스냅샷이 이번달(더 최신)의 같은 키를 통째로 탈락시키지 않게 한다.
    package var ts14: Int
    package var input: Int
    package var output: Int
    package var cacheRead: Int
    package var cacheCreation: Int
}

/// 접힌 Claude 하루(KST)치 — 12-18 메모리 줄이기(대표 #d_FKk5lwh5K8Oj "저장 방식과 오래된 기록 접기까지 한 번에").
/// `TokenUsageIncrementalScanner.claudeFoldAfterDays`(7일)보다 오래된 엔트리는 하나하나 들고 있지 않고 그 날의 4필드 합과
/// 키(앞 64비트)만 남긴다. 대표 맥(12-18): 엔트리 603,100개 = 상주 59MB · 콜드 JSON 42MB 였다.
///
/// **왜 접어도 숫자가 같은가.** 엔트리 값이 나중에 바뀌는 길은 같은 키의 레코드가 다시 들어올 때뿐이다(max-output 교체 ·
/// 관측 최대 ts 끌어올림 — `ingest`). 대표 맥 실측(12-18, 최근 90일 446,783키): 같은 키 레코드들의 시각 차는 **전부 하루 안**
/// (1분 안이 99% 넘음)이고, 둘 이상의 파일에 나온 키는 123개뿐이었다. 7일 지난 키가 다시 바뀐 일은 없다.
/// 접힌 키가 다시 들어오면 **무시한다** — 그 레코드는 이미 그 날 합에 들어 있다(키까지 버렸다면 두 번 셌을 자리다).
/// 접힌 기간의 **처음 보는** 키는(앱이 오래 꺼져 있던 동안 쌓인 줄 등) 평소처럼 살아 있는 맵에 들어갔다가 그 스캔 끝에 접힌다
/// — 같은 스캔 안의 스트리밍 스냅샷들(max-output)이 먼저 다 모인 뒤에 접히므로 값이 같다.
///
/// 키는 `ClaudeEntryKey.hi` 64비트만 든다(키당 8바이트). 60만 키에서 우연히 겹칠 확률 ≈ n²/2^65 ≈ 10^-8.
package struct ClaudeFrozenDay: Equatable, Sendable {
    package var input: Int
    package var output: Int
    package var cacheRead: Int
    package var cacheCreation: Int
    /// 그 날 접힌 키의 hi — 오름차순, 중복 없음.
    package var keys: [UInt64]

    package init(input: Int = 0, output: Int = 0, cacheRead: Int = 0, cacheCreation: Int = 0, keys: [UInt64] = []) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheCreation = cacheCreation
        self.keys = keys
    }

    /// 그 날 4필드 합(일별 맵 `claudeDaily` 의 단위와 같다).
    package var total: Int { input + output + cacheRead + cacheCreation }

    /// 이 날에 접힌 키인가(이진 탐색).
    package func contains(_ hi: UInt64) -> Bool {
        var lo = 0
        var hi2 = keys.count
        while lo < hi2 {
            let mid = (lo + hi2) / 2
            if keys[mid] < hi { lo = mid + 1 } else { hi2 = mid }
        }
        return lo < keys.count && keys[lo] == hi
    }

    /// 오름차순·중복 없는 두 배열을 합친다(접기가 같은 날에 다시 접을 때).
    package static func mergeSortedUnique(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
        var out: [UInt64] = []
        out.reserveCapacity(a.count + b.count)
        var i = 0, j = 0
        while i < a.count || j < b.count {
            let next: UInt64
            if j >= b.count || (i < a.count && a[i] <= b[j]) { next = a[i]; i += 1 } else { next = b[j]; j += 1 }
            if out.last != next { out.append(next) }
        }
        return out
    }
}

extension Dictionary where Key == String, Value == ClaudeFrozenDay {
    /// 어느 접힌 날에든 이 키(hi)가 있는가.
    package func containsFrozenKey(_ hi: UInt64) -> Bool {
        for day in values where day.contains(hi) { return true }
        return false
    }

    /// 접힌 키 수(계측·시험용).
    package var frozenKeyCount: Int { values.reduce(0) { $0 + $1.keys.count } }
}

/// 콜드 파일(엔트리 맵 + 접힌 날) 이진 형식 — 12-18 메모리 줄이기. 옛 콜드(`entries.json`, 16진 키 JSON 오브젝트)는
/// 저장마다 엔트리 수만큼의 문자열 키 사전 + JSON 트리를 한꺼번에 만들어, 대표 맥(60만 엔트리)에서 **저장 한 번에 약 450MB**
/// 가 튀고 앱 시작 때 읽기에 380MB·3~4초가 들었다. 이 형식은 고정 폭 레코드를 한 버퍼에 이어 쓰고(같은 60만 건 실측
/// +7.5MB·0.3초), 읽기는 파일을 매핑해 바로 맵을 채운다(58MB·0.1초 — 대부분이 맵 자체).
///
/// 레이아웃(모든 정수 little-endian):
/// - 머리 32바이트: 매직 "AINGTK3\0"(8) · 형식 버전 UInt32(=1) · 예약 UInt32(0) · 엔트리 수 Int64 · 접힌 날 수 Int64
/// - 엔트리 × N (56바이트): key.hi UInt64 · key.lo UInt64 · ts14 · input · output · cacheRead · cacheCreation (Int64 각각)
/// - 접힌 날 × M: 날짜 'YYYY-MM-DD' ASCII 10바이트 + 0 채움 6바이트 · input · output · cacheRead · cacheCreation (Int64) ·
///   키 수 Int64 · 키 hi × 키 수 (UInt64, 오름차순)
/// - 꼬리 매직 "AINGTKEN"(8)
///
/// 엔트리는 키 순, 날은 날짜 순으로 쓴다 — 같은 내용이면 같은 바이트다. 읽을 때 길이·매직·날짜 모양·키 오름차순 중 하나라도
/// 어긋나면 nil(= 캐시 없음 → 전체 재스캔). 캐시는 언제나 다시 만들 수 있는 파생물이라 예외를 던지지 않는다.
/// 리눅스 스캐너(aing-scan)도 같은 파일을 컴파일하므로 Foundation 의 Data·loadUnaligned 만 쓴다.
package enum ClaudeColdFile {
    static let magic: [UInt8] = Array("AINGTK3".utf8) + [0]
    static let endMagic: [UInt8] = Array("AINGTKEN".utf8)
    static let formatVersion: UInt32 = 1
    static let headerSize = 32
    static let entrySize = 56
    static let dayHeaderSize = 16 + 32 + 8

    package static func encode(entries: [ClaudeEntryKey: ClaudeEntry], frozen: [String: ClaudeFrozenDay]) -> Data {
        let keyCount = frozen.frozenKeyCount
        var out = Data()
        out.reserveCapacity(headerSize + entries.count * entrySize + frozen.count * dayHeaderSize + keyCount * 8 + endMagic.count)
        out.append(contentsOf: magic)
        append(&out, formatVersion)
        append(&out, UInt32(0))
        append(&out, Int64(entries.count))
        append(&out, Int64(frozen.count))
        let sortedEntries = entries.sorted { ($0.key.hi, $0.key.lo) < ($1.key.hi, $1.key.lo) }
        for (k, e) in sortedEntries {
            append(&out, k.hi)
            append(&out, k.lo)
            append(&out, Int64(e.ts14))
            append(&out, Int64(e.input))
            append(&out, Int64(e.output))
            append(&out, Int64(e.cacheRead))
            append(&out, Int64(e.cacheCreation))
        }
        for (day, f) in frozen.sorted(by: { $0.key < $1.key }) {
            var label = Array(day.utf8.prefix(10))
            label += [UInt8](repeating: 0, count: 16 - label.count)
            out.append(contentsOf: label)
            append(&out, Int64(f.input))
            append(&out, Int64(f.output))
            append(&out, Int64(f.cacheRead))
            append(&out, Int64(f.cacheCreation))
            append(&out, Int64(f.keys.count))
            for hi in f.keys { append(&out, hi) }
        }
        out.append(contentsOf: endMagic)
        return out
    }

    package static func decode(_ data: Data) -> (entries: [ClaudeEntryKey: ClaudeEntry], frozen: [String: ClaudeFrozenDay])? {
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> (entries: [ClaudeEntryKey: ClaudeEntry], frozen: [String: ClaudeFrozenDay])? in
            let size = raw.count
            guard size >= headerSize + endMagic.count else { return nil }
            guard Array(raw[0..<8]) == magic, Array(raw[(size - 8)..<size]) == endMagic else { return nil }
            guard u32(raw, 8) == formatVersion else { return nil }
            let entryCount = Int(i64(raw, 16))
            let dayCount = Int(i64(raw, 24))
            let body = size - headerSize - endMagic.count
            guard entryCount >= 0, dayCount >= 0, entryCount <= body / entrySize else { return nil }
            var offset = headerSize
            var entries: [ClaudeEntryKey: ClaudeEntry] = [:]
            entries.reserveCapacity(entryCount)
            for _ in 0..<entryCount {
                let key = ClaudeEntryKey(hi: u64(raw, offset), lo: u64(raw, offset + 8))
                entries[key] = ClaudeEntry(
                    ts14: Int(i64(raw, offset + 16)), input: Int(i64(raw, offset + 24)), output: Int(i64(raw, offset + 32)),
                    cacheRead: Int(i64(raw, offset + 40)), cacheCreation: Int(i64(raw, offset + 48))
                )
                offset += entrySize
            }
            guard entries.count == entryCount else { return nil }
            let end = size - endMagic.count
            var frozen: [String: ClaudeFrozenDay] = [:]
            for _ in 0..<dayCount {
                guard offset + dayHeaderSize <= end else { return nil }
                let label = Array(raw[offset..<(offset + 16)])
                guard isDayLabel(label) else { return nil }
                let day = String(decoding: label.prefix(10), as: UTF8.self)
                let keyCount = Int(i64(raw, offset + 48))
                guard keyCount >= 0, keyCount <= (end - offset - dayHeaderSize) / 8 else { return nil }
                var keys: [UInt64] = []
                keys.reserveCapacity(keyCount)
                var k = offset + dayHeaderSize
                for _ in 0..<keyCount {
                    let hi = u64(raw, k)
                    if let last = keys.last, last >= hi { return nil }
                    keys.append(hi)
                    k += 8
                }
                guard frozen[day] == nil else { return nil }
                frozen[day] = ClaudeFrozenDay(
                    input: Int(i64(raw, offset + 16)), output: Int(i64(raw, offset + 24)),
                    cacheRead: Int(i64(raw, offset + 32)), cacheCreation: Int(i64(raw, offset + 40)), keys: keys
                )
                offset = k
            }
            guard offset == end else { return nil }
            return (entries, frozen)
        }
    }

    /// 'YYYY-MM-DD' + 0 채움 6바이트.
    private static func isDayLabel(_ b: [UInt8]) -> Bool {
        guard b.count == 16, b[10...].allSatisfy({ $0 == 0 }), b[4] == 45, b[7] == 45 else { return false }
        return [0, 1, 2, 3, 5, 6, 8, 9].allSatisfy { b[$0] >= 48 && b[$0] <= 57 }
    }

    private static func append<T: FixedWidthInteger>(_ out: inout Data, _ value: T) {
        withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) }
    }

    private static func u32(_ raw: UnsafeRawBufferPointer, _ at: Int) -> UInt32 {
        UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: at, as: UInt32.self))
    }

    private static func u64(_ raw: UnsafeRawBufferPointer, _ at: Int) -> UInt64 {
        UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: at, as: UInt64.self))
    }

    private static func i64(_ raw: UnsafeRawBufferPointer, _ at: Int) -> Int64 {
        Int64(littleEndian: raw.loadUnaligned(fromByteOffset: at, as: Int64.self))
    }
}

/// Codex 파일(세션)의 증분 진행 상태 + 이벤트-타임스탬프 귀속 누적. 파일 mtime 월에 세션 누적치를 통째 귀속하던 옛 근사
/// (지난달 시작 세션을 이번 달 resume 하면 과거 누적 전체가 이번 달로 편입 → +수십억 이상치)를 버리고, token_count
/// 이벤트마다 그 이벤트 timestamp(→KST)로 delta 를 월/일에 정확히 귀속한다.
///
/// **파일의 첫 관측 누적치는 델타가 아니라 기준선이다.** 여기엔 원래 "resume/fork 파일은 카운터가 0에서 새로
/// 시작하므로(이월 없음) 파일 간 중복합산 걱정이 없다"고 적혀 있었다. 그 단언에는 근거가 없었고, v0.2.30 에 넣은
/// 진단 계측이 프로덕션에서 회수한 값으로 **거짓임이 확인됐다**(실사용자 2인, 2026-08 기준):
///
/// | | 앱값(codex_input) | 큰 누적치로 '시작'하는 파일 수 | 그 시작치들의 합 | 파일당 평균 |
/// |---|---|---|---|---|
/// | A | 96,805,065,798 | 54  | 35,924,152,806 (앱값의 37%) | 665,262,089 |
/// | B | 74,487,275,586 | 105 | 44,134,955,126 (앱값의 59%) | 420,332,905 |
///
/// 둘 다 dup_events 0 / drops 0 이었다 — 파일 간 중복 계상도, 카운터 리셋도 아니다. 남는 설명은 하나뿐이다:
/// 파일이 평균 6.6억/4.2억 토큰**에서 시작한다.** 그 파일이 첫 로그 줄을 쓰기도 전에 소비했을 수 있는 양이 아니므로
/// 직전 세션에서 이어받은 카운터이고, 파일마다 기준선을 0 에서 시작하면 그 전액이 이번 달 델타로 통째로 들어간다.
///
/// 그래서 오프셋 0 부터 새로 파싱할 때(신규 파일 / 축소·mtime 역행에 의한 전체 재파싱) 그 파일에서 **처음 만나는
/// 유효 token_count 는 델타를 만들지 않고 기준선만 세운다**(delta 0). 두 번째 이벤트부터 max(0, cum − 기준선).
/// 이어읽기 경로는 캐시의 prevCumulative 가 이미 유효한 기준선이라 동작이 바뀌지 않는다.
///
/// 트레이드오프: **진짜 새 세션의 첫 턴을 놓친다.** 그 크기는 최대 컨텍스트(수십만) 수준이라 이월분 6.6억에 견주면
/// 무시할 수 있고, 남의 세션에서 이어받은 누적을 이번 달에 통째로 얹는 쪽보다 훨씬 작은 오차다. 되돌리려는 사람은
/// 위 실측을 먼저 반박해라 — 이 선택은 추정이 아니라 프로덕션 계측에서 나왔다.
///
/// **포크 복사 구간(v0.2.43)** — 위 "이월"의 진짜 정체. Codex 는 스레드를 포크할 때(서브에이전트 스폰·`thread/fork`·`review/start`)
/// 부모 rollout 의 항목을 **자식의 새 파일에 그대로 다시 쓴다**(codex-rs `session/mod.rs` `InitialHistory::Forked` →
/// `persist_rollout_items`; `rollout/src/policy.rs` 가 `TokenCount` 를 영속한다). token_count 이벤트가 전부 복사되고 타임스탬프만
/// 포크 시각으로 새로 찍히며, 자식의 누적 카운터는 부모의 마지막 값에서 이어진다. 그래서 첫 이벤트만 기준선으로 막아서는
/// 복사된 열의 나머지가 그대로 델타가 되어 **포크 한 번마다 부모 이력이 한 번 더** 그날에 더해졌다(2026-09 프로덕션: 두 사용자가
/// 계정 집계의 4.6배·3.4배, 일별로는 포크를 많이 쓴 날만 7~8배). 규칙은 CodexForkRule 참고 — 복사 구간의 이벤트는 기준선만
/// 갱신하고 델타를 내지 않는다. 그 구간의 끝 = 부모가 포크 시점까지 쓴 누적치 S 이고 자식 첫 이벤트의 델타 = 자식 자신의 첫 턴이다.
package struct CodexFileProgress: Equatable, Sendable {
    package var size: Int
    package var mtimeMicros: Int
    package var consumedOffset: Int
    /// 파일별 마지막 유효 token_count 의 누적치 세 갈래(`total_token_usage` 의 input_tokens(캐시 포함)·output_tokens·
    /// cached_input_tokens). 다음 이벤트 delta 의 기준선이며 **필드별로** `max(0, cum − prev)` 를 낸다(issue #2 — 캐시 분리).
    /// info null·timestamp 결손 이벤트는 이 값을 갱신하지 않는다 — 건너뛴 토큰은 다음 유효 이벤트의 delta 에 자연 흡수(유실 없음).
    /// 이 파일에서 아직 유효 이벤트를 하나도 못 본 상태는 (consumedOffset == 0, prev* == 0) 으로 표현된다
    /// — 이벤트 라인을 소비했다면 그 줄의 개행까지 소비돼 consumedOffset > 0 이므로, 이 조합은 "기준선 없음"과 동치다.
    package var prevInput: Int
    package var prevOutput: Int
    package var prevCached: Int
    /// 이 파일 상태가 마지막으로 갱신된 KST 'YYYY-MM'. month* = 그 월에 귀속된 이벤트 delta 의 필드별 합.
    /// 표시 총합은 monthKey == 현재 월 인 파일의 month* 만 더한다(월 롤오버 시 0 리셋 → 과거분 자연 탈락).
    package var monthKey: String
    package var monthInput: Int
    package var monthOutput: Int
    package var monthCached: Int
    /// KST 'YYYY-MM-DD' → 그 날 귀속 delta(입력+출력)의 합. **현재 월(monthKey) 의 키만** 담고 월 롤오버 때 비운다.
    /// v0.2.40 까지의 (dayKey, dayContribTotal) 한 쌍을 대체한다 — 일 롤오버마다 상태를 고쳐 쓰던(저장 유도) 비용이 없어지고,
    /// 지난 날들의 값이 남아 일별 추이(과제 E)를 만들 수 있다. 오늘 값은 이 맵의 오늘 키다.
    package var dayContrib: [String: Int]
    /// 포크 파일의 복사 구간 마감(UTC 마이크로초) = 자기 session_meta 시각 + CodexForkRule.copyWindowMicros. 0 = 포크 아님.
    /// 이어읽기가 이 값을 물려받아, 첫 파싱이 복사 버스트 도중에 끊겼어도 다음 읽기에서 남은 복사본을 계속 건너뛴다.
    package var forkCopyDeadlineMicros: Int = 0
    /// **UTC** 'YYYY-MM-DD' → 그 UTC 하루 귀속 delta(입력+출력)의 합(v0.2.43). dayContrib(KST)와 같은 이벤트를 다른 축의 키로 쌓는다 —
    /// 계정 버킷과 같은 축에서 꼬리·차분을 내기 위해서다(TokenUsageMonthly.codexDailyUTC 주석). 키 범위는 KST 월이 아니라
    /// **UTC 일 ≥ KST 월 시작 − 1일**(`utcRetainFromKey`): 월 롤오버에 통째로 비우지 않고 그 하한 아래 키만 걷어낸다
    /// (전월 마지막 UTC 일이 이번 달 첫 9시간을 담는다). 이 빌드 이전의 v5 캐시는 없으므로(배포된 적 없는 세대) 이 맵이 빈 v5 상태는
    /// 테스트 픽스처뿐이다 — 그래도 빈 맵은 "관측 없음"으로 안전하게 읽힌다.
    package var dayContribUTC: [String: Int] = [:]

    /// 옛 산식과의 대조용 합(입력+출력) — 델타의 기준선을 한 숫자로 보고 싶은 테스트·주석이 쓴다.
    package var prevCumulative: Int { prevInput + prevOutput }
    /// 이 파일의 현재 월 기여(입력+출력) — 캐시는 입력의 부분집합이라 더하지 않는다.
    package var monthContribTotal: Int { monthInput + monthOutput }
}

// 압축 인코딩(배열 튜플). 이름키 JSON 대비 절반 크기 — 3만 엔트리 캐시를 수 MB 이내로 유지한다.
extension FileProgress: Codable {
    package init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        size = try c.decode(Int.self)
        mtimeMicros = try c.decode(Int.self)
        consumedOffset = try c.decode(Int.self)
    }
    package func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(size); try c.encode(mtimeMicros); try c.encode(consumedOffset)
    }
}

extension ClaudeEntry: Codable {
    package init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        ts14 = try c.decode(Int.self)
        input = try c.decode(Int.self)
        output = try c.decode(Int.self)
        cacheRead = try c.decode(Int.self)
        cacheCreation = try c.decode(Int.self)
    }
    package func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(ts14); try c.encode(input); try c.encode(output)
        try c.encode(cacheRead); try c.encode(cacheCreation)
    }
}

// 압축 배열-튜플 인코딩(13원소, 스키마 v5):
//   [size, mtime, offset, prevInput, prevOutput, prevCached, monthKey, monthInput, monthOutput, monthCached, {KST day: delta},
//    forkCopyDeadlineMicros, {UTC day: delta}].
// 옛 세대 튜플(v3 의 8원소·그 이전 숫자열)은 TokenUsageCache 의 스키마 게이트가 애초에 이 디코더로 오지 못하게 막으므로,
// 여기의 decodeIfPresent 는 새 형식의 잘린 튜플에 대한 방어일 뿐이다(at-end → 기본값). monthKey 위치에 숫자를 억지 디코드하는 일은 없다.
extension CodexFileProgress: Codable {
    package init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        size = try c.decode(Int.self)
        mtimeMicros = try c.decode(Int.self)
        consumedOffset = try c.decode(Int.self)
        prevInput = try c.decodeIfPresent(Int.self) ?? 0
        prevOutput = try c.decodeIfPresent(Int.self) ?? 0
        prevCached = try c.decodeIfPresent(Int.self) ?? 0
        monthKey = try c.decodeIfPresent(String.self) ?? ""
        monthInput = try c.decodeIfPresent(Int.self) ?? 0
        monthOutput = try c.decodeIfPresent(Int.self) ?? 0
        monthCached = try c.decodeIfPresent(Int.self) ?? 0
        dayContrib = try c.decodeIfPresent([String: Int].self) ?? [:]
        forkCopyDeadlineMicros = try c.decodeIfPresent(Int.self) ?? 0
        dayContribUTC = try c.decodeIfPresent([String: Int].self) ?? [:]
    }
    package func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(size); try c.encode(mtimeMicros); try c.encode(consumedOffset)
        try c.encode(prevInput); try c.encode(prevOutput); try c.encode(prevCached)
        try c.encode(monthKey)
        try c.encode(monthInput); try c.encode(monthOutput); try c.encode(monthCached)
        try c.encode(dayContrib)
        try c.encode(forkCopyDeadlineMicros)
        try c.encode(dayContribUTC)
    }
}

// MARK: - Codex 포크 복사 구간 규칙 (스캐너·진단 공용)

/// Codex 포크 파일의 **복사 구간**을 가르는 규칙. 프로덕션 스캐너(TokenUsageIncrementalScanner.scanCodexFiles)와 진단
/// (CodexUsageDiagnosticsScanner)이 같은 함수를 부른다 — 둘의 산식이 갈리면 `dedupTotal + dupTokens == codexTotal` 항등식이 깨진다.
///
/// 배경(2026-09-06 확정): Codex CLI 는 스레드를 포크할 때(서브에이전트 스폰 `agent/control/spawn.rs`, 앱의 `thread/fork`,
/// `review/start`) 부모 rollout 의 항목을 자식의 새 파일에 그대로 다시 쓴다. `keep_forked_rollout_item` 이 EventMsg/SessionMeta 를
/// 유지하고 `record_initial_history` 의 Forked 분기가 `persist_rollout_items` 로 기록하며, `rollout/src/policy.rs` 는 TokenCount 를
/// 영속한다. 자식 파일의 모양(내 맥 0.144.1 에서 `thread/fork` 로 두 번 재현, 모델 호출 0):
///   0번 줄 = 자식 자신의 session_meta(`forked_from_id` = 부모, 라인 timestamp = 포크 시각 T0)
///   1번 줄 = **복사된 부모 session_meta**(id = 부모, payload 의 timestamp 는 부모의 옛 시각)
///   2번 줄~ = 부모 이력 복사(token_count 포함, 값 그대로, 라인 timestamp 는 포크 시각)
///   그 뒤 = 자식 자신의 이벤트(누적 카운터는 부모 마지막 값에서 이어짐 — `last_token_info_from_rollout` 시딩).
///
/// 판정 두 가지(둘 중 하나면 포크): (1) 오프셋 0 파싱의 첫 session_meta 에 `forked_from_id` 또는 `parent_thread_id` 가 non-null 문자열,
/// (2) 첫 줄이 아닌 자리에서 만난 session_meta(= 복사된 부모 메타 — 구버전이 표식을 안 써도 복사본 자체가 증거다).
///
/// 복사 구간 = 라인 timestamp 가 **T0 + 5초** 이하인 token_count. 왜 5초인가: 복사본은 `persist_rollout_items` 한 번에 동기로 써진다 —
/// 실측 10.7MB/3,771줄/token_count 554개가 49ms(05:52:00.861Z → .910Z), 작은 파일은 자기 메타 뒤 127ms. 자식 자신의 첫 token_count 는
/// 모델 왕복 뒤에야 나온다. 5초는 복사 쪽에 100배 여유를 주고, 모델이 5초 안에 첫 응답을 끝낸 극소수 경우엔 그 한 턴을 놓친다
/// (과소 쪽 소폭 — 복사 구간을 새 소비로 세던 4~8배 과다와 견줄 수 없다). 시계를 못 읽는 라인(timestamp 결손·형식 이탈)은
/// 마감을 세우지 못해 "포크 아님"으로 흘러간다 — 과다계상은 남지만 크래시도 유실도 없다.
///
/// 프라이버시: 여기서 읽는 것은 `type`, `forked_from_id`/`parent_thread_id` 의 **유무**, 라인 `timestamp` 뿐이고 어떤 값도 보관하지 않는다.
package enum CodexForkRule {
    /// 복사 버스트 허용 창(마이크로초). 위 실측 근거 참고.
    package static let copyWindowMicros = 5_000_000
    /// 라인 프리체크용 바이트 패턴. 메시지 본문에 같은 낱말이 들어도 `isSessionMeta` 의 type 확인이 거른다.
    package static let sessionMetaPattern = Array("session_meta".utf8)

    package static func isSessionMeta(_ object: [String: Any]) -> Bool {
        object["type"] as? String == "session_meta"
    }

    /// 자기 session_meta 에 포크 표식이 있는가. null 은 표식이 아니다(`skip_serializing_if = Option::is_none` 이라 보통은 키 자체가 없다).
    package static func hasForkMarker(_ object: [String: Any]) -> Bool {
        guard let payload = object["payload"] as? [String: Any] else { return false }
        for key in ["forked_from_id", "parent_thread_id"] {
            if let value = payload[key] as? String, !value.isEmpty { return true }
        }
        return false
    }

    /// 라인 timestamp(UTC ISO8601, 예 "2026-09-06T05:35:27.749Z")를 UTC epoch 마이크로초로. 앞 19자(고정폭)로 초를 만들고 '.' 뒤
    /// 숫자(최대 6자리)를 소수부로 읽는다. 형식이 어긋나면 nil. 달력은 civil-from-days 역산(Howard Hinnant)으로 윤년을 한 번에 처리한다.
    package static func timestampMicros(fromTimestamp s: String) -> Int? {
        let b = Array(s.utf8)
        guard b.count >= 19 else { return nil }
        for i in [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18] {
            let c = b[i]
            guard c >= 48, c <= 57 else { return nil }
        }
        func num(_ start: Int, _ len: Int) -> Int {
            var v = 0
            for k in start..<(start + len) { v = v * 10 + Int(b[k] - 48) }
            return v
        }
        let year = num(0, 4), month = num(5, 2), day = num(8, 2)
        let hour = num(11, 2), minute = num(14, 2), second = num(17, 2)
        guard month >= 1, month <= 12, day >= 1, day <= 31, hour <= 23, minute <= 59, second <= 60 else { return nil }
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        let days = era * 146_097 + dayOfEra - 719_468
        var micros = (days * 86_400 + hour * 3_600 + minute * 60 + second) * 1_000_000
        // 소수부: '.' 바로 뒤의 숫자들(최대 6자리, 모자라면 0 채움).
        if b.count > 20, b[19] == 46 {   // '.'
            var frac = 0
            var digits = 0
            var i = 20
            while i < b.count, digits < 6, b[i] >= 48, b[i] <= 57 {
                frac = frac * 10 + Int(b[i] - 48)
                digits += 1
                i += 1
            }
            while digits < 6 { frac *= 10; digits += 1 }
            micros += frac
        }
        return micros
    }
}

/// 한 파일을 읽는 동안의 포크 판정 상태(값 타입, 파일마다 새로). 오프셋 0 파싱이면 **처음 만나는** session_meta 가 자기 메타이고
/// 그 뒤의 session_meta 는 전부 복사된 부모 메타다. 이어읽기면 캐시의 마감을 물려받고(startedAtZero = false) 그때 만나는
/// session_meta 는 전부 복사된 부모 메타다(자기 메타는 첫 파싱에서 이미 지나갔다).
package struct CodexForkTracker {
    /// 이번 읽기가 파일 첫 줄부터인가(그 읽기의 첫 session_meta 만 "자기 메타"다).
    package let startedAtZero: Bool
    /// 복사 구간 마감(UTC 마이크로초). 0 = 포크 아님(또는 아직 판정 전).
    package private(set) var deadlineMicros: Int
    /// 이번 읽기에서 자기 메타를 이미 봤는가.
    private var ownMetaSeen = false
    /// 자기 메타의 라인 시각(마이크로초). 두 번째 메타로 포크가 확정될 때 마감의 기준이 된다.
    private var ownMetaMicros: Int?

    package init(startedAtZero: Bool, deadlineMicros: Int) {
        self.startedAtZero = startedAtZero
        self.deadlineMicros = deadlineMicros
    }

    /// session_meta 라인을 반영한다. 오프셋 0 파싱의 첫 session_meta 면 자기 메타 — 표식이 있으면 마감을 세운다.
    /// 그 밖의 session_meta 는 복사된 부모 메타 — 마감이 아직 없으면 자기 메타 시각(없으면 이 줄의 시각)으로 세운다.
    package mutating func observeSessionMeta(_ object: [String: Any]) {
        let lineMicros = (object["timestamp"] as? String).flatMap(CodexForkRule.timestampMicros(fromTimestamp:))
        if startedAtZero, !ownMetaSeen {
            ownMetaSeen = true
            ownMetaMicros = lineMicros
            if CodexForkRule.hasForkMarker(object), let t0 = lineMicros {
                deadlineMicros = t0 + CodexForkRule.copyWindowMicros
            }
            return
        }
        if deadlineMicros == 0, let t0 = ownMetaMicros ?? lineMicros {
            deadlineMicros = t0 + CodexForkRule.copyWindowMicros
        }
    }

    /// 이 token_count 이벤트가 복사 구간에 드는가. 마감이 없으면(포크 아님) 언제나 false — 비포크 파일엔 시계 파싱 비용도 없다.
    package func isCopy(eventTimestamp: String) -> Bool {
        guard deadlineMicros > 0, let micros = CodexForkRule.timestampMicros(fromTimestamp: eventTimestamp) else { return false }
        return micros <= deadlineMicros
    }
}

/// 캐시 파일 로드/저장. 스캔과 분리해 스캐너는 로그 파일만 읽게 한다.
///
/// 레이아웃(v0.2.38, 핫/콜드 분리). 베이스 URL(옛 단일 파일 자리, Application Support/aing-check/token-usage-cache.json)에서
/// 두 파일을 파생한다:
/// - `<베이스>.state.json`(핫): `{"schemaVersion": N, "state": <TokenUsageCache 모놀리식, 엔트리 비움>}` — 파일 진행 상태.
///   파일이 자랄 때마다 바뀌지만 수백 KB 다.
/// - `<베이스>.entries.bin`(콜드, 세대 3 — 12-18): 엔트리 맵 + 접힌 날(`ClaudeColdFile` 이진 형식). 새 usage 라인이 들어오거나
///   접기·퇴거가 있을 때만 바뀐다. 세대 2 까지는 `<베이스>.entries.json`(`{"<16진 키>": [ts14, in, out, cr, cc], ...}`)이었고,
///   헤비 유저(대표 맥 60만 엔트리)에서 42MB · 저장마다 약 450MB 튐이 됐다 — 그 파일은 한 번 옮겨 온 뒤 지운다.
/// 저장은 더러워진 쪽만 다시 쓰되(둘 다 없으면 만들고), **콜드를 먼저** 쓴다 — 핫이 콜드보다 앞서 디스크에 남으면
/// "이미 소비한 오프셋"인데 엔트리가 없는 상태가 되어 과소집계다(반대는 재읽기+dedupe 로 무해).
///
/// 로드는 두 파일이 다 있고 핫의 schemaVersion 이 현재와 같을 때(또는 세대 2 와 그 JSON 콜드 — 옮겨 오기) 성립한다. 그 외(없음·손상·옛 세대)는 전부 빈 캐시
/// → 다음 스캔이 전체 스캔이다(캐시는 항상 재구성 가능한 파생물이라 예외를 던지지 않는다).
///
/// v0.2.37 이하의 단일 파일(베이스 자리, 문자열 키 7.6MB)은 읽지 않고 **지운다**: 새 세대는 다른 파일명을 쓰므로 어차피
/// 로드되지 않고, 남겨 두면 디스크만 차지한다. 다운그레이드도 안전하다 — 옛 버전은 베이스 파일이 없으면 전체 스캔하고,
/// 새 파일들은 건드리지 않는다(같은 파일을 두 세대가 다르게 해석해 과소집계하는 사고가 이 이름 분리로 막힌다).
package enum TokenUsageCacheStore {
    /// 레이아웃 세대. 핫 파일의 값이 이와 다르면 두 파일 모두 폐기(→ 1회 전체 재스캔, 세대 2 만 옮겨 온다). 옛 단일 파일엔 이 키가 없다(= 0).
    /// 1: v0.2.38 — 해시 키 + 핫/콜드 분리 + 48h 보관 경계.
    /// 2: v0.2.43 — Codex 포크 복사 구간 규칙 + Claude 12주 창. 옛 캐시는 (a) 복사 구간을 새 소비로 센 codex 상태가 오프셋과 함께
    ///    굳어 있고 (b) Claude 엔트리가 현재 월치뿐이라, 통째로 버리고 한 번 전체 재파싱한다 — 그것이 이미 올라간 달의 값을 소급
    ///    정정하고 지난 12주 Claude 일별을 되살리는 수단이다. `.zst` 만 남은 파일의 동결 기여는 사라지는데, 그 몫은 계정 집계
    ///    (서버 산식이 계정 우선으로 바뀐다, v0.2.43)가 맡는다.
    /// 3: 12-18 메모리 줄이기 — 콜드가 이진 파일(`<베이스>.entries.bin`, `ClaudeColdFile`)이 되고 접힌 날(`ClaudeFrozenDay`)을
    ///    함께 든다. 핫 파일은 이름·모양 그대로이고 이 번호만 3 이다. **2 는 버리지 않고 한 번 옮긴다**(아래 load) — 핫의 파일
    ///    진행 상태와 옛 JSON 콜드가 서로 맞는 한 쌍이라 그대로 이어 쓰면 되고, 버리면 1.2GB 전체 재스캔이 한 번 돈다.
    ///    옛 판(2)으로 내려가면 핫의 3 이 맞지 않아 두 파일을 버리고 전체 재스캔한다 — 숫자는 그 재스캔으로 맞게 돌아온다.
    package static let currentSchemaVersion = 3
    /// 옮겨 오는 옛 세대(옛 JSON 콜드를 한 번 읽는다).
    package static let migratableSchemaVersion = 2

    /// 어느 파일이 더러워졌는가(저장 대상). 스캐너 Stats 가 채우고 스토어가 누적한다.
    package struct Parts: OptionSet, Sendable, Equatable {
        package let rawValue: UInt8
        package init(rawValue: UInt8) { self.rawValue = rawValue }
        /// 핫: claudeFileStates / codexFileStates.
        package static let state = Parts(rawValue: 1)
        /// 콜드: claudeEntries.
        package static let entries = Parts(rawValue: 2)
        package static let all: Parts = [.state, .entries]
    }

    package static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("aing-check/token-usage-cache.json", isDirectory: false)
    }

    package static func stateURL(for base: URL) -> URL {
        base.deletingPathExtension().appendingPathExtension("state.json")
    }

    /// 콜드(이진, 세대 3) — `ClaudeColdFile`.
    package static func entriesURL(for base: URL) -> URL {
        base.deletingPathExtension().appendingPathExtension("entries.bin")
    }
    /// 옛 콜드(JSON, 세대 2). 옮겨 올 때 한 번 읽고, 새 콜드를 처음 성공적으로 쓴 뒤 지운다.
    package static func legacyEntriesJSONURL(for base: URL) -> URL {
        base.deletingPathExtension().appendingPathExtension("entries.json")
    }

    /// 핫 파일 봉투. state 는 모놀리식 TokenUsageCache 인코딩(엔트리는 비워 넣는다).
    private struct StateFile: Codable {
        var schemaVersion: Int
        var state: TokenUsageCache
    }

    /// 핫이 있고 세대가 맞으면(3: 이진 콜드 · 2: 옛 JSON 콜드를 한 번 옮겨 옴) 캐시. 그 외엔 빈 캐시(첫 실행 = 전체 스캔).
    /// 옛 단일 파일이 있으면 지운다.
    package static func load(from base: URL) -> TokenUsageCache {
        removeLegacyFile(at: base)
        guard let stateData = try? Data(contentsOf: stateURL(for: base)),
              let envelope = try? JSONDecoder().decode(StateFile.self, from: stateData)
        else { return TokenUsageCache() }
        var cache = envelope.state
        switch envelope.schemaVersion {
        case currentSchemaVersion:
            guard let coldData = try? Data(contentsOf: entriesURL(for: base), options: .mappedIfSafe),
                  let cold = ClaudeColdFile.decode(coldData)
            else { return TokenUsageCache() }
            cache.claudeEntries = cold.entries
            cache.claudeFrozenDays = cold.frozen
        case migratableSchemaVersion:
            // 세대 2 → 3 옮기기: 옛 JSON 콜드를 이번 한 번만 읽는다(마지막 큰 읽기). 다음 스캔이 7일 넘은 엔트리를 접고
            // 엔트리를 더럽히며, 저장은 새 콜드가 없으니 두 파일을 다 새로 쓰고 옛 JSON 을 지운다(save).
            guard let entriesData = try? Data(contentsOf: legacyEntriesJSONURL(for: base)),
                  let rawEntries = try? JSONDecoder().decode([String: ClaudeEntry].self, from: entriesData),
                  let entries = Dictionary.fromHexKeyed(rawEntries, strict: true)
            else { return TokenUsageCache() }
            cache.claudeEntries = entries
            // 옛 판으로 내렸다가 다시 올라온 맥이면 그때의 이진 콜드가 남아 있다(옛 판은 그것을 모른다 — 낡은 값). 지워 두어야
            // 다음 저장이 '새 콜드 없음'으로 핫까지 세대 3 으로 다시 쓴다. 남겨 두면 콜드만 새로 쓰이고 핫은 세대 2 로 남아,
            // 그다음 로드가 (이미 지운) 옛 JSON 을 찾다 빈 캐시 → 전체 재스캔이 된다(지워진 기록의 날은 되살릴 수 없다).
            try? FileManager.default.removeItem(at: entriesURL(for: base))
        default:
            return TokenUsageCache()
        }
        return cache
    }

    /// parts 에 든 파일(과 아직 디스크에 없는 파일)을 원자적으로 쓴다. 콜드 → 핫 순서이고, 콜드 쓰기가 실패하면 핫은
    /// 건드리지 않는다(위 과소집계 불변식). 반환은 요청한 부분이 전부 써졌는가.
    @discardableResult
    package static func save(_ cache: TokenUsageCache, parts requested: Parts, to base: URL) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: base.deletingLastPathComponent(), withIntermediateDirectories: true)
        var parts = requested
        // 새 콜드가 아직 없으면(첫 실행 · 세대 2 에서 옮겨 오는 중) 핫도 같이 쓴다 — 핫의 세대 번호가 2 로 남으면 다음 로드가
        // 옛 JSON 을 다시 찾는다.
        if !fm.fileExists(atPath: entriesURL(for: base).path) { parts.formUnion(.all) }
        if !fm.fileExists(atPath: stateURL(for: base).path) { parts.insert(.state) }

        if parts.contains(.entries) {
            let data = ClaudeColdFile.encode(entries: cache.claudeEntries, frozen: cache.claudeFrozenDays)
            guard (try? data.write(to: entriesURL(for: base), options: .atomic)) != nil
            else { return false }
        }
        if parts.contains(.state) {
            var hot = cache
            hot.claudeEntries = [:]
            guard let data = try? JSONEncoder().encode(StateFile(schemaVersion: currentSchemaVersion, state: hot)),
                  (try? data.write(to: stateURL(for: base), options: .atomic)) != nil
            else { return false }
        }
        // 두 파일이 다 새 세대로 섰으면 옛 JSON 콜드(세대 2)는 쓸 데가 없다 — 42MB 까지 갔던 파일이다.
        removeLegacyEntriesJSON(at: base)
        return true
    }

    /// 세대 2 의 JSON 콜드 제거(있을 때만). 새 콜드와 핫이 모두 있을 때만 부른다. 실패는 무시한다 — 다음 저장에서 다시 시도된다.
    private static func removeLegacyEntriesJSON(at base: URL) {
        let fm = FileManager.default
        let legacy = legacyEntriesJSONURL(for: base)
        guard fm.fileExists(atPath: legacy.path),
              fm.fileExists(atPath: entriesURL(for: base).path),
              fm.fileExists(atPath: stateURL(for: base).path) else { return }
        try? fm.removeItem(at: legacy)
    }

    /// v0.2.37 이하의 단일 파일 제거(있을 때만). 실패는 무시한다 — 다음 로드에서 다시 시도된다.
    private static func removeLegacyFile(at base: URL) {
        guard FileManager.default.fileExists(atPath: base.path) else { return }
        try? FileManager.default.removeItem(at: base)
    }
}

// MARK: - 증분 스캐너 (순수 · nonisolated, 백그라운드 실행)

/// 로컬 AI CLI 로그를 "증분"으로 집계한다. 캐시(파일상태+엔트리)를 받아, 바뀐 파일의 새 바이트만 이어읽고,
/// 갱신된 캐시 + 현재 KST 월 집계 + 계측을 돌려준다. 상태 없는 순수 로직이라 Task.detached 에서 돈다.
///
/// 월 귀속(핵심 개편):
/// - Claude: 엔트리 ts14(UTC 초) 를 KST(UTC+9)로 본 달력 월에 귀속. 현재 월 = [이번달 1일 0시 KST, 다음달 1일 0시 KST).
/// - Codex: token_count 이벤트마다 그 이벤트 timestamp(→KST)로 delta 를 월/일에 귀속(파일 mtime 월 통째 귀속 폐기 —
///   resume 세션이 지난달 누적을 이번 달로 편입하던 +수십억 이상치를 근절). 파일별 기준선(prevCumulative)으로 delta 를 잇되,
///   **파일을 처음부터 파싱할 때의 첫 유효 이벤트는 델타가 아니라 기준선**이다(CodexFileProgress 주석의 실측 근거 참고).
/// - 월 합계는 현재 KST 월만. Claude 엔트리 보관은 [12주 잔디 창 시작 − 48h, ∞)(v0.2.43 — 그 전엔 월 시작 − 48h) — 잔디의
///   Claude 일별이 서버 일별 표(v0.2.41)보다 앞선 기록을 보여 줄 길은 로컬 로그뿐이라 창을 잔디와 맞췄다(Claude Code 는
///   transcript 를 기본 30일 보관하므로 그만큼이 되살아난다). 48h 는 창 경계를 걸치는 세션(스트리밍 스냅샷·포크 복제)의
///   dedupe 만 남기는 폭이다. 비용(내 맥 실측): 최근 30일 918파일/724MB, 84일 1,892파일/1,220MB — 첫 스캔 한 번만 늘고
///   이후는 이어읽기이며 엔트리 맵은 약 3배(entries.json 559KB → 1.5MB 수준). Codex 는 월 창 그대로다(7일 지난 rollout 은
///   `.zst` 라 읽지 못하고 계정 버킷이 70일을 채운다).
/// - Codex 포크 파일의 복사 구간은 델타를 내지 않는다(v0.2.43, CodexForkRule).
///
/// 증분 절차(파일마다):
/// - 디렉터리 워크 + stat → mtime 프리필터(Claude 는 12주 창 시작, Codex 는 현재 월 시작 이전 파일 통째 스킵).
/// - size·mtime 동일 → 무변경, 재읽기 0.
/// - 커졌으면(append) consumedOffset 부터 tail 만 스트리밍 — 오프셋은 항상 마지막 "완결 라인"(개행) 끝으로 저장.
/// - 줄어들었거나 mtime 역행이면 그 파일 전체 재파싱(오프셋 0). 엔트리는 dedupe 키라 재삽입 무해.
///   (주의: 재파싱 후에도 사라진 라인의 엔트리는 맵에 잔류할 수 있다 — append-only 로그에선 드물고 실사용상 무시 가능.)
/// - 합계는 엔트리 맵을 현재 월로 필터해 재계산(3만 건 순회 sub-ms).
///
/// 프라이버시(핵심 규약): 대화 본문·프롬프트·툴 결과 등 "내용" 필드는 절대 읽거나 보관하지 않는다.
/// 라인당 보는 것은 usage 숫자·message.id·requestId·timestamp·payload.type 뿐이고, 캐시/스냅샷에도 숫자만 남는다.
package enum TokenUsageIncrementalScanner {
    /// KST 고정 캘린더(+9, 한국은 DST 없음). "ts14(UTC) + 9시간 = KST" 규약과 일치한다.
    private static let kstCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        return c
    }()

    /// UTC 고정 캘린더. Codex 이벤트 timestamp(UTC ISO)를 컴포넌트로 조립해 절대 Date 로 만들 때 쓴다(그 뒤 KST 로 재해석).
    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 엔트리/파일상태 보관 하한이 창 시작(Claude: 12주 창, Codex: 월)에서 얼마나 앞서는가. 경계 straddle 을 덮되 그 앞 본체는 들지 않는 폭(48h).
    /// KST 는 DST 가 없어 48h 는 정확히 이틀이다.
    package static let retentionSlack: TimeInterval = 48 * 3_600

    /// 이 일수보다 오래된 Claude 엔트리는 스캔 끝에 날짜별 합으로 접힌다(`ClaudeFrozenDay` — 12-18 메모리 줄이기).
    /// 경계는 오늘 0시(KST)에서 이만큼 앞의 KST 0시라 하루가 통째로 접히거나 통째로 남는다. 같은 키 레코드의 시각 차가
    /// 실측으로 하루를 넘지 않으므로(그쪽 주석) 7일은 넉넉한 폭이다.
    package static let claudeFoldAfterDays = 7

    /// 주어진 시각이 속한 KST 달력 월의 경계(절대 시각)와 'YYYY-MM' 문자열, 보관 하한.
    /// start = 이번달 1일 0시 KST, end = 다음달 1일 0시 KST, retentionStart = start − 48h(그 이전 ts14/mtime 은 퇴거).
    package static func monthBounds(now: Date) -> (start: Date, end: Date, retentionStart: Date, month: String) {
        let cal = kstCalendar
        let comps = cal.dateComponents([.year, .month], from: now)
        let start = cal.date(from: comps)!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        let retentionStart = start.addingTimeInterval(-retentionSlack)
        let month = String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
        return (start, end, retentionStart, month)
    }

    /// 주어진 시각의 KST 달력 월 'YYYY-MM'. 스토어가 복원 스냅샷의 월 일치 판정에 쓴다.
    package static func kstMonthString(_ date: Date) -> String { monthBounds(now: date).month }

    /// 주어진 시각이 속한 KST 달력 '하루'의 경계(절대 시각)와 'YYYY-MM-DD' 문자열.
    /// start = 오늘 0시 KST, end = 내일 0시 KST. (KST 자정 = UTC 전날 15:00 — "오늘 +N" 창의 하한/상한.)
    /// 오늘은 항상 현재 월의 부분집합이라, 오늘 합은 월 필터 루프 안에서 겹쳐 계산된다.
    package static func dayBounds(now: Date) -> (start: Date, end: Date, date: String) {
        let cal = kstCalendar
        let start = cal.startOfDay(for: now)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        let date = String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
        return (start, end, date)
    }

    /// 증분 갱신 계측(테스트/실증용). 재읽기 바이트·읽은 파일 수와 캐시 변경 여부를 보고한다.
    package struct Stats: Equatable, Sendable {
        package var claudeFilesStatted = 0
        package var claudeFilesRead = 0
        package var claudeBytesRead = 0
        package var codexFilesStatted = 0
        package var codexFilesRead = 0
        package var codexBytesRead = 0
        /// 포크 파일의 복사 구간이라 델타를 내지 않고 건너뛴 token_count 이벤트 수(CodexForkRule). 로그·테스트 계측용.
        package var codexForkCopyEvents = 0
        /// 다른 home 의 정본에 밀려 읽지 않은 별칭 rollout 수(v0.3.15, dedupeCodexAliases — Orca 하드링크/복사본). 업로드 안 함, 계측용.
        package var codexAliasFilesSkipped = 0
        /// 찾은 기록 위치 수(v0.3.73): 실제로 있는 Claude 설정 폴더 · Codex home 수. 경로는 기기 밖으로 내지 않고 이 개수만 쓴다.
        package var claudeHomesFound = 0
        package var codexHomesFound = 0
        /// 다른 위치에서 같은 실제 파일(심볼릭 링크·같은 inode)로 이미 읽어 건너뛴 Claude 기록 수(v0.3.73). 계측용.
        package var claudeAliasFilesSkipped = 0
        /// projects 루트에서 세션 폴더(UUID 이름)가 아니라 통째로 건너뛴 폴더 수(12-20) — 프로젝트 폴더 바로 아래의 작업 사본·memory 등.
        /// 계측용. Claude Code 가 기록 배치를 바꾸면(UUID 아닌 폴더에 기록) 여기 숫자가 갑자기 늘어 보인다.
        package var claudeDirsSkipped = 0
        /// 안티그래비티(v0.3.12): stat 한 대화 db 수 · 실제로 연 수 · 새로 읽은 행 수 · 파싱이 거부한 행 수.
        /// AntigravityUsageScanner.Stats 를 그대로 옮겨 담는다(그쪽이 원본 — 여기서 다시 세지 않는다).
        package var antigravityFilesStatted = 0
        package var antigravityFilesRead = 0
        package var antigravityRowsIngested = 0
        package var antigravityRowsRejected = 0
        /// 열지 못한 대화 db 수. **0 이 아니면 그 파일의 토큰이 통째로 빠진 것**이다 — 흔한 원인은 `agy` 가 쓰는 중이라
        /// 200ms 잠금 대기에 걸린 경우이고, 다음 스캔에 저절로 잡힌다(크기·mtime 이 여전히 달라 다시 열린다).
        /// (v0.3.12 까지 1위였던 "사이드카 없는 WAL" 은 이제 2단 immutable 로 구제된다 — AntigravityConversationReader 주석.)
        package var antigravityOpenFailures = 0
        /// 열긴 열었는데 gen_metadata 가 없던 db 수(= 다른 스키마의 파일). 재시도로 안 풀린다.
        /// openFailures 와 갈라 세는 이유: 초판은 사이드카 없는 WAL 의 CANTOPEN 을 이 칸에 접어 넣어
        /// "집계 0 인데 열기 실패 0" 이라는 침묵을 만들었다.
        package var antigravityQueryFailures = 0
        /// 2단(`?immutable=1`)으로 구해 낸 db 수. `agy` 가 정상 종료한 기기에서는 이 값이 곧 filesRead 다.
        package var antigravityImmutableReads = 0
        /// ★ **눈먼 스캔**: 못 읽은 파일이 있는데(열기+질의 > 0) 안티그래비티 집계가 0 이다.
        /// = 이 기기의 안티그래비티 사용량이 통째로 안 잡혔다는 뜻이고, 이 플래그가 그 사실이 남는 자리다.
        /// (실패 수만 세면 "실패는 있었지만 다른 파일로 값이 나왔다"와 구분되지 않는다.)
        package var antigravityBlind = false
        /// 콜드(엔트리 맵)에 실제 변경(추가·교체·ts 승격·퇴거)이 있었는가.
        package var entriesChanged = false
        /// 핫(claude/codex 파일 진행 상태)에 실제 변경(갱신·롤오버·정리·퇴거)이 있었는가.
        package var statesChanged = false
        /// 캐시 어디든 변경이 있었는가. false 면 저장할 것이 없다.
        package var cacheChanged: Bool { entriesChanged || statesChanged }
        /// 저장 대상 파일(스토어의 dirty 누적에 그대로 합쳐진다).
        package var changedParts: TokenUsageCacheStore.Parts {
            var p = TokenUsageCacheStore.Parts()
            if entriesChanged { p.insert(.entries) }
            if statesChanged { p.insert(.state) }
            return p
        }
    }

    package struct Result: Sendable {
        package var cache: TokenUsageCache
        package var usage: TokenUsageMonthly
        package var stats: Stats
    }

    // 라인 프리체크용 바이트 패턴(String 생성 없이 원시 바이트 부분검색). 디코드 비용을 매칭 라인으로만 한정한다.
    private static let usagePattern = Array(#""usage""#.utf8)
    private static let assistantPattern = Array(#""assistant""#.utf8)
    private static let tokenCountPattern = Array("token_count".utf8)

    /// 캐시를 받아 증분 갱신한 결과를 돌려준다. 빈 캐시를 주면 전체 스캔과 동일(첫 실행 경로).
    /// codexHome: 로그인 셸의 `CODEX_HOME` 이 있으면 그 경로(스토어가 CodexAccountUsageProbe 의 캐시된 셸 환경에서 넘긴다).
    /// nil 이면 `~/.codex`. 그 아래 `sessions/` 와 `archived_sessions/` 두 루트를 읽는다.
    /// claudeConfigDir(v0.3.73): 로그인 셸의 `CLAUDE_CONFIG_DIR`(있으면). `claudeHomes` 가 이것과 `~/.claude`·Orca·데스크톱 앱 폴더를 모은다.
    package static func update(
        _ input: TokenUsageCache, homeDirectory: URL, codexHome: URL? = nil, claudeConfigDir: URL? = nil, now: Date = Date()
    ) -> Result {
        var cache = input
        var stats = Stats()

        // 현재 KST 월 경계. 합계 창 = [monthStart, monthEnd). Codex 의 스캔 프리필터 컷오프·퇴거 경계는 여전히 월 기준이다
        // (retentionStart = 월 시작 − 48h; 월 경계 straddle 만 남기고 지난달 본체는 들지 않는다).
        let (monthStart, monthEnd, retentionStart, monthString) = monthBounds(now: now)
        let monthStartTs14 = ts14(from: monthStart)
        let monthEndTs14 = ts14(from: monthEnd)
        let codexRetentionMicros = micros(from: retentionStart)

        // Claude 의 창(v0.2.43): 12주 잔디 창 [이번 주 월요일 − 12주, ∞). 프리필터 컷오프 = 창 시작, 퇴거 경계 = 창 시작 − 48h.
        // 월 합계는 그대로 현재 월 필터이고, 창은 **일별 맵**(잔디·일별 업로드)만 넓힌다 — 잔디가 서버 일별 표(v0.2.41 에 생김)
        // 이전 기록을 보여 줄 길은 로컬 로그뿐이고, Claude Code 는 transcript 를 기본 30일 보관한다.
        let window = windowBounds(now: now)
        let windowStartTs14 = ts14(from: window.start)
        let claudeRetentionTs14 = ts14(from: window.retentionStart)
        let claudeRetentionMicros = micros(from: window.retentionStart)

        // 오늘(KST) 일키. 두 트랙 모두 일별 맵(KST 'YYYY-MM-DD')을 만들고 오늘분은 그 맵의 오늘 키로 파생한다 —
        // Claude 는 엔트리 ts14 를 아래 일 버킷 경계(창 시작부터 월 끝까지)로 가르고, Codex 는 이벤트 timestamp 의 KST 일키를
        // 파일별 dayContrib 에 쌓는다.
        let todayDate = dayBounds(now: now).date
        let dayBuckets = kstDayBuckets(start: window.start, end: monthEnd)

        // 1) 퇴거(로드 시점): 보관 하한 밖 엔트리/파일상태 제거(Claude 는 창 기준, Codex 는 월 기준). 무언가 지워지면 캐시 변경으로 표시.
        evict(
            &cache, claudeEvictTs14: claudeRetentionTs14, claudeEvictDayKey: dayBounds(now: window.retentionStart).date,
            claudeEvictMicros: claudeRetentionMicros, codexEvictMicros: codexRetentionMicros, stats: &stats
        )

        // 2) 소스별 증분 스캔. Claude 프리필터 컷오프 = 창 시작, Codex = 현재 월 시작(이벤트 월/일 귀속을 위해 현재 월키를 받는다).
        let claudeHomeList = claudeHomes(homeDirectory: homeDirectory, claudeConfigDir: claudeConfigDir)
        stats.claudeHomesFound = claudeHomeList.filter { FileManager.default.fileExists(atPath: $0.path) }.count
        let oldestClaudeMtime = scanClaude(
            &cache, homes: claudeHomeList, cutoff: window.start, evictTs14: claudeRetentionTs14, stats: &stats
        )
        let codexHomeList = codexHomes(homeDirectory: homeDirectory, codexHome: codexHome)
        stats.codexHomesFound = codexHomeList.filter { FileManager.default.fileExists(atPath: $0.path) }.count
        scanCodex(
            &cache, roots: codexRoots(homeDirectory: homeDirectory, codexHome: codexHome),
            cutoff: monthStart, monthString: monthString, stats: &stats
        )
        // 2-b) 안티그래비티(v0.3.12). 스캐너 전체가 CheckAntigravityUsage.swift 에 있고 여기서는 **상태를 건네고 합계를 받을 뿐**이다.
        //   월/일 경계는 그쪽도 이 파일의 monthBounds/dayBounds 를 부른다 — 두 소스가 각자 KST 캘린더를 만들면
        //   언젠가 월 경계가 하루 어긋나 잔디와 월 합계가 갈린다. 실패(디렉터리 없음 = agy 미설치)는 빈 합계이고 비용도 0 이다.
        let antigravity = AntigravityUsageScanner.update(
            states: &cache.antigravityFileStates,
            conversationsDirectory: AntigravityUsageScanner.conversationsDirectory(homeDirectory: homeDirectory),
            now: now
        )
        stats.antigravityFilesStatted = antigravity.stats.filesStatted
        stats.antigravityFilesRead = antigravity.stats.filesRead
        stats.antigravityRowsIngested = antigravity.stats.rowsIngested
        stats.antigravityRowsRejected = antigravity.stats.rowsRejected
        stats.antigravityOpenFailures = antigravity.stats.openFailures
        stats.antigravityQueryFailures = antigravity.stats.queryFailures
        stats.antigravityImmutableReads = antigravity.stats.immutableReads
        // '못 읽은 파일이 있는데 집계가 0' = 이 기기의 안티그래비티가 통째로 빠졌다. 실패 수만으로는 이 구분이 안 된다
        // (파일 열 개 중 하나가 잠겨도 openFailures 는 1 이지만 집계는 멀쩡하다). 스토어가 이 플래그를 로그로 흘린다.
        stats.antigravityBlind = antigravity.stats.readFailures > 0 && antigravity.totals.isEmpty
        // 상태가 바뀌었으면 **핫 파일**이 더러워진 것이다(엔트리 맵과 무관) — 저장 대상 표시를 Claude/Codex 와 공유한다.
        if antigravity.stats.statesChanged { stats.statesChanged = true }

        // 2-c) 접기(12-18): 오늘 0시(KST) − claudeFoldAfterDays 보다 오래된 Claude 엔트리를 그 날의 합 + 키로 옮긴다.
        //   이번 스캔이 넣은 엔트리까지 다 모인 **뒤에** 접는다(같은 스캔의 스트리밍 스냅샷이 max-output 으로 먼저 정리되게).
        //   합계는 아래 totals 가 살아 있는 엔트리 + 접힌 날을 함께 더하므로 접기 전과 같다.
        if let foldBefore = kstCalendar.date(byAdding: .day, value: -claudeFoldAfterDays, to: dayBounds(now: now).start),
           foldBefore > window.retentionStart {
            foldClaude(
                &cache, beforeTs14: ts14(from: foldBefore),
                buckets: kstDayBuckets(start: window.retentionStart, end: foldBefore), stats: &stats
            )
        }

        // 3) 합계 재계산(엔트리 맵 현재-월 필터 + codex 파일상태 monthKey==현재월 필터). 일별 맵은 같은 순회에서 만들고
        //    (Claude 는 창 안 전부, Codex 는 현재 월) 오늘분은 두 맵의 오늘 키 합으로 파생한다.
        var usage = totals(
            cache, month: monthString,
            monthStartTs14: monthStartTs14, monthEndTs14: monthEndTs14, windowStartTs14: windowStartTs14,
            dayBuckets: dayBuckets, todayDate: todayDate,
            utcRetainFrom: utcRetainFromKey(monthString: monthString)
        )
        usage.windowStart = window.startKey
        usage.claudeCompleteFrom = claudeCompleteFromKey(oldestMtimeMicros: oldestClaudeMtime, now: now)
        // 안티그래비티는 `totals(...)` 안이 아니라 여기서 얹는다: 그 함수는 캐시의 Claude 엔트리·Codex 상태만 보고
        // 순수하게 합을 내는 자리이고, 안티그래비티 합은 위 스캐너가 자기 상태에서 이미 만들어 돌려줬다(두 번 세지 않는다).
        // ★ `usage.total` 과 `usage.todayTotal` 은 **건드리지 않는다** — 둘 다 서버가 '옛 표와 같은 단위'로 읽는 값이다
        //   (total 주석 · 오늘치는 서버에서 fork_safe/tail_factor 축소를 타므로 섞으면 근거 없이 깎인다).
        usage.antigravityInput = antigravity.totals.input
        usage.antigravityOutput = antigravity.totals.output
        usage.antigravityThinking = antigravity.totals.thinking
        usage.antigravityCacheRead = antigravity.totals.cacheRead
        usage.antigravityDaily = antigravity.totals.daily
        return Result(cache: cache, usage: usage, stats: stats)
    }

    /// Codex rollout 루트 두 곳. `sessions/YYYY/MM/DD/rollout-*.jsonl`(진행 중) 과 `archived_sessions/rollout-*.jsonl`(보관 — 평면
    /// 디렉터리). Codex CLI 는 채팅을 보관하면 파일을 `std::fs::rename` 으로 후자로 **옮기고**(mtime 보존), v0.2.40 까지의 스캐너는
    /// 전자만 봐서 옮겨진 파일의 이번 달 기여를 "사라진 파일"로 지웠다(issue #6 의 46% 과소집계). 파일 수 0 인 루트는
    /// 열거자가 아무것도 내지 않아 비용 0 이다.
    ///
    /// v0.3.15: home 이 여럿일 수 있다(codexHomes — Orca). 반환은 home 마다 `[sessions, archived_sessions]` 쌍을 home 순서로
    /// 평탄화한 것이고, Orca 폴더가 없으면 종전과 **정확히 같은** 두 원소다. 쌍 모양을 compressedTwinCandidates·
    /// dedupeCodexAliases 가 전제한다(인덱스 / 2 = home 순위).
    package static func codexRoots(homeDirectory: URL, codexHome: URL?) -> [URL] {
        codexHomes(homeDirectory: homeDirectory, codexHome: codexHome).flatMap { base in
            [
                base.appendingPathComponent("sessions", isDirectory: true),
                base.appendingPathComponent("archived_sessions", isDirectory: true)
            ]
        }
    }

    /// Orca(stablyai/orca) 의 macOS userData 폴더. 반드시 `homeDirectory` 에서 파생한다 — 테스트는 임시 홈으로 돈다.
    package static func orcaUserDataDirectory(homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent("Library/Application Support/orca", isDirectory: true)
    }

    /// 스캔할 Codex home 목록(v0.3.15). **순서가 곧 순위**다(dedupeCodexAliases 의 정본 선택 2순위).
    ///   0: `codexHome ?? ~/.codex` — 로그인 셸 CODEX_HOME 또는 기본 home(없어도 넣는다 — 열거 비용 0, 종전 동작).
    ///   1: Orca 공유 런타임 미러 `orca/codex-runtime-home/home`(있을 때만).
    ///   2…: Orca 계정별 home `orca/codex-accounts/<id>/home`(이름순, 있을 때만).
    /// 왜(2026-09-13 실측): Orca 에 Codex 계정을 연동하면 Codex 가 그 계정 home 을 CODEX_HOME 으로 받아 **거기에만** rollout 을
    /// 쓴다 — 계정 사용량은 올라오는데 로컬 Codex 가 0 으로 잡힌 사용자의 원인이었다(`~/.codex/sessions` 는 9월 0개).
    /// 레인 셋은 Orca 자체 사용량 스캐너(`codex-session-file-discovery.ts`)가 읽는 것과 같다.
    /// `<id>` 나 `home` 이 심볼릭 링크면 제외한다 — Orca 도 리다이렉트된 루트를 거부한다(무관한 거대 트리를 훑지 않게).
    /// 정규 경로가 같은 home 은 한 번만 넣는다 — CODEX_HOME 이 Orca 계정 home 을 가리키면 같은 트리를 두 번 연다.
    package static func codexHomes(homeDirectory: URL, codexHome: URL?) -> [URL] {
        var candidates = [codexHome ?? homeDirectory.appendingPathComponent(".codex", isDirectory: true)]
        let orca = orcaUserDataDirectory(homeDirectory: homeDirectory)
        let runtimeHome = orca.appendingPathComponent("codex-runtime-home/home", isDirectory: true)
        if isRealDirectory(runtimeHome) { candidates.append(runtimeHome) }
        let accountsRoot = orca.appendingPathComponent("codex-accounts", isDirectory: true)
        let ids = (try? FileManager.default.contentsOfDirectory(atPath: accountsRoot.path)) ?? []
        for id in ids.sorted() {
            let idDirectory = accountsRoot.appendingPathComponent(id, isDirectory: true)
            let home = idDirectory.appendingPathComponent("home", isDirectory: true)
            guard isRealDirectory(idDirectory), isRealDirectory(home) else { continue }
            candidates.append(home)
        }
        var seen = Set<String>()
        return candidates.filter { seen.insert(canonicalPathAllowingMissingTail($0.path)).inserted }
    }

    /// 스캔할 Claude 설정 폴더 목록(v0.3.73). 각 폴더 아래 `projects/`·`transcripts/` 를 읽는다. **순서가 곧 순위**다
    /// (같은 실제 파일이 여러 곳에 보이면 앞선 폴더의 경로로 한 번만 읽는다).
    ///   0: 로그인 셸의 `CLAUDE_CONFIG_DIR`(있을 때). Claude Code 는 이 값이 있으면 `~/.claude` 대신 여기에만 쓴다.
    ///   1: `~/.claude`(없어도 넣는다 — 열거 비용 0, 종전 동작).
    ///   2…: Orca 계정별 설정 폴더 `orca/claude-profiles/<id>/home`(이름순). Orca 는 연동 계정마다 이 폴더를 CLAUDE_CONFIG_DIR 로
    ///       띄우고 보통 `projects` 를 `~/.claude/projects` 로 링크하지만, 링크 전 판·링크 실패면 기록이 여기 진짜 폴더로 남는다.
    ///   …: Claude 데스크톱 앱의 로컬 에이전트 모드 `Claude/local-agent-mode-sessions/<a>/<b>/<세션>/.claude`(깊이 고정).
    /// 왜(2026-11-03): 셸에 CLAUDE_CONFIG_DIR 를 건 사용자의 Claude 가 통째로 0 이었다. 사람마다 위치가 달라 기기가 스스로 찾는다.
    /// 홈 전체를 뒤지지 않는다 — 알려진 자리만 본다(느리고, 볼 필요가 없는 사적인 폴더까지 훑게 된다).
    /// `<id>`·세션 폴더가 심볼릭 링크면 넣지 않는다(무관한 큰 트리를 따라가지 않게). 실제 경로가 같은 폴더는 한 번만 넣는다.
    package static func claudeHomes(homeDirectory: URL, claudeConfigDir: URL?) -> [URL] {
        var candidates: [URL] = []
        if let claudeConfigDir { candidates.append(claudeConfigDir) }
        candidates.append(homeDirectory.appendingPathComponent(".claude", isDirectory: true))
        let profilesRoot = orcaUserDataDirectory(homeDirectory: homeDirectory)
            .appendingPathComponent("claude-profiles", isDirectory: true)
        for id in ((try? FileManager.default.contentsOfDirectory(atPath: profilesRoot.path)) ?? []).sorted() {
            let idDirectory = profilesRoot.appendingPathComponent(id, isDirectory: true)
            let home = idDirectory.appendingPathComponent("home", isDirectory: true)
            guard isRealDirectory(idDirectory), isRealDirectory(home) else { continue }
            candidates.append(home)
        }
        candidates += claudeDesktopAgentHomes(homeDirectory: homeDirectory)
        var seen = Set<String>()
        return candidates.filter { seen.insert(canonicalPathAllowingMissingTail($0.path)).inserted }
    }

    /// Claude 데스크톱 앱 로컬 에이전트 모드의 세션별 설정 폴더(v0.3.73, 2026-11-03 이 맥 실측 모양:
    /// `~/Library/Application Support/Claude/local-agent-mode-sessions/<계정>/<조직>/local_<세션>/.claude/projects/…`).
    /// 깊이를 고정해 세 단계만 내려간다. 각 단계가 진짜 폴더일 때만.
    package static func claudeDesktopAgentHomes(homeDirectory: URL) -> [URL] {
        let root = homeDirectory.appendingPathComponent(
            "Library/Application Support/Claude/local-agent-mode-sessions", isDirectory: true
        )
        func children(_ url: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted()
                .map { url.appendingPathComponent($0, isDirectory: true) }
                .filter(isRealDirectory)
        }
        var out: [URL] = []
        for a in children(root) {
            for b in children(a) {
                for session in children(b) {
                    let home = session.appendingPathComponent(".claude", isDirectory: true)
                    if isRealDirectory(home) { out.append(home) }
                }
            }
        }
        return out
    }

    /// 심볼릭 링크가 **아닌** 디렉터리인가. attributesOfItem 은 링크를 따라가지 않는다(링크 자체면 .typeSymbolicLink).
    private static func isRealDirectory(_ url: URL) -> Bool {
        let type = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
        return type == .typeDirectory
    }

    /// 존재하는 가장 긴 조상까지 realpath 로 정규화하고 남은 꼬리를 붙인다. 열거자가 준 경로(`/private/var/…`)와 홈에서 만든
    /// 루트(`/var/…`)를 같은 모양으로 맞추려는 것이고, 이미 지워진 파일 경로(정리 규칙의 후보)에도 쓸 수 있다.
    package static func canonicalPathAllowingMissingTail(_ path: String) -> String {
        var head = path
        var tail: [String] = []
        while !head.isEmpty {
            if let raw = realpath(head, nil) {
                let resolved = String(cString: raw)
                free(raw)
                guard !tail.isEmpty else { return resolved }
                let joined = tail.reversed().joined(separator: "/")
                return resolved.hasSuffix("/") ? resolved + joined : resolved + "/" + joined
            }
            if head == "/" { break }
            tail.append((head as NSString).lastPathComponent)
            head = (head as NSString).deletingLastPathComponent
        }
        return path
    }

    /// path 가 속한 home 의 순위(= 가장 긴 접두 루트의 인덱스 / 2). canonicalRoots 는 codexRoots 를 정규화한 것. 없으면 nil.
    package static func codexHomeIndex(for path: String, canonicalRoots: [String]) -> Int? {
        let p = canonicalPathAllowingMissingTail(path)
        var best: (index: Int, length: Int)?
        for (i, root) in canonicalRoots.enumerated() where p.hasPrefix(root + "/") {
            if best == nil || root.count > best!.length { best = (i, root.count) }
        }
        return best.map { $0.index / 2 }
    }

    /// home 간 별칭 제거(v0.3.15). Orca 는 같은 rollout 을 여러 home 에 **하드링크**로 걸고(session bridge: ~/.codex → 런타임 미러,
    /// backfill: 미러 → ~/.codex) 교차 볼륨이면 **복사**한다. 경로 기준인 이 스캐너가 그대로 읽으면 그 세션이 home 수만큼 더해진다.
    ///
    /// 규칙: **파일명**으로 묶는다 — 이름(`rollout-<시각>-<세션 UUID>.jsonl`)에 세션 UUID 가 있어 서로 다른 세션이 같은 이름일 수
    /// 없고, 포크는 새 UUID 를 받으며, Orca 는 이름을 보존한다. 그룹 원소가 **서로 다른 home** 에서 왔을 때만 정본 home 하나를
    /// 고르고, 나머지 home 의 원소를 별칭으로 뺀다. 같은 home 안의 동명(sessions↔archived 보관 rename 경합)은 건드리지 않는다 —
    /// 그건 scanCodexFiles 의 nameCounts/seenPaths 규칙 몫이다(정본 home 의 원소는 전부 남긴다).
    /// 정본: (1) 크기 최대 — 복사본 중 이어 쓰인 쪽이 실사용을 담는다(하드링크는 크기가 늘 같다) (2) home 순위(codexHomes 순서)
    /// (3) 경로 사전순.
    /// 한계: 복사본 양쪽이 갈라져 **둘 다** 자라면 작은 쪽의 꼬리는 버려진다(드문 옛 bridge 경우 — 두 배로 세는 것보다 낫다).
    ///
    /// aliasPaths 는 정리 규칙이 **지워야 할** 상태 키다: 정본이 바뀌면 옛 정본 파일은 여전히 존재하므로 fileExists 로 살아남아
    /// 새 정본 상태와 함께 두 배가 된다. 이름이 겹치는 그룹이 없으면 경로 정규화(realpath)를 한 번도 하지 않는다.
    package static func dedupeCodexAliases(
        _ files: [(url: URL, size: Int, mtimeMicros: Int)], roots: [URL]
    ) -> (kept: [(url: URL, size: Int, mtimeMicros: Int)], aliasPaths: Set<String>) {
        var groups: [String: [Int]] = [:]
        for (i, f) in files.enumerated() { groups[f.url.lastPathComponent, default: []].append(i) }
        var canonicalRoots: [String]?
        var dropped = Set<Int>()
        var aliasPaths = Set<String>()
        for members in groups.values where members.count > 1 {
            let canon = canonicalRoots ?? roots.map { canonicalPathAllowingMissingTail($0.path) }
            canonicalRoots = canon
            let homeOf = members.map { codexHomeIndex(for: files[$0].url.path, canonicalRoots: canon) ?? Int.max }
            guard Set(homeOf).count > 1 else { continue }
            var best = 0
            for k in 1..<members.count {
                let a = files[members[k]], b = files[members[best]]
                if a.size != b.size {
                    if a.size > b.size { best = k }
                } else if homeOf[k] != homeOf[best] {
                    if homeOf[k] < homeOf[best] { best = k }
                } else if a.url.path < b.url.path {
                    best = k
                }
            }
            for k in members.indices where homeOf[k] != homeOf[best] {
                dropped.insert(members[k])
                aliasPaths.insert(files[members[k]].url.path)
            }
        }
        guard !dropped.isEmpty else { return (files, []) }
        let kept = files.enumerated().filter { !dropped.contains($0.offset) }.map(\.element)
        return (kept, aliasPaths)
    }

    /// Claude 일별 맵의 창(v0.2.43). start = 12주 잔디 창의 첫 날(이번 주 월요일 − 12주, KST 0시 = `WorkDailyGrid.windowStart`),
    /// retentionStart = start − 48h(엔트리/파일상태 퇴거 경계 — 창 경계 straddle 의 dedupe 만 남긴다), startKey = start 의 'YYYY-MM-DD'.
    /// 잔디 창과 스캔 창이 어긋나면 잔디가 창 앞부분을 비워 보이므로 **같은 함수**(WorkDailyGrid.windowStart)를 부른다 —
    /// 계산이 갈릴 수 없게 하는 것이 요건이고, 테스트가 그 동치를 한 번 더 못 박는다. 그 함수가 nil 이면(달력 실패) 월 시작으로 후퇴한다.
    package static func windowBounds(now: Date) -> (start: Date, retentionStart: Date, startKey: String) {
        let start = WorkDailyGrid.windowStart(now: now) ?? monthBounds(now: now).start
        return (start, start.addingTimeInterval(-retentionSlack), dayBounds(now: start).date)
    }

    /// Claude Code 의 transcript 정리 기간(기본 `cleanupPeriodDays` 30일) − 1일. 가장 오래된 파일이 이보다 **오래됐을 때만** 그 날의
    /// 더 이른 파일이 이미 정리로 지워졌을 수 있다 — 그보다 젊으면 정리가 닿은 파일이 없으므로 로그는 온전하다.
    package static let claudeCleanupFloorSeconds: TimeInterval = 29 * 86_400

    /// 이 기기의 Claude 로그가 온전한 첫 날(TokenUsageMonthly.claudeCompleteFrom). 파일이 하나도 없으면 빈 문자열(제한 없음).
    ///
    /// 하한은 **정리가 그 날의 더 이른 파일을 지웠을 수 있을 때만** 세운다: 가장 오래된 transcript mtime 이 now − 29일 보다 오래됐으면
    /// 그 KST 일자의 **다음 날**(그 날 자체는 더 이른 파일이 지워졌을 수 있어 부분값), 그보다 젊으면 빈 문자열.
    /// v0.2.43 초안은 조건 없이 언제나 +1일을 돌려, 가장 오래된 파일이 **오늘** 만들어진 경우(첫 설치일 · 30일 공백 뒤 첫 날 ·
    /// `claude -c` 로 한 파일만 이어 쓰는 사용자)에 오늘 Claude 일별을 업로드에서 영구히 뺐다(코드 리뷰 P1 — v0.2.42 는 올렸으므로 회귀).
    /// 정리가 닿지 않은 파일에 하한을 세울 이유가 없다.
    package static func claudeCompleteFromKey(oldestMtimeMicros: Int?, now: Date) -> String {
        guard let oldestMtimeMicros else { return "" }
        let oldest = Date(timeIntervalSince1970: TimeInterval(oldestMtimeMicros) / 1_000_000)
        guard now.timeIntervalSince(oldest) >= claudeCleanupFloorSeconds else { return "" }
        return dayBounds(now: dayBounds(now: oldest).end).date
    }

    /// [start, end) 의 KST 일 버킷: (그 날 0시의 UTC ts14, 'YYYY-MM-DD') 오름차순. Claude 엔트리의 ts14 를 일자로 가르는 데 쓴다 —
    /// 엔트리마다 Calendar 를 부르지 않고(3만 건), 최대 ~100개 경계를 이진 탐색한다. 마지막 원소의 상한은 end 다.
    package static func kstDayBuckets(start: Date, end: Date) -> [(startTs14: Int, key: String)] {
        var out: [(startTs14: Int, key: String)] = []
        var day = start
        while day < end {
            out.append((ts14(from: day), dayBounds(now: day).date))
            guard let next = kstCalendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }

    // MARK: Claude Code

    /// ~/.claude/projects/**/*.jsonl + ~/.claude/transcripts/**/*.jsonl. type=="assistant" + usage 라인을 (message.id, requestId) 로 글로벌 dedupe.
    /// 반환: projects 루트에서 프리필터를 통과한 파일 중 가장 오래된 mtime(마이크로초) — 로그 완전성 하한(claudeCompleteFromKey)의 재료. 없으면 nil.
    ///
    /// transcripts(v0.3.15): Orca 자체 Claude 사용량 스캐너(`transcript-file-discovery.ts`)가 projects 와 함께 같은 파서로 읽는
    /// 루트다. 엔트리 dedupe 가 전역 키라 두 루트에 같은 메시지가 있어도 한 번만 계상된다. (Orca 는 macOS 에서 관리 계정도
    /// CLAUDE_CONFIG_DIR 를 바꾸지 않아 대화 기록 자체는 projects 에 남는다.)
    /// **완전성 하한은 projects 파일로만 잰다** — 그 하한의 근거가 Claude Code 의 transcript 정리 주기(cleanupPeriodDays)인데
    /// transcripts 는 그 주기를 따른다는 보장이 없다. 오래 남은 transcripts 파일이 섞이면 하한이 늦춰져 일별 업로드에서
    /// 멀쩡한 날들이 빠진다.
    @discardableResult
    private static func scanClaude(
        _ cache: inout TokenUsageCache, homes: [URL], cutoff: Date, evictTs14: Int, stats: inout Stats
    ) -> Int? {
        let isJSONL: (URL) -> Bool = { $0.pathExtension == "jsonl" }
        // 워크/stat 는 클로저 밖에서(엔트리 맵을 캡처하는 tail 클로저와 배타적 접근이 겹치지 않게).
        // v0.3.73: 폴더가 여럿이다(claudeHomes). 폴더마다 projects 를 먼저, transcripts 를 나중에 모은다.
        // 같은 루트(실제 경로)는 한 번만 연다 — Orca 계정 폴더의 projects 가 ~/.claude/projects 로 링크돼 있으면 같은 트리다.
        var seenRoots = Set<String>()
        var projectRootsListed: [String] = []
        var projectFiles: [(url: URL, size: Int, mtimeMicros: Int)] = []
        var transcriptFiles: [(url: URL, size: Int, mtimeMicros: Int)] = []
        for home in homes {
            for (name, isProjects) in [("projects", true), ("transcripts", false)] {
                let root = home.appendingPathComponent(name, isDirectory: true)
                let canonical = canonicalPathAllowingMissingTail(root.path)
                guard seenRoots.insert(canonical).inserted else { continue }
                // 루트 자체가 심볼릭 링크면(설정 폴더의 projects → ~/.claude/projects) 열거자가 들어가지 않는다 — 실제 경로로 연다.
                // 그러지 않으면 실제 경로가 '본 루트'로 찍혀 원래 자리에서도 건너뛰어 그 기록이 통째로 0 이 된다(시험이 잡은 결함).
                // 링크가 아닌 루트는 종전 경로 그대로 연다(파일 상태 키가 바뀌어 전부 다시 읽는 일을 막는다).
                let isLink = (try? FileManager.default.attributesOfItem(atPath: root.path))?[.type] as? FileAttributeType
                    == .typeSymbolicLink
                // projects 는 Claude Code 배치만 내려간다(`sessionDirsOnly` — 12-20): 프로젝트 폴더 바로 아래의 파일과 세션 폴더(UUID 이름)만.
                // 이 맥처럼 작업 사본을 `~/.claude/projects/<프로젝트>/<작업>/` 에 두면 그 안(.git·.build·시험 자료)까지 70만 항목을
                // 스캔마다 훑고(3.5초), 시험 자료의 가짜 assistant 줄을 토큰으로 셌다(12-20 대표 맥 캐시에서 23건 · 약 200만).
                // transcripts(Orca) 는 배치 약속이 없어 그대로 다 훑는다.
                var skippedDirs = 0
                let listedRoot = isLink ? URL(fileURLWithPath: canonical, isDirectory: true) : root
                let found = recentFiles(
                    under: listedRoot, cutoff: cutoff, matching: isJSONL,
                    sessionDirsOnly: isProjects, skippedDirs: &skippedDirs
                )
                stats.claudeDirsSkipped += skippedDirs
                if isProjects { projectRootsListed.append(listedRoot.path) }
                if isProjects { projectFiles += found } else { transcriptFiles += found }
            }
        }
        // 건너뛴 폴더 안 파일의 옛 상태를 지금 버린다(12-20). 상태는 mtime 으로만 퇴거돼 그대로 두면 12주 가까이 남는다
        // (대표 맥: 상태 2만 349개 중 7,197개 · state 파일의 38%). 버려도 숫자는 그대로다 — 엔트리는 키로 남고,
        // 그 파일을 다시 보게 되면(규칙이 바뀌면) 처음부터 읽어도 전역 키 dedupe 가 두 번 세지 않는다.
        if !projectRootsListed.isEmpty {
            let before = cache.claudeFileStates.count
            cache.claudeFileStates = cache.claudeFileStates.filter {
                !isOutsideClaudeSessionLayout(path: $0.key, projectRoots: projectRootsListed)
            }
            if cache.claudeFileStates.count != before { stats.statesChanged = true }
        }
        // ★ 두 배 집계 방지 1단: 같은 실제 파일(심볼릭 링크로 다른 경로에 보이는 것)은 처음 본 경로로 한 번만 읽는다.
        //   2단은 엔트리 키((message.id, requestId) 전역 dedupe) — 하드링크·복사본이 남아도 한 번만 계상된다.
        var seenFiles = Set<String>()
        func unique(_ list: [(url: URL, size: Int, mtimeMicros: Int)]) -> [(url: URL, size: Int, mtimeMicros: Int)] {
            list.filter { f in
                let fresh = seenFiles.insert(canonicalPathAllowingMissingTail(f.url.path)).inserted
                if !fresh { stats.claudeAliasFilesSkipped += 1 }
                return fresh
            }
        }
        projectFiles = unique(projectFiles)
        let files = projectFiles + unique(transcriptFiles)
        let oldestMtime = projectFiles.map(\.mtimeMicros).min()
        for f in files {
            stats.claudeFilesStatted += 1
            let path = f.url.path
            let prior = cache.claudeFileStates[path]
            // 무변경(크기·mtime 동일) → 재읽기 0.
            if let p = prior, p.size == f.size, p.mtimeMicros == f.mtimeMicros { continue }
            // 성장(append)이면 이어읽기, 그 외(신규/축소/mtime 역행)면 전체 재파싱(오프셋 0).
            let startOffset: Int
            if let p = prior, f.size >= p.size, f.mtimeMicros >= p.mtimeMicros {
                startOffset = p.consumedOffset
            } else {
                startOffset = 0
            }
            var entriesTouched = false
            guard let read = readTail(at: f.url, from: startOffset, { line in
                ingestClaudeLine(line, into: &cache, evictTs14: evictTs14, changed: &entriesTouched)
            }) else { continue }
            stats.claudeFilesRead += 1
            stats.claudeBytesRead += read.bytesRead
            cache.claudeFileStates[path] = FileProgress(
                size: f.size, mtimeMicros: f.mtimeMicros, consumedOffset: read.consumedOffset
            )
            stats.statesChanged = true
            if entriesTouched { stats.entriesChanged = true }
        }
        return oldestMtime
    }

    /// 한 Claude 라인을 파싱해 dedupe 키로 엔트리 맵에 넣는다(포크 복제는 같은 키라 한 번만 계상).
    /// changed 는 엔트리 맵이 실제로 바뀌었을 때만 true 로 세운다(같은 값 재관측은 무변경).
    private static func ingestClaudeLine(
        _ line: UnsafeRawBufferPointer, into cache: inout TokenUsageCache, evictTs14: Int, changed: inout Bool
    ) {
        // 프리체크: "usage"(assistant 라인에만) → "assistant". 둘 다 있어야 디코드(대다수 라인 조기 배제).
        guard contains(line, usagePattern), contains(line, assistantPattern) else { return }
        // 라인마다 autoreleasepool: JSONSerialization 이 만드는 브리지 임시 객체(수 KB content 문자열 포함)를 그 라인
        // 안에서 돌려준다. 첫 스캔은 유틸리티 태스크에서 수십~수백 MB 를 연달아 파싱하므로, 풀 없이는 풀이 언제 비워지느냐가
        // peak footprint 를 정한다(v0.2.37 실측 peak 405MB). 프리체크를 통과한 라인에만 씌워 비용을 매칭 라인으로 한정한다.
        autoreleasepool {
            guard let base = line.baseAddress,
                  // 복사 없이 라인 버퍼를 그대로 파서에 넘긴다(파서는 동기·읽기 전용이라 수명이 이 호출 안에서 끝난다).
                  let object = try? JSONSerialization.jsonObject(
                      with: Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base), count: line.count, deallocator: .none)
                  ) as? [String: Any],
                  object["type"] as? String == "assistant",
                  let timestamp = object["timestamp"] as? String,
                  let message = object["message"] as? [String: Any],
                  let usageObject = message["usage"] as? [String: Any],
                  let ts = ts14(fromTimestampPrefix: timestamp)
            else { return }
            // 보관 하한(12주 창 시작 − 48h, v0.2.43) 밖은 아예 저장하지 않는다 — 엔트리 맵을 창 + straddle 규모로 유지. 합계 창 필터는 별도(현재 월).
            guard ts >= evictTs14 else { return }
            let key = ClaudeEntryKey(
                messageID: message["id"] as? String ?? "", requestID: object["requestId"] as? String ?? ""
            )
            // 접힌 키(12-18)가 다시 적힌 레코드는 이미 그 날 합에 들어 있다 — 살아 있는 맵에 새로 넣으면 두 번 센다.
            if !cache.claudeFrozenDays.isEmpty, cache.claudeEntries[key] == nil,
               cache.claudeFrozenDays.containsFrozenKey(key.hi) {
                return
            }
            ingest(
                key: key, ts: ts, usageObject: usageObject, into: &cache.claudeEntries, changed: &changed
            )
        }
    }

    /// 엔트리 맵 갱신 규칙(max-output wins · max-ts 유지). 파싱과 분리해 autoreleasepool 안을 짧게 유지한다.
    private static func ingest(
        key: ClaudeEntryKey, ts: Int, usageObject: [String: Any],
        into entries: inout [ClaudeEntryKey: ClaudeEntry], changed: inout Bool
    ) {
        // "키별로 output_tokens 최대치 채택"(max-output wins, 같으면 기존 유지). 한 assistant 메시지는 스트리밍 중
        // 같은 (id,requestId)로 여러 번 기록되며 이 중복 라인들은 진행 스냅샷이라 output_tokens 가 점증한다
        // (실측: [2,2,688], [7,7,7,7,343] — 마지막이 그 요청의 최종값). 따라서 "첫 값 채택"은 출력을 ~3.67배
        // 과소집계한다(실측 오라클: output 35.86M vs 첫값 9.77M). 최종 스냅샷의 값이 최종 진실이므로 최대 output
        // 라인의 input/cacheRead/cacheCreation·ts14 도 함께 그 레코드로 교체한다.
        // last-wins 가 아니라 max-output wins 인 이유: 파일 간 순서(포크 복제)와 증분 갱신(이어읽기) 순서에
        // 무관하게 결정적이다 — 어느 순서로 들어와도 최대 output 이 이기므로 결과가 같다.
        // (증분 일관: 1차에 [output=2]를 캐시에 넣었어도 다음 tail 에서 같은 키 [output=688]을 만나면 교체된다.)
        let output = intField(usageObject["output_tokens"])
        // 월/퇴거 판정 ts 는 이 키에서 '관측한 최대 ts14'를 유지한다(max-output 이 이긴 레코드의 ts 가 아니라).
        // 트레이드오프: max-output 값이 지난달 라인에서 왔더라도, 같은 키의 더 최신 라인이 이번달이면 그 값을 이번달로
        // 계상한다(드문 reverse-straddle 에서 소폭 과다). 지난달 옛 스냅샷이 이번달 키를 통째로 탈락시키는
        // 과소집계보다 안전한 쪽을 택한다. 어느 순서로 들어와도 max(output)·max(ts) 라 결과는 결정적이다.
        if var existing = entries[key] {
            let windowTs14 = max(existing.ts14, ts)
            if existing.output >= output {
                // output 은 안 바뀌어도 더 최신 라인을 봤으면 월 판정 ts 만 끌어올린다(대입만, 값은 유지).
                if windowTs14 != existing.ts14 {
                    existing.ts14 = windowTs14
                    entries[key] = existing
                    changed = true
                }
                return
            }
            // max-output 교체: 값(input/cache 포함)은 이 레코드로, 월 판정 ts 는 관측 최대치로.
            entries[key] = ClaudeEntry(
                ts14: windowTs14,
                input: intField(usageObject["input_tokens"]),
                output: output,
                cacheRead: intField(usageObject["cache_read_input_tokens"]),
                cacheCreation: intField(usageObject["cache_creation_input_tokens"])
            )
            changed = true
            return
        }
        entries[key] = ClaudeEntry(
            ts14: ts,
            input: intField(usageObject["input_tokens"]),
            output: output,
            cacheRead: intField(usageObject["cache_read_input_tokens"]),
            cacheCreation: intField(usageObject["cache_creation_input_tokens"])
        )
        changed = true
    }

    // MARK: Codex

    /// `<codexHome>/sessions/**/rollout-*.jsonl` + `<codexHome>/archived_sessions/rollout-*.jsonl`. 각 파일을 줄 단위로
    /// 이어읽으며 token_count 이벤트마다 delta 를 그 이벤트의 timestamp(→KST) 월/일에 귀속한다.
    /// delta 는 **필드별**(input_tokens(캐시 포함)·output_tokens·cached_input_tokens 각각) `max(0, cum − 기준선)`.
    /// **오프셋 0 부터 새로 파싱할 때 그 파일의 첫 유효 이벤트는 델타를 만들지 않고 기준선만 세운다**(그 누적치는
    /// 직전 세션에서 이어받은 카운터지 이번에 쓴 양이 아니다 — 근거는 CodexFileProgress 주석의 프로덕션 실측).
    /// info null·total 결손·timestamp 파싱 실패 이벤트는 건너뛰되 기준선을 갱신하지 않는다 — 건너뛴 토큰은 다음
    /// 유효 이벤트의 delta 에 자연 흡수(유실 없음). 누적이 줄면 max(0,…) 로 클램프(리셋 방어). 월 롤오버 시 월 기여·일별 맵 리셋.
    /// **포크 파일의 복사 구간은 기준선만 갱신하고 델타를 내지 않는다**(v0.2.43, CodexForkRule — 자기 session_meta 시각 + 5초 안의 이벤트).
    private static func scanCodex(
        _ cache: inout TokenUsageCache, roots: [URL], cutoff: Date,
        monthString: String, stats: inout Stats
    ) {
        let listed = roots.flatMap { root in
            recentFiles(
                under: root, cutoff: cutoff,
                matching: { $0.lastPathComponent.hasPrefix("rollout-") && $0.pathExtension == "jsonl" }
            )
        }
        // v0.3.15: home 이 여럿(Orca)이면 같은 세션이 home 마다 하드링크/복사로 놓인다 — 별칭을 빼고 넘긴다(dedupeCodexAliases).
        let deduped = dedupeCodexAliases(listed, roots: roots)
        stats.codexAliasFilesSkipped += listed.count - deduped.kept.count
        scanCodexFiles(
            &cache, files: deduped.kept, roots: roots, monthString: monthString,
            aliasPaths: deduped.aliasPaths, stats: &stats
        )
    }

    /// 열거된 파일 목록으로 codex 상태를 갱신한다(열거와 분리한 이유: 테스트가 "열거 뒤 옮겨진 파일" — 목록엔 있는데 읽을 수
    /// 없는 경로 — 를 손으로 만든 목록으로 재현할 수 있게. 실제 순회에선 두 루트를 차례로 열거하는 사이에 보관(rename)이
    /// 일어나면 정확히 그 모양이 된다).
    package static func scanCodexFiles(
        _ cache: inout TokenUsageCache, files: [(url: URL, size: Int, mtimeMicros: Int)], roots: [URL],
        monthString: String, utcRetainFrom: String? = nil, aliasPaths: Set<String> = [], stats: inout Stats
    ) {
        // UTC 일별 맵의 보존 하한(v0.2.43): 전월 마지막 UTC 일까지 남긴다. 테스트가 달리 주지 않으면 월키에서 계산한다.
        let utcRetainFrom = utcRetainFrom ?? utcRetainFromKey(monthString: monthString)
        // 이번 순회에서 **실제로 확인한** 경로(무변경 스킵 또는 읽기 성공). 아래 "사라진 파일 정리"가 이 집합을 쓴다.
        // 열거 직후가 아니라 읽기 성공 뒤에 넣는 것이 요건이다(리뷰 P2): 열거와 읽기 사이에 보관(rename)된 파일은 옛 경로 읽기가
        // 실패해 옛 상태가 그대로 남는데, 그것을 '본 것'으로 치면 정리를 건너뛰어 새 경로 상태와 함께 **정확히 두 배**로 잡히고
        // 배경 경로에선 그 값이 곧바로 업로드된다. 읽기 실패 경로는 정리 규칙(존재 확인 → .zst 확인)에 그대로 맡긴다.
        //
        // 무변경 스킵 분기는 파일을 열지 않으므로 '읽기 실패'가 없다 — 그런데 보관은 mtime 을 보존하는 rename 이라 열거가 준
        // stat 은 옛 상태와 **같다**(= 그 분기를 탄다). 그래서 같은 이름이 두 루트 목록에 함께 있으면(rollout 이름에 UUID 가 있어
        // 정상 상태에선 있을 수 없다) 한쪽은 열거 뒤 옮겨진 낡은 항목이다 — 그 경우에만 존재를 확인하고 없으면 seen 으로 치지
        // 않는다(정리 규칙이 지운다). 평상시엔 이름 집계 한 번뿐이라 stat 이 늘지 않는다.
        var seenPaths = Set<String>()
        var nameCounts: [String: Int] = [:]
        for f in files { nameCounts[f.url.lastPathComponent, default: 0] += 1 }
        for f in files {
            stats.codexFilesStatted += 1
            let path = f.url.path
            let prior = cache.codexFileStates[path]

            // 파일별 상태 시작값. 이어읽기면 직전 상태를 잇고, 신규/축소/역행이면 처음부터(0). 월 롤오버는 키가 바뀐
            // 월 기여·일별 맵을 0/빈 맵으로 리셋하되 기준선은 유지(누적 카운터는 파일 안에서 계속 이어진다).
            var startOffset = 0
            // 델타 기준선 = 직전 유효 token_count 의 누적치 세 갈래. nil 은 "이 파일에서 아직 기준선을 본 적이 없다"로,
            // "기준선이 0이다"와 **반드시 구분해야 한다** — 그 구분이 첫 관측을 델타로 만들지 않는 규칙의 전부다.
            // (영속 필드를 새로 만들지 않는다: 캐시에는 관측된 기준선만 들어가고, 미관측 상태는 offset 0 이 표현한다.)
            var baseline: (input: Int, output: Int, cached: Int)?
            var monthInput = 0
            var monthOutput = 0
            var monthCached = 0
            var dayContrib: [String: Int] = [:]
            // UTC 축 일별 맵(v0.2.43). KST 맵과 달리 월 롤오버에 비우지 않고 보존 하한(utcRetainFrom) 아래 키만 걷어낸다.
            var dayContribUTC: [String: Int] = [:]
            // 포크 복사 구간 추적(CodexForkRule). 오프셋 0 파싱이면 파일 머리의 session_meta 에서 판정하고, 이어읽기면 캐시의 마감을
            // 물려받는다(첫 파싱이 복사 버스트 도중에 끊겼어도 남은 복사본이 계속 걸러진다).
            var fork = CodexForkTracker(startedAtZero: true, deadlineMicros: 0)
            var copyEvents = 0

            if let p = prior {
                let sameMonth = (p.monthKey == monthString)

                // 무변경(크기·mtime 동일): 파일 재읽기는 없다. 다만 월이 넘어갔으면 월 기여·일별 맵을 리셋하고 키만 갱신한다
                // (안 그러면 지난달 누적이 이번달 표시로 샌다). 월이 그대로면 완전 무변경이라 스킵(캐시 변경 없음) —
                // 일 롤오버는 더 이상 상태를 건드리지 않는다(일별 맵이 날짜를 키로 들고 있어 오늘 값이 저절로 0 이다).
                if p.size == f.size, p.mtimeMicros == f.mtimeMicros {
                    if nameCounts[f.url.lastPathComponent, default: 0] > 1, !FileManager.default.fileExists(atPath: path) {
                        continue   // 열거 뒤 다른 루트로 옮겨진 낡은 항목 — 옛 상태는 아래 정리 규칙이 지운다.
                    }
                    seenPaths.insert(path)
                    if !sameMonth {
                        cache.codexFileStates[path] = CodexFileProgress(
                            size: p.size, mtimeMicros: p.mtimeMicros, consumedOffset: p.consumedOffset,
                            prevInput: p.prevInput, prevOutput: p.prevOutput, prevCached: p.prevCached,
                            monthKey: monthString, monthInput: 0, monthOutput: 0, monthCached: 0,
                            dayContrib: [:], forkCopyDeadlineMicros: p.forkCopyDeadlineMicros,
                            // UTC 맵은 통째로 비우지 않는다 — 전월 마지막 UTC 일(이번 달 첫 9시간)은 남긴다(검토 P1).
                            dayContribUTC: p.dayContribUTC.filter { $0.key >= utcRetainFrom }
                        )
                        stats.statesChanged = true
                    }
                    continue
                }
                // 성장(append)이면 이어읽기 + 직전 상태 이월, 그 외(축소/역행)면 전체 재파싱(offset 0 + 기여/기준선 리셋).
                //
                // 압축이 풀린 파일(materialize: `.zst` → `.jsonl` 복원, `.zst` 삭제)도 이 규칙을 그대로 탄다: 되살아난 내용은
                // 압축 전과 **바이트 동일**하므로 크기가 같고 mtime 이 같거나 새롭다 → 무변경 스킵이거나 오프셋 이어읽기(새 바이트 0)
                // 라 이중 계상이 없다. 내용이 줄었거나 mtime 이 역행했다면 전체 재파싱 규칙이 맞다 — 첫 이벤트가 기준선이 되어
                // 그 파일의 이번 달 델타 합이 압축 전 값으로 재구성된다.
                if f.size >= p.size, f.mtimeMicros >= p.mtimeMicros {
                    startOffset = p.consumedOffset
                    // 이어읽기 경로: 캐시의 prev* 가 이미 유효한 기준선이다(값이 0 이어도 '관측된 0'이다).
                    // 그래서 이 경로의 동작은 첫-관측 규칙 도입으로 바뀌지 않는다.
                    // 예외는 consumedOffset == 0 뿐이다 — 완결 라인을 하나도 소비하지 못했다는 뜻이고(이벤트 라인을
                    // 읽었다면 그 줄의 개행까지 소비돼 offset > 0), 곧 기준선을 세운 적이 없다는 뜻이라 nil 로 되돌린다.
                    baseline = p.consumedOffset > 0 ? (p.prevInput, p.prevOutput, p.prevCached) : nil
                    // 이어읽기면 복사 구간 마감도 물려받는다. 아직 완결 라인을 하나도 소비하지 못한 파일(offset 0)은 처음부터 다시
                    // 읽으므로 첫 줄이 자기 메타다.
                    fork = CodexForkTracker(startedAtZero: p.consumedOffset == 0, deadlineMicros: p.forkCopyDeadlineMicros)
                    if sameMonth {
                        monthInput = p.monthInput
                        monthOutput = p.monthOutput
                        monthCached = p.monthCached
                        dayContrib = p.dayContrib
                    }
                    // UTC 맵은 월이 바뀌어도 하한 이상 키를 물려받는다(이어읽기의 새 이벤트가 그 위에 쌓인다).
                    dayContribUTC = p.dayContribUTC.filter { $0.key >= utcRetainFrom }
                }
            }

            guard let read = readTail(at: f.url, from: startOffset, { line in
                // 라인마다 autoreleasepool: JSONSerialization 이 만드는 브리지 임시 객체를 그 라인 안에서 돌려준다.
                // Claude 경로(ingestClaudeLine)는 v0.2.37 에 이미 씌웠는데 Codex 경로만 빠져 있었다 — 코덱스를
                // 많이 쓰는 사람일수록(계정 공유 사용자) 한 청크 안에서 쌓이는 양이 커진다.
                autoreleasepool {
                    // 포크 표식은 파일 머리의 session_meta 에 있다(자기 메타의 forked_from_id / 두 번째 메타 = 복사된 부모 메타).
                    // 프리체크 바이트 패턴만으로는 본문에 그 낱말이 든 메시지 라인도 걸리므로 type 으로 확정한다. 읽는 필드는
                    // type · forked_from_id/parent_thread_id 의 유무 · 라인 timestamp 뿐이고 어떤 값도 보관하지 않는다(프라이버시 규약).
                    if contains(line, CodexForkRule.sessionMetaPattern),
                       let base = line.baseAddress,
                       let object = try? JSONSerialization.jsonObject(with: Data(bytes: base, count: line.count)) as? [String: Any],
                       CodexForkRule.isSessionMeta(object) {
                        fork.observeSessionMeta(object)
                        return
                    }
                    guard contains(line, tokenCountPattern) else { return }
                    guard let base = line.baseAddress,
                          let object = try? JSONSerialization.jsonObject(with: Data(bytes: base, count: line.count)) as? [String: Any],
                          let payload = object["payload"] as? [String: Any],
                          payload["type"] as? String == "token_count",
                          let info = payload["info"] as? [String: Any],
                          let total = info["total_token_usage"] as? [String: Any]
                    else { return }   // info null·total 결손: 건너뛰되 기준선 갱신 안 함(다음 유효 이벤트가 흡수).
                    // 이벤트 timestamp(UTC ISO)를 KST 월키/일키로. 파싱 실패도 동일하게 건너뜀(기준선 불변 → 흡수).
                    guard let ts = object["timestamp"] as? String,
                          let keys = kstMonthDayKeys(fromTimestamp: ts) else { return }
                    let input = intField(total["input_tokens"])
                    let output = intField(total["output_tokens"])
                    let cached = intField(total["cached_input_tokens"])
                    // 포크 복사 구간: 부모 이력의 복사본이라 델타를 내지 않고 기준선만 갱신한다(구간 끝의 기준선 = 부모가 포크 시점까지
                    // 쓴 누적치 S → 자식 첫 이벤트의 델타 = 자식 자신의 첫 턴). 마감은 자기 session_meta 시각 + 5초(CodexForkRule 주석).
                    if fork.isCopy(eventTimestamp: ts) {
                        baseline = (input, output, cached)
                        copyEvents += 1
                        return
                    }
                    // 첫 관측(baseline == nil)은 델타를 만들지 않고 기준선만 세운다 — 그 누적치는 "카운터가 이미 거기 와
                    // 있었다"는 정보이지 이번에 쓴 양이 아니다(실측 근거는 CodexFileProgress 주석).
                    if let prev = baseline {
                        // 필드별 클램프: 누적 감소(리셋)면 그 필드만 0. 캐시는 입력의 부분집합이라 월 합계에서 따로 더하지 않는다.
                        let dIn = max(0, input - prev.input)
                        let dOut = max(0, output - prev.output)
                        let dCached = max(0, cached - prev.cached)
                        if keys.month == monthString {
                            monthInput += dIn
                            monthOutput += dOut
                            monthCached += dCached
                            // 일별 맵은 현재 월 키만 담는다(월 롤오버에 통째로 비우므로 다른 달 키가 섞이면 안 된다).
                            if dIn + dOut > 0 { dayContrib[keys.day, default: 0] += dIn + dOut }
                        }
                        // UTC 축(v0.2.43): 같은 델타를 UTC 일키로 한 번 더 쌓는다 — 월 게이트 대신 보존 하한(전월 마지막 UTC 일)으로 거른다.
                        if dIn + dOut > 0, keys.utcDay >= utcRetainFrom {
                            dayContribUTC[keys.utcDay, default: 0] += dIn + dOut
                        }
                    }
                    baseline = (input, output, cached)
                }
            }) else { continue }
            seenPaths.insert(path)
            stats.codexFilesRead += 1
            stats.codexBytesRead += read.bytesRead
            stats.codexForkCopyEvents += copyEvents

            // 기준선을 못 세운 채 끝난 파일(= 이번 읽기에서 유효 token_count 가 하나도 없었다: 헤더/히스토리만 쓰인
            // 갓 만들어진 rollout)은 **오프셋을 전진시키지 않는다.** 전진시키면 다음 이어읽기가 "관측된 기준선 0"을
            // 물려받아, 그때 처음 만나는 이벤트의 누적치 전액이 델타가 된다 — 이 커밋이 없애려는 결함이 그대로 되살아난다.
            // (baseline == nil 이면 이번 읽기는 반드시 offset 0 전체 파싱이었으므로 startOffset 도 0 이다.)
            // 비용은 그 파일이 다음에 자랐을 때 한 번 더 처음부터 읽는 것뿐이고, 크기·mtime 이 그대로면 아예 스킵된다.
            let persistedOffset = (baseline == nil) ? startOffset : read.consumedOffset
            cache.codexFileStates[path] = CodexFileProgress(
                size: f.size, mtimeMicros: f.mtimeMicros, consumedOffset: persistedOffset,
                prevInput: baseline?.input ?? 0, prevOutput: baseline?.output ?? 0, prevCached: baseline?.cached ?? 0,
                monthKey: monthString, monthInput: monthInput, monthOutput: monthOutput, monthCached: monthCached,
                dayContrib: dayContrib, forkCopyDeadlineMicros: fork.deadlineMicros, dayContribUTC: dayContribUTC
            )
            stats.statesChanged = true
        }

        // ── 사라진 파일 정리(과다계상의 실제 원인) + 압축 파일 동결(과소집계의 실제 원인) ─────────────────────
        //
        // totals() 는 캐시에 남아 있는 **모든** codex 파일 상태의 month* 를 더한다. 그런데 파일이 그 경로에서
        // 사라져도(삭제·이동) 상태는 캐시에 남는다 — evict 는 mtime 이 보관 하한보다 오래된 것만 지우므로 이번 달
        // 기여는 그 달 내내 살아남는다. 그래서 증분 값이 **전량 재파싱보다 계속 커진다.** 재현(차분 테스트):
        // 파일 하나를 다른 경로로 옮기면 옛 키와 새 키가 함께 더해져 그 파일 몫이 **정확히 두 배**가 된다.
        //
        // 판정이 정확한 이유: monthKey == 현재 월 인 상태는 마지막 갱신 때 mtime 프리필터(cutoff = 이번 달 시작)를
        // 통과한 파일이고 mtime 은 되돌지 않는다 — 그 파일이 아직 그 경로에 있다면 이번 순회에도 반드시 잡힌다.
        // 그러므로 "이번 달 키인데 이번 순회에 없다" = 그 경로에 더는 없다. 순회가 I/O 오류로 놓쳤을 가능성만
        // fileExists 로 한 번 더 확인한다(후보가 있을 때만 도는 stat 이라 평상시 비용 0).
        // 다른 달 키의 상태는 이번 달 합계에 안 들어가므로 건드리지 않는다(프리필터 밖이라 순회에도 안 잡힌다 —
        // 여기서 지우면 재개된 세션의 이어읽기 기준선을 헛되이 버린다). 그쪽은 evict 가 mtime 으로 맡는다.
        //
        // **`.zst` 가 있으면 지우지 않는다(동결).** Codex CLI 는 mtime 이 7일 넘게 안 바뀐 rollout 을 백그라운드에서
        // `rollout-….jsonl.zst` 로 zstd 압축하고 **원본 `.jsonl` 을 삭제**한다(sessions/·archived_sessions/ 둘 다;
        // codex-rs/rollout/src/compression.rs). macOS SDK 엔 zstd 디코더가 없어 `.zst` 는 읽을 수 없지만, 그 파일의
        // 이번 달 기여는 압축 전에 이미 캐시에 있다 — 지우면 그 몫이 통째로 사라지고, 압축은 7일만 지나면 일어나므로
        // 한 달 내내 누수가 생긴다(issue #6 의 46% 과소집계가 정확히 이것이었다). 그래서 `<path>.zst` 가 남아 있는 상태는
        // 그대로 두어 기여를 보존하고 더 자라지 않게 둔다(순회에 안 잡히니 갱신도 없다). 세션을 다시 이어 쓰면 Codex 가
        // `.zst` 를 풀어 `.jsonl` 로 되돌리는데(materialize; `.zst` 삭제), 그때부터는 위 이어읽기 규칙이 그대로 동작한다.
        // 월이 바뀌면 monthKey 가 어긋나 합계에서 자연 탈락하고, 보관 하한이 지나면 evict 가 mtime 으로 지운다.
        //
        // 보관(rename → archived_sessions/)으로 경로가 바뀐 파일: 옛 경로 상태는 `.jsonl` 도 `.zst` 도 없어 여기서 정리되고,
        // 새 경로는 이번 순회(두 번째 루트)에서 0 부터 파싱되며 첫 이벤트가 기준선이므로 그 파일의 이번 달 델타 합이
        // 전량 재파싱과 **같은 값**으로 재구성된다(비용은 한 번의 재읽기뿐, 이중 계상 없음 — 테스트가 증명한다).
        //
        // **이미 압축된 파일이 옮겨진 경우**(리뷰 P2, codex 소스로 확인): 보관은 `existing_rollout_path` 가 고른 물리 경로를
        // 그대로 rename 하므로 `.jsonl.zst` 는 `archived_sessions/<같은 이름>.zst` 로 가고, 보관 해제는 파일명의 날짜로
        // `sessions/YYYY/MM/DD/<같은 이름>.zst` 로 돌아온다(`rollout_file_name.rs` 가 `.zst` 를 벗겨 파싱한다). 그때 옛 경로엔
        // `.jsonl` 도 `.zst` 도 없어 옛 규칙은 상태를 지웠고 새 경로의 `.zst` 는 읽을 수 없어 그 파일 몫이 통째로 사라졌다.
        // 그래서 동결 사유에 **다른 루트의 동명 `.zst`** 도 넣는다(compressedTwinCandidates). 동명 `.jsonl` 이 다른 루트에
        // 있으면 그것은 이번 순회에 새 키로 파싱됐으니 옛 상태를 지워야 한다(안 지우면 이중 계상) — `.zst` 만 동결이다.
        let beforeStates = cache.codexFileStates.count
        // v0.3.15: 이번 순회에 실제로 읽은 파일의 이름(= 세션 UUID). 아래 동결 예외가 쓴다.
        let seenNames = Set(seenPaths.map { ($0 as NSString).lastPathComponent })
        cache.codexFileStates = cache.codexFileStates.filter { path, state in
            if state.monthKey != monthString { return true }
            // v0.3.15: 다른 home 의 정본에 밀린 별칭 경로는 파일이 있어도 지운다 — 정본이 바뀐 뒤(복사본이 더 자람) 옛 정본 상태가
            // fileExists 로 살아남으면 새 정본 상태와 함께 두 배가 된다(dedupeCodexAliases 주석).
            if aliasPaths.contains(path) { return false }
            if seenPaths.contains(path) { return true }
            if FileManager.default.fileExists(atPath: path) { return true }
            // v0.3.15: 같은 이름을 이번 순회에 **다른 경로로 읽었으면** `.zst` 가 있어도 동결하지 않는다. Orca 가 하드링크로 두 home 에
            // 건 세션을 한쪽 Codex 만 압축하면(원본 삭제 + `.zst`) 그쪽 옛 상태는 동결되고, 다른 home 의 살아 있는 `.jsonl` 은 별칭
            // 짝이 사라져 새 키로 전량 파싱된다 — 동결을 남기면 그 세션이 **정확히 두 배**다. 살아 있는 쪽이 같은 바이트를 담으므로 지워도 유실이 없다.
            if seenNames.contains((path as NSString).lastPathComponent) { return false }
            return compressedTwinCandidates(for: path, roots: roots).contains { FileManager.default.fileExists(atPath: $0) }
        }
        if cache.codexFileStates.count != beforeStates { stats.statesChanged = true }
    }

    /// 사라진 rollout 경로의 압축 쌍둥이 후보(순수). ① 같은 경로 + `.zst`, ② archived 루트의 `<이름>.zst`(보관),
    /// ③ sessions 루트의 `YYYY/MM/DD/<이름>.zst`(보관 해제 — 날짜는 파일명 `rollout-YYYY-MM-DD…` 에서, codex 의
    /// `rollout_date_parts` 와 같은 규칙). 후보가 있을 때만 stat 하므로 평상시 비용 0. roots 는 codexRoots 의 모양(home 마다 sessions, archived).
    /// v0.3.15: home 이 여럿이면 ②③ 은 **그 경로가 속한 home 의 쌍 안에서만** 만든다 — Codex 의 보관/보관 해제는 한 home 안의
    /// rename 이다. 어느 쌍에도 안 속하면 첫 쌍(종전 동작).
    package static func compressedTwinCandidates(for path: String, roots: [URL]) -> [String] {
        var out = [path + ".zst"]
        let name = (path as NSString).lastPathComponent
        guard roots.count >= 2, name.hasPrefix("rollout-") else { return out }
        var pair = 0
        if roots.count > 2 {
            let canon = roots.map { canonicalPathAllowingMissingTail($0.path) }
            pair = codexHomeIndex(for: path, canonicalRoots: canon) ?? 0
            if pair * 2 + 1 >= roots.count { pair = 0 }
        }
        let sessionsRoot = roots[pair * 2]
        let archivedRoot = roots[pair * 2 + 1]
        let archived = archivedRoot.appendingPathComponent(name + ".zst").path
        if archived != out[0] { out.append(archived) }
        // rollout-YYYY-MM-DD... → YYYY/MM/DD
        let date = name.dropFirst("rollout-".count)
        if date.count >= 10 {
            let y = date.prefix(4), m = date.dropFirst(5).prefix(2), d = date.dropFirst(8).prefix(2)
            if y.allSatisfy(\.isNumber), m.allSatisfy(\.isNumber), d.allSatisfy(\.isNumber) {
                let restored = sessionsRoot.appendingPathComponent("\(y)/\(m)/\(d)/\(name).zst").path
                if !out.contains(restored) { out.append(restored) }
            }
        }
        return out
    }

    // MARK: 합계 / 퇴거

    /// 엔트리 맵을 현재 월 [start,end) 로 필터해 Claude 합계를, codex 파일상태를 monthKey==현재월 로 필터해 Codex 합계를 낸다.
    /// 일별 맵은 같은 순회에서 만든다 — Claude 는 엔트리 ts14 를 KST 일 버킷(dayBuckets, 이진 탐색)으로 갈라 4필드 합을,
    /// Codex 는 파일별 dayContrib(입력+출력 델타)를 날짜 키로 합친다. todayTotal 은 두 맵의 오늘 키 값의 합으로 **파생**한다
    /// (값은 v0.2.40 의 오늘 창 산식과 같다 — 버킷 경계가 dayBounds 와 같은 KST 자정이다).
    /// Codex 월 합계는 필드별: codexInput(캐시 포함 입력)·codexOutput·codexCacheRead(입력의 부분집합, total 에 안 들어감).
    private static func totals(
        _ cache: TokenUsageCache, month: String,
        monthStartTs14: Int, monthEndTs14: Int, windowStartTs14: Int,
        dayBuckets: [(startTs14: Int, key: String)], todayDate: String,
        utcRetainFrom: String
    ) -> TokenUsageMonthly {
        var usage = TokenUsageMonthly(month: month)
        // Claude: 월 합계는 [monthStart, monthEnd) 만, 일별 맵은 창 [windowStart, monthEnd) 전부(v0.2.43 — 잔디가 12주를 본다).
        // 창 시작은 항상 월 시작보다 앞이므로(84일 > 한 달) 월 안의 엔트리는 두 조건을 다 만족한다.
        for (_, e) in cache.claudeEntries where e.ts14 >= windowStartTs14 && e.ts14 < monthEndTs14 {
            if e.ts14 >= monthStartTs14 {
                usage.claudeInput += e.input
                usage.claudeOutput += e.output
                usage.claudeCacheRead += e.cacheRead
                usage.claudeCacheCreation += e.cacheCreation
            }
            // 일별: ts14 가 속한 KST 일 버킷(startTs14 <= ts14 인 마지막 버킷)에 4필드 합을 더한다.
            if let key = dayKey(for: e.ts14, in: dayBuckets) {
                usage.claudeDaily[key, default: 0] += e.input + e.output + e.cacheRead + e.cacheCreation
            }
        }
        // 접힌 날(12-18): 하루가 통째로 접히므로 날짜 하나로 가른다 — 그 날이 이번 달이면 4필드를 월 합에, 창 안이면 그 날 합을
        // 일별 맵에. 위 엔트리 순회의 두 조건([monthStart, monthEnd) · 창 버킷)과 같은 경계다(둘 다 KST 0시로 끊긴다).
        if !cache.claudeFrozenDays.isEmpty {
            let monthPrefix = month + "-"
            let windowDays = Set(dayBuckets.map(\.key))
            for (day, f) in cache.claudeFrozenDays {
                if day.hasPrefix(monthPrefix) {
                    usage.claudeInput += f.input
                    usage.claudeOutput += f.output
                    usage.claudeCacheRead += f.cacheRead
                    usage.claudeCacheCreation += f.cacheCreation
                }
                if windowDays.contains(day) {
                    usage.claudeDaily[day, default: 0] += f.total
                }
            }
        }
        for (_, s) in cache.codexFileStates where s.monthKey == month {
            // 월 집계: 이 파일 상태의 monthKey 가 현재 월일 때만 그 월 delta 합을 더한다(월 롤오버로 키가 어긋난 파일은 자연 탈락).
            usage.codexInput += s.monthInput
            usage.codexOutput += s.monthOutput
            usage.codexCacheRead += s.monthCached
            // 일별: 파일별 맵을 날짜 키로 합친다(어제 시작·오늘 성장 세션도 날짜별로 제자리에 들어간다).
            for (day, delta) in s.dayContrib { usage.codexDaily[day, default: 0] += delta }
        }
        // UTC 축 일별 맵(v0.2.43)은 **상태 키(monthKey)를 가리지 않고** 보존 하한 이상 키를 전부 합친다 — 지난달에 마지막으로 쓰인 파일
        // (이번 달 프리필터 밖, 퇴거 전)의 전월 마지막 UTC 일 몫도 이번 달 첫 9시간과 같은 키에 들어야 그 날 값이 온전하다.
        for (_, s) in cache.codexFileStates {
            for (day, delta) in s.dayContribUTC where day >= utcRetainFrom {
                usage.codexDailyUTC[day, default: 0] += delta
            }
        }
        usage.todayTotal = (usage.claudeDaily[todayDate] ?? 0) + (usage.codexDaily[todayDate] ?? 0)
        usage.todayDate = todayDate
        return usage
    }

    /// ts14 가 속한 KST 일 버킷 키. 버킷은 startTs14 오름차순이고 호출측이 이미 월 창으로 걸렀으므로 첫 버킷 이전은 없다(있으면 nil).
    private static func dayKey(for ts14: Int, in buckets: [(startTs14: Int, key: String)]) -> String? {
        var lo = 0
        var hi = buckets.count
        // upper_bound: startTs14 > ts14 인 첫 위치 → 그 앞 원소가 ts14 를 담는 버킷.
        while lo < hi {
            let mid = (lo + hi) / 2
            if buckets[mid].startTs14 <= ts14 { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 ? buckets[lo - 1].key : nil
    }

    /// beforeTs14 보다 오래된 엔트리를 그 날(KST) 합 + 키로 접는다(`ClaudeFrozenDay`). 접을 것이 없으면 맵을 건드리지 않는다.
    /// buckets 는 [보관 하한, beforeTs14) 의 KST 일 버킷 — 보관 하한 앞 엔트리는 퇴거와 수집 단계가 이미 거른다. 버킷을 못 찾은
    /// 엔트리(이론상 없음)는 접지 않고 살아 있는 맵에 둔다(잃지 않는다).
    private static func foldClaude(
        _ cache: inout TokenUsageCache, beforeTs14: Int, buckets: [(startTs14: Int, key: String)], stats: inout Stats
    ) {
        guard !buckets.isEmpty, cache.claudeEntries.contains(where: { $0.value.ts14 < beforeTs14 }) else { return }
        var foldedKeys: [String: [UInt64]] = [:]
        var foldedAny = false
        for (key, e) in cache.claudeEntries where e.ts14 < beforeTs14 {
            guard let day = dayKey(for: e.ts14, in: buckets) else { continue }
            var frozen = cache.claudeFrozenDays[day] ?? ClaudeFrozenDay()
            frozen.input += e.input
            frozen.output += e.output
            frozen.cacheRead += e.cacheRead
            frozen.cacheCreation += e.cacheCreation
            cache.claudeFrozenDays[day] = frozen
            foldedKeys[day, default: []].append(key.hi)
            foldedAny = true
        }
        guard foldedAny else { return }
        for (day, keys) in foldedKeys {
            guard var frozen = cache.claudeFrozenDays[day] else { continue }
            frozen.keys = ClaudeFrozenDay.mergeSortedUnique(frozen.keys, keys.sorted())   // 겹침은 합치며 걸러진다
            cache.claudeFrozenDays[day] = frozen
        }
        let firstBucket = buckets[0].startTs14
        cache.claudeEntries = cache.claudeEntries.filter { $0.value.ts14 >= beforeTs14 || $0.value.ts14 < firstBucket }
        stats.entriesChanged = true
    }

    /// 보관 하한 밖 엔트리/파일상태를 제거(로드 시점): Claude 엔트리·파일상태는 12주 창 시작 − 48h, Codex 파일상태는 월 시작 − 48h
    /// (v0.2.43 — Codex 는 월 창을 유지한다). 무언가 지워지면 해당 부분의 변경 플래그를 세워 저장을 유도한다(엔트리는 콜드, 파일상태는 핫).
    ///
    /// 파일상태도 같은 하한을 쓴다: mtime 이 월 시작보다 오래된 파일은 프리필터에 걸려 이번 달 순회에 들지 않으므로 그
    /// 상태는 쓸 데가 없다. 지난달 codex 세션이 이번 달 재개되면(mtime 갱신) 오프셋 0 부터 다시 읽지만, 첫 이벤트가
    /// 기준선이 되고 지난달 이벤트 델타는 지난달로 귀속되므로 이번 달 값은 이어읽기와 **같다**(비용은 그 파일 1회 재읽기뿐).
    private static func evict(
        _ cache: inout TokenUsageCache, claudeEvictTs14: Int, claudeEvictDayKey: String,
        claudeEvictMicros: Int, codexEvictMicros: Int, stats: inout Stats
    ) {
        let beforeEntries = cache.claudeEntries.count
        cache.claudeEntries = cache.claudeEntries.filter { $0.value.ts14 >= claudeEvictTs14 }
        if cache.claudeEntries.count != beforeEntries { stats.entriesChanged = true }
        // 접힌 날도 같은 경계(보관 하한은 KST 0시라 날 단위로 정확히 끊긴다 — 그 날 엔트리가 전부 하한 앞이면 날째 지운다).
        let beforeDays = cache.claudeFrozenDays.count
        cache.claudeFrozenDays = cache.claudeFrozenDays.filter { $0.key >= claudeEvictDayKey }
        if cache.claudeFrozenDays.count != beforeDays { stats.entriesChanged = true }
        let beforeClaudeFiles = cache.claudeFileStates.count
        cache.claudeFileStates = cache.claudeFileStates.filter { $0.value.mtimeMicros >= claudeEvictMicros }
        let beforeCodexFiles = cache.codexFileStates.count
        cache.codexFileStates = cache.codexFileStates.filter { $0.value.mtimeMicros >= codexEvictMicros }
        if cache.claudeFileStates.count != beforeClaudeFiles || cache.codexFileStates.count != beforeCodexFiles {
            stats.statesChanged = true
        }
    }

    // MARK: 파일 순회 / 스트리밍

    /// root 아래를 재귀 순회하며 matching 통과 + mtime 이 cutoff 이후인 정규 파일 목록을 (url, size, mtimeμs) 로 모은다.
    /// mtime 프리필터: 컷오프(현재 월 시작)보다 오래 손대지 않은 파일은 이번달 항목이 없으므로 열지 않는다(대량 스킵).
    private static func recentFiles(
        under root: URL, cutoff: Date, matching: (URL) -> Bool
    ) -> [(url: URL, size: Int, mtimeMicros: Int)] {
        var ignored = 0
        return recentFiles(under: root, cutoff: cutoff, matching: matching, sessionDirsOnly: false, skippedDirs: &ignored)
    }

    /// Claude Code 세션 폴더 이름인가 — 소문자·대문자 16진 UUID(8-4-4-4-12). 세션 id 가 곧 폴더 이름이다
    /// (`<프로젝트>/<세션>.jsonl` 옆의 `<프로젝트>/<세션>/subagents/…`).
    static func isClaudeSessionDirName(_ name: String) -> Bool {
        let bytes = Array(name.utf8)
        guard bytes.count == 36 else { return false }
        for (i, b) in bytes.enumerated() {
            if i == 8 || i == 13 || i == 18 || i == 23 {
                guard b == UInt8(ascii: "-") else { return false }
            } else {
                let hex = (b >= 48 && b <= 57) || (b >= 97 && b <= 102) || (b >= 65 && b <= 70)
                guard hex else { return false }
            }
        }
        return true
    }

    /// 이 경로가 projects 루트 아래에서 세션 배치 밖(프로젝트 폴더 바로 아래의 세션 아닌 폴더 안)인가 — `sessionDirsOnly` 가 건너뛰는 자리.
    /// 루트 밖 경로(transcripts · 다른 home)는 false.
    static func isOutsideClaudeSessionLayout(path: String, projectRoots: [String]) -> Bool {
        for root in projectRoots {
            let prefix = root.hasSuffix("/") ? root : root + "/"
            guard path.hasPrefix(prefix) else { continue }
            let parts = path.dropFirst(prefix.count).split(separator: "/", omittingEmptySubsequences: true)
            // <프로젝트>/<파일> 은 배치 안, <프로젝트>/<폴더>/… 는 그 폴더가 세션일 때만 배치 안.
            return parts.count >= 3 && !isClaudeSessionDirName(String(parts[1]))
        }
        return false
    }

    /// `sessionDirsOnly`: Claude projects 루트 전용. 깊이 2(프로젝트 폴더 바로 아래)에서 세션 폴더(UUID 이름)가 아닌 폴더는
    /// 내려가지 않는다(`skipDescendants`) — 그 수를 `skippedDirs` 에 더한다. 파일은 이름과 상관없이 종전대로 본다.
    private static func recentFiles(
        under root: URL, cutoff: Date, matching: (URL) -> Bool, sessionDirsOnly: Bool, skippedDirs: inout Int
    ) -> [(url: URL, size: Int, mtimeMicros: Int)] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey, .isDirectoryKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: Array(keys), options: [], errorHandler: nil
        ) else { return [] }
        var out: [(url: URL, size: Int, mtimeMicros: Int)] = []
        // ★ 항목마다 autoreleasepool. `url.resourceValues(forKeys:)` 가 돌려주는 값들은 내부에서
        // **autorelease 객체**(NSDate·NSNumber)로 뜨고, enumerator 가 주는 NSURL 도 같다 — 풀이 없으면
        // 순회가 끝날 때까지 한 개도 안 풀려, 읽은 **바이트**가 아니라 훑은 **파일 개수**에 비례해 쌓인다.
        // readTail 의 청크 풀과는 다른 층이다: 그쪽은 1MB 버퍼 자체를, 여기는 항목당 메타데이터를 돌려준다.
        // 그래서 청크 풀만으로는 안 잡힌다 — 이 루프는 파일을 열지도 않는다.
        // v0.3.35 실측(~/.claude/projects, 항목 8,912개 · 일치 1,414개. 같은 입력에 풀만 추가):
        //   풀 없음    1회 +3.5MB → 3회 +7.2MB → 10회 +19.9MB (호출마다 +1.8MB, 멈추지 않고 누적)
        //   항목마다 풀 1회 +1.8MB → 10회 +2.3MB 로 평평(남는 건 반환 배열 자신)
        //   N개마다 풀(N=256) 도 +1.9MB 로 같았다 — 이득이 없어 루프 모양을 그대로 두는 항목 단위를 골랐다.
        //   push/pop 비용은 측정 불가: 20회 순회 평균 0.037~0.040s 로 세 변종이 같고 순서가 라운드마다 뒤집힌다.
        // 스캔 한 번에 이 함수가 여러 번 불린다(projects · transcripts · codex 루트들) — 누적이 그만큼 곱해졌다.
        for case let url as URL in enumerator {
            autoreleasepool {
                // 이름부터 본다(문자열 비교 — 싸다). 세션 폴더가 아니면 그때만 폴더인지 묻는다(열거자가 미리 읽어 둔 값).
                if sessionDirsOnly, enumerator.level == 2, !isClaudeSessionDirName(url.lastPathComponent),
                   (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    enumerator.skipDescendants()
                    skippedDirs += 1
                    return
                }
                guard matching(url) else { return }
                guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return }
                guard let mtime = values.contentModificationDate, mtime >= cutoff else { return }
                out.append((url, values.fileSize ?? 0, micros(from: mtime)))
            }
        }
        return out
    }

    /// 파일의 [startOffset, EOF) 를 1MB 청크로 읽어 개행 단위 "완결" 라인만 body 로 흘려보낸다.
    /// 반환: (consumedOffset = 마지막 개행 다음 절대 오프셋, bytesRead = 이번에 디스크에서 읽은 바이트).
    /// 개행 없는 꼬리(부분 라인)는 body 로 넘기지도, consumedOffset 을 전진시키지도 않는다 — 다음 갱신에서 완성분만 반영.
    /// startOffset==0 이면 전체 파싱과 동일. 열기/seek 실패면 nil.
    private static func readTail(
        at url: URL, from startOffset: Int, _ body: (UnsafeRawBufferPointer) -> Void
    ) -> (consumedOffset: Int, bytesRead: Int)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        if startOffset > 0 {
            do { try handle.seek(toOffset: UInt64(startOffset)) } catch { return nil }
        }
        // 청크 경계를 걸친 미완결 라인만 이월한다(대개 비어 있어 무복사 경로를 탄다).
        var carry: [UInt8] = []
        var consumed = startOffset   // 마지막 완결 라인(개행) 다음의 절대 오프셋
        var absBase = startOffset    // 현재 청크 시작의 절대 오프셋
        var bytesRead = 0
        let chunkSize = 1 << 20
        // ★ 청크마다 autoreleasepool. `FileHandle.read` 가 돌려주는 Data 는 **autorelease 객체**라, 풀이 없으면
        // 1MB 청크가 스캔이 끝날 때까지 한 장도 안 풀린다 — 청크로 나눠 읽는 의미가 사라지고
        // **읽은 총 바이트 ≈ 메모리 피크**가 된다. 라인 파싱 풀(ingestClaudeLine)과는 다른 층이다:
        // 그쪽은 파서가 만든 임시 객체를, 여기는 청크 버퍼 자체를 돌려준다. 그래서 라인 풀만으로는 안 잡힌다.
        // v0.3.35 실측(같은 입력·같은 파싱, 풀 위치만 변경): 0.6GB 읽기 620MB · 1.5GB 읽기 1,523MB
        // → 청크 풀을 씌우면 2.89GB 를 읽어도 20MB 로 평평(속도 차 없음). 1GB 사용 신고의 원인이 이것이었다.
        var reachedEOF = false
        while !reachedEOF {
            autoreleasepool {
                guard let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                    reachedEOF = true
                    return
                }
                bytesRead += chunk.count
                chunk.withUnsafeBytes { raw in
                    let bytes = raw.bindMemory(to: UInt8.self)
                    let count = bytes.count
                    var start = 0
                    var i = 0
                    while i < count {
                        if bytes[i] == 0x0A {
                            if carry.isEmpty {
                                // 라인이 이 청크 안에 온전히 있다 — 복사 없이 부분 버퍼로 넘긴다.
                                body(UnsafeRawBufferPointer(rebasing: raw[start..<i]))
                            } else {
                                // 앞 청크에서 이월된 조각과 이어 붙여 완성한 뒤 넘긴다.
                                carry.append(contentsOf: bytes[start..<i])
                                carry.withUnsafeBytes { body($0) }
                                carry.removeAll(keepingCapacity: true)
                            }
                            consumed = absBase + i + 1
                            start = i + 1
                        }
                        i += 1
                    }
                    // 개행 없이 남은 꼬리 조각을 다음 청크로 이월한다(소비하지 않음).
                    if start < count {
                        carry.append(contentsOf: bytes[start..<count])
                    }
                    absBase += count
                }
            }
        }
        return (consumed, bytesRead)
    }

    // MARK: 헬퍼

    /// 원시 바이트 버퍼에 짧은 needle 패턴이 들어 있는지(단순 바이트 스캔). Data.range(of:) 브리징 비용을 피한다.
    private static func contains(_ haystack: UnsafeRawBufferPointer, _ needle: [UInt8]) -> Bool {
        let n = needle.count
        let h = haystack.count
        guard n > 0, h >= n else { return false }
        let first = needle[0]
        let limit = h - n
        var i = 0
        while i <= limit {
            if haystack[i] == first {
                var j = 1
                while j < n, haystack[i + j] == needle[j] { j += 1 }
                if j == n { return true }
            }
            i += 1
        }
        return false
    }

    /// JSON 수치 필드를 Int 로. 누락/널/비수치는 0. 대형 합(수십억)을 위해 int64 경유로 안전히 변환한다.
    private static func intField(_ value: Any?) -> Int {
        guard let number = value as? NSNumber else { return 0 }
        return Int(number.int64Value)
    }

    /// Claude timestamp 문자열의 앞 19자("YYYY-MM-DDTHH:MM:SS")를 YYYYMMDDHHMMSS 정수로. 자릿수가 아니면 nil.
    /// 고정폭 UTC 라 이 정수 비교 == 사전식 비교 == 시간 순서(초 정밀도) — Date 파싱 없이 월 경계를 가른다.
    private static func ts14(fromTimestampPrefix s: String) -> Int? {
        let b = Array(s.utf8)
        guard b.count >= 19 else { return nil }
        // 연(0..3) 월(5,6) 일(8,9) 시(11,12) 분(14,15) 초(17,18) — 나머지 위치는 구분자('-' 'T' ':').
        let idx = [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]
        var val = 0
        for i in idx {
            let c = b[i]
            guard c >= 48, c <= 57 else { return nil }
            val = val * 10 + Int(c - 48)
        }
        return val
    }

    /// Date 를 UTC 기준 YYYYMMDDHHMMSS 정수로(월 경계 접두어와 같은 스케일). KST 월 경계 Date 를 넣으면
    /// 그 절대 시각의 UTC ts14 가 나온다(예: KST 7/1 0시 → UTC 6/30 15:00 → 20260630150000).
    private static func ts14(from date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let y = c.year ?? 0, mo = c.month ?? 0, d = c.day ?? 0
        let h = c.hour ?? 0, mi = c.minute ?? 0, s = c.second ?? 0
        return ((((y * 100 + mo) * 100 + d) * 100 + h) * 100 + mi) * 100 + s
    }

    /// Date 를 마이크로초 정수로(파일 mtime 의 == 비교/월 필터용 — 부동소수 왕복 오차 회피).
    private static func micros(from date: Date) -> Int {
        Int((date.timeIntervalSince1970 * 1_000_000).rounded())
    }

    /// Codex 이벤트 timestamp(UTC ISO8601, 예 "2026-07-24T07:17:35.634Z")를 KST(+9)로 본 (월키 'YYYY-MM', 일키 'YYYY-MM-DD')
    /// 과 **UTC 일키**(앞 10자 그대로 — 계정 버킷과 같은 축, v0.2.43).
    /// 앞 19자(YYYY-MM-DDTHH:MM:SS, UTC)만 정수 컴포넌트로 읽어 UTC Date 를 만들고 KST 캘린더로 월/일을 뽑는다 — 단순 +9h
    /// 문자열 산술의 자릿수 올림(일·월·연 경계) 버그를 피한다. 소수초·타임존 표기 변형에 견고(앞 19자 고정폭만 사용). 실패 시 nil.
    package static func kstMonthDayKeys(fromTimestamp s: String) -> (month: String, day: String, utcDay: String)? {
        let b = Array(s.utf8)
        guard b.count >= 19 else { return nil }
        // 연(0..3) 월(5,6) 일(8,9) 시(11,12) 분(14,15) 초(17,18) — 나머지는 구분자('-' 'T' ':').
        let digitIdx = [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]
        for i in digitIdx {
            let c = b[i]
            guard c >= 48, c <= 57 else { return nil }
        }
        func num(_ start: Int, _ len: Int) -> Int {
            var v = 0
            for k in start..<(start + len) { v = v * 10 + Int(b[k] - 48) }
            return v
        }
        var comps = DateComponents()
        comps.year = num(0, 4); comps.month = num(5, 2); comps.day = num(8, 2)
        comps.hour = num(11, 2); comps.minute = num(14, 2); comps.second = num(17, 2)
        guard let date = utcCalendar.date(from: comps) else { return nil }
        let k = kstCalendar.dateComponents([.year, .month, .day], from: date)
        let y = k.year ?? 0, mo = k.month ?? 0, d = k.day ?? 0
        // UTC 일키는 timestamp 앞 10자 그대로(위에서 자릿수를 검증했고 구분자는 '-' 고정폭).
        return (String(format: "%04d-%02d", y, mo), String(format: "%04d-%02d-%02d", y, mo, d), String(s.prefix(10)))
    }

    /// UTC 일별 맵(dayContribUTC / codexDailyUTC)의 보존 하한 = **KST 월 시작 − 1일** 의 'YYYY-MM-DD'(v0.2.43).
    /// 전월 마지막 UTC 일(예: 7월이면 "2026-06-30" = KST 6/30 09:00 ~ 7/1 09:00)은 이번 달 첫 9시간을 담고 있어 이 키까지 남긴다 —
    /// 월초에 버리면 마지막 날 차분이 0 으로 떨어진다(검토 P1). 'YYYY-MM' 이 아니면 빈 문자열(모든 키가 그 이상이라 보존 규칙이 사실상 꺼진다).
    package static func utcRetainFromKey(monthString: String) -> String {
        let parts = monthString.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return "" }
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = 1
        guard let first = kstCalendar.date(from: comps),
              let prev = kstCalendar.date(byAdding: .day, value: -1, to: first) else { return "" }
        let k = kstCalendar.dateComponents([.year, .month, .day], from: prev)
        return String(format: "%04d-%02d-%02d", k.year ?? 0, k.month ?? 0, k.day ?? 0)
    }
}

// MARK: - 전체 스캔 진입점 (증분 스캐너에 위임 — 정확성 테스트 호환)

/// 기존 API 호환용 얇은 진입점. 빈 캐시로 증분 갱신 = 전체 스캔이라, "첫 스캔 == 전체 스캔"을 코드로 보장한다.
package enum TokenUsageScanner {
    package static func scan(
        homeDirectory: URL, codexHome: URL? = nil, claudeConfigDir: URL? = nil, now: Date = Date()
    ) -> TokenUsageMonthly {
        TokenUsageIncrementalScanner.update(
            TokenUsageCache(), homeDirectory: homeDirectory, codexHome: codexHome, claudeConfigDir: claudeConfigDir, now: now
        ).usage
    }
}

// MARK: - 스토어 (@MainActor · 표시/영속/증분 갱신 게이팅)

#if os(macOS) && !AING_SCAN
// B3: 로컬 토큰 스캐너 스토어 — 실홈(homeDirectoryForCurrentUser)·앱 종료 알림(NSApplication)에 묶여 있다. 폰은 토큰을 집계하지 않는다.
/// 토큰 사용량의 표시·영속·증분 갱신을 담당한다. 스캔은 백그라운드(Task.detached)에서 캐시를 이어받아 돌고,
/// 메인 액터엔 결과만 반영한다. 상시 타이머/앱 전역 루프 없음 — 스캔은 init 이 아니라 팝오버 표시 중 뷰(.task) 루프에서만 시작된다.
///
/// 공유 인스턴스(shared): init 은 스캔을 킥하지 않고 영속 스냅샷만 복원한다. 첫 스캔은 CheckMenuView 의 .task 가 부르는
/// runRefreshLoop 로 일원화된다. 다른 트랙(팀 토큰 업로드)도 같은 인스턴스의 currentMonthUsage 를 읽으므로 뷰가 개인 소유하지 않는다.
///
/// 정책(30분 스로틀 대체): 팝오버 표시 즉시 1회 갱신 + 열려 있는 동안 refreshPeriod(120초) 주기. 빠른 여닫이 churn 방지로
/// 마지막 갱신 후 minRefreshInterval(3초) 미만이면 스킵한다.
///
/// 저장 정책(v0.2.38): 스캔이 캐시를 바꿔도 즉시 쓰지 않고 더러움(어느 파일이)만 누적한다. 디스크에 가는 순간은 셋뿐이다 —
/// (a) 스캔 완료 시점에 마지막 저장 후 saveInterval(300초) 이상 지났으면, (b) 갱신 루프가 끝날 때(팝오버 닫힘) 1회,
/// (c) 앱 종료 알림에서 1회(동기). v0.2.37 은 변경이 있는 30초 갱신마다 7.6MB 를 통째로 다시 써 21분에 64MB 를 썼다.
@Observable
@MainActor
package final class TokenUsageStore {
    /// 공유 인스턴스. 다른 트랙(팀 토큰 업로드)도 같은 인스턴스의 currentMonthUsage 를 읽으므로 뷰가 개인 소유하지 않는다.
    ///
    /// 구조적 결정성(감지-기반 땜질 제거): init 은 절대 스캔을 킥하지 않는다(영속 스냅샷 복원만). 첫 스캔은 팝오버 표시 중
    /// 뷰(CheckMenuView)의 .task 루프가 일원화한다. ImageRenderer 는 .task 를 실행하지 않으므로, 렌더 테스트가 이 공유
    /// 인스턴스를 접근해도 스캔이 돌지 않아 currentMonthUsage 는(영속 스냅샷이 없으면) nil 로 남고 행은 EmptyView(높이 0)다.
    /// 예전엔 XCTest 감지로 무해 인스턴스를 만들었으나, 감지가 일부 테스트 프로세스에서 실패해 프로덕션 경로가 실홈을
    /// 백그라운드 스캔→테스트 러너 .standard 에 영속→다음 실행 렌더 높이 오염(730pt)을 일으켰다. 감지 대신 구조로 고쳤다.
    package static let shared = TokenUsageStore()

    package nonisolated static let snapshotKey = "check.tokenUsage.snapshot"
    /// 갱신 루프 주기(초). 팝오버가 열려 있는 동안만 이 주기로 돈다. 30 → 120(v0.2.38): 한 주기가 ~1,600 파일 stat 순회라
    /// 열어 둔 팝오버의 utility CPU 스파이크(3.7%)를 1/4 로. 토큰 행은 정보성 표시라 최대 2분 지연을 허용한다(사장님 결정).
    package nonisolated static let refreshPeriod: TimeInterval = 120
    /// 갱신 주기의 허용 오차(초). 시스템이 웨이크업을 뭉칠 수 있게 넉넉히 준다(절전).
    package nonisolated static let refreshTolerance: TimeInterval = 20
    /// 최소 갱신 간격(초). 마지막 갱신 후 이 시간 미만이면 갱신을 스킵한다(여닫이 churn 방지).
    package nonisolated static let minRefreshInterval: TimeInterval = 3
    /// 캐시 저장 최소 간격(초). 스캔이 캐시를 바꿔도 마지막 저장(스토어 생성 시점이 첫 기준)에서 이만큼 지나야 디스크에 쓴다.
    /// 그 사이 변경은 dirty 로 모였다가 다음 저장·루프 종료·앱 종료에 한 번에 나간다.
    package nonisolated static let saveInterval: TimeInterval = 300

    /// 캐시 쓰기 직렬화 큐. 저장을 순서대로 처리하므로 더 오래된 스냅샷이 더 새 것을 덮어쓰지 못하고, 종료 시의 동기 저장
    /// (`sync`)은 진행 중이던 비동기 저장이 끝난 뒤에 최신 스냅샷을 쓴다.
    nonisolated private static let saveQueue = DispatchQueue(label: "kingcheck.tokenUsage.cacheSave", qos: .utility)

    /// 현재 KST 월 사용량. nil(영속 없음/월 리셋/최초)이거나 total==0 이면 행을 그리지 않는다.
    /// 스캔 완료마다 계약 타입으로 갱신되고, 다른 트랙의 업로드 로직이 이 값을 읽는다.
    package private(set) var currentMonthUsage: TokenUsageMonthly?
    /// 스캔 진행 중 여부. 재진입 방지 + UI 절제(불투명도) 표시에 쓴다.
    package private(set) var isScanning = false
    /// 지금까지 시작한 스캔 횟수(테스트 계측 — churn 가드가 실제로 스캔을 건너뛰는지 확인).
    @ObservationIgnored package private(set) var scanCount = 0
    /// 지금까지 예약/수행한 캐시 저장 횟수(테스트 계측 — 스로틀·루프 종료·종료 훅이 실제로 몇 번 쓰는지 확인).
    @ObservationIgnored package private(set) var saveCount = 0
    /// 마지막 스캔이 stat 한 로그 파일 수(claude + codex + 안티그래비티). **0 은 "스캔이 돌았는데 파일이 없다"(= AI CLI 를 안 쓴다)**이고,
    /// 갱신되지 않은 상태(lastScanAt == nil)는 "스캔이 아예 안 돌았다"(= 스캐너가 죽어 있다)다. 이 둘은 서버에서 보면
    /// 똑같이 "사용량 0"으로 보이는데 원인도 처방도 정반대라, 두 값을 같이 올려 갈라 본다.
    /// 2026-09-02 에 활동 중인데 9월 행이 없는 8명의 원인을 못 가른 것이 정확히 이 구분이 없어서였다.
    @ObservationIgnored package private(set) var lastScanFileCount: Int = 0
    /// 마지막 스캔이 찾은 기록 위치 수(v0.3.73 — 실제로 있는 Claude 설정 폴더 · Codex home). 경로는 기기 밖으로 내지 않는다.
    /// 서버 진단(token_scan_health)에 올리려면 표에 칸이 필요해 이 판은 기기 안 관측값으로만 둔다.
    @ObservationIgnored package private(set) var lastScanClaudeHomesFound: Int = 0
    @ObservationIgnored package private(set) var lastScanCodexHomesFound: Int = 0
    /// 마지막 스캔이 **끝난** 시각(주입 clock 기준). nil 은 이 프로세스에서 스캔이 한 번도 완주하지 않았다는 뜻이며,
    /// lastScanFileCount == 0 ("스캔은 돌았고 파일이 없었다")과 구분되는 유일한 신호다 — 위 구분의 나머지 반쪽이다.
    @ObservationIgnored package private(set) var lastScanAt: Date?
    /// 마지막 스캔에서 **안티그래비티가 눈이 멀었는가** — 못 읽은 대화 db 가 있는데 집계가 0 이다(v0.3.12).
    /// `agy` 를 쓰는데 값이 0 인 사람의 원인이 "안 썼다"가 아니라 "우리가 못 읽었다"임을 가르는 유일한 신호다.
    /// 서버 컬럼은 아직 없어서(하트비트 본문은 다섯 키 고정) 여기 남기고 os_log 로 흘린다 — 사용자에게는 보여 주지
    /// 않는다(캡션 값의 정확한 숫자만 사용자 몫이다).
    @ObservationIgnored package private(set) var lastScanAntigravityBlind = false
    /// 마지막 스캔에서 2단(immutable)으로 구해 낸 대화 db 수. 0 이 아니면 이 기기의 `agy` 는 정상 종료하고 있고,
    /// 2단이 없던 빌드에서는 그만큼이 통째로 집계에서 빠져 있었다는 뜻이다.
    @ObservationIgnored package private(set) var lastScanAntigravityImmutableReads = 0
    /// 지금까지 **막힌** 실홈 스캔 횟수(v0.3.12 — realHomeScanIsBlocked). 0 이 아니면 이 프로세스에서 스캔 요청이
    /// 왔지만 사용자의 실제 홈을 한 바이트도 읽지 않았다는 뜻이고, 그만큼의 `scanCount` 는 빈 집계로 끝났다.
    /// **프로덕션에서는 영원히 0 이다**(게이트가 테스트 번들 로드 여부라 앱에서는 언제나 거짓).
    @ObservationIgnored package private(set) var blockedRealHomeScanCount = 0

    /// 막힌 스캔이 실홈 **대신** 보는 홈. `/dev/null` 아래라 존재할 수 없는 경로이고(문자 디바이스 밑에는 디렉터리가
    /// 생기지 않는다), 세 소스의 디렉터리 순회가 전부 빈손으로 돌아온다. 특수 분기 없이 **같은 스캐너**가 돌아
    /// 결과가 구조적으로 '파일이 하나도 없는 홈'과 같아진다 — 그래서 막힌 스캔도 형태가 온전한 빈 집계를 낸다.
    package nonisolated static let blockedScanHome = URL(
        fileURLWithPath: "/dev/null/check-tests-blocked-token-scan", isDirectory: true
    )

    /// **테스트 프로세스가 사용자의 실제 홈을 스캔하려는가.** 참이면 startScan 이 실홈 대신 blockedScanHome 을 본다.
    ///
    /// 왜 스캔 경로 자체를 막는가 — 토큰 스토어를 **주입하지 않고** `WorkTimerStore` 를 만드는 테스트가 약 170곳 있고,
    /// 그 기본값은 `TokenUsageStore.shared`(= 실제 홈)다. 거기에 `session` 과 `startedAt` 만 채우면
    /// `refreshTokenUsageInBackgroundIfDue` 의 게이트가 전부 열려 스캔이 정말로 돈다. v0.3.12 가 그 스캔에
    /// `~/.gemini/antigravity-cli/conversations/*.db` 를 더한 순간부터는 sqlite 로 **사용자 폴더를 열어** 거기에
    /// `-shm` 을 남기기까지 했다(실측 2026-09-11: V0251MessagePeer 필터만 돌려도 두 `-shm` 의 mtime 이 갱신됐다).
    /// 한 테스트에 격리 스토어를 꽂아 고치면 다음 사람이 같은 모양을 또 만든다 — 그래서 여기서 막는다.
    ///
    /// 판정은 논리곱 둘이다:
    ///   (1) 이 프로세스가 테스트다 — `CheckPanelVisibility.isRunningTests`(dyld 이미지의 `.xctest` 번들).
    ///       **판정을 새로 만들지 마라**: 그 파일 주석이 `XCTestConfigurationFilePath` 와
    ///       `NSClassFromString("XCTestCase")` 가 이 저장소에서 왜 안 통했는지 실측으로 적어 두었다.
    ///   (2) 스캔 대상이 **바로** 사용자의 홈이다. 임시 홈을 주입한 테스트는 그대로 돈다(스캐너 정확성을 재는
    ///       테스트 수십 개가 그 경로다). 홈 **아래**를 주입한 경우는 막지 않는다 — 그런 테스트는 없고,
    ///       넓히면 임시 홈이 홈 아래로 잡히는 기기에서 조용히 전부 빈 집계가 된다.
    ///
    /// (1) 이 프로덕션에서 언제나 거짓이므로 **앱 동작은 한 톨도 바뀌지 않는다**(V0312 의 소스 계약 + 런타임 테스트가
    /// 이 게이트의 첫 줄이 그 판정임을 못 박는다).
    package nonisolated static func realHomeScanIsBlocked(homeDirectory: URL) -> Bool {
        guard CheckPanelVisibility.isRunningTests else { return false }
        return Self.canonicalPath(homeDirectory) == Self.canonicalPath(FileManager.default.homeDirectoryForCurrentUser)
    }

    /// 경로 비교용 정규화(심볼릭 링크 해제 + `..`/중복 슬래시 정리 + 끝 슬래시 제거).
    /// `/var` ↔ `/private/var` 처럼 같은 디렉터리가 다른 문자열로 오는 경우를 같게 본다.
    nonisolated private static func canonicalPath(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// 스캔 진단 로그. 사용자 문구가 아니라 Console/`log stream` 에서 원인을 가르는 자리다.
    nonisolated private static let scanLogger = Logger(subsystem: "kingcheck", category: "tokenScan")

    private let defaults: UserDefaults
    private let homeDirectory: URL
    private let cacheURL: URL
    private let clock: () -> Date
    private let notificationCenter: NotificationCenter
    /// 이 스토어가 도는 판(v0.3.51). 앱스토어 판이면 **AI 도구 기록 읽기 동의**(`AIToolDataConsent` — 이 스토어의 defaults)가
    /// 있어야 스캔이 시작된다. Developer ID 판은 동의를 묻지 않는다(판정이 언제나 참 — 지금 동작 그대로).
    private let edition: MacEdition
    /// Codex 홈 재정의(로그인 셸의 `CODEX_HOME`). 스캔마다 부른다 — 기본 구현은 CodexAccountUsageProbe 가 **이미 캐시한**
    /// 셸 환경만 읽으므로 셸을 새로 띄우지 않는다(첫 계정 프로브 전엔 nil → `~/.codex`). 테스트는 nil/고정값을 주입한다.
    private let codexHomeResolver: @Sendable () -> URL?
    private let claudeConfigDirResolver: @Sendable () -> URL?
    // 증분 캐시(인메모리). 첫 스캔에서 디스크로부터 로드하고 이후엔 메모리에서 이어받는다(재디코드 회피).
    @ObservationIgnored private var cache: TokenUsageCache?
    // 마지막 갱신 시작 시각(churn 가드 기준).
    @ObservationIgnored private var lastRefreshAt: Date?
    // 진행 중 스캔 핸들(재진입 방지). 관찰 대상 아님.
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    // 아직 디스크에 안 나간 변경(어느 파일이). 저장이 예약되는 순간 비운다.
    @ObservationIgnored private var dirty = TokenUsageCacheStore.Parts()
    // 마지막 저장(예약) 시각. 스토어 생성 시점에서 출발한다 — "첫 저장도 생성 후 300초 또는 루프 종료/앱 종료".
    @ObservationIgnored private var lastSaveAt: Date
    // 앱 종료 알림 구독(스토어와 수명을 같이한다 — 박스의 deinit 이 해지).
    @ObservationIgnored private var terminationObserver: NotificationSubscription?

    /// 블록 옵저버 토큰을 수명에 묶는 박스. 스토어의 nonisolated deinit 에서 비-Sendable 토큰을 만질 수 없어 해지를 여기로 옮겼다.
    private final class NotificationSubscription: @unchecked Sendable {
        private let center: NotificationCenter
        private let token: any NSObjectProtocol
        init(center: NotificationCenter, token: any NSObjectProtocol) {
            self.center = center
            self.token = token
        }
        deinit { center.removeObserver(token) }
    }

    /// init 은 스캔을 절대 킥하지 않는다(부트스트랩 개념 제거). 영속 스냅샷 복원만 하고, 첫 스캔은 뷰(.task) 루프가 맡는다.
    /// 이로써 ImageRenderer(.task 미실행) 렌더 테스트가 결정적이 되고, 실홈 백그라운드 스캔이 테스트 러너 defaults 를 오염시키지 않는다.
    ///
    /// notificationCenter: 앱 종료(NSApplication.willTerminateNotification)를 듣는 곳. 테스트는 사설 센터를 주입해 종료를
    /// 모사한다(실 센터에 가짜 종료 알림을 흘리면 다른 구독자가 반응한다).
    ///
    /// homeDirectory 기본값은 `AIToolHome.current()` 다(v0.3.51): Developer ID 판은 예전과 같은
    /// `homeDirectoryForCurrentUser`, 앱스토어 판은 샌드박스 컨테이너가 아니라 **사용자의 진짜 홈**(`getpwuid_r`).
    /// 앱스토어 판의 `codexHomeResolver` 기본값은 늘 nil 이다 — 그 캐시를 채우는 로그인 셸 조회가 그 판에서 컴파일되지 않는다
    /// (`CODEX_HOME` 대신 `~/.codex` + Orca 폴더를 본다).
    package init(
        defaults: UserDefaults = .standard,
        homeDirectory: URL = AIToolHome.current(),
        cacheURL: URL = TokenUsageCacheStore.defaultURL(),
        clock: @escaping () -> Date = { Date() },
        notificationCenter: NotificationCenter = .default,
        codexHomeResolver: @escaping @Sendable () -> URL? = { CodexAccountUsageProbe.cachedCodexHome() },
        claudeConfigDirResolver: @escaping @Sendable () -> URL? = { CodexAccountUsageProbe.cachedClaudeConfigDir() },
        edition: MacEdition = .current
    ) {
        self.defaults = defaults
        self.homeDirectory = homeDirectory
        self.cacheURL = cacheURL
        self.clock = clock
        self.notificationCenter = notificationCenter
        self.codexHomeResolver = codexHomeResolver
        self.claudeConfigDirResolver = claudeConfigDirResolver
        self.edition = edition
        self.lastSaveAt = clock()
        // 재시작 후 즉시 표시: 영속 스냅샷을 먼저 읽는다. 단, 귀속 월(month)이 현재 KST 월과 다르면(달이 바뀜)
        // 표시하지 않고(리셋) 재스캔에 맡긴다 — 지난달 숫자가 새 달 첫 프레임에 잘못 보이지 않게.
        if let data = defaults.data(forKey: Self.snapshotKey),
           let restored = try? JSONDecoder().decode(TokenUsageMonthly.self, from: data),
           restored.month == TokenUsageIncrementalScanner.kstMonthString(clock()) {
            currentMonthUsage = restored
        }
        // (c) 앱 종료 훅: AppKit 은 이 알림을 메인 스레드에서 동기로 돌리고, 돌아오면 프로세스가 끝난다 — 그래서 큐 없이
        // (queue: nil = 게시 스레드에서 동기) 받아 **동기로** 쓴다. 비동기 홉은 종료 전에 돌지 않을 수 있다.
        let token = notificationCenter.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.persistForTermination() }
        }
        terminationObserver = NotificationSubscription(center: notificationCenter, token: token)
    }

    /// 뷰(.task)에서 부르는 갱신 루프. 표시 즉시 1회 + 이후 refreshPeriod 주기. 뷰가 사라지면 Task 취소로 끝난다.
    ///
    /// (b) 루프가 끝나는 지점에서 더러운 캐시를 1회 저장한다. 취소 핸들러(withTaskCancellationHandler)가 아니라 루프 뒤에
    /// 두는 이유: 핸들러는 취소 즉시 — 스캔이 진행 중인 도중에도 — 불려 낡은 스냅샷을 쓰고, 곧이어 도착한 스캔 결과는 다음
    /// 열림까지 디스크에 못 간다. 위 await 는 진행 중이던 스캔을 끝까지 기다리므로 여기서 쓰는 스냅샷은 그 결과를 포함한다.
    /// (취소된 태스크도 본문은 끝까지 실행된다 — 협력적 취소.)
    package func runRefreshLoop() async {
        while !Task.isCancelled {
            await refreshIfStale()
            try? await Task.sleep(for: .seconds(Self.refreshPeriod), tolerance: .seconds(Self.refreshTolerance))
        }
        persistIfDirty(force: true)
    }

    /// 즉시 1회 갱신(단, 신선하면 스킵). 진행 중이면 그 완료를 기다리고, 마지막 갱신 후 minRefreshInterval 미만이면 스킵한다.
    package func refreshIfStale() async {
        if scanTask != nil { await scanTask?.value; return }
        if let last = lastRefreshAt, clock().timeIntervalSince(last) < Self.minRefreshInterval { return }
        startScan()
        await scanTask?.value
    }

    /// 신선도 스로틀을 무시하고 1회 스캔한다(진행 중이면 그 완료를 기다린다 — 동시 스캔은 여전히 금지다).
    /// 월 롤오버로 currentMonthUsage 가 nil 이 된 직후처럼 **지금 값이 없다는 것 자체가 이유**일 때만 쓴다.
    /// minRefreshInterval(3초)은 팝오버 여닫이 churn 을 막으라고 있는 것이지, "이번 달 값이 아직 하나도 없다"를
    /// 막으라고 있는 게 아니다 — 그 3초에 걸려 첫 스캔을 미루면 그 달 내내 0 으로 남는다(2026-09-02 결함).
    /// 평상시 경로는 refreshIfStale() 이다(연타는 그쪽 스로틀이 막는다).
    package func refreshNow() async {
        if scanTask != nil { await scanTask?.value; return }
        startScan()
        await scanTask?.value
    }

    /// 진행 중 스캔이 있으면 끝날 때까지 기다린다. 테스트 결정성용 — .utility 백그라운드 태스크를 직접 await.
    package func awaitScanCompletion() async {
        await scanTask?.value
    }

    /// 예약된 비동기 캐시 저장이 모두 디스크에 닿을 때까지 기다린다(테스트 결정성용 — 저장 큐에 장벽을 하나 넣는다).
    package nonisolated func awaitPendingSaves() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            Self.saveQueue.async { continuation.resume() }
        }
    }

    /// 지금 AI 도구 기록을 읽어도 되는가(v0.3.51 — 앱스토어 판의 동의 게이트). Developer ID 판은 언제나 참이다.
    /// 거짓이면 스캔이 **시작되지 않는다**: 파일 하나 stat 하지 않고, 캐시도 디스크에서 읽지 않고, `scanCount` 도 그대로다.
    package var isScanPermitted: Bool {
        AIToolDataConsent.isAllowed(edition: edition, defaults: defaults)
    }

    private func startScan() {
        guard scanTask == nil else { return }
        // ★ 동의 게이트는 **스캔의 유일한 입구**에 건다(v0.3.51). 팝오버 루프(`runRefreshLoop`)·배경 스캔
        //   (`refreshTokenUsageInBackgroundIfDue`)·롤오버 강제 스캔(`refreshNow`) 셋이 전부 이 함수를 지난다 — 호출자마다
        //   걸면 언젠가 하나가 빠진다. 스탬프(lastRefreshAt)도 안 찍는다: 동의하는 순간 다음 루프가 3초 스로틀 없이 바로 돈다.
        guard isScanPermitted else { return }
        isScanning = true
        scanCount += 1
        let now = clock()
        lastRefreshAt = now
        // ★ 테스트 프로세스가 사용자의 실제 홈을 읽는 것을 막는 **단 하나의 지점**(realHomeScanIsBlocked 주석).
        //   막혔으면 실홈 대신 존재하지 않는 샌드박스 홈을 스캔하고, 디스크 캐시도 이어받지 않는다 —
        //   캐시에는 예전 오염분(실홈에서 읽은 값)이 들어 있을 수 있어 그걸 이어받으면 '빈 결과'가 아니게 된다.
        //   결과는 조용한 빈 집계다: 더러워진 것이 없어 저장도 나가지 않고(saveCount 그대로), 총합 0 이라 영속도 없다.
        //   프로덕션에서는 blocked 가 언제나 false 라 아래 세 줄은 예전 값 그대로다.
        let blocked = Self.realHomeScanIsBlocked(homeDirectory: homeDirectory)
        if blocked {
            blockedRealHomeScanCount += 1
            // 흔적을 남긴다(2026-09-11 검토 지적). 프로덕션에서는 이 줄이 **영원히 안 찍혀야** 한다 —
            // 찍혔다면 앱 프로세스가 테스트로 오판된 것이고(예: XCTestConfigurationFilePath 를 물려받은 셸에서 실행),
            // 그 순간 토큰 집계가 조용히 0 이 된다. 그때 Console 에서 이 한 줄이 유일한 단서다. 숫자만 남긴다.
            Self.scanLogger.error("token scan blocked: real home scan refused in test process (count=\(self.blockedRealHomeScanCount, privacy: .public))")
        }
        let home = blocked ? Self.blockedScanHome : homeDirectory
        let codexHome = blocked ? Self.blockedScanHome : codexHomeResolver()
        let claudeConfigDir = blocked ? nil : claudeConfigDirResolver()
        let url = cacheURL
        // 인메모리 캐시가 있으면 그대로 이어받고, 없으면(첫 스캔) 백그라운드에서 디스크 로드 → 증분(=전체) 스캔.
        let inMemory = blocked ? TokenUsageCache() : cache
        scanTask = Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .utility) { () -> TokenUsageIncrementalScanner.Result in
                let base = inMemory ?? TokenUsageCacheStore.load(from: url)
                return TokenUsageIncrementalScanner.update(
                    base, homeDirectory: home, codexHome: codexHome, claudeConfigDir: claudeConfigDir, now: now
                )
            }.value
            guard let self else { return }
            self.cache = result.cache
            // 변경은 즉시 쓰지 않고 더러움만 누적한다 — (a) 저장 간격이 찼을 때만 디스크로.
            self.dirty.formUnion(result.stats.changedParts)
            self.apply(result.usage)
            // 관측값은 스캔이 **완주한 뒤에만** 채운다 — 시작 시점에 찍으면 중간에 죽은 스캔도 "돌았다"로 보여
            // "안 씀(파일 0)"과 "스캐너 죽음(미갱신)"의 구분이 무너진다.
            // 세 소스의 stat 파일 수 합(v0.3.12 에 안티그래비티 합류). 0 은 여전히 "스캔은 돌았고 볼 파일이 없었다"이고,
            // 안티그래비티만 쓰는 사람도 이제 0 이 아니다 — 그 구분이 이 값의 존재 이유다.
            self.lastScanClaudeHomesFound = result.stats.claudeHomesFound
            self.lastScanCodexHomesFound = result.stats.codexHomesFound
            self.lastScanFileCount = result.stats.claudeFilesStatted + result.stats.codexFilesStatted
                + result.stats.antigravityFilesStatted
            self.lastScanAntigravityBlind = result.stats.antigravityBlind
            self.lastScanAntigravityImmutableReads = result.stats.antigravityImmutableReads
            if result.stats.antigravityBlind {
                // 숫자만 남긴다(경로·모델·본문 없음 — 이 스캐너의 프라이버시 규약).
                Self.scanLogger.error(
                    """
                    antigravity blind scan: statted=\(result.stats.antigravityFilesStatted, privacy: .public)                     openFailures=\(result.stats.antigravityOpenFailures, privacy: .public)                     queryFailures=\(result.stats.antigravityQueryFailures, privacy: .public)                     → 이 기기의 안티그래비티 집계가 통째로 0 이다
                    """
                )
            }
            self.lastScanAt = self.clock()
            self.persistIfDirty(force: false)
            self.isScanning = false
            self.scanTask = nil
        }
    }

    /// 더러운 부분을 저장 큐에 예약한다(비동기·직렬). force 가 아니면 마지막 저장 후 saveInterval 미만이면 미룬다.
    /// 예약과 동시에 dirty 를 비우고 시계를 갱신하므로, 그 뒤 스캔이 다시 더럽히면 다음 창에 나간다.
    private func persistIfDirty(force: Bool) {
        guard !dirty.isEmpty, let cache else { return }
        let now = clock()
        if !force, now.timeIntervalSince(lastSaveAt) < Self.saveInterval { return }
        let parts = dirty
        dirty = []
        lastSaveAt = now
        saveCount += 1
        let url = cacheURL
        Self.saveQueue.async {
            TokenUsageCacheStore.save(cache, parts: parts, to: url)
        }
    }

    /// (c) 앱 종료: 더러운 부분을 **동기로** 쓴다. 저장 큐에 sync 로 들어가므로 진행 중이던 비동기 저장이 끝난 뒤 최신
    /// 스냅샷이 마지막에 남는다. 콜드는 이진(수 MB, 0.3초 안 — 12-18 실측), 핫은 수 MB JSON 이라 종료를 잠깐 늦출 뿐이다.
    private func persistForTermination() {
        guard !dirty.isEmpty, let cache else { return }
        let parts = dirty
        dirty = []
        lastSaveAt = clock()
        saveCount += 1
        let url = cacheURL
        Self.saveQueue.sync {
            _ = TokenUsageCacheStore.save(cache, parts: parts, to: url)
        }
    }

    private func apply(_ usage: TokenUsageMonthly) {
        // 인메모리엔 항상 반영해 표시/업로드가 최신 월 집계를 읽게 한다.
        currentMonthUsage = usage
        // 영속(UserDefaults)은 표시할 값이 있을 때만 — 로그가 없는(집계 0) 머신은 재실행 때 다시 부트스트랩한다.
        if usage.total > 0, let data = try? JSONEncoder().encode(usage) {
            defaults.set(data, forKey: Self.snapshotKey)
        }
    }
}
#endif
