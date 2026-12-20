CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;

-- =====================================================================
-- Module 03: Registration Eligibility & Exam Scheduling
-- Author: Ahmed Wael
-- Features: Feature 2 (Prerequisite Trigger), Feature 7 (Exam Schedule)
-- =====================================================================


-- =====================================================================
-- FEATURE 2: Exam Eligibility Validation Trigger
-- Runs before any row is inserted into Register.
-- Checks whether the target course has a direct prerequisite in Courses.
-- If prerequisite_course_id is NULL, the insert proceeds normally.
-- Otherwise, confirms the student has status = 'Pass' in ExamResults
-- for that prerequisite course; if not, raises an application error
-- so Oracle rolls back the statement (including Bola's F5 audit row).
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_check_registration_prereq
BEFORE INSERT ON Register
FOR EACH ROW
DECLARE
    v_prereq_course_id Courses.prerequisite_course_id%TYPE;
    v_passed_count     NUMBER := 0;
BEGIN
    SELECT prerequisite_course_id
    INTO v_prereq_course_id
    FROM Courses
    WHERE id = :NEW.course_id;

    -- Allow registration immediately when no prerequisite exists
    IF v_prereq_course_id IS NULL THEN
        RETURN;
    END IF;

    -- Check if the student passed the direct prerequisite course
    SELECT COUNT(*)
    INTO v_passed_count
    FROM Register r
    JOIN ExamResults er ON r.id = er.registration_id
    WHERE r.student_id = :NEW.student_id
      AND r.course_id = v_prereq_course_id
      AND er.status = 'Pass';

    IF v_passed_count = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Registration denied: Student ' || :NEW.student_id ||
            ' has not passed prerequisite course ' || v_prereq_course_id || '.'
        );
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Registration denied: Course ID ' || :NEW.course_id || ' does not exist.'
        );
END;
/


-- =====================================================================
-- FEATURE 7: Exam Schedule Management Block
-- Takes a course_id, fetches the course name and all scheduled exams
-- from Exams, and prints them via DBMS_OUTPUT.PUT_LINE.
-- Handles courses with no scheduled exams and invalid course IDs.
-- =====================================================================
DECLARE
    v_target_course_id Courses.id%TYPE := 101;
    v_course_title     Courses.name%TYPE;
    v_scheduled_count  NUMBER := 0;
BEGIN
    SELECT name
    INTO v_course_title
    FROM Courses
    WHERE id = v_target_course_id;

    DBMS_OUTPUT.PUT_LINE('Exam Schedule for ' || v_course_title || ' (Course ' || v_target_course_id || '):');

    FOR rec IN (
        SELECT exam_date, exam_type
        FROM Exams
        WHERE course_id = v_target_course_id
        ORDER BY exam_date
    ) LOOP
        v_scheduled_count := v_scheduled_count + 1;
        DBMS_OUTPUT.PUT_LINE(
            v_scheduled_count || '. ' || rec.exam_type ||
            ' - ' || TO_CHAR(rec.exam_date, 'YYYY-MM-DD')
        );
    END LOOP;

    IF v_scheduled_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No exams scheduled for this course.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ID ' || v_target_course_id || ' does not exist.');
END;
/


-- =====================================================================
-- TEST CASES (Feature 2 & Feature 7)
-- =====================================================================

-- F2 Positive: Student 1004 passed Course 102 (score 60/D) -> allowed into 104
INSERT INTO Register (id, student_id, course_id) VALUES (20, 1004, 104);

-- F2 Edge: Course 105 has NULL prerequisite -> allowed for Student 1005
INSERT INTO Register (id, student_id, course_id) VALUES (21, 1005, 105);

-- F2 Negative: Student 1002 failed Course 101 -> blocked from Course 103
BEGIN
    INSERT INTO Register (id, student_id, course_id) VALUES (22, 1002, 103);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('F2 Negative (Failed Prereq): ' || SQLERRM);
END;
/

-- F2 Negative: Student 1005 has not passed Course 102 -> blocked from Course 104
BEGIN
    INSERT INTO Register (id, student_id, course_id) VALUES (23, 1005, 104);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('F2 Negative (Missing Prereq): ' || SQLERRM);
END;
/

-- Roll back test rows so seed data stays clean for final merge
ROLLBACK;

-- F7 Negative: Valid course with zero scheduled exams (Course 105)
DECLARE
    v_target_course_id Courses.id%TYPE := 105;
    v_course_title     Courses.name%TYPE;
    v_scheduled_count  NUMBER := 0;
BEGIN
    SELECT name INTO v_course_title FROM Courses WHERE id = v_target_course_id;
    DBMS_OUTPUT.PUT_LINE('Exam Schedule for ' || v_course_title || ' (Course ' || v_target_course_id || '):');

    FOR rec IN (
        SELECT exam_date, exam_type
        FROM Exams
        WHERE course_id = v_target_course_id
        ORDER BY exam_date
    ) LOOP
        v_scheduled_count := v_scheduled_count + 1;
        DBMS_OUTPUT.PUT_LINE(v_scheduled_count || '. ' || rec.exam_type || ' - ' || TO_CHAR(rec.exam_date, 'YYYY-MM-DD'));
    END LOOP;

    IF v_scheduled_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No exams scheduled for this course.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ID ' || v_target_course_id || ' does not exist.');
END;
/

-- F7 Edge: Non-existent course ID (999)
DECLARE
    v_target_course_id Courses.id%TYPE := 999;
    v_course_title     Courses.name%TYPE;
    v_scheduled_count  NUMBER := 0;
BEGIN
    SELECT name INTO v_course_title FROM Courses WHERE id = v_target_course_id;
    DBMS_OUTPUT.PUT_LINE('Exam Schedule for ' || v_course_title || ' (Course ' || v_target_course_id || '):');

    FOR rec IN (
        SELECT exam_date, exam_type
        FROM Exams
        WHERE course_id = v_target_course_id
        ORDER BY exam_date
    ) LOOP
        v_scheduled_count := v_scheduled_count + 1;
        DBMS_OUTPUT.PUT_LINE(v_scheduled_count || '. ' || rec.exam_type || ' - ' || TO_CHAR(rec.exam_date, 'YYYY-MM-DD'));
    END LOOP;

    IF v_scheduled_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No exams scheduled for this course.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ID ' || v_target_course_id || ' does not exist.');
END;
/