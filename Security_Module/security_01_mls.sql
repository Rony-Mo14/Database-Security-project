USE SRMS_DB;
GO

IF OBJECT_ID(N'dbo.fn_SecurityLevel', N'FN') IS NOT NULL
    DROP FUNCTION dbo.fn_SecurityLevel;
GO

CREATE FUNCTION dbo.fn_SecurityLevel (@level VARCHAR(2))
RETURNS INT
AS
BEGIN
    RETURN CASE UPPER(@level)
        WHEN 'U'  THEN 1
        WHEN 'C'  THEN 2
        WHEN 'S'  THEN 3
        WHEN 'TS' THEN 4
        ELSE 5
    END;
END;
GO

IF OBJECT_ID(N'dbo.PublicView_Student', N'V') IS NOT NULL DROP VIEW dbo.PublicView_Student;
IF OBJECT_ID(N'dbo.ConfidentialView_Student', N'V') IS NOT NULL DROP VIEW dbo.ConfidentialView_Student;
IF OBJECT_ID(N'dbo.SecretView_Student', N'V') IS NOT NULL DROP VIEW dbo.SecretView_Student;
IF OBJECT_ID(N'dbo.TopSecretView_Student', N'V') IS NOT NULL DROP VIEW dbo.TopSecretView_Student;
IF OBJECT_ID(N'dbo.PublicView_Grades', N'V') IS NOT NULL DROP VIEW dbo.PublicView_Grades;
IF OBJECT_ID(N'dbo.ConfidentialView_Grades', N'V') IS NOT NULL DROP VIEW dbo.ConfidentialView_Grades;
IF OBJECT_ID(N'dbo.SecretView_Grades', N'V') IS NOT NULL DROP VIEW dbo.SecretView_Grades;
IF OBJECT_ID(N'dbo.TopSecretView_Grades', N'V') IS NOT NULL DROP VIEW dbo.TopSecretView_Grades;
IF OBJECT_ID(N'dbo.PublicView_Attendance', N'V') IS NOT NULL DROP VIEW dbo.PublicView_Attendance;
IF OBJECT_ID(N'dbo.ConfidentialView_Attendance', N'V') IS NOT NULL DROP VIEW dbo.ConfidentialView_Attendance;
IF OBJECT_ID(N'dbo.SecretView_Attendance', N'V') IS NOT NULL DROP VIEW dbo.SecretView_Attendance;
IF OBJECT_ID(N'dbo.TopSecretView_Attendance', N'V') IS NOT NULL DROP VIEW dbo.TopSecretView_Attendance;
GO

CREATE VIEW dbo.PublicView_Student AS
SELECT
    StudentID,
    CAST(NULL AS NVARCHAR(200)) AS FullName,
    CAST(NULL AS NVARCHAR(200)) AS Email,
    CAST(NULL AS DATE) AS DOB,
    Department,
    CAST(NULL AS INT) AS StudentClearanceLevel
FROM dbo.STUDENT;
GO

CREATE VIEW dbo.ConfidentialView_Student AS
SELECT
    StudentID,
    FullName,
    Email,
    DOB,
    Department,
    ClearanceLevel AS StudentClearanceLevel
FROM dbo.STUDENT;
GO

CREATE VIEW dbo.SecretView_Student AS
SELECT
    StudentID,
    FullName,
    Email,
    DOB,
    Department,
    ClearanceLevel AS StudentClearanceLevel
FROM dbo.STUDENT;
GO

CREATE VIEW dbo.TopSecretView_Student AS
SELECT
    StudentID,
    FullName,
    Email,
    DOB,
    Department,
    ClearanceLevel AS StudentClearanceLevel
FROM dbo.STUDENT;
GO
CREATE VIEW dbo.PublicView_Grades AS
SELECT GradeID, StudentID, CourseID, IsPublished, DateEntered, ClassificationLevel AS SecurityLevel
FROM dbo.GRADES
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('U');
GO

CREATE VIEW dbo.ConfidentialView_Grades AS
SELECT GradeID, StudentID, CourseID, IsPublished, DateEntered, ClassificationLevel AS SecurityLevel
FROM dbo.GRADES
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('C');
GO

