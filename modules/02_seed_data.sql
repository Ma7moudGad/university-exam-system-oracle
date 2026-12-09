-- =====================================================================
-- PART A: Run as exam_manager (Professors & Courses)
-- =====================================================================

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

-- 1. Insert Professors
INSERT INTO Professors (id, name, department) VALUES (1, 'Dr. Ahmed Hassan', 'Computer Science');
INSERT INTO Professors (id, name, department) VALUES (2, 'Dr. Sara Mahmoud', 'Information Systems');
INSERT INTO Professors (id, name, department) VALUES (3, 'Dr. Tarek Nabil', 'Mathematics');

-- 2. Insert Courses (Base courses first, then courses with prerequisites)
INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (101, 'Database Systems 1', 1, 3, NULL);

INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (102, 'Programming Fundamentals', 1, 3, NULL);

INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (105, 'Discrete Mathematics', 3, 2, NULL);

INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (103, 'Database Systems 2', 2, 4, 101);

INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (104, 'Data Structures', 1, 3, 102);

INSERT INTO Courses (id, name, professor_id, credit_hours, prerequisite_course_id)
VALUES (106, 'Advanced Algorithms', 2, 4, 104);

COMMIT;


-- =====================================================================
-- PART B: Run as user2 (Feature 1: 5 Students + Their Registrations)
-- =====================================================================

CONNECT user2/user234@localhost:1521/XEPDB1;

-- 1. User 2 inserts 5 students into the shared schema
INSERT INTO exam_manager.Students (id, name, academic_status, total_credits)
VALUES (1001, 'Omar Khaled', 'Active', 7);

INSERT INTO exam_manager.Students (id, name, academic_status, total_credits)
VALUES (1002, 'Nada Ibrahim', 'Active', 0);

INSERT INTO exam_manager.Students (id, name, academic_status, total_credits)
VALUES (1003, 'Youssef Adel', 'Active', 3);

INSERT INTO exam_manager.Students (id, name, academic_status, total_credits)
VALUES (1004, 'Mariam Samy', 'Active', 3);

INSERT INTO exam_manager.Students (id, name, academic_status, total_credits)
VALUES (1005, 'Karim Tarek', 'Active', 0);

-- 2. User 2 inserts course registrations
-- Student 1001: passed 101 & 103, plus pending grade rows for F3 & F8
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (1, 1001, 101);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (2, 1001, 103);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (10, 1001, 102);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (11, 1001, 105);

-- Student 1002: failed 2 distinct courses (101 & 102) -> triggers F4 warning
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (3, 1002, 101);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (4, 1002, 102);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (12, 1002, 105);

-- Student 1003: failed course 101 twice (re-take) + passed 102 -> F4 edge case
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (5, 1003, 101);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (6, 1003, 101);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (7, 1003, 102);

-- Student 1004: passed 102 (boundary 60), never took 101
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (8, 1004, 102);
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (13, 1004, 105);

-- Student 1005: registered in 101 with NO ExamResult yet (pending grade)
INSERT INTO exam_manager.Register (id, student_id, course_id) VALUES (9, 1005, 101);

COMMIT;


-- =====================================================================
-- PART C: Run as exam_manager (Exams, ExamResults, Warnings)
-- =====================================================================

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

-- 1. Insert Exams (Courses 105 & 106 intentionally have no exams for F7 testing)
INSERT INTO Exams (id, course_id, exam_date, exam_type) VALUES (1, 101, DATE '2026-11-10', 'Midterm');
INSERT INTO Exams (id, course_id, exam_date, exam_type) VALUES (2, 101, DATE '2027-01-12', 'Final');
INSERT INTO Exams (id, course_id, exam_date, exam_type) VALUES (3, 102, DATE '2027-01-15', 'Final');
INSERT INTO Exams (id, course_id, exam_date, exam_type) VALUES (4, 103, DATE '2027-01-18', 'Final');
INSERT INTO Exams (id, course_id, exam_date, exam_type) VALUES (5, 104, DATE '2027-01-20', 'Final');

-- 2. Insert ExamResults
-- Graded rows (for F2, F4, F6, F10A)
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (1, 1, 92, 'A', 'Pass');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (2, 2, 84, 'B', 'Pass');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (3, 3, 52, 'F', 'Fail');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (4, 4, 45, 'F', 'Fail');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (5, 5, 50, 'F', 'Fail');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (6, 6, 58, 'F', 'Fail');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (7, 7, 74, 'C', 'Pass');
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (8, 8, 60, 'D', 'Pass');

-- Ungraded rows (grade & status NULL -> ready for Abdullah F3 & Mohamed Hany F8)
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (9, 10, 88, NULL, NULL);
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (10, 11, 95, NULL, NULL);
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (11, 12, 72, NULL, NULL);
INSERT INTO ExamResults (id, registration_id, exam_score, grade, status) VALUES (12, 13, 65, NULL, NULL);

-- 3. Insert Warnings (for Marwan F9 testing)
-- Student 1004 has 3 warnings -> qualifies for Suspension
INSERT INTO Warnings (student_id, warning_reason) VALUES (1004, 'Low attendance in Programming Fundamentals');
INSERT INTO Warnings (student_id, warning_reason) VALUES (1004, 'Missed Midterm exam without excuse');
INSERT INTO Warnings (student_id, warning_reason) VALUES (1004, 'Academic misconduct notice');

-- Student 1003 has 2 warnings -> boundary test (must NOT be suspended)
INSERT INTO Warnings (student_id, warning_reason) VALUES (1003, 'Low attendance warning 1');
INSERT INTO Warnings (student_id, warning_reason) VALUES (1003, 'Academic probation notice');

COMMIT;

-- Quick verification
SELECT 'Professors' AS tbl, COUNT(*) AS cnt FROM Professors
UNION ALL SELECT 'Courses', COUNT(*) FROM Courses
UNION ALL SELECT 'Students', COUNT(*) FROM Students
UNION ALL SELECT 'Register', COUNT(*) FROM Register
UNION ALL SELECT 'Exams', COUNT(*) FROM Exams
UNION ALL SELECT 'ExamResults', COUNT(*) FROM ExamResults
UNION ALL SELECT 'Warnings', COUNT(*) FROM Warnings;