using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SkillNet.Application.Services;
using SkillNet.Domain.Entities;
using SkillNet.Infrastructure.Data;

namespace SkillNet.WebApi.Controllers;

[Route("api/[controller]")]
[ApiController]
[Authorize(Roles = "Admin")]
public class UserController(ApplicationDbContext db, IAuditLogService audit, IAuthenticationService authentication, IPasswordHashService passwords) : ControllerBase
{
    // Compatibility with the existing single-role administration form. Role assignments
    // remain stored in the UserRole junction, and Status is the authoritative state.
    [HttpGet]
    public async Task<IActionResult> GetUsers()
    {
        var users = await db.Users.AsNoTracking().Select(u => new {
            userId = u.UserID,
            username = u.Username ?? u.FirstName,
            u.Email,
            roleId = db.UserRoles.Where(ur => ur.UserId == u.UserID).OrderBy(ur => ur.RoleId).Select(ur => (int?)ur.RoleId).FirstOrDefault(),
            isActive = u.Status == "Active",
            u.OrganizationId,
            u.DepartmentId,
            u.CreatedAt
        }).ToListAsync();
        return Ok(users);
    }

    [HttpPost]
    public async Task<IActionResult> CreateUser([FromBody] User user)
    {
        if (string.IsNullOrWhiteSpace(user.Username) || string.IsNullOrWhiteSpace(user.Email))
            return BadRequest(new { message = "Username and email are required." });
        var error = authentication.ValidatePasswordPolicy(user.PasswordHash);
        if (error != null) return BadRequest(new { message = error });
        if (!await db.Roles.AnyAsync(r => r.RoleId == user.RoleId)) return BadRequest(new { message = "Role not found." });
        if (await db.Users.AnyAsync(u => u.Email == user.Email)) return BadRequest(new { message = "A user with this email already exists." });
        user = new User { Username = user.Username, Email = user.Email, PasswordHash = user.PasswordHash,
            RoleId = user.RoleId, IsActive = user.IsActive, OrganizationId = user.OrganizationId, DepartmentId = user.DepartmentId };
        if (!await ValidMembership(user.OrganizationId, user.DepartmentId)) return BadRequest(new { message = "Invalid organization or department membership." });
        user.FirstName = user.Username;
        user.LastName = string.Empty;
        user.Status = user.IsActive ? "Active" : "Inactive";
        user.PasswordHash = passwords.HashPassword(user.PasswordHash);
        user.CreatedAt = user.UpdatedAt = DateTime.UtcNow;
        await using var transaction = await db.Database.BeginTransactionAsync();
        db.Users.Add(user);
        await db.SaveChangesAsync();
        db.UserRoles.Add(new UserRole { UserId = user.UserID, RoleId = user.RoleId });
        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        await audit.LogActionAsync("Create User", "Users", user.UserID, null, user.Email);
        return Ok(new { message = "User created successfully!" });
    }

    [HttpPut("{id}")]
    public async Task<IActionResult> UpdateUser(int id, [FromBody] User input)
    {
        if (string.IsNullOrWhiteSpace(input.Username) || string.IsNullOrWhiteSpace(input.Email)) return BadRequest(new { message = "Username and email are required." });
        await using var transaction = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable) : null;
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound();
        if (!await db.Roles.AnyAsync(r => r.RoleId == input.RoleId)) return BadRequest(new { message = "Role not found." });
        if (user.Email == User.Identity?.Name && !await db.UserRoles.AnyAsync(ur => ur.UserId == id && ur.RoleId == input.RoleId))
            return BadRequest(new { message = "You cannot change your own administrative role." });
        if (!await ValidMembership(input.OrganizationId, input.DepartmentId)) return BadRequest(new { message = "Invalid organization or department membership." });
        var roles = await db.UserRoles.Where(r => r.UserId == id).ToListAsync();
        if (roles.Count > 1 && !roles.Any(r => r.RoleId == input.RoleId))
            return Conflict(new { message = "This user has multiple roles; changing them requires a multi-role management interface." });
        user.Username = input.Username;
        user.Email = input.Email;
        user.OrganizationId = input.OrganizationId;
        user.DepartmentId = input.DepartmentId;
        user.UpdatedAt = DateTime.UtcNow;
        if (roles.Count <= 1 && (roles.Count == 0 || roles[0].RoleId != input.RoleId))
        {
            db.UserRoles.RemoveRange(roles);
            db.UserRoles.Add(new UserRole { UserId = id, RoleId = input.RoleId });
        }
        await RevokeSessions(id);
        await db.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        await audit.LogActionAsync("Update User", "Users", id, null, user.Email);
        return Ok(new { message = "User updated successfully!" });
    }

    [HttpPut("{id}/toggle-status")]
    public async Task<IActionResult> ToggleUserStatus(int id)
    {
        await using var transaction = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable) : null;
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound();
        if (user.Email == User.Identity?.Name) return BadRequest(new { message = "You cannot deactivate your own account." });
        await RevokeSessions(id);
        user.Status = user.Status == "Active" ? "Inactive" : "Active";
        user.UpdatedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        await audit.LogActionAsync("Toggle User Status", "Users", id);
        return Ok(new { message = "User status toggled successfully!" });
    }

    public class ResetPasswordRequest { public string NewPassword { get; set; } = string.Empty; }
    [HttpPost("{id}/reset-password")]
    public async Task<IActionResult> ResetPassword(int id, [FromBody] ResetPasswordRequest request)
    {
        var error = authentication.ValidatePasswordPolicy(request.NewPassword);
        if (error != null) return BadRequest(new { message = error });
        await using var transaction = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable) : null;
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound();
        await RevokeSessions(id);
        user.FailedLoginAttempts = 0;
        user.LockoutEnd = null;
        user.PasswordHash = passwords.HashPassword(request.NewPassword);
        user.ResetToken = null;
        user.ResetTokenExpiry = null;
        user.UpdatedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        await audit.LogActionAsync("Reset Password", "Users", id);
        return Ok(new { message = "Password reset successfully!" });
    }

    [HttpDelete("{id}")]
    public async Task<IActionResult> DeleteUser(int id)
    {
        await using var transaction = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable) : null;
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound();
        if (user.Email == User.Identity?.Name) return BadRequest(new { message = "You cannot delete your own account." });
        db.Users.Remove(user);
        await db.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        await audit.LogActionAsync("Delete User", "Users", null, null, user.Email);
        return Ok(new { message = "User deleted successfully!" });
    }
    private async Task RevokeSessions(int userId)
    {
        foreach (var token in await db.RefreshTokens.Where(t => t.UserId == userId && !t.IsRevoked).ToListAsync()) token.IsRevoked = true;
    }

    private async Task<bool> ValidMembership(int? organizationId, int? departmentId) =>
        (!organizationId.HasValue || await db.Organizations.AnyAsync(o => o.OrganizationId == organizationId)) &&
        (!departmentId.HasValue || (organizationId.HasValue && await db.Departments.AnyAsync(d => d.DepartmentId == departmentId && d.OrganizationId == organizationId)));}
