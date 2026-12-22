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

  return {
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
        ? [['今日' + it.jq + '，下一节气' + nj.getName() + '（' + md(njd) + '，' + diff(self, njd) + ' 天后）', '']]
        : [[nj.getName() + ' · ' + md(njd) + '，还有 ', ''], [String(diff(self, njd)), 'em'], [' 天', ''], ['（上一节气' + pj.getName() + '）', 'mute']];

      var blocks = holidayBlocks(y).filter(function (b) { return diff(self, b.end) >= 0; });
      var cov = coverage(), pending = y > cov ? y : (y + 1 > cov ? y + 1 : 0);
      var hol = [[pending ? pending + ' 年放假安排尚未公布（通常前一年 11 月发布，发布后自动同步）'
        : !hasData(y) ? '暂无 ' + y + ' 年的放假数据（收录 2001 年起）' : '暂无已公布的放假安排', 'mute']];
      if (blocks.length) {
        var b = blocks[0], span = md(b.start) + (b.len > 1 ? '–' + md(b.end) : '');
        if (diff(b.start, self) >= 0) {
          hol = [['正在放' + b.name + '假（' + span + '，共 ' + b.len + ' 天），还剩 ', ''], [String(diff(self, b.end) + 1), 'em'], [' 天', '']];
        } else {
          hol = [[b.name + ' · ' + span + '，共 ' + b.len + ' 天，还有 ', ''], [String(diff(self, b.start)), 'em'], [' 天', '']];
        }
      }
      var lmObj = LunarMonth.fromYm(L.getYear(), L.getMonth());
      return JSON.stringify({
        header: y + '年' + m + '月' + d + '日 · 星期' + WEEK[weekday(y, m, d)] + ' · 第' + isoWeek(y, m, d) + '周',
        rel: rel(self),
        lunar: it.monthName + it.dayName,
        size: lmObj ? (lmObj.getDayCount() === 30 ? '月大' : '月小') : '',
        gz: L.getYearInGanZhi() + '年 ' + L.getMonthInGanZhi() + '月 ' + L.getDayInGanZhi() + '日 · 属' + L.getYearShengXiao() + ' · ' + L.getSolar().getXingZuo() + '座',
        chips: chips, jq: jq, hol: hol,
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
