
USE master;
GO
IF DB_NAME(DB_ID(N'SRMS_DB')) IS NULL OR IS_SRVROLEMEMBER(N'sysadmin') <> 1
BEGIN
    RAISERROR(N'SRMS_DB does not exist, or you are not sysadmin. Script stopped.', 16, 1);
    SET NOEXEC ON;
END;
GO
DECLARE @pwd NVARCHAR(128) = N'';   -- <<< type the password here, locally only

IF SUSER_ID(N'srms_app') IS NOT NULL
    PRINT N'Login srms_app already exists. Nothing to do.';
ELSE IF @pwd = N''
    THROW 50000, N'Type a strong password in @pwd (locally, never commit it), then run again.', 1;
ELSE
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        N'CREATE LOGIN srms_app WITH PASSWORD = ' + QUOTENAME(@pwd, N'''')
      + N', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = SRMS_DB;';
    EXEC sys.sp_executesql @sql;
    PRINT N'Login srms_app created.';
END;

IF SERVERPROPERTY('IsIntegratedSecurityOnly') = 1
    PRINT N'WARNING: server is Windows-auth only. Enable Mixed Mode (SSMS > Server Properties > Security) and restart the service, or the GUI cannot log in as srms_app.';
GO
SET NOEXEC OFF;
GO