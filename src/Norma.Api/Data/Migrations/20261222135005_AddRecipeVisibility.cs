using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Norma.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddRecipeVisibility : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "IsPublic",
                table: "recipes",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<string>(
                name: "ShareToken",
                table: "recipes",
                type: "character varying(64)",
                maxLength: 64,
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_recipes_IsPublic_CreatedAt",
                table: "recipes",
                columns: new[] { "IsPublic", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_recipes_ShareToken",
                table: "recipes",
                column: "ShareToken",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_recipes_IsPublic_CreatedAt",
                table: "recipes");

            migrationBuilder.DropIndex(
                name: "IX_recipes_ShareToken",
                table: "recipes");

            migrationBuilder.DropColumn(
                name: "IsPublic",
                table: "recipes");

            migrationBuilder.DropColumn(
                name: "ShareToken",
                table: "recipes");
        }
    }
}
