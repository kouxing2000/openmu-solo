// Compares the prices of the server with the ones which the client's own code calculates. Started by compare.sh.
// node compare.js <repository> <folder with server.jsonl and client.exe> <folder with the client's items>
const fs = require('fs'), childProcess = require('child_process');
const [root, work, itemFolder] = process.argv.slice(2);
const read = file => fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '');

// The numbers of the options, from the client's source.
const AT = {};
let last = -1;
for (const [, name, value] of read(root + '/MuMainSrc/src/source/Core/Globals/_enum.h').matchAll(/^\s*(AT_\w+)\s*(?:=\s*(\d+))?\s*,/gm)) {
  last = value !== undefined ? +value : last + 1;
  AT[name] = last;
}

// The additional option of the server as the client's one, with its value for each level.
const additionalOption = a =>
  /health.*recover/i.test(a) ? ['AT_LIFE_REGENERATION', 1] : /wizardry/i.test(a) ? ['AT_IMPROVE_MAGIC', 4]
  : /curse/i.test(a) ? ['AT_IMPROVE_CURSE', 4] : /rate/i.test(a) ? ['AT_IMPROVE_BLOCKING', 5]
  : /defense/i.test(a) ? ['AT_IMPROVE_DEFENSE', 4] : ['AT_IMPROVE_DAMAGE', 4];
const wingOption = a =>
  /health/i.test(a) && !/recover/i.test(a) ? 'AT_IMPROVE_HP_MAX' : /mana/i.test(a) && !/recover/i.test(a) ? 'AT_IMPROVE_MP_MAX'
  : /speed/i.test(a) ? 'AT_IMPROVE_ATTACK_SPEED' : /leader/i.test(a) ? 'AT_SET_OPTION_IMPROVE_CHARISMA'
  : /reflect/i.test(a) ? 'AT_DAMAGE_REFLECTION' : /health/i.test(a) ? 'AT_RECOVER_FULL_LIFE'
  : /mana/i.test(a) ? 'AT_RECOVER_FULL_MANA' : /abilit/i.test(a) ? 'AT_IMPROVE_AG_MAX' : 'AT_ONE_PERCENT_DAMAGE';

const items = {}, input = [], compared = [], missing = new Map();
for (const file of fs.readdirSync(itemFolder).filter(f => /^Group/.test(f))) {
  const group = JSON.parse(read(itemFolder + '/' + file));
  for (const i of group.items) {
    const type = group.group * 512 + i.number;
    items[type] = i;
    input.push(['a', type, +!!i.twoHanded, i.level || 0, i.durability || 0, i.magicDurability || 0, i.sellValue || 0, i.buyPrice || 0, ...(i.tags || [])].join(' '));
  }
}

// What isn't compared, because nobody can have it, or because the price isn't calculated.
// Tickets and their materials with +0, which don't exist, and items which only the cash shop had or nothing gives.
const nobodyHas = new Set(['13:11', '13:16', '13:17', '13:49', '13:50', '13:51', '14:17', '14:18', '14:19', '14:100', '14:110', '14:111',
  '14:121', '14:122', '14:141', '14:142', '14:143', '14:144']);
const isLeftOut = s => {
  const id = s.g + ':' + s.n;
  return s.level > 15
    || s.g === 13 && (s.n === 4 || s.n === 5)                       // the pets of the dark lord cost more with their level
    || s.g >= 7 && s.g <= 11 && s.n >= 62 && s.n <= 72              // the lucky sets, which nobody sells
    || s.where === 'all' && s.level === 0 && nobodyHas.has(id)
    || id === '13:66' && s.dur === 1                                // an almost used up invitation to Santa: 16 instead of 33 Zen
    || id === '13:3' && s.opt > 0                                   // the options of the Horn of Dinorant aren't translated here
    || /^4:(7|15)$/.test(id) && s.level > 3                         // arrows and bolts have three levels
    || s.exc > 0 && /^(0:19|2:13|4:18|5:10|5:36)$/.test(id);        // the weapons of the archangel are never excellent
};
const isUnknownItem = s => s.g === 13 && (s.n >= 200 || s.n >= 71 && s.n <= 75);  // its price is in the settings of Moss

