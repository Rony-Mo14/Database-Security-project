/* =====================================================================
   SRMS - Academic Module (Member 3)
   File 2 of 4 : academic_02_procedures.sql
   Run after academic_01_setup.sql. Safe to re-run (CREATE OR ALTER).

   Rules followed (see Member 2's README):
   - dbo schema, usp_ prefix, NO dynamic SQL
   - first statement after SET NOCOUNT ON is usp_CheckAccess
   - procedures that touch encrypted columns use WITH EXECUTE AS OWNER
     (OPEN SYMMETRIC KEY is not covered by ownership chaining)

   Error numbers used here (Member 2 uses 50000-50010):
     50020 not found (course)       50021 outside your course scope
     50022 invalid input            50023 not found (other records)
     50024 duplicate / conflict     50025 record is still referenced
     50026 encryption key missing
   ===================================================================== */
USE SRMS_DB;
GO

IF DB_NAME() <> N'SRMS_DB'
   OR OBJECT_ID(N'dbo.usp_CheckAccess', N'P') IS NULL
   OR OBJECT_ID(N'dbo.usp_Audit', N'P') IS NULL
   OR NOT EXISTS (SELECT 1 FROM dbo.ROLE_PERMISSION WHERE PermissionCode = N'MANAGE_COURSES')
BEGIN
    RAISERROR(N'Wrong database, or academic_01_setup.sql was not run. Script stopped.', 16, 1);
    SET NOEXEC ON;
END;
GO

/* =====================================================================
   A. Shared helpers (not callable by any role - see academic_03)
   ===================================================================== */

CREATE OR ALTER FUNCTION dbo.fn_Acad_InCourseScope
(
    @UserID INT,
    @Role NVARCHAR(20),
    @CourseID INT,
    @AllowStudent BIT
)
RETURNS BIT
AS
BEGIN
    RETURN CASE
        WHEN @Role = N'Admin' THEN 1
        WHEN @Role IN (N'Instructor', N'TA')
             AND EXISTS (SELECT 1 FROM dbo.TEACHING_ASSIGNMENT T
                         WHERE T.UserID = @UserID AND T.CourseID = @CourseID) THEN 1
        WHEN @Role = N'Student' AND @AllowStudent = 1
             AND EXISTS (SELECT 1
                         FROM dbo.ENROLLMENT E
                         INNER JOIN dbo.USERS U ON U.StudentID = E.StudentID
                         WHERE U.UserID = @UserID AND E.CourseID = @CourseID) THEN 1
        ELSE 0
    END;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_Acad_CanSeeStudent
(
    @UserID INT,
    @Role NVARCHAR(20),
    @StudentID INT
)
RETURNS BIT
AS
BEGIN
    RETURN CASE
        WHEN @Role = N'Admin' THEN 1
        WHEN @Role IN (N'Instructor', N'TA')
             AND EXISTS (SELECT 1
                         FROM dbo.ENROLLMENT E
                         INNER JOIN dbo.TEACHING_ASSIGNMENT T ON T.CourseID = E.CourseID
                         WHERE E.StudentID = @StudentID AND T.UserID = @UserID) THEN 1
        ELSE 0
    END;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Acad_AssertCourseScope
    @UserID INT,
    @Role NVARCHAR(20),
    @CourseID INT,
    @AllowStudent BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    IF @CourseID IS NULL
       OR NOT EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @CourseID)
        THROW 50020, N'Course not found.', 1;

    IF dbo.fn_Acad_InCourseScope(@UserID, @Role, @CourseID, @AllowStudent) = 1
        RETURN;

    DECLARE @why NVARCHAR(200) = N'Out of course scope: CourseID=' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @UserID, N'COURSE_SCOPE', N'COURSE', N'Denied', @why;

    THROW 50021, N'You are not authorized for this course.', 1;
END;
GO

