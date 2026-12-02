using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using SkillNet.Application.Services;
using System.Text;
namespace SkillNet.WebApi.Security;
public static class AuthenticationSetup
{
    public static void AddSkillNetAuthentication(this IServiceCollection services, IConfiguration configuration)
    {
        var jwtKey = configuration["Jwt:Key"];
        if (string.IsNullOrWhiteSpace(jwtKey) || Encoding.UTF8.GetByteCount(jwtKey) < 32)
            throw new InvalidOperationException("Configure Jwt:Key externally with at least 32 UTF-8 bytes.");
        var jwtIssuer = configuration["Jwt:Issuer"];
        var jwtAudience = configuration["Jwt:Audience"];

        services.AddAuthentication(options =>
        {
            options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
            options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
        })
        .AddJwtBearer(options =>
        {
            options.TokenValidationParameters = new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidateAudience = true,
                ValidateLifetime = true,
                ValidateIssuerSigningKey = true,
                ValidIssuer = jwtIssuer,
                ValidAudience = jwtAudience,
                IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
                ClockSkew = TimeSpan.FromSeconds(30),
                ValidAlgorithms = [SecurityAlgorithms.HmacSha256]
            };
            options.Events = new JwtBearerEvents {
                OnTokenValidated = context => {
                    var email = context.Principal?.Identity?.Name;
                    var session = context.Principal?.FindFirst("sid")?.Value;
                    var tokens = context.HttpContext.RequestServices.GetRequiredService<IJwtTokenService>();
                    if (string.IsNullOrEmpty(email) || string.IsNullOrEmpty(session) || !tokens.IsSessionActive(email, session))
                        context.Fail("Session expired or revoked.");
                    else {
                        var users = context.HttpContext.RequestServices.GetRequiredService<IUserService>();
                        var user = users.GetUserByEmail(email);
                        var currentRoles = user == null ? [] : users.GetUserRoles(user.UserID);
                        var issuedRoles = context.Principal!.FindAll(System.Security.Claims.ClaimTypes.Role).Select(c => c.Value);
                        if (!currentRoles.Order().SequenceEqual(issuedRoles.Order())) context.Fail("Account permissions changed.");
                    }
                    return Task.CompletedTask;
                }
            };
        });
        services.AddAuthorization(options => options.FallbackPolicy =
            new Microsoft.AspNetCore.Authorization.AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build());
    }
}
