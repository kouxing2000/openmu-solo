// Compares the values of the server with those which the client shows.   compare.js <root> <folder with server.jsonl>
// The calculation of the client is ComputeItemStats in MuMainSrc, with the numbers of Data/Items/Stats/ItemStats.json.
const fs = require('fs')
const [root, work] = process.argv.slice(2)
const data = root + '/MuMain/Data/'
const json = file => JSON.parse(fs.readFileSync(data + file, 'utf8').replace(/^\uFEFF/, ''))
const whole = Math.trunc

// Differences which are meant to be there.
const known = [
  [/^13\/5 .*classes/, 'the raven belongs to the Dark Lord, the client writes only its leadership requirement'],
  [/^excellent .* required level$/, 'the client asks for 20 levels more for excellent items, the server does not, which only matters for bots'],
  [/^normal .* from 380 required level$/, 'the client asks for level 380 for the gear with sockets, the server does not, so bots of all levels look different'],
  [/^Socket Options \(Water\) 1 |^Socket Bonus Options \(Armors\) 4 /, 'the defense of seeds counts fully, that of other items by half'],
]

const results = new Map()
const texts = new Set()
function check(topic, name, shown, real, equal) {
  const result = results.get(topic) ?? { count: 0, wrong: new Map() }
  results.set(topic, result)
  result.count++
  if (equal) return
  const line = `${name} ${topic}`
  const reason = known.find(([pattern]) => pattern.test(line))?.[1]
  if (reason) texts.add(reason)
  else if (!result.wrong.has(name)) result.wrong.set(name, `shown ${shown}, real ${real}`)
}

// ---------- items ----------
const stats = json('Items/Stats/ItemStats.json')
const tables = Object.fromEntries(stats.tables.map(t => [t.name, t]))
const profiles = Object.fromEntries(stats.profiles.map(p => [p.name, p]))
const tableValue = (name, level) => {
  const table = tables[name]
  if (!table) return 0
  return Array.isArray(table.values) ? table.values[level] ?? 0 : (table.values ?? 0) + (table.perLevel ?? 0) * level
}
const limit = value => Math.max(0, Math.min(65535, value))
const items = new Map()
for (const file of fs.readdirSync(data + 'Items').filter(f => /^Group\d\d/.test(f))) {
  for (const item of json('Items/' + file).items) items.set(`${+file.slice(5, 7)}/${item.number}`, item)
}

function part(item, stat, base, excellentBase, usesFixedBonus, level, kind) {
  if (!base) return 0
  const rule = { ...stats.default[stat], ...profiles[item.statProfile]?.[stat] }
  const dropLevel = item.level ?? 0
  const fixed = item.excellentBonus ?? 0
  let excellent = 0
  if (kind !== 'normal' && dropLevel > 0 && rule.excellent && rule.excellent !== 'none') {
    const { times = 0, add = 0, dropLevelDivisor } = rule.excellent
    excellent = usesFixedBonus && fixed ? fixed : whole(excellentBase * times / dropLevel) + add + (dropLevelDivisor ? whole(dropLevel / dropLevelDivisor) : 0)
  }
  const levelBonus = tableValue(rule.table, level)
  let ancient = 0
  if (kind === 'ancient' && rule.ancient && rule.ancient !== 'none') {
    const { times = 0, add = 0, dropLevelDivisor, afterLevelBonus } = rule.ancient
    const raised = dropLevel + stats.dropLevelBonus.ancient
    ancient = whole((base + excellent + (afterLevelBonus ? levelBonus : 0)) * times / raised) + add + (dropLevelDivisor ? whole(raised / dropLevelDivisor) : 0)
  }
  return limit(base + excellent + ancient + levelBonus)
}

