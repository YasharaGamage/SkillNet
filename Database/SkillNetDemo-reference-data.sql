-- Run as a provisioning identity, with SkillNetDemoDB selected, as one batch.
-- Insert missing reference data only. Existing rows are never updated or deleted.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'SkillNetDemoDB'
    THROW 51200, 'Select SkillNetDemoDB before running this script.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId = N'20261201062937_DemoBaseline')
    THROW 51201, 'Expected demo baseline migration not found.', 1;
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @Roles table (Name nvarchar(50) PRIMARY KEY);
    INSERT @Roles (Name) VALUES (N'Candidate'), (N'Recruiter'), (N'HiringManager'), (N'Admin');
    INSERT dbo.Roles (RoleName)
    SELECT r.Name FROM @Roles r
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Roles t WITH (UPDLOCK, HOLDLOCK) WHERE t.RoleName = r.Name);

    DECLARE @Skills table (Name nvarchar(100) PRIMARY KEY);
    INSERT @Skills (Name) VALUES
        (N'C#'), (N'Java'), (N'JavaScript'), (N'TypeScript'), (N'Python'), (N'SQL'),
        (N'ASP.NET Core'), (N'React'), (N'Angular'), (N'Node.js'), (N'Git'),
        (N'REST APIs'), (N'Docker'), (N'Azure'), (N'AWS'), (N'UI/UX Design'),
        (N'Project Management'), (N'Communication'), (N'Leadership'), (N'Data Analysis');
    INSERT dbo.Skills (SkillName, CreatedDate)
    SELECT s.Name, SYSUTCDATETIME() FROM @Skills s
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Skills t WITH (UPDLOCK, HOLDLOCK) WHERE t.SkillName = s.Name);

    DECLARE @Categories table (Name nvarchar(100) PRIMARY KEY, Description nvarchar(500));
    INSERT @Categories (Name, Description) VALUES
        (N'Information Technology', N'Software, hardware, and IT infrastructure roles'),
        (N'Finance & Accounting', N'Finance, accounting, and banking roles'),
        (N'Marketing & Sales', N'Marketing, advertising, and sales roles'),
        (N'Human Resources', N'HR, recruitment, and people operations roles'),
        (N'Engineering', N'Civil, mechanical, and electrical engineering roles'),
        (N'Design & Creative', N'UI/UX, graphic design, and creative roles'),
        (N'Healthcare', N'Medical, nursing, and healthcare administration roles'),
        (N'Education', N'Teaching, training, and academic roles'),
        (N'Operations & Logistics', N'Supply chain, logistics, and operations roles'),
        (N'Legal & Compliance', N'Legal, compliance, and regulatory roles');
    INSERT dbo.JobCategory (Name, Description)
    SELECT c.Name, c.Description FROM @Categories c
    WHERE NOT EXISTS (SELECT 1 FROM dbo.JobCategory t WITH (UPDLOCK, HOLDLOCK) WHERE t.Name = c.Name);

    -- These settings populate the admin screen; enforcement varies by feature.
    DECLARE @Settings table ([Key] nvarchar(100) PRIMARY KEY, [Value] nvarchar(max), Description nvarchar(500));
    INSERT @Settings ([Key], [Value], Description) VALUES
        (N'ResumeMaxSize', N'10MB', N'Maximum allowed resume size; configured separately in ResumeStorage'),
        (N'InterviewReminderHours', N'24', N'Intended interview reminder lead time'),
        (N'AllowMultipleApplications', N'False', N'Application policy setting');
    INSERT dbo.SystemConfiguration ([Key], [Value], Description)
    SELECT s.[Key], s.[Value], s.Description FROM @Settings s
    WHERE NOT EXISTS (SELECT 1 FROM dbo.SystemConfiguration t WITH (UPDLOCK, HOLDLOCK) WHERE t.[Key] = s.[Key]);
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
