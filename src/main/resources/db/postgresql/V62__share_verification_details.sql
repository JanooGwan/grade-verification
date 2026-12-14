-- Existing rows retain their complete JSON. Only compatible new SYU scenarios share a body.
ALTER TABLE verification_run
    ADD COLUMN requires_review boolean NOT NULL DEFAULT false,
    ADD COLUMN detail_slot integer,
    ADD COLUMN shared_slot integer,
    ADD COLUMN detail_suffix text,
    ADD CONSTRAINT verification_detail_shape CHECK (
        (detail_slot IS NULL) = (detail_suffix IS NULL)
        AND (detail_slot IS NULL OR shared_slot IS NULL)
        AND ((detail_slot IS NULL AND shared_slot IS NULL)
             OR (student_id IS NOT NULL AND source_import_id IS NOT NULL))
    ),
    ADD CONSTRAINT verification_detail_owner UNIQUE (source_import_id, student_id, detail_slot),
    ADD CONSTRAINT verification_detail_reference FOREIGN KEY (source_import_id, student_id, shared_slot)
        REFERENCES verification_run (source_import_id, student_id, detail_slot);

CREATE INDEX verification_shared_slot ON verification_run(source_import_id, student_id, shared_slot)
    WHERE shared_slot IS NOT NULL;

-- Also populate flags when a legacy writer omits the column. Node sends the flag directly.
ALTER TABLE verification_run ALTER COLUMN requires_review DROP DEFAULT;
CREATE FUNCTION set_verification_review() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    warnings jsonb;
BEGIN
    IF NEW.source_import_id IS NOT NULL AND NEW.result_json IS JSON OBJECT THEN
        warnings := NEW.result_json::jsonb -> 'warnings';
    END IF;
    NEW.requires_review := coalesce(jsonb_typeof(warnings) = 'array' AND warnings ? '동일한 평균과 우선순위의 교과가 선택 경계에 있어 Java와 선택 결과가 달라질 수 있습니다. 규칙의 교과 우선순위를 확인해 주세요.', false);
    RETURN NEW;
END
$$;
-- Explicit qualification also resolves the trigger function in a temporary test schema.
DO $ddl$
BEGIN
    EXECUTE format('CREATE TRIGGER verification_review_insert BEFORE INSERT ON verification_run
        FOR EACH ROW WHEN (NEW.requires_review IS NULL) EXECUTE FUNCTION %I.set_verification_review()',current_schema());
    EXECUTE format('CREATE TRIGGER verification_review_update BEFORE UPDATE OF result_json ON verification_run
        FOR EACH ROW WHEN (NEW.detail_slot IS NULL AND NEW.shared_slot IS NULL) EXECUTE FUNCTION %I.set_verification_review()',current_schema());
END
$ddl$;

UPDATE verification_run SET requires_review=true
WHERE source_import_id IS NOT NULL AND CASE WHEN result_json IS JSON OBJECT THEN
    (result_json::jsonb -> 'warnings') @> '["동일한 평균과 우선순위의 교과가 선택 경계에 있어 Java와 선택 결과가 달라질 수 있습니다. 규칙의 교과 우선순위를 확인해 주세요."]'::jsonb ELSE false END;

CREATE INDEX verification_requires_review ON verification_run(source_import_id, id) WHERE requires_review;

-- Text concatenation preserves the original JSON field order, scale and exact bigint tokens.
-- The correlated lookup runs only for a shared peer when the caller asks for the JSON.
CREATE VIEW verification_run_full AS
SELECT v.id,v.student_id,v.source_import_id,v.application_id,v.rule_id,v.rule_version,
       v.final_score,v.average_grade,v.included_course_count,v.excluded_course_count,
       CASE WHEN v.detail_slot IS NOT NULL THEN left(v.result_json,-1) || v.detail_suffix
            WHEN v.shared_slot IS NOT NULL THEN left(v.result_json,-1) || (
                SELECT owner.detail_suffix FROM verification_run owner
                WHERE owner.source_import_id=v.source_import_id AND owner.student_id=v.student_id
                  AND owner.detail_slot=v.shared_slot)
            ELSE v.result_json END AS result_json,
       v.export_summary_json,v.created_at,v.requires_review
FROM verification_run v;
