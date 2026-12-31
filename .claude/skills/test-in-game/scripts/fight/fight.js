// Fights in the new sets and compares what happens with what the database promises. Started by run.sh, never by itself.
const net = require('net');
const { spawn } = require('child_process');

const slots = { testgmDk: 0, testgmDw: 1, testgmElf: 2, testgmDl: 3, testgmMg: 4, testgm2Sum: 0, testgm2Rf: 1, test400Mg: 4, quest3Dk: 0 };
const accountOf = who => /^(testgm2|testgm|test400|quest3)/.exec(who)[0];
// The class of the character, the number of its armor and set, a skill which hits a single target, and its armor if it isn't all five.
const large = {
  testgmDk: { armor: 29, set: 54, skill: 43 }, testgmDw: { armor: 30, set: 55, skill: 4 },
  testgmElf: { armor: 31, set: 56, skill: 51, more: [{ g: 4, n: 15, slot: 0 }] }, testgmMg: { armor: 32, set: 57, skill: 57, groups: [8, 9, 10, 11] },
  testgmDl: { armor: 33, set: 58, skill: 61 }, testgm2Sum: { armor: 43, set: 59, skill: 4 }, testgm2Rf: { armor: 73, set: 60, skill: 269, groups: [7, 8, 9, 11] },
};
const angel = { g: 13, n: 0, slot: 8 }; // only critical hits, see prepare.sql
const dummyDefense = 400;

const sleep = ms => new Promise(done => setTimeout(done, ms));
const has = (hit, flag) => hit.attributes.split(', ').includes(flag);
const damage = hit => hit.health_damage + hit.shield_damage;
const results = [];
const check = (name, ok, text) => results.push({ name, ok, text });

// The fights run at the same time, so the lines are put in order at the end: by the number of the set.
function report() {
  results.sort((a, b) => (parseInt(a.name) || 0) - (parseInt(b.name) || 0));
  for (const r of results) console.log(`${r.ok ? 'ok    ' : 'NOT OK'}  ${r.name}: ${r.text}`);
  return results.filter(r => !r.ok).length;
}

function sql(query) {
  return new Promise((done, fail) => {
    const psql = spawn('psql', ['-p', '5433', '-d', 'openmu', '-v', 'ON_ERROR_STOP=1', '-At', '-f', '-']);
    let out = '', error = '';
    psql.stdout.on('data', d => out += d);
    psql.stderr.on('data', d => error += d);
    psql.on('close', code => code ? fail(new Error(error)) : done(out.trim()));
    psql.stdin.end(query);
  });
}

// One JSON object per line, and an answer for each command. Every group of fights has its own connection.
function connect() {
  const socket = net.connect(+process.env.OPENMU_ACTOR_PORT, '127.0.0.1');
  const waiting = [];
  let buffer = '';
  socket.on('error', e => { console.log('No test interface: ' + e.message); process.exit(1); });
  socket.on('data', data => {
    buffer += data;
    let end;
    while ((end = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, end);
      buffer = buffer.slice(end + 1);
      if (line.trim()) waiting.shift()?.(JSON.parse(line));
    }
  });
  return command => new Promise(done => { waiting.push(done); socket.write(JSON.stringify(command) + '\n'); });
}

const armor = (n, sets, level, groups = [7, 8, 9, 10, 11]) =>
  groups.map(g => ({ g, n, slot: g - 5, ...(sets[g] ? { set: sets[g], b: level } : {}) }));

async function login(ask, who, parts) {
  const actor = accountOf(who);
  if (parts) await sql(`select fight.dress('${who}', '${JSON.stringify(parts)}')`);
  const answer = await ask({ cmd: 'spawn', actor, slot: slots[who] });
  if (answer.ok === false) throw new Error(`${who} can't log in: ${answer.error}`);
  for (let i = 0; i < 40; i++) {
    await sleep(250);
    const { state } = await ask({ cmd: 'state', actor });
    if (state?.map && state.max_health > 0 && state.in_view?.length) { await sleep(400); return { actor, state: (await ask({ cmd: 'state', actor })).state }; }
  }
  throw new Error(who + ' is not in the game after ten seconds.');
}

const logout = async (ask, actor) => { await ask({ cmd: 'stop', actor }); await sleep(600); };
const find = (state, name) => String(state.in_view.find(o => o.name === name).id);

