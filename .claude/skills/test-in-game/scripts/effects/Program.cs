// Writes the values which the server calculates for each item, and the values of the options and ancient sets, as JSON lines.
// Built and started by compare.sh.   effects.dll <connection settings> <output file>
using System.Reflection;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using MUnique.OpenMU.AttributeSystem;
using MUnique.OpenMU.DataModel;
using MUnique.OpenMU.DataModel.Attributes;
using MUnique.OpenMU.DataModel.Configuration;
using MUnique.OpenMU.DataModel.Configuration.Items;
using MUnique.OpenMU.DataModel.Entities;
using MUnique.OpenMU.GameLogic;
using MUnique.OpenMU.GameLogic.Attributes;
using MUnique.OpenMU.Persistence;
using MUnique.OpenMU.Persistence.EntityFramework;

await new ConfigFileDatabaseConnectionStringProvider(args[0]).InitializeAsync(default);
var provider = new PersistenceContextProvider(NullLoggerFactory.Instance, null);
using var context = provider.CreateNewConfigurationContext();
var configuration = (await context.GetAsync<GameConfiguration>()).First();
var factory = new ItemPowerUpFactory(NullLogger<ItemPowerUpFactory>.Instance, configuration);
using var output = new StreamWriter(args[1]);

// A name is followed by its translations.
string NameOf(object? name) => name?.ToString()?.Split("||")[0] ?? "?";
// The names which the client uses for the attributes, e.g. experienceRate.
var stats = typeof(Stats).GetProperties(BindingFlags.Public | BindingFlags.Static).Where(p => p.PropertyType == typeof(AttributeDefinition))
    .GroupBy(p => ((AttributeDefinition)p.GetValue(null)!).Id).ToDictionary(g => g.Key, g => JsonNamingPolicy.CamelCase.ConvertName(g.First().Name));
string? StatOf(AttributeDefinition? attribute) => attribute is null ? null : stats.GetValueOrDefault(attribute.Id);
void Write(object line) => output.WriteLine(JsonSerializer.Serialize(line));
object? Describe(PowerUpDefinition? powerUp) => powerUp is null ? null : new
{
    attribute = NameOf(powerUp.TargetAttribute?.Designation),
    stat = StatOf(powerUp.TargetAttribute),
    multiplies = powerUp.Boost?.ConstantValue.AggregateType == AggregateType.Multiplicate,
    value = powerUp.Boost?.ConstantValue.Value,
    // The value can depend on another one, e.g. a twentieth of the level.
    factor = powerUp.Boost?.RelatedValues.FirstOrDefault()?.InputOperand,
};

