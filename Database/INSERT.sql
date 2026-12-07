INSERT INTO STUDENT
(StudentID, FullName, Email, DOB, Department, ClearanceLevel)
VALUES
(1,'Ahmed Ali','ahmed@test.com','2004-01-01','CS',2);

INSERT INTO INSTRUCTOR
(InstructorID, FullName, Email, ClearanceLevel)
VALUES
(1,'Dr Mohamed','dr@test.com',3);

INSERT INTO COURSE
(CourseID, CourseName)
VALUES
(1,'Database Security');

INSERT INTO USERS
(
Username,
PasswordHash,
Role,
ClearanceLevel,
StudentID,
InstructorID
)
VALUES
(
'student1',
0x1234,
'Student',
2,
1,
NULL
);



INSERT INTO COURSE
(CourseID, CourseName, Description, PublicInfo)
VALUES
(2, 'Operating Systems',
 'Processes, Threads, Scheduling, Memory Management.',
 'Core CS course.'),

(3, 'Computer Networks',
 'Network Models, TCP/IP, Routing and Switching.',
 'Core CS course.'),

(4, 'Data Structures',
 'Arrays, Linked Lists, Trees, Graphs.',
 'Required for CS students.'),

(5, 'Database Systems',
 'Relational Databases, SQL, Normalization.',
 'Core database course.'),

(6, 'Software Engineering',
 'Software Development Life Cycle and Design.',
 'Project-based course.');
GO


SELECT * FROM COURSE;


INSERT INTO STUDENT
(StudentID, FullName, Email, DOB, Department, ClearanceLevel)
VALUES
(2,'Sara Ahmed','sara@test.com','2003-08-12','CS',2),
(3,'Omar Hassan','omar@test.com','2004-02-20','IS',2),
(4,'Mariam Ali','mariam@test.com','2003-10-05','AI',2),
(5,'Youssef Adel','youssef@test.com','2004-05-18','CS',2),
(6,'Nour Mohamed','nour@test.com','2003-12-22','IT',2),
(7,'Khaled Ibrahim','khaled@test.com','2004-07-15','CS',2),
(8,'Salma Samy','salma@test.com','2003-11-30','AI',2),
(9,'Mostafa Tarek','mostafa@test.com','2004-01-25','IS',2),
(10,'Aya Mahmoud','aya@test.com','2003-09-14','IT',2);
GO


INSERT INTO INSTRUCTOR
(InstructorID, FullName, Email, ClearanceLevel)
VALUES
(2,'Dr Ahmed Hassan','ahmed@srms.edu',3),
(3,'Dr Sara Adel','sara@srms.edu',3),
(4,'Dr Ali Mohamed','ali@srms.edu',4);
GO

UPDATE COURSE
SET
Description='Introduction to Database Security, RBAC, MLS and Encryption.',
PublicInfo='Core CS course.'
WHERE CourseID=1;
GO


INSERT INTO USERS
(
Username,
PasswordHash,
Role,
ClearanceLevel,
StudentID,
InstructorID
)
VALUES

('admin',0x1111,'Admin',4,NULL,NULL),

('dr_mohamed',0x2222,'Instructor',3,NULL,1),

('dr_ahmed',0x3333,'Instructor',3,NULL,2),

('dr_sara',0x4444,'Instructor',3,NULL,3),

('ta_ali',0x5555,'TA',2,NULL,NULL),

('guest1',0x6666,'Guest',1,NULL,NULL),

('student2',0x7777,'Student',2,2,NULL),

('student3',0x8888,'Student',2,3,NULL),

('student4',0x9999,'Student',2,4,NULL),

('student5',0xAAAA,'Student',2,5,NULL),

('student6',0xBBBB,'Student',2,6,NULL),

('student7',0xCCCC,'Student',2,7,NULL),

('student8',0xDDDD,'Student',2,8,NULL),

('student9',0xEEEE,'Student',2,9,NULL),

('student10',0xFFFF,'Student',2,10,NULL);
GO


SELECT UserID, Username, Role
FROM USERS
ORDER BY UserID;