// Hits, in blocks, because the server keeps only the last 4096 events.
async function hit(ask, actor, target, count) {
  const hits = [];
  let last = (await ask({ cmd: 'events', actor, since: 1e15 })).last_seq;
  for (let done = 0; done < count; done += 1000) {
    const answer = await ask({ cmd: 'attack', actor, target, times: Math.min(1000, count - done), interval: 0 });
    if (answer.ok === false) throw new Error(`${actor} can't hit: ${answer.error}`);
    const events = await ask({ cmd: 'events', actor, since: last });
    last = events.last_seq;
    hits.push(...events.events.filter(e => e.type === 'hit' && e.direction === 'dealt'));
  }
  return hits;
}

// The damage of a critical hit without anything else.
const critical = hits => damage(hits.find(h => has(h, 'Critical') && !['Excellent', 'Double', 'IgnoreDefense'].some(f => has(h, f))) ?? { health_damage: NaN, shield_damage: 0 });

// The damage of a skill to the dummy, because some skills hit others beside it, too. The server accepts five casts in a row, and then needs a pause. One of them has to be only critical.
async function cast(ask, actor, target, skill) {
  const last = (await ask({ cmd: 'events', actor, since: 1e15 })).last_seq;
  for (let round = 0; round < 5; round++) {
    for (let i = 0; i < 5; i++) await ask({ cmd: 'skill', actor, skill, target });
    await sleep(300);
    const found = critical((await ask({ cmd: 'events', actor, since: last })).events.filter(e => e.type === 'hit' && e.direction === 'dealt' && e.target === 'Spider'));
    if (found) return found;
    await sleep(2200);
  }
  return NaN;
}

let bonuses;
// What the parts promise together: "count" of the set and their own bonus.
function promise(set, count, complete, level) {
  const sum = {};
  for (const b of bonuses.filter(b => b.set === set)) {
    if (b.number ? b.level === 0 && (complete || b.number < count) : b.level === level) sum[b.attribute] = (sum[b.attribute] ?? 0) + b.value * (b.number ? 1 : count);
  }
  return sum;
}

// A chance is right when it is within four and a half standard deviations: luck alone goes further only once in some thousand runs.
function checkChance(name, part, all, expected) {
  const chance = part / all, deviation = Math.sqrt(Math.max(expected * (1 - expected), 1e-9) / all);
  check(name, Math.abs(chance - expected) <= 4.5 * deviation, `${(chance * 100).toFixed(1)} % of ${all}, expected ${(expected * 100).toFixed(1)} %`);
}

// What the weapons already give: 10 % excellent and 5 % critical for each with that option. It is measured with many hits, and rounded.
const base = (hits, flag) => { const of = flag === 'Critical' ? hits.filter(h => !has(h, 'Excellent')) : hits; return Math.round(of.filter(h => has(h, flag)).length / of.length * 20) / 20; };
function checkChances(name, hits, without, sum) {
  const normal = hits.filter(h => !has(h, 'Excellent'));
  const count = flag => hits.filter(h => has(h, flag)).length;
  checkChance(name + ', double', count('Double'), hits.length, sum['Double Damage Chance'] ?? 0);
  checkChance(name + ', ignores defense', count('IgnoreDefense'), hits.length, sum['Defense Ignore Chance'] ?? 0);
  checkChance(name + ', excellent', count('Excellent'), hits.length, base(without, 'Excellent') + (sum['Excellent Damage Chance'] ?? 0));
  checkChance(name + ', critical', normal.filter(h => has(h, 'Critical')).length, normal.length, base(without, 'Critical') + (sum['Critical Damage Chance'] ?? 0));
}

async function largeSets(...names) {
  const ask = connect();
  for (const who of names) {
    const { armor: n, set, skill, groups, more = [] } = large[who];
    const count = (groups ?? [7, 8, 9, 10, 11]).length, sum = promise(set, count, true, 2), seen = [];
    for (const on of [false, true]) {
      const parts = armor(n, on ? { 7: set, 8: set, 9: set, 10: set, 11: set } : {}, 2, groups);
      let { actor, state } = await login(ask, who, [...parts]);
      const chances = await hit(ask, actor, find(state, 'Spider'), on ? 4000 : 2000);
      await logout(ask, actor);
      ({ actor, state } = await login(ask, who, [...parts, angel, ...more]));
      const spider = find(state, 'Spider');
      const strength = await cast(ask, actor, spider, skill);
      const hits = more.length ? [] : await hit(ask, actor, spider, on ? 400 : 1);
      await logout(ask, actor);
      seen.push({ health: state.max_health, chances, skill: strength, hits });
    }
    const [without, worn] = seen, name = `${set} ${who}`;
    checkChances(name, worn.chances, without.chances, sum);
    // Strength and the like raise the damage of a skill, too, but at most three times as much as the one of a normal hit.
    const needed = sum['Skill Damage Bonus'] ? sum['Skill Damage Bonus'] + 3 * (critical(worn.chances) - critical(without.chances)) : without.skill * 0.1;
    check(name + ', skill ' + skill, worn.skill - without.skill >= needed, `${without.skill} -> ${worn.skill}, at least ${Math.round(needed)} more`);
    if (sum['Maximum Health']) check(name + ', health', worn.health - without.health === sum['Maximum Health'], `${without.health} -> ${worn.health}`);
    checkFlags(name, worn.hits);
  }
}

