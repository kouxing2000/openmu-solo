// Shops, wears and upgrades with the client which "client.js open" started. Each command says what happened, also when nothing did.
//   node items.js state                       what the character wears, the bag as a table, the money and the life
//   node items.js shop 828                    walks to the merchant with this monster number and opens the shop: slot, name, price
//   node items.js buy 0 2 4                   buys these slots of the open shop
//   node items.js sell 天蚕之盔               sells the first item of the bag whose name starts like that, to the open shop
//   node items.js wear 天蚕之盔=2 天蚕之铠=3   puts items of the bag on: 0 and 1 hands, 2 helm, 3 armor, 4 pants, 5 gloves, 6 boots, 7 wings, 8 pet,
//                                             9 pendant, 10 and 11 rings. What was worn there goes into the bag, so it needs room for that.
//   node items.js move 天蚕之盔=60            puts an item of the bag to another place there, its first square on this slot
//   node items.js jewel 天蚕之铠 12 13 20      uses the jewels of these slots of the bag on the item
//   node items.js make "8 68 0 0 0 1 3 1"      creates an item with /item and picks it up, for the account of a game master
const net = require('net'), readline = require('readline');

const connection = net.connect('\\\\.\\pipe\\mu-scripted-client');
connection.on('error', e => { console.log(`No scripted client is open: ${e.message}`); process.exit(1); });
const answers = readline.createInterface({ input: connection })[Symbol.asyncIterator]();
async function ask(cmd, fields = {}) {
  connection.write(JSON.stringify({ cmd, ...fields }) + '\n');
  return JSON.parse((await answers.next()).value);
}
const wait = ms => ask('sleep', { ms });
const FirstBagSlot = 12, Columns = 8, Rows = 8, HalfSquare = 20;

// An item which covers several squares is in the list once for each of them, the first one is its corner.
const bagOf = state => [...new Map([...state.inventory].reverse().map(item => [item.name + cornerOf(state, item), item])).values()].reverse();
const has = (state, item, slot) => state.inventory.some(other => other.name === item.name && other.slot === slot);
function cornerOf(state, item) {
  let slot = item.slot;
  for (let i = 1; i < item.width && (slot - FirstBagSlot) % Columns > 0 && has(state, item, slot - 1); i++) slot--;
  for (let i = 1; i < item.height && has(state, item, slot - Columns); i++) slot -= Columns;
  return slot;
}
const find = (state, name) => state.inventory.find(item => item.name === name) ?? state.inventory.find(item => item.name.startsWith(name));

function freePlace(state, { width, height }) {
  const used = new Set(state.inventory.map(item => item.slot - FirstBagSlot));
  for (let y = 0; y + height <= Rows; y++) {
    for (let x = 0; x + width <= Columns; x++) {
      const squares = Array.from({ length: width * height }, (_, i) => (y + Math.floor(i / width)) * Columns + x + (i % width));
      if (!squares.some(square => used.has(square))) return y * Columns + x + FirstBagSlot;
    }
  }
  return null;
}

async function click(grid, slot, offset = { x: 0, y: 0 }) {
  const place = await ask('slot-pixel', { grid, slot });
  if (place.error) throw new Error(`${grid} ${slot}: ${place.error}. Is the window open?`);
  await ask('click-ui', { x: place.x + offset.x, y: place.y + offset.y });
}
const isOpen = async name => (await ask('ui')).windows.includes(name);
async function confirm() {
  if (await isOpen('message_box')) { await ask('hotkey', { key: 'enter' }); await wait(1200); }
}
// Only with a window open: without one, Esc opens the menu, and the next click may leave the character.
async function closeAll() {
  for (let i = 0; i < 4 && (await ask('ui')).windows.length > 0; i++) { await ask('hotkey', { key: 'esc' }); await wait(500); }
}
async function openBag() {
  if (await isOpen('npc_shop')) await closeAll();
  if (!await isOpen('inventory')) { await ask('hotkey', { key: 'v' }); await wait(600); }
}

