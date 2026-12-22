// Calendar logic tests — run with `node --test Tests/`
// Loads exactly the JS that ships inside 岁时.app (Resources/lunar.min.js + Resources/shim.js).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const ctx = vm.createContext({});
for (const f of ['lunar.min.js', 'shim.js']) vm.runInContext(readFileSync(new URL(`../Resources/${f}`, import.meta.url), 'utf8'), ctx);
vm.runInContext('this.S = SUISHI;', ctx);
const S = ctx.S;
const month = (y, m) => JSON.parse(S.month(y, m));
const day = (y, m, d) => JSON.parse(S.day(y, m, d));
const range = (...a) => JSON.parse(S.range(...a));
const cellsOf = (y, m) => Object.fromEntries(month(y, m).cells.filter(c => c.inMonth).map(c => [c.d, c]));
const reset = () => S.setOptions(JSON.stringify({ intl: true, xiaonian: 'north' }));

// 国务院办公厅公布的放假安排：[放假日..], [调休上班日..]
const OFFICIAL = {
  2026: { // 国办发明电〔2025〕7号
    off: ['01-01','01-02','01-03','02-15','02-16','02-17','02-18','02-19','02-20','02-21','02-22','02-23',
          '04-04','04-05','04-06','05-01','05-02','05-03','05-04','05-05','06-19','06-20','06-21',
          '09-25','09-26','09-27','10-01','10-02','10-03','10-04','10-05','10-06','10-07'],
    work: ['01-04','02-14','02-28','05-09','09-20','10-10'],
  },
  2027: { // 国办发明电〔2026〕10号
    off: ['01-01','01-02','01-03','02-05','02-06','02-07','02-08','02-09','02-10','02-11','02-12','02-13',
          '04-03','04-04','04-05','05-01','05-02','05-03','05-04','05-05','06-09','09-15',
          '10-01','10-02','10-03','10-04','10-05','10-06','10-07'],
    work: ['01-31','02-14','05-08','09-26','10-09'],
  },
};

const ONLINE = readFileSync(new URL('../data/holidays.json', import.meta.url), 'utf8');
const useOnline = on => S.setHolidayData(on ? ONLINE : '{"years":{}}');

for (const [year, plan] of Object.entries(OFFICIAL)) for (const online of [false, true]) {
  test(`${year} 年放假与调休和国务院通知逐日一致（${online ? '在线数据' : '内置数据'}）`, () => {
    useOnline(online);
    const off = [], work = [];
    for (let m = 1; m <= 12; m++) for (const c of Object.values(cellsOf(+year, m))) {
      const k = `${String(m).padStart(2, '0')}-${String(c.d).padStart(2, '0')}`;
      if (c.hol === 'off') off.push(k);
      if (c.hol === 'work') work.push(k);
    }
    assert.deepEqual(off, plan.off);
    assert.deepEqual(work, plan.work);
    useOnline(false);
  });
}

test('在线数据：新一年的通知发布后无需更新 App 即可生效', () => {
  const r = JSON.parse(S.setHolidayData(JSON.stringify({ years: { 2028: { days: [
    { date: '2028-01-01', name: '元旦', off: true }, { date: '2028-01-02', name: '元旦', off: true },
    { date: '2028-01-03', name: '元旦', off: true }, { date: '2028-01-08', name: '元旦', off: false },
  ] } } })));
  assert.deepEqual(r.years, [2028]);
  assert.equal(r.coverage, 2028);
  const jan = cellsOf(2028, 1);
  assert.equal(jan[1].hol, 'off'); assert.equal(jan[8].hol, 'work'); assert.equal(jan[4].hol, '');
  assert.match(day(2027, 12, 20).hol.map(x => x[0]).join(''), /元旦 · 1月1日–1月3日，共 3 天/);
  assert.equal(range(2028, 1, 1, 2028, 1, 9).work, 5);      // 1/4–1/7 + 1/8 调休
  useOnline(false);
  assert.equal(cellsOf(2028, 1)[1].hol, '');
  assert.match(day(2028, 3, 1).hol[0][0], /2028 年放假安排尚未公布/);
});

