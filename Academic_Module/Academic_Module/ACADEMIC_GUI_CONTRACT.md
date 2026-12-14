# SRMS Academic Module - GUI contract (Member 3 -> Member 5)

Every procedure takes `@SessionToken UNIQUEIDENTIFIER` first (from `usp_Login`). The GUI must use
`SqlCommand` with `CommandType.StoredProcedure` and typed parameters - never string-built SQL.
Parameters with a default are optional. `NULL` on an update procedure means "keep the current value".

## Errors (catch `SqlException`, read `.Number` and show `.Message`)
| Number | Meaning |
|---|---|
| 50003 | Session invalid or expired -> go back to the login form |
| 50004 | Your role may not do this (hide the button for that role as well) |
| 50020 | Course not found |
| 50021 | Course / student is outside your scope (not assigned / not enrolled) |
| 50022 | Invalid input (message says which field) |
| 50023 | Record not found |
| 50024 | Duplicate / already exists |
| 50025 | Cannot delete: record is still referenced |
| 50026 | Encryption key not configured (setup problem, tell the team) |
| 229 | SQL-level EXECUTE denied (should never happen through the app login) |

Grade values: a number from 0 to 100 (decimals allowed) or one letter `A B C D F P`.
Attendance `Status`: `1` present, `0` absent. Dates: `DATE`, no future dates.
Phone numbers and grades are decrypted by the procedures - the GUI never touches keys or ciphertext.

## Screens -> procedures
| Dashboard | Procedures |
|---|---|
| Guest | `usp_Course_ListPublic` |
| Student | `usp_Student_GetMyProfile`, `usp_Course_ListMine`, `usp_Course_GetDetails`, `usp_Attendance_ListMine`, `usp_Grade_ListMine`, `usp_Instructor_List`, `usp_Course_ListPublic` |
| TA | `usp_Course_ListMine`, `usp_Student_Search`, `usp_Enrollment_ListByCourse`, `usp_Attendance_Record/Update/ListByCourse/Summary`, `usp_Instructor_List` |
| Instructor | TA list + `usp_Student_Get`, `usp_Grade_Enter/Update/Delete/Publish/ListByCourse`, `usp_Attendance_Delete`, `usp_Instructor_GetMyProfile/UpdateMyProfile` |
| Admin | everything, including the `*_Create/Update/Delete`, `usp_Enrollment_Add/Remove`, `usp_Teaching_Assign/Unassign` |


## Courses

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Course_ListPublic` | `@Search NVARCHAR(100)` = NULL | CourseID, CourseName, PublicInfo | Admin, Guest, Instructor, Student, TA |
| `usp_Course_ListMine` | - | CourseID, CourseName, PublicInfo | Admin, Instructor, Student, TA |
| `usp_Course_GetDetails` | `@CourseID INT` | RS1: CourseID, CourseName, Description, PublicInfo, EnrolledCount. RS2: UserID, Username, Role, InstructorName | Admin, Instructor, Student, TA |
| `usp_Course_Create` | `@CourseName NVARCHAR(100)`, `@Description NVARCHAR(MAX)` = NULL, `@PublicInfo NVARCHAR(MAX)` = NULL | NewCourseID | Admin |
| `usp_Course_Update` | `@CourseID INT`, `@CourseName NVARCHAR(100)` = NULL, `@Description NVARCHAR(MAX)` = NULL, `@PublicInfo NVARCHAR(MAX)` = NULL | (no result set) | Admin |
| `usp_Course_Delete` | `@CourseID INT` | (no result set) | Admin |

## Students

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Student_Create` | `@FullName NVARCHAR(100)`, `@Email NVARCHAR(100)`, `@DOB DATE`, `@Department NVARCHAR(50)`, `@ClearanceLevel INT` = 2, `@Phone NVARCHAR(20)` = NULL | NewStudentID | Admin |
| `usp_Student_Update` | `@StudentID INT`, `@FullName NVARCHAR(100)` = NULL, `@Email NVARCHAR(100)` = NULL, `@DOB DATE` = NULL, `@Department NVARCHAR(50)` = NULL, `@ClearanceLevel INT` = NULL, `@Phone NVARCHAR(20)` = NULL | (no result set) | Admin |
| `usp_Student_Delete` | `@StudentID INT` | (no result set) | Admin |
| `usp_Student_GetMyProfile` | - | StudentID, FullName, Email, DOB, Department, Phone | Student |
| `usp_Student_Get` | `@StudentID INT` | StudentID, FullName, Email, DOB, Department, ClearanceLevel*, Phone* (*Admin only, else NULL) | Admin, Instructor, TA |
| `usp_Student_Search` | `@Search NVARCHAR(100)` = NULL, `@Department NVARCHAR(50)` = NULL, `@CourseID INT` = NULL | StudentID, FullName, Email, Department, ClearanceLevel* (*Admin only) | Admin, Instructor, TA |

