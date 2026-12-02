using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Moq;
using SkillNet.Application.Services;
using SkillNet.Domain.Entities;
using SkillNet.Infrastructure.Data;
using SkillNet.WebApi.Controllers;
using Xunit;

namespace SkillNet.Tests;

public sealed class AccountAdministrationTests
{
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task DeactivationAndPasswordResetRevokeAllTargetSessions(bool resetPassword)
    {
        await using var db = new ApplicationDbContext(new DbContextOptionsBuilder<ApplicationDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        db.Users.Add(new User { UserID = 1, Email = "target@example.com", Status = "Active" });
        db.RefreshTokens.AddRange(new RefreshToken { TokenId = 1, UserId = 1, Token = "one" }, new RefreshToken { TokenId = 2, UserId = 1, Token = "two" });
        await db.SaveChangesAsync();
        var passwords = new Mock<IPasswordHashService>(); passwords.Setup(p => p.HashPassword(It.IsAny<string>())).Returns("test-hash");
        var controller = new UserController(db, Mock.Of<IAuditLogService>(), Mock.Of<IAuthenticationService>(), passwords.Object) {
            ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.Name, "admin@example.com")], "test")) } }
        };
        var result = resetPassword
            ? await controller.ResetPassword(1, new UserController.ResetPasswordRequest { NewPassword = "Test-only!123" })
            : await controller.ToggleUserStatus(1);
        Assert.IsType<OkObjectResult>(result);
        Assert.All(await db.RefreshTokens.ToListAsync(), token => Assert.True(token.IsRevoked));
        Assert.Equal(resetPassword ? "Active" : "Inactive", (await db.Users.FindAsync(1))!.Status);
    }
}