/* =====================================================================
   B. COURSE module
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Course_ListPublic
    @SessionToken UNIQUEIDENTIFIER,
    @Search NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_PUBLIC_COURSES';

    DECLARE @Pat NVARCHAR(220) = NULL;
    SET @Search = NULLIF(LTRIM(RTRIM(@Search)), N'');
    IF @Search IS NOT NULL
        SET @Pat = N'%' + REPLACE(REPLACE(REPLACE(@Search, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';

    SELECT CourseID, CourseName, PublicInfo
    FROM dbo.COURSE
    WHERE @Pat IS NULL
       OR CourseName LIKE @Pat
       OR PublicInfo LIKE @Pat
    ORDER BY CourseName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Course_ListMine
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_COURSE_DETAILS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    SELECT C.CourseID, C.CourseName, C.PublicInfo
    FROM dbo.COURSE C
    WHERE dbo.fn_Acad_InCourseScope(@Me, @MyRole, C.CourseID, 1) = 1
    ORDER BY C.CourseName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Course_GetDetails
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_COURSE_DETAILS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 1;

    SELECT
        C.CourseID,
        C.CourseName,
        C.Description,
        C.PublicInfo,
        (SELECT COUNT(*) FROM dbo.ENROLLMENT E WHERE E.CourseID = C.CourseID) AS EnrolledCount
    FROM dbo.COURSE C
    WHERE C.CourseID = @CourseID;

    SELECT
        U.UserID,
        U.Username,
        U.Role,
        I.FullName AS InstructorName
    FROM dbo.TEACHING_ASSIGNMENT T
    INNER JOIN dbo.USERS U ON U.UserID = T.UserID
    LEFT JOIN dbo.INSTRUCTOR I ON I.InstructorID = U.InstructorID
    WHERE T.CourseID = @CourseID
    ORDER BY U.Role, U.Username;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Course_Create
    @SessionToken UNIQUEIDENTIFIER,
    @CourseName NVARCHAR(100),
    @Description NVARCHAR(MAX) = NULL,
    @PublicInfo NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_COURSES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    SET @CourseName = LTRIM(RTRIM(COALESCE(@CourseName, N'')));
    IF LEN(@CourseName) = 0
        THROW 50022, N'Course name is required.', 1;

    IF EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseName = @CourseName)
        THROW 50024, N'A course with this name already exists.', 1;

    DECLARE @New INT;

    BEGIN TRANSACTION;

    SELECT @New = ISNULL(MAX(CourseID), 0) + 1
    FROM dbo.COURSE WITH (UPDLOCK, HOLDLOCK);

    INSERT INTO dbo.COURSE (CourseID, CourseName, Description, PublicInfo)
    VALUES (@New, @CourseName, @Description, @PublicInfo);

    COMMIT TRANSACTION;

    DECLARE @why NVARCHAR(200) = N'Created course ' + CONVERT(NVARCHAR(12), @New);
    EXEC dbo.usp_Audit @Me, N'CREATE_COURSE', N'COURSE', N'Allowed', @why;

    SELECT @New AS NewCourseID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Course_Update
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT,
    @CourseName NVARCHAR(100) = NULL,
    @Description NVARCHAR(MAX) = NULL,
    @PublicInfo NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_COURSES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @CourseID)
        THROW 50020, N'Course not found.', 1;

    SET @CourseName = NULLIF(LTRIM(RTRIM(@CourseName)), N'');

    IF @CourseName IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseName = @CourseName AND CourseID <> @CourseID)
        THROW 50024, N'A course with this name already exists.', 1;

    UPDATE dbo.COURSE
    SET CourseName  = COALESCE(@CourseName, CourseName),
        Description = COALESCE(@Description, Description),
        PublicInfo  = COALESCE(@PublicInfo, PublicInfo)
    WHERE CourseID = @CourseID;

    DECLARE @why NVARCHAR(200) = N'Updated course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'UPDATE_COURSE', N'COURSE', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Course_Delete
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_COURSES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @CourseID)
        THROW 50020, N'Course not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE CourseID = @CourseID)
       OR EXISTS (SELECT 1 FROM dbo.TEACHING_ASSIGNMENT WHERE CourseID = @CourseID)
       OR EXISTS (SELECT 1 FROM dbo.GRADES WHERE CourseID = @CourseID)
       OR EXISTS (SELECT 1 FROM dbo.ATTENDANCE WHERE CourseID = @CourseID)
        THROW 50025, N'Course still has enrollments, assignments, grades or attendance. Remove them first.', 1;

    DELETE FROM dbo.COURSE WHERE CourseID = @CourseID;

    DECLARE @why NVARCHAR(200) = N'Deleted course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'DELETE_COURSE', N'COURSE', N'Allowed', @why;
END;
GO

/* =====================================================================
   C. STUDENT module
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Student_Create
    @SessionToken UNIQUEIDENTIFIER,
    @FullName NVARCHAR(100),
    @Email NVARCHAR(100),
    @DOB DATE,
    @Department NVARCHAR(50),
    @ClearanceLevel INT = 2,
    @Phone NVARCHAR(20) = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    SET @FullName   = LTRIM(RTRIM(COALESCE(@FullName, N'')));
    SET @Email      = LTRIM(RTRIM(COALESCE(@Email, N'')));
    SET @Department = LTRIM(RTRIM(COALESCE(@Department, N'')));
    SET @Phone      = NULLIF(LTRIM(RTRIM(@Phone)), N'');

    IF LEN(@FullName) = 0 OR LEN(@Department) = 0
        THROW 50022, N'Full name and department are required.', 1;

    IF @Email NOT LIKE N'%_@_%._%' OR @Email LIKE N'% %'
        THROW 50022, N'Email format is invalid.', 1;

    IF @DOB IS NULL OR @DOB >= CAST(GETDATE() AS DATE) OR @DOB < '1900-01-01'
        THROW 50022, N'Date of birth is invalid.', 1;

    IF @ClearanceLevel IS NULL OR @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50022, N'ClearanceLevel must be between 1 and 4.', 1;

    IF @Phone IS NOT NULL
       AND (LEN(@Phone) NOT BETWEEN 7 AND 20 OR @Phone LIKE N'%[^0-9+ -]%')
        THROW 50022, N'Phone number format is invalid.', 1;

    IF EXISTS (SELECT 1 FROM dbo.STUDENT WHERE Email = @Email)
        THROW 50024, N'A student with this email already exists.', 1;

    IF Key_GUID(N'SRMS_AES_Key') IS NULL
        THROW 50026, N'Encryption key SRMS_AES_Key is not configured.', 1;

    DECLARE @New INT;

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        BEGIN TRANSACTION;

        SELECT @New = ISNULL(MAX(StudentID), 0) + 1
        FROM dbo.STUDENT WITH (UPDLOCK, HOLDLOCK);

        INSERT INTO dbo.STUDENT
            (StudentID, StudentID_Enc, FullName, Email, Phone_Enc, DOB, Department, ClearanceLevel)
        VALUES
        (
            @New,
            EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), @New)),
            @FullName,
            @Email,
            CASE WHEN @Phone IS NULL THEN NULL
                 ELSE EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Phone) END,
            @DOB,
            @Department,
            @ClearanceLevel
        );

        COMMIT TRANSACTION;
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) = N'Created student ' + CONVERT(NVARCHAR(12), @New);
    EXEC dbo.usp_Audit @Me, N'CREATE_STUDENT', N'STUDENT', N'Allowed', @why;

    SELECT @New AS NewStudentID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Student_Update
    @SessionToken UNIQUEIDENTIFIER,
    @StudentID INT,
    @FullName NVARCHAR(100) = NULL,
    @Email NVARCHAR(100) = NULL,
    @DOB DATE = NULL,
    @Department NVARCHAR(50) = NULL,
    @ClearanceLevel INT = NULL,
    @Phone NVARCHAR(20) = NULL      -- NULL = keep, empty string = clear
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT WHERE StudentID = @StudentID)
        THROW 50023, N'Student not found.', 1;

    SET @FullName   = NULLIF(LTRIM(RTRIM(@FullName)), N'');
    SET @Email      = NULLIF(LTRIM(RTRIM(@Email)), N'');
    SET @Department = NULLIF(LTRIM(RTRIM(@Department)), N'');
    SET @Phone      = LTRIM(RTRIM(@Phone));

    IF @Email IS NOT NULL AND (@Email NOT LIKE N'%_@_%._%' OR @Email LIKE N'% %')
        THROW 50022, N'Email format is invalid.', 1;

    IF @Email IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.STUDENT WHERE Email = @Email AND StudentID <> @StudentID)
        THROW 50024, N'A student with this email already exists.', 1;

    IF @DOB IS NOT NULL AND (@DOB >= CAST(GETDATE() AS DATE) OR @DOB < '1900-01-01')
        THROW 50022, N'Date of birth is invalid.', 1;

    IF @ClearanceLevel IS NOT NULL AND @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50022, N'ClearanceLevel must be between 1 and 4.', 1;

    IF @Phone IS NOT NULL AND LEN(@Phone) > 0
       AND (LEN(@Phone) NOT BETWEEN 7 AND 20 OR @Phone LIKE N'%[^0-9+ -]%')
        THROW 50022, N'Phone number format is invalid.', 1;

    IF @Phone IS NOT NULL AND LEN(@Phone) > 0 AND Key_GUID(N'SRMS_AES_Key') IS NULL
        THROW 50026, N'Encryption key SRMS_AES_Key is not configured.', 1;

    BEGIN TRY
        IF @Phone IS NOT NULL AND LEN(@Phone) > 0
            OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        UPDATE dbo.STUDENT
        SET FullName       = COALESCE(@FullName, FullName),
            Email          = COALESCE(@Email, Email),
            DOB            = COALESCE(@DOB, DOB),
            Department     = COALESCE(@Department, Department),
            ClearanceLevel = COALESCE(@ClearanceLevel, ClearanceLevel),
            Phone_Enc      = CASE
                                WHEN @Phone IS NULL THEN Phone_Enc
                                WHEN LEN(@Phone) = 0 THEN NULL
                                ELSE EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @Phone)
                             END
        WHERE StudentID = @StudentID;

        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) = N'Updated student ' + CONVERT(NVARCHAR(12), @StudentID);
    EXEC dbo.usp_Audit @Me, N'UPDATE_STUDENT', N'STUDENT', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Student_Delete
    @SessionToken UNIQUEIDENTIFIER,
    @StudentID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT WHERE StudentID = @StudentID)
        THROW 50023, N'Student not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE StudentID = @StudentID)
       OR EXISTS (SELECT 1 FROM dbo.GRADES WHERE StudentID = @StudentID)
       OR EXISTS (SELECT 1 FROM dbo.ATTENDANCE WHERE StudentID = @StudentID)
       OR EXISTS (SELECT 1 FROM dbo.USERS WHERE StudentID = @StudentID)
        THROW 50025, N'Student still has enrollments, grades, attendance or a user account. Remove them first.', 1;

    DELETE FROM dbo.STUDENT WHERE StudentID = @StudentID;

    DECLARE @why NVARCHAR(200) = N'Deleted student ' + CONVERT(NVARCHAR(12), @StudentID);
    EXEC dbo.usp_Audit @Me, N'DELETE_STUDENT', N'STUDENT', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Student_GetMyProfile
    @SessionToken UNIQUEIDENTIFIER
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_OWN_PROFILE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @StudentID INT;
    SELECT @StudentID = StudentID FROM dbo.USERS WHERE UserID = @Me;

    IF @StudentID IS NULL
        THROW 50023, N'No student profile is linked to this account.', 1;

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        SELECT
            S.StudentID,
            S.FullName,
            S.Email,
            S.DOB,
            S.Department,
            CONVERT(NVARCHAR(20), DecryptByKey(S.Phone_Enc)) AS Phone
        FROM dbo.STUDENT S
        WHERE S.StudentID = @StudentID;

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Student_Get
    @SessionToken UNIQUEIDENTIFIER,
    @StudentID INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ASSIGNED_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'STUDENT';
    IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT WHERE StudentID = @StudentID)
        THROW 50023, N'Student not found.', 1;

    IF dbo.fn_Acad_CanSeeStudent(@Me, @MyRole, @StudentID) = 0
    BEGIN
        DECLARE @deny NVARCHAR(200) = N'Student outside scope: ' + CONVERT(NVARCHAR(12), @StudentID);
        EXEC dbo.usp_Audit @Me, N'VIEW_STUDENT', N'STUDENT', N'Denied', @deny;
        THROW 50021, N'This student is not in one of your courses.', 1;
    END;

    -- Phone and clearance are Admin-only; everybody else gets NULL.
    BEGIN TRY
        IF @MyRole = N'Admin'
            OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        SELECT
            S.StudentID,
            S.FullName,
            S.Email,
            S.DOB,
            S.Department,
            CASE WHEN @MyRole = N'Admin' THEN S.ClearanceLevel END AS ClearanceLevel,
            CASE WHEN @MyRole = N'Admin'
                 THEN CONVERT(NVARCHAR(20), DecryptByKey(S.Phone_Enc)) END AS Phone
        FROM dbo.STUDENT S
        WHERE S.StudentID = @StudentID;

        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Student_Search
    @SessionToken UNIQUEIDENTIFIER,
    @Search NVARCHAR(100) = NULL,        -- name or email fragment
    @Department NVARCHAR(50) = NULL,
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ASSIGNED_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'STUDENT';
    IF @CourseID IS NOT NULL
        EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    DECLARE @Pat NVARCHAR(220) = NULL;
    SET @Search = NULLIF(LTRIM(RTRIM(@Search)), N'');
    SET @Department = NULLIF(LTRIM(RTRIM(@Department)), N'');
    IF @Search IS NOT NULL
        SET @Pat = N'%' + REPLACE(REPLACE(REPLACE(@Search, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';

    SELECT
        S.StudentID,
        S.FullName,
        S.Email,
        S.Department,
        CASE WHEN @MyRole = N'Admin' THEN S.ClearanceLevel END AS ClearanceLevel
    FROM dbo.STUDENT S
    WHERE dbo.fn_Acad_CanSeeStudent(@Me, @MyRole, S.StudentID) = 1
      AND (@Pat IS NULL OR S.FullName LIKE @Pat OR S.Email LIKE @Pat)
      AND (@Department IS NULL OR S.Department = @Department)
      AND (@CourseID IS NULL
           OR EXISTS (SELECT 1 FROM dbo.ENROLLMENT E
                      WHERE E.StudentID = S.StudentID AND E.CourseID = @CourseID))
    ORDER BY S.FullName;
END;
GO

/* =====================================================================
   D. INSTRUCTOR module
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_Create
    @SessionToken UNIQUEIDENTIFIER,
    @FullName NVARCHAR(100),
    @Email NVARCHAR(100),
    @ClearanceLevel INT = 3
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_INSTRUCTORS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    SET @FullName = LTRIM(RTRIM(COALESCE(@FullName, N'')));
    SET @Email    = LTRIM(RTRIM(COALESCE(@Email, N'')));

    IF LEN(@FullName) = 0
        THROW 50022, N'Full name is required.', 1;

    IF @Email NOT LIKE N'%_@_%._%' OR @Email LIKE N'% %'
        THROW 50022, N'Email format is invalid.', 1;

    IF @ClearanceLevel IS NULL OR @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50022, N'ClearanceLevel must be between 1 and 4.', 1;

    IF EXISTS (SELECT 1 FROM dbo.INSTRUCTOR WHERE Email = @Email)
        THROW 50024, N'An instructor with this email already exists.', 1;

    DECLARE @New INT;

    BEGIN TRANSACTION;

    SELECT @New = ISNULL(MAX(InstructorID), 0) + 1
    FROM dbo.INSTRUCTOR WITH (UPDLOCK, HOLDLOCK);

    INSERT INTO dbo.INSTRUCTOR (InstructorID, FullName, Email, ClearanceLevel)
    VALUES (@New, @FullName, @Email, @ClearanceLevel);

    COMMIT TRANSACTION;

    DECLARE @why NVARCHAR(200) = N'Created instructor ' + CONVERT(NVARCHAR(12), @New);
    EXEC dbo.usp_Audit @Me, N'CREATE_INSTRUCTOR', N'INSTRUCTOR', N'Allowed', @why;

    SELECT @New AS NewInstructorID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_Update
    @SessionToken UNIQUEIDENTIFIER,
    @InstructorID INT,
    @FullName NVARCHAR(100) = NULL,
    @Email NVARCHAR(100) = NULL,
    @ClearanceLevel INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_INSTRUCTORS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.INSTRUCTOR WHERE InstructorID = @InstructorID)
        THROW 50023, N'Instructor not found.', 1;

    SET @FullName = NULLIF(LTRIM(RTRIM(@FullName)), N'');
    SET @Email    = NULLIF(LTRIM(RTRIM(@Email)), N'');

    IF @Email IS NOT NULL AND (@Email NOT LIKE N'%_@_%._%' OR @Email LIKE N'% %')
        THROW 50022, N'Email format is invalid.', 1;

    IF @Email IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.INSTRUCTOR WHERE Email = @Email AND InstructorID <> @InstructorID)
        THROW 50024, N'An instructor with this email already exists.', 1;

    IF @ClearanceLevel IS NOT NULL AND @ClearanceLevel NOT BETWEEN 1 AND 4
        THROW 50022, N'ClearanceLevel must be between 1 and 4.', 1;

    UPDATE dbo.INSTRUCTOR
    SET FullName       = COALESCE(@FullName, FullName),
        Email          = COALESCE(@Email, Email),
        ClearanceLevel = COALESCE(@ClearanceLevel, ClearanceLevel)
    WHERE InstructorID = @InstructorID;

    DECLARE @why NVARCHAR(200) = N'Updated instructor ' + CONVERT(NVARCHAR(12), @InstructorID);
    EXEC dbo.usp_Audit @Me, N'UPDATE_INSTRUCTOR', N'INSTRUCTOR', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_Delete
    @SessionToken UNIQUEIDENTIFIER,
    @InstructorID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_INSTRUCTORS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.INSTRUCTOR WHERE InstructorID = @InstructorID)
        THROW 50023, N'Instructor not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.USERS WHERE InstructorID = @InstructorID)
        THROW 50025, N'Instructor is linked to a user account. Remove the link first.', 1;

    DELETE FROM dbo.INSTRUCTOR WHERE InstructorID = @InstructorID;

    DECLARE @why NVARCHAR(200) = N'Deleted instructor ' + CONVERT(NVARCHAR(12), @InstructorID);
    EXEC dbo.usp_Audit @Me, N'DELETE_INSTRUCTOR', N'INSTRUCTOR', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_List
    @SessionToken UNIQUEIDENTIFIER,
    @Search NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_INSTRUCTORS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'INSTRUCTOR';
    DECLARE @Pat NVARCHAR(220) = NULL;
    SET @Search = NULLIF(LTRIM(RTRIM(@Search)), N'');
    IF @Search IS NOT NULL
        SET @Pat = N'%' + REPLACE(REPLACE(REPLACE(@Search, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';

    SELECT
        I.InstructorID,
        I.FullName,
        I.Email,
        CASE WHEN @MyRole = N'Admin' THEN I.ClearanceLevel END AS ClearanceLevel
    FROM dbo.INSTRUCTOR I
    WHERE @Pat IS NULL OR I.FullName LIKE @Pat OR I.Email LIKE @Pat
    ORDER BY I.FullName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_GetMyProfile
    @SessionToken UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_OWN_PROFILE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @InstructorID INT;
    SELECT @InstructorID = InstructorID FROM dbo.USERS WHERE UserID = @Me;

    IF @InstructorID IS NULL
        THROW 50023, N'No instructor profile is linked to this account.', 1;

    SELECT I.InstructorID, I.FullName, I.Email
    FROM dbo.INSTRUCTOR I
    WHERE I.InstructorID = @InstructorID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Instructor_UpdateMyProfile
    @SessionToken UNIQUEIDENTIFIER,
    @FullName NVARCHAR(100) = NULL,
    @Email NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_OWN_PROFILE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @InstructorID INT;
    SELECT @InstructorID = InstructorID FROM dbo.USERS WHERE UserID = @Me;

    IF @InstructorID IS NULL
        THROW 50023, N'No instructor profile is linked to this account.', 1;

    SET @FullName = NULLIF(LTRIM(RTRIM(@FullName)), N'');
    SET @Email    = NULLIF(LTRIM(RTRIM(@Email)), N'');

    IF @Email IS NOT NULL AND (@Email NOT LIKE N'%_@_%._%' OR @Email LIKE N'% %')
        THROW 50022, N'Email format is invalid.', 1;

    IF @Email IS NOT NULL
       AND EXISTS (SELECT 1 FROM dbo.INSTRUCTOR WHERE Email = @Email AND InstructorID <> @InstructorID)
        THROW 50024, N'An instructor with this email already exists.', 1;

    -- ClearanceLevel is deliberately NOT editable here (no self-promotion).
    UPDATE dbo.INSTRUCTOR
    SET FullName = COALESCE(@FullName, FullName),
        Email    = COALESCE(@Email, Email)
    WHERE InstructorID = @InstructorID;

    EXEC dbo.usp_Audit @Me, N'UPDATE_OWN_PROFILE', N'INSTRUCTOR', N'Allowed', NULL;
END;
GO

/* =====================================================================
   E. ENROLLMENT and TEACHING ASSIGNMENT
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Enrollment_Add
    @SessionToken UNIQUEIDENTIFIER,
    @StudentID INT,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_ENROLLMENT',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT WHERE StudentID = @StudentID)
        THROW 50023, N'Student not found.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @CourseID)
        THROW 50020, N'Course not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 50024, N'Student is already enrolled in this course.', 1;

    INSERT INTO dbo.ENROLLMENT (StudentID, CourseID)
    VALUES (@StudentID, @CourseID);

    DECLARE @why NVARCHAR(200) =
        N'Enrolled student ' + CONVERT(NVARCHAR(12), @StudentID) + N' in course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'ENROLL_STUDENT', N'ENROLLMENT', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Enrollment_Remove
    @SessionToken UNIQUEIDENTIFIER,
    @StudentID INT,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_ENROLLMENT',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 50023, N'Enrollment not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.GRADES WHERE StudentID = @StudentID AND CourseID = @CourseID)
       OR EXISTS (SELECT 1 FROM dbo.ATTENDANCE WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 50025, N'Student has grades or attendance in this course. Remove them first.', 1;

    DELETE FROM dbo.ENROLLMENT WHERE StudentID = @StudentID AND CourseID = @CourseID;

    DECLARE @why NVARCHAR(200) =
        N'Removed student ' + CONVERT(NVARCHAR(12), @StudentID) + N' from course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'UNENROLL_STUDENT', N'ENROLLMENT', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Enrollment_ListByCourse
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ASSIGNED_STUDENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'ENROLLMENT';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    SELECT
        S.StudentID,
        S.FullName,
        S.Email,
        S.Department,
        E.EnrollmentDate
    FROM dbo.ENROLLMENT E
    INNER JOIN dbo.STUDENT S ON S.StudentID = E.StudentID
    WHERE E.CourseID = @CourseID
    ORDER BY S.FullName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Teaching_Assign
    @SessionToken UNIQUEIDENTIFIER,
    @UserID INT,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_ASSIGNMENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.COURSE WHERE CourseID = @CourseID)
        THROW 50020, N'Course not found.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.USERS
                   WHERE UserID = @UserID AND Role IN (N'Instructor', N'TA') AND IsActive = 1)
        THROW 50022, N'Target must be an active Instructor or TA user.', 1;

    IF EXISTS (SELECT 1 FROM dbo.TEACHING_ASSIGNMENT WHERE UserID = @UserID AND CourseID = @CourseID)
        THROW 50024, N'User is already assigned to this course.', 1;

    INSERT INTO dbo.TEACHING_ASSIGNMENT (UserID, CourseID)
    VALUES (@UserID, @CourseID);

    DECLARE @why NVARCHAR(200) =
        N'Assigned user ' + CONVERT(NVARCHAR(12), @UserID) + N' to course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'ASSIGN_TEACHING', N'TEACHING_ASSIGNMENT', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Teaching_Unassign
    @SessionToken UNIQUEIDENTIFIER,
    @UserID INT,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'MANAGE_ASSIGNMENTS',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.TEACHING_ASSIGNMENT WHERE UserID = @UserID AND CourseID = @CourseID)
        THROW 50023, N'Assignment not found.', 1;

    DELETE FROM dbo.TEACHING_ASSIGNMENT WHERE UserID = @UserID AND CourseID = @CourseID;

    DECLARE @why NVARCHAR(200) =
        N'Unassigned user ' + CONVERT(NVARCHAR(12), @UserID) + N' from course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'UNASSIGN_TEACHING', N'TEACHING_ASSIGNMENT', N'Allowed', @why;
END;
GO

/* =====================================================================
   F. ATTENDANCE module
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_Record
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT,
    @StudentID INT,
    @Status BIT,                    -- 1 = present, 0 = absent
    @Date DATE = NULL               -- default today; one record per student/course/day
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'ATTENDANCE';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    IF @Status IS NULL
        THROW 50022, N'Status is required (1 = present, 0 = absent).', 1;

    SET @Date = COALESCE(@Date, CAST(GETDATE() AS DATE));

    IF @Date > CAST(GETDATE() AS DATE) OR @Date < '2000-01-01'
        THROW 50022, N'Attendance date is invalid (no future dates).', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 50023, N'Student is not enrolled in this course.', 1;

    DECLARE
        @DayStart DATETIME = CAST(@Date AS DATETIME),
        @Class INT =
            COALESCE((SELECT ClassificationLevel FROM dbo.DATA_CLASSIFICATION WHERE ObjectName = N'ATTENDANCE'), 3),
        @AttID INT,
        @Action NVARCHAR(10);

    BEGIN TRANSACTION;

    SELECT TOP (1) @AttID = AttendanceID
    FROM dbo.ATTENDANCE WITH (UPDLOCK, HOLDLOCK)
    WHERE StudentID = @StudentID
      AND CourseID = @CourseID
      AND DateRecorded >= @DayStart
      AND DateRecorded < DATEADD(DAY, 1, @DayStart)
    ORDER BY AttendanceID;

    IF @AttID IS NULL
    BEGIN
        INSERT INTO dbo.ATTENDANCE
            (StudentID, CourseID, Status, DateRecorded, RecordedBy, ClassificationLevel)
        VALUES
            (@StudentID, @CourseID, @Status,
             CASE WHEN @Date = CAST(GETDATE() AS DATE) THEN GETDATE() ELSE @DayStart END,
             @Me, @Class);

        SET @AttID = SCOPE_IDENTITY();
        SET @Action = N'Inserted';
    END
    ELSE
    BEGIN
        UPDATE dbo.ATTENDANCE
        SET Status = @Status, RecordedBy = @Me
        WHERE AttendanceID = @AttID;

        SET @Action = N'Updated';
    END;

    COMMIT TRANSACTION;

    DECLARE @why NVARCHAR(200) =
        @Action + N' attendance ' + CONVERT(NVARCHAR(12), @AttID);
    EXEC dbo.usp_Audit @Me, N'RECORD_ATTENDANCE', N'ATTENDANCE', N'Allowed', @why;

    SELECT @AttID AS AttendanceID, @Action AS ResultAction;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_Update
    @SessionToken UNIQUEIDENTIFIER,
    @AttendanceID INT,
    @Status BIT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'ATTENDANCE';
    IF @Status IS NULL
        THROW 50022, N'Status is required (1 = present, 0 = absent).', 1;

    DECLARE @CourseID INT;
    SELECT @CourseID = CourseID FROM dbo.ATTENDANCE WHERE AttendanceID = @AttendanceID;

    IF @CourseID IS NULL
        THROW 50023, N'Attendance record not found.', 1;

    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    UPDATE dbo.ATTENDANCE
    SET Status = @Status, RecordedBy = @Me
    WHERE AttendanceID = @AttendanceID;

    DECLARE @why NVARCHAR(200) = N'Updated attendance ' + CONVERT(NVARCHAR(12), @AttendanceID);
    EXEC dbo.usp_Audit @Me, N'UPDATE_ATTENDANCE', N'ATTENDANCE', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_Delete
    @SessionToken UNIQUEIDENTIFIER,
    @AttendanceID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'ATTENDANCE';
    -- TAs may record and correct attendance, but not delete records.
    IF @MyRole NOT IN (N'Admin', N'Instructor')
    BEGIN
        EXEC dbo.usp_Audit @Me, N'DELETE_ATTENDANCE', N'ATTENDANCE', N'Denied', N'Only Admin or Instructor may delete';
        THROW 50004, N'Permission denied for your role.', 1;
    END;

    DECLARE @CourseID INT;
    SELECT @CourseID = CourseID FROM dbo.ATTENDANCE WHERE AttendanceID = @AttendanceID;

    IF @CourseID IS NULL
        THROW 50023, N'Attendance record not found.', 1;

    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    DELETE FROM dbo.ATTENDANCE WHERE AttendanceID = @AttendanceID;

    DECLARE @why NVARCHAR(200) = N'Deleted attendance ' + CONVERT(NVARCHAR(12), @AttendanceID);
    EXEC dbo.usp_Audit @Me, N'DELETE_ATTENDANCE', N'ATTENDANCE', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_ListByCourse
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT,
    @Date DATE = NULL               -- NULL = all dates
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'ATTENDANCE';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    DECLARE @DayStart DATETIME = CAST(@Date AS DATETIME);

    SELECT
        A.AttendanceID,
        A.StudentID,
        S.FullName,
        A.Status,
        A.DateRecorded,
        U.Username AS RecordedByUsername
    FROM dbo.ATTENDANCE A
    INNER JOIN dbo.STUDENT S ON S.StudentID = A.StudentID
    INNER JOIN dbo.USERS U ON U.UserID = A.RecordedBy
    WHERE A.CourseID = @CourseID
      AND (@Date IS NULL
           OR (A.DateRecorded >= @DayStart AND A.DateRecorded < DATEADD(DAY, 1, @DayStart)))
    ORDER BY A.DateRecorded DESC, S.FullName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_Summary
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'ATTENDANCE';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    SELECT
        S.StudentID,
        S.FullName,
        COUNT(A.AttendanceID) AS Sessions,
        COALESCE(SUM(CASE WHEN A.Status = 1 THEN 1 ELSE 0 END), 0) AS PresentCount,
        CASE WHEN COUNT(A.AttendanceID) = 0 THEN NULL
             ELSE CONVERT(DECIMAL(5, 2),
                  100.0 * SUM(CASE WHEN A.Status = 1 THEN 1 ELSE 0 END) / COUNT(A.AttendanceID))
        END AS PercentPresent
    FROM dbo.ENROLLMENT E
    INNER JOIN dbo.STUDENT S ON S.StudentID = E.StudentID
    LEFT JOIN dbo.ATTENDANCE A
        ON A.StudentID = E.StudentID AND A.CourseID = E.CourseID
    WHERE E.CourseID = @CourseID
    GROUP BY S.StudentID, S.FullName
    ORDER BY S.FullName;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Attendance_ListMine
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_OWN_ATTENDANCE',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @StudentID INT;
    SELECT @StudentID = StudentID FROM dbo.USERS WHERE UserID = @Me;

    IF @StudentID IS NULL
        THROW 50023, N'No student profile is linked to this account.', 1;

    SELECT
        A.AttendanceID,
        A.CourseID,
        C.CourseName,
        A.Status,
        A.DateRecorded
    FROM dbo.ATTENDANCE A
    INNER JOIN dbo.COURSE C ON C.CourseID = A.CourseID
    WHERE A.StudentID = @StudentID
      AND (@CourseID IS NULL OR A.CourseID = @CourseID)
    ORDER BY A.DateRecorded DESC;
END;
GO

/* =====================================================================
   G. GRADES module (GradeValue_Enc is AES-256 encrypted)
      Accepted values: a number 0-100, or one letter A B C D F P.
   ===================================================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Grade_Enter
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT,
    @StudentID INT,
    @GradeValue NVARCHAR(10)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'GRADES';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    SET @GradeValue = UPPER(LTRIM(RTRIM(COALESCE(@GradeValue, N''))));

    IF @GradeValue NOT IN (N'A', N'B', N'C', N'D', N'F', N'P')
       AND CASE WHEN LEN(@GradeValue) > 0
                     AND @GradeValue NOT LIKE N'%[^0-9.]%'
                     AND TRY_CAST(@GradeValue AS DECIMAL(5, 2)) BETWEEN 0 AND 100
                THEN 1 ELSE 0 END = 0
        THROW 50022, N'Grade must be a number from 0 to 100, or one of A, B, C, D, F, P.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.ENROLLMENT WHERE StudentID = @StudentID AND CourseID = @CourseID)
        THROW 50023, N'Student is not enrolled in this course.', 1;

    IF Key_GUID(N'SRMS_AES_Key') IS NULL
        THROW 50026, N'Encryption key SRMS_AES_Key is not configured.', 1;

    DECLARE
        @Class INT =
            COALESCE((SELECT ClassificationLevel FROM dbo.DATA_CLASSIFICATION WHERE ObjectName = N'GRADES'), 3),
        @GradeID INT,
        @Action NVARCHAR(10);

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        BEGIN TRANSACTION;

        SELECT TOP (1) @GradeID = GradeID
        FROM dbo.GRADES WITH (UPDLOCK, HOLDLOCK)
        WHERE StudentID = @StudentID AND CourseID = @CourseID
        ORDER BY GradeID;

        IF @GradeID IS NULL
        BEGIN
            INSERT INTO dbo.GRADES
                (StudentID, CourseID, EnteredBy, GradeValue_Enc, ClassificationLevel)
            VALUES
                (@StudentID, @CourseID, @Me,
                 EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @GradeValue), @Class);

            SET @GradeID = SCOPE_IDENTITY();
            SET @Action = N'Inserted';
        END
        ELSE
        BEGIN
            UPDATE dbo.GRADES
            SET GradeValue_Enc = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @GradeValue),
                EnteredBy = @Me,
                DateEntered = GETDATE()
            WHERE GradeID = @GradeID;

            SET @Action = N'Updated';
        END;

        COMMIT TRANSACTION;
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) = @Action + N' grade ' + CONVERT(NVARCHAR(12), @GradeID);
    EXEC dbo.usp_Audit @Me, N'ENTER_GRADE', N'GRADES', N'Allowed', @why;

    SELECT @GradeID AS GradeID, @Action AS ResultAction;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Grade_Update
    @SessionToken UNIQUEIDENTIFIER,
    @GradeID INT,
    @GradeValue NVARCHAR(10)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'GRADES';
    DECLARE @CourseID INT;
    SELECT @CourseID = CourseID FROM dbo.GRADES WHERE GradeID = @GradeID;

    IF @CourseID IS NULL
        THROW 50023, N'Grade not found.', 1;

    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    SET @GradeValue = UPPER(LTRIM(RTRIM(COALESCE(@GradeValue, N''))));

    IF @GradeValue NOT IN (N'A', N'B', N'C', N'D', N'F', N'P')
       AND CASE WHEN LEN(@GradeValue) > 0
                     AND @GradeValue NOT LIKE N'%[^0-9.]%'
                     AND TRY_CAST(@GradeValue AS DECIMAL(5, 2)) BETWEEN 0 AND 100
                THEN 1 ELSE 0 END = 0
        THROW 50022, N'Grade must be a number from 0 to 100, or one of A, B, C, D, F, P.', 1;

    IF Key_GUID(N'SRMS_AES_Key') IS NULL
        THROW 50026, N'Encryption key SRMS_AES_Key is not configured.', 1;

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        UPDATE dbo.GRADES
        SET GradeValue_Enc = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @GradeValue),
            EnteredBy = @Me,
            DateEntered = GETDATE()
        WHERE GradeID = @GradeID;

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) = N'Updated grade ' + CONVERT(NVARCHAR(12), @GradeID);
    EXEC dbo.usp_Audit @Me, N'UPDATE_GRADE', N'GRADES', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Grade_Delete
    @SessionToken UNIQUEIDENTIFIER,
    @GradeID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'EDIT_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'GRADES';
    DECLARE @CourseID INT;
    SELECT @CourseID = CourseID FROM dbo.GRADES WHERE GradeID = @GradeID;

    IF @CourseID IS NULL
        THROW 50023, N'Grade not found.', 1;

    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    DELETE FROM dbo.GRADES WHERE GradeID = @GradeID;

    DECLARE @why NVARCHAR(200) = N'Deleted grade ' + CONVERT(NVARCHAR(12), @GradeID);
    EXEC dbo.usp_Audit @Me, N'DELETE_GRADE', N'GRADES', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Grade_Publish
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT,
    @Publish BIT = 1,
    @StudentID INT = NULL           -- NULL = whole course
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'PUBLISH_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    EXEC dbo.usp_MLS_AssertWrite @Me, @MyRole, @MyClr, N'GRADES';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    IF @Publish IS NULL
        THROW 50022, N'Publish must be 1 or 0.', 1;

    UPDATE dbo.GRADES
    SET IsPublished = @Publish
    WHERE CourseID = @CourseID
      AND (@StudentID IS NULL OR StudentID = @StudentID);

    DECLARE @n INT = @@ROWCOUNT;
    DECLARE @why NVARCHAR(200) =
        CASE WHEN @Publish = 1 THEN N'Published ' ELSE N'Unpublished ' END
        + CONVERT(NVARCHAR(12), @n) + N' grade(s) in course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'PUBLISH_GRADES', N'GRADES', N'Allowed', @why;

    SELECT @n AS GradesAffected;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Grade_ListByCourse
    @SessionToken UNIQUEIDENTIFIER,
    @CourseID INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

        EXEC dbo.usp_MLS_AssertRead @Me, @MyClr, N'GRADES';
    EXEC dbo.usp_Acad_AssertCourseScope @Me, @MyRole, @CourseID, 0;

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        SELECT
            G.GradeID,
            G.StudentID,
            S.FullName,
            CONVERT(NVARCHAR(10), DecryptByKey(G.GradeValue_Enc)) AS GradeValue,
            G.IsPublished,
            G.DateEntered,
            U.Username AS EnteredByUsername
        FROM dbo.GRADES G
        INNER JOIN dbo.STUDENT S ON S.StudentID = G.StudentID
        INNER JOIN dbo.USERS U ON U.UserID = G.EnteredBy
        WHERE G.CourseID = @CourseID
        ORDER BY S.FullName;

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;

    DECLARE @why NVARCHAR(200) = N'Viewed grades of course ' + CONVERT(NVARCHAR(12), @CourseID);
    EXEC dbo.usp_Audit @Me, N'VIEW_GRADES', N'GRADES', N'Allowed', @why;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Grade_ListMine
    @SessionToken UNIQUEIDENTIFIER
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Me INT, @MyRole NVARCHAR(20), @MyClr INT;
    EXEC dbo.usp_CheckAccess
        @SessionToken = @SessionToken,
        @PermissionCode = N'VIEW_OWN_PUBLISHED_GRADES',
        @UserID = @Me OUTPUT, @Role = @MyRole OUTPUT, @ClearanceLevel = @MyClr OUTPUT;

    DECLARE @StudentID INT;
    SELECT @StudentID = StudentID FROM dbo.USERS WHERE UserID = @Me;

    IF @StudentID IS NULL
        THROW 50023, N'No student profile is linked to this account.', 1;

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        SELECT
            G.CourseID,
            C.CourseName,
            CONVERT(NVARCHAR(10), DecryptByKey(G.GradeValue_Enc)) AS GradeValue,
            G.DateEntered
        FROM dbo.GRADES G
        INNER JOIN dbo.COURSE C ON C.CourseID = G.CourseID
        WHERE G.StudentID = @StudentID
          AND G.IsPublished = 1
        ORDER BY C.CourseName;

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name = N'SRMS_AES_Key')
            CLOSE SYMMETRIC KEY SRMS_AES_Key;
        THROW;
    END CATCH;
END;
GO

SET NOEXEC OFF;
GO
