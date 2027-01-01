// Fills the simplified Chinese texts of the game client from the official Chinese S6 client and from the lists in
// this folder. Run it with:  dotnet run ZhClient.cs -- <command> <arguments>
//   dump   <official Local folder> <output folder>   writes the official names as tab separated lists
//   todo   <Data folder> <output file>               lists the texts of the JSON files without Chinese
//   fill   <Data folder> <official lists> [write] [again]   adds the Chinese texts to the JSON files; without "write" it
//          only counts; "again" also replaces the names which an earlier run took from names.tsv
//   legacy <Eng folder> <official Local folder> <lists folder> [target folder]   writes the .bmd files with Chinese texts;
//          "-" instead of the official folder takes the names and the help from names.tsv and help.tsv
#:property PublishAot=false
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

Encoding.RegisterProvider(CodePagesEncodingProvider.Instance);
Console.OutputEncoding = Encoding.UTF8;
var gbk = Encoding.GetEncoding(936);
byte[] key = [0xFC, 0xCF, 0xAB];
switch (args.FirstOrDefault())
{
    case "dump": Dump(args[1], args[2]); break;
    case "todo": Todo(args[1], args[2]); break;
    case "fill": Fill(args[1], args[2], args.Contains("write"), args.Contains("again")); break;
    case "legacy": Legacy(args[1], args[2], args[3], args.Length > 4 ? args[4] : null); break;
    default: Console.WriteLine("commands: dump, todo, fill, legacy"); return 1;
}

return 0;

byte[] Decode(byte[] data, int start, int length)
{
    var result = new byte[length];
    for (var i = 0; i < length; i++) result[i] = (byte)(data[start + i] ^ key[i % 3]);
    return result;
}

string Text(byte[] record, int start, int length)
{
    var end = Array.IndexOf(record, (byte)0, start, length);
    return Simplified(gbk.GetString(record, start, (end < 0 ? start + length : end) - start).Trim());
}

void Dump(string local, string output)
{
    Directory.CreateDirectory(output);
    void Write(string name, IEnumerable<string> lines) { var list = lines.ToList(); File.WriteAllLines(Path.Combine(output, name), list); Console.WriteLine($"{name}: {list.Count}"); }
    IEnumerable<byte[]> Records(string file, int size, int start = 0)
    {
        var data = File.ReadAllBytes(Path.Combine(local, file));
        for (var at = start; at + size <= data.Length; at += size) yield return Decode(data, at, size);
    }

    Write("items.tsv", Records("item.bmd", 84).Select((r, i) => (i, name: Text(r, 0, 30))).Where(x => x.name != "").Select(x => $"{x.i / 512},{x.i % 512}\t{x.name}"));
    Write("warps.tsv", Records("movereq.bmd", 84, 4).Select(r => (id: BitConverter.ToInt32(r, 0), name: Text(r, 4, 32), command: Text(r, 36, 32))).Where(x => x.id != 0).Select(x => $"{x.id}\t{x.name}\t{x.command}"));
    Write("skills.tsv", Records("Skill.bmd", 88).Select((r, i) => (i, name: Text(r, 0, 32))).Where(x => x.name != "").Select(x => $"{x.i}\t{x.name}"));
    Write("monsters.tsv", File.ReadAllText(Path.Combine(local, "NpcName(Chs).txt"), gbk).Split('\n').Select(l => Regex.Match(l, "^\\s*(\\d+)\\s+\\d+\\s+\"([^\"]*)\"")).Where(m => m.Success).Select(m => $"{m.Groups[1].Value}\t{Simplified(m.Groups[2].Value.Trim())}").Distinct());
    var text = File.ReadAllBytes(Path.Combine(local, "Text.bmd"));
    var lines = new List<string>();
    for (var at = 6; at + 8 <= text.Length;)
    {
        var id = BitConverter.ToInt32(text, at); var length = BitConverter.ToInt32(text, at + 4); at += 8;
        if (length < 0 || at + length > text.Length) { Console.WriteLine($"text.bmd: stopped at {at}"); break; }
        lines.Add($"{id}\t{gbk.GetString(Decode(text, at, length)).TrimEnd('\0').Replace("\n", "\\n")}"); at += length;
    }
    Write("texts.tsv", lines);
}

