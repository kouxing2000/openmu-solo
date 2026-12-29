// Writes what the server charges and pays: for everything the merchants sell, and for every item with many combinations of
// level, options and durability, one JSON object per line. It only reads the configuration. Started by compare.sh.
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using MUnique.OpenMU.DataModel.Configuration;
using MUnique.OpenMU.DataModel.Configuration.Items;
using MUnique.OpenMU.DataModel.Entities;
using MUnique.OpenMU.DataModel;
using MUnique.OpenMU.GameLogic;
using MUnique.OpenMU.Persistence.EntityFramework;

await new ConfigFileDatabaseConnectionStringProvider(args[0]).InitializeAsync(default);
var provider = new PersistenceContextProvider(NullLoggerFactory.Instance, null);
using var context = provider.CreateNewConfigurationContext();
var configuration = (await context.GetAsync<GameConfiguration>()).First();
var calculator = new ItemPriceCalculator(configuration);
using var output = new StreamWriter(args[1]);

string Name(string name) => name.Split("||").FirstOrDefault(p => p.StartsWith("zh-CN="))?[6..] ?? name.Split("||")[0];
long? Try(Func<long> get) { try { return get(); } catch { return null; } }

void Write(string where, Item item)
{
    var d = item.Definition!;
    int Count(ItemOptionType type) => item.ItemOptions.Count(o => o.ItemOption?.OptionType == type);
    var option = item.ItemOptions.FirstOrDefault(o => o.ItemOption?.OptionType == ItemOptionTypes.Option);
    var max = item.GetMaximumDurabilityOfOnePiece();
    var full = item.Durability;
    var sell = new long?[3];
    var repair = new long?[4];
    var steps = max > 1 && !item.IsStackable() ? new[] { max, max / 2, 0 } : new[] { (int)full };
    for (var i = 0; i < steps.Length; i++)
    {
        item.Durability = steps[i];
        sell[i] = Try(() => calculator.CalculateSellingPrice(item, item.Durability()));
        if (i > 0)
        {
            repair[(i - 1) * 2] = Try(() => calculator.CalculateRepairPrice(item, true));
            repair[((i - 1) * 2) + 1] = Try(() => calculator.CalculateRepairPrice(item, false));
        }
    }

    item.Durability = full;
    output.WriteLine(JsonSerializer.Serialize(new
    {
        where, g = d.Group, n = d.Number, name = Name(d.Name), level = item.Level, dur = (int)full, max, stack = item.IsStackable(),
        skill = item.HasSkill, luck = Count(ItemOptionTypes.Luck), opt = option?.Level ?? 0, exc = Count(ItemOptionTypes.Excellent),
        wing = Count(ItemOptionTypes.Wing), ancient = item.IsAncient(), sockets = item.SocketCount, attr = option?.ItemOption?.PowerUpDefinition?.TargetAttribute?.Designation, wings = item.ItemOptions.Where(o => o.ItemOption?.OptionType == ItemOptionTypes.Wing).Select(o => o.ItemOption!.PowerUpDefinition?.TargetAttribute?.Designation).ToList(), sellable = d.IsSellableToNpc, repairable = item.CanBeRepaired(),
        buy = Try(() => calculator.CalculateFinalBuyingPrice(item)), sell, repair,
    }));
}

foreach (var merchant in configuration.Monsters.Where(m => m.MerchantStore is not null))
{
    foreach (var item in merchant.MerchantStore!.Items.Where(i => i.Definition is not null))
    {
        Write("shop:" + merchant.Number, item);
    }
}

foreach (var d in configuration.Items.OrderBy(i => i.Group).ThenBy(i => i.Number))
{
    var options = d.PossibleItemOptions.SelectMany(o => o.PossibleOptions).ToList();
    var luck = options.FirstOrDefault(o => o.OptionType == ItemOptionTypes.Luck);
    var normal = options.FirstOrDefault(o => o.OptionType == ItemOptionTypes.Option);
    var excellent = options.Where(o => o.OptionType == ItemOptionTypes.Excellent).ToList();
    var wing = options.Where(o => o.OptionType == ItemOptionTypes.Wing).ToList();
    var set = d.PossibleItemSetGroups.SelectMany(s => s.Items).FirstOrDefault(i => i.ItemDefinition == d && i.AncientSetDiscriminator > 0);
    foreach (var level in Enumerable.Range(0, d.MaximumItemLevel + 1))
    {
        void Variant(bool skill, bool withLuck, int option, int exc, int wings = 0, bool ancient = false)
        {
            if ((skill && d.Skill is null) || (withLuck && luck is null) || (option > 0 && normal is null) || excellent.Count < exc || wing.Count < wings || (ancient && set is null))
            {
                return;
            }

            var item = new TemporaryItem { Definition = d, Level = (byte)level, HasSkill = skill };
            if (withLuck) item.ItemOptions.Add(new ItemOptionLink { ItemOption = luck });
            if (option > 0) item.ItemOptions.Add(new ItemOptionLink { ItemOption = normal, Level = option });
            foreach (var e in excellent.Take(exc)) item.ItemOptions.Add(new ItemOptionLink { ItemOption = e });
            foreach (var w in wing.Take(wings)) item.ItemOptions.Add(new ItemOptionLink { ItemOption = w });
            if (ancient) item.ItemSetGroups.Add(set!);
            item.Durability = item.IsStackable() ? 1 : Math.Max(1, (int)item.GetMaximumDurabilityOfOnePiece());
            Write("all", item);
            if (item.IsStackable() && d.Durability > 1 && !skill && !withLuck && option == 0 && exc == 0)
            {
                item.Durability = d.Durability;
                Write("all", item);
            }
        }

        Variant(false, false, 0, 0);
        Variant(true, false, 0, 0);
        Variant(false, true, 0, 0);
        for (var o = 1; o <= 7; o++) Variant(false, false, o, 0);
        for (var e = 1; e <= 6; e++) Variant(false, false, 0, e);
        Variant(d.Skill is not null, luck is not null, 4, 0);
        Variant(d.Skill is not null, luck is not null, 7, 3);
        Variant(false, luck is not null, 1, 1);
        Variant(false, luck is not null, 4, 0, 1);
        Variant(false, false, 0, 0, 1);
        Variant(false, false, 0, 0, 0, true);
        Variant(d.Skill is not null, luck is not null, 4, 0, 0, true);
    }
}
