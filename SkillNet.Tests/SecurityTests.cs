using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Moq;
using SkillNet.Application.DTOs;
using SkillNet.Application.Interfaces;
using SkillNet.Application.Services;
using SkillNet.Domain.Entities;
using SkillNet.Infrastructure.Data;
using SkillNet.WebApi.Controllers;
using SkillNet.WebApi.Security;
using Xunit;

namespace SkillNet.Tests;

public sealed class SecurityTests
{
    // Test-only signing material and syntactically valid, unreachable DB configuration.
    private static IConfiguration Config() => new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?> {
        ["Jwt:Key"] = new string('T', 64), ["Jwt:Issuer"] = "test", ["Jwt:Audience"] = "test",
        ["ConnectionStrings:DefaultConnection"] = "Server=unreachable.invalid;Database=unused;Integrated Security=true"
    }).Build();

    [Theory]
    [InlineData("Admin")]
    [InlineData("HiringManager")]
    [InlineData("admin")]
    [InlineData("")]
    public void PublicRegistrationRejectsPrivilegedOrUnknownRolesBeforeDatabaseAccess(string role)
    {
        var users = new Mock<IUserService>(MockBehavior.Strict);
        var auth = new AuthenticationService(users.Object, Mock.Of<IPasswordHashService>(), Mock.Of<IJwtTokenService>());
        Assert.False(auth.Register(new RegisterRequest { RoleName = role }, out var error));
        Assert.Contains("limited", error);
        users.VerifyNoOtherCalls();
    }

    [Theory]
    [InlineData("Inactive")]
    [InlineData("Suspended")]
    public void InactiveAccountsCannotObtainTokens(string status)
    {
        var users = new Mock<IUserService>();
        users.Setup(u => u.GetUserByEmail("candidate@example.com")).Returns(new User { Status = status });
        var tokens = new Mock<IJwtTokenService>(MockBehavior.Strict);
        var auth = new AuthenticationService(users.Object, Mock.Of<IPasswordHashService>(), tokens.Object);
        Assert.Null(auth.Login(new LoginRequest { Email = "candidate@example.com", Password = "unused" }, out _));
        tokens.VerifyNoOtherCalls();
    }

    [Theory]
    [InlineData("Jwt:Key", "short")]
    [InlineData("Jwt:Issuer", "")]
    [InlineData("Jwt:Audience", "")]
    [InlineData("ConnectionStrings:DefaultConnection", "")]
    public void MissingConfigurationFailsWithoutOpeningConnection(string key, string value)
    {
        var config = Config(); config[key] = value;
        Assert.Throws<InvalidOperationException>(() => RuntimeConfiguration.Validate(config));
    }

    [Fact]
    public void AccessTokenContainsOnlyHashOfRefreshCredential()
    {
        var jwt = new JwtSecurityTokenHandler().ReadJwtToken(new JwtTokenService(Config()).GenerateAccessToken("candidate@example.com", ["Candidate"], "test-refresh-credential"));
        Assert.Equal(JwtTokenService.HashToken("test-refresh-credential"), jwt.Claims.Single(c => c.Type == "sid").Value);
        Assert.DoesNotContain(jwt.Claims, c => c.Value == "test-refresh-credential");
    }

    private static WebApplication Server(bool sessionActive = true, string currentRole = "Candidate")
    {
        var configuration = Config();
        var users = new Mock<IUserService>();
        users.Setup(u => u.GetUserByEmail(It.IsAny<string>())).Returns(new User { UserID = 1, Email = "candidate@example.com", Status = "Active" });
        users.Setup(u => u.GetUserRoles(1)).Returns([currentRole]);
        var tokens = new Mock<IJwtTokenService>();
        tokens.Setup(t => t.IsSessionActive(It.IsAny<string>(), It.IsAny<string>())).Returns(sessionActive);
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = "Testing" });
        builder.WebHost.UseTestServer();
        var services = builder.Services;
            services.AddSkillNetAuthentication(configuration);
            services.AddSingleton(users.Object); services.AddSingleton(tokens.Object);
            services.AddSingleton(Mock.Of<IAuditLogService>());
            services.AddSingleton(Mock.Of<IAuthenticationService>());
            services.AddSingleton(Mock.Of<IPasswordHashService>());
            services.AddSingleton(Mock.Of<IInterviewService>());
            services.AddSingleton<IConfiguration>(configuration);
            services.AddDbContext<ApplicationDbContext>(o => o.UseInMemoryDatabase(Guid.NewGuid().ToString()));
            services.AddScoped<InterviewAccessFilter>();
            services.AddControllers().AddApplicationPart(typeof(UserController).Assembly);
        var app = builder.Build();
        app.UseRouting(); app.UseAuthentication(); app.UseAuthorization(); app.MapControllers();
        app.Start();
        return app;
    }

    [Theory]
    [InlineData("/api/user")]
    [InlineData("/api/userrole")]
    [InlineData("/api/dashboard/statistics")]
    [InlineData("/api/auditlog")]
    [InlineData("/api/organization")]
    [InlineData("/api/department")]
    [InlineData("/api/systemconfiguration")]
    [InlineData("/api/interviews")]
    [InlineData("/api/hiring/dashboard")]
    public async Task AnonymousRequestsAreChallenged(string path)
    {
        await using var server = Server(); using var client = server.GetTestClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync(path)).StatusCode);
    }

    [Theory]
    [InlineData("/api/user")]
    [InlineData("/api/userrole")]
    [InlineData("/api/organization")]
    [InlineData("/api/interviews")]
    [InlineData("/api/hiring/dashboard")]
    public async Task CandidateCannotAccessAdministrationOrHiring(string path)
    {
        await using var server = Server(); using var client = server.GetTestClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtTokenService(Config()).GenerateAccessToken("candidate@example.com", ["Candidate"], "test-refresh"));
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync(path)).StatusCode);
    }

    [Theory]
    [InlineData(false, "Candidate")]
    [InlineData(true, "Recruiter")]
    public async Task RevokedSessionsAndStaleRolesAreRejected(bool active, string role)
    {
        await using var server = Server(active, role); using var client = server.GetTestClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtTokenService(Config()).GenerateAccessToken("candidate@example.com", ["Candidate"], "test-refresh"));
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task CurrentAdministratorCanReadUsers()
    {
        await using var server = Server(true, "Admin"); using var client = server.GetTestClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtTokenService(Config()).GenerateAccessToken("candidate@example.com", ["Admin"], "test-refresh"));
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/user")).StatusCode);
    }

    [Theory]
    [InlineData("Jwt:Issuer", "wrong")]
    [InlineData("Jwt:Audience", "wrong")]
    [InlineData("Jwt:Key", "XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX")]
    public async Task InvalidTokenIssuerAudienceOrSignatureIsRejected(string key, string value)
    {
        await using var server = Server(); using var client = server.GetTestClient();
        var config = Config(); config[key] = value;
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtTokenService(config).GenerateAccessToken("candidate@example.com", ["Candidate"], "test-refresh"));
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task ExpiredAccessTokenIsRejected()
    {
        var key = new Microsoft.IdentityModel.Tokens.SymmetricSecurityKey(System.Text.Encoding.UTF8.GetBytes(Config()["Jwt:Key"]!));
        var token = new JwtSecurityToken("test", "test", [new Claim(ClaimTypes.Name, "candidate@example.com"), new Claim("sid", "unused")],
            DateTime.UtcNow.AddHours(-2), DateTime.UtcNow.AddHours(-1),
            new Microsoft.IdentityModel.Tokens.SigningCredentials(key, Microsoft.IdentityModel.Tokens.SecurityAlgorithms.HmacSha256));
        await using var server = Server(); using var client = server.GetTestClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", new JwtSecurityTokenHandler().WriteToken(token));
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task DisabledSmtpDoesNotAttemptDelivery()
    {
        var service = new SkillNet.Infrastructure.Email.SmtpEmailService(
            Microsoft.Extensions.Options.Options.Create(new SkillNet.Infrastructure.Email.SmtpOptions { Enabled = false }),
            Microsoft.Extensions.Logging.Abstractions.NullLogger<SkillNet.Infrastructure.Email.SmtpEmailService>.Instance);
        var result = await service.SendAsync("fictional@example.com", "Test", "Not sent", "Test");
        Assert.False(result.Succeeded);
        Assert.False(result.Attempted);
    }
}
