import Foundation
import Testing
@testable import check
@testable import CheckCore

// 앱스토어 정식 출시 준비(2026-09-18) — **계정 삭제 RPC 의 소스 계약**.
//
// `20260918120000_delete_my_account.sql` 이 만드는 `public.delete_my_account()` 는 폰(나 탭 → 설정 → 계정 삭제 시트)이
// 비밀번호 재인증 뒤 한 번 부르는 함수다. 서버 계약(SPEC "서버 계약"):
//   · 호출자 본인(auth.uid())의 auth.users 행을 지운다 — 나머지는 FK on delete cascade 로 따라 지워진다.
//   · feedback_reports.user_id 만 on delete set null(본문은 남고 익명이 된다 — 20260910120000 의 결정).
//   · 지우기 전에 내 팀 id 를 모아 두고, 지운 뒤 **남은 멤버가 0명인 그 팀들만** 지운다. 다른 팀은 안 건드린다.
//   · 지우기 **전에** 진행 중 오목 판을 gomoku__settle 로 닫는다(떠나는 사람 기권 → 남는 사람 승 2×판돈). 판돈은 수락 순간
//     두 지갑에서 빠졌고 돌려주는 길은 정산뿐인데, 판 행은 challenger/opponent cascade 로 사라지므로 안 닫으면 남은 사람의
//     판돈이 환불·원장 없이 없어진다(20260916120000 머리말 ★ 운영 절차 — 2026-09-18 검증에서 빠져 있던 것을 잡았다).
//   · 로그인 안 한 호출은 예외. anon 은 실행권이 없고 authenticated 만 있다.
//
// 이 파일은 마이그레이션 **텍스트**를 읽어 그 계약이 글자로 남아 있는지 본다(V0313MigrationArgDefaultTests 와 같은 방식).
// 행동은 로컬 Postgres 하네스(replay-harness-v2 · 체인 99개 재생 뒤 파일 안 프로브 + 사용자 흉내 테스트)가 증명했고,
// 여기서는 그 행동을 만드는 문장이 사라지거나 넓어지는 것을 잡는다 — 특히 **다른 사람 행을 지우는 delete 가 끼어드는 것**.
// 그 단언은 접두 검색이 아니라 **허용 목록 정확 일치**다: 첫 판(2026-09-18)의 `contains("v_uid")` 검사는
// `where user_id <> v_uid` 같은 본인 **제외** 조건도 통과시켰다(뮤턴트 실증). 문장 전문이 셋과 같아야 초록이다.
//
// 하우스 규칙: `--` 줄 주석을 걷어내고 본다(안 걷어내면 설명을 지워야만 초록이 되는 테스트가 된다).
//
// 2026-10-05(0.3.43): `20261005160000_chess_duel.sql` §7A.3 이 이 함수를 **의도적으로** 다시 만든다 — 진행 중 체스 판을
// `chess__settle(…, 'abandoned')` 로 닫는 절을 더한다. 아래 §① 의 `deleteAccountLaterRedefinitionsAllowed` 가 그 덮어쓰기를
// 허용하면서 **근거(체스 정산)와 이 파일이 지키던 것(오목 기권 정산 · 판돈 잠금 · 신원 게이트)이 그 본문에 남아 있는지**
// 를 잰다. 나머지 절(②~⑤)은 여전히 정본 20260918120000 의 본문을 읽는다.
//
// 2026-10-21(0.3.60): `20261021120000_tetris_duel.sql` §7A.2 가 한 번 더 다시 만든다 — 진행 중 테트리스 판을
// `tetris__settle(…, 'abandoned')` 로 닫는 절과 세 게임 상대의 지갑 키를 한 번에 정렬해 잡는 모으기를 더했다. 같은 표에 등록했다.
//
// 2026-11-03(0.3.69): `20261103120000_rummy.sql` §50.2 가 또 다시 만든다 — 아잉 큐브 자리를 정리한다(playing 은
// `rummy__forfeit(…, 'account_deleted')` 기권, joined 는 방장이면 방 cancelled · 아니면 left). 지갑 키는 같은 판 전원을
// 세 게임 상대와 **한 번의 정렬**로 잡는다. 같은 표에 등록했다(테트리스 키는 그 파일 본문을 그대로 잰다).
//
// 2026-11-03(출시 판 미정): 아잉 뒤집기 `20261108200000_reversi.sql` §9 가 또 다시 만든다 — 진행 중 리버시 판을
// `reversi__settle(…, 'abandoned')` 로 닫고, 그 판의 두 사람을 네 게임 상대와 한 번의 정렬로 잡는다. 같은 표에 등록했다.

// MARK: - 마이그레이션 찾기

private struct DeleteAccountContractError: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}

private let deleteAccountMigrationName = "20260918120000_delete_my_account.sql"
private let deleteAccountFunction = "delete_my_account"

/// `supabase/` 는 .gitignore 라 워크트리에 없을 수 있다 — 조상을 훑어 올라가며 `supabase/migrations` 가 있는 첫 디렉토리를
/// 잡는다(워크트리면 `.claude/worktrees/<이름>` 을 지나 저장소 루트에서). `CHECK_MIGRATIONS_DIR` 로 덮어쓸 수 있다.
private func deleteAccountMigrationsDirectory() throws -> URL {
    if let override = ProcessInfo.processInfo.environment["CHECK_MIGRATIONS_DIR"], !override.isEmpty {
        let url = URL(fileURLWithPath: override, isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DeleteAccountContractError("CHECK_MIGRATIONS_DIR 가 가리키는 디렉토리가 없다: \(override)")
        }
        return url
    }
    var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    var visited: [String] = []
    while directory.path != "/" {
        let candidate = directory.appendingPathComponent("supabase/migrations", isDirectory: true)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return candidate
        }
        visited.append(directory.path)
        directory = directory.deletingLastPathComponent()
    }
    throw DeleteAccountContractError(
        "supabase/migrations 를 못 찾았다. 훑은 조상: \(visited.joined(separator: ", ")). "
            + "워크트리라면 'cp -R /Users/yesung/check/supabase ./supabase' 로 들여오거나 CHECK_MIGRATIONS_DIR 로 알려 줘라."
    )
}

/// `--` 줄 주석을 걷어낸다.
private func stripLineComments(_ sql: String) -> String {
    sql.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
        if let range = line.range(of: "--") { return line[line.startIndex..<range.lowerBound] }
        return line
    }.joined(separator: "\n")
}

