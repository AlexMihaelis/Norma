using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Norma.Api.Data.Entities;

namespace Norma.Api.Data.Configurations;

/// <summary>Порции пользователя: имя порции уникально в рамках продукта.</summary>
internal sealed class FoodPortionConfiguration : IEntityTypeConfiguration<FoodPortion>
{
    public void Configure(EntityTypeBuilder<FoodPortion> builder)
    {
        builder.ToTable("food_portions");

        builder.HasKey(portion => portion.Id);

        builder.Property(portion => portion.Name).HasMaxLength(50).IsRequired();

        builder
            .HasIndex(portion => new { portion.UserId, portion.FoodId, portion.Name })
            .IsUnique();

        builder
            .HasOne(portion => portion.User)
            .WithMany()
            .HasForeignKey(portion => portion.UserId)
            .OnDelete(DeleteBehavior.Cascade);

        // Порция - подсказка к продукту: нет продукта, нет и порции.
        builder
            .HasOne(portion => portion.Food)
            .WithMany()
            .HasForeignKey(portion => portion.FoodId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
