using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi;
using System.Text;

using SkillNet.Application.Services;
using SkillNet.Application.Interfaces;
using SkillNet.Infrastructure.Repositories;
using SkillNet.Infrastructure.Data;
using SkillNet.Infrastructure.Storage;
using SkillNet.Infrastructure.Email;
using SkillNet.WebApi.Middleware;
using SkillNet.WebApi.Filters;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);
SkillNet.WebApi.Security.RuntimeConfiguration.Validate(builder.Configuration);

// ==========================================
// 1. CORS POLICY (React Frontend)
// ==========================================
builder.Services.AddDbContext<ApplicationDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));

builder.Services.AddScoped<SkillCatalogSeeder>();

builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowReactApp", policy =>
    {
        policy.WithOrigins(builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()
            ?? ["https://localhost:5173", "http://localhost:5173", "http://localhost:3000"])
              .AllowAnyHeader()
              .AllowAnyMethod();
    });
});

// ==========================================
// 2. CONFIGURE JWT AUTHENTICATION
// ==========================================
SkillNet.WebApi.Security.AuthenticationSetup.AddSkillNetAuthentication(builder.Services, builder.Configuration);
builder.Services.AddScoped<SkillNet.WebApi.Security.InterviewAccessFilter>();

builder.Services.AddScoped<RegistrationEmailFilter>();
builder.Services.AddControllers(options =>
    options.Filters.AddService<RegistrationEmailFilter>());
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddHttpContextAccessor();

// Register Auth Services (Application Layer)
builder.Services.AddScoped<IPasswordHashService, PasswordHashService>();
builder.Services.AddScoped<IJwtTokenService, JwtTokenService>();
builder.Services.AddScoped<IUserService, UserService>();
builder.Services.AddScoped<IAuthenticationService, AuthenticationService>();
builder.Services.AddScoped<IAuthorizationService, AuthorizationService>();

// Register Admin Module Services (Application Layer)
builder.Services.AddScoped<IAuditLogService, AuditLogService>();

// Register Interview Module (Infrastructure repositories + Application services)
// Note: JobCategoryService uses its own Singleton pattern internally (not registered here)
builder.Services.AddScoped<IInterviewRepository, InterviewRepository>();
builder.Services.AddScoped<IInterviewService, InterviewService>();

// Register Job & Recruiter Module
builder.Services.AddScoped<IJobRepository, JobRepository>();
builder.Services.AddScoped<IJobService, JobService>();
builder.Services.AddScoped<IApplicationRepository, ApplicationRepository>();
builder.Services.AddScoped<IApplicationService, ApplicationService>();
builder.Services.AddScoped<IRecruiterService, RecruiterService>();

// Register Candidate Module (Infrastructure repositories)
builder.Services.AddScoped<ICandidateRepository, CandidateRepository>();
builder.Services.AddScoped<IResumeRepository, ResumeRepository>();
builder.Services.AddScoped<ISkillRepository, SkillRepository>();
builder.Services.AddScoped<ICandidateService, CandidateService>();
builder.Services.AddScoped<IProfileImageService, ProfileImageService>();
builder.Services.AddScoped<IProfileImageStorageService, LocalProfileImageStorageService>();
builder.Services.Configure<SmtpOptions>(
    builder.Configuration.GetSection(SmtpOptions.SectionName));
builder.Services.AddTransient<IEmailService, SmtpEmailService>();
builder.Services.AddScoped<IResumeService, ResumeService>();
builder.Services.AddScoped<IResumeStorageService, LocalResumeStorageService>();
builder.Services.AddScoped<ISkillService, SkillService>();
builder.Services.AddScoped<ICandidateDashboardService, CandidateDashboardService>();
builder.Services.AddScoped<ICandidateNotificationService, CandidateNotificationService>();
builder.Services.AddScoped<IProfileCompletionStrategy, BasicProfileCompletionStrategy>();
builder.Services.AddTransient<ICandidateProfileBuilder, CandidateProfileBuilder>();

// ==========================================
// 3. CONFIGURE SWAGGER (WITH JWT SUPPORT)
// ==========================================
builder.Services.AddSwaggerGen(c =>
{
    c.CustomSchemaIds(type => (type.FullName ?? type.Name).Replace("+", "."));

    c.SwaggerDoc("v1", new OpenApiInfo
    {
        Title = "SkillNet Recruitment API",
        Version = "v1"
    });

    // Fix duplicate schema name errors
    // Example: ResetPasswordRequest in Controller and Model
    c.CustomSchemaIds(type => type.FullName?.Replace("+", "."));

    // Fix duplicate/conflicting route errors if Swagger finds same method + path
    c.ResolveConflictingActions(apiDescriptions => apiDescriptions.First());

    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Description = "Enter the JWT access token.",
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT"
    });

    c.AddSecurityRequirement(document => new OpenApiSecurityRequirement
    {
        [new OpenApiSecuritySchemeReference("Bearer", document)] = []
    });
});

var app = builder.Build();

app.UseDefaultFiles();
app.UseStaticFiles();
app.MapStaticAssets();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI(c =>
        c.SwaggerEndpoint("/swagger/v1/swagger.json", "SkillNet API v1"));
}

if (builder.Configuration.GetValue("Https:Redirect", true)) app.UseHttpsRedirection();

app.UseCors("AllowReactApp");
app.UseMiddleware<CandidateExceptionMiddleware>();
app.UseAuthentication();
app.UseAuthorization();

app.MapControllers();
app.MapFallbackToFile("/index.html").AllowAnonymous();

app.Run();