const commands = {
  async state() {
    const state = await ask('state');
    console.log(`${state.character}, level ${state.level}, money ${state.zen}, life ${state.hp}/${state.max_hp}, shield ${state.max_sd}`);
    for (const item of state.equipment) console.log(`  worn ${item.slot}: ${item.name} ${item.durability}/${item.max_durability}`);
    const names = new Map(state.inventory.map(item => [item.slot, item.name]));
    for (let y = 0; y < Rows; y++) {
      console.log(String(FirstBagSlot + y * Columns).padStart(3), Array.from({ length: Columns }, (_, x) => (names.get(FirstBagSlot + y * Columns + x) ?? '.').slice(0, 6)).join(' | '));
    }
  },
  async shop(number) {
    await closeAll();
    const see = async () => (await ask('state')).nearby.find(object => object.monster === +number);
    let merchant = await see();
    if (!merchant) return console.log(`Merchant ${number} is not in view, go to his map first.`);
    await ask('move', { x: merchant.position[0], y: merchant.position[1] + 2 });
    await wait(900);
    merchant = await see();
    await ask('click-ui', { x: merchant.pixel.x, y: merchant.pixel.y - 30 });
    await wait(1500);
    const { npc_shop: shop } = await ask('state');
    if (!shop) return console.log(`The shop of ${merchant.name} did not open. Somebody may stand in front of him.`);
    const seen = new Set();
    for (const item of shop.goods ?? shop.items) {
      const key = `${item.name} ${item.price}`;
      if (!seen.has(key)) console.log(`${item.slot} ${key} ${item.durability}/${item.max_durability}`);
      seen.add(key);
    }
  },
  async buy(...slots) {
    for (const slot of slots) {
      const before = await ask('state');
      await click('npc_shop', +slot);
      await wait(1200);
      await confirm();
      const after = await ask('state');
      const old = new Set(before.inventory.map(item => item.name + item.slot));
      const added = bagOf(after).filter(item => !old.has(item.name + item.slot));
      console.log(`${slot}: paid ${before.zen - after.zen}, got ${added.map(item => `${item.name} in ${item.slot}`).join(', ') || 'nothing, the bag may be full'}`);
    }
  },
  async sell(...names) {
    for (const name of names) {
      const before = await ask('state'), item = find(before, name);
      if (!item) { console.log(`${name} is not in the bag`); continue; }
      await click('inventory', item.slot);
      await wait(500);
      await click('npc_shop', 109); // The last rows of the shops here are empty.
      await wait(1200);
      await confirm();
      const after = await ask('state');
      console.log(`${item.name}: shown ${item.sell_price}, got ${after.zen - before.zen}`);
    }
  },
  async wear(...pairs) {
    await openBag();
    for (const [name, target] of pairs.map(pair => pair.split('='))) {
      let state = await ask('state');
      const old = state.equipment.find(item => item.slot === +target);
      if (!find(state, name)) { console.log(`${name} is not in the bag`); continue; }
      if (old) {
        const free = freePlace(state, old);
        if (free === null) { console.log(`no room in the bag for ${old.name} (${old.width}x${old.height})`); continue; }
        await click('equipment', +target);
        await wait(500);
        // The pointer holds an item by its middle, not by its first square.
        await click('inventory', free, { x: HalfSquare * (old.width - 1), y: HalfSquare * (old.height - 1) });
        await wait(900);
      }
      const answer = await ask('equip', { slot: find(await ask('state'), name).slot, target_slot: +target });
      await wait(900);
      state = await ask('state');
      const worn = state.equipment.find(item => item.slot === +target);
      console.log(`${name}: ${worn ? `wears ${worn.name}` : `NOT worn ${answer.error ?? ', look into the log of the server'}`}, life ${state.max_hp}, shield ${state.max_sd}`);
    }
  },
  async move(...pairs) {
    await openBag();
    for (const [name, target] of pairs.map(pair => pair.split('='))) {
      const item = find(await ask('state'), name);
      if (!item) { console.log(`${name} is not in the bag`); continue; }
      await click('inventory', item.slot);
      await wait(500);
      await click('inventory', +target, { x: HalfSquare * (item.width - 1), y: HalfSquare * (item.height - 1) });
      await wait(900);
      const slot = find(await ask('state'), name)?.slot;
      console.log(`${name}: ${slot === +target ? 'moved' : `NOT moved, it is in ${slot}`}`);
    }
  },
  async jewel(name, ...slots) {
    await openBag();
    for (const slot of slots) {
      let state = await ask('state');
      const item = find(state, name), jewel = state.inventory.find(other => other.slot === +slot);
      if (!item || !jewel) { console.log(`${item ? `slot ${slot}` : name} is not in the bag`); continue; }
      await click('inventory', +slot);
      await wait(500);
      await click('inventory', item.slot);
      await wait(1200);
      await click('inventory', +slot); // a refused jewel is still on the pointer
      await wait(500);
      state = await ask('state');
      console.log(`${jewel.name}: ${state.inventory.find(other => other.slot === item.slot)?.name}, ${state.inventory.some(other => other.slot === +slot) ? 'NOT used' : 'used'}`);
    }
  },
  async make(...items) {
    await closeAll();
    for (const item of items) {
      const before = new Set((await ask('state')).nearby.map(object => object.id));
      await ask('say', { text: `/item ${item}` });
      await wait(1200);
      const drops = (await ask('state')).nearby.filter(object => object.kind === 'item' && !before.has(object.id));
      if (drops.length === 0) console.log(`${item}: nothing was created`);
      for (const drop of drops) {
        const count = (await ask('state')).inventory.length;
        const answer = await ask('pickup', { item: drop.id });
        await wait(600);
        console.log(`${item}: ${drop.name} ${(await ask('state')).inventory.length > count ? 'is in the bag' : `was NOT picked up ${answer.error ?? ', the bag may be full'}`}`);
      }
    }
  },
};

const [command, ...values] = process.argv.slice(2);
if (!commands[command]) { console.log('Use state, shop, buy, sell, wear, move, jewel or make, see the first lines of this file.'); process.exit(2); }
commands[command](...values).catch(e => { console.log(e.message); process.exitCode = 1; }).finally(() => connection.end());
