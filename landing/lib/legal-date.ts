// 처리방침·약관 시행일 옮기기(구조 개편 W5) — 순수 부분. 파일 읽기·쓰기는 scripts/legal-effective-date.mjs.
//
// 왜: 새 판(2026-12-01 시행)은 '켜는 날'의 모습을 적었다. 켜는 날이 늦어지면 문서가 실제보다 앞서게 되므로
//     시행일을 그날로 **미루는** 고침만 한다(미루는 것은 이용자에게 불리하지 않아 새 공지 기간이 필요 없다).
//     앞당기기는 새 공지 기간이 필요하므로 이 도구는 거부한다.
// 바꾸는 곳: docs/privacy.md · docs/terms.md 의 '시행일' 줄과 '앞 판이 적용되는 마지막 날', 개정 이력 첫 줄 날짜,
//            보관한 바로 앞 판(시행일 줄이 가리키는 privacy-YYYY-MM-DD.md · terms-YYYY-MM-DD.md) 머리의 '○일까지 적용 / ○일부터 새 판'.
// 새 판을 낼 때마다 이 도구를 고치지 않도록, 앞 판 파일 이름은 previousVersionFile 로 읽고 개정 이력은 날짜 칸만 맞춘다.

export interface YMD {
  readonly y: number;
  readonly m: number;
  readonly d: number;
}

export function parseIsoDate(s: string): YMD | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s.trim());
  if (!m) return null;
  const y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
  const t = new Date(Date.UTC(y, mo - 1, d));
  if (t.getUTCFullYear() !== y || t.getUTCMonth() !== mo - 1 || t.getUTCDate() !== d) return null;
  return { y, m: mo, d };
}

export function dayBefore(x: YMD): YMD {
  const t = new Date(Date.UTC(x.y, x.m - 1, x.d - 1));
  return { y: t.getUTCFullYear(), m: t.getUTCMonth() + 1, d: t.getUTCDate() };
}

export const ko = (x: YMD) => `${x.y}년 ${x.m}월 ${x.d}일`;
export const iso = (x: YMD) => `${x.y}-${String(x.m).padStart(2, '0')}-${String(x.d).padStart(2, '0')}`;
const cmp = (a: YMD, b: YMD) => (a.y - b.y) * 10000 + (a.m - b.m) * 100 + (a.d - b.d);

/** 새 판의 시행일 줄이 가리키는 보관한 앞 판 파일 이름(예: privacy-2026-12-01.md). 없으면 null. */
export function previousVersionFile(doc: string): string | null {
  const m = /\*\*시행일: [^*]+\*\* · [^\n]*?\]\(((?:privacy|terms)-\d{4}-\d{2}-\d{2}(?:-\d+)?)\)이 적용됩니다\./.exec(doc);
  return m ? `${m[1]}.md` : null;
}

/** 새 판(privacy.md)에서 지금 시행일을 읽는다. */
export function currentEffective(privacy: string): YMD | null {
  const m = /\*\*시행일: (\d{4})년 (\d{1,2})월 (\d{1,2})일\*\*/.exec(privacy);
  return m ? { y: Number(m[1]), m: Number(m[2]), d: Number(m[3]) } : null;
}

export type ShiftResult = { readonly ok: true; readonly files: Record<string, string> } | { readonly ok: false; readonly reason: string };

/**
 * files: { privacy, terms, privacyOld, termsOld } 의 원문 → 바뀐 원문. 바꿀 자리가 정확히 한 번씩 없으면 실패(고친 뒤 문장이 어긋나는 일 방지).
 * 처리방침만 새로 낸 판(12-07 · 12-08 · 12-19 초안처럼 약관 시행일이 처리방침과 다름)이면 약관 둘(terms · termsOld)은 그대로 돌려준다.
 * 약관 시행일 줄을 읽지 못하면(꼴이 다름) 그대로 두지 않고 실패한다.
 */
export function shiftEffectiveDate(files: Record<'privacy' | 'terms' | 'privacyOld' | 'termsOld', string>, next: YMD): ShiftResult {
  const cur = currentEffective(files.privacy);
  if (!cur) return { ok: false, reason: '처리방침에서 지금 시행일을 찾지 못했어요' };
  if (cmp(next, cur) === 0) return { ok: false, reason: '이미 그 날짜예요' };
  if (cmp(next, cur) < 0) return { ok: false, reason: '시행일을 앞당기는 것은 새 공지 기간이 필요해서 이 도구로 하지 않아요' };
  const curPrev = dayBefore(cur), nextPrev = dayBefore(next);
  const pairs: [string, string][] = [
    [`**시행일: ${ko(cur)}** · ${ko(curPrev)}까지는`, `**시행일: ${ko(next)}** · ${ko(nextPrev)}까지는`],
    [`| ${iso(cur)} | `, `| ${iso(next)} | `],
  ];
  const oldPairs: [string, string][] = [[`이 판은 ${ko(curPrev)}까지 적용됩니다. ${ko(cur)}부터는`, `이 판은 ${ko(nextPrev)}까지 적용됩니다. ${ko(next)}부터는`]];
  // 약관 시행일 줄을 못 읽으면 '처리방침만 낸 판'으로 넘기지 않고 실패한다 — 함께 낸 판에서 약관 날짜 줄 꼴이 조금만 달라도
  // 처리방침만 미루고 성공이라 말하면 두 문서의 시행일이 갈라진다(78772d72d 앞처럼 실패가 맞다).
  const termsCur = currentEffective(files.terms);
  if (!termsCur) return { ok: false, reason: '약관에서 지금 시행일을 찾지 못했어요' };
  const termsFollow = cmp(termsCur, cur) === 0;
  const out: Record<string, string> = {};
  for (const [key, list] of [
    ['privacy', pairs],
    ['terms', pairs],
    ['privacyOld', oldPairs],
    ['termsOld', oldPairs],
  ] as const) {
    if (!termsFollow && (key === 'terms' || key === 'termsOld')) {
      out[key] = files[key];
      continue;
    }
    let s = files[key];
    for (const [a, b] of list) {
      const n = s.split(a).length - 1;
      if (n !== 1) return { ok: false, reason: `${key}: '${a}' 가 ${n}번 있어요(1번이어야 해요)` };
      s = s.replace(a, b);
    }
    out[key] = s;
  }
  return { ok: true, files: out };
}
