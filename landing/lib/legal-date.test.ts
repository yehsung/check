// node --experimental-strip-types --test lib/legal-date.test.ts
// 처리방침·약관 시행일 미루기(W5): 지금 게시한 문서로 실제로 고쳐 보고(쓰지 않음), 앞당기기·같은 날은 거부.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { currentEffective, dayBefore, parseIsoDate, previousVersionFile, shiftEffectiveDate } from './legal-date.ts';

const doc = (f: string) => readFileSync(new URL(`../../docs/${f}`, import.meta.url), 'utf8');
const PRIVACY = doc('privacy.md');
const TERMS = doc('terms.md');
const FILES = { privacy: PRIVACY, terms: TERMS, privacyOld: doc(previousVersionFile(PRIVACY)!), termsOld: doc(previousVersionFile(TERMS)!) };

test('시행일 줄이 가리키는 앞 판 파일이 있다(처리방침·약관 각각)', () => {
  assert.match(previousVersionFile(PRIVACY) ?? '', /^privacy-\d{4}-\d{2}-\d{2}(-\d+)?\.md$/);
  assert.match(previousVersionFile(TERMS) ?? '', /^terms-\d{4}-\d{2}-\d{2}(-\d+)?\.md$/);
  assert.equal(previousVersionFile('**시행일: 2026년 12월 7일** · 2026년 12월 6일까지는 [앞 판(2026년 12월 6일 둘째 판)](privacy-2026-12-06-2)이 적용됩니다.'), 'privacy-2026-12-06-2.md');
  assert.equal(previousVersionFile('시행일 줄 없음'), null);
});

test('날짜: 형식·없는 날 거부, 전날 계산(달·해 넘김)', () => {
  assert.equal(parseIsoDate('2026-02-30'), null);
  assert.equal(parseIsoDate('2026-12-3'), null);
  assert.deepEqual(dayBefore({ y: 2026, m: 12, d: 1 }), { y: 2026, m: 11, d: 30 });
  assert.deepEqual(dayBefore({ y: 2027, m: 1, d: 1 }), { y: 2026, m: 12, d: 31 });
});

test('게시한 새 판에서 지금 시행일을 읽는다', () => {
  assert.ok(currentEffective(FILES.privacy), '처리방침 시행일 줄');
});

// 미루기·거부 시험은 견본 문서로 한다 — 게시한 판은 '올리고 즉시 적용'(12-06 두 판)처럼 이미 시행 중일 수 있어 미룰 것이 없다.
const sample = (kind: 'privacy' | 'terms') =>
  `**시행일: 2030년 1월 10일** · 2030년 1월 9일까지는 [앞 판(2030년 1월 1일 판)](${kind}-2030-01-01)이 적용됩니다.\n\n| 2030-01-10 | 새 것 |\n| [2030-01-01](${kind}-2030-01-01) | 옛 것 |\n`;
const sampleOld = (kind: 'privacy' | 'terms') =>
  `> **지난 판입니다.** 이 판은 2030년 1월 9일까지 적용됩니다. 2030년 1월 10일부터는 [새 판](${kind})이 적용됩니다.\n`;
const SAMPLE = { privacy: sample('privacy'), terms: sample('terms'), privacyOld: sampleOld('privacy'), termsOld: sampleOld('terms') };

test('같은 날 둘째 판: 시행일 줄의 마지막 링크(바로 앞 판)를 앞 판 파일로 읽는다', () => {
  const line = '**시행일: 2026년 12월 6일** · 2026년 12월 5일까지는 [앞 판(2026년 12월 1일 판)](privacy-2026-12-01)이, 12월 6일 이 판을 올리기 전까지는 [2026년 12월 6일 첫 판](privacy-2026-12-06)이 적용됩니다.';
  assert.equal(previousVersionFile(line), 'privacy-2026-12-06.md');
  assert.deepEqual(currentEffective(line), { y: 2026, m: 12, d: 6 });
});

test('미루기: 네 문서의 시행일·앞 판 마지막 날·개정 이력 날짜가 함께 바뀐다', () => {
  const cur = currentEffective(SAMPLE.privacy)!;
  const next = { y: cur.y, m: cur.m, d: cur.d + 2 };
  const r = shiftEffectiveDate(SAMPLE, next);
  assert.ok(r.ok, r.ok ? '' : r.reason);
  if (!r.ok) return;
  const nextPrev = dayBefore(next);
  for (const k of ['privacy', 'terms'] as const) {
    assert.ok(r.files[k].includes(`**시행일: ${next.y}년 ${next.m}월 ${next.d}일** · ${nextPrev.y}년 ${nextPrev.m}월 ${nextPrev.d}일까지는`), k);
    assert.ok(r.files[k].includes(`| ${next.y}-${String(next.m).padStart(2, '0')}-${String(next.d).padStart(2, '0')} | `), `${k} 개정 이력`);
  }
  for (const k of ['privacyOld', 'termsOld'] as const) assert.ok(r.files[k].includes(`${next.y}년 ${next.m}월 ${next.d}일부터는`), k);
});

test('처리방침만 낸 판: 약관 시행일이 다르면 약관 둘은 그대로 두고 처리방침 둘만 미룬다', () => {
  const termsOlder = `**시행일: 2030년 1월 1일** · 2029년 12월 31일까지는 [앞 판(2029년 12월 1일 판)](terms-2029-12-01)이 적용됩니다.\n\n| 2030-01-01 | 약관 |\n`;
  const files = { ...SAMPLE, terms: termsOlder, termsOld: 'terms old 그대로' };
  const next = { y: 2030, m: 1, d: 12 };
  const r = shiftEffectiveDate(files, next);
  assert.ok(r.ok, r.ok ? '' : r.reason);
  if (!r.ok) return;
  assert.ok(r.files.privacy.includes('**시행일: 2030년 1월 12일** · 2030년 1월 11일까지는'));
  assert.ok(r.files.privacy.includes('| 2030-01-12 | '));
  assert.ok(r.files.privacyOld.includes('2030년 1월 12일부터는'));
  assert.equal(r.files.terms, termsOlder);
  assert.equal(r.files.termsOld, 'terms old 그대로');
});

test('약관 시행일 줄을 못 읽으면 처리방침만 미루지 않고 실패한다(두 문서 날짜가 갈라지지 않게)', () => {
  const next = { y: 2030, m: 1, d: 12 };
  for (const odd of [
    SAMPLE.terms.replace('**시행일: 2030년 1월 10일**', '**시행일: 2030년 1월 10일(목)**'),
    SAMPLE.terms.replace('**시행일: 2030년 1월 10일**', '시행일: 2030년 1월 10일'),
    '시행일 줄 없음',
  ]) {
    const r = shiftEffectiveDate({ ...SAMPLE, terms: odd }, next);
    assert.equal(r.ok, false, odd.slice(0, 40));
    if (!r.ok) assert.match(r.reason, /약관/);
  }
});

test('앞당기기·같은 날은 거부한다(새 공지 기간이 필요)', () => {
  const cur = currentEffective(SAMPLE.privacy)!;
  assert.equal(shiftEffectiveDate(SAMPLE, cur).ok, false);
  assert.equal(shiftEffectiveDate(SAMPLE, dayBefore(cur)).ok, false);
});