## Instructors

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Instructor_Create` | `@FullName NVARCHAR(100)`, `@Email NVARCHAR(100)`, `@ClearanceLevel INT` = 3 | NewInstructorID | Admin |
| `usp_Instructor_Update` | `@InstructorID INT`, `@FullName NVARCHAR(100)` = NULL, `@Email NVARCHAR(100)` = NULL, `@ClearanceLevel INT` = NULL | (no result set) | Admin |
| `usp_Instructor_Delete` | `@InstructorID INT` | (no result set) | Admin |
| `usp_Instructor_List` | `@Search NVARCHAR(100)` = NULL | InstructorID, FullName, Email, ClearanceLevel* (*Admin only) | Admin, Instructor, Student, TA |
| `usp_Instructor_GetMyProfile` | - | InstructorID, FullName, Email | Instructor |
| `usp_Instructor_UpdateMyProfile` | `@FullName NVARCHAR(100)` = NULL, `@Email NVARCHAR(100)` = NULL | (no result set) | Instructor |

## Enrollment and teaching assignment

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Enrollment_Add` | `@StudentID INT`, `@CourseID INT` | (no result set) | Admin |
| `usp_Enrollment_Remove` | `@StudentID INT`, `@CourseID INT` | (no result set) | Admin |
| `usp_Enrollment_ListByCourse` | `@CourseID INT` | StudentID, FullName, Email, Department, EnrollmentDate | Admin, Instructor, TA |
| `usp_Teaching_Assign` | `@UserID INT`, `@CourseID INT` | (no result set) | Admin |
| `usp_Teaching_Unassign` | `@UserID INT`, `@CourseID INT` | (no result set) | Admin |

## Attendance

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Attendance_Record` | `@CourseID INT`, `@StudentID INT`, `@Status BIT`, `@Date DATE` = NULL | AttendanceID, ResultAction (Inserted / Updated) | Admin, Instructor, TA |
| `usp_Attendance_Update` | `@AttendanceID INT`, `@Status BIT` | (no result set) | Admin, Instructor, TA |
| `usp_Attendance_Delete` | `@AttendanceID INT` | (no result set) | Admin, Instructor |
| `usp_Attendance_ListByCourse` | `@CourseID INT`, `@Date DATE` = NULL | AttendanceID, StudentID, FullName, Status, DateRecorded, RecordedByUsername | Admin, Instructor, TA |
| `usp_Attendance_Summary` | `@CourseID INT` | StudentID, FullName, Sessions, PresentCount, PercentPresent | Admin, Instructor, TA |
| `usp_Attendance_ListMine` | `@CourseID INT` = NULL | AttendanceID, CourseID, CourseName, Status, DateRecorded | Student |

## Grades

| Procedure | Extra parameters | Returns | Roles |
|---|---|---|---|
| `usp_Grade_Enter` | `@CourseID INT`, `@StudentID INT`, `@GradeValue NVARCHAR(10)` | GradeID, ResultAction (Inserted / Updated) | Admin, Instructor |
| `usp_Grade_Update` | `@GradeID INT`, `@GradeValue NVARCHAR(10)` | (no result set) | Admin, Instructor |
| `usp_Grade_Delete` | `@GradeID INT` | (no result set) | Admin, Instructor |
| `usp_Grade_Publish` | `@CourseID INT`, `@Publish BIT` = 1, `@StudentID INT` = NULL | GradesAffected | Admin, Instructor |
| `usp_Grade_ListByCourse` | `@CourseID INT` | GradeID, StudentID, FullName, GradeValue, IsPublished, DateEntered, EnteredByUsername | Admin, Instructor |
| `usp_Grade_ListMine` | - | CourseID, CourseName, GradeValue, DateEntered | Student |
