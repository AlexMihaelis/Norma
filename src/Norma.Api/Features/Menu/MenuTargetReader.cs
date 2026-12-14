using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;
using Norma.Core.Energy;
using Norma.Core.Menu;

namespace Norma.Api.Features.Menu;

/// <summary>Цель по КБЖУ из профиля и последнего веса - общая для рекомендаций и своего меню.</summary>
internal static class MenuTargetReader
{
    private const double DefaultKgPerWeek = 0.25;

    public static async Task<MenuTargetReadResult> ReadAsync(
        NormaDbContext db,
        HttpContext http,
        TimeProvider clock,
        Guid userId,
        CancellationToken cancellationToken)
    {
        var profile = await db.UserProfiles
            .AsNoTracking()
            .FirstOrDefaultAsync(candidate => candidate.UserId == userId, cancellationToken);

        var weightKg = await db.WeightMeasurements
            .Where(measurement => measurement.UserId == userId)
            .OrderByDescending(measurement => measurement.Date)
            .ThenByDescending(measurement => measurement.CreatedAt)
            .Select(measurement => (double?)measurement.Kg)
            .FirstOrDefaultAsync(cancellationToken);

        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        if (profile?.Sex is null)
        {
            errors["sex"] = ["Укажите пол в профиле."];
        }

        if (profile?.BirthDate is null)
        {
            errors["birthDate"] = ["Укажите дату рождения в профиле."];
        }

        if (profile?.HeightCm is null)
        {
            errors["heightCm"] = ["Укажите рост в профиле."];
        }

        if (profile?.Activity is null)
        {
            errors["activity"] = ["Укажите уровень активности в профиле."];
        }

        if (profile?.Goal is null)
        {
            errors["goal"] = ["Укажите цель по весу в профиле."];
        }

        if (weightKg is null)
        {
            errors["weight"] = ["Запишите вес - цель по калориям считается от последнего замера."];
        }

        if (errors.Count > 0)
        {
            return new MenuTargetReadResult(null, errors);
        }

        var today = UserTime.Today(http, clock);
        var coreProfile = ProfileBuilder.From(
            profile!.Sex!.Value,
            profile.BirthDate!.Value,
            today,
            profile.HeightCm!.Value,
            weightKg!.Value,
            profile.Activity!.Value);

        var plan = EnergyMath.Plan(coreProfile, profile.Goal!.Value, profile.KgPerWeek ?? DefaultKgPerWeek);

        return new MenuTargetReadResult(
            new MenuTarget(plan.TargetKcal, plan.Macros.ProteinG, plan.Macros.FatG, plan.Macros.CarbsG),
            errors);
    }
}

internal sealed record MenuTargetReadResult(MenuTarget? Target, Dictionary<string, string[]> Errors);
