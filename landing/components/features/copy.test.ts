// node --experimental-strip-types --test components/features/copy.test.ts
// 핵심 기능 문장 계약(docs/v3/brief.md §8 '핵심 기능' 표 · §4.4): 칸·제목 두 줄·문장 = 표 글자 그대로 · id 6개 순서 ·
// 금지어 0 · 맥 동작은 '클릭'(누르다 0) · 근무 기록 칸은 '잔디'(격자 0) · 'AI 토큰 리밋' 0 · 쉼표로 끊는 제목 0.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { FEATURE_COPY } from './copy.ts';

const BRIEF = readFileSync(new URL('../../docs/v3/brief.md', import.meta.url), 'utf8');
const S8 = BRIEF.slice(BRIEF.indexOf('## 8.'));
const table = S8.slice(S8.indexOf('\n핵심 기능'), S8.indexOf('\n설치('));

// 히어로 copy.test 와 같은 결(단, 'Gemini' 는 이 절의 정본 문장에 있다 — §8 f-tokens).
const FORBIDDEN = [
  '오픈소스', '판돈', '베팅', '내기', '걸고', '체험', '눌러 보세요', 'Learn more', '더보기', '작은 팀', 'AI 토큰 리밋',
  '격자', '누르', '눌러', '안티그래비티', '팀', 'PC', '센터', '걸고', '루비',
];

test('장면 id 6개 = §8 표 순서(f-timer · f-tokens · f-message · f-rhythm · f-games · f-iphone)', () => {
  assert.deepEqual(
    FEATURE_COPY.map((c) => c.id),
    ['f-timer', 'f-tokens', 'f-message', 'f-rhythm', 'f-games', 'f-iphone'],
  );
});

test('칸 · 제목 두 줄 · 문장 = §8 표의 그 행 글자 그대로', () => {
  for (const c of FEATURE_COPY) {
    const row = table.split('\n').find((l) => l.startsWith(`| ${c.id} |`));
    assert.ok(row, `§8 표에 ${c.id} 행이 없음`);
    const cells = row.split('|').map((s) => s.trim());
    // ['', id, 칸, 제목, 문장, '']
    assert.equal(cells[2], c.tab, `${c.id} 칸`);
    assert.equal(cells[3], `\`${c.title[0]}\` / \`${c.title[1]}\``, `${c.id} 제목`);
    assert.equal(cells[4], `\`${c.body}\``, `${c.id} 문장`);
  }
});

test('제목은 두 줄 · 쉼표로 억지로 끊지 않는다 · 문장은 하나', () => {
  for (const c of FEATURE_COPY) {
    assert.equal(c.title.length, 2);
    for (const line of c.title) assert.ok(!/[,.]$/.test(line), `쉼표·마침표 끝 '${line}'`);
    assert.equal(c.body.split(/(?<=[.!?])\s/).length, 1, `${c.id} 문장이 둘 이상`);
  }
});

test("금지어 0 · '누르다' 0 · '격자' 0", () => {
  const text = FEATURE_COPY.flatMap((c) => [c.tab, ...c.title, c.body]).join('\n');
  for (const w of FORBIDDEN) assert.ok(!text.includes(w), `금지어 '${w}'`);
});

test("기록 장면은 '잔디' · 게임 장면은 미니게임 넷 · 1:1 대결(오목·체스·테트리스 …) · 그림에 없는 게임은 말하지 않는다 · 메시지 장면의 '1' 따옴표 유지", () => {
  const by = Object.fromEntries(FEATURE_COPY.map((c) => [c.id, c]));
  assert.ok(by['f-rhythm'].title.join(' ').includes('잔디'));
  const games = by['f-games'].body;
  assert.ok(games.includes('오목·체스·테트리스'));
  assert.ok(games.includes('미니게임 넷'), '혼자 하는 미니게임 넷');
  assert.ok(games.includes('1:1 대결'), '1:1 대결(그림: 오목·체스·테트리스 판)');
  // 장면 그림(미니게임 창 · 대결 판 셋)에 아잉 큐브·아잉 마작이 보이지 않는다 — 그림을 더하기 전엔 쓰지 않는다(2026-12-12 마무리 · verify LT-03)
  for (const w of ['아잉 큐브', '아잉 마작', '여섯']) assert.ok(!games.includes(w), `그림에 없는 '${w}'`);
  // 숨긴 게임(아잉 윷놀이·아잉 줄다리기)과 아직 안 나온 게임은 쓰지 않는다(§8 · 2026-12-12)
  for (const w of ['윷', '줄다리기', '언덕', '축구', '탱크']) assert.ok(!games.includes(w), `안 나온·숨긴 게임 '${w}'`);
  assert.ok(by['f-message'].body.includes("'1'"));
  // 메시지 장면 그림은 맥·아이폰 1:1 두 장뿐 — 그룹 대화방 그림이 없으니 문장도 1:1 만(2026-12-12 마무리 · verify LT-04)
  assert.ok(by['f-message'].body.includes('1:1 메시지'));
  assert.ok(!by['f-message'].body.includes('대화방'), '그림에 없는 그룹 대화방');
});

test('아이폰·안드로이드는 늘 짝 — 휴대폰 장면 칸·제목 · 메시지 장면 문장(한쪽만 0) · 휴대폰에서도 근무 시작 · 위젯과 근무 시작을 한 술어로 묶지 않는다', () => {
  const by = Object.fromEntries(FEATURE_COPY.map((c) => [c.id, c]));
  const phone = by['f-iphone'];
  assert.equal(phone.tab, '휴대폰');
  assert.ok(phone.title.join(' ').includes('아이폰·안드로이드'));
  assert.ok(phone.title.join(' ').includes('근무를 시작'), '폰에서도 근무 시작(아이폰 1.0.7 · 안드로이드 판 13)');
  assert.ok(!phone.body.includes('근무'), '위젯 문장에 근무 시작·종료를 붙이지 않는다(위젯엔 그 단추가 없다)');
  assert.ok(phone.body.includes('맥에서 쓰는 AI 리밋'), 'AI 리밋은 맥이 읽어 올린 값');
  assert.ok(by['f-message'].body.includes('아이폰·안드로이드'));
  for (const c of FEATURE_COPY) {
    const t = [c.tab, ...c.title, c.body].join(' ');
    assert.equal(t.includes('아이폰'), t.includes('안드로이드'), `${c.id}: 아이폰·안드로이드 한쪽만`);
  }
});