test('在线数据：非法内容被忽略', () => {
  const r = JSON.parse(S.setHolidayData(JSON.stringify({ years: { abc: { days: [{ date: 'x' }] }, 2028: { days: [] } } })));
  assert.deepEqual(r.years, []);
  assert.equal(r.coverage, 2027);
  useOnline(false);
});

test('春节（正月初一）公历日期 2020–2030', () => {
  const expected = ['2020-01-25','2021-02-12','2022-02-01','2023-01-22','2024-02-10','2025-01-29',
                    '2026-02-17','2027-02-06','2028-01-26','2029-02-13','2030-02-03'];
  for (const e of expected) {
    const [y, m, d] = e.split('-').map(Number);
    assert.equal(cellsOf(y, m)[d].sub, '春节', e);
    assert.equal(day(y, m, d).lunar, '正月初一', e);
  }
});

test('除夕按腊月大小月判断（2027 年腊月小，廿九是除夕）', () => {
  assert.equal(day(2027, 2, 5).lunar, '腊月廿九');
  assert.equal(cellsOf(2027, 2)[5].sub, '除夕');
  assert.equal(cellsOf(2026, 2)[16].sub, '除夕');   // 2026 腊月大，三十是除夕
});

test('闰月：2025 年闰六月', () => {
  assert.equal(day(2025, 7, 25).lunar, '闰六月初一');
  assert.equal(cellsOf(2025, 7)[25].sub, '闰六月');
  assert.match(month(2025, 7).gz, /六月 – 闰六月/);
});

test('节气日期', () => {
  const terms = { '2026-12-22': '冬至', '2026-12-07': '大雪', '2027-02-04': '立春', '2026-04-05': '清明', '2025-08-07': '立秋' };
  for (const [k, name] of Object.entries(terms)) {
    const [y, m, d] = k.split('-').map(Number);
    assert.equal(cellsOf(y, m)[d].sub, name, k);
  }
  assert.equal(cellsOf(2026, 4)[5].kind, 'fe');   // 清明既是节气也是节日，用红色
  assert.equal(cellsOf(2026, 12)[22].kind, 'jq');
});

test('数九、三伏', () => {
  assert.ok(day(2026, 12, 22).chips.some(c => c.t === '一九 · 第1天'));
  assert.ok(day(2027, 2, 5).chips.some(c => c.t === '六九 · 第1天'));
  assert.ok(day(2025, 7, 30).chips.some(c => c.t === '中伏 · 第1天'));
});

test('干支与生肖', () => {
  assert.match(day(2026, 12, 17).gz, /^丙午年 庚子月 乙丑日 · 属马/);
  assert.match(month(2027, 3).gz, /^丁未羊年/);
});

test('节日优先级：传统节日 > 节气 > 其他节日 > 初一月名 > 农历日', () => {
  const dec = cellsOf(2026, 12);
  assert.equal(dec[9].sub, '冬月');      // 初一显示月名
  assert.equal(dec[9].kind, 'lm');
  assert.equal(dec[13].sub, '公祭日');
  assert.equal(dec[17].sub, '初九');
});

test('洋节开关与南北方小年', () => {
  S.setOptions(JSON.stringify({ intl: false, xiaonian: 'south' }));
  assert.equal(cellsOf(2026, 12)[25].sub, '十七');         // 圣诞节被隐藏
  assert.equal(cellsOf(2027, 1)[31].sub, '小年');          // 腊月廿四
  reset();
  assert.equal(cellsOf(2026, 12)[25].sub, '圣诞节');
  assert.equal(cellsOf(2027, 1)[30].sub, '小年');          // 腊月廿三
});