function requirementsOf(item, level, kind) {
  const base = item.requirements ?? {}
  const byLevel = item.requirementsByLevel ?? {}
  const rules = { ...stats.default.requirements, ...profiles[item.statProfile]?.requirements }
  const result = {}
  const itemLevel = byLevel.level ? byLevel.level[level] : base.level ?? 0
  result.level = byLevel.level || !base.level ? itemLevel : itemLevel + (rules.levelPerItemLevel ?? 0) * level
  if (kind === 'excellent' && result.level > 0 && item.excellentRaisesLevel !== false) result.level += rules.excellentLevelAdd ?? 0
  const dropLevel = (item.level ?? 0) + (kind === 'normal' ? 0 : stats.dropLevelBonus[kind])
  for (const stat of ['strength', 'dexterity', 'energy', 'vitality', 'leadership']) {
    const value = base[stat] ?? 0
    const rule = rules[stat]
    if (byLevel[stat]) result[stat] = byLevel[stat][level]
    else if (!value || rule === 'base' || rule?.basis === 'base') result[stat] = value
    else if ((rule.levelRequirementBasis || rule.basis === 'levelRequirement') && itemLevel > 0) result[stat] = limit((rule.add ?? 0) + whole(value * itemLevel * (rule.percent ?? 0) / 100))
    else result[stat] = limit((rule.add ?? 0) + whole(value * (dropLevel + level * (rule.levelWeight ?? 0)) * (rule.percent ?? 0) / 100))
  }
  return result
}

const requirementNames = { level: 'Level', strength: 'Total Strength', dexterity: 'Total Agility', energy: 'Total Energy', vitality: 'Total Vitality', leadership: 'Total Leadership' }
// The numbers of the first, second and third class.
const classNumbers = { darkWizard: [0, 2, 3], darkKnight: [4, 6, 7], fairyElf: [8, 10, 11], magicGladiator: [12, null, 13], darkLord: [16, null, 17], summoner: [20, 22, 23], rageFighter: [24, null, 25] }

function compareItem(server) {
  const item = items.get(`${server.group}/${server.number}`)
  const { level, kind, values } = server
  if (!item) return
  const name = `${server.group}/${server.number} ${item.name['zh-CN']} +${level} ${kind}`
  const compare = (topic, shown, real, tolerance = 0.51) => {
    if (shown || real) check(topic, name.replace(/ \+\d+ \w+$/, ''), `${shown} (+${level} ${kind})`, +(real ?? 0).toFixed(3), Math.abs(shown - (real ?? 0)) < tolerance)
  }
  const isWing = values['Damage Receive Multiplier'] !== undefined && item.description?.some(l => l.text === '@damageAbsorb')
  if (server.group < 12 || isWing) {
    const damage = item.damageMin ?? 0
    compare('damage', part(item, 'damage', damage, damage, true, level, kind), values['Minimum Physical Base Damage By Weapon'])
    compare('damage', part(item, 'damage', item.damageMax ?? 0, damage, true, level, kind), values['Maximum Physical Base Damage By Weapon'])
    const power = item.magicPower ?? 0
    const perLevel = { ...stats.default.magicPower, ...profiles[item.statProfile]?.magicPower }.perLevelAfterHalving ?? 0
    // The client cuts the half off, the server doesn't.
    compare('magic power', power && whole(part(item, 'magicPower', power, power, true, level, kind) / 2) + perLevel * level, values['Staff Rise Percentage'] ?? values['Scepter Rise Percentage'] ?? values['Book Rise Percentage'], 1.01)
    compare('defense', part(item, 'defense', item.defense ?? 0, item.defense ?? 0, false, level, kind), values[server.group === 6 ? 'Shield Defense (item)' : 'Base Defense'])
    if (server.group === 6) compare('defense rate', Math.min(255, part(item, 'blockRate', item.blockRate ?? 0, item.blockRate ?? 0, false, level, kind)), values['Defense Rate (PvM)'])
    compare('attack speed', item.attackSpeed ?? 0, values['Attack Speed by Weapons'] ?? values['Attack Speed Any'])
  }
  if (isWing) {
    const percent = text => tableValue(item.description.find(l => l.text === text)?.values.percent.slice('table:'.length), level)
    compare('damage increase %', percent('@damageIncrease'), (values['Attack Damage Increase Multiplier'] - 1) * 100)
    compare('absorbed damage %', percent('@damageAbsorb'), (1 - values['Damage Receive Multiplier']) * 100)
  }

  // The client doesn't let the player wear an item which needs more, so what the server asks for in addition matters.
  const shown = requirementsOf(item, level, kind)
  for (const [stat, attribute] of Object.entries(requirementNames)) {
    const real = Math.max(0, ...Object.entries(server.requirements).filter(([n]) => n === attribute || n === attribute + ' Requirement Value' || n === 'Total ' + attribute).map(([, v]) => v))
    if (shown[stat] || real) check('requirements', name.replace(/ \+\d+ \w+$/, ''), `${stat} ${shown[stat]} (+${level} ${kind})`, real, real <= Math.max(1, shown[stat]))
  }

  // Bots have no client: for them, the server has to ask for the whole level. The level of a trained pet doesn't count.
  if (shown.level > 1 && !item.tags?.includes('darkLordPet')) {
    const real = server.requirements.Level ?? server.requirements['Total Level'] ?? 0
    check('required level', `${kind} ${name.replace(/ \+\d+ \w+$/, '')} from ${item.requirements?.level}`, `${shown.level} (+${level})`, real, real >= shown.level)
  }

  if (server.classes) {
    const allowed = Object.entries(item.classRequirements ?? {}).filter(([, step]) => step).flatMap(([c, step]) => classNumbers[c].slice(step - 1)).filter(n => n !== null).sort((a, b) => a - b)
    check('classes', name.replace(/ \+\d+ \w+$/, ''), allowed, server.classes, String(allowed) === String(server.classes))
  }
}

