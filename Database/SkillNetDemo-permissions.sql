-- Execute the entire file in SkillNetDemoDB, using a provisioning identity.
-- Before execution, replace the placeholder in memory only. Do not save the password.
-- This script creates a NEW login and user; existing identities are not modified.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'SkillNetDemoDB'
    THROW 51100, 'Select SkillNetDemoDB before running this script.', 1;
DECLARE @Password nvarchar(max) = N'REPLACE_WITH_STRONG_UNIQUE_PASSWORD';
IF @Password = N'REPLACE_WITH_STRONG_UNIQUE_PASSWORD' OR LEN(@Password) < 16 OR LEN(@Password) > 128
    THROW 51101, 'Replace the password placeholder locally with a strong unique password of 16 to 128 characters.', 1;
IF SUSER_ID(N'skillnet_app') IS NOT NULL OR DATABASE_PRINCIPAL_ID(N'skillnet_app') IS NOT NULL
    THROW 51102, 'skillnet_app already exists. Inspect the existing identity and permissions manually.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId = N'20261201062937_DemoBaseline')
    THROW 51103, 'Expected demo baseline migration not found.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @CreateLogin nvarchar(max) = N'CREATE LOGIN [skillnet_app] WITH PASSWORD = '
        + QUOTENAME(@Password, '''')
        + N', CHECK_POLICY = ON, DEFAULT_DATABASE = [SkillNetDemoDB];';
    EXEC sys.sp_executesql @CreateLogin;
    CREATE USER [skillnet_app] FOR LOGIN [skillnet_app] WITH DEFAULT_SCHEMA = [dbo];

    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Users TO [skillnet_app];
    GRANT SELECT, INSERT ON OBJECT::dbo.Roles TO [skillnet_app];
    GRANT SELECT, INSERT, DELETE ON OBJECT::dbo.UserRole TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.RefreshTokens TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Organization TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Department TO [skillnet_app];
    GRANT SELECT, INSERT ON OBJECT::dbo.AuditLog TO [skillnet_app];
    GRANT SELECT, UPDATE ON OBJECT::dbo.SystemConfiguration TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Candidates TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Resumes TO [skillnet_app];
    GRANT SELECT ON OBJECT::dbo.Skills TO [skillnet_app];
    GRANT SELECT, INSERT, DELETE ON OBJECT::dbo.CandidateSkills TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.RecruiterProfile TO [skillnet_app];
    GRANT SELECT ON OBJECT::dbo.JobCategory TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.JobPost TO [skillnet_app];
    GRANT SELECT, INSERT, DELETE ON OBJECT::dbo.JobSkill TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.JobApplications TO [skillnet_app];
    GRANT SELECT, INSERT ON OBJECT::dbo.ApplicationStatusHistories TO [skillnet_app];
    GRANT SELECT, INSERT ON OBJECT::dbo.RecruiterNotes TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Interview TO [skillnet_app];
    GRANT SELECT ON OBJECT::dbo.Interviewer TO [skillnet_app];
    GRANT SELECT, INSERT ON OBJECT::dbo.InterviewAssignment TO [skillnet_app];
    GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.InterviewEvaluation TO [skillnet_app];
    GRANT INSERT ON OBJECT::dbo.InterviewFeedbackHistory TO [skillnet_app];
    SET @Password = NULL;
    SET @CreateLogin = NULL;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET @Password = NULL;
    THROW;
END CATCH;