test('母亲节 / 父亲节 / 感恩节按星期推算', () => {
  assert.equal(cellsOf(2027, 5)[9].sub, '母亲节');
  assert.equal(cellsOf(2027, 6)[20].sub, '父亲节');
  assert.equal(cellsOf(2026, 11)[26].sub, '感恩节');
});

test('日期间隔与工作日（含调休）', () => {
  assert.deepEqual({ ...range(2026, 12, 24, 2026, 12, 31) }, { a: '12月24日', b: '12月31日', years: '2026 年', span: 7, total: 8, work: 6 });
  const r = range(2027, 1, 29, 2026, 12, 28);               // 顺序颠倒也能算
  assert.equal(r.span, 32); assert.equal(r.work, 24);
  assert.equal(range(2027, 2, 1, 2027, 2, 28).work, 15);    // 20 个周一至周五 − 6 天春节假 + 2/14 调休上班
  assert.equal(range(2026, 10, 1, 2026, 10, 7).work, 0);
});

test('月视图固定 6 行、周一开头、包含当月全部日期', () => {
  for (let y = 2024; y <= 2030; y++) for (let m = 1; m <= 12; m++) {
    const cells = month(y, m).cells;
    assert.equal(cells.length, 42, `${y}-${m}`);
    assert.equal(cells.filter(c => c.inMonth).length, new Date(Date.UTC(y, m, 0)).getUTCDate(), `${y}-${m}`);
    const first = cells[0];
    assert.equal(new Date(Date.UTC(first.y, first.m - 1, first.d)).getUTCDay(), 1, `${y}-${m} 应从周一开始`);
  }
});

test('ISO 周数', () => {
  assert.equal(cellsOf(2026, 12)[17].week, 51);
  assert.equal(cellsOf(2027, 1)[1].week, 53);   // 2027-01-01 属于 2026 年第 53 周
});

test('全范围 1901–2099 无异常', () => {
  for (let y = 1901; y <= 2099; y += 7) for (const m of [1, 6, 12]) {
    const md = month(y, m);
    assert.ok(md.cells.length >= 28);
    assert.ok(day(y, m, 15).lunar.length >= 3);
  }
});

test('在线数据中无效的年份不会抹掉内置数据', () => {
  const r = JSON.parse(S.setHolidayData(JSON.stringify({ years: { 2026: { days: [{ date: 20260101 }, null, { date: '2026-1-1' }] }, 2028: null } })));
  assert.deepEqual(r.years, []);
  assert.equal(cellsOf(2026, 10)[1].hol, 'off');           // 内置的国庆假期还在
  assert.equal(JSON.parse(S.coverage()).coverage, 2027);
  S.setHolidayData(JSON.stringify({ years: {} }));
});

test('节日列表：只有本身放假的节日标红', () => {
  const ev = JSON.parse(S.yearEvents(2026));
  const off = n => ev.fest.find(f => f.n === n)?.off;
  assert.equal(off('劳动节'), true);
  assert.equal(off('除夕'), true);
  assert.equal(off('青年节'), false);   // 5/4 在劳动节假期里，但青年节本身不放假
  assert.equal(off('父亲节'), false);   // 6/21 在端午假期里
  assert.deepEqual(JSON.parse(S.yearEvents(0)).fest, []);   // 范围外的年份直接返回空
});

test('放假提示：早年无数据、未来未公布', () => {
  assert.match(day(1995, 3, 1).hol[0][0], /暂无 1995 年的放假数据/);
  assert.match(day(2099, 3, 1).hol[0][0], /2099 年放假安排尚未公布/);
});