INSERT INTO ENROLLMENT (StudentID, CourseID)
VALUES
(1,1),
(1,2),
(2,1),
(2,3),
(3,2),
(3,4),
(4,1),
(4,5),
(5,3),
(5,6),
(6,2),
(6,5),
(7,4),
(7,6),
(8,1),
(8,2),
(9,3),
(9,5),
(10,4),
(10,6);
GO

SELECT * FROM ENROLLMENT;
DELETE FROM GRADES;
DELETE FROM ATTENDANCE;
DELETE FROM ENROLLMENT;
GO

INSERT INTO TEACHING_ASSIGNMENT
(UserID, CourseID)
VALUES
(3,1),
(3,5),

(4,2),
(4,4),

(5,3),
(5,6),

(6,1),
(6,2);
GO

SELECT * FROM TEACHING_ASSIGNMENT;

INSERT INTO GRADES
(
StudentID,
CourseID,
EnteredBy,
GradeValue_Enc,
ClassificationLevel
)
VALUES

(1,1,3,0x41,3),
(2,1,3,0x42,3),
(3,2,4,0x43,3),
(4,5,3,0x44,3),
(5,6,5,0x45,3),
(6,2,4,0x46,3),
(7,4,4,0x47,3),
(8,1,3,0x48,3),
(9,3,5,0x49,3),
(10,6,5,0x50,3);
GO

SELECT * FROM GRADES;

INSERT INTO ATTENDANCE
(
StudentID,
CourseID,
Status,
RecordedBy,
ClassificationLevel
)
VALUES

(1,1,1,6,3),
(2,1,1,6,3),
(3,2,0,6,3),
(4,5,1,6,3),
(5,6,1,6,3),
(6,2,1,6,3),
(7,4,0,6,3),
(8,1,1,6,3),
(9,3,1,6,3),
(10,6,0,6,3);
GO

INSERT INTO ROLE_REQUESTS
(
UserID,
CurrentRole,
RequestedRole,
Reason,
Comments
)
VALUES

(8,'Student','TA',
'Excellent academic performance',
'Interested in helping instructors'),

(9,'Student','TA',
'High GPA',
'Participated in university activities'),

(10,'Student','Instructor',
'Teaching experience',
'Worked as teaching assistant');
GO

INSERT INTO AUDIT_LOG
(
UserID,
Action,
ObjectName,
Decision,
Reason
)
VALUES

(2,'CREATE','USERS','Allowed','Admin created user'),

(3,'INSERT','GRADES','Allowed','Instructor entered grades'),

(6,'UPDATE','ATTENDANCE','Allowed','TA updated attendance'),

(8,'SELECT','GRADES','Denied',
'Attempted to access another student''s grades'),

(7,'SELECT','COURSE','Allowed',
'Guest viewed public course information');
GO

INSERT INTO DATA_CLASSIFICATION
(ObjectName, ClassificationLevel)
VALUES

('STUDENT',2),

('INSTRUCTOR',2),

('COURSE',1),

('USERS',2),

('ENROLLMENT',2),

('TEACHING_ASSIGNMENT',2),

('GRADES',3),

('ATTENDANCE',3),

('ROLE_REQUESTS',2),

('AUDIT_LOG',3);
GO


SELECT COUNT(*) AS Students FROM STUDENT;

SELECT COUNT(*) AS Instructors FROM INSTRUCTOR;

SELECT COUNT(*) AS Courses FROM COURSE;

SELECT COUNT(*) AS Users FROM USERS;

SELECT COUNT(*) AS Enrollments FROM ENROLLMENT;

SELECT COUNT(*) AS TeachingAssignments FROM TEACHING_ASSIGNMENT;

SELECT COUNT(*) AS Grades FROM GRADES;

SELECT COUNT(*) AS Attendance FROM ATTENDANCE;

SELECT COUNT(*) AS RoleRequests FROM ROLE_REQUESTS;

SELECT COUNT(*) AS AuditLogs FROM AUDIT_LOG;

SELECT COUNT(*) AS DataClassification FROM DATA_CLASSIFICATION;