resource "google_data_catalog_taxonomy" "pii_taxonomy" {
  display_name           = "${var.resource_prefix}_pii_taxonomy_${var.env}"
  description             = "Governs access to raw PII columns across the batch medallion pipeline"
  project                 = var.project_id
  region                  = var.region
  activated_policy_types  = ["FINE_GRAINED_ACCESS_CONTROL"]
}

resource "google_data_catalog_policy_tag" "pii_direct_identifier" {
  taxonomy     = google_data_catalog_taxonomy.pii_taxonomy.id
  display_name = "pii_direct_identifier"
  description  = "Directly identifying customer PII: email, full name, phone. Restricted to the PII reader role only."
}

# Principals who legitimately need raw PII (e.g. a Trust & Safety or
# Customer Support team's service account) get bound to this role — every
# other reader (analysts, BI tools, most service accounts) sees an access
# error on these specific columns while still querying the rest of the row.
resource "google_data_catalog_policy_tag_iam_member" "pii_fine_grained_reader" {
  policy_tag = google_data_catalog_policy_tag.pii_direct_identifier.id
  role       = "roles/datacatalog.categoryFineGrainedReader"
  member     = "group:pii-authorized-readers@${var.project_id}.iam.gserviceaccount.com"
  # Replace with a real IAM group before applying in prod — this is a
  # placeholder principal, not a functioning group by default.
}

output "pii_policy_tag_id" {
  value       = google_data_catalog_policy_tag.pii_direct_identifier.id
  description = "Pass to scripts/apply_column_policy_tags.py --policy-tag-id"
}