// Every object with an "en" text is a text by language.
IEnumerable<(string Path, JsonObject Texts)> TextMaps(JsonNode? node, string path)
{
    if (node is JsonObject o)
    {
        if (o["en"] is JsonValue v && v.GetValueKind() == JsonValueKind.String) { yield return (path, o); yield break; }
        var id = o["number"]?.ToJsonString() ?? o["index"]?.ToJsonString() ?? (o["numbers"] is JsonArray { Count: > 0 } n ? (n[0] is JsonObject first ? first["number"] : n[0])?.ToJsonString() : null);
        foreach (var (name, child) in o) foreach (var hit in TextMaps(child, $"{path}{(id is null ? "" : "#" + id)}/{name}")) yield return hit;
    }
    else if (node is JsonArray a) foreach (var child in a) foreach (var hit in TextMaps(child, path)) yield return hit;
}

void Todo(string data, string output)
{
    var lines = new List<string>();
    foreach (var file in new[] { "Items", "Monsters", "Buffs", "Maps", "Local" }.SelectMany(d => Directory.GetFiles(Path.Combine(data, d), "*.json", SearchOption.AllDirectories)).Order())
    {
        JsonNode? root;
        try { root = JsonNode.Parse(File.ReadAllText(file), null, new JsonDocumentOptions { CommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true }); }
        catch (JsonException e) { Console.WriteLine($"{file}: {e.Message}"); continue; }
        foreach (var (path, texts) in TextMaps(root, ""))
            if (texts["zh-CN"] is null) lines.Add($"{Path.GetRelativePath(data, file).Replace('\\', '/')}\t{path}\t{texts["en"]!.GetValue<string>().Replace("\n", "\\n")}\t{texts["zh-TW"]?.GetValue<string>().Replace("\n", "\\n")}");
    }
    File.WriteAllLines(output, lines);
    Console.WriteLine($"without Chinese: {lines.Count}, different texts: {lines.Select(l => l.Split('\t')[2]).Distinct().Count()}");
}

Dictionary<string, string> List(string file) => File.Exists(file)
    ? File.ReadAllLines(file).Where(l => l.Contains('\t')).Select(l => l.Split('\t')).GroupBy(p => p[0]).ToDictionary(g => g.Key, g => g.First()[1].Replace("\\n", "\n"))
    : [];

// names.tsv and help.tsv: where a text belongs, our text, the English text.
Dictionary<string, (string Chinese, string English)> Written(params string[] files) => files.SelectMany(File.ReadAllLines).Select(l => l.Split('\t')).Where(p => p.Length == 3).ToDictionary(p => p[0], p => (p[1], p[2]));

void SaveJson(string file, JsonNode root) => File.WriteAllText(file, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true, NewLine = "\n", Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping }) + "\n", new UTF8Encoding(false));

