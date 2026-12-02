using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
using SkillNet.Infrastructure.Data;

namespace SkillNet.DemoMigrations;

// Used only for offline model and migration generation. No connection is opened.
public sealed class DemoContextFactory : IDesignTimeDbContextFactory<ApplicationDbContext>
{
    public ApplicationDbContext CreateDbContext(string[] args)
    {
        var options = new DbContextOptionsBuilder<ApplicationDbContext>()
            .UseSqlServer("Server=localhost;Database=SkillNetDemoDB;Integrated Security=True;TrustServerCertificate=True",
                sql => sql.MigrationsAssembly(typeof(DemoContextFactory).Assembly.GetName().Name)
                    .MigrationsHistoryTable("__EFMigrationsHistory", "dbo"))
            .Options;
        return new ApplicationDbContext(options);
    }
}