// A double hit has exactly twice the damage, and one which ignores the defense exactly the defense of the dummy more.
function checkFlags(name, hits) {
  const plain = critical(hits), all = f => [...new Set(hits.filter(h => has(h, f) && !['Excellent', f === 'Double' ? 'IgnoreDefense' : 'Double'].some(o => has(h, o))).map(damage))];
  if (all('Double').length) check(name + ', damage of a double hit', all('Double').join() === String(plain * 2), `${plain} -> ${all('Double')}`);
  // The weakest hits do a minimum damage, whatever the defense is.
  if (all('IgnoreDefense').length && plain > dummyDefense / 2) check(name + ', damage without defense', all('IgnoreDefense').join() === String(plain + dummyDefense), `${plain} -> ${all('IgnoreDefense')}`);
}

// The sets of two to four parts, with the Rage Fighter: helm, armor and pants for the attack, and boots and jewels for the defense.
async function smallSets() {
  const ask = connect(), who = 'testgm2Rf', n = 61, groups = [7, 8, 9, 11];
  const wind = { g: 13, n: 23, slot: 10, set: 53, b: 1 }, weapon = set => ({ g: 0, n: 34, slot: 0, set, b: 1 });
  const cases = [['no set', {}, 1, [], 3000]];
  for (const set of [50, 51]) {
    cases.push([`${set}, one part, low`, { 8: set }, 1, [], 5000], [`${set}, one part, high`, { 8: set }, 2, [], 5000], [`${set}, two parts`, { 7: set, 8: set }, 1, [], 3000],
      [`${set}, three parts`, { 7: set, 8: set, 9: set }, 2, [], 3000]);
  }
  cases.push(['53, two parts', { 11: 53 }, 1, [wind], 3000], ['50 and 53 together', { 7: 50, 8: 50, 9: 50, 11: 53 }, 1, [wind], 3000]);
  let without;
  for (const [name, sets, level, more, count] of cases) {
    const parts = [...armor(n, sets, level, groups), ...more], { actor, state } = await login(ask, who, parts);
    const hits = await hit(ask, actor, find(state, 'Spider'), count);
    await logout(ask, actor);
    without ??= { hits, health: state.max_health };
    const sum = {};
    for (const set of new Set(parts.filter(p => p.set).map(p => p.set))) for (const [a, v] of Object.entries(promise(set, parts.filter(p => p.set === set).length, false, level))) sum[a] = (sum[a] ?? 0) + v;
    checkChances(name, hits, without.hits, sum);
    if (sum['Critical Damage Bonus']) check(name + ', critical damage', critical(hits) - critical(without.hits) >= sum['Critical Damage Bonus'], `${critical(without.hits)} -> ${critical(hits)}`);
    if (sum['Maximum Health']) check(name + ', health', state.max_health - without.health === sum['Maximum Health'], `${without.health} -> ${state.max_health}`);
  }
  // The weapon as the fourth part. It is a part both times, because a weapon of a set has more damage of its own.
  for (const set of [50, 51]) {
    const seen = [];
    for (const sets of [{ 7: set, 8: set }, { 7: set, 8: set, 9: set }]) {
      const { actor, state } = await login(ask, who, [...armor(n, sets, 1, groups), weapon(set), angel]);
      seen.push(await cast(ask, actor, find(state, 'Spider'), large[who].skill));
      await logout(ask, actor);
    }
    check(`${set}, the weapon as fourth part, skill`, seen[1] - seen[0] >= 30, `${seen[0]} -> ${seen[1]}, at least 30 more`);
  }
}