// The order: a fix of this folder, the official name of the number, our name of the number, the translation of the English text.
void Fill(string data, string official, bool write, bool again)
{
    var here = Path.GetDirectoryName((string)AppContext.GetData("EntryPointFilePath")!)!;
    var fixes = List(Path.Combine(here, "names-by-number.tsv"));
    var ours = Written(Path.Combine(here, "names.tsv"));
    var texts = List(Path.Combine(here, "texts-by-english.tsv"));
    var items = List(Path.Combine(official, "items.tsv")); var monsters = List(Path.Combine(official, "monsters.tsv")); var warps = List(Path.Combine(official, "warps.tsv"));
    var missing = new List<string>(); var review = new List<string>(); var added = 0; var itemNames = new Dictionary<string, string>();
    foreach (var file in new[] { "Items", "Monsters", "Buffs", "Maps", "Local" }.SelectMany(d => Directory.GetFiles(Path.Combine(data, d), "*.json", SearchOption.AllDirectories)).Order())
    {
        var source = File.ReadAllText(file);
        var root = JsonNode.Parse(source, null, new JsonDocumentOptions { CommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true });
        var group = Regex.Match(Path.GetFileName(file), @"^Group(\d+)_"); var changed = 0;
        foreach (var (path, map) in TextMaps(root, "").ToList())
        {
            var english = map["en"]!.GetValue<string>();
            if (english.Length == 0) continue;
            string? number = null, chinese = null;
            Dictionary<string, string>? names = null;
            if (group.Success && Regex.Match(path, "^/items#(\\d+)/name$") is { Success: true } i) { number = $"item {int.Parse(group.Groups[1].Value)},{i.Groups[1].Value}"; names = items; }
            else if (Regex.Match(path, "^/monsters#(\\d+)/name$") is { Success: true } m) { number = $"monster {m.Groups[1].Value}"; names = monsters; }
            else if (Regex.Match(path, "^/warps#(\\d+)/name$") is { Success: true } w) { number = $"warp {w.Groups[1].Value}"; names = warps; }
            var known = map["zh-CN"] is not null;
            if (known && (number is null || !(fixes.ContainsKey(number) || (again && ours.TryGetValue(number, out var own) && own.English == english)))) continue;
            if (number is not null && !fixes.TryGetValue(number, out chinese)) { names!.TryGetValue(number.Split(' ')[1], out chinese); if (chinese is not null && !Regex.IsMatch(chinese, @"\p{IsCJKUnifiedIdeographs}")) { Console.WriteLine($"official name without Chinese: {number} {english} = {chinese}"); chinese = null; } }
            if (chinese is null && number is not null && ours.TryGetValue(number, out var our)) chinese = our.Chinese;
            if (chinese is null) texts.TryGetValue(english.Replace("\n", "\\n"), out chinese);
            if (chinese is null && !Regex.IsMatch(Regex.Replace(english, @"\{[^}]*\}|%[a-z]|\bx\b", ""), "[A-Za-z]")) chinese = english; // only values
            if (chinese is null) { missing.Add($"{number ?? path}\t{english.Replace("\n", "\\n")}\t{map["zh-TW"]?.GetValue<string>().Replace("\n", "\\n")}"); continue; }
            string[] Values(string s) => Regex.Matches(s, @"\{[^}]*\}|%[a-z]").Select(x => x.Value).Order().ToArray();
            if (!Values(english).SequenceEqual(Values(chinese))) { Console.WriteLine($"different values: {english} = {chinese}"); continue; }
            if (number is not null) review.Add($"{number}\t{english}\t{chinese}");
            map["zh-CN"] = chinese; changed++;
        }
        added += changed;
        if (write && changed > 0) SaveJson(file, root!);
        // The files with the models have the same names, but no texts.
        if (group.Success && root!["items"] is JsonArray entries) foreach (var item in entries) if (item!["name"]?["zh-CN"]?.GetValue<string>() is { } name) itemNames[$"{int.Parse(group.Groups[1].Value)},{item["number"]}"] = name;
    }

    // The client brings other Chinese names for the icons of effects. They get the name of the item which the player used.
    var effectFile = Path.Combine(data, "Buffs", "Buffs.json"); var effects = JsonNode.Parse(File.ReadAllText(effectFile))!; var renamed = 0;
    foreach (var effect in effects["buffs"]!.AsArray())
    {
        if (effect!["item"] is not { } item || effect["displayName"] is not JsonObject name || itemNames.GetValueOrDefault($"{item["group"]},{item["number"]}") is not { } chinese) continue;
        if (name["zh-CN"]?.GetValue<string>() == chinese) continue;
        name["zh-CN"] = chinese; renamed++;
    }

    if (write && renamed > 0) SaveJson(effectFile, effects);
    File.WriteAllLines(Path.Combine(official, "missing.tsv"), missing); File.WriteAllLines(Path.Combine(official, "review.tsv"), review);
    Console.WriteLine($"added: {added}, without Chinese: {missing.Count}, effects renamed: {renamed}, written: {write}");
}

