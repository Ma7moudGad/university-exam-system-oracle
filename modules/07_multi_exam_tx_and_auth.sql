-- =====================================================================
-- Module 07: Multi-Exam Transactions & Grade Authorization
-- Owner: Mohamed Hany
-- Features: Feature 10B (Trigger) + Feature 8 (Transaction Block)
-- =====================================================================

-- =====================================================================
-- SECTION 1: Feature 10B — Grade Authorization Trigger (Merge Step 3)
-- Run as: exam_manager
-- =====================================================================
CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

CREATE OR REPLACE TRIGGER trg_auth_grade_update
BEFORE UPDATE OF grade ON ExamResults
FOR EACH ROW
DECLARE
    v_has_role NUMBER := 0;
BEGIN
    IF SYS_CONTEXT('USERENV', 'SESSION_USER') = 'EXAM_MANAGER' THEN
        RETURN;
    END IF;

    SELECT COUNT(*)
      INTO v_has_role
      FROM sys.dba_role_privs
     WHERE grantee = SYS_CONTEXT('USERENV', 'SESSION_USER')
       AND granted_role = 'GRADE_AUTH_ROLE';

    IF v_has_role = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Unauthorized: only GRADE_AUTH_ROLE or exam_manager can update grades.'
        );
    END IF;
END;
/

-- =====================================================================
-- SECTION 2: Feature 8 — Multi-Exam Grade Update Block (Merge Step 5)
-- Run as: exam_manager (authorized user)
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    TYPE t_grade_rec IS RECORD (
        reg_id NUMBER,
        score  NUMBER
    );
    TYPE t_grade_list IS TABLE OF t_grade_rec;
    TYPE t_seen_map   IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;

    v_updates t_grade_list := t_grade_list(
        t_grade_rec(11, 95),
        t_grade_rec(12, 72),
        t_grade_rec(13, 65)
    );
    v_seen    t_seen_map;
    v_grade   VARCHAR2(2);
    v_status  VARCHAR2(10);
BEGIN
    IF v_updates.COUNT = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No registrations provided. Nothing to update.');
        RETURN;
    END IF;

    FOR i IN 1 .. v_updates.COUNT LOOP
        IF v_seen.EXISTS(v_updates(i).reg_id) THEN
            RAISE_APPLICATION_ERROR(-20004, 'Duplicate registration_id: ' || v_updates(i).reg_id);
        END IF;
        v_seen(v_updates(i).reg_id) := TRUE;

        IF v_updates(i).score IS NULL OR v_updates(i).score < 0 OR v_updates(i).score > 100 THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                'Invalid score (' || NVL(TO_CHAR(v_updates(i).score), 'NULL') ||
                ') for registration_id ' || v_updates(i).reg_id
            );
        END IF;

        IF v_updates(i).score >= 90 THEN
            v_grade := 'A';
        ELSIF v_updates(i).score >= 80 THEN
            v_grade := 'B';
        ELSIF v_updates(i).score >= 70 THEN
            v_grade := 'C';
        ELSIF v_updates(i).score >= 60 THEN
            v_grade := 'D';
        ELSE
            v_grade := 'F';
        END IF;

        v_status := CASE WHEN v_updates(i).score >= 60 THEN 'Pass' ELSE 'Fail' END;

        UPDATE ExamResults
           SET exam_score = v_updates(i).score,
               grade      = v_grade,
               status     = v_status
         WHERE registration_id = v_updates(i).reg_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'registration_id not found: ' || v_updates(i).reg_id);
        END IF;

        DBMS_OUTPUT.PUT_LINE('Updated registration_id ' || v_updates(i).reg_id || ' -> ' || v_grade);
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('All ' || v_updates.COUNT || ' records committed successfully.');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Transaction rolled back (0 changes saved). Reason: ' || SQLERRM);
END;
/

-- =====================================================================
-- SECTION 3: Test Cases (Positive & Negative for F10B & F8)
-- =====================================================================

-- [Test 10B Positive] Authorized user updates grade (as exam_manager)
UPDATE ExamResults SET grade = 'D', status = 'Pass' WHERE registration_id = 13;
ROLLBACK;

-- Test 10B negative and edge case with unauthorized user1
GRANT SELECT, UPDATE ON ExamResults TO user1;

CONNECT user1/user123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;

-- Updating grade must be rejected by F10B trigger
BEGIN
    UPDATE exam_manager.ExamResults SET grade = 'A' WHERE registration_id = 13;
    DBMS_OUTPUT.PUT_LINE('ERROR: unauthorized grade update should have failed');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Test 10B Negative (expected block): ' || SQLERRM);
END;
/

-- Updating exam_score only (without touching grade) must succeed
UPDATE exam_manager.ExamResults SET exam_score = 66 WHERE registration_id = 13;
ROLLBACK;

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
REVOKE SELECT, UPDATE ON ExamResults FROM user1;

-- [Test 8 Negative] 3rd score invalid (150) -> full batch rollback
SET SERVEROUTPUT ON;
DECLARE
    TYPE t_grade_rec IS RECORD (reg_id NUMBER, score NUMBER);
    TYPE t_grade_list IS TABLE OF t_grade_rec;

    v_updates t_grade_list := t_grade_list(
        t_grade_rec(10, 91),
        t_grade_rec(11, 85),
        t_grade_rec(12, 150)
    );
    v_grade   VARCHAR2(2);
    v_status  VARCHAR2(10);
BEGIN
    FOR i IN 1 .. v_updates.COUNT LOOP
        IF v_updates(i).score IS NULL OR v_updates(i).score < 0 OR v_updates(i).score > 100 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Invalid score for registration_id ' || v_updates(i).reg_id);
        END IF;

        IF v_updates(i).score >= 90 THEN v_grade := 'A';
        ELSIF v_updates(i).score >= 80 THEN v_grade := 'B';
        ELSIF v_updates(i).score >= 70 THEN v_grade := 'C';
        ELSIF v_updates(i).score >= 60 THEN v_grade := 'D';
        ELSE v_grade := 'F';
        END IF;

        v_status := CASE WHEN v_updates(i).score >= 60 THEN 'Pass' ELSE 'Fail' END;

        UPDATE ExamResults
           SET exam_score = v_updates(i).score, grade = v_grade, status = v_status
         WHERE registration_id = v_updates(i).reg_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'registration_id not found: ' || v_updates(i).reg_id);
        END IF;
    END LOOP;

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Negative Test Rolled Back: ' || SQLERRM);
END;
/

SELECT TO_CHAR(id) AS id,
       TO_CHAR(registration_id) AS reg_id,
       TO_CHAR(exam_score) AS score,
       grade,
       status
FROM ExamResults
WHERE registration_id IN (10, 11, 12, 13);