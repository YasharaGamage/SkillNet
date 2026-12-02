-- Generated from the isolated SkillNet.DemoMigrations EF Core baseline.
-- Execute the entire file as one batch. Do not select only part of it.
-- Requires a provisioning principal with database VIEW DEFINITION.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'SkillNetDemoDB'
    THROW 51000, 'Wrong database. Select SkillNetDemoDB before executing.', 1;
IF COALESCE(HAS_PERMS_BY_NAME(DB_NAME(), 'DATABASE', 'VIEW DEFINITION'), 0) <> 1
    THROW 51001, 'Database VIEW DEFINITION is required to verify the target is empty.', 1;
IF EXISTS (SELECT 1 FROM sys.tables WHERE is_ms_shipped = 0)
    THROW 51002, 'Database contains user tables; baseline was not applied.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
IF OBJECT_ID(N'[dbo].[__EFMigrationsHistory]') IS NULL
BEGIN
    CREATE TABLE [dbo].[__EFMigrationsHistory] (
        [MigrationId] nvarchar(150) NOT NULL,
        [ProductVersion] nvarchar(32) NOT NULL,
        CONSTRAINT [PK___EFMigrationsHistory] PRIMARY KEY ([MigrationId])
    );
END;


CREATE TABLE [dbo].[JobCategory] (
    [CategoryId] int NOT NULL IDENTITY,
    [Name] nvarchar(100) NOT NULL,
    [Description] nvarchar(500) NULL,
    CONSTRAINT [PK_JobCategory] PRIMARY KEY ([CategoryId])
);

CREATE TABLE [dbo].[Organization] (
    [OrganizationId] int NOT NULL IDENTITY,
    [OrganizationName] nvarchar(200) NOT NULL,
    [Industry] nvarchar(150) NULL,
    [Website] nvarchar(255) NULL,
    [Logo] nvarchar(255) NULL,
    [Address] nvarchar(500) NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    [Description] nvarchar(max) NULL,
    [CompanySize] nvarchar(50) NULL,
    [FoundedYear] int NULL,
    [ContactEmail] nvarchar(254) NULL,
    [ContactPhone] nvarchar(30) NULL,
    [LinkedInUrl] nvarchar(255) NULL,
    [City] nvarchar(100) NULL,
    [Country] nvarchar(100) NULL,
    [ApprovalStatus] nvarchar(20) NOT NULL DEFAULT N'Draft',
    [RejectionReason] nvarchar(1000) NULL,
    [SubmittedAt] datetime2 NULL,
    [ReviewedAt] datetime2 NULL,
    CONSTRAINT [PK_Organization] PRIMARY KEY ([OrganizationId])
);

CREATE TABLE [dbo].[Roles] (
    [RoleID] int NOT NULL IDENTITY,
    [RoleName] nvarchar(50) NOT NULL,
    [Description] nvarchar(500) NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    CONSTRAINT [PK_Roles] PRIMARY KEY ([RoleID])
);

CREATE TABLE [dbo].[Skills] (
    [SkillId] int NOT NULL IDENTITY,
    [SkillName] nvarchar(100) NOT NULL,
    [CreatedDate] datetime2 NOT NULL,
    CONSTRAINT [PK_Skills] PRIMARY KEY ([SkillId])
);

CREATE TABLE [dbo].[SystemConfiguration] (
    [Key] nvarchar(100) NOT NULL,
    [Value] nvarchar(max) NOT NULL,
    [Description] nvarchar(500) NULL,
    CONSTRAINT [PK_SystemConfiguration] PRIMARY KEY ([Key])
);

CREATE TABLE [dbo].[Department] (
    [DepartmentId] int NOT NULL IDENTITY,
    [OrganizationId] int NOT NULL,
    [DepartmentName] nvarchar(255) NOT NULL,
    [Description] nvarchar(500) NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    CONSTRAINT [PK_Department] PRIMARY KEY ([DepartmentId]),
    CONSTRAINT [FK_Department_Organization_OrganizationId] FOREIGN KEY ([OrganizationId]) REFERENCES [dbo].[Organization] ([OrganizationId])
);

