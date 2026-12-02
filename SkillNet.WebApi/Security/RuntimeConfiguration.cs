using Microsoft.Data.SqlClient;

namespace SkillNet.WebApi.Security;

public static class RuntimeConfiguration
{
    public static void Validate(IConfiguration configuration)
    {
        var connection = configuration.GetConnectionString("DefaultConnection");
        if (string.IsNullOrWhiteSpace(connection))
            throw new InvalidOperationException("Configure ConnectionStrings__DefaultConnection externally.");
        try { _ = new SqlConnectionStringBuilder(connection); }
        catch (ArgumentException) { throw new InvalidOperationException("DefaultConnection has invalid syntax."); }
        if (string.IsNullOrWhiteSpace(configuration["Jwt:Key"]) || System.Text.Encoding.UTF8.GetByteCount(configuration["Jwt:Key"]!) < 32)
            throw new InvalidOperationException("Configure Jwt__Key externally with at least 32 UTF-8 bytes.");
        if (string.IsNullOrWhiteSpace(configuration["Jwt:Issuer"]) || string.IsNullOrWhiteSpace(configuration["Jwt:Audience"]))
            throw new InvalidOperationException("Jwt issuer and audience are required.");
    }
}
