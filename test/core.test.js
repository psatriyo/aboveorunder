// Runs the DOM-free core script from index.html in Node: `node --test`.
// Fix the time zone before anything reads the clock, so the DST cases are deterministic.
process.env.TZ = 'America/New_York';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const match = html.match(/<script id="core">([\s\S]*?)<\/script>/);
assert.ok(match, 'index.html must contain <script id="core">');
const core = vm.runInNewContext(
    match[1] + `\n;({
        I18N, WINDOWS, WEEK_MS, DAY_MS, HOUR_MS, MINUTE_MS, rollToCurrentCycle, weeklyOccurrence, cycleOf, currentUsage,
        workMs, momentAfterWork, computePace, addReading, newLimit, sanitizeState, migrateV1, migrateV2,
        parseDuration, parseLink, buildLink, buildCalendar
    })`,
    { URLSearchParams }
);
const {
    I18N, WINDOWS, WEEK_MS, DAY_MS, HOUR_MS, MINUTE_MS, rollToCurrentCycle, weeklyOccurrence, cycleOf, currentUsage,
    workMs, momentAfterWork, computePace, addReading, newLimit, sanitizeState, migrateV1, migrateV2,
    parseDuration, parseLink, buildLink, buildCalendar
} = core;

// Objects from the vm have another realm's prototypes, which deepEqual minds.
const plain = v => JSON.parse(JSON.stringify(v));
const NOW = new Date('2026-11-24T12:00:00-05:00').getTime(); // a Tuesday

test('rollToCurrentCycle maps past and future anchors onto the current week', () => {
    const start = NOW - 2 * DAY_MS;
    assert.equal(rollToCurrentCycle(start, NOW), start);
    assert.equal(rollToCurrentCycle(start - 3 * WEEK_MS, NOW), start);
    assert.equal(rollToCurrentCycle(start + 2 * WEEK_MS, NOW), start);
});

test('a reset exactly now starts a new cycle', () => {
    const r = computePace({ start: NOW - WEEK_MS, used: 0, now: NOW });
    assert.equal(r.cycleStart, NOW);
    assert.equal(r.elapsedMs, 0);
    assert.equal(r.remainingMs, WEEK_MS);
});

test('weeklyOccurrence returns the latest matching weekday and time at or before now', () => {
    for (let weekday = 0; weekday < 7; weekday++) {
        const d = new Date(weeklyOccurrence(weekday, 21 * 60 + 15, NOW));
        assert.equal(d.getDay(), weekday);
        assert.equal(d.getHours(), 21);
        assert.equal(d.getMinutes(), 15);
        assert.ok(d.getTime() <= NOW && NOW - d.getTime() < WEEK_MS + HOUR_MS);
    }
    assert.equal(weeklyOccurrence(2, 12 * 60, NOW), NOW);
});

test('weeklyOccurrence keeps the wall-clock time across a DST change', () => {
    const now = new Date('2026-11-03T12:00:00-05:00').getTime(); // clocks went back on 1 Nov
    const d = new Date(weeklyOccurrence(6, 20 * 60, now)); // Saturday 31 Oct, still in daylight time
    assert.equal(d.getHours(), 20);
    assert.equal(d.getDate(), 31);
});

test('cycleOf: weekly repeats, a 5-hour window ends, monthly follows the calendar', () => {
    const week = cycleOf(newLimit({ start: NOW - 9 * DAY_MS }), NOW);
    assert.deepEqual(plain(week), { start: NOW - 2 * DAY_MS, end: NOW + 5 * DAY_MS });
    assert.equal(cycleOf(newLimit(), NOW), null);
    assert.equal(cycleOf(newLimit({ day: 5 }), NOW), null, 'a weekday without a time is not a reset');

    const h5 = newLimit({ window: 'h5', start: NOW - HOUR_MS });
    assert.equal(cycleOf(h5, NOW).end, NOW + 4 * HOUR_MS);
    assert.equal(cycleOf(h5, NOW + 4 * HOUR_MS), null);

    const month = cycleOf(newLimit({ window: 'month', day: 31, minutes: 9 * 60 }), new Date(2027, 1, 10).getTime());
    assert.equal(month.start, new Date(2027, 0, 31, 9).getTime());
    assert.equal(month.end, new Date(2027, 1, 28, 9).getTime());
    assert.equal(cycleOf(newLimit({ window: 'month', day: 5 }), NOW), null);
});