CREATE TABLE [dbo].[Users] (
    [UserID] int NOT NULL IDENTITY,
    [Username] nvarchar(100) NULL,
    [Email] nvarchar(254) NOT NULL,
    [PasswordHash] nvarchar(255) NOT NULL,
    [FirstName] nvarchar(100) NOT NULL,
    [LastName] nvarchar(100) NOT NULL,
    [Phone] nvarchar(30) NULL,
    [Status] nvarchar(20) NOT NULL DEFAULT N'Active',
    [OrganizationId] int NULL,
    [DepartmentId] int NULL,
    [FailedLoginAttempts] int NOT NULL DEFAULT 0,
    [LockoutEnd] datetime2 NULL,
    [ResetToken] nvarchar(255) NULL,
    [ResetTokenExpiry] datetime2 NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    [UpdatedAt] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    CONSTRAINT [PK_Users] PRIMARY KEY ([UserID]),
    CONSTRAINT [FK_Users_Department_DepartmentId] FOREIGN KEY ([DepartmentId]) REFERENCES [dbo].[Department] ([DepartmentId]),
    CONSTRAINT [FK_Users_Organization_OrganizationId] FOREIGN KEY ([OrganizationId]) REFERENCES [dbo].[Organization] ([OrganizationId])
);

CREATE TABLE [dbo].[AuditLog] (
    [AuditLogId] int NOT NULL IDENTITY,
    [UserId] int NULL,
    [Action] nvarchar(100) NOT NULL,
    [Entity] nvarchar(100) NULL,
    [EntityId] int NULL,
    [OldValue] nvarchar(max) NULL,
    [NewValue] nvarchar(max) NULL,
    [Timestamp] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    [IPAddress] nvarchar(50) NULL,
    CONSTRAINT [PK_AuditLog] PRIMARY KEY ([AuditLogId]),
    CONSTRAINT [FK_AuditLog_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [dbo].[Users] ([UserID])
);

CREATE TABLE [dbo].[Candidates] (
    [UserId] int NOT NULL,
    [FirstName] nvarchar(100) NOT NULL,
    [LastName] nvarchar(100) NOT NULL,
    [PhoneNumber] nvarchar(max) NULL,
    [Location] nvarchar(max) NULL,
    [ProfessionalTitle] nvarchar(max) NULL,
    [ProfessionalSummary] nvarchar(max) NULL,
    [Education] nvarchar(max) NULL,
    [Degree] nvarchar(max) NULL,
    [University] nvarchar(max) NULL,
    [ExperienceYears] int NULL,
    [ProfileImagePath] nvarchar(max) NULL,
    [CreatedDate] datetime2 NOT NULL,
    [UpdatedDate] datetime2 NOT NULL,
    [IsProfileCompleted] bit NOT NULL,
    CONSTRAINT [PK_Candidates] PRIMARY KEY ([UserId]),
    CONSTRAINT [FK_Candidates_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [dbo].[Users] ([UserID]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[Interviewer] (
    [InterviewerId] int NOT NULL IDENTITY,
    [UserId] int NOT NULL,
    [DepartmentId] int NULL,
    [Position] nvarchar(100) NULL,
    CONSTRAINT [PK_Interviewer] PRIMARY KEY ([InterviewerId]),
    CONSTRAINT [FK_Interviewer_Department_DepartmentId] FOREIGN KEY ([DepartmentId]) REFERENCES [dbo].[Department] ([DepartmentId]),
    CONSTRAINT [FK_Interviewer_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [dbo].[Users] ([UserID])
);

CREATE TABLE [dbo].[RecruiterProfile] (
    [RecruiterProfileId] int NOT NULL IDENTITY,
    [UserId] int NOT NULL,
    [Headline] nvarchar(200) NULL,
    [Bio] nvarchar(max) NULL,
    [LinkedInUrl] nvarchar(255) NULL,
    [ExperienceYears] int NULL,
    [OrganizationId] int NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    [UpdatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT [PK_RecruiterProfile] PRIMARY KEY ([RecruiterProfileId]),
    CONSTRAINT [FK_RecruiterProfile_Organization_OrganizationId] FOREIGN KEY ([OrganizationId]) REFERENCES [dbo].[Organization] ([OrganizationId]) ON DELETE SET NULL,
    CONSTRAINT [FK_RecruiterProfile_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [dbo].[Users] ([UserID]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[RefreshTokens] (
    [TokenID] int NOT NULL IDENTITY,
    [UserID] int NOT NULL,
    [Token] nvarchar(255) NOT NULL,
    [ExpiresAt] datetime2 NOT NULL,
    [IsRevoked] bit NOT NULL DEFAULT CAST(0 AS bit),
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETUTCDATE()),
    CONSTRAINT [PK_RefreshTokens] PRIMARY KEY ([TokenID]),
    CONSTRAINT [FK_RefreshTokens_Users_UserID] FOREIGN KEY ([UserID]) REFERENCES [dbo].[Users] ([UserID]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[UserRole] (
    [RoleID] int NOT NULL,
    [UserID] int NOT NULL,
    CONSTRAINT [PK_UserRole] PRIMARY KEY ([UserID], [RoleID]),
    CONSTRAINT [FK_UserRole_Roles_RoleID] FOREIGN KEY ([RoleID]) REFERENCES [dbo].[Roles] ([RoleID]) ON DELETE CASCADE,
    CONSTRAINT [FK_UserRole_Users_UserID] FOREIGN KEY ([UserID]) REFERENCES [dbo].[Users] ([UserID]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[CandidateSkills] (
    [CandidateId] int NOT NULL,
    [SkillId] int NOT NULL,
    CONSTRAINT [PK_CandidateSkills] PRIMARY KEY ([CandidateId], [SkillId]),
    CONSTRAINT [FK_CandidateSkills_Candidates_CandidateId] FOREIGN KEY ([CandidateId]) REFERENCES [dbo].[Candidates] ([UserId]) ON DELETE CASCADE,
    CONSTRAINT [FK_CandidateSkills_Skills_SkillId] FOREIGN KEY ([SkillId]) REFERENCES [dbo].[Skills] ([SkillId]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[Resumes] (
    [ResumeId] int NOT NULL IDENTITY,
    [CandidateId] int NOT NULL,
    [FileName] nvarchar(255) NOT NULL,
    [FilePath] nvarchar(max) NOT NULL,
    [FileType] nvarchar(max) NOT NULL,
    [FileSize] bigint NOT NULL,
    [UploadedDate] datetime2 NOT NULL,
    [IsActive] bit NOT NULL,
    CONSTRAINT [PK_Resumes] PRIMARY KEY ([ResumeId]),
    CONSTRAINT [FK_Resumes_Candidates_CandidateId] FOREIGN KEY ([CandidateId]) REFERENCES [dbo].[Candidates] ([UserId]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[JobPost] (
    [JobId] int NOT NULL IDENTITY,
    [RecruiterId] int NOT NULL,
    [OrganizationId] int NULL,
    [CategoryId] int NOT NULL,
    [Title] nvarchar(200) NOT NULL,
    [Description] nvarchar(max) NOT NULL,
    [EmploymentType] nvarchar(50) NOT NULL,
    [WorkMode] nvarchar(50) NOT NULL,
    [Location] nvarchar(255) NOT NULL,
    [SalaryMin] decimal(18,2) NULL,
    [SalaryMax] decimal(18,2) NULL,
    [ExperienceLevel] nvarchar(50) NOT NULL,
    [Status] nvarchar(50) NOT NULL,
    [ApplicationDeadline] datetime2 NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    [UpdatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT [PK_JobPost] PRIMARY KEY ([JobId]),
    CONSTRAINT [FK_JobPost_JobCategory_CategoryId] FOREIGN KEY ([CategoryId]) REFERENCES [dbo].[JobCategory] ([CategoryId]) ON DELETE NO ACTION,
    CONSTRAINT [FK_JobPost_Organization_OrganizationId] FOREIGN KEY ([OrganizationId]) REFERENCES [dbo].[Organization] ([OrganizationId]) ON DELETE SET NULL,
    CONSTRAINT [FK_JobPost_RecruiterProfile_RecruiterId] FOREIGN KEY ([RecruiterId]) REFERENCES [dbo].[RecruiterProfile] ([RecruiterProfileId])
);

CREATE TABLE [dbo].[JobApplications] (
    [ApplicationId] int NOT NULL IDENTITY,
    [CandidateId] int NOT NULL,
    [JobId] int NOT NULL,
    [ResumeId] int NOT NULL,
    [AppliedDate] datetime2 NOT NULL,
    [CurrentStatus] nvarchar(50) NOT NULL,
    [CoverLetter] nvarchar(2000) NULL,
    [Source] nvarchar(100) NULL,
    [LastUpdated] datetime2 NOT NULL,
    CONSTRAINT [PK_JobApplications] PRIMARY KEY ([ApplicationId]),
    CONSTRAINT [FK_JobApplications_Candidates_CandidateId] FOREIGN KEY ([CandidateId]) REFERENCES [dbo].[Candidates] ([UserId]) ON DELETE NO ACTION,
    CONSTRAINT [FK_JobApplications_JobPost_JobId] FOREIGN KEY ([JobId]) REFERENCES [dbo].[JobPost] ([JobId]) ON DELETE NO ACTION,
    CONSTRAINT [FK_JobApplications_Resumes_ResumeId] FOREIGN KEY ([ResumeId]) REFERENCES [dbo].[Resumes] ([ResumeId]) ON DELETE NO ACTION
);

CREATE TABLE [dbo].[JobSkill] (
    [JobId] int NOT NULL,
    [SkillId] int NOT NULL,
    CONSTRAINT [PK_JobSkill] PRIMARY KEY ([JobId], [SkillId]),
    CONSTRAINT [FK_JobSkill_JobPost_JobId] FOREIGN KEY ([JobId]) REFERENCES [dbo].[JobPost] ([JobId]) ON DELETE CASCADE,
    CONSTRAINT [FK_JobSkill_Skills_SkillId] FOREIGN KEY ([SkillId]) REFERENCES [dbo].[Skills] ([SkillId]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[ApplicationStatusHistories] (
    [StatusHistoryId] int NOT NULL IDENTITY,
    [ApplicationId] int NOT NULL,
    [OldStatus] nvarchar(50) NULL,
    [NewStatus] nvarchar(50) NOT NULL,
    [ChangedBy] int NOT NULL,
    [ChangedAt] datetime2 NOT NULL,
    [Comment] nvarchar(2000) NULL,
    CONSTRAINT [PK_ApplicationStatusHistories] PRIMARY KEY ([StatusHistoryId]),
    CONSTRAINT [FK_ApplicationStatusHistories_JobApplications_ApplicationId] FOREIGN KEY ([ApplicationId]) REFERENCES [dbo].[JobApplications] ([ApplicationId]) ON DELETE CASCADE,
    CONSTRAINT [FK_ApplicationStatusHistories_Users_ChangedBy] FOREIGN KEY ([ChangedBy]) REFERENCES [dbo].[Users] ([UserID])
);

CREATE TABLE [dbo].[Interview] (
    [InterviewId] int NOT NULL IDENTITY,
    [ApplicationId] int NOT NULL,
    [InterviewType] nvarchar(100) NULL,
    [InterviewRound] int NOT NULL,
    [ScheduledDate] datetime2 NOT NULL,
    [Duration] int NOT NULL,
    [Location] nvarchar(255) NULL,
    [MeetingLink] nvarchar(max) NULL,
    [Status] nvarchar(50) NULL,
    [CreatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT [PK_Interview] PRIMARY KEY ([InterviewId]),
    CONSTRAINT [FK_Interview_JobApplications_ApplicationId] FOREIGN KEY ([ApplicationId]) REFERENCES [dbo].[JobApplications] ([ApplicationId]) ON DELETE NO ACTION
);

CREATE TABLE [dbo].[RecruiterNotes] (
    [NoteId] int NOT NULL IDENTITY,
    [ApplicationId] int NOT NULL,
    [RecruiterId] int NOT NULL,
    [Comment] nvarchar(2000) NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_RecruiterNotes] PRIMARY KEY ([NoteId]),
    CONSTRAINT [FK_RecruiterNotes_JobApplications_ApplicationId] FOREIGN KEY ([ApplicationId]) REFERENCES [dbo].[JobApplications] ([ApplicationId]) ON DELETE CASCADE,
    CONSTRAINT [FK_RecruiterNotes_RecruiterProfile_RecruiterId] FOREIGN KEY ([RecruiterId]) REFERENCES [dbo].[RecruiterProfile] ([RecruiterProfileId])
);

CREATE TABLE [dbo].[InterviewAssignment] (
    [InterviewId] int NOT NULL,
    [InterviewerId] int NOT NULL,
    [Role] nvarchar(50) NULL,
    CONSTRAINT [PK_InterviewAssignment] PRIMARY KEY ([InterviewId], [InterviewerId]),
    CONSTRAINT [FK_InterviewAssignment_Interview_InterviewId] FOREIGN KEY ([InterviewId]) REFERENCES [dbo].[Interview] ([InterviewId]) ON DELETE CASCADE,
    CONSTRAINT [FK_InterviewAssignment_Interviewer_InterviewerId] FOREIGN KEY ([InterviewerId]) REFERENCES [dbo].[Interviewer] ([InterviewerId]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[InterviewEvaluation] (
    [EvaluationId] int NOT NULL IDENTITY,
    [InterviewId] int NOT NULL,
    [InterviewerId] int NOT NULL,
    [TechnicalScore] int NOT NULL,
    [CommunicationScore] int NOT NULL,
    [ProblemSolvingScore] int NOT NULL,
    [CultureFitScore] int NOT NULL,
    [OverallScore] int NOT NULL,
    [Recommendation] nvarchar(50) NULL,
    [Comments] nvarchar(max) NULL,
    [SubmittedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT [PK_InterviewEvaluation] PRIMARY KEY ([EvaluationId]),
    CONSTRAINT [FK_InterviewEvaluation_Interview_InterviewId] FOREIGN KEY ([InterviewId]) REFERENCES [dbo].[Interview] ([InterviewId]) ON DELETE CASCADE,
    CONSTRAINT [FK_InterviewEvaluation_Interviewer_InterviewerId] FOREIGN KEY ([InterviewerId]) REFERENCES [dbo].[Interviewer] ([InterviewerId]) ON DELETE CASCADE
);

CREATE TABLE [dbo].[InterviewFeedbackHistory] (
    [HistoryId] int NOT NULL IDENTITY,
    [EvaluationId] int NOT NULL,
    [UpdatedBy] int NOT NULL,
    [OldValue] nvarchar(max) NULL,
    [NewValue] nvarchar(max) NULL,
    [UpdatedAt] datetime2 NOT NULL DEFAULT (GETDATE()),
    CONSTRAINT [PK_InterviewFeedbackHistory] PRIMARY KEY ([HistoryId]),
    CONSTRAINT [FK_InterviewFeedbackHistory_InterviewEvaluation_EvaluationId] FOREIGN KEY ([EvaluationId]) REFERENCES [dbo].[InterviewEvaluation] ([EvaluationId]) ON DELETE CASCADE
);

CREATE INDEX [IX_ApplicationStatusHistories_ApplicationId] ON [dbo].[ApplicationStatusHistories] ([ApplicationId]);

CREATE INDEX [IX_ApplicationStatusHistories_ChangedAt] ON [dbo].[ApplicationStatusHistories] ([ChangedAt]);

CREATE INDEX [IX_ApplicationStatusHistories_ChangedBy] ON [dbo].[ApplicationStatusHistories] ([ChangedBy]);

CREATE INDEX [IX_AuditLog_UserId] ON [dbo].[AuditLog] ([UserId]);

CREATE INDEX [IX_CandidateSkills_SkillId] ON [dbo].[CandidateSkills] ([SkillId]);

CREATE INDEX [IX_Department_OrganizationId] ON [dbo].[Department] ([OrganizationId]);

CREATE INDEX [IX_Interview_ApplicationId] ON [dbo].[Interview] ([ApplicationId]);

CREATE INDEX [IX_InterviewAssignment_InterviewerId] ON [dbo].[InterviewAssignment] ([InterviewerId]);

CREATE INDEX [IX_Interviewer_DepartmentId] ON [dbo].[Interviewer] ([DepartmentId]);

CREATE INDEX [IX_Interviewer_UserId] ON [dbo].[Interviewer] ([UserId]);

CREATE INDEX [IX_InterviewEvaluation_InterviewerId] ON [dbo].[InterviewEvaluation] ([InterviewerId]);

CREATE INDEX [IX_InterviewEvaluation_InterviewId] ON [dbo].[InterviewEvaluation] ([InterviewId]);

CREATE INDEX [IX_InterviewFeedbackHistory_EvaluationId] ON [dbo].[InterviewFeedbackHistory] ([EvaluationId]);

CREATE INDEX [IX_JobApplications_AppliedDate] ON [dbo].[JobApplications] ([AppliedDate]);

CREATE INDEX [IX_JobApplications_CandidateId] ON [dbo].[JobApplications] ([CandidateId]);

CREATE UNIQUE INDEX [IX_JobApplications_CandidateId_JobId] ON [dbo].[JobApplications] ([CandidateId], [JobId]);

CREATE INDEX [IX_JobApplications_CurrentStatus] ON [dbo].[JobApplications] ([CurrentStatus]);

CREATE INDEX [IX_JobApplications_JobId] ON [dbo].[JobApplications] ([JobId]);

CREATE INDEX [IX_JobApplications_ResumeId] ON [dbo].[JobApplications] ([ResumeId]);

CREATE UNIQUE INDEX [IX_JobCategory_Name] ON [dbo].[JobCategory] ([Name]);

CREATE INDEX [IX_JobPost_CategoryId] ON [dbo].[JobPost] ([CategoryId]);

CREATE INDEX [IX_JobPost_OrganizationId] ON [dbo].[JobPost] ([OrganizationId]);

CREATE INDEX [IX_JobPost_RecruiterId] ON [dbo].[JobPost] ([RecruiterId]);

CREATE INDEX [IX_JobPost_Status] ON [dbo].[JobPost] ([Status]);

CREATE INDEX [IX_JobSkill_SkillId] ON [dbo].[JobSkill] ([SkillId]);

CREATE INDEX [IX_Organization_ApprovalStatus] ON [dbo].[Organization] ([ApprovalStatus]);

CREATE INDEX [IX_RecruiterNotes_ApplicationId] ON [dbo].[RecruiterNotes] ([ApplicationId]);

CREATE INDEX [IX_RecruiterNotes_CreatedAt] ON [dbo].[RecruiterNotes] ([CreatedAt]);

CREATE INDEX [IX_RecruiterNotes_RecruiterId] ON [dbo].[RecruiterNotes] ([RecruiterId]);

CREATE INDEX [IX_RecruiterProfile_OrganizationId] ON [dbo].[RecruiterProfile] ([OrganizationId]);

CREATE UNIQUE INDEX [IX_RecruiterProfile_UserId] ON [dbo].[RecruiterProfile] ([UserId]);

CREATE UNIQUE INDEX [IX_RefreshTokens_Token] ON [dbo].[RefreshTokens] ([Token]);

CREATE INDEX [IX_RefreshTokens_UserID] ON [dbo].[RefreshTokens] ([UserID]);

CREATE INDEX [IX_Resumes_CandidateId] ON [dbo].[Resumes] ([CandidateId]);

CREATE UNIQUE INDEX [IX_Roles_RoleName] ON [dbo].[Roles] ([RoleName]);

CREATE UNIQUE INDEX [IX_Skills_SkillName] ON [dbo].[Skills] ([SkillName]);

CREATE INDEX [IX_UserRole_RoleID] ON [dbo].[UserRole] ([RoleID]);

CREATE INDEX [IX_Users_DepartmentId] ON [dbo].[Users] ([DepartmentId]);

CREATE UNIQUE INDEX [IX_Users_Email] ON [dbo].[Users] ([Email]);

CREATE INDEX [IX_Users_OrganizationId] ON [dbo].[Users] ([OrganizationId]);

INSERT INTO [dbo].[__EFMigrationsHistory] ([MigrationId], [ProductVersion])
VALUES (N'20261201062937_DemoBaseline', N'10.0.10');
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