/// 공백을 한 칸으로 접어 문장 모양 비교를 줄바꿈·들여쓰기와 무관하게 한다.
private func squashWhitespace(_ sql: String) -> String {
    sql.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func deleteAccountMigrationSQL() throws -> (raw: String, sql: String) {
    let file = try deleteAccountMigrationsDirectory().appendingPathComponent(deleteAccountMigrationName)
    guard FileManager.default.fileExists(atPath: file.path) else {
        throw DeleteAccountContractError("\(deleteAccountMigrationName) 이 \(file.deletingLastPathComponent().path) 에 없다")
    }
    let raw = try String(contentsOf: file, encoding: .utf8)
    return (raw, stripLineComments(raw))
}

/// 함수 본문: `create or replace function public.delete_my_account()` 뒤의 `$fn$ … $fn$` 사이.
private func deleteAccountFunctionBody(_ sql: String) throws -> String {
    guard let header = sql.range(of: "create or replace function public.\(deleteAccountFunction)()", options: .caseInsensitive) else {
        throw DeleteAccountContractError("create or replace function public.\(deleteAccountFunction)() 헤더가 없다")
    }
    let afterHeader = sql[header.upperBound...]
    guard let open = afterHeader.range(of: "$fn$") else {
        throw DeleteAccountContractError("함수 본문의 달러 인용($fn$)이 없다")
    }
    let afterOpen = afterHeader[open.upperBound...]
    guard let close = afterOpen.range(of: "$fn$") else {
        throw DeleteAccountContractError("함수 본문의 닫는 달러 인용($fn$)이 없다")
    }
    return String(afterOpen[afterOpen.startIndex..<close.lowerBound])
}

/// 함수 헤더(create … as $fn$ 직전까지) — 속성 줄(security definer · set search_path)이 여기 있다.
private func deleteAccountFunctionHeader(_ sql: String) throws -> String {
    guard let header = sql.range(of: "create or replace function public.\(deleteAccountFunction)()", options: .caseInsensitive) else {
        throw DeleteAccountContractError("create or replace function public.\(deleteAccountFunction)() 헤더가 없다")
    }
    let afterHeader = sql[header.lowerBound...]
    guard let open = afterHeader.range(of: "$fn$") else {
        throw DeleteAccountContractError("함수 본문의 달러 인용($fn$)이 없다")
    }
    return squashWhitespace(String(afterHeader[afterHeader.startIndex..<open.lowerBound])).lowercased()
}

/// 본문 안의 `delete from …;` 문장들(세미콜론까지, 공백 접음, 소문자).
private func deleteStatements(in body: String) -> [String] {
    let squashed = squashWhitespace(body).lowercased()
    var statements: [String] = []
    var searchRange = squashed.startIndex..<squashed.endIndex
    while let start = squashed.range(of: "delete from", range: searchRange) {
        guard let end = squashed.range(of: ";", range: start.upperBound..<squashed.endIndex) else { break }
        statements.append(String(squashed[start.lowerBound..<end.upperBound]))
        searchRange = end.upperBound..<squashed.endIndex
    }
    return statements
}

// MARK: - ① 정의 · 속성

@Test
func 계정삭제_함수는_definer_이고_search_path_가_고정이다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let header = try deleteAccountFunctionHeader(sql)
    #expect(header.contains("returns void"), "반환형이 void 가 아니다(폰은 본문 없이 200/204 만 본다): \(header)")
    #expect(header.contains("language plpgsql"), "plpgsql 이 아니다: \(header)")
    #expect(header.contains("security definer"), "security definer 가 빠졌다 — authenticated 는 auth.users 를 못 지운다: \(header)")
    #expect(header.contains("set search_path = public"), "search_path 고정이 빠졌다(definer 함수의 필수 자물쇠): \(header)")
    #expect(!header.contains("security invoker"), "invoker 로 바뀌었다: \(header)")
}

