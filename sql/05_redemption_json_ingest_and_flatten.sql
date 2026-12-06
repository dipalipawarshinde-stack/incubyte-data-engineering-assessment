-- Incubyte Data Craftsperson Assessment
-- JSON redemption ingestion, flattening and staging.

-- 1. Create JSON file format.
CREATE FILE FORMAT IF NOT EXISTS REDEMPTION_JSON_FORMAT
    TYPE = JSON;

-- 2. Create redemption stage.
CREATE STAGE IF NOT EXISTS REDEMPTION_STAGE
    FILE_FORMAT = REDEMPTION_JSON_FORMAT;

-- Upload sample_data/redemption.json to @REDEMPTION_STAGE
-- using Snowsight or SnowSQL.

-- 3. Load the top-level JSON document into the raw table.
-- Expected sample result: 1 raw row containing 5 redemptions.
-- Run only once for each new file/batch. Do not blindly rerun for
-- a file/batch that has already been ingested.

INSERT INTO INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA (
    MEMBER_ID,
    FEED_DATE_RAW,
    REDEMPTION_PAYLOAD,
    SOURCE_FILE,
    BATCH_ID,
    INGESTION_TIMESTAMP
)
SELECT
    NULL,
    $1:feed_date::VARCHAR,
    $1,
    METADATA$FILENAME,
    $1:batch_id::VARCHAR,
    CURRENT_TIMESTAMP()
FROM @INCUBYTE_DB.LOYALTY.REDEMPTION_STAGE;

-- 4. Flatten the JSON array for inspection.
-- Each redemption object becomes one row.
SELECT
    R.REDEMPTION_PAYLOAD:batch_id::VARCHAR AS BATCH_ID,
    F.VALUE:redemption_id::VARCHAR AS REDEMPTION_ID,
    F.VALUE:member_id::VARCHAR AS MEMBER_ID,
    F.VALUE:country::VARCHAR AS COUNTRY,
    TRY_TO_DATE(F.VALUE:redemption_date::VARCHAR) AS REDEMPTION_DATE,
    F.VALUE:points_used::NUMBER AS POINTS_USED,
    F.VALUE:reward.reward_type::VARCHAR AS REWARD_TYPE,
    F.VALUE:reward.reward_name::VARCHAR AS REWARD_NAME,
    F.VALUE:status::VARCHAR AS STATUS
FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(
    INPUT => R.REDEMPTION_PAYLOAD:redemptions
) F;

-- 5. Populate the structured redemption staging table.
-- Mapping assumptions:
-- source_system -> PARTNER
-- points_used -> MILES_REDEEMED
-- reward.reward_type -> REWARD_TYPE
-- reward.reward_name -> REWARD_NAME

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
    F.VALUE:member_id::VARCHAR,
    TRY_TO_DATE(R.REDEMPTION_PAYLOAD:feed_date::VARCHAR),
    F.VALUE:redemption_id::VARCHAR,
    TRY_TO_DATE(F.VALUE:redemption_date::VARCHAR),
    R.REDEMPTION_PAYLOAD:source_system::VARCHAR,
    F.VALUE:points_used::NUMBER,
    F.VALUE:status::VARCHAR,
    R.BATCH_ID,
    CURRENT_TIMESTAMP(),
    F.VALUE:country::VARCHAR,
    F.VALUE:reward.reward_type::VARCHAR,
    F.VALUE:reward.reward_name::VARCHAR
FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(
    INPUT => R.REDEMPTION_PAYLOAD:redemptions
) F;

-- 6. Verify structured redemption records, including reward details.
SELECT
    TXN_ID,
    MEMBER_ID,
    COUNTRY,
    TXN_DATE,
    PARTNER,
    MILES_REDEEMED,
    STATUS,
    REWARD_TYPE,
    REWARD_NAME
FROM INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA
ORDER BY TXN_ID;