// What helps somebody who is hit. The defense counts in full in the text of an item, and half for the damage.
async function defense() {
  const ask = connect(), attacker = 'test400Mg', who = 'quest3Dk', n = 17;
  const ice = level => ({ g: 13, n: 8, slot: 10, set: 52, b: level }), wind = level => ({ g: 13, n: 23, slot: 10, set: 53, b: level });
  const { actor: enemy } = await login(ask, attacker, [angel]);
  await ask({ cmd: 'say', actor: enemy, text: '/pvp on' });
  const dress = async parts => { const { actor, state } = await login(ask, who, parts); return { actor, state, id: find((await ask({ cmd: 'state', actor: enemy })).state, who) }; };

  const taken = [];
  for (const parts of [armor(n, { 10: 52, 11: 53 }, 1), armor(n, { 10: 52, 11: 52 }, 1), [...armor(n, { 10: 52, 11: 52 }, 1), ice(1)]]) {
    const { actor, id } = await dress(parts);
    taken.push(critical(await hit(ask, enemy, id, 20)));
    await logout(ask, actor);
  }
  const of = count => (promise(52, count, false, 0)['Base Defense'] ?? 0) / 2;
  check('52, defense of two parts', taken[0] - taken[1] === of(2), `damage ${taken[0]} -> ${taken[1]}, expected ${of(2)} less`);
  check('52, defense of three parts', taken[0] - taken[2] === of(3), `damage ${taken[0]} -> ${taken[2]}, expected ${of(3)} less`);

  for (const [name, parts, count, level] of [['one part, low', armor(n, { 10: 52 }, 1), 1, 1], ['one part, high', armor(n, { 10: 52 }, 2), 1, 2], ['three parts', [...armor(n, { 10: 52, 11: 52 }, 2), ice(2)], 3, 2]]) {
    const { actor, id } = await dress(parts);
    const last = (await ask({ cmd: 'events', actor: enemy, since: 1e15 })).last_seq;
    await ask({ cmd: 'attack', actor: enemy, target: id, times: 300, interval: 0 });
    await sleep(900); // It comes back half a second later.
    const events = (await ask({ cmd: 'events', actor: enemy, since: last })).events.filter(e => e.type === 'hit');
    const sum = direction => events.filter(e => e.direction === direction).reduce((all, e) => all + damage(e), 0);
    const share = sum('received') / sum('dealt'), expected = promise(52, count, false, level)['Damage Reflection'];
    check(`52, reflected damage, ${name}`, Math.abs(share - expected) < 0.006, `${(share * 100).toFixed(2)} %, expected ${Math.round(expected * 100)} %, rounded down for each hit`);
    await logout(ask, actor);
  }

  // The health is full before the damage of the hit counts. The hits have to come one by one to see that.
  for (const [name, parts, count, level, times] of [['one part, high', armor(n, { 10: 53 }, 2), 1, 2, 2500], ['three parts', [...armor(n, { 10: 53, 11: 53 }, 2), wind(2)], 3, 2, 2500]]) {
    const { actor, id, state } = await dress(parts);
    let before = state, could = 0, did = 0;
    for (let i = 0; i < times; i++) {
      const [h] = (await ask({ cmd: 'attack', actor: enemy, target: id, times: 1, interval: 0 })).hits, now = (await ask({ cmd: 'state', actor })).state;
      if (damage(h) && before.max_health - before.health > 3 * damage(h) + 300) { could++; if (now.health >= now.max_health - damage(h) - 5) did++; }
      before = now;
    }
    checkChance(`53, full recovery, ${name}`, did, could, promise(53, count, false, level)['Chance to fully recover health when getting hit'] ?? 0);
    await logout(ask, actor);
  }
  await logout(ask, enemy);
}

(async () => {
  bonuses = JSON.parse(await sql('select json_agg(json_build_object(\'set\', n, \'number\', number, \'level\', level, \'attribute\', attribute, \'value\', value)) from generate_series(50, 60) n join fight.bonus on set_id = fight.set_id(n)'));
  await Promise.all([largeSets('testgmDk', 'testgmDw', 'testgmElf', 'testgmMg', 'testgmDl'), largeSets('testgm2Sum', 'testgm2Rf').then(smallSets), defense()]);
  const failed = report();
  console.log(failed ? `${failed} NOT OK` : 'Everything is as promised.');
  process.exit(failed ? 1 : 0);
})().catch(e => { report(); console.log(e.stack); process.exit(1); });