/// 뒤 번호 파일이 `delete_my_account` 를 **일부러** 다시 만드는 자리 — 같은 저장소의 선례 두 곳과 같은 모양이다
/// (`V0333BlockReportMigrationTests.laterRedefinitionsAllowed` · `V0341GomokuRankingMigrationTests.t41IntendedGomokuRewrites`).
/// `why` 는 사람이 읽는 근거고, `required` 는 **그 근거가 본문에 실제로 남아 있는지 재는 자**다 — "그 파일은 봐준다"로
/// 끝내면 다음 덮어쓰기를 아무도 못 본다. 그래서 두 갈래를 **둘 다** 센다: 덮어쓴 ㉠ **이유**(체스 판을 닫는다)와
/// ㉡ 이 파일이 원래 **지키던 것**(오목 판 기권 정산 · 판돈 지갑 잠금 · 신원 게이트 · 지우는 범위).
///
/// 2026-10-05 체스(20261005160000 §7A.3)가 왜 덮어썼는가: `chess_matches.white/black` 도 auth.users 에 on delete cascade 라,
/// 진행 중 체스 판을 `chess__settle(…, 'abandoned')` 로 **먼저** 닫지 않으면 계정 삭제가 판 행을 날리고 수락 순간 양쪽에서
/// 빠진 판돈(`spend:chess:stake:<판>`)을 돌려줄 길이 원리적으로 없어진다 — 적대 검증이 P0 으로 잡은 자리다(수리 전 실측:
/// 판돈 5로 둘 다 100→95 → delete_my_account() 예외 없이 성공 → 판 0행 · 남은 사람 95 그대로 · prize/refund 장부 0행 =
/// **루비 10 소각**). 운영 e2e 12번이 실서버에서 남은 사람 +10 환급을 확인했다. 사유는 기권이 아니라 'abandoned' 다
/// (떠난 사람이 둘 수 없게 된 판 — `chess_matches.end_reason` 주석이 그 글자를 이 자리에 못 박아 뒀다).
private let deleteAccountLaterRedefinitionsAllowed:
    [String: (why: String, required: [String], settlesBeforeAuthDelete: [String])] = [
        "20261005160000_chess_duel.sql:delete_my_account": (
            "체스 판을 닫는다 — 진행 중 판을 abandoned 로 정산해야 상대 판돈이 소각되지 않는다(chess_duel §7A.3)",
            [
                // ㉠ 덮어쓴 이유. 이 셋 중 하나라도 빠지면 '이유 없는 덮어쓰기'이고 소각 P0 이 그대로 돌아온다.
                "from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)",
                "perform public.chess__settle(v_cmatch.id, case when v_cmatch.white = v_uid then 'black_win' else 'white_win' end, 'abandoned');",
                "if exists (select 1 from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)) then raise exception",
                // ㉡ 원래 이 파일(20260918120000)이 지키던 것 — 베껴 쓰다 한 절을 빠뜨리는 그 사고가 여기서 걸린다.
                "perform public.gomoku__settle(v_match.id, case when v_match.black = v_uid then 'white_win' else 'black_win' end, 'resign');",
                "if exists (select 1 from public.gomoku_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception",
                "perform pg_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text));",
                "order by k.uid",
                "v_uid uuid := auth.uid();",
                "raise exception 'authentication required' using errcode = '28000';",
                "delete from auth.users where id = v_uid;",
                "delete from public.teams t where t.id = any(v_teams) and not exists (select 1 from public.memberships m where m.team_id = t.id);",
            ],
            // 토큰이 **있다**는 것만으로는 순서가 안 잡힌다 — 정산은 auth.users 삭제보다 앞이어야 한다.
            ["perform public.gomoku__settle(", "perform public.chess__settle("]
        ),
        // 2026-10-21 테트리스(20261021120000 §7A.2)가 왜 덮어썼는가: `tetris_matches.challenger/opponent` 도 auth.users 에
        // on delete cascade 라, 진행 중 테트리스 판을 먼저 닫지 않으면 수락 순간 양쪽에서 빠진 판돈
        // (`spend:tetris:stake:<판>`)이 체스 때와 똑같이 소각된다. 떠나는 사람 패 'abandoned' → 남는 사람이
        // 2×판돈 − duel_fee 를 받는다(수수료는 tetris__settle 이 뗀다). 지갑 키는 세 게임의 상대를 **한 번의 정렬**로 잡고,
        // 잡은 뒤 판 참가자를 다시 모아 빠진 키는 try 로만 잡는다(못 잡으면 정산 전에 40001 — 리뷰 R1 의 교착 수리).
        // 이 파일이 체인의 **마지막 정의**이므로 체스 절(20261005160000 이 더한 것)도 여기서 다시 잰다.
        "20261021120000_tetris_duel.sql:delete_my_account": (
            "테트리스 판을 닫는다 — 진행 중 판을 abandoned 로 정산해야 상대 판돈이 소각되지 않는다(tetris_duel §7A.2) · 지갑 키는 한 번의 정렬",
            [
                // ㉠ 덮어쓴 이유 — 테트리스 판 정산과 그 상대의 지갑 키.
                // 테트리스 상대는 **정렬해서 기다리는** 키 집합(v_keys)에 있어야 한다. 뒤의 다시 모으기(v_late)도 같은
                // union 을 쓰므로 `… ) k` 까지만 재면 정렬 집합에서 테트리스를 빼도 초록이다(뮤턴트 m6 실측) — 그래서
                // 그 집합을 닫고 곧바로 기다리는 잠금으로 들어가는 자리까지 함께 잰다.
                "union select unnest(array[g.challenger, g.opponent]) from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent)) k; foreach v_key in array v_keys loop perform pg_advisory_xact_lock(",
                "for v_tmatch in select g.id, g.challenger from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent) order by g.id loop",
                "perform public.tetris__settle(v_tmatch.id, case when v_tmatch.challenger = v_uid then 'opponent_win' else 'challenger_win' end, 'abandoned');",
                "if exists (select 1 from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent)) then raise exception",
                // 잠금 뒤 다시 모은 늦은 키는 기다리지 않는다(정렬 밖에서 기다리면 40P01) — 못 잡으면 정산 전에 재시도 코드로 멈춘다.
                "if not pg_try_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text)) then raise exception",
                "using errcode = '40001';",
                // 체스 절(20261005160000)은 그대로 — 베껴 쓰다 빠뜨리면 체스 판돈 소각 P0 이 돌아온다.
                "from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)",
                "perform public.chess__settle(v_cmatch.id, case when v_cmatch.white = v_uid then 'black_win' else 'white_win' end, 'abandoned');",
                "if exists (select 1 from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)) then raise exception",
                // ㉡ 원래 이 파일(20260918120000)이 지키던 것.
                "perform public.gomoku__settle(v_match.id, case when v_match.black = v_uid then 'white_win' else 'black_win' end, 'resign');",
                "if exists (select 1 from public.gomoku_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception",
                "perform pg_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text));",
                "order by k.uid",
                "v_uid uuid := auth.uid();",
                "raise exception 'authentication required' using errcode = '28000';",
                "delete from auth.users where id = v_uid;",
                "delete from public.teams t where t.id = any(v_teams) and not exists (select 1 from public.memberships m where m.team_id = t.id);",
            ],
            ["perform public.gomoku__settle(", "perform public.chess__settle(", "perform public.tetris__settle("]
        ),
        // 2026-11-03 아잉 큐브(20261103120000 §50.2)가 왜 덮어썼는가: rummy_seats.user_id 가 auth.users 에 on delete cascade 라
        // 진행 중 판의 내 자리 행만 사라지고 판은 남는다(남은 사람 판돈 정산이 흔들린다) · 모으는 방의 방장이면 host 가 set null 이 돼
        // 방장 없는 방이 남는다. playing → rummy__lock 뒤 rummy__forfeit('account_deleted')(기권 = 꼴찌, 남은 사람끼리 계속 ·
        // 1명이면 정산), joined → 방장이면 방 cancelled, 아니면 left. 지갑 키는 같은 판 **모든 자리** 사용자를 세 게임 상대와 한 번의 정렬로.
        "20261103120000_rummy.sql:delete_my_account": (
            "아잉 큐브 자리를 정리한다 — playing 은 기권(account_deleted), joined 는 방 닫기/나가기 · 지갑 키는 같은 판 전원을 한 번의 정렬로",
            [
                // ㉠ 덮어쓴 이유 — 정렬 집합에 테트리스와 아잉 큐브가 둘 다 있고 곧바로 기다리는 잠금으로 들어간다(뮤턴트 m6 과 같은 까닭).
                "union select unnest(array[g.challenger, g.opponent]) from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent) union select s2.user_id from public.rummy_seats s1 join public.rummy_seats s2 on s2.match_id = s1.match_id where s1.user_id = v_uid and s1.state in ('joined', 'playing')) k; foreach v_key in array v_keys loop perform pg_advisory_xact_lock(",
                // 늦은 키(잠금 뒤 다시 모으기)에도 아잉 큐브가 있다.
                "where s1.user_id = v_uid and s1.state in ('joined', 'playing')) k where not (k.uid = any (v_keys));",
                "for v_rmatch in select s.match_id, s.state from public.rummy_seats s where s.user_id = v_uid and s.state in ('playing', 'joined') order by s.match_id loop",
                "perform public.rummy__lock(v_rmatch.match_id);",
                "perform public.rummy__forfeit(v_rmatch.match_id, v_uid, 'account_deleted');",
                "update public.rummy_matches m set status = 'cancelled' where m.id = v_rmatch.match_id and m.status = 'forming';",
                "if exists (select 1 from public.rummy_seats s where s.user_id = v_uid and s.state in ('playing', 'joined')) then raise exception",
                // 테트리스 절(20261021120000)
                "for v_tmatch in select g.id, g.challenger from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent) order by g.id loop",
                "perform public.tetris__settle(v_tmatch.id, case when v_tmatch.challenger = v_uid then 'opponent_win' else 'challenger_win' end, 'abandoned');",
                "if exists (select 1 from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent)) then raise exception",
                "if not pg_try_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text)) then raise exception",
                "using errcode = '40001';",
                // 체스 절(20261005160000)
                "from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)",
                "perform public.chess__settle(v_cmatch.id, case when v_cmatch.white = v_uid then 'black_win' else 'white_win' end, 'abandoned');",
                "if exists (select 1 from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)) then raise exception",
                // ㉡ 원래 이 파일(20260918120000)이 지키던 것
                "perform public.gomoku__settle(v_match.id, case when v_match.black = v_uid then 'white_win' else 'black_win' end, 'resign');",
                "if exists (select 1 from public.gomoku_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception",
                "perform pg_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text));",
                "order by k.uid",
                "v_uid uuid := auth.uid();",
                "raise exception 'authentication required' using errcode = '28000';",
                "delete from auth.users where id = v_uid;",
                "delete from public.teams t where t.id = any(v_teams) and not exists (select 1 from public.memberships m where m.team_id = t.id);",
            ],
            ["perform public.gomoku__settle(", "perform public.chess__settle(", "perform public.tetris__settle(", "perform public.rummy__forfeit("]
        ),
        // 아잉 뒤집기(20261108200000 §9 핀형 — 출시 판 미정)가 왜 덮어썼는가: reversi_matches.challenger/opponent 가 auth.users 에
        // on delete cascade 라, 진행 중 리버시 판을 먼저 닫지 않으면 수락 순간 양쪽에서 빠진 판돈(`spend:reversi:stake:<판>`)이 체스·테트리스
        // 때와 똑같이 소각된다. 떠나는 사람 패 'abandoned' → 남는 사람이 2×판돈을 받는다(수수료 0 — reversi__settle). 판 행은 정산 전에
        // for update 로 잡는다. 지갑 키는 리버시 판의 두 사람(= reversi__settle 이 잡을 키)을 네 게임 상대와 **한 번의 정렬**로 잡고,
        // 잠근 뒤 다시 모으는 늦은 키에도 같은 줄이 있다. 본문은 생성기(FLIP/server/build.py)가 저장소 최신 정의(20261103120000 §50.2)에
        // ★ 조각만 끼워 조립했고(조각을 빼면 한 글자도 같음을 조립 때 단언), 적용 순간 §1 ③ 이 직전 md5 를 가드한다.
        // 이 파일이 체인의 **마지막 정의**가 되므로 큐브·테트리스·체스·오목 절과 이 파일이 지키던 것도 여기서 다시 잰다.
        // (초안은 승인 전까지 supabase/migrations 밖에 있다 — 그동안 이 줄은 '등록했는데 파일에 없는 덮어쓰기'로 빨갛다. 출시 때
        //  초안이 들어오는 순간 맞는 쪽을 골랐다: 이 줄이 없으면 그 순간 '근거 없는 덮어쓰기'로 빨갛다.)
        "20261108200000_reversi.sql:delete_my_account": (
            "아잉 뒤집기 판을 닫는다 — 진행 중 판을 abandoned 로 정산해야 상대 판돈이 소각되지 않는다(reversi §9) · 지갑 키는 다섯 게임 한 번의 정렬",
            [
                // ㉠ 덮어쓴 이유 — 정렬 집합에 리버시 줄이 테트리스와 큐브 사이에 있고 곧바로 기다리는 잠금으로 들어간다(뮤턴트 m6 과 같은 까닭:
                //    `… ) k` 까지만 재면 정렬 집합에서 리버시를 빼도 늦은 키 쪽 같은 줄 때문에 초록이다).
                "union select unnest(array[g.challenger, g.opponent]) from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent) union select unnest(array[g.black, g.white]) from public.reversi_matches g where g.status = 'active' and v_uid in (g.black, g.white) union select s2.user_id from public.rummy_seats s1 join public.rummy_seats s2 on s2.match_id = s1.match_id where s1.user_id = v_uid and s1.state in ('joined', 'playing')) k; foreach v_key in array v_keys loop perform pg_advisory_xact_lock(",
                // 늦은 키(잠금 뒤 다시 모으기)에도 리버시 줄이 있다.
                "union select unnest(array[g.black, g.white]) from public.reversi_matches g where g.status = 'active' and v_uid in (g.black, g.white) union select s2.user_id from public.rummy_seats s1 join public.rummy_seats s2 on s2.match_id = s1.match_id where s1.user_id = v_uid and s1.state in ('joined', 'playing')) k where not (k.uid = any (v_keys));",
                "for v_rvmatch in select g.id, g.black from public.reversi_matches g where g.status = 'active' and v_uid in (g.black, g.white) order by g.id loop perform 1 from public.reversi_matches g where g.id = v_rvmatch.id for update;",
                "perform public.reversi__settle(v_rvmatch.id, case when v_rvmatch.black = v_uid then 'white_win' else 'black_win' end, 'abandoned');",
                "if exists (select 1 from public.reversi_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception",
                // 큐브 절(20261103120000)
                "for v_rmatch in select s.match_id, s.state from public.rummy_seats s where s.user_id = v_uid and s.state in ('playing', 'joined') order by s.match_id loop",
                "perform public.rummy__lock(v_rmatch.match_id);",
                "perform public.rummy__forfeit(v_rmatch.match_id, v_uid, 'account_deleted');",
                "update public.rummy_matches m set status = 'cancelled' where m.id = v_rmatch.match_id and m.status = 'forming';",
                "if exists (select 1 from public.rummy_seats s where s.user_id = v_uid and s.state in ('playing', 'joined')) then raise exception",
                // 테트리스 절(20261021120000)
                "for v_tmatch in select g.id, g.challenger from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent) order by g.id loop",
                "perform public.tetris__settle(v_tmatch.id, case when v_tmatch.challenger = v_uid then 'opponent_win' else 'challenger_win' end, 'abandoned');",
                "if exists (select 1 from public.tetris_matches g where g.status = 'active' and v_uid in (g.challenger, g.opponent)) then raise exception",
                "if not pg_try_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text)) then raise exception",
                "using errcode = '40001';",
                // 체스 절(20261005160000)
                "from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)",
                "perform public.chess__settle(v_cmatch.id, case when v_cmatch.white = v_uid then 'black_win' else 'white_win' end, 'abandoned');",
                "if exists (select 1 from public.chess_matches g where g.status = 'active' and v_uid in (g.white, g.black)) then raise exception",
                // ㉡ 원래 이 파일(20260918120000)이 지키던 것
                "perform public.gomoku__settle(v_match.id, case when v_match.black = v_uid then 'white_win' else 'black_win' end, 'resign');",
                "if exists (select 1 from public.gomoku_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception",
                "perform pg_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text));",
                "order by k.uid",
                "v_uid uuid := auth.uid();",
                "raise exception 'authentication required' using errcode = '28000';",
                "delete from auth.users where id = v_uid;",
                "delete from public.teams t where t.id = any(v_teams) and not exists (select 1 from public.memberships m where m.team_id = t.id);",
            ],
            ["perform public.gomoku__settle(", "perform public.chess__settle(", "perform public.tetris__settle(",
             "perform public.rummy__forfeit(", "perform public.reversi__settle("]
        ),
    ]