test('usage from before the current window no longer counts', () => {
    const limit = newLimit({ start: NOW - 6 * DAY_MS, used: 80, updatedAt: NOW });
    assert.equal(currentUsage(limit, cycleOf(limit, NOW)), 80);
    const later = NOW + 2 * DAY_MS;
    assert.equal(currentUsage(limit, cycleOf(limit, later)), null);
    assert.equal(currentUsage({ ...limit, updatedAt: null }, cycleOf(limit, later)), 80, 'unknown age is kept');
});

test('status: early, on pace within 1%, under, slightly above, above, and at the limit', () => {
    const start = NOW - 3.5 * DAY_MS; // 50% of the week elapsed
    const status = (used, s = start) => computePace({ start: s, used, now: NOW }).status;
    assert.equal(status(0, NOW), 'early');
    assert.equal(status(5, NOW - HOUR_MS), 'early');
    assert.equal(status(60, NOW - HOUR_MS), 'over');
    assert.equal(status(50), 'even');
    assert.equal(status(50.9), 'even');
    assert.equal(status(40), 'under');
    assert.equal(status(55), 'slight');
    assert.equal(status(60), 'over');
    assert.equal(status(100, NOW - 6.995 * DAY_MS), 'limit');
});

test('difference, budget, projection and time to limit', () => {
    const start = NOW - 3.5 * DAY_MS;
    const r = computePace({ start, used: 60, now: NOW });
    assert.equal(r.timeElapsed, 50);
    assert.equal(r.difference, 10);
    assert.equal(r.differenceMs, 0.1 * WEEK_MS);
    assert.ok(Math.abs(r.pauseMs - 0.1 * WEEK_MS) < 1);
    assert.ok(Math.abs(r.budget - 40 / 3.5) < 1e-9);
    assert.ok(Math.abs(r.evenBudget - 100 / 7) < 1e-9);
    assert.equal(r.projected, 120);
    assert.ok(Math.abs(r.msToLimit - (40 / 60) * 3.5 * DAY_MS) < 1);

    const under = computePace({ start, used: 30, now: NOW });
    assert.equal(under.projected, 60);
    assert.equal(under.msToLimit, null);
    assert.equal(under.pauseMs, 0);
});

test('edge cases: too early to project, limit reached, less than a day left', () => {
    assert.equal(computePace({ start: NOW - HOUR_MS, used: 5, now: NOW }).projected, null);
    assert.equal(computePace({ start: NOW - 3.5 * DAY_MS, used: 100, now: NOW }).msToLimit, null);
    const lastDay = computePace({ start: NOW - 6.5 * DAY_MS, used: 90, now: NOW });
    assert.equal(lastDay.budget, null);
    assert.equal(lastDay.status, 'under');
});

test('an old reading keeps its projection as the clock runs on', () => {
    const start = NOW - 2 * DAY_MS;
    const at = now => computePace({ start, end: start + WEEK_MS, used: 40, now, measuredAt: NOW });
    assert.equal(at(NOW).projected, at(NOW + 2 * DAY_MS).projected);
    assert.equal(Math.round(at(NOW).projected), 140);
    assert.ok(at(NOW + 2 * DAY_MS).msToLimit < at(NOW).msToLimit);
    assert.equal(at(NOW + 4 * DAY_MS).msToLimit, 0);
});

test('recent readings pull the projection towards the recent rate', () => {
    const start = NOW - 3.5 * DAY_MS;
    const base = { start, end: start + WEEK_MS, used: 50, now: NOW };
    const busy = computePace({ ...base, log: [{ t: NOW - DAY_MS, u: 20 }, { t: NOW, u: 50 }] });
    const quiet = computePace({ ...base, log: [{ t: NOW - DAY_MS, u: 50 }, { t: NOW, u: 50 }] });
    assert.ok(busy.projected > 100 && quiet.projected < 100);
    assert.equal(computePace({ ...base, log: [{ t: start - DAY_MS, u: 90 }] }).projected, 100, 'other windows are ignored');
    const corrected = computePace({ ...base, log: [{ t: NOW - DAY_MS, u: 80 }] });
    assert.equal(corrected.projected, 75, 'a lower correction counts as no recent use');
});