// Weapons and armors which can't have a level aren't in the game.
foreach (var definition in configuration.Items.Where(i => i.ItemSlot is not null && (i.Group > 11 || i.MaximumItemLevel > 0)).OrderBy(i => i.Group).ThenBy(i => i.Number))
{
    var options = definition.PossibleItemOptions.SelectMany(o => o.PossibleOptions).ToList();
    // An excellent option which doesn't touch the values of the item itself.
    var excellent = options.FirstOrDefault(o => o.OptionType == ItemOptionTypes.Excellent && o.Number == 1);
    var ancient = definition.PossibleItemSetGroups.SelectMany(s => s.Items).FirstOrDefault(i => i.ItemDefinition == definition && i.AncientSetDiscriminator > 0);
    var targets = definition.BasePowerUpAttributes.Select(b => b.TargetAttribute).OfType<AttributeDefinition>().Distinct().ToList();
    foreach (var level in Enumerable.Range(0, definition.MaximumItemLevel + 1))
    foreach (var kind in new[] { "normal", "excellent", "ancient" })
    {
        if ((kind == "excellent" && excellent is null) || (kind == "ancient" && ancient is null))
        {
            continue;
        }

        var item = new TemporaryItem { Definition = definition, Level = (byte)level };
        if (kind == "excellent")
        {
            item.ItemOptions.Add(new ItemOptionLink { ItemOption = excellent });
        }

        if (kind == "ancient")
        {
            item.ItemSetGroups.Add(ancient!);
        }

        item.Durability = Math.Max(1, (int)item.GetMaximumDurabilityOfOnePiece());
        item.ItemSlot = InventoryConstants.LeftHandSlot;
        var system = new AttributeSystem([], [], []);
        _ = factory.GetPowerUps(item, system).ToList();
        Write(new
        {
            type = "item",
            group = definition.Group,
            number = definition.Number,
            level,
            kind,
            values = targets.ToDictionary(t => NameOf(t.Designation), t => system[t]),
            requirements = item.GetRequirements(configuration).GroupBy(r => NameOf(r.Attr.Designation)).ToDictionary(g => g.Key, g => g.Max(r => r.Value)),
            guardian = level > 0 || kind != "normal" ? null : definition.PossibleItemOptions.Where(o => NameOf(o.Name).StartsWith("Guardian Option")).SelectMany(o => o.PossibleOptions).Select(o => Describe(o.PowerUpDefinition)).ToList(),
            classes = level > 0 || kind != "normal" ? null : definition.QualifiedCharacters.Select(c => (int)c.Number).Order().ToList(),
        });
    }
}

foreach (var definition in configuration.ItemOptions)
foreach (var option in definition.PossibleOptions)
{
    Write(new
    {
        type = "option",
        id = (definition as MUnique.OpenMU.Persistence.IIdentifiable)?.Id,
        name = NameOf(definition.Name),
        number = option.Number,
        powerUp = Describe(option.PowerUpDefinition),
        levels = option.LevelDependentOptions.OrderBy(l => l.Level).Select(l => new { level = l.Level, powerUp = Describe(l.PowerUpDefinition) }).ToList(),
    });
}

// Potions, scrolls, seals and skills.
foreach (var effect in configuration.MagicEffects)
{
    Write(new { type = "effect", number = effect.Number, name = NameOf(effect.Name), seconds = effect.Duration?.ConstantValue.Value, powerUps = effect.PowerUpDefinitions.Select(Describe).ToList() });
}

// What the other items do as long as they are worn, or when they are used.
foreach (var definition in configuration.Items.Where(i => i.Group > 12 && (i.ConsumeEffect is not null || i.BasePowerUpAttributes.Any())))
{
    Write(new
    {
        type = "helper",
        group = definition.Group,
        number = definition.Number,
        seconds = definition.ConsumeEffect?.Duration?.ConstantValue.Value,
        powerUps = definition.BasePowerUpAttributes.Select(b => (object?)new { attribute = NameOf(b.TargetAttribute?.Designation), stat = StatOf(b.TargetAttribute), multiplies = b.AggregateType == AggregateType.Multiplicate, value = b.BaseValue })
            .Concat(definition.ConsumeEffect?.PowerUpDefinitions.Select(Describe) ?? []).ToList(),
    });
}

foreach (var set in configuration.ItemSetGroups.Where(s => s.Items.Any(i => i.AncientSetDiscriminator > 0)))
{
    Write(new
    {
        type = "set",
        name = NameOf(set.Name),
        items = set.Items.Where(i => i.ItemDefinition is not null).Select(i => new { group = i.ItemDefinition!.Group, number = i.ItemDefinition.Number, discriminator = i.AncientSetDiscriminator, bonus = (i.BonusOption is null ? null : configuration.ItemOptions.FirstOrDefault(o => o.PossibleOptions.Contains(i.BonusOption)) as MUnique.OpenMU.Persistence.IIdentifiable)?.Id }).ToList(),
        options = set.Options?.PossibleOptions.OrderBy(o => o.Number).ThenBy(o => o.GetId()).Select(o => new { number = o.Number, powerUp = Describe(o.PowerUpDefinition) }).ToList(),
    });
}