@Test
func 계정삭제_함수의_최종_정의는_이_파일이거나_근거를_재는_덮어쓰기뿐이다() throws {
    // 없으면: 뒤 번호 파일이 create or replace 로 본문을 베껴 쓰면서 정산 한 절을 빠뜨려도 초록이다(20260917140000 머리말의
    // 전례 — 다시 정의가 검사를 조용히 지웠다). 운영에서 보이는 모습은 "삭제는 성공했는데 남은 사람 루비가 안 돌아옴"이고,
    // 원장이 없으니 사후 복원도 못 한다. 그래서 덮어쓰기를 **금지**하는 게 아니라 **근거를 재서** 통과시킨다.
    let directory = try deleteAccountMigrationsDirectory()
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "sql" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    var defining: [String] = []
    for file in files {
        let sql = stripLineComments(try String(contentsOf: file, encoding: .utf8)).lowercased()
        if sql.contains("function public.\(deleteAccountFunction)()")
            && (sql.contains("create or replace function public.\(deleteAccountFunction)()")
                || sql.contains("create function public.\(deleteAccountFunction)()")) {
            defining.append(file.lastPathComponent)
        }
    }
    // 정본은 여전히 이 파일이고(체인 순서상 첫 정의), 이 파일의 §① ~ ⑤ 단언이 그 본문을 잰다.
    #expect(defining.first == deleteAccountMigrationName,
            "delete_my_account 를 처음 정의하는 파일이 \(String(describing: defining.first)) 다 — 이 파일의 단언이 정본이 아닌 것을 재고 있다: \(defining)")

    var allowedSeen: Set<String> = []
    for name in defining.dropFirst() {
        let key = "\(name):\(deleteAccountFunction)"
        guard let rewrite = deleteAccountLaterRedefinitionsAllowed[key] else {
            Issue.record("\(key): 뒤 파일이 delete_my_account 를 다시 정의한다 — deleteAccountLaterRedefinitionsAllowed 에 근거(why)와 측정 토큰을 적어라. 전체 정의 목록: \(defining)")
            continue
        }
        allowedSeen.insert(key)
        let sql = stripLineComments(try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8))
        guard let body = try? deleteAccountFunctionBody(sql) else {
            Issue.record("\(key): 등록된 덮어쓰기인데 함수 본문($fn$)을 못 떴다 — 측정이 공허하다")
            continue
        }
        let flat = squashWhitespace(body).lowercased()
        for token in rewrite.required {
            #expect(flat.contains(token),
                    "\(key)(\(rewrite.why)): '\(token)' 이 덮어쓴 본문에 없다 — 등록한 근거가 사라졌거나 정본이 지키던 절을 빠뜨렸다")
        }
        // 순서: 정산 → auth.users 삭제. 뒤면 판 행이 cascade 로 이미 사라져 정산할 것이 없다(= 판돈 소각).
        if let authDelete = flat.range(of: "delete from auth.users where id = v_uid") {
            for settle in rewrite.settlesBeforeAuthDelete {
                guard let call = flat.range(of: settle) else { continue } // 없으면 위 required 가 이미 빨갛다
                #expect(call.upperBound <= authDelete.lowerBound,
                        "\(key): '\(settle)' 가 auth.users 삭제보다 뒤다 — 판 행이 cascade 로 사라진 뒤에는 돌려줄 길이 없다")
            }
        }
    }
    // 등록해 둔 덮어쓰기가 파일에 없으면 목록이 낡은 것이다(파일 이름이 바뀌거나 그 파일이 사라지면 측정이 공허하게 초록이 된다).
    #expect(allowedSeen == Set(deleteAccountLaterRedefinitionsAllowed.keys),
            "등록했는데 파일에 없는 덮어쓰기: \(Set(deleteAccountLaterRedefinitionsAllowed.keys).subtracting(allowedSeen)) — 목록을 고쳐라")
}

