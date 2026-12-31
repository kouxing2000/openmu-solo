// Leads a team of bots with a test character through the test interface of the server, without a game client, and measures:
// how long jewels and gear lie on the ground until somebody takes them, and the pauses between the skills of the teammates.
//   node .claude/skills/test-in-game/scripts/team-test.js <account> <slot> <bots> <seconds> [map] [x y]
//   node .claude/skills/test-in-game/scripts/team-test.js testgm 3 4 130 亚特兰蒂斯3
// FIGHT=1  the leader attacks, too; otherwise it only walks to the monsters.
// TOWN=20  afterwards it stays that many seconds in Lorencia, so that the teammates can shop and upgrade.
// The server has to run with OPENMU_ACTOR_PORT=55999. Only for test accounts: the character gets experience and money, and
// its fixed team changes. Teams of different accounts can be led at the same time. x y is where to go when no monster is near.
const net = require('net');
const [account, slot, bots, seconds, map, waitX, waitY] = process.argv.slice(2);
if (!seconds) { console.log('usage: node team-test.js <account> <slot> <bots> <seconds> [map] [x y]'); process.exit(2); }
const port = +(process.env.OPENMU_ACTOR_PORT || 55999);

// One JSON object per line; an answer for each command, and events in between.
function connect(onEvent) {
  const socket = net.connect(port, '127.0.0.1');
  const waiting = [];
  let buffer = '';
  socket.on('error', e => { console.log(`No test interface at port ${port}: ${e.message}`); process.exit(1); });
  socket.on('data', data => {
    buffer += data;
    let end;
    while ((end = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, end);
      buffer = buffer.slice(end + 1);
      if (!line.trim()) continue;
      const message = JSON.parse(line);
      if (waiting.length) waiting.shift()(message); else onEvent?.(message.event ?? message);
    }
  });
  return { ask: command => new Promise(done => { waiting.push(done); socket.write(JSON.stringify(command) + '\n'); }), end: () => socket.destroy() };
}

const sleep = ms => new Promise(done => setTimeout(done, ms));
const start = Date.now(), time = () => ((Date.now() - start) / 1000).toFixed(0).padStart(4);
const onGround = {}, taken = [], casts = {}, messages = [];
let team = [], leader, lastKill;

const commands = connect();
const events = connect(e => {
  const now = Date.now();
  if (e.type === 'drop' && e.fresh) {
    const killer = lastKill && now - lastKill.now < 1500 ? lastKill.by : '?';
    onGround[e.id] = { now, name: e.name.replace('Slot 0: ', ''), killer };
  } else if (e.type === 'killed') {
    lastKill = { now, by: team.includes(e.killer) ? 'team' : e.killer === leader ? 'leader' : 'other ' + e.killer };
  } else if (e.type === 'drop_gone' && onGround[e.id]) {
    const drop = onGround[e.id];
    delete onGround[e.id];
    taken.push({ name: drop.name, seconds: (now - drop.now) / 1000, killer: drop.killer });
  } else if ((e.type === 'skill' || e.type === 'area_skill') && team.includes(e.attacker)) {
    ((casts[e.attacker] ??= {})[e.skill] ??= []).push(now);
  } else if (e.type === 'message' || e.type === 'chat') {
    messages.push(`${time()} ${e.sender ? e.sender + ': ' : ''}${e.message}`);
  }
});
const getState = async () => (await commands.ask({ cmd: 'state', actor: account })).state;
const say = text => commands.ask({ cmd: 'say', actor: account, text });

async function main() {
  const spawned = await commands.ask({ cmd: 'spawn', actor: account, slot: +slot });
  if (spawned.ok === false) throw new Error(JSON.stringify(spawned));
  await sleep(4000);
  await events.ask({ cmd: 'events', actor: account, since: 0, follow: true });

  // Right after the start of the server the bots aren't ready yet, so it asks again.
  await say('/move 勇者大陆');
  await sleep(2500);
  let state = await getState();
  for (let i = 0; i < 12 && state.party.length <= +bots; i++) {
    await say('/team ' + bots);
    await sleep(8000);
    state = await getState();
  }
  leader = state.character;
  team = state.party.filter(name => name !== leader);
  console.log(time(), `${leader}, level ${state.level}, with`, team.join(', ') || 'nobody');
  await sleep(3000);
  if (map) {
    await say('/move ' + map);
    await sleep(3000);
    state = await getState();
  }
  console.log(time(), 'in', state.map, state.x, state.y);

  const end = Date.now() + seconds * 1000;
  while (Date.now() < end) {
    await sleep(700);
    state = await getState();
    if (!state?.alive) continue;
    const [distance, monster] = state.in_view.filter(o => o.kind === 'monster' && o.alive)
      .map(o => [Math.max(Math.abs(o.x - state.x), Math.abs(o.y - state.y)), o]).sort((a, b) => a[0] - b[0])[0] ?? [];
    if (!monster) {
      if (waitX) await commands.ask({ cmd: 'walk', actor: account, x: +waitX, y: +waitY });
    } else if (distance <= 2) {
      if (process.env.FIGHT) await commands.ask({ cmd: 'attack', actor: account, target: String(monster.id), times: 1, interval: 0 });
    } else if (distance > 5 || process.env.FIGHT) {
      await commands.ask({ cmd: 'walk', actor: account, x: monster.x, y: monster.y });
    }
  }
  console.log(time(), 'end in', state?.map, state?.x, state?.y);

  console.log('\nPauses between the casts of a skill, in ms:');
  for (const [name, skills] of Object.entries(casts)) for (const [skill, times] of Object.entries(skills)) {
    const pauses = times.slice(1).map((t, i) => t - times[i]).filter(ms => ms > 60).sort((a, b) => a - b); // less is the same cast at several targets
    if (pauses.length > 2) console.log(`  ${name}, skill ${skill}: ${times.length} casts, shortest ${pauses.slice(0, 3).join(' ')}, median ${pauses[pauses.length >> 1]}`);
  }
  const isJewel = name => /祝福|灵魂|生命|创造|玛雅|守护|宝石|Jewel/.test(name), isMoney = name => /Zen|金/.test(name);
  const list = drops => drops.map(d => `${d.name} ${d.seconds.toFixed(0)} s (${d.killer})`).join(', ') || 'none';
  console.log('\nJewels were taken after (who killed the monster):', list(taken.filter(d => isJewel(d.name))));
  console.log('Other items:', list(taken.filter(d => !isJewel(d.name) && !isMoney(d.name)).slice(0, 40)));
  console.log('Still there:', list(Object.values(onGround).slice(-15).map(d => ({ ...d, seconds: (Date.now() - d.now) / 1000 }))));
  console.log('\nLast messages:\n' + messages.slice(-12).join('\n'));

  if (process.env.TOWN) {
    await say('/move 勇者大陆');
    await sleep(process.env.TOWN * 1000);
    console.log(time(), 'was in town');
  }
  await say('/team off');
  await sleep(1500);
  await commands.ask({ cmd: 'stop', actor: account });
}

main().then(() => process.exit(0), e => {
  console.log(e.message);
  process.exit(1);
});
