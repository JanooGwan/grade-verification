-- Seek saved pages by applicant number across universities. The existing
-- university/year index cannot provide this order for an arbitrary import.
CREATE INDEX student_verification_order ON student (applicant_number, id);

-- Retain existing course indexes. Smaller queries can use the file-first index.
