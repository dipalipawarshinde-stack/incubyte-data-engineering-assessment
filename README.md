# Incubyte Data Craftsperson Assessment — Snowflake Solution

## Objective

Build a Snowflake-based member-data pipeline that lands source records, applies typed transformations and derived fields, selects the latest eligible member profile for country routing, parses a semi-structured redemption JSON feed, joins redemptions to member profiles, and runs data-quality checks.

## Assessment scope covered

- DDL for raw/landing, staging, and country-specific target tables.
- Age derived from date of birth (DOB).
- `STALE_MEMBER` set when more than 90 days have elapsed since the last flight date.
- Invalid date handling and record status/error message in staging.
- Latest-record selection and routing to Australia, India, and USA target tables.
- JSON ingestion into a Snowflake `VARIANT` column, array flattening, and structured staging.
- Extraction and staging of nested reward details, including reward type and reward name.
- Redemption-to-member joining and data-quality checks.

## Repository layout

```text
.
├── README.md
├── docs/
├── sql/
│   ├── 01_create_tables.sql
│   ├── 02_load_member_raw.sql
│   ├── 03_transform_member_staging.sql
│   ├── 04_latest_record_and_country_targets.sql
│   ├── 05_redemption_json_ingest_and_flatten.sql
│   ├── 06_redemption_member_join.sql
│   └── 07_data_quality_checks.sql
└── sample_data/
    ├── AUS.xlsx
    ├── IND.xlsx
    ├── USA.xlsx
    ├── RAW_MEMBER_DATA_LOAD.csv
    └── redemption.json
```

## Snowflake execution order

1. Run `sql/01_create_tables.sql`.

2. Open `sql/02_load_member_raw.sql`.
   - First, run the file-format and stage-creation statements.
   - Upload `sample_data/RAW_MEMBER_DATA_LOAD.csv` to `@INCUBYTE_DB.LOYALTY.MEMBER_STAGE` using Snowsight.
   - Then run the remaining `COPY INTO` and verification statements.

3. Run `sql/03_transform_member_staging.sql`.

4. Run `sql/04_latest_record_and_country_targets.sql`.

5. Open `sql/05_redemption_json_ingest_and_flatten.sql`.
   - First, run the JSON file-format and stage-creation statements.
   - Upload `sample_data/redemption.json` to `@INCUBYTE_DB.LOYALTY.REDEMPTION_STAGE` using Snowsight.
   - Then run the remaining JSON ingestion, flattening, and staging statements.

6. Run `sql/06_redemption_member_join.sql`.

7. Run `sql/07_data_quality_checks.sql` and review the outputs.

Use a Snowflake worksheet with the required database, schema, warehouse, and stage privileges. Check stage upload paths and file names before executing ingestion statements. Do not rerun append-style ingestion statements for an already ingested file or batch without first implementing a batch-aware `MERGE` or duplicate guard.

## Sample results observed

| Check | Observed result |
|---|---:|
| Raw member rows | 9 |
| Staging member rows | 9 (8 valid, 1 invalid) |
| Latest valid member profiles | 7 |
| Australia target | 2 |
| India target | 3 |
| USA target | 2 |
| Raw redemption JSON documents | 1 |
| Flattened redemption transactions | 5 |
| Redemption transactions joined to profiles | 5 |
| Redemption records with reward type and reward name populated | 5 |

The invalid member row in the supplied sample has an invalid enrollment date (`2021-13-13`), so the staging logic marks it invalid rather than silently inventing a date.

## Important assumptions and limitations

1. **Latest member matching key:** The supplied sample reuses `MEMBER_ID` values across countries and does not provide a confirmed globally unique member identifier. For this assessment demonstration, the latest-record view partitions by `MEMBER_NAME`. This is an explicit fallback assumption, not a production-safe identity strategy. A confirmed enterprise-wide member key should replace it when available.
2. **Latest-record ordering:** No reliable source `UPDATED_AT` field was provided. `ENROLLMENT_DATE` is used as the primary date proxy and `LAST_FLIGHT_DATE` as a tie-breaker. A true source modification timestamp or sequence is preferred in production.
3. **Redemption JSON:** The assessment email supplied member files but did not include a redemption JSON file. The `redemption.json` included here is an illustrative test fixture created for demonstrating JSON ingestion and flattening, not an Incubyte-provided source feed.
4. **Redemption join:** `MEMBER_ID` and `COUNTRY` are both used because member IDs repeat across country datasets.
5. **Field mapping:** The JSON `source_system` field is mapped to `PARTNER`, `points_used` to `MILES_REDEEMED`, `reward.reward_type` to `REWARD_TYPE`, and `reward.reward_name` to `REWARD_NAME`.
6. **Null last-flight date:** The current transformation sets `STALE_MEMBER` to `FALSE` when the last-flight date is missing. This is an implementation assumption; an alternative policy is to represent the flag as unknown (`NULL`).
7. **Age:** Age is computed as of the execution date. A missing, future, or invalid DOB results in a NULL age.
8. **Member raw load:** `RAW_MEMBER_DATA_LOAD.csv` is the combined normalized file used for the Snowflake sample load. Original country sample files are retained in `sample_data/` for traceability.

## Data-quality checks

The validation script checks:

- mandatory redemption columns;
- duplicate transaction keys using `BATCH_ID` + `TXN_ID`;
- zero or negative points;
- unexpected or missing redemption statuses;
- redemption transactions without a valid matching member profile;
- duplicate member names across country target tables;
- valid/invalid member staging counts;
- mandatory member fields in staging;
- member key uniqueness using `SOURCE_COUNTRY` + `MEMBER_ID`; and
- country-specific target row counts.

**Note:** The mandatory member-field validation is expected to identify one invalid sample record (Jonnathan) because the enrollment date cannot be parsed. This is an intentional data-quality finding, not an unexpected pipeline failure.

A query returning no rows indicates that no record violated that particular rule in the current sample. It does not prove that all possible production data defects are covered; rules should be extended with business-owner input.

## AI assistance and engineering ownership

The assessment explicitly invites candidates to use AI tools. Any AI-assisted code should be reviewed, understood, tested, and adapted by the candidate. The assumptions and implementation choices above should be explained transparently during the live demonstration.