// ---------- options and sets ----------
const key = [0xFC, 0xCF, 0xAB]
const decode = bytes => Buffer.from(bytes).map((b, i) => b ^ key[i % 3])
const records = (file, size) => {
  const bytes = fs.readFileSync(data + 'Local/' + file)
  return Array.from({ length: Math.floor(bytes.length / size) }, (_, i) => decode(bytes.subarray(i * size, (i + 1) * size)))
}
const text = bytes => bytes.subarray(0, bytes.indexOf(0) < 0 ? bytes.length : bytes.indexOf(0)).toString('utf8')

// The client writes 5 for +5, for 5 % more or less, and for a fifth of something.
const near = (a, b) => Math.abs(a - b) < 1e-3
const matches = (shown, powerUp) => {
  if (!powerUp) return false
  if (powerUp.factor && near(1 / powerUp.factor, shown)) return true
  // A chance of 10 would be one of 1000 %.
  if (/chance|decrease rate/i.test(powerUp.attribute)) return near(powerUp.value, shown / 100)
  if (powerUp.attribute === 'Final Defense' || powerUp.attribute === 'Defense (PvP)') return near(powerUp.value, shown / 2)
  return [shown, -shown, shown / 100, 1 + shown / 100, 1 - shown / 100, 1 / shown].some(v => near(v, powerUp.value))
}
const valueOf = powerUp => powerUp ? `${powerUp.attribute} ${+powerUp.value?.toFixed(4)}` : 'nothing'

function compareOption(topic, name, option, shownAt) {
  if (option.levels.length === 0) return check(topic, name, shownAt(null), valueOf(option.powerUp), matches(shownAt(null), option.powerUp))
  for (const { level, powerUp } of option.levels) check(topic, name, `${shownAt(level)} (level ${level})`, valueOf(powerUp), matches(shownAt(level), powerUp))
}