CREATE VIEW dbo.SecretView_Grades AS
SELECT GradeID, StudentID, CourseID, IsPublished, DateEntered, ClassificationLevel AS SecurityLevel
FROM dbo.GRADES
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('S');
GO

CREATE VIEW dbo.TopSecretView_Grades AS
SELECT GradeID, StudentID, CourseID, IsPublished, DateEntered, EnteredBy, ClassificationLevel AS SecurityLevel
FROM dbo.GRADES;
GO

CREATE VIEW dbo.PublicView_Attendance AS
SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded, ClassificationLevel AS SecurityLevel
FROM dbo.ATTENDANCE
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('U');
GO

CREATE VIEW dbo.ConfidentialView_Attendance AS
SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded, ClassificationLevel AS SecurityLevel
FROM dbo.ATTENDANCE
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('C');
GO

CREATE VIEW dbo.SecretView_Attendance AS
SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded, ClassificationLevel AS SecurityLevel
FROM dbo.ATTENDANCE
WHERE ClassificationLevel <= dbo.fn_SecurityLevel('S');
GO

CREATE VIEW dbo.TopSecretView_Attendance AS
SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded, RecordedBy, ClassificationLevel AS SecurityLevel
FROM dbo.ATTENDANCE;
GO

CREATE OR ALTER PROCEDURE dbo.usp_MLS_AssertRead
    @UserID INT,
    @MyClr INT,
    @ObjectName NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    IF @UserID IS NULL OR @UserID <= 0
       OR @MyClr IS NULL OR @MyClr NOT BETWEEN 1 AND 4
       OR @ObjectName IS NULL OR LTRIM(RTRIM(@ObjectName)) = N''
    BEGIN
        THROW 50032, N'MLS validation failed: invalid user, clearance, or object.', 1;
    END;

    DECLARE @ObjClr INT;

    SELECT @ObjClr = ClassificationLevel
    FROM dbo.DATA_CLASSIFICATION
    WHERE ObjectName = @ObjectName;

    IF @ObjClr IS NULL OR @ObjClr NOT BETWEEN 1 AND 4
    BEGIN
        THROW 50033, N'MLS validation failed: object classification is missing or invalid.', 1;
    END;

    IF @MyClr < @ObjClr
    BEGIN
        DECLARE @why NVARCHAR(200) =
            N'No Read Up: clearance ' + CONVERT(NVARCHAR(2), @MyClr)
            + N' below ' + CONVERT(NVARCHAR(2), @ObjClr);

        EXEC dbo.usp_Audit
            @UserID,
            N'MLS_NO_READ_UP',
            @ObjectName,
            N'Denied',
            @why;

        THROW 50030, N'MLS violation: No Read Up. Your clearance is below the classification of this data.', 1;
    END;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_MLS_AssertWrite
    @UserID INT,
    @Role NVARCHAR(20),
    @MyClr INT,
    @ObjectName NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    IF @UserID IS NULL OR @UserID <= 0
       OR @Role IS NULL OR LTRIM(RTRIM(@Role)) = N''
       OR @MyClr IS NULL OR @MyClr NOT BETWEEN 1 AND 4
       OR @ObjectName IS NULL OR LTRIM(RTRIM(@ObjectName)) = N''
    BEGIN
        THROW 50034, N'MLS validation failed: invalid user, role, clearance, or object.', 1;
    END;

    DECLARE @ObjClr INT;

    SELECT @ObjClr = ClassificationLevel
    FROM dbo.DATA_CLASSIFICATION
    WHERE ObjectName = @ObjectName;

    IF @ObjClr IS NULL OR @ObjClr NOT BETWEEN 1 AND 4
    BEGIN
        THROW 50035, N'MLS validation failed: object classification is missing or invalid.', 1;
    END;

    IF @Role <> N'Admin' AND @MyClr > @ObjClr
    BEGIN
        DECLARE @why NVARCHAR(200) =
            N'No Write Down: clearance ' + CONVERT(NVARCHAR(2), @MyClr)
            + N' above ' + CONVERT(NVARCHAR(2), @ObjClr);

        EXEC dbo.usp_Audit
            @UserID,
            N'MLS_NO_WRITE_DOWN',
            @ObjectName,
            N'Denied',
            @why;

        THROW 50031, N'MLS violation: No Write Down. You cannot write to data classified below your clearance.', 1;
    END;
END;
GO