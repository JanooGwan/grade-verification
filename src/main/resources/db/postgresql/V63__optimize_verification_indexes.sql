-- Seek saved pages by applicant number across universities. The existing
-- university/year index cannot provide this order for an arbitrary import.
CREATE INDEX student_verification_order ON student (applicant_number, id);

-- The imported schema also has a non-unique file-first index. Keep the
-- student-first unique key used by ON CONFLICT, and the manual course lookup.
-- Do nothing if either definition differs from the known imported schema.
DO $migration$
DECLARE
    redundant regclass;
BEGIN
    SELECT idx.indexrelid INTO redundant
    FROM pg_index idx JOIN pg_class c ON c.oid=idx.indexrelid
    WHERE idx.indrelid='student_transcript_course'::regclass
      AND c.relname='idx_7813a67d6847af4724a14c73'
      AND NOT idx.indisunique AND NOT idx.indisreplident AND NOT idx.indisclustered
      AND NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conindid=idx.indexrelid)
      AND split_part(pg_get_indexdef(idx.indexrelid),' USING ',2)
        ='btree (source_file_name, student_id, source_row_number)'
      AND EXISTS (
        SELECT 1 FROM pg_index keep WHERE keep.indrelid=idx.indrelid
          AND keep.indisunique AND keep.indisvalid AND keep.indisready AND keep.indimmediate
          AND split_part(pg_get_indexdef(keep.indexrelid),' USING ',2)
            ='btree (student_id, source_file_name, source_row_number)'
      );
    IF redundant IS NOT NULL THEN
        EXECUTE format('DROP INDEX %s',redundant);
    END IF;
END
$migration$;
