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
  assert.match(previousVersionFile(PRIVACY) ?? '', /^privacy-\d{4}-\d{2}-\d{2}\.md$/);
  assert.match(previousVersionFile(TERMS) ?? '', /^terms-\d{4}-\d{2}-\d{2}\.md$/);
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

test('미루기: 네 문서의 시행일·앞 판 마지막 날·개정 이력 날짜가 함께 바뀐다', () => {
  const cur = currentEffective(FILES.privacy)!;
  const next = { y: cur.y, m: cur.m, d: cur.d + 2 };
  const r = shiftEffectiveDate(FILES, next);
  assert.ok(r.ok, r.ok ? '' : r.reason);
  if (!r.ok) return;
  const nextPrev = dayBefore(next);
  for (const k of ['privacy', 'terms'] as const) {
    assert.ok(r.files[k].includes(`**시행일: ${next.y}년 ${next.m}월 ${next.d}일** · ${nextPrev.y}년 ${nextPrev.m}월 ${nextPrev.d}일까지는`), k);
    assert.ok(r.files[k].includes(`| ${next.y}-${String(next.m).padStart(2, '0')}-${String(next.d).padStart(2, '0')} | `), `${k} 개정 이력`);
  }
  for (const k of ['privacyOld', 'termsOld'] as const) assert.ok(r.files[k].includes(`${next.y}년 ${next.m}월 ${next.d}일부터는`), k);
});

test('앞당기기·같은 날은 거부한다(새 공지 기간이 필요)', () => {
  const cur = currentEffective(FILES.privacy)!;
  assert.equal(shiftEffectiveDate(FILES, cur).ok, false);
  assert.equal(shiftEffectiveDate(FILES, dayBefore(cur)).ok, false);
});
