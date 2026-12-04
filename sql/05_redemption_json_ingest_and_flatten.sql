-- Create a JSON file format and stage, then upload sample_data/redemption.json
-- to @REDEMPTION_STAGE using Snowsight or SnowSQL.

CREATE FILE FORMAT IF NOT EXISTS REDEMPTION_JSON_FORMAT
  TYPE = JSON;

CREATE STAGE IF NOT EXISTS REDEMPTION_STAGE
  FILE_FORMAT = REDEMPTION_JSON_FORMAT;

-- Load one top-level JSON document into the raw VARIANT table.
-- Expected sample result: 1 raw row containing 5 items in the redemptions array.
-- Run once for each new file/batch; do not blindly re-run for the same file.
INSERT INTO INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA (
    MEMBER_ID, FEED_DATE_RAW, REDEMPTION_PAYLOAD,
    SOURCE_FILE, BATCH_ID, INGESTION_TIMESTAMP
)
SELECT
    NULL,
    $1:feed_date::VARCHAR,
    $1,
    METADATA$FILENAME,
    $1:batch_id::VARCHAR,
    CURRENT_TIMESTAMP()
FROM @INCUBYTE_DB.LOYALTY.REDEMPTION_STAGE;

-- Flatten the JSON array for inspection: one output row per redemption.
SELECT
    R.REDEMPTION_PAYLOAD:batch_id::VARCHAR AS BATCH_ID,
    F.VALUE:redemption_id::VARCHAR AS REDEMPTION_ID,
    F.VALUE:member_id::VARCHAR AS MEMBER_ID,
    F.VALUE:country::VARCHAR AS COUNTRY,
    F.VALUE:redemption_date::DATE AS REDEMPTION_DATE,
    F.VALUE:points_used::NUMBER AS POINTS_USED,
    F.VALUE:reward.reward_type::VARCHAR AS REWARD_TYPE,
    F.VALUE:reward.reward_name::VARCHAR AS REWARD_NAME,
    F.VALUE:status::VARCHAR AS STATUS
FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(INPUT => R.REDEMPTION_PAYLOAD:redemptions) F;

-- Populate structured redemption staging table.
-- Mapping assumptions: source_system -> PARTNER; points_used -> MILES_REDEEMED.
INSERT INTO INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA (
    MEMBER_ID, FEED_DATE, TXN_ID, TXN_DATE, PARTNER,
    MILES_REDEEMED, STATUS, BATCH_ID, INGESTION_TIMESTAMP, COUNTRY
)
SELECT
    F.VALUE:member_id::VARCHAR,
    R.REDEMPTION_PAYLOAD:feed_date::DATE,
    F.VALUE:redemption_id::VARCHAR,
    F.VALUE:redemption_date::DATE,
    R.REDEMPTION_PAYLOAD:source_system::VARCHAR,
    F.VALUE:points_used::NUMBER,
    F.VALUE:status::VARCHAR,
    R.BATCH_ID,
    CURRENT_TIMESTAMP(),
    F.VALUE:country::VARCHAR
FROM INCUBYTE_DB.LOYALTY.RAW_REDEMPTION_DATA R,
LATERAL FLATTEN(INPUT => R.REDEMPTION_PAYLOAD:redemptions) F;

SELECT TXN_ID, MEMBER_ID, COUNTRY, TXN_DATE, MILES_REDEEMED, STATUS
FROM INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA
ORDER BY TXN_ID;