function compareOptions(options) {
  const find = (test, number) => options.find(o => test(o) && o.number === number)
  for (const file of fs.readdirSync(data + 'Items/Options').filter(f => f !== 'OptionRules.json')) {
    for (const definition of json('Items/Options/' + file).definitions ?? []) {
      const id = definition.openMu?.id
      if (!id) continue
      for (const shown of definition.options) {
        const { values, levelType } = shown.percent ?? shown.add ?? shown.addFinal ?? {}
        // The level of the item starts with 0, the one of the option with 1.
        const first = levelType === 'itemLevel' ? 0 : 1
        const option = shown.number === undefined ? options.find(o => o.id === id) : find(o => o.id === id, shown.number)
        // What grows with the level of the character is compared by nobody: 0 here and there.
        if (values && option) compareOption('options', `${option.name} ${option.number}`, option, level => Array.isArray(values) ? values[(level ?? first) - first] : values)
      }
    }
  }

  // This file is encoded in one piece.
  const harmony = decode(fs.readFileSync(data + 'Local/Chs/JewelOfHarmonyOption_Chs.bmd'))
  ;['Harmony Physical Attack Options', 'Harmony Wizardry Attack Options', 'Harmony Defense Options'].forEach((name, type) => {
    for (const option of options.filter(o => o.name === name)) {
      const start = (type * 10 + option.number - 1) * 180
      compareOption('harmony', `${name} ${option.number}`, option, level => harmony.readInt32LE(start + 68 + level * 4))
    }
  })

  const seeds = records('Chs/SocketItem_Chs.bmd', 104)
  const seedValues = record => Array.from({ length: 5 }, (_, i) => record.readInt32LE(76 + i * 4))
  ;['Fire', 'Water', 'Ice', 'Wind', 'Lightning', 'Earth'].forEach((element, i) => {
    const shown = seeds.slice(0, 50).filter(r => text(r.subarray(8, 72)) && r.readInt32LE(4) === i + 1)
    for (const option of options.filter(o => o.name === `Socket Options (${element})`)) {
      compareOption('sockets', `${option.name} ${option.number}`, option, level => shown[option.number] ? seedValues(shown[option.number])[level - 1] : NaN)
    }
  })
  for (const option of options.filter(o => o.name.startsWith('Socket Bonus Options'))) compareOption('sockets', `${option.name} ${option.number}`, option, () => seedValues(seeds[50 + option.number])[0])
}

// The effects of the ancient sets and of the options of level 380 by their number in the client.
const setEffects = ['Total Strength', 'Total Agility', 'Total Energy', 'Total Vitality', 'Total Leadership', 'Minimum Physical', 'Maximum Physical', 'Wizardry', 'Damage', 'Attack Rate', 'Base Defense', 'Maximum Health', 'Maximum Mana', 'Maximum Ability', 'Ability Recovery', 'Critical Damage Chance', 'Critical Damage Bonus', 'Excellent Damage Chance', 'Excellent Damage Bonus', 'Skill Damage', 'Double Damage', 'Defense Ignore', 'Defense Increase Multiplier With Equipped Shield', 'Two', undefined, undefined, undefined, undefined, undefined, 'Ice', 'Poison', 'Lightning', 'Fire', 'Earth', 'Wind', 'Water']
const guardianEffects = [undefined, 'Attack Rate (PvP)', 'Final Damage Increase (PvP)', 'Defense Rate (PvP)', 'Defense (PvP)', 'Maximum Health', 'Maximum Shield', 'Shield Recovery Active Everywhere', 'Shield Recovery Multiplier']

function compareSets(sets) {
  const types = records('ItemSetType.bmd', 4).slice(0, -1)   // without the checksum
  const perGroup = Math.floor(types.length / 16)
  const shownSets = records('Chs/ItemSetOption_Chs.bmd', 110)
  // The bonus of a single part: the one of its set, else the one of the item's attackType. compareOptions has compared the values.
  // The client shows none for the inherited sets, because the server sends no level of a bonus for them.
  const bonuses = new Map(json('Items/Options/Ancient.json').definitions.map(d => [d.name, d.openMu?.id]))
  const bonusOf = (set, item) => bonuses.get('ancientBonusSet' + set) ?? (item.bonus ? bonuses.get(['', 'ancientBonusStrength', 'ancientBonusAgility', 'ancientBonusEnergy', 'ancientBonusVitality'][items.get(`${item.group}/${item.number}`)?.attackType ?? 0]) : null)
  for (const set of sets) {
    const ancient = set.items.filter(i => i.discriminator > 0)
    const ids = new Set(ancient.map(i => types[i.group * perGroup + i.number][i.discriminator - 1]))
    check('sets', `${set.name}: number of the set in the client`, [...ids], 'one', ids.size === 1)
    for (const item of ancient) {
      const shown = bonusOf([...ids][0], item)
      check('bonus of single parts', `${set.name} ${item.group}/${item.number}`, shown, item.bonus, (shown ?? null) === item.bonus)
    }
    const record = shownSets[[...ids][0]]
    if (!record) continue
    // Each effect with its value and the number of parts which it needs.
    const parts = types.filter(sets => sets[0] === [...ids][0] || sets[1] === [...ids][0]).length
    check('sets', `${set.name}: number of parts`, parts, ancient.length, parts === ancient.length)
    const shown = []
    for (let i = 0; i < 12; i++) shown.push([record[64 + i], record[76 + i], Math.min(whole(i / 2) + 2, parts)])
    for (let i = 0; i < 2; i++) shown.push([record[88 + i], record[90 + i], 2])
    for (let i = 0; i < 5; i++) shown.push([record[93 + i], record[98 + i], parts])
    const effects = shown.filter(([effect]) => effect !== 255)
    check('sets', `${set.name}: number of effects`, effects.length, set.options.length, effects.length === set.options.length)
    effects.forEach(([effect, value, needed], i) => {
      const powerUp = set.options[i]?.powerUp
      const really = Math.min(set.options[i]?.number + 1, ancient.length)
      check('parts for the effects of sets', `${set.name} effect ${i + 1}`, needed, really, needed === really)
      const isSame = powerUp?.attribute.toLowerCase().includes((setEffects[effect] ?? '?').toLowerCase())
      check('sets', `${set.name} (${text(record.subarray(0, 64))}) effect ${i + 1}`, `${setEffects[effect]} ${value}`, valueOf(powerUp), isSame && matches(value, powerUp))
    })
  }
}

