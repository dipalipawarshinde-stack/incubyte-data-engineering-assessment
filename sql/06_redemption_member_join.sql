-- LEFT JOIN preserves every redemption transaction, including any transaction
-- that cannot be matched to a current valid member profile.
-- MEMBER_ID must be joined with country because IDs are reused across countries.
SELECT
    R.TXN_ID,
    R.MEMBER_ID,
    M.MEMBER_NAME,
    R.COUNTRY,
    R.TXN_DATE,
    R.MILES_REDEEMED,
    R.STATUS
FROM INCUBYTE_DB.LOYALTY.STG_REDEMPTION_DATA R
LEFT JOIN INCUBYTE_DB.LOYALTY.STG_MEMBER_DATA M
    ON R.MEMBER_ID = M.MEMBER_ID
   AND R.COUNTRY = M.SOURCE_COUNTRY
   AND M.RECORD_STATUS = 'VALID'
QUALIFY ROW_NUMBER() OVER (
   PARTITION BY R.BATCH_ID, R.TXN_ID
    ORDER BY M.ENROLLMENT_DATE DESC NULLS LAST
) = 1
ORDER BY R.TXN_ID;