// MARK: - ② 신원 게이트 · 실행권

@Test
func 계정삭제는_auth_uid_로만_대상을_정하고_비로그인은_예외다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let body = squashWhitespace(try deleteAccountFunctionBody(sql)).lowercased()
    #expect(body.contains("v_uid uuid := auth.uid()"), "대상이 auth.uid() 가 아니다 — 인자로 남의 id 를 받으면 안 된다: \(body.prefix(200))")
    #expect(body.contains("if v_uid is null then raise exception"), "비로그인(uid null) 게이트가 없다")
    #expect(body.contains("errcode = '28000'"), "비로그인 예외의 SQLSTATE 가 28000(invalid_authorization_specification)이 아니다 — PostgREST 가 403 으로 옮기는 코드다")
    // 인자를 받지 않는다 — 헤더가 `()` 인 것을 ① 이 잡고, 본문에 p_ 인자 참조가 없는지 여기서 본다.
    #expect(!body.contains(" p_"), "본문이 p_ 인자를 읽는다 — 이 함수는 인자가 없어야 한다(누구를 지울지는 토큰이 정한다)")
}

@Test
func 계정삭제_실행권은_authenticated_에게만_있다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let flat = squashWhitespace(sql).lowercased()
    #expect(flat.contains("revoke all on function public.delete_my_account() from public, anon"),
            "public·anon 회수 줄이 없다 — Supabase 는 새 함수에 anon 실행권을 딸려 보낸다")
    #expect(flat.contains("grant execute on function public.delete_my_account() to authenticated"),
            "authenticated 에게 주는 줄이 없다")
    #expect(!flat.contains("to anon, authenticated") && !flat.contains("delete_my_account() to anon"),
            "anon 에게 실행권을 준다")
    #expect(!flat.contains("grant execute on function public.delete_my_account() to public"), "public 에게 실행권을 준다")
    // 사후 단언이 카탈로그로 되묻는다(글자가 아니라 has_function_privilege).
    #expect(flat.contains("has_function_privilege('anon'"), "anon 차단을 카탈로그로 되묻는 사후 단언이 없다")
    #expect(flat.contains("has_function_privilege('authenticated'"), "authenticated 허용을 카탈로그로 되묻는 사후 단언이 없다")
}

// MARK: - ③ 무엇을 지우는가 — 본인 행과 빈 팀뿐

/// 본문의 delete 문 **허용 목록** — 이 셋과 전문이 같아야 한다. 하나라도 다르거나(조건이 넓어짐 · `<>` 로 본인 제외),
/// 넷째 문장이 생기면 빨강. 새 delete 가 정말 필요해지면 그 문장 전문을 여기 더하고 마이그레이션 머리말에 이유를 적어라.
private let deleteAccountAllowedDeletes: [String] = [
    "delete from storage.objects where bucket_id = 'avatars' and name = v_uid::text || '.jpg';",
    "delete from auth.users where id = v_uid;",
    "delete from public.teams t where t.id = any(v_teams) and not exists (select 1 from public.memberships m where m.team_id = t.id);",
]

/// 본문의 `perform …` 문장이 부를 수 있는 것 — 지갑 키 잠금 · 오목 정산 한 벌 · 팀 행 잠금. 다른 perform 이 끼어들면 빨강.
private let deleteAccountAllowedPerformPrefixes: [String] = [
    "perform pg_advisory_xact_lock(hashtext('ultra_wallet:' || ",
    "perform public.gomoku__settle(",
    "perform 1 from public.teams t where t.id = any(v_teams) for update",
]

