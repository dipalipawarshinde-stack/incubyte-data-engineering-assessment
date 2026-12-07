# Incubyte Data Engineer Technical Assessment — Snowflake Solution

## 1. Objective

Build a Snowflake-based data pipeline for the SkyPoints airline loyalty program. The solution lands member-profile and redemption data, applies transformations and derived fields, routes eligible members to country-specific tables, flattens semi-structured JSON redemption data, demonstrates the member-profile join, and runs data-quality checks.

The assessment describes two daily source feeds: a delimited flat file containing member profiles and a JSON feed containing redemption transactions. The implementation uses the supplied country sample files and two JSON fixtures, described below.

## 2. Assessment requirements addressed

- DDL for raw/landing, staging, and country-specific target tables.
- Derived `AGE` from date of birth (`DOB`).
- `STALE_MEMBER` set to `TRUE` when more than 90 days have elapsed since the last flight date.
- Handling of invalid dates and record status/error information in member staging.
- Latest-record selection and routing to Australia, India, and USA target tables.
- Loading JSON into a Snowflake `VARIANT` column and flattening the nested redemption array.
- Extraction of reward type and reward name from the illustrative demo JSON.
- Redemption-to-member join examples and data-quality checks.
- A high-level design for processing high-volume daily feeds, including batch tracking and incremental member-target processing.

## 3. Repository layout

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
├── scalability/
│   ├── 01_batch_control.sql
│   └── 02_incremental_member_targets.sql
└── sample_data/
    ├── AUS.xlsx
    ├── IND.xlsx
    ├── USA.xlsx
    ├── RAW_MEMBER_DATA_LOAD.csv
    ├── redemption.json
    └── redemption_assessment_sample.json
