using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using SkillNet.Application.DTOs;
using SkillNet.Domain.Entities;
using SkillNet.Infrastructure.Data;
using SkillNet.WebApi.Security;
using Xunit;

namespace SkillNet.Tests;

public sealed class InterviewOwnershipTests
{
    [Theory]
    [InlineData(1, true)]
    [InlineData(2, false)]
    [InlineData(null, false)]
    public async Task HiringManagerCanOnlyAccessInterviewsInAssignedOrganization(int? organization, bool allowed)
    {
        await using var db = Database(organization);
        var context = Context(new Dictionary<string, object?> { ["id"] = 10 });
        var called = false;
        await new InterviewAccessFilter(db).OnActionExecutionAsync(context, () => {
            called = true; return Task.FromResult(new ActionExecutedContext(context, [], new object()));
        });
        Assert.Equal(allowed, called);
        if (!allowed) Assert.IsType<NotFoundResult>(context.Result);
    }

    [Fact]
    public async Task EvaluationAuthorIsTakenFromIdentityRatherThanSubmittedId()
    {
        await using var db = Database(1);
        db.Interviewers.Add(new Interviewer { InterviewerId = 3, UserId = 1 });
        db.InterviewAssignments.Add(new InterviewAssignment { InterviewId = 10, InterviewerId = 3, Role = "Panel" });
        await db.SaveChangesAsync();
        var request = new CreateEvaluationRequest { InterviewerId = 999 };
        var context = Context(new Dictionary<string, object?> { ["id"] = 10, ["request"] = request });
        var called = false;
        await new InterviewAccessFilter(db).OnActionExecutionAsync(context, () => {
            called = true; return Task.FromResult(new ActionExecutedContext(context, [], new object()));
        });
        Assert.True(called);
        Assert.Equal(3, request.InterviewerId);
    }

    [Fact]
    public async Task UnassignedHiringManagerCannotSubmitEvaluation()
    {
        await using var db = Database(1);
        var context = Context(new Dictionary<string, object?> { ["id"] = 10, ["request"] = new CreateEvaluationRequest { InterviewerId = 3 } });
        await new InterviewAccessFilter(db).OnActionExecutionAsync(context, () => throw new Exception("Must not invoke service"));
        Assert.IsType<ForbidResult>(context.Result);
    }

    private static ApplicationDbContext Database(int? callerOrganization)
    {
        var db = new ApplicationDbContext(new DbContextOptionsBuilder<ApplicationDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        db.Users.Add(new User { UserID = 1, Email = "manager@example.com", OrganizationId = callerOrganization });
        var job = new JobPost { JobId = 1, OrganizationId = 1 };
        var application = new JobApplication { ApplicationId = 1, Job = job };
        db.Interviews.Add(new Interview { InterviewId = 10, Application = application, ApplicationId = 1 });
        db.SaveChanges();
        return db;
    }

    private static ActionExecutingContext Context(Dictionary<string, object?> arguments)
    {
        var http = new DefaultHttpContext();
        http.Request.Method = "POST";
        http.User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.Name, "manager@example.com"), new Claim(ClaimTypes.Role, "HiringManager")], "test"));
        return new ActionExecutingContext(new ActionContext(http, new RouteData(), new ControllerActionDescriptor()), [], arguments, new object());
    }
}