/// 본문을 `;` 로 나눈 문장들(공백 접음 · 소문자 · 앞뒤 공백 제거). plpgsql 의 begin/if/for 머리도 한 조각으로 나온다.
private func bodyStatements(in body: String) -> [String] {
    squashWhitespace(body).lowercased().split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

@Test
func 계정삭제의_delete_문은_허용_목록_셋과_전문이_같다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let body = try deleteAccountFunctionBody(sql)
    let statements = deleteStatements(in: body)

    // 정확 일치 — 순서까지. `contains("v_uid")` 류의 접두 검색은 `where user_id <> v_uid` 를 통과시켰다(2026-09-18 뮤턴트 실증).
    #expect(statements == deleteAccountAllowedDeletes,
            "본문의 delete 문이 허용 목록과 다르다.\n실제: \(statements)\n허용: \(deleteAccountAllowedDeletes)")

    // 직접 쓰기는 그 delete 셋뿐이다 — update/insert/truncate/execute 문장은 본문에 없다.
    // 루비·판 정산은 gomoku__settle 한 벌을 부른다(그 함수가 profiles·ruby_ledger 를 적는다). 손으로 적기 시작하면 두 벌이 된다.
    let pieces = bodyStatements(in: body)
    for piece in pieces {
        for keyword in ["update ", "insert ", "truncate ", "execute "] where piece.hasPrefix(keyword) {
            #expect(Bool(false), "본문에 직접 쓰기 문장이 있다(\(keyword.trimmingCharacters(in: .whitespaces))): \(piece)")
        }
        if piece.hasPrefix("perform ") {
            #expect(deleteAccountAllowedPerformPrefixes.contains { piece.hasPrefix($0) },
                    "허용되지 않은 perform 이 있다: \(piece)")
        }
    }
    let flatBody = squashWhitespace(body).lowercased()
    #expect(!flatBody.contains("truncate"), "truncate 가 있다")
    #expect(!flatBody.contains("feedback_reports"), "제보함을 건드린다 — 제보는 set null 로 익명화되고 남아야 한다")
}

@Test
func 계정삭제_delete_허용_목록은_본인과_내_팀으로만_묶여_있다() {
    // 허용 목록 자체의 자기 검사 — 목록을 고치는 사람이 남의 행에 닿는 문장을 넣지 못하게.
    for statement in deleteAccountAllowedDeletes {
        #expect(statement.contains(" where "), "where 없는 delete: \(statement)")
        #expect(statement.contains("= v_uid") || statement.contains("any(v_teams)"),
                "본인(= v_uid)·내 팀(any(v_teams))로 묶이지 않았다: \(statement)")
        #expect(!statement.contains("<>") && !statement.contains("!=") && !statement.contains(" not in "),
                "본인·내 팀을 **제외**하는 조건이 있다: \(statement)")
        #expect(!statement.contains(" or "), "or 로 조건이 넓어졌다: \(statement)")
    }
    // cascade 가 지우는 표를 손으로 지우지 않는다(손으로 지우기 시작하면 FK 규칙과 두 벌이 된다).
    for table in ["public.profiles", "public.memberships", "public.work_sessions", "public.work_statuses", "public.messages",
                  "public.todo_items", "public.client_devices", "public.ruby_ledger", "public.pokes", "public.gomoku_matches",
                  "public.feedback_reports"] {
        #expect(!deleteAccountAllowedDeletes.contains { $0.contains("delete from \(table)") }, "\(table) 을 손으로 지운다 — cascade 에 맡겨라")
    }
}

@Test
func 계정삭제는_내_팀을_먼저_적어_두고_남은_멤버가_0명인_팀만_지운다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let body = squashWhitespace(try deleteAccountFunctionBody(sql)).lowercased()

    // 순서: 팀 id 수집 → 팀 행 잠금 → auth.users 삭제 → 빈 팀 삭제. memberships 가 cascade 로 사라진 뒤에는 되물을 수 없다.
    let collect = try #require(body.range(of: "from public.memberships m where m.user_id = v_uid"), "내 팀 id 를 모으는 select 가 없다")
    #expect(body[..<collect.lowerBound].contains("array_agg(m.team_id)"), "팀 id 를 배열로 모으지 않는다")
    let lock = try #require(body.range(of: "for update"), "팀 행 잠금(for update)이 없다 — join_team 과 경합하면 방금 들어온 사람의 팀이 사라진다")
    let authDelete = try #require(body.range(of: "delete from auth.users where id = v_uid"), "auth.users 삭제가 없다")
    let teamDelete = try #require(body.range(of: "delete from public.teams t where t.id = any(v_teams)"), "빈 팀 정리 문장이 없다")
    #expect(collect.upperBound <= lock.lowerBound, "팀 id 수집이 잠금보다 뒤다")
    #expect(lock.upperBound <= authDelete.lowerBound, "잠금이 auth.users 삭제보다 뒤다")
    #expect(authDelete.upperBound <= teamDelete.lowerBound, "빈 팀 정리가 auth.users 삭제보다 앞이다(그때는 내 멤버십이 아직 있어 0명이 아니다)")

    // '남은 멤버 0명' 조건이 그 delete 문에 붙어 있다.
    let teamStatement = try #require(deleteStatements(in: body).first { $0.contains("delete from public.teams") })
    #expect(teamStatement.contains("not exists (select 1 from public.memberships m where m.team_id = t.id)"),
            "빈 팀 조건이 다르다: \(teamStatement)")
}

// MARK: - ③-b 진행 중 오목 판 — 지우기 전에 정산(남은 사람의 판돈)

