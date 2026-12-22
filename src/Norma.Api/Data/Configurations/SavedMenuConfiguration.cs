using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Norma.Api.Data.Entities;

namespace Norma.Api.Data.Configurations;

/// <summary>
/// Сохранённые меню: история конкретного пользователя, ссылка уникальна.
/// </summary>
internal sealed class SavedMenuConfiguration : IEntityTypeConfiguration<SavedMenu>
{
    public void Configure(EntityTypeBuilder<SavedMenu> builder)
    {
        builder.ToTable("saved_menus");

        builder.HasKey(menu => menu.Id);

        builder.Property(menu => menu.Title).HasMaxLength(100).IsRequired();
        builder.Property(menu => menu.Data).IsRequired();
        builder.Property(menu => menu.ShareToken).HasMaxLength(64);

        builder.HasIndex(menu => new { menu.UserId, menu.CreatedAt });
        builder.HasIndex(menu => menu.ShareToken).IsUnique();

        builder
            .HasOne(menu => menu.User)
            .WithMany()
            .HasForeignKey(menu => menu.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