// This file is encoded in one piece, too.
const guardian = decode(fs.readFileSync(data + 'Local/ItemAddOption.bmd'))
function compareGuardian(server) {
  if (!server.guardian?.length) return
  const start = (server.group * 512 + server.number) * 16
  const record = guardian.subarray(start, start + 16)
  for (const [effect, value] of [[record[0], record.readUInt16LE(2)], [record[4], record.readUInt16LE(6)]]) {
    const powerUp = server.guardian.find(p => p.attribute === guardianEffects[effect])
    // The recovery of SD outside of the safezone is only on or off.
    check('options of level 380', `${server.group}/${server.number}`, `${guardianEffects[effect]} ${value}`, valueOf(powerUp), effect === 7 ? !!powerUp : matches(value, powerUp))
  }
}

// ---------- potions, scrolls, seals, pets and rings ----------
const buffs = new Map(json('Buffs/Buffs.json').buffs.map(b => [b.number, b]))
const sameStat = (a, b) => a === b || (a === 'defenseBase' && b === 'defenseFinal')

// The numbers under the icon of an effect.
function compareEffect(server) {
  const buff = buffs.get(server.number)
  if (!buff) return
  const name = `effect ${server.number} ${server.name}`
  if (buff.duration?.values && !buff.duration.per && server.seconds) check('effects', name, buff.duration.values + ' s', server.seconds + ' s', buff.duration.values === server.seconds)
  for (const { attribute, add, multipliedBy, valueOf: otherValue } of buff.powerUps ?? []) {
    // What grows with the energy of the caster isn't a number which can be compared.
    if (!add || add.per || multipliedBy || otherValue || typeof add.values !== 'number') continue
    const powerUp = server.powerUps.find(p => sameStat(attribute, p.stat))
    check('effects', `${name}: ${attribute}`, add.values, valueOf(powerUp), !!powerUp && (matches(add.values, powerUp) || near(powerUp.value, add.values) || near(1 + powerUp.value, add.values / 100)))
  }
}

// What a line in Chinese is about, and the attributes which do that.
const topics = [
  [/^伤害吸收|吸收.*伤害/, /^damageReceive/], [/^最大生命值|^生命值提升/, /^maximumHealth$/], [/^最大魔法值|^魔法值提升/, /^maximumMana$/], [/^最大SD/, /^maximumShield/],
  [/^(攻击力|魔法攻击力|伤害提高)/, /attackDamageIncrease|dmg|^baseDamage|^finalDamage/i], [/^(幸运|卓越)一击攻击力/, /DamageBonus$/], [/^防御力/, /^defense/], [/^攻击速度/, /^attackSpeed/],
  [/^(获得的金|杀死怪物时获得的金)/, /^moneyAmountRate$/], [/^经验值/, /experienceRate$/i], [/^物品掉落率/, /ItemDropRate$/], [/^生命值自动恢复/, /^healthRecovery/], [/^魔法值自动恢复/, /^manaRecovery/],
  [/^卓越一击率/, /^excellentDamageChance$/], [/^幸运一击率/, /^criticalDamageChance$/], [/^伤害减少/, /^armorDamageDecrease$/], [/^AG恢复/, /^abilityRecovery/],
  [/^力量提升/, /^totalStrength$/], [/^敏捷提升/, /^totalAgility$/], [/^体力提升/, /^totalVitality$/], [/^智力提升/, /^totalEnergy$/], [/^统率提升/, /^totalLeadership$/],
]
const tooltips = json('Items/Tooltips/Tooltip.json').texts

