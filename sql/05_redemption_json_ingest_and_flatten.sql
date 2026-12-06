```sql
-- Incubyte Data Craftsperson Assessment
-- Supports both the original assessment JSON and the illustrative demo JSON.
-- Existing raw and staging records are preserved.
USE DATABASE INCUBYTE_DB;
USE SCHEMA LOYALTY;

-- 1. Create JSON file format and stage.
CREATE FILE FORMAT IF NOT EXISTS REDEMPTION_JSON_FORMAT
    TYPE = JSON;

CREATE STAGE IF NOT EXISTS REDEMPTION_STAGE
    FILE_FORMAT = REDEMPTION_JSON_FORMAT;


-- 2. Load the original assessment JSON into the raw table.
-- Upload redemption_assessment_sample.json to @REDEMPTION_STAGE first.
-- This filter prevents the existing demo file from being loaded again.

INSERT INTO INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA (
    MEMBER_ID,
    FEED_DATE_RAW,
    REDEMPTION_PAYLOAD,
    SOURCE_FILE,
    BATCH_ID,
    INGESTION_TIMESTAMP
)
SELECT
    $1:member_id::VARCHAR,
    $1:feed_date::VARCHAR,
    $1,
    METADATA$FILENAME,
    COALESCE(
        $1:batch_id::VARCHAR,
        CONCAT('ASSESSMENT_', $1:feed_date::VARCHAR)
    ),
    CURRENT_TIMESTAMP()
FROM @INCUBYTE_DB.LOYALTY.REDEMPTION_STAGE
WHERE METADATA$FILENAME ILIKE '%redemption_assessment_sample.json'
  AND NOT EXISTS (
      SELECT 1
      FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R
      WHERE R.SOURCE_FILE = METADATA$FILENAME
  );


-- 3. Flatten the JSON array.
-- Supports both assessment and demo field names.

SELECT
    COALESCE(
        R.REDEMPTION_PAYLOAD:batch_id::VARCHAR,
        R.BATCH_ID
    ) AS BATCH_ID,

    COALESCE(
        F.VALUE:txn_id::VARCHAR,
        F.VALUE:redemption_id::VARCHAR
    ) AS TXN_ID,

    COALESCE(
        R.REDEMPTION_PAYLOAD:member_id::VARCHAR,
        F.VALUE:member_id::VARCHAR
    ) AS MEMBER_ID,

    F.VALUE:country::VARCHAR AS COUNTRY,

    COALESCE(
        TRY_TO_DATE(F.VALUE:txn_date::VARCHAR, 'YYYYMMDD'),
        TRY_TO_DATE(F.VALUE:txn_date::VARCHAR),
        TRY_TO_DATE(F.VALUE:redemption_date::VARCHAR)
    ) AS TXN_DATE,

    COALESCE(
        F.VALUE:miles_redeemed::NUMBER,
        F.VALUE:points_used::NUMBER
    ) AS MILES_REDEEMED,

    COALESCE(
        F.VALUE:partner::VARCHAR,
        R.REDEMPTION_PAYLOAD:source_system::VARCHAR
    ) AS PARTNER,

    F.VALUE:reward.reward_type::VARCHAR AS REWARD_TYPE,
    F.VALUE:reward.reward_name::VARCHAR AS REWARD_NAME,
    F.VALUE:status::VARCHAR AS STATUS

FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(
    INPUT => R.REDEMPTION_PAYLOAD:redemptions
) F;


-- 4. Populate structured redemption staging table.
-- Avoid inserting the same batch and transaction twice.

INSERT INTO INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA (
    MEMBER_ID,
    FEED_DATE,
    TXN_ID,
    TXN_DATE,
    PARTNER,
    MILES_REDEEMED,
    STATUS,
    BATCH_ID,
    INGESTION_TIMESTAMP,
    COUNTRY,
    REWARD_TYPE,
    REWARD_NAME
)
SELECT
    COALESCE(
        R.REDEMPTION_PAYLOAD:member_id::VARCHAR,
        F.VALUE:member_id::VARCHAR
    ),

    COALESCE(
        TRY_TO_DATE(R.FEED_DATE_RAW, 'YYYYMMDD'),
        TRY_TO_DATE(R.FEED_DATE_RAW)
    ),

    COALESCE(
        F.VALUE:txn_id::VARCHAR,
        F.VALUE:redemption_id::VARCHAR
    ),

    COALESCE(
        TRY_TO_DATE(F.VALUE:txn_date::VARCHAR, 'YYYYMMDD'),
        TRY_TO_DATE(F.VALUE:txn_date::VARCHAR),
        TRY_TO_DATE(F.VALUE:redemption_date::VARCHAR)
    ),

    COALESCE(
        F.VALUE:partner::VARCHAR,
        R.REDEMPTION_PAYLOAD:source_system::VARCHAR
    ),

    COALESCE(
        F.VALUE:miles_redeemed::NUMBER,
        F.VALUE:points_used::NUMBER
    ),

    F.VALUE:status::VARCHAR,

    R.BATCH_ID,
    CURRENT_TIMESTAMP(),

    F.VALUE:country::VARCHAR,
    F.VALUE:reward.reward_type::VARCHAR,
    F.VALUE:reward.reward_name::VARCHAR

FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(
    INPUT => R.REDEMPTION_PAYLOAD:redemptions
) F

WHERE NOT EXISTS (
    SELECT 1
    FROM INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA T
    WHERE T.BATCH_ID = R.BATCH_ID
      AND T.TXN_ID = COALESCE(
          F.VALUE:txn_id::VARCHAR,
          F.VALUE:redemption_id::VARCHAR
      )
);


-- 5. Verify assessment sample transactions.

SELECT
    TXN_ID,
    MEMBER_ID,
    FEED_DATE,
    TXN_DATE,
    PARTNER,
    MILES_REDEEMED,
    STATUS,
    COUNTRY,
    REWARD_TYPE,
    REWARD_NAME
FROM INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA
WHERE BATCH_ID = 'ASSESSMENT_20240115'
ORDER BY TXN_ID;
```