for (const line of read(work + '/server.jsonl').trim().split('\n')) {
  const s = JSON.parse(line), type = s.g * 512 + s.n, item = items[type];
  if (!item) { missing.set(s.g + ':' + s.n, s.name); continue; }
  const options = s.wings.map(w => [AT[wingOption(w)], 0]);
  if (s.skill && item.skill) options.push([item.skill, 0]);
  if (s.luck) options.push([AT.AT_LUCK, 0]);
  if (s.opt) { const [name, value] = additionalOption(s.attr || ''); options.push([AT[name], value * s.opt]); }
  for (let i = 0; i < s.exc; i++) options.push([AT.AT_EXCELLENT_DAMAGE, 0]);
  input.push(['i', type, s.level, s.stack ? s.dur : s.max > 1 ? s.max : s.dur, +s.ancient, s.exc, s.sockets, +s.stack, options.length, ...options.flat()].join(' '));
  compared.push(s);
}
const output = childProcess.execFileSync(work + '/client.exe', { input: input.join('\n') + '\n', maxBuffer: 1 << 28 }).toString().trim().split(/\r?\n/);
if (output.length !== compared.length) throw new Error(`The client calculated ${output.length} of ${compared.length} items.`);

const titles = { buy: 'what a merchant wants', sell: 'what a merchant pays', worn: 'what a merchant pays for worn items', repair: 'repair at a merchant', self: 'repair by oneself', max: 'the highest durability' };
const count = {}, different = {};
const compare = (kind, s, client, server) => {
  count[kind] = (count[kind] || 0) + 1;
  if (client === server) return;
  const entry = (different[kind] ??= {})[s.g + ':' + s.n] ??= { name: s.name, values: 0 };
  entry.values++;
  entry.example ??= `+${s.level}, durability ${s.dur}` + (s.skill ? ', skill' : '') + (s.luck ? ', luck' : '') + (s.opt ? `, option ${s.opt}` : '')
    + (s.exc ? `, ${s.exc} excellent` : '') + (s.wing ? ', wing option' : '') + (s.ancient ? ', ancient' : '') + (s.sockets ? `, ${s.sockets} sockets` : '')
    + `: the client shows ${client}, the server takes ${server}`;
};
output.forEach((line, i) => {
  const s = compared[i], c = line.split(' ').map(Number), item = items[s.g * 512 + s.n];
  if (isLeftOut(s) || isUnknownItem(s)) return;
  if (s.where !== 'all') compare('buy', s, c[0], s.buy);
  const sellable = s.sellable && item.sellable !== false;
  if (sellable) compare('sell', s, c[2], s.sell[0]);
  if (c.length <= 3 || s.max <= 1) return;
  compare('max', s, c[1], s.max);
  if (sellable) { compare('worn', s, c[3], s.sell[1]); compare('worn', s, c[4], s.sell[2]); }
  if (s.repairable && item.repairable !== false) {
    compare('repair', s, c[5], s.repair[0]); compare('repair', s, c[7], s.repair[2]);
    compare('self', s, c[6], s.repair[1]); compare('self', s, c[8], s.repair[3]);
  }
});

if (missing.size) console.log('Not in the client:', [...missing].map(m => m.join(' ')).join(', '));
for (const kind of Object.keys(count)) {
  const entries = Object.entries(different[kind] || {});
  console.log(`${entries.length ? 'NOT OK' : 'ok    '}  ${titles[kind]}: ${entries.reduce((sum, [, e]) => sum + e.values, 0)} of ${count[kind]} differ`);
  for (const [id, e] of entries.slice(0, 40)) console.log(`          ${id} ${e.name}, ${e.values} x: ${e.example}`);
  if (entries.length > 40) console.log(`          and ${entries.length - 40} more items`);
}
process.exit(missing.size || Object.keys(different).length ? 1 : 0);
