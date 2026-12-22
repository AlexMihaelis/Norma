using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Norma.Api.Data.Entities;

namespace Norma.Api.Data.Configurations;

/// <summary>
/// Заявки на регистрацию: одна строка на email, повторная отправка кода
/// перезаписывает её. Уникальный индекс заодно не даёт двум параллельным
/// запросам завести две заявки.
/// </summary>
internal sealed class EmailVerificationCodeConfiguration : IEntityTypeConfiguration<EmailVerificationCode>
{
    public void Configure(EntityTypeBuilder<EmailVerificationCode> builder)
    {
        builder.ToTable("email_verification_codes");

        builder.HasKey(row => row.Id);

        builder.Property(row => row.Email).HasMaxLength(256).IsRequired();
        builder.Property(row => row.CodeHash).HasMaxLength(64).IsRequired();
        builder.Property(row => row.TicketHash).HasMaxLength(64);

        builder.HasIndex(row => row.Email).IsUnique();
    }
}