// The .bmd files of the client: our own file stays the base, only the texts are replaced (as UTF-8), so that values and
// checksums stay right. The order of the sources is: legacy.tsv in this folder ("skill 5<TAB>text"), the official file,
// names.tsv and help.tsv. Without the official files these two come first, because legacy.tsv follows the official names.
void Legacy(string eng, string official, string lists, string? target)
{
    var own = File.Exists("legacy.tsv") ? File.ReadAllLines("legacy.tsv").Select(l => l.Split('\t')).Where(p => p.Length == 2).ToDictionary(p => p[0], p => p[1]) : new();
    var written = Written("names.tsv", "help.tsv");
    var hasOfficial = official != "-";
    var texts = new Dictionary<string, string>(); foreach (var line in File.ReadAllLines("texts-by-english.tsv")) { var parts = line.Split('\t'); if (parts.Length == 2) texts[parts[0]] = parts[1]; }
    var missing = new List<string>(); var review = new List<string>(); var counts = new SortedDictionary<string, int>();
    string Escaped(string s) => s.Replace("\r", "").Replace("\n", "\\n").Replace("\t", " ");
    string Utf8(byte[] record, int start, int length) { var end = Array.IndexOf(record, (byte)0, start, length); return Encoding.UTF8.GetString(record, start, (end < 0 ? start + length : end) - start); }
    string? Choose(string id, string english, string? chinese, int room)
    {
        if (english.Trim().Length == 0) return null;
        var fix = own.GetValueOrDefault(id)?.Replace("\\n", "\n");
        var ours = written.TryGetValue(id, out var w) && w.English == Escaped(english).Trim() ? w.Chinese : null;
        var mine = hasOfficial ? fix ?? (chinese is null ? ours : null) : ours ?? fix; // these texts are checked already
        if (mine == "") return mine;
        chinese = mine ?? chinese;
        if (!Regex.IsMatch(english, "[A-Za-z]")) chinese ??= english;
        if (chinese is null && texts.TryGetValue(english, out var common)) chinese = common;
        if (chinese is null || (Regex.IsMatch(english, "[A-Za-z]") && chinese != english && !Regex.IsMatch(chinese, @"\p{IsCJKUnifiedIdeographs}") && mine is null)) { missing.Add($"{id}\t{Escaped(english)}\t{Escaped(chinese ?? "")}"); return null; }
        if (Encoding.UTF8.GetByteCount(chinese) >= room) { missing.Add($"{id}\t{Escaped(english)}\t{Escaped(chinese)}\ttoo long: {Encoding.UTF8.GetByteCount(chinese)} of {room - 1}"); return null; }
        string[] Values(string s) => Regex.Matches(s, "%[-+.0-9]*[a-zA-Z%]").Select(m => m.Value).ToArray();
        if (mine is null && !Values(english).SequenceEqual(Values(chinese))) { missing.Add($"{id}\t{Escaped(english)}\t{Escaped(chinese)}\tdifferent values"); return null; }
        review.Add($"{id}\t{Escaped(english)}\t{Escaped(chinese)}"); var kind = id.Split(' ')[0]; counts[kind] = counts.GetValueOrDefault(kind) + 1;
        return chinese;
    }

    uint Checksum(byte[] data, int size, uint key)
    {
        var result = key << 9;
        for (var at = 0; at <= size - 4; at += 4)
        {
            var value = BitConverter.ToUInt32(data, at);
            if ((at / 4 + key) % 2 == 0) result ^= value; else result += value;
            if (at % 16 == 0) result ^= (key + result) >> (at / 4 % 8 + 1);
        }

        return result;
    }

    void Save(string name, byte[] data) { if (target is null) return; var path = Path.Combine(target, name); Directory.CreateDirectory(Path.GetDirectoryName(path)!); File.WriteAllBytes(path, data); }
    byte[] Fields(string kind, string file, string? theirs, string output, int size, int count, (int Start, int Length)[] fields, uint? sum = null, int start = 0, int theirSize = 0, int[]? theirLengths = null, int tail = 0)
    {
        var data = File.ReadAllBytes(Path.Combine(eng, file)); var other = theirs is null || !hasOfficial ? null : File.ReadAllBytes(Path.Combine(official, theirs)); var end = start + size * count + tail;
        if (sum is { } k && Checksum(data, end, k) != BitConverter.ToUInt32(data, end)) throw new InvalidOperationException($"{file}: the checksum of the original file is different");
        for (var i = 0; i < count; i++)
        {
            var record = Decode(data, start + i * size, size); byte[]? theirRecord = null; var width = theirSize == 0 ? size : theirSize;
            if (other is not null && start + (i + 1) * width <= other.Length) theirRecord = Decode(other, start + i * width, width);
            if (kind == "master" && theirRecord is not null) // the official file has another order
            {
                var all = Enumerable.Range(0, count).Select(n => Decode(other!, start + n * width, width)).ToList();
                theirRecord = all.FirstOrDefault(r => r.AsSpan(0, 6).SequenceEqual(record.AsSpan(0, 6))) ?? all.FirstOrDefault(r => r.AsSpan(0, 4).SequenceEqual(record.AsSpan(0, 4)));
            }

            for (var f = 0; f < fields.Length; f++)
            {
                var (at, length) = fields[f]; var id = $"{kind} {i}" + (fields.Length > 1 ? $",{f + 1}" : "");
                var chinese = theirRecord is null ? null : Text(theirRecord, at, theirLengths?[f] ?? length); if (chinese == "") chinese = null;
                if (kind == "master" && f > 0 && chinese is null && theirRecord is not null) { Array.Clear(record, at, length); continue; } // long English texts run over into the next field
                if (Choose(id, Utf8(record, at, length), chinese, length) is not { } text) continue;
                var bytes = Encoding.UTF8.GetBytes(text); Array.Clear(record, at, length); bytes.CopyTo(record, at);
            }

            for (var b = 0; b < size; b++) data[start + i * size + b] = (byte)(record[b] ^ key[b % 3]);
        }

        if (sum is { } s) BitConverter.GetBytes(Checksum(data, end, s)).CopyTo(data, end);
        Save(output, data); return data;
    }

    Fields("skill", "skill_eng.bmd", "Skill.bmd", "Skill_Chs.bmd", 108, 650, [(0, 50)], 0x5A18, theirSize: 88, theirLengths: [32]);
    Fields("quest", "Quest_eng.bmd", "Quest.bmd", "Quest_Chs.bmd", 744, 200, [(6, 32)]);
    Fields("socket", "socketitem_eng.bmd", "socketitem.bmd", "SocketItem_Chs.bmd", 104, 150, [(8, 64)]);
    Fields("set", "itemsetoption_eng.bmd", "itemsetoption.bmd", "ItemSetOption_Chs.bmd", 110, 64, [(0, 64)], 0xA2F1);
    Fields("harmony", "JewelOfHarmonyOption_eng.bmd", "JewelOfHarmonyOption.bmd", "JewelOfHarmonyOption_Chs.bmd", 180, 30, [(4, 60)]);
    Fields("master", "MasterSkillTooltip_eng.bmd", "MasterSkillTooltip.bmd", "MasterSkillTooltip_Chs.bmd", 616, 512, [(6, 64), (70, 256), (326, 32), (358, 64), (422, 64), (486, 64), (550, 64)], 0x2BC1);
    foreach (var file in Directory.GetFiles(Path.Combine(eng, "Minimap"), "*_eng.bmd")) { var name = Path.GetFileName(file); Fields("minimap" + Regex.Match(name, @"\d+"), "Minimap/" + name, null, "Minimap/" + name.Replace("_eng", "_Chs"), 116, 100, [(16, 100)], 0x2BC1, tail: 45); }

    // The running help texts are one block: 5 level ranges with 32 texts of 256 bytes.
    var slide = File.ReadAllBytes(Path.Combine(eng, "slide_eng.bmd")); slide = Decode(slide, 0, slide.Length); var slides = hasOfficial ? File.ReadAllBytes(Path.Combine(official, "slide.bmd")) : new byte[slide.Length]; if (hasOfficial) slides = Decode(slides, 0, slides.Length);
    for (var level = 0; level < 5; level++)
    {
        var ours = BitConverter.ToInt32(slide, 8 + level * 8200 + 4); var theirs = BitConverter.ToInt32(slides, 8 + level * 8200 + 4); Console.WriteLine($"help texts level {level}: ours {ours}, official {theirs}");
        for (var i = 0; i < ours; i++)
        {
            var at = 16 + level * 8200 + i * 256; if (Choose($"slide {level},{i}", Utf8(slide, at, 256), i < theirs ? Text(slides, at, 256) : null, 256) is not { } text) continue;
            var bytes = Encoding.UTF8.GetBytes(text); Array.Clear(slide, at, 256); bytes.CopyTo(slide, at);
        }
    }

    Save("Slide_Chs.bmd", Decode(slide, 0, slide.Length));

    Dictionary<int, byte[]> Words(string file) { var data = File.ReadAllBytes(file); var result = new Dictionary<int, byte[]>(); for (var at = 0; at + 6 <= data.Length;) { var head = Decode(data, at, 6); int length = BitConverter.ToInt16(head, 4); at += 6; result.TryAdd(BitConverter.ToInt32(head, 0), Decode(data, at, length)); at += length; } return result; }
    var english = Words(Path.Combine(eng, "QuestWords_eng.bmd")); var chineseWords = hasOfficial ? Words(Path.Combine(official, "QuestWords.bmd")) : []; using var words = new MemoryStream();
    foreach (var (id, raw) in english)
    {
        var chinese = chineseWords.TryGetValue(id, out var c) ? Text(c, 0, c.Length) : null; if (chinese == "") chinese = null;
        var bytes = Choose($"word {id}", Utf8(raw, 0, raw.Length), chinese, 1024) is { } text && text != Utf8(raw, 0, raw.Length) ? Encoding.UTF8.GetBytes(text + "\0") : raw;
        words.Write(Decode([.. BitConverter.GetBytes(id), .. BitConverter.GetBytes((short)bytes.Length)], 0, 6)); words.Write(Decode(bytes, 0, bytes.Length));
    }

    Save("QuestWords_Chs.bmd", words.ToArray());
    File.WriteAllLines(Path.Combine(lists, "legacy-missing.tsv"), missing); File.WriteAllLines(Path.Combine(lists, "legacy-review.tsv"), review);
    Console.WriteLine(string.Join(", ", counts.Select(c => $"{c.Key} {c.Value}")) + $"; without Chinese: {missing.Count}; written: {target is not null}");
}

string Simplified(string text)
{
    if (text.Length == 0) return text;
    var result = new char[text.Length * 2];
    var length = Native.LCMapStringEx("zh-CN", 0x02000000, text, text.Length, result, result.Length, 0, 0, 0);
    return length > 0 ? new string(result, 0, length) : text;
}

static class Native
{
    [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    public static extern int LCMapStringEx(string locale, uint flags, string source, int sourceLength, [System.Runtime.InteropServices.Out] char[] target, int targetLength, nint version, nint reserved, nint handle);
}
