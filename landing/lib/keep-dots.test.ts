// node --experimental-strip-types --test lib/keep-dots.test.ts
// 가운뎃점 묶음 줄바꿈(docs/v3/brief.md §9.4.6): 조각을 이으면 원문 · §9.4.6 의 세 묶음은 한 nowrap 조각 안 · ' · ' 의 '·' 는 줄머리에 안 온다.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { dotItems, keepDots, type TextRun } from './keep-dots.ts';

const join = (r: TextRun[]) => r.map((x) => x.text).join('');
/** phrase 가 nowrap 조각 하나 안에 통째로 들어 있는가 */
const keptWhole = (r: TextRun[], phrase: string) => r.some((x) => x.nowrap && x.text.includes(phrase));
/** '·' 앞뒤가 줄바꿈 기회(nowrap 조각의 경계)에 걸리지 않는가 */
function noBreakAtDot(r: TextRun[]) {
  for (const x of r) {
    if (x.nowrap) continue;
    assert.ok(!x.text.includes('·'), `nowrap 밖에 '·': ${JSON.stringify(x.text)}`);
  }
}

const SENTENCES = [
  'Claude Code·Codex·Gemini의 5시간·주간 리밋이 몇 % 찼는지 보고, 이번 달 토큰 사용량 순위도 확인해요.',
  '타이밍 바·플래피 아잉 등 미니게임 넷으로 순위를 겨루고, 오목·체스·테트리스 같은 1:1 대결도 즐겨요.',
  '그룹 현황·메시지·할 일·게임부터 맥에서 쓰는 AI 리밋이 몇 % 찼는지까지 앱과 홈 화면 위젯에서 봐요.',
  'macOS 14 이상 맥이면 Apple Silicon·Intel 모두 돼요. 아이폰은 iOS 18 이상, 안드로이드는 8.0 이상이에요. 맥과 휴대폰 앱에서 근무를 시작·종료할 수 있고, 휴대폰에선 그룹 현황·메시지·할 일·게임도 이용해요.',
  '아니요. 스크린샷·키 입력·마우스 움직임·앱 사용 기록을 모으지 않고, 화면 기록·손쉬운 사용 권한도 요청하지 않아요.',
  '맥 메뉴바는 물론 아이폰·안드로이드에서도 1:1 메시지를 주고받고, 상대가 읽으면 보낸 말 옆 \'1\'이 사라져요.',
];

test('조각을 이으면 원문 그대로 · nowrap 밖에는 \'·\' 가 없다', () => {
  for (const s of SENTENCES) {
    const r = keepDots(s);
    assert.equal(join(r), s);
    noBreakAtDot(r);
  }
  assert.deepEqual(keepDots('가 나 다'), [{ text: '가 나 다', nowrap: false }]);
  assert.equal(join(keepDots(' 앞뒤 공백 ')), ' 앞뒤 공백 ');
});

test('§9.4.6 의 세 묶음은 통째로(첫 항목의 공백 낱말 포함)', () => {
  assert.ok(keptWhole(keepDots(SENTENCES[1]), '오목·체스·테트리스'));
  assert.ok(keptWhole(keepDots(SENTENCES[0]), 'Claude Code·Codex·Gemini의'));
  assert.ok(keptWhole(keepDots(SENTENCES[2]), '그룹 현황·메시지·할 일·게임부터'));
  assert.ok(keptWhole(keepDots(SENTENCES[3]), 'Apple Silicon·Intel'));
  assert.ok(keptWhole(keepDots(SENTENCES[3]), '시작·종료할'));
  assert.ok(keptWhole(keepDots(SENTENCES[3]), '현황·메시지·할 일·게임도'));
  assert.ok(keptWhole(keepDots(SENTENCES[5]), '아이폰·안드로이드에서도'));
});

test("앞머리를 나눠 쓰는 이름 목록('아잉 큐브·아잉 마작까지')은 통째로 — 이름 사이에서 줄이 안 바뀐다 · 앞뒤 다른 낱말은 붙지 않는다", () => {
  // 게임 장면 문장에서는 빠졌지만(2026-12-12 마무리) 규칙은 남긴다 — 같은 꼴의 이름 목록이 다시 오면 쓰인다.
  const r = keepDots('여럿이 하는 아잉 큐브·아잉 마작까지 즐겨요.');
  assert.ok(keptWhole(r, '아잉 큐브·아잉 마작까지'));
  assert.ok(!r.some((x) => x.nowrap && x.text.includes('하는 아잉')), '앞 낱말까지 끌고 오지 않는다');
  assert.ok(!r.some((x) => x.nowrap && x.text.includes('마작까지 즐겨요')), '뒤 낱말까지 끌고 오지 않는다');
  // 앞머리가 같지 않으면 그대로(옛 규칙)
  assert.ok(!keepDots('여럿이 하는 큐브·마작까지 즐겨요.').some((x) => x.nowrap && x.text.includes('하는 큐브')));
});

test('다른 목록끼리는 붙이지 않는다(조사로 끝난 목록 뒤) — 묶음이 지나치게 길어지지 않게', () => {
  const r = keepDots(SENTENCES[0]);
  assert.ok(!r.some((x) => x.nowrap && x.text.includes('Gemini의 5시간')));
  assert.ok(keptWhole(r, '5시간·주간'));
});

test("메타 줄: 항목 통째 · '·' 는 앞 항목 끝에", () => {
  const r = dotItems('무료 · iOS 18 이상 · macOS 14 이상');
  assert.equal(join(r), '무료 · iOS 18 이상 · macOS 14 이상');
  assert.deepEqual(
    r.filter((x) => x.nowrap).map((x) => x.text),
    ['무료 ·', 'iOS 18 이상 ·', 'macOS 14 이상'],
  );
  for (const x of r) if (!x.nowrap) assert.equal(x.text, ' ');
});