```

## 4. Snowflake environment and objects

The demonstration uses:

- Database: `INCUBYTE_DB`
- Schema: `LOYALTY`
- Warehouse: `INCUBYTE_WH`
- Member raw table: `RAW_MEMBER_DATA`
- Member staging table: `STG_MEMBER_DATA`
- Country targets: `TABLE_AUSTRALIA`, `TABLE_INDIA`, `TABLE_USA`
- Latest-member view: `VW_LATEST_MEMBER_RECORDS`
- Batch tracking table: `BATCH_CONTROL`
- Redemption raw table: `RAW_REDEMPTION_DATA`
- Redemption staging table: `STG_REDEMPTION_DATA`
- Redemption stage: `REDEMPTION_STAGE`
- JSON file format: `REDEMPTION_JSON_FORMAT`

Use a Snowflake role with the required database, schema, warehouse, table, stage, and file-format privileges.

## 5. Execution sequence

Run the scripts in the following order when setting up the demonstration in a clean Snowflake schema. Before running append-style load statements, check whether the relevant file or batch has already been loaded.

1. **`sql/01_create_tables.sql`**  
   Create the database objects, raw tables, staging tables, and country target tables.

2. **`scalability/01_batch_control.sql`**  
   Create the `BATCH_CONTROL` table used to track member flat-file and redemption JSON batches, source files, record counts, and processing statuses.

3. **`sql/02_load_member_raw.sql`**  
   - Create the member file format and stage.
   - Upload `sample_data/RAW_MEMBER_DATA_LOAD.csv` to `@INCUBYTE_DB.LOYALTY.MEMBER_STAGE` using Snowsight.
   - Run the `COPY INTO` statement and the verification queries.

4. **`sql/03_transform_member_staging.sql`**  
   Parse and validate member dates, derive age and stale-member status, and assign valid/invalid record status.

5. **`sql/04_latest_record_and_country_targets.sql`**  
   Create or replace the latest-member view and populate the Australia, India, and USA target tables. This is the baseline full-refresh implementation used for the assessment sample.

6. **`sql/05_redemption_json_ingest_and_flatten.sql`**  
   - Create or confirm `REDEMPTION_JSON_FORMAT` and `REDEMPTION_STAGE`.
   - Upload both `redemption.json` and `redemption_assessment_sample.json` to `@INCUBYTE_DB.LOYALTY.REDEMPTION_STAGE`.
   - Load each fixture into `RAW_REDEMPTION_DATA` using its corresponding file-specific, duplicate-guarded load statement.
   - Flatten the `redemptions` array and insert the resulting transaction rows into `STG_REDEMPTION_DATA`.
   - Verify the raw document count and the flattened transaction rows by batch.

   **Reproducibility note:** In the demonstrated Snowflake account, the five-transaction `redemption.json` fixture had already been loaded before the original assessment JSON was added. The original assessment fixture was subsequently loaded as a separate raw document and its two transactions were inserted into staging. When rebuilding in a clean account, ensure the raw-load statements cover both files before running the flattening step.

7. **`sql/06_redemption_member_join.sql`**  
   Run the join examples. The illustrative demo fixture can be joined using `MEMBER_ID` and `COUNTRY`. The original assessment JSON example does not contain a country field and must be treated separately, as explained in Section 8.

8. **`sql/07_data_quality_checks.sql`**  
   Run the validation queries and review each result. The allowed redemption statuses in the validation logic must include the statuses present in both fixtures: `COMPLETED`, `PENDING`, `SUCCESS`, and `FAILED`.

9. **Register and process member batches using `BATCH_CONTROL` and `scalability/02_incremental_member_targets.sql`.**  
   After a new member file has been loaded and staged, register its `BATCH_ID`, `FEED_TYPE`, and `SOURCE_FILE` in `BATCH_CONTROL` as a separate source-file entry, using a staging status of `STAGED` or `STAGED_WITH_INVALIDS`. In the demonstrated run, the three country files share one member `BATCH_ID` and are distinguished by `SOURCE_FILE`. Run `scalability/02_incremental_member_targets.sql` to identify affected members, select their latest valid profiles across the available staging history, and replace those members in the country-specific target tables. Verify target counts and member country placement before changing the batch status to `TARGET_UPDATED`.

10. **Track redemption batches in `BATCH_CONTROL`.**  
    After each JSON file has been loaded and flattened, register its batch with `FEED_TYPE = 'REDEMPTION_JSON'`. Compare the expected transaction count with the actual staging count and check for duplicate transaction keys. Mark a JSON batch `PROCESSED` only after those checks pass.

    **Demonstration note:** The member and JSON batch registrations and final status transitions were carried out with separate SQL statements in the Snowflake worksheet. The repository contains the batch-control DDL and incremental member-target script; it does not yet contain a separate automated JSON batch-processing script or orchestration procedure.

For repeatable execution, use batch identifiers and stable business keys with `MERGE` logic or duplicate guards. Do not rerun append-style ingestion statements blindly; doing so can create duplicate records. The incremental member-target script selects only batches whose status is `STAGED` or `STAGED_WITH_INVALIDS`, so already completed batches marked `TARGET_UPDATED` are not selected again.

## 6. Member-data processing

### Raw and staging layers

The combined normalized file `RAW_MEMBER_DATA_LOAD.csv` is loaded into `RAW_MEMBER_DATA`. The transformation script parses the incoming date values, derives `AGE`, calculates `STALE_MEMBER`, and records whether each row is valid or invalid. Invalid values are retained for investigation rather than silently converted into invented values.

### Derived fields

- `AGE` is calculated from `DOB` as of the date the transformation runs. Missing, invalid, or future dates of birth result in `NULL` age.
- `STALE_MEMBER` is `TRUE` when the parsed last-flight date is more than 90 days before the processing date. The current implementation sets it to `FALSE` when the last-flight date is missing; this is an explicit implementation assumption.

### Latest record and country routing

The latest-member view filters to valid member records, selects the latest available record for each member using the available date fields, and routes the resulting records to `TABLE_AUSTRALIA`, `TABLE_INDIA`, and `TABLE_USA` based on country.

The source specification marks `Member Name` as the key column and `Member ID` as mandatory but not a key. The supplied country samples also reuse IDs such as `1`, `2`, and `3` across countries. In this implementation, `MEMBER_NAME` is used as a fallback partitioning key for latest-record selection, while `SOURCE_COUNTRY + MEMBER_ID` is checked as a sample-specific composite identifier. This is a documented assumption, not a universally reliable enterprise identity design. A stable, globally unique member key should be agreed with the source system for production use.

The sample does not provide a reliable source `UPDATED_AT` timestamp. `ENROLLMENT_DATE` is therefore used as the primary ordering field and `LAST_FLIGHT_DATE` as a tie-breaker. A source modification timestamp or monotonically increasing source sequence would be preferable.

## 7. Redemption JSON processing

Two JSON fixtures are retained in `sample_data/` because they demonstrate different aspects of the assessment.

### 7.1 Original assessment JSON fixture

`redemption_assessment_sample.json` follows the JSON example in the technical assessment. It has `member_id` and `feed_date` at the document level and a `redemptions` array containing `txn_id`, `txn_date`, `partner`, `miles_redeemed`, and `status`.

The document was loaded into `RAW_REDEMPTION_DATA` as one `VARIANT` record. Its two array elements were flattened into two rows in `STG_REDEMPTION_DATA`:

| Member ID | Transaction ID | Transaction date | Partner | Miles redeemed | Status |
|---|---|---|---|---:|---|
| 223457 | RX10091 | 2024-01-10 | AeroLink | 12,000 | COMPLETED |
| 223457 | RX10092 | 2024-01-13 | SkyPoints | 5,000 | PENDING |

This original example does not supply `COUNTRY`, `REWARD_TYPE`, or `REWARD_NAME`; those fields are therefore `NULL` for these two rows.

### 7.2 Illustrative demo JSON fixture

`redemption.json` is an additional illustrative fixture used to demonstrate a richer payload and a successful join with the supplied country sample records. It includes fields such as `batch_id`, `source_system`, `country`, `redemption_id`, `redemption_date`, `points_used`, and nested `reward` details.

The transformation maps the demo payload as follows:

| JSON field | Staging column |
|---|---|
| `member_id` | `MEMBER_ID` |
| `feed_date` | `FEED_DATE` |
| `redemption_id` (or `txn_id`) | `TXN_ID` |
| `redemption_date` (or `txn_date`) | `TXN_DATE` |
| `source_system` (or `partner`) | `PARTNER` |
| `points_used` (or `miles_redeemed`) | `MILES_REDEEMED` |
| `status` | `STATUS` |
| `country` | `COUNTRY` |
| `reward.reward_type` | `REWARD_TYPE` |
| `reward.reward_name` | `REWARD_NAME` |

Snowflake `LATERAL FLATTEN` converts each element in the JSON `redemptions` array into an individual row. `TRY_TO_DATE` is used to parse date strings safely. The original JSON is retained in the raw `VARIANT` column for traceability.

## 8. Redemption-to-member join and key considerations

For the five-row illustrative demo fixture, the join uses both `MEMBER_ID` and `COUNTRY` because the supplied country datasets reuse member IDs across countries. All five demo transactions matched a valid member profile.

The two transactions in the original assessment JSON use member ID `223457`. The assessment PDF's illustrative flat-file example shows that ID for Elena in the USA, but that illustrative member row is not present in the currently loaded country-specific sample datasets used for the Snowflake demonstration. The original JSON also does not contain a country field. Consequently, those two transactions correctly return `UNMATCHED` against the currently loaded member data.

This is a sample-data alignment issue, not a JSON parsing failure. The join should not fabricate a country or member match. In production, the member and redemption feeds should share a stable global member identifier, or the source should provide a trusted mapping that resolves the member unambiguously. A `LEFT JOIN` is used so that unmatched redemption records remain visible for investigation rather than being dropped.

## 9. Scalability and batch tracking

The `scalability/` folder contains additional SQL scripts for batch tracking and incremental member processing.

1. **`scalability/01_batch_control.sql`**  
   Creates the `BATCH_CONTROL` table to track incoming member and redemption feed batches, including file names, record counts, processing status, and timestamps.

2. **`scalability/02_incremental_member_targets.sql`**  
   Identifies members from pending batches, selects their latest valid records, and updates the appropriate country-specific target tables. It handles country movement by removing an affected member from the country target tables before inserting the latest profile in the correct country table.

The batch-control implementation was verified using one member batch ID with three member source-file registrations (AUS.xlsx, IND.xlsx, and USA.xlsx), plus two redemption JSON batches.

Observed batch statuses:
- Member source-file registrations: `TARGET_UPDATED` (3 files under one member batch ID).
- Redemption batches: `PROCESSED` (2 batches).

The demonstration verified the batch statuses and sample record counts. JSON batch registration and status transitions were performed separately in worksheet SQL; they are not automated by `02_incremental_member_targets.sql`.

## 10. Data-quality checks

The validation queries cover:

- Mandatory member and redemption fields.
- Invalid or unparseable member dates.
- Valid and invalid member staging counts.
- Duplicate member names across the country target tables, reflecting the source specification's declared member-name key.
- Sample-specific uniqueness of `SOURCE_COUNTRY + MEMBER_ID`.
- Duplicate redemption transaction keys using `BATCH_ID + TXN_ID`.
- Zero or negative redeemed miles/points.
- Missing or unexpected redemption statuses.
- Redemption transactions without a valid matching member profile.
- Country-specific target row counts.

The supplied member sample contains an invalid enrollment date (`2021-13-13`) for Jonnathan. The staging process should mark that row invalid and preserve the validation reason rather than silently assigning a date.

The fixtures contain four status values across both formats: `COMPLETED`, `PENDING`, `SUCCESS`, and `FAILED`. The accepted-status list in `07_data_quality_checks.sql` must include all four values for the combined demonstration. Confirm the authoritative list with the source-system owner in a production implementation.

The duplicate checks performed on the demonstrated JSON samples returned no rows for duplicate raw documents or duplicate `(BATCH_ID, TXN_ID)` transaction keys. A validation query returning no rows means that no records in the tested sample violated that particular rule. It does not prove that all possible production defects are covered; validation rules should be refined with business-owner input.

## 11. Observed sample results

The following are results observed in the current Snowflake demonstration after loading both JSON fixtures and completing the batch-tracking steps:

| Check | Observed result |
|---|---:|
| Raw member rows | 9 |
| Member staging rows | 9 (8 valid, 1 invalid) |
| Latest valid member profiles | 7 |
| Australia target rows | 2 |
| India target rows | 3 |
| USA target rows | 2 |
| Raw redemption JSON documents | 2 (1 demo + 1 assessment fixture) |
| Flattened redemption transactions | 7 (5 demo + 2 assessment fixture) |
| Illustrative demo transactions matched to member profiles | 5 of 5 |
| Original assessment JSON transactions matched to currently loaded profiles | 0 of 2 |
| Demo transactions with reward type and reward name populated | 5 of 5 |
| Member flat-file source-file registrations marked `TARGET_UPDATED` (under one batch ID) | 3 |
| Redemption JSON batches marked `PROCESSED` | 2 |

The two unmatched original-assessment transactions are retained and explained in Section 8. They are not counted as successful profile matches.

## 12. High-volume processing design

The assessment asks for a design that can support billions of records per day. The current sample demonstrates functional processing on a small dataset; it has **not** been benchmarked at billion-record scale. For a production-scale implementation, the following design would be appropriate:

1. **Partition source delivery into files and batches.** Deliver immutable, compressed files with consistent naming and batch/feed-date metadata. Avoid generating excessive tiny files.
2. **Bulk-load into raw landing tables.** Use Snowflake stages with `COPY INTO` for batch ingestion, or Snowpipe where continuous file arrival is required. Retain source filename, batch ID, ingestion timestamp, and the original JSON payload for traceability.
3. **Separate raw ingestion from transformation.** Land data first, then process only newly arrived files or batches. Keep rejected or malformed rows available for review and reprocessing.
4. **Make processing idempotent.** Use stable business keys and batch identifiers with `MERGE` or duplicate guards so retries do not create duplicate member or redemption records.
5. **Scale compute by workload.** Use appropriately sized warehouses for ingestion, transformation, and reporting workloads; isolate workloads where practical and scale compute based on measured resource usage.
6. **Process incrementally.** Filter transformations by batch or ingestion window. Flatten only newly landed JSON documents rather than repeatedly processing all historical raw data.
7. **Monitor data and platform health.** Track files and rows loaded, rejected records, duplicate counts, unmatched joins, processing duration, warehouse consumption, and cost. Alert on unexpected volume changes and data-quality failures.
8. **Tune using evidence.** Use query profiles and workload measurements to identify expensive joins, scans, and data movement. Apply clustering or other optimization only when query patterns and measured performance justify it.

This section describes the intended scale-out architecture; performance at the stated volume would require workload testing with representative data sizes and concurrency.

## 13. Assumptions and limitations

1. The three country spreadsheets are the member datasets used for the demonstrated country routing. Their member IDs repeat across countries.
2. The source specification declares `Member Name` as the key column and `Member ID` as mandatory but not a key. The implementation uses a documented fallback for latest-record selection and a country-scoped ID for the illustrative join. A stable global key is required for production.
3. No reliable source update timestamp is provided. Enrollment date and last-flight date are used to order records, but they are only proxies for recency.
4. The original assessment JSON contains no country or reward attributes. These are not inferred; the corresponding staging fields remain `NULL`.
5. The richer `redemption.json` is an illustrative demo fixture, not a replacement for the original assessment JSON sample.
6. Missing last-flight dates currently produce `STALE_MEMBER = FALSE`. A business-approved alternative could represent the status as unknown (`NULL`).
7. Age is calculated as of the transformation execution date. Missing, invalid, or future DOB values produce `NULL` age.
8. `RAW_MEMBER_DATA_LOAD.csv` is the combined normalized file used for the Snowflake member load. The original country sample files are retained in `sample_data/` for traceability.
9. The sample run does not demonstrate billion-record throughput; the scale section is a proposed production design, not a benchmark result.
10. The `BATCH_CONTROL` table is used to track sample batches. Its `BATCH_ID` column is not enforced as unique by the DDL; the demonstration identifies a batch using `BATCH_ID`, `FEED_TYPE`, and `SOURCE_FILE` together.
11. The incremental member-target script uses `MEMBER_NAME` as the assessment-specified matching key and enrollment/last-flight dates as available recency proxies. Production use requires a stable global member key and a reliable source update timestamp or sequence.

## 14. AI assistance and engineering ownership

The assessment explicitly permits the use of AI tools. AI-assisted code and design decisions have been reviewed and tested against the available sample data. The candidate remains responsible for understanding the SQL, explaining the assumptions, validating the results, and describing what would need to change for production scale.