test('days off take no part in the pace', () => {
    const monday = new Date(2026, 10, 23).getTime();
    const end = new Date(2026, 10, 30).getTime();
    const weekend = [6, 0];
    assert.equal(workMs(monday, end, weekend), 5 * DAY_MS);
    const friday = new Date(2026, 10, 28).getTime(); // Friday midnight, end of the working week
    const r = computePace({ start: monday, end, used: 100 * 4.9 / 5, now: friday, off: weekend });
    assert.equal(r.timeElapsed, 100);
    assert.equal(r.status, 'under');
    assert.equal(r.budget, null, 'only days off are left');
    assert.equal(r.evenBudget, 20);
    assert.equal(computePace({ start: monday, end, used: 98, now: friday }).status, 'over');

    // 80% used by the end of Tuesday: even pace reaches it at the end of Thursday.
    const tue = new Date(2026, 10, 25).getTime();
    assert.equal(computePace({ start: monday, end, used: 80, now: tue, off: weekend }).pauseMs, 2 * DAY_MS);
    assert.equal(momentAfterWork(friday, HOUR_MS, end + WEEK_MS, weekend), end + HOUR_MS);
});

test('days off follow the local calendar across a DST change', () => {
    const from = new Date(2026, 9, 31).getTime(); // Saturday 31 Oct
    const to = new Date(2026, 10, 2).getTime();
    assert.equal(workMs(from, to, [6]), 25 * HOUR_MS);
});

test('addReading merges quick adjustments and caps the log', () => {
    let log = addReading([], NOW, 10);
    log = addReading(log, NOW + MINUTE_MS, 12);
    assert.deepEqual(plain(log), [{ t: NOW + MINUTE_MS, u: 12 }]);
    log = addReading(log, NOW + HOUR_MS, 20);
    assert.equal(log.length, 2);
    for (let i = 0; i < 500; i++) log = addReading(log, NOW + (i + 2) * HOUR_MS, 30);
    assert.equal(log.length, 300);
});

test('sanitizeState drops anything invalid', () => {
    assert.equal(sanitizeState(null), null);
    assert.equal(sanitizeState({ limits: [] }), null);
    assert.equal(sanitizeState({ limits: 'x' }), null);
    const s = sanitizeState({
        limits: [null, { id: 'a', name: 5, window: 'constructor', start: 'x', used: 500, log: [{ t: 1, u: 2 }, { t: 'x' }, null] }],
        activeId: 'gone',
        offDays: [0, 0, 9, '1']
    });
    assert.equal(s.limits.length, 1);
    assert.equal(s.activeId, 'a');
    assert.deepEqual(plain(s.offDays), [0]);
    const l = s.limits[0];
    assert.deepEqual([l.name, l.window, l.start, l.used, l.log.length], ['', 'week', null, null, 1]);
    assert.deepEqual(plain(sanitizeState({ limits: [{}], offDays: [0, 1, 2, 3, 4, 5, 6] }).offDays), []);
});

test('migrateV1 converts end dates and remaining usage', () => {
    const local = '2026-11-20T21:00';
    const parsed = new Date(local).getTime();
    assert.deepEqual(
        plain(migrateV1({ resetTime: local, dateMode: 'end', mode: 'remaining', usage: '70.4' })),
        { start: parsed - WEEK_MS, dateMode: 'day', usageMode: 'remaining', used: 30 }
    );
    assert.deepEqual(
        plain(migrateV1({ resetTime: local, dateMode: 'start', mode: 'current', usage: '12' })),
        { start: parsed, dateMode: 'day', usageMode: 'current', used: 12 }
    );
    assert.deepEqual(plain(migrateV1({ resetTime: '', usage: '' })), { start: null, dateMode: 'day', usageMode: 'current', used: null });
});

test('migrateV2 keeps the reset and usage as one weekly limit of unknown age', () => {
    const s = migrateV2({ start: NOW, dateMode: 'in', usageMode: 'remaining', used: 42 });
    assert.equal(s.limits.length, 1);
    const { window, start, dateMode, usageMode, used, updatedAt } = s.limits[0];
    assert.deepEqual({ window, start, dateMode, usageMode, used, updatedAt },
        { window: 'week', start: NOW, dateMode: 'in', usageMode: 'remaining', used: 42, updatedAt: null });
});