@Test
func 계정삭제는_진행_중_오목_판을_기권_정산한_뒤에_auth_users_를_지운다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let body = squashWhitespace(try deleteAccountFunctionBody(sql)).lowercased()

    // 정산 호출이 있고, auth.users 삭제보다 **앞**이다(뒤면 판 행이 cascade 로 이미 사라져 정산할 것이 없다).
    let settle = try #require(body.range(of: "perform public.gomoku__settle("),
                              "진행 중 오목 판을 gomoku__settle 로 닫지 않는다 — 판 행이 cascade 로 사라져 남은 사람의 판돈(수락 때 차감)이 환불·원장 없이 없어진다")
    let authDelete = try #require(body.range(of: "delete from auth.users where id = v_uid"))
    #expect(settle.upperBound <= authDelete.lowerBound, "정산이 auth.users 삭제보다 뒤다")

    // 떠나는 사람의 기권: 내가 흑이면 백 승, 아니면 흑 승 — 남는 사람이 2×판돈을 받는다(gomoku_resign 과 같은 결과).
    let call = body[settle.lowerBound...]
    let callEnd = try #require(call.range(of: ";"))
    let statement = String(call[..<callEnd.upperBound])
    #expect(statement.contains("'resign'"), "정산 사유가 'resign' 이 아니다: \(statement)")
    #expect(statement.contains("= v_uid then 'white_win' else 'black_win' end"), "승자가 남는 사람이 아니다: \(statement)")

    // 대상은 status = 'active' 이고 내가 흑 또는 백인 판 전부(루프).
    #expect(body.contains("g.status = 'active' and v_uid in (g.black, g.white)"), "진행 중 판을 고르는 조건이 다르다")
    let loop = try #require(body.range(of: "for v_match in select"), "판을 루프로 돌지 않는다(한 사람이 여러 판일 수 있다)")
    #expect(loop.upperBound <= settle.lowerBound)

    // 지갑 키는 행 잠금보다 먼저, 관련 사용자 전체를 uuid 오름차순으로(오목 전역 규칙 20260916120000 ★).
    let lock = try #require(body.range(of: "pg_advisory_xact_lock(hashtext('ultra_wallet:' || v_key::text))"),
                            "지갑 키 잠금이 없다 — 정산 중 수락·착수와 경합한다")
    #expect(body.contains("order by k.uid"), "지갑 키를 uuid 오름차순으로 잡지 않는다")
    #expect(lock.upperBound <= settle.lowerBound, "지갑 키 잠금이 정산보다 뒤다")
    let teamLock = try #require(body.range(of: "for update"))
    #expect(lock.upperBound <= teamLock.lowerBound, "지갑 키를 팀 행 잠금(for update)보다 뒤에 잡는다 — 오목 규칙은 지갑 키가 행 잠금보다 먼저다")

    // 정산 뒤에도 진행 중 판이 남으면 삭제를 **중단**한다(판돈 소실보다 삭제 실패가 낫다).
    let guardRange = try #require(body.range(of: "if exists (select 1 from public.gomoku_matches g where g.status = 'active' and v_uid in (g.black, g.white)) then raise exception"),
                                  "정산 뒤 진행 중 판 잔존 검사가 없다")
    #expect(settle.upperBound <= guardRange.lowerBound && guardRange.upperBound <= authDelete.lowerBound)

    // §4 프로브가 판돈 픽스처(수락 모양 그대로 차감)로 상대 잔액·승리 원장 복원을 실제로 단언한다.
    let flat = squashWhitespace(sql).lowercased()
    #expect(flat.contains("'spend:gomoku:stake:' || v_g::text"), "§4 프로브에 판돈 차감 픽스처가 없다 — 정산 없이도 초록이 된다")
    #expect(flat.contains("reason = 'prize:gomoku:' || v_g::text"), "§4 프로브가 남은 사람의 승리 원장을 단언하지 않는다")
    #expect(flat.contains("status = 'active'") && flat.contains("insert into public.gomoku_matches"), "§4 프로브에 진행 중 판 픽스처가 없다")
}

// MARK: - ④ cascade 전제 — 삭제 경로의 FK 는 전부 on delete cascade(제보함·신고함의 작성자 칸만 set null)

/// set null 이 허용되는 **칸**(파일 + 줄 앞머리로 못 박는다 — 파일 단위로 열어 주면 그 파일의 다른 FK 까지 통과한다).
/// 둘 다 "작성자만 지우고 본문은 남긴다"(익명화)가 의도된 동작이고, 각 마이그레이션의 §0/§8 이 같은 예외를 카탈로그
/// 단언에도 적어 둔다. 새 예외를 더하려면 그 파일 머리말에 이유를 적고 여기에도 적어라(셋째 큐브 · 넷째·다섯째 마작이 그렇게 들어왔다).
private let deleteAccountSetNullExceptions: [(file: String, columnPrefix: String)] = [
    // 일곱째 · 여덟째(11-26 G1 판 G02 20261127100200 — 운영 11-26 적용): 근무 세션 · 근무 상태의 팀 칸(work_sessions.team_id ·
    // work_statuses.team_id). 팀이 사라져도 근무 행은 남기고 팀 칸만 비운다(G02 '근무를 사람 단위로' — team_id null 허용).
    // set null 은 삭제를 막지 않고, 사람 칸 FK 는 이 검사가 따로 cascade 로 잰다. 그 파일 머리말 ① 과 사후 단언('teams FK 가 on delete set null')이 적는다.
    ("20261127100200_g1_02_work_person.sql", "add constraint work_sessions_team_id_fkey foreign key (team_id) references public.teams(id)"),
    ("20261127100200_g1_02_work_person.sql", "add constraint work_statuses_team_id_fkey foreign key (team_id) references public.teams(id)"),
    ("20260910120000_feedback_reports.sql", "user_id uuid references auth.users(id)"),
    ("20260918180000_blocks_and_reports.sql", "reporter uuid references auth.users(id)"),
    // 셋째(2026-11-03 아잉 큐브): 방장이 지워져도 **끝난 판의 결과·자리 행은 남긴다**(다른 사람의 전적·순위가 그 판을 센다).
    // 진행 중 판·모으는 방은 delete_my_account(§50.2)가 auth 삭제 **전에** 기권·cancelled 로 닫으므로 host 가 null 이 되는 것은
    // 끝난 판뿐이다.
    ("20261103120000_rummy.sql", "host uuid null references auth.users(id)"),
    // 넷째·다섯째(2026-11-04 아잉 마작 판 파일 — 맥 0.3.76 과 함께 `supabase/migrations` 에 든다, 그 전엔 이 두 줄이 아무것도 열지 않는다):
    // 방장(mahjong_matches.host)과 자리 사람(mahjong_seats.user_id). 계정을 지워도 판·자리 행(패·강·점수·끝난 판 결과 — 남은 사람의
    // 전적·순위가 센다)을 남긴다. 진행 중 판은 delete_my_account 의 마작 조각이 auth 삭제 **전에** 그 자리를 자리 비움(account_deleted)으로
    // 돌려 셋이 끝까지 두고, 모으는 방은 닫거나(방장) 빠진다. 그 파일 머리말의 'FK set null 두 칸' 줄이 같은 이유를 적는다.
    // 멤버 표(mahjong_members.user_id)는 `not null … on delete cascade` 라 이 목록에 없다.
    ("20261108221000_mahjong_table.sql", "host uuid references auth.users(id)"),
    ("20261108221000_mahjong_table.sql", "user_id uuid references auth.users(id)"),
    // 여섯째(2026-11-10 1:1 대기방 — 맥 0.3.83 과 함께 운영 16:51 적용): 방에 들어온 사람(duel_rooms.joiner). 방장(host)은
    // `not null … on delete cascade` 라 방장이 계정을 지우면 방 행이 같이 사라진다. 들어온 사람이 계정을 지우면 '시작됨 + 판 id' 방 행은
    // 남고 joiner 만 비운다(판 자체는 그 게임 표와 delete_my_account 의 게임 조각이 맡는다). 방 행은 매분 훑기가 7일 뒤 지운다.
    // 그 파일은 운영 이력(md5 5e3e25d8)과 같아야 해서 머리말을 고치지 않고 이유를 여기 적는다.
    ("20261112120000_duel_rooms.sql", "joiner uuid references auth.users(id)"),
    // 아홉째 · 열째(그룹 개편 G09 — 11-27 운영): 1:1 메시지 보낸 사람(messages.from_user)과 확성기 보낸 사람(megaphones.sender).
    // 탈퇴해도 받은 사람 쪽 글은 '탈퇴한 사용자'로 남긴다(계약 §1-10 · §3-1 delete_my_account · 결정 MV-06 '받은 메시지 한 달' —
    // 받은 확성기가 cascade 로 사라지지 않게, 검토 31번 '확성기만 예외' 안은 받지 않음). 사람 행이 아니라 글의 보낸 사람 칸만 비운다.
    ("20261128100900_g1_09_switch_fns.sql", "foreign key (from_user) references auth.users(id)"),
    ("20261128100900_g1_09_switch_fns.sql", "foreign key (sender) references auth.users(id)"),
]