test('跳转列表与逐日换算一致，包含闰月、冬至和支持范围首尾', () => {
  for (const year of [1901, 2023, 2025, 2026, 2027, 2033, 2034, 2099]) {
    const { terms, months, fest } = JSON.parse(S.yearEvents(year));
    assert.equal(months.length, 12);
    assert.equal(terms.length, 24);
    assert.equal(terms.at(-1).n, '冬至');
    for (const term of terms) {
      const lunar = ctx.Solar.fromYmd(year, term.m, term.d).getLunar();
      assert.equal(lunar.getJieQi(), term.n);
    }
    for (const [name, m, d] of [['春节', 1, 1], ['元宵节', 1, 15], ['端午节', 5, 5], ['中秋节', 8, 15]]) {
      const matches = fest.filter(f => f.n === name);
      assert.equal(matches.length, 1);
      const l = ctx.Solar.fromYmd(year, matches[0].m, matches[0].d).getLunar();
      assert.deepEqual([l.getMonth(), l.getDay()], [m, d]);
    }
    const eve = fest.find(f => f.n === '除夕');
    const next = ctx.Solar.fromYmd(year, eve.m, eve.d).next(1).getLunar();
    assert.deepEqual([next.getMonth(), next.getDay()], [1, 1]);
  }
});

test('跳转列表切换小年与洋节时使用当前设置', () => {
  try {
    S.setOptions(JSON.stringify({ intl: false, xiaonian: 'south' }));
    const { fest } = JSON.parse(S.yearEvents(2027));
    assert.ok(!fest.some(f => f.n === '情人节'));
    const day = fest.find(f => f.n === '小年');
    assert.equal(ctx.Solar.fromYmd(2027, day.m, day.d).getLunar().getDay(), 24);
  } finally {
    reset();
  }
});

test('跨年元旦与单日假期：跨年总天数一致、内置与在线边界不拆段、单日不显示重复区间', () => {
  try {
    for (const online of [false, true]) {
      useOnline(online);
      for (let y = 2001; y < 2027; y++) {
        const cDec = cellsOf(y, 12)[31];
        const cJan = cellsOf(y + 1, 1)[1];
        if (cDec.hol === 'off' && cJan.hol === 'off') {
          const hDec = day(y, 12, 31).hol.map(x => x[0]).join('');
          const hJan = day(y + 1, 1, 1).hol.map(x => x[0]).join('');
          const lenDec = (hDec.match(/共 (\d+) 天/) || [])[1];
          const lenJan = (hJan.match(/共 (\d+) 天/) || [])[1];
          assert.equal(lenDec, lenJan, `${y}-12-31 (${hDec}) vs ${y + 1}-01-01 (${hJan}) [online=${online}]`);
        }
        const hNewYear = day(y + 1, 1, 1).hol.map(x => x[0]).join('');
        assert.doesNotMatch(hNewYear, /(\d+月\d+日)–\1/, `${y + 1}-01-01 单日不应写成区间: ${hNewYear}`);
      }
      // 2023-12-30..2024-01-01 跨内置与在线年份边界也必须完整合并为 3 天
      assert.match(day(2023, 12, 31).hol.map(x => x[0]).join(''), /12月30日–1月1日，共 3 天/);
      assert.match(day(2024, 1, 1).hol.map(x => x[0]).join(''), /12月30日–1月1日，共 3 天/);
      assert.match(day(2025, 1, 1).hol.map(x => x[0]).join(''), /（1月1日，共 1 天）/);
    }
    // 模拟未来周一元旦（2028-12-30..2029-01-01 连休 3 天）
    const sim = JSON.parse(ONLINE);
    sim.years['2028'] = { days: [
      { date: '2028-01-01', name: '元旦', off: true },
      { date: '2028-10-01', name: '国庆节', off: true },
      { date: '2028-12-30', name: '元旦', off: true },
      { date: '2028-12-31', name: '元旦', off: true },
    ] };
    sim.years['2029'] = { days: [
      { date: '2029-01-01', name: '元旦', off: true },
      { date: '2029-10-01', name: '国庆节', off: true },
    ] };
    S.setHolidayData(JSON.stringify(sim));
    assert.match(day(2028, 12, 31).hol.map(x => x[0]).join(''), /12月30日–1月1日，共 3 天/);
    assert.match(day(2029, 1, 1).hol.map(x => x[0]).join(''), /12月30日–1月1日，共 3 天/);
  } finally {
    useOnline(false);
  }
});
