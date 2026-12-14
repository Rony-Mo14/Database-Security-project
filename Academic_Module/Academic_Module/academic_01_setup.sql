/* =====================================================================
   SRMS - Academic Module (Member 3)
   File 1 of 4 : academic_01_setup.sql

   Run AFTER Member 2's files (tables, INSERT, setup, procedures, roles_permissions).
   Safe to re-run.

   What it does
   1. Adds the new permission codes to ROLE_PERMISSION.
   2. Creates the AES-256 key objects (only if they do not exist yet).
   3. Encrypts the legacy placeholder values in GRADES / STUDENT.
   4. Re-seeds ENROLLMENT if it is empty (INSERT.sql deletes it by mistake).
   ===================================================================== */
USE SRMS_DB;
GO

IF DB_NAME() <> N'SRMS_DB'
   OR OBJECT_ID(N'dbo.usp_CheckAccess', N'P') IS NULL
   OR OBJECT_ID(N'dbo.usp_Audit', N'P') IS NULL
   OR OBJECT_ID(N'dbo.fn_IsAssignedToCourse', N'FN') IS NULL
   OR OBJECT_ID(N'dbo.ROLE_PERMISSION', N'U') IS NULL
   OR OBJECT_ID(N'dbo.DATA_CLASSIFICATION', N'U') IS NULL
BEGIN
    RAISERROR(N'Wrong database, or Member 2 files (setup.sql / procedures.sql) were not run. Script stopped.', 16, 1);
    SET NOEXEC ON;
END;
GO

SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------
   1. Permission codes
   --------------------------------------------------------------------- */
DECLARE @New TABLE (Role NVARCHAR(20), PermissionCode NVARCHAR(50));

INSERT INTO @New (Role, PermissionCode)
VALUES
-- courses
(N'Admin',      N'MANAGE_COURSES'),
(N'Admin',      N'VIEW_COURSE_DETAILS'),
(N'Instructor', N'VIEW_COURSE_DETAILS'),
(N'TA',         N'VIEW_COURSE_DETAILS'),
(N'Student',    N'VIEW_COURSE_DETAILS'),
-- students
(N'Admin',      N'MANAGE_STUDENTS'),
(N'Admin',      N'VIEW_ASSIGNED_STUDENTS'),
(N'Instructor', N'VIEW_ASSIGNED_STUDENTS'),
-- instructors
(N'Admin',      N'MANAGE_INSTRUCTORS'),
(N'Admin',      N'VIEW_INSTRUCTORS'),
(N'Instructor', N'VIEW_INSTRUCTORS'),
(N'TA',         N'VIEW_INSTRUCTORS'),
(N'Student',    N'VIEW_INSTRUCTORS'),
-- enrollment and teaching assignment
(N'Admin',      N'MANAGE_ENROLLMENT'),
(N'Admin',      N'MANAGE_ASSIGNMENTS'),
-- grades
(N'Admin',      N'PUBLISH_GRADES'),
(N'Instructor', N'PUBLISH_GRADES');

INSERT INTO dbo.ROLE_PERMISSION (Role, PermissionCode)
SELECT N.Role, N.PermissionCode
FROM @New N
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.ROLE_PERMISSION RP
    WHERE RP.Role = N.Role
      AND RP.PermissionCode = N.PermissionCode
);

PRINT N'Permission codes ready.';
GO

/* ---------------------------------------------------------------------
   2. Encryption objects (AES-256 symmetric key protected by a certificate)

   Names used by EVERY academic procedure:
       certificate   : SRMS_Cert
       symmetric key : SRMS_AES_Key
   If Member 5 already created different names, either rename here and in
   academic_02_procedures.sql (find/replace) or create these names too.

   The master-key password is NOT stored in the repo: type it locally in
   the line below, run the file, then put the line back to empty.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'##MS_DatabaseMasterKey##')
BEGIN
    DECLARE @MasterPwd NVARCHAR(128) = N'';

    IF LEN(@MasterPwd) < 8
        THROW 50001, N'No database master key exists. Type a strong password in @MasterPwd (locally, never commit it) and run again.', 1;

    DECLARE @sql NVARCHAR(400) =
        N'CREATE MASTER KEY ENCRYPTION BY PASSWORD = ' + QUOTENAME(@MasterPwd, N'''') + N';';
    EXEC (@sql);
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = N'SRMS_Cert')
    CREATE CERTIFICATE SRMS_Cert
        WITH SUBJECT = N'SRMS data protection certificate';
GO

IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'SRMS_AES_Key')
    CREATE SYMMETRIC KEY SRMS_AES_Key
        WITH ALGORITHM = AES_256
        ENCRYPTION BY CERTIFICATE SRMS_Cert;
GO

/* ---------------------------------------------------------------------
   3. Encrypt legacy placeholder data
      INSERT.sql stored grades as raw 1-byte values (0x41 = 'A').
      Only rows shorter than 5 bytes are touched, so anything already
      encrypted (by us or by Member 5) is never overwritten.
   --------------------------------------------------------------------- */
OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

UPDATE dbo.GRADES
SET GradeValue_Enc = EncryptByKey
    (
        Key_GUID(N'SRMS_AES_Key'),
        CONVERT(NVARCHAR(10), CONVERT(VARCHAR(10), GradeValue_Enc))
    )
WHERE DATALENGTH(GradeValue_Enc) < 5;

UPDATE dbo.STUDENT
SET StudentID_Enc = EncryptByKey
    (
        Key_GUID(N'SRMS_AES_Key'),
        CONVERT(NVARCHAR(20), StudentID)
    )
WHERE StudentID_Enc IS NULL;

CLOSE SYMMETRIC KEY SRMS_AES_Key;

PRINT N'Legacy grades / student ids encrypted.';
GO

/* ---------------------------------------------------------------------
   4. ENROLLMENT re-seed
      INSERT.sql inserts 20 enrollments and then runs DELETE FROM ENROLLMENT,
      so the table is empty after a normal install. (Report to Member 1.)
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.ENROLLMENT)
BEGIN
    INSERT INTO dbo.ENROLLMENT (StudentID, CourseID)
    SELECT V.StudentID, V.CourseID
    FROM (VALUES
        (1,1),(1,2),(2,1),(2,3),(3,2),(3,4),(4,1),(4,5),(5,3),(5,6),
        (6,2),(6,5),(7,4),(7,6),(8,1),(8,2),(9,3),(9,5),(10,4),(10,6)
    ) AS V(StudentID, CourseID)
    WHERE EXISTS (SELECT 1 FROM dbo.STUDENT S WHERE S.StudentID = V.StudentID)
      AND EXISTS (SELECT 1 FROM dbo.COURSE C WHERE C.CourseID = V.CourseID);

    PRINT N'ENROLLMENT was empty: sample enrollments re-inserted.';
END;
GO

SET NOEXEC OFF;
GO

SELECT
    (SELECT COUNT(*) FROM dbo.ROLE_PERMISSION) AS PermissionRows,
    (SELECT COUNT(*) FROM dbo.ENROLLMENT)      AS Enrollments,
    (SELECT COUNT(*) FROM dbo.GRADES WHERE DATALENGTH(GradeValue_Enc) < 5) AS LegacyGradesLeft_ShouldBe0;
GO
