using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.EntityFrameworkCore;
using SkillNet.Application.DTOs;
using SkillNet.Infrastructure.Data;

namespace SkillNet.WebApi.Security;

// Organization membership is assigned by administrators, never by an interview request.
public sealed class InterviewAccessFilter(ApplicationDbContext db) : IAsyncActionFilter
{
    public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
    {
        var principal = context.HttpContext.User;
        var email = principal.FindFirstValue(ClaimTypes.Name);
        var caller = await db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.Email == email);
        if (caller == null) { context.Result = new UnauthorizedResult(); return; }
        var admin = principal.IsInRole("Admin");
        var applications = db.JobApplications.AsNoTracking();
        if (!admin)
            applications = applications.Where(a => caller.OrganizationId != null && a.Job.OrganizationId == caller.OrganizationId);
        var allowedApplications = applications.Select(a => a.ApplicationId);
        var allowedInterviews = db.Interviews.Where(i => allowedApplications.Contains(i.ApplicationId));
        var id = context.ActionArguments.TryGetValue("id", out var value) ? (int?)value : null;
        if (id.HasValue && !await allowedInterviews.AnyAsync(i => i.InterviewId == id))
        { context.Result = new NotFoundResult(); return; }
        foreach (var argument in context.ActionArguments.Values)
        {
            var applicationId = argument switch {
                CreateInterviewRequest r => (int?)r.ApplicationId,
                UpdateInterviewRequest r => r.ApplicationId,
                _ => null
            };
            if (applicationId.HasValue && !await allowedApplications.ContainsAsync(applicationId.Value))
            { context.Result = new NotFoundResult(); return; }
            if (argument is AssignInterviewerRequest assignment)
            {
                var valid = await db.Interviewers.AnyAsync(i => i.InterviewerId == assignment.InterviewerId &&
                    db.Users.Any(u => u.UserID == i.UserId && u.Status == "Active" &&
                        (admin || u.OrganizationId == caller.OrganizationId)) &&
                    db.UserRoles.Any(ur => ur.UserId == i.UserId && db.Roles.Any(r => r.RoleId == ur.RoleId && r.RoleName == "HiringManager")));
                if (!valid) { context.Result = new BadRequestObjectResult(new { message = "Choose an active hiring manager in the permitted organization." }); return; }
            }
            if (argument is CreateEvaluationRequest evaluation)
            {
                // Never trust the submitted author ID, including for administrators.
                var interviewerId = await db.Interviewers.Where(i => i.UserId == caller.UserID)
                    .Select(i => (int?)i.InterviewerId).SingleOrDefaultAsync();
                if (interviewerId == null || !await db.InterviewAssignments.AnyAsync(a => a.InterviewId == id && a.InterviewerId == interviewerId))
                { context.Result = new ForbidResult(); return; }
                evaluation.InterviewerId = interviewerId.Value;
                var existing = await db.InterviewEvaluations.AsNoTracking().FirstOrDefaultAsync(e => e.InterviewId == id);
                if (existing != null && existing.InterviewerId != interviewerId)
                { context.Result = new ForbidResult(); return; }
                if (existing != null && HttpMethods.IsPost(context.HttpContext.Request.Method))
                { context.Result = new ConflictObjectResult(new { message = "An evaluation already exists. Edit the existing evaluation." }); return; }
            }
        }
        // Handle list/dashboard endpoints here so global repository aggregates cannot leak data.
        if (!id.HasValue && HttpMethods.IsGet(context.HttpContext.Request.Method))
        {
            var rows = await allowedInterviews.AsNoTracking().ToListAsync();
            var action = context.ActionDescriptor.RouteValues["action"];
            if (action == "GetHiringDashboard")
            {
                var ids = rows.Select(i => i.InterviewId).ToArray();
                var evaluated = await db.InterviewEvaluations.Where(e => ids.Contains(e.InterviewId)).Select(e => e.InterviewId).Distinct().ToListAsync();
                context.Result = new OkObjectResult(new HiringDashboardResponse {
                    TotalInterviews = rows.Count,
                    TodaysInterviews = rows.Count(i => i.ScheduledDate.Date == DateTime.UtcNow.Date),
                    UpcomingInterviews = rows.Count(i => i.ScheduledDate > DateTime.UtcNow && i.Status != "Cancelled"),
                    CompletedInterviews = rows.Count(i => i.Status == "Completed"),
                    PendingEvaluations = rows.Count(i => i.Status == "Completed" && !evaluated.Contains(i.InterviewId)),
                    CancelledInterviews = rows.Count(i => i.Status == "Cancelled") });
                return;
            }
            if (action == "GetUpcomingInterviews") rows = rows.Where(i => i.ScheduledDate > DateTime.UtcNow && i.Status != "Cancelled").ToList();
            context.Result = new OkObjectResult(rows.Select(i => new InterviewResponse {
                InterviewId = i.InterviewId, ApplicationId = i.ApplicationId, InterviewType = i.InterviewType,
                InterviewRound = i.InterviewRound, ScheduledDate = i.ScheduledDate, Duration = i.Duration,
                Location = i.Location, MeetingLink = i.MeetingLink, Status = i.Status, CreatedAt = i.CreatedAt }));
            return;
        }
        await next();
    }
}
