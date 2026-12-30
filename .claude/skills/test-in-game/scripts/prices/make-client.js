// Builds a small program from the price functions of the client's own source, unchanged.
// node make-client.js <repository> <output folder>
const fs=require('fs'),[root,P]=process.argv.slice(2),S=root+'/MuMainSrc/src/source/';
const cut=(file,start)=>{const t=fs.readFileSync(S+file,'utf8').replace(/\r/g,'').replace(/^﻿/,'');const a=t.indexOf(start);if(a<0)throw new Error('not found in '+file+': '+start);const b=t.indexOf('\n}\n',a);return t.slice(a,b+3)};
const value=cut('Engine/Object/ZzzInfomation.cpp','int64_t ItemValue(const ITEM* ip, int goldType)');
const divisor=fs.readFileSync(S+'Engine/Object/ZzzInfomation.h','utf8').replace(/\r/g,'').match(/^.*int \w+WingPriceDivisor = .*$/gm).join('\n');
const maxd=cut('Engine/Object/ZzzInventory.cpp','WORD CalcMaxDurability(const ITEM* ip');
const repair=cut('Engine/Object/ZzzInventory.cpp','int64_t CalcRepairCost(');
const gem=cut('GameLogic/Items/CComGem.cpp','namespace\n{\n    // The price of a single jewel');
const gemValue=cut('GameLogic/Items/CComGem.cpp','int COMGEM::CalcItemValue(').replace('COMGEM::CalcItemValue','CalcItemValue');
const src=`#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>
#include "Core/Globals/_enum.h"
struct ITEM { short Type; int Level; BYTE Durability; BYTE AncientDiscriminator; BYTE SpecialNum; WORD Special[16]; WORD SpecialValue[16]; BYTE SocketCount; int exc; };
struct ITEM_ATTRIBUTE { bool TwoHand; WORD Level; BYTE Durability, MagicDur, Value; int iZen; };
static ITEM_ATTRIBUTE ItemAttribute[MAX_ITEM];
static std::map<int, std::set<std::string>> tags;
static bool HasTag(int type, const char* tag) { auto it = tags.find(type); return it != tags.end() && it->second.count(tag); }
struct PET_INFO { DWORD m_dwPetType; WORD m_wLevel; };
static PET_INFO pet;
${divisor}
int64_t ItemValue(const ITEM* ip, int goldType = 1);
namespace GameLogic::Items {
bool IsComplexPotion(const ITEM* i) { return HasTag(i->Type, "complexPotion"); }
bool IsAmmunition(const ITEM* i) { return HasTag(i->Type, "ammunition"); }
bool IsGambleItem(const ITEM* i) { return HasTag(i->Type, "gambleItem"); }
bool IsBloodCastleTicketPart(const ITEM* i) { return HasTag(i->Type, "bloodCastleTicketPart"); }
bool IsSecondClassQuestItem(const ITEM* i) { return HasTag(i->Type, "secondClassQuestItem"); }
bool IsThirdClassQuestItem(const ITEM* i) { return HasTag(i->Type, "thirdClassQuestItem"); }
bool IsLuckyItemType(int t) { return HasTag(t, "luckyItem"); }
bool IsDivineArchangelWeapon(const ITEM* i) { return HasTag(i->Type, "divineArchangelWeapon"); }
bool IsDarkLordPetType(int t) { return t == ITEM_HELPER + 4 || t == ITEM_HELPER + 5; }
bool IsDarkLordPet(const ITEM* i) { return IsDarkLordPetType(i->Type); }
bool HasExcellentOptions(const ITEM& i) { return i.exc > 0; }
}
namespace giPetManager {
PET_INFO* GetPetInfo(const ITEM* i) { pet.m_dwPetType = 1; pet.m_wLevel = 1; return &pet; }
std::uint32_t GetPetItemValue(PET_INFO*) { return 0; }
}
#ifndef PET_TYPE_NONE
#define PET_TYPE_NONE 0
#endif
namespace COMGEM {
char CheckOneItem(const ITEM* p) { switch (p->Type - ITEM_WING) { case 30: return eBLESS_C; case 31: return eSOUL_C; case 136: return eLIFE_C; case 137: return eCREATE_C; case 138: return ePROTECT_C; case 139: return eGEMSTONE_C; case 140: return eHARMONY_C; case 141: return eCHAOS_C; case 142: return eLOW_C; case 143: return eUPPER_C; } return NOGEM; }
bool isCompiledGem(const ITEM* p) { return CheckOneItem(p) != NOGEM; }
${gem}
${gemValue}
}
${maxd}
${value}
${repair}
int main() {
  std::string line; ITEM_ATTRIBUTE* a;
  while (std::getline(std::cin, line)) {
    std::istringstream in(line); std::string kind; in >> kind;
    if (kind == "a") { int t, two, lvl, dur, mag, val, zen; in >> t >> two >> lvl >> dur >> mag >> val >> zen; a = &ItemAttribute[t]; *a = { two != 0, (WORD)lvl, (BYTE)dur, (BYTE)mag, (BYTE)val, zen }; std::string tag; while (in >> tag) tags[t].insert(tag); continue; }
    ITEM i{}; int t, d, anc, n, sock, stack; in >> t >> i.Level >> d >> anc >> i.exc >> sock >> stack >> n; i.Type = (short)t; i.Durability = (BYTE)d; i.AncientDiscriminator = (BYTE)anc; i.SocketCount = (BYTE)sock; i.SpecialNum = (BYTE)n;
    for (int k = 0; k < n; k++) { int s, v; in >> s >> v; i.Special[k] = (WORD)s; i.SpecialValue[k] = (WORD)v; }
    a = &ItemAttribute[t]; const int max = CalcMaxDurability(&i, a, i.Level);
    printf("%lld %d", (long long)ItemValue(&i, 0), max);
    if (stack || max <= 1) { printf(" %lld\\n", (long long)ItemValue(&i, 1)); continue; }
    const int steps[3] = { d, d / 2, 0 };
    for (int k = 0; k < 3; k++) { i.Durability = (BYTE)steps[k]; printf(" %lld", (long long)ItemValue(&i, 1)); }
    for (int k = 1; k < 3; k++) { i.Durability = (BYTE)steps[k]; const int64_t v = ItemValue(&i, 2); printf(" %lld %lld", (long long)CalcRepairCost(v, steps[k], max, i.Type, false), (long long)CalcRepairCost(v, steps[k], max, i.Type, true)); }
    printf("\\n");
  }
}
`;
fs.writeFileSync(P+'/client.cpp',src);
