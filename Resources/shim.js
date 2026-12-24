// 岁时 · calendar logic on top of lunar-javascript. Every public function returns a JSON string.
var SUISHI = (function () {
  'use strict';
  var CN_NUM = ['〇', '一', '二', '三', '四', '五', '六', '七', '八', '九', '十', '十一', '十二'];
  var WEEK = ['日', '一', '二', '三', '四', '五', '六'];
  var SOLAR_MAIN = { '1-1': '元旦', '5-1': '劳动节', '10-1': '国庆节' };
  var SOLAR_OTHER = { '2-14': '情人节', '3-8': '妇女节', '3-12': '植树节', '4-1': '愚人节', '5-4': '青年节', '6-1': '儿童节',
    '7-1': '建党节', '8-1': '建军节', '9-10': '教师节', '12-13': '公祭日', '12-24': '平安夜', '12-25': '圣诞节' };
  var INTL = { '情人节': 1, '愚人节': 1, '平安夜': 1, '圣诞节': 1, '母亲节': 1, '父亲节': 1, '感恩节': 1 };
  var LUNAR_FEST = { '1-1': '春节', '1-15': '元宵节', '2-2': '龙抬头', '5-5': '端午节', '7-7': '七夕', '7-15': '中元节',
    '8-15': '中秋节', '9-9': '重阳节', '12-8': '腊八节' };
  // Zodiac order, with the same date boundaries as lunar-javascript's getXingZuo().
  var SIGNS = [['白羊', '3/21–4/19'], ['金牛', '4/20–5/20'], ['双子', '5/21–6/21'], ['巨蟹', '6/22–7/22'],
    ['狮子', '7/23–8/22'], ['处女', '8/23–9/22'], ['天秤', '9/23–10/23'], ['天蝎', '10/24–11/22'],
    ['射手', '11/23–12/21'], ['摩羯', '12/22–1/19'], ['水瓶', '1/20–2/18'], ['双鱼', '2/19–3/20']];
  // The Moon's house counted from the reader's sign (whole signs): theme, [感情, 工作, 财运] out of 5, and one text per
  // 10° of the house (at most 18 characters, so it stays on one line in the smallest panel). The Moon moves about 13° a day, so consecutive days nearly always read differently.
  var HOUSES = [
    ['自我', [4, 4, 3], [
      ['精神头足，先做最想做的事', '惦记最久的那件，往前提一提。'],
      ['照自己的节奏来', '别人的意见可以听，不必都接。'],
      ['说出你想要的', '含糊着等对方猜，多半会等空。']]],
    ['钱物', [3, 3, 4], [
      ['把账理一理，心里就踏实', '先停掉用不上的订阅，省下来看得见。'],
      ['慢慢挑，才合心意', '先比较再下单，冲动买的容易闲置。'],
      ['别先给自己打折', '谈报酬时，摆出做过的事最有用。']]],
    ['沟通', [3, 4, 3], [
      ['消息多，先回要紧的', '挑三条先回，其余的集中处理。'],
      ['出门走走，换换思路', '坐着想不通的事，聊几句可能就通了。'],
      ['把话写下来再发', '发之前读一遍，少一次来回解释。']]],
    ['家', [4, 2, 3], [
      ['早点回家', '做顿饭，或安静待着，力气就回来了。'],
      ['给家里打个电话', '不用有事才联系，问问近况就好。'],
      ['收拾一个角落就够了', '理好一张桌子，心也跟着定下来。']]],
    ['玩乐与恋爱', [5, 3, 3], [
      ['玩得认真一点', '留一段不谈正事的时间，看场电影。'],
      ['喜欢就表现出来', '夸一句、约一次，都比藏着好。'],
      ['灵感来了先记下', '先写个粗糙版本，好不好以后再说。']]],
    ['日常', [2, 4, 3], [
      ['把小事清掉', '一件一件划掉，比盯着大目标发愁管用。'],
      ['按时吃饭，早点睡', '忙到点就停一停，走动几步再继续。'],
      ['细节上多看一眼', '交出去前核对数字和日期，省得返工。']]],
    ['伴侣与合作', [5, 3, 3], [
      ['先听完，再表态', '分歧往往没有想的那么大。'],
      ['找个搭档一起做', '说清各自负责什么，合作会很舒服。'],
      ['让一步，不算输', '先认下自己那部分，对方也会松口。']]],
    ['信任与共享', [3, 3, 2], [
      ['大额支出先放一晚', '看清条款再答应，晚一天通常不碍事。'],
      ['找信得过的人聊聊', '心事说出来，不必一个人消化。'],
      ['该翻篇的，就翻篇', '腾出来的地方，留给新的事。']]],
    ['学习与远方', [3, 4, 3], [
      ['学点新东西', '翻开那本一直没看的书，会有收获。'],
      ['把眼光放远一点', '半年后不在意的事，现在也不必纠结。'],
      ['把旅行排进日历', '先定日期，哪怕只是周末去趟邻市。']]],
    ['事业', [2, 5, 4], [
      ['站到前面去', '该汇报就汇报，该署名就署名。'],
      ['先攻最难的那件', '难的做完，剩下的都算轻松。'],
      ['答应之前先看日程', '能做的接下来，做不完的早点说。']]],
    ['朋友', [4, 4, 4], [
      ['去见见朋友', '久没联系的人，发句问候就能接上。'],
      ['计划说出来，有人搭把手', '得了帮忙，别忘了道声谢。'],
      ['许个长一点的愿', '写成一句话，再定下第一步。']]],
    ['独处', [3, 2, 2], [
      ['允许自己慢下来', '少排一件事，发会儿呆不算浪费。'],
      ['留点时间给自己', '不想去的局，可以婉拒。'],
      ['收个尾，准备重新出发', '没做完的先列成清单，过两天再动手。']]]
  ];
  // The Sun stays about a month in one house and lifts the area that house rules (index into the scores).
  var SUN_LIFT = { 2: 2, 5: 0, 6: 1, 7: 0, 8: 2, 10: 1 };
  var opts = { intl: true, xiaonian: 'north' };
  // Per-day derived values (plain strings/flags only — caching lunar-javascript objects costs ~3 MB per month).
  var cache = {}, cacheSize = 0, CACHE_MAX = 4000;
  // Online holiday data (data/holidays.json). A year present here fully replaces the built-in data for that year.
  var overrides = {};      // year -> { 'YYYY-MM-DD': { n: name, w: isWorkday } }
  var overrideMeta = { updated: '', source: '' };

  function pad(n) { return n < 10 ? '0' + n : '' + n; }
  function key(y, m, d) { return y + '-' + pad(m) + '-' + pad(d); }
  function utc(y, m, d) { return Date.UTC(y, m - 1, d); }
  function diff(a, b) { return Math.round((utc(b[0], b[1], b[2]) - utc(a[0], a[1], a[2])) / 864e5); }
  function addDays(y, m, d, n) { var t = new Date(Date.UTC(y, m - 1, d + n)); return [t.getUTCFullYear(), t.getUTCMonth() + 1, t.getUTCDate()]; }
  function weekday(y, m, d) { return new Date(Date.UTC(y, m - 1, d)).getUTCDay(); }
  function isoWeek(y, m, d) {
    var t = new Date(Date.UTC(y, m - 1, d)); var n = t.getUTCDay() || 7; t.setUTCDate(t.getUTCDate() + 4 - n);
    var y0 = Date.UTC(t.getUTCFullYear(), 0, 1); return Math.ceil(((t - y0) / 864e5 + 1) / 7);
  }
  function nthWeekday(y, m, wd, n) { var first = weekday(y, m, 1); return 1 + ((wd - first + 7) % 7) + (n - 1) * 7; }
  function daysIn(y, m) { return new Date(Date.UTC(y, m, 0)).getUTCDate(); }
  function today() { var t = new Date(); return [t.getFullYear(), t.getMonth() + 1, t.getDate()]; }
  function md(a) { return a[1] + '月' + a[2] + '日'; }
  function sYmd(s) { return [s.getYear(), s.getMonth(), s.getDay()]; }

  function getHol(y, m, d) {
    var yo = overrides[y];
    if (yo) { var o = yo[key(y, m, d)]; return o ? { work: o.w, name: o.n, target: o.n } : null; }
    var h = HolidayUtil.getHoliday(y, m, d);
    return h ? { work: h.isWork(), name: h.getName(), target: h.getTarget() } : null;
  }
  function holidaysOf(y) {   // [{ n, d: [y,m,d], t, w }]
    var yo = overrides[y];
    if (yo) return Object.keys(yo).map(function (k) { return { n: yo[k].n, d: k.split('-').map(Number), t: yo[k].n, w: yo[k].w }; });
    return HolidayUtil.getHolidays(y).map(function (h) { return { n: h.getName(), d: h.getDay().split('-').map(Number), t: h.getTarget(), w: h.isWork() }; });
  }
  function hasData(y) { return !!overrides[y] || HolidayUtil.getHolidays(y).length > 0; }
  function coverage() { var y = 2001; while (hasData(y + 1)) y++; return y; }

  // Negative lunar months are leap months and never match a regular festival.
  function festivals(y, m, d, lm, ld) {
    var fest = [];
    if (LUNAR_FEST[lm + '-' + ld]) fest.push({ n: LUNAR_FEST[lm + '-' + ld], main: true });
    if (lm === 12) {
      if (ld >= 29) {
        var nx = Solar.fromYmd(y, m, d).next(1).getLunar();
        if (nx.getMonth() === 1 && nx.getDay() === 1) fest.push({ n: '除夕', main: true });
      }
      if ((opts.xiaonian === 'north' && ld === 23) || (opts.xiaonian === 'south' && ld === 24)) fest.push({ n: '小年', main: true });
    }
    var sk = m + '-' + d;
    if (SOLAR_MAIN[sk]) fest.push({ n: SOLAR_MAIN[sk], main: true });
    if (SOLAR_OTHER[sk]) fest.push({ n: SOLAR_OTHER[sk] });
    if (m === 5 && d === nthWeekday(y, 5, 0, 2)) fest.push({ n: '母亲节' });
    if (m === 6 && d === nthWeekday(y, 6, 0, 3)) fest.push({ n: '父亲节' });
    if (m === 11 && d === nthWeekday(y, 11, 4, 4)) fest.push({ n: '感恩节' });
    return fest.filter(function (f) { return opts.intl || !INTL[f.n]; });
  }

  function info(y, m, d) {
    var k = key(y, m, d);
    if (cache[k]) return cache[k];
    if (cacheSize >= CACHE_MAX) { cache = {}; cacheSize = 0; }
    var lunar = Solar.fromYmd(y, m, d).getLunar();
    var lm = lunar.getMonth(), ld = lunar.getDay(), leap = lm < 0;
    var fest = festivals(y, m, d, lm, ld);
    var h = getHol(y, m, d);
    var r = {
      leap: leap, lm: lm, ld: ld, fest: fest, jq: lunar.getJieQi(),
      monthName: (leap ? '闰' : '') + lunar.getMonthInChinese().replace('闰', '') + '月',
      dayName: lunar.getDayInChinese(),
      hol: h
    };
    cache[k] = r; cacheSize++;
    return r;
  }
  function sub(i) {
    var main = i.fest.filter(function (f) { return f.main; })[0];
    if (main) return { t: main.n, k: 'fe' };
    if (i.jq) return { t: i.jq, k: i.jq === '清明' ? 'fe' : 'jq' };
    if (i.fest.length) return { t: i.fest[0].n, k: 'fe' };
    if (i.ld === 1) return { t: i.monthName, k: 'lm' };
    return { t: i.dayName, k: '' };
  }
  function rel(a) {
    var n = diff(today(), a);
    if (n === 0) return '今天'; if (n === 1) return '明天'; if (n === -1) return '昨天';
    if (n === 2) return '后天'; if (n === -2) return '前天';
    return n > 0 ? n + ' 天后' : (-n) + ' 天前';
  }
  function normHolName(s) { return String(s || '').replace(/节$/, ''); }
  function holidayBlocks(y) {
    var out = [];
    [y - 1, y, y + 1].forEach(function (yy) {
      var list = holidaysOf(yy).filter(function (h) { return !h.w; });
      list.sort(function (a, b) { return utc(a.d[0], a.d[1], a.d[2]) - utc(b.d[0], b.d[1], b.d[2]); });
      list.forEach(function (h) {
        var last = out[out.length - 1];
        var same = last && (last.target === h.t || normHolName(last.name) === normHolName(h.n));
        if (same && diff(last.end, h.d) === 1) { last.end = h.d; last.len++; }
        else out.push({ name: h.n, start: h.d, end: h.d, len: 1, target: h.t });
      });
    });
    return out;
  }
  function isWorkday(y, m, d) {
    var h = getHol(y, m, d);
    if (h) return h.work;
    var w = weekday(y, m, d); return w !== 0 && w !== 6;
  }

  // Geocentric ecliptic longitudes in degrees at noon, Beijing time.
  function longitudes(y, m, d) {
    var days = Solar.fromYmdHms(y, m, d, 12, 0, 0).getJulianDay() - 8 / 24 - 2451545;
    var t = (days + ShouXingUtil.dtT(days)) / 36525;
    function deg(rad) { return ((rad * 180 / Math.PI) % 360 + 360) % 360; }
    return { sun: deg(ShouXingUtil.saLon(t, -1)), moon: deg(ShouXingUtil.mLon(t, -1) + ShouXingUtil.nutationLon2(t)) };
  }

  return {
    signs: function () { return JSON.stringify(SIGNS.map(function (s) { return { n: s[0], span: s[1] }; })); },

    // For entertainment, but reproducible: the same sign and date always give the same reading, offline.
    horoscope: function (sign, y, m, d) {
      var own = SIGNS.map(function (s) { return s[0]; }).indexOf(sign), lon = longitudes(y, m, d);
      function house(deg) { return (Math.floor(deg / 30) - own + 12) % 12 + 1; }
      var moon = house(lon.moon), h = HOUSES[moon - 1], text = h[2][Math.floor(lon.moon % 30 / 10)];
      var lift = SUN_LIFT[house(lon.sun)];
      return JSON.stringify({
        title: text[0], text: text[1],
        scores: ['感情', '工作', '财运'].map(function (n, i) { return { n: n, v: Math.min(5, h[1][i] + (i === lift ? 1 : 0)) }; }),
        basis: '月亮在' + SIGNS[Math.floor(lon.moon / 30)][0] + '座，' + sign + '座的第 ' + moon + ' 宫（' + h[0] + '）'
      });
    },

    // json: contents of data/holidays.json → returns { years: [...], coverage }
    setHolidayData: function (json) {
      var data = JSON.parse(json), next = {};
      Object.keys((data && data.years) || {}).forEach(function (ys) {
        var y = +ys, map = {}, n = 0, entry = data.years[ys], days = entry && Array.isArray(entry.days) ? entry.days : [];
        if (!(y > 2000 && y < 2200) || !days.length) return;
        days.forEach(function (dd) {
          if (!dd || typeof dd.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(dd.date) || +dd.date.slice(0, 4) !== y) return;
          map[dd.date] = { n: String(dd.name || '节假日').split('、')[0], w: !dd.off }; n++;
        });
        if (n) next[y] = map;    // a year with no usable entries must not wipe the built-in data
      });
      overrides = next; overrideMeta = { updated: data.updated || '', source: data.source || '' }; cache = {}; cacheSize = 0;
      return JSON.stringify({ years: Object.keys(next).map(Number), coverage: coverage() });
    },
    coverage: function () { return JSON.stringify({ coverage: coverage(), updated: overrideMeta.updated }); },

    setOptions: function (json) { var o = JSON.parse(json); opts.intl = !!o.intl; opts.xiaonian = o.xiaonian || 'north'; cache = {}; cacheSize = 0; return '{}'; },

    month: function (y, m) {
      var offset = (weekday(y, m, 1) + 6) % 7;
      var weeks = 6;   // fixed height: the panel never jumps between months
      var cells = [];
      for (var i = 0; i < weeks * 7; i++) {
        var p = addDays(y, m, 1, i - offset), it = info(p[0], p[1], p[2]), s = sub(it), wd = weekday(p[0], p[1], p[2]);
        cells.push({
          k: key(p[0], p[1], p[2]), y: p[0], m: p[1], d: p[2], inMonth: p[1] === m,
          sub: s.t, kind: s.k, hol: it.hol ? (it.hol.work ? 'work' : 'off') : '',
          weekend: wd === 0 || wd === 6, week: isoWeek(p[0], p[1], p[2]),
          tip: it.monthName + it.dayName + (it.hol ? ' · ' + it.hol.name + (it.hol.work ? '调休上班' : '放假') : '')
        });
      }
      var a = info(y, m, 1), b = info(y, m, daysIn(y, m)), bl = Solar.fromYmd(y, m, daysIn(y, m)).getLunar();
      var months = a.monthName === b.monthName ? a.monthName : a.monthName + ' – ' + b.monthName;
      return JSON.stringify({
        title: CN_NUM[m] + '月', year: y,
        gz: bl.getYearInGanZhi() + bl.getYearShengXiao() + '年 · ' + months, cells: cells
      });
    },

    day: function (y, m, d) {
      var it = info(y, m, d), L = Solar.fromYmd(y, m, d).getLunar(), self = [y, m, d];
      var chips = [];
      if (it.hol) chips.push({ t: it.hol.work ? '调休上班 · ' + it.hol.name : it.hol.name + ' · 放假', k: it.hol.work ? '' : 'r' });
      it.fest.forEach(function (f) { if (!it.hol || it.hol.name.indexOf(f.n.slice(0, 2)) !== 0) chips.push({ t: f.n, k: 'r' }); });
      if (it.jq) chips.push({ t: it.jq, k: 'g' });
      var sj = L.getShuJiu(), fu = L.getFu();
      if (sj) chips.push({ t: sj.getName() + ' · 第' + sj.getIndex() + '天', k: '' });
      if (fu) chips.push({ t: fu.getName() + ' · 第' + fu.getIndex() + '天', k: '' });

      var nj = L.getNextJieQi(true), njd = sYmd(nj.getSolar()), pj = L.getPrevJieQi(false);
      var jq = it.jq
        ? [['今日' + it.jq + '，' + nj.getName() + ' ', '']] : [[nj.getName() + ' · ', '']];
      jq.push([String(diff(self, njd)), 'em'], [' 天后', '']);
      // Dates and context go to the tooltip, the row itself only counts days.
      var jqTip = nj.getName() + ' ' + md(njd) + (it.jq ? '' : '，上一节气' + pj.getName());

      var blocks = holidayBlocks(y).filter(function (b) { return diff(self, b.end) >= 0; });
      var cov = coverage(), pending = y > cov ? y : (y + 1 > cov ? y + 1 : 0);
      var hol = [[pending ? pending + ' 年放假安排尚未公布'
        : !hasData(y) ? '暂无 ' + y + ' 年的放假数据' : '暂无已公布的放假安排', 'mute']];
      var holTip = pending ? '通常前一年 11 月发布，发布后自动同步' : !hasData(y) ? '收录 2001 年起的放假安排' : '';
      if (blocks.length) {
        var b = blocks[0], span = md(b.start) + (b.len > 1 ? '–' + md(b.end) : '');
        if (diff(b.start, self) >= 0) {
          hol = [['正在放' + b.name + '假，还剩 ', ''], [String(diff(self, b.end) + 1), 'em'], [' 天', '']];
        } else {
          hol = [[b.name + ' · ', ''], [String(diff(self, b.start)), 'em'], [' 天后，放 ' + b.len + ' 天', '']];
        }
        holTip = b.name + ' ' + span + '，共 ' + b.len + ' 天';
      }
      var lmObj = LunarMonth.fromYm(L.getYear(), L.getMonth());
      return JSON.stringify({
        header: y + '年' + m + '月' + d + '日 · 星期' + WEEK[weekday(y, m, d)] + ' · 第' + isoWeek(y, m, d) + '周',
        rel: rel(self),
        lunar: it.monthName + it.dayName,
        size: lmObj ? (lmObj.getDayCount() === 30 ? '月大' : '月小') : '',
        gz: L.getYearInGanZhi() + '年 ' + L.getMonthInGanZhi() + '月 ' + L.getDayInGanZhi() + '日 · 属' + L.getYearShengXiao() + ' · ' + L.getSolar().getXingZuo() + '座',
        chips: chips, jq: jq, jqTip: jqTip, hol: hol, holTip: holTip,
        yi: L.getDayYi().slice(0, 8), ji: L.getDayJi().slice(0, 8),
        extra: '冲' + L.getDayChongDesc() + ' · 煞' + L.getDaySha() + ' · ' + L.getXiu() + '宿' + L.getXiuLuck() + ' · ' + L.getDayNaYin()
      });
    },

    range: function (y1, m1, d1, y2, m2, d2) {
      var a = [y1, m1, d1], b = [y2, m2, d2];
      if (diff(a, b) < 0) { var t = a; a = b; b = t; }
      var span = diff(a, b), work = 0;
      for (var i = 0; i <= span; i++) { var p = addDays(a[0], a[1], a[2], i); if (isWorkday(p[0], p[1], p[2])) work++; }
      return JSON.stringify({
        a: md(a), b: md(b), years: a[0] === b[0] ? a[0] + ' 年' : a[0] + ' – ' + b[0],
        span: span, total: span + 1, work: work
      });
    },

    label: function (y, m, d) {
      var it = info(y, m, d);
      return JSON.stringify({ day: it.dayName, full: it.monthName + it.dayName, week: '周' + WEEK[weekday(y, m, d)],
        hol: it.hol ? (it.hol.work ? '班' : '休') : '' });
    },

    // All festivals and solar terms of a year, for the jump page.
    yearEvents: function (y) {
      var fest = [], terms = [], months = [];
      if (!(y >= 1901 && y <= 2099)) return JSON.stringify({ gz: '', fest: fest, terms: terms, months: months });
      // Reuse the library's month boundaries and term table instead of building 365 full day objects.
      var L = Solar.fromYmd(y, 7, 1).getLunar(), table = L.getJieQiTable(), termsByDate = {};
      Object.keys(table).forEach(function (name) {
        var date = table[name];
        // The table starts with last December. The second winter solstice has a distinct key.
        if (date.getYear() === y) termsByDate[date.toYmd()] = name === 'DONG_ZHI' ? '冬至' : name;
      });
      var lunarMonths = LunarYear.fromYear(y).getMonths(), index = 0;
      // getFirstJulianDay uses noon as the day boundary, fromYmd gives midnight.
      var jd = Math.floor(Solar.fromYmd(y, 1, 1).getJulianDay() + 0.5);
      for (var m = 1; m <= 12; m++) {
        var offName = '', mainName = '';
        for (var d = 1, n = daysIn(y, m); d <= n; d++, jd++) {
          while (lunarMonths[index + 1] && lunarMonths[index + 1].getFirstJulianDay() <= jd) index++;
          var month = lunarMonths[index], ld = jd - month.getFirstJulianDay() + 1;
          var it = { fest: festivals(y, m, d, month.getMonth(), ld), hol: getHol(y, m, d), jq: termsByDate[key(y, m, d)] };
          var wd = WEEK[weekday(y, m, d)];
          if (it.hol && !it.hol.work && !offName) offName = it.hol.name.replace(/节$/, '') === '元旦' ? '元旦' : it.hol.name;
          if (!mainName) it.fest.forEach(function (f) { if (f.main && !mainName) mainName = f.n; });
          var dayOff = !!(it.hol && !it.hol.work);
          it.fest.forEach(function (f) {
            // a minor festival inside another holiday's break (青年节 in the 劳动节 break) is not itself a day off
            var own = dayOff && (f.main || it.hol.name.indexOf(f.n.slice(0, 2)) === 0);
            fest.push({ n: f.n, m: m, d: d, w: '周' + wd, main: !!f.main, off: own });
          });
          if (it.jq) {
            terms.push({ n: it.jq, m: m, d: d, w: '周' + wd });
            if (it.jq === '清明' || it.jq === '冬至') fest.push({ n: it.jq, m: m, d: d, w: '周' + wd, main: it.jq === '清明', off: !!(it.hol && !it.hol.work) });
          }
        }
        months.push(offName ? { t: offName, off: true } : { t: mainName || (m === 12 ? '冬至' : ''), off: false });
      }
      return JSON.stringify({ gz: L.getYearInGanZhi() + L.getYearShengXiao() + '年', fest: fest, terms: terms, months: months });
    },

    noteMeta: function (y, m, d) {
      var it = info(y, m, d);
      return JSON.stringify({ rel: rel([y, m, d]), lunar: it.monthName + it.dayName });
    }
  };
})();