@Test
func 사용자_프로필_팀을_가리키는_FK_는_전부_cascade_이고_예외는_제보함_set_null_뿐이다() throws {
    // 마이그레이션 텍스트 전수. 새 표가 `references auth.users(id)` 를 cascade 없이 만들면 계정 삭제가 23503 으로 죽는다 —
    // 파일 안 §0 이 적용 시점에 카탈로그로 같은 것을 되묻지만, 여기서 먼저 잡아 db push 전에 안다.
    let directory = try deleteAccountMigrationsDirectory()
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "sql" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    let targets = ["references auth.users(id)", "references public.profiles(id)", "references public.teams(id)"]
    var seen = 0
    var offenders: [String] = []
    for file in files {
        let sql = stripLineComments(try String(contentsOf: file, encoding: .utf8))
        for (index, line) in sql.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let lowered = line.lowercased()
            guard targets.contains(where: { lowered.contains($0) }) else { continue }
            seen += 1
            if lowered.contains("on delete cascade") { continue }
            // set null 예외는 **여섯뿐이다**: 제보함(feedback_reports.user_id)과 신고함(content_reports.reporter)은
            // "작성자만 지우고 본문은 남긴다"(익명화) — 두 마이그레이션의 §0/§8 이 그 예외를 카탈로그 단언의 예외 목록에도 적어 둔다.
            // 셋째 아잉 큐브 방장(rummy_matches.host)은 끝난 판의 결과·자리 행을 남기려고다(진행 중·모으는 방은 계정 삭제가 먼저 닫는다).
            // 넷째·다섯째 아잉 마작 방장·자리 사람(mahjong_matches.host · mahjong_seats.user_id)도 판·자리 행을 남기려고다(진행 중 판은
            // 계정 삭제가 먼저 자리 비움으로 돌린다). 여섯째 1:1 대기방 참가자(duel_rooms.joiner)는 방 행을 남기려고다. 일곱째 · 여덟째(근무 팀 칸) · 아홉째 · 열째(G09 1:1 · 확성기 보낸 사람 — 받은 글을 남김)는 목록 주석에. 더하려면 그 파일 머리말에 이유를 적고 여기에도 적어라.
            if lowered.contains("on delete set null"),
               deleteAccountSetNullExceptions.contains(where: {
                   file.lastPathComponent == $0.file && squashWhitespace(lowered).hasPrefix($0.columnPrefix)
               }) {
                continue
            }
            offenders.append("\(file.lastPathComponent):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
        }
    }
    #expect(seen >= 30, "FK 선언을 \(seen)개밖에 못 찾았다 — 훑는 패턴이 실제 파일과 어긋났다(2026-09-18 기준 33개)")
    #expect(offenders.isEmpty, Comment(rawValue: "cascade 가 아닌 FK 가 있다 — 계정 삭제가 막힌다:\n" + offenders.joined(separator: "\n")))
}

@Test
func 마이그레이션은_적용_시점에_cascade_전제와_소유자_권한을_카탈로그로_되묻는다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let flat = squashWhitespace(sql).lowercased()
    // §0: 삭제 경로(auth.users → profiles → … 전이 폐쇄)의 FK 삭제 규칙을 pg_constraint 로 훑는다.
    #expect(flat.contains("confdeltype"), "FK 삭제 규칙을 카탈로그(pg_constraint.confdeltype)로 되묻는 §0 이 없다")
    // §3: 소유자 함정 — 함수 소유자에게 auth.users DELETE 권한이 없으면 배포를 멈춘다(운영에서 첫 사용자 앞에서 42501 로 죽지 않게).
    #expect(flat.contains("has_table_privilege(v_owner, 'auth.users', 'delete')"),
            "함수 소유자의 auth.users DELETE 권한을 되묻는 단언이 없다")
    #expect(flat.contains("edge function"), "권한이 없을 때의 대안(Edge Function + service_role)이 예외 문구에 없다")
    // 흐름 프로브: 합성 계정으로 본인 삭제·빈 팀 정리·남의 행 보존·제보 익명화·비로그인 거절을 실제로 돌린다.
    #expect(flat.contains("perform public.delete_my_account()"), "흐름 프로브가 함수를 실제로 부르지 않는다")
    #expect(flat.contains("set local role authenticated"), "흐름 프로브가 authenticated 로 내려가지 않는다(definer 경로를 안 탄다)")
    #expect(flat.contains("dma_probe_rollback"), "흐름 프로브의 센티널 롤백이 없다 — 같은 파일 3회 적용이 깨진다")
    #expect(flat.contains("notify pgrst"), "스키마 캐시 리로드 신호가 없다 — PostgREST 가 새 RPC 를 404 로 낸다")
}

// MARK: - ⑤ 아바타 — 최선 노력, 실패해도 계정 삭제는 진행

@Test
func 아바타_행_삭제는_최선_노력이고_실패가_계정_삭제를_막지_않는다() throws {
    let (_, sql) = try deleteAccountMigrationSQL()
    let body = squashWhitespace(try deleteAccountFunctionBody(sql)).lowercased()
    let avatar = try #require(deleteStatements(in: body).first { $0.contains("delete from storage.objects") },
                              "아바타 행(storage.objects) 삭제가 없다 — 공개 URL 이 떠난 사람의 얼굴을 계속 내준다")
    #expect(avatar.contains("bucket_id = 'avatars'") && avatar.contains("v_uid::text || '.jpg'"),
            "아바타 경로가 앱 업로드 경로(avatars/<uid>.jpg)와 다르다: \(avatar)")
    // 그 delete 는 예외 블록 안에 있고, 그 블록은 warning 만 낸다.
    let avatarRange = try #require(body.range(of: "delete from storage.objects"))
    let after = body[avatarRange.upperBound...]
    let exceptionRange = try #require(after.range(of: "exception when others then"), "아바타 삭제 뒤에 예외 블록이 없다")
    #expect(after[exceptionRange.upperBound...].hasPrefix(" raise warning"), "아바타 실패를 warning 이 아니라 예외로 올린다")
    // 아바타 삭제가 auth.users 삭제보다 앞이다(뒤면 uid 를 알아도 순서상 의미가 없진 않지만, 실패 시 계정이 이미 없어진 채 warning 이 남는다).
    let authRange = try #require(body.range(of: "delete from auth.users"))
    #expect(avatarRange.lowerBound < authRange.lowerBound, "아바타 삭제가 auth.users 삭제보다 뒤다")
}