test('parseDuration', () => {
    assert.equal(parseDuration('2d5h30m'), 2 * 1440 + 330);
    assert.equal(parseDuration('45m'), 45);
    for (const bad of ['', '0h', '5', 'h', '2h1d', '-1h']) assert.equal(parseDuration(bad), null, bad);
});

test('parseLink reads valid values and ignores the rest', () => {
    assert.deepEqual(plain(parseLink('#limit=Codex&window=week&reset=fri-21:05&used=42&off=sat,sun')),
        { used: 42, reset: { window: 'week', day: 5, minutes: 1265 }, offDays: [6, 0], name: 'Codex', window: 'week' });
    assert.deepEqual(plain(parseLink('#left=30&in=2h')), { used: 70, inMinutes: 120 });
    assert.deepEqual(plain(parseLink('#reset=15-09:00')), { reset: { window: 'month', day: 15, minutes: 540 } });
    for (const bad of ['', '#', '#cycleCard', '#used=101', '#used=abc', '#reset=xyz-10:00', '#reset=fri-25:00', '#reset=32-10:00', '#limit=x', '#in=0m']) {
        assert.equal(parseLink(bad), null, bad);
    }
});

test('buildLink round-trips through parseLink', () => {
    const limit = newLimit({ name: 'Claude & co + 50%', start: weeklyOccurrence(5, 1265, NOW), used: 42, updatedAt: NOW });
    const link = buildLink(limit, cycleOf(limit, NOW), [6]);
    assert.deepEqual(plain(parseLink(link)),
        { used: 42, reset: { window: 'week', day: 5, minutes: 1265 }, offDays: [6], name: 'Claude & co + 50%', window: 'week' });
    const month = newLimit({ window: 'month', day: 31, minutes: 60 });
    assert.equal(parseLink(buildLink(month, cycleOf(month, NOW), [])).reset.day, 31);
});

test('buildCalendar makes a repeating event', () => {
    const week = newLimit({ start: NOW - DAY_MS });
    const ics = buildCalendar(week, cycleOf(week, NOW), 'Claude, all models: usage resets', NOW);
    assert.match(ics, /DTSTART:20261130T170000Z\r\n/);
    assert.match(ics, /RRULE:FREQ=WEEKLY\r\n/);
    assert.ok(ics.replace(/\r\n /g, '').includes('SUMMARY:Claude\\, all models: usage resets'));
    assert.ok(ics.split('\r\n').every(l => Buffer.byteLength(l) <= 75));
    const month = newLimit({ window: 'month', day: 30, minutes: 540 });
    const monthly = buildCalendar(month, cycleOf(month, NOW), 'x', NOW);
    assert.match(monthly, /DTSTART:20261130T090000\r\n/);
    assert.match(monthly, /BYMONTHDAY=28,29,30;BYSETPOS=-1/);
});

test('every language has the same translation keys and placeholders', () => {
    const placeholders = s => [...s.matchAll(/\{(\w+)\}/g)].map(m => m[1]).sort().join(',');
    const en = I18N.en;
    for (const [lang, strings] of Object.entries(I18N)) {
        assert.deepEqual(Object.keys(strings).sort(), Object.keys(en).sort(), `keys differ in "${lang}"`);
        for (const key of Object.keys(en)) {
            assert.equal(placeholders(strings[key]), placeholders(en[key]), `placeholders differ in ${lang}.${key}`);
        }
    }
});

test('every translation key used in the markup and code exists', () => {
    const used = new Set();
    for (const m of html.matchAll(/data-i18n(?:-html)?="(\w+)"/g)) used.add(m[1]);
    for (const m of html.matchAll(/data-i18n-attr="([^"]+)"/g)) {
        m[1].split(';').forEach(pair => used.add(pair.split(':')[1]));
    }
    for (const m of html.matchAll(/\bt\('(\w+)'[,)]/g)) used.add(m[1]);
    for (const prefix of ['window_', 'summary_', 'used_', 'left_', 'fresh_']) {
        for (const window of Object.keys(WINDOWS)) used.add(prefix + window);
    }
    for (const status of ['under', 'slight', 'over', 'even', 'early', 'limit']) used.add('status_' + status);
    for (const key of used) assert.ok(key in I18N.en, `missing key "${key}"`);
});