function compareHelper(server) {
  const item = items.get(`${server.group}/${server.number}`)
  const start = (server.group * 512 + server.number) * 16
  const optionValues = [guardian.readUInt16LE(start + 2), guardian.readUInt16LE(start + 6)]
  for (const line of item?.description ?? []) {
    // The line of another level belongs to another item, e.g. to the Potion of Soul.
    if (line.levels && line.levels[0] > 0) continue
    const words = (typeof line.text === 'string' ? tooltips[line.text.slice(1)] : line.text)?.['zh-CN']?.replace(/\{addOptionValue([12])\}/g, (_, i) => optionValues[i - 1])
    // Only together with another item: that bonus is an option of the item.
    if (words?.includes('一起装备时')) break
    const [, number, percent] = /(\d+) ?(%?)/.exec(words ?? '') ?? []
    if (!number || line.values) continue
    const name = `${server.group}/${server.number} ${item.name['zh-CN']}`
    if (words.startsWith('持续时间')) check('texts', name, words, server.seconds + ' s', server.seconds === +number)
    const topic = topics.find(([pattern]) => pattern.test(words))
    if (!topic) continue
    const found = server.powerUps.filter(p => p.stat && (topic[1].test(p.stat) || (/^攻击力/.test(words) && p.stat === 'gateAndStatueDamageBonus')))
    // "To 150 %" is half of it more.
    const base = words.includes('提升到') ? 100 : 0
    const real = powerUp => !percent ? (powerUp.stat.startsWith('defense') ? powerUp.value * 2 : powerUp.value) : (powerUp.multiplies ? Math.abs(powerUp.value - 1) : powerUp.value) * 100 + base
    check('texts', `${name}: ${words}`, number + percent, found.map(valueOf).join(', ') || 'nothing', found.length > 0 && found.every(p => p.value === 0 || Math.abs(real(p) - number) < 0.01))
  }
}

const lines = fs.readFileSync(work + '/server.jsonl', 'utf8').trim().split('\n').map(l => JSON.parse(l))
for (const line of lines.filter(l => l.type === 'item')) {
  compareItem(line)
  compareGuardian(line)
}
for (const line of lines.filter(l => l.type === 'effect')) compareEffect(line)
// The icon has to say which item was used. ZhClient.cs gives it the name.
for (const buff of buffs.values()) {
  const item = buff.item && items.get(`${buff.item.group}/${buff.item.number}`)
  if (item) check('names of icons', `effect ${buff.number}`, buff.displayName?.['zh-CN'], item.name['zh-CN'], buff.displayName?.['zh-CN'] === item.name['zh-CN'])
}
for (const line of lines.filter(l => l.type === 'helper')) compareHelper(line)
compareOptions(lines.filter(l => l.type === 'option'))
compareSets(lines.filter(l => l.type === 'set'))

let failed = false
for (const [topic, { count, wrong }] of results) {
  console.log(`${wrong.size ? 'NOT OK' : 'ok    '}  ${topic}: ${wrong.size} of ${count} differ`.replace(/(\d+) of (\d+) differ/, (_, w, c) => `${w} ${w === '1' ? 'thing differs' : 'things differ'}, ${c} values`))
  for (const [name, line] of [...wrong].slice(0, 15)) console.log(`          ${name}: ${line}`)
  failed ||= wrong.size > 0
}
for (const reason of texts) console.log('known   ' + reason)
process.exit(failed ? 1 : 0)
