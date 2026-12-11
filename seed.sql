-- From the repository root, initialize an empty database:
-- psql -X -v ON_ERROR_STOP=1 -f schema.sql -f seed.sql
-- Add your usual psql connection options or set PGDATABASE and related variables.
BEGIN;
SET LOCAL search_path TO hub, pg_catalog;

CREATE TEMP TABLE raw_booking (
    booking_id bigint,
    member_name text,
    company text,
    member_email text,
    current_plan text,
    resource_name text,
    resource_type text,
    hour_starting timestamp,
    member_notes text
) ON COMMIT DROP;

CREATE TEMP TABLE raw_invoice (
    invoice_no text,
    member_email text,
    billing_month text,
    amount_ghs numeric(12, 2),
    status text
) ON COMMIT DROP;

CREATE TEMP TABLE raw_plan (
    code text,
    monthly_fee_ghs numeric(12, 2),
    included_room_hours integer,
    extra_room_hour_ghs numeric(12, 2)
) ON COMMIT DROP;

CREATE TEMP TABLE raw_plan_change (
    member_email text,
    old_plan text,
    new_plan text,
    changed_on date,
    changed_by text
) ON COMMIT DROP;

\copy raw_booking FROM 'data/bookings.csv' WITH (FORMAT csv, HEADER true)
\copy raw_invoice FROM 'data/invoices.csv' WITH (FORMAT csv, HEADER true)
\copy raw_plan FROM 'data/plans.csv' WITH (FORMAT csv, HEADER true)
\copy raw_plan_change FROM 'data/plan_changes.csv' WITH (FORMAT csv, HEADER true)

UPDATE raw_booking SET member_email = lower(btrim(member_email));
UPDATE raw_invoice SET member_email = lower(btrim(member_email));
UPDATE raw_plan_change SET member_email = lower(btrim(member_email));

INSERT INTO actor (name)
SELECT changed_by FROM raw_plan_change
UNION
SELECT 'CSV import';

SELECT set_config('hub.actor_id', actor_id::text, true)
FROM actor WHERE name = 'CSV import';

INSERT INTO company (name)
SELECT DISTINCT company
FROM raw_booking
WHERE company IS NOT NULL AND company <> 'Freelance';

-- Keep the nonblank source profile for Linda and preserve invoice-only emails.
WITH emails AS (
    SELECT member_email FROM raw_booking
    UNION
    SELECT member_email FROM raw_invoice
), booking_profile AS (
    SELECT member_email, max(member_name) AS display_name,
           max(nullif(company, 'Freelance')) AS company_name
    FROM raw_booking
    GROUP BY member_email
)
INSERT INTO member (email, display_name, company_id)
SELECT emails.member_email, profile.display_name, company.company_id
FROM emails
LEFT JOIN booking_profile AS profile USING (member_email)
LEFT JOIN company ON company.name = profile.company_name;

INSERT INTO member_note (member_id, note_text)
SELECT DISTINCT member.member_id, raw_booking.member_notes
FROM raw_booking
JOIN member ON member.email = raw_booking.member_email
WHERE nullif(btrim(raw_booking.member_notes), '') IS NOT NULL;

INSERT INTO resource (name, resource_type)
SELECT DISTINCT resource_name, resource_type FROM raw_booking;

-- Synthetic room for verifying that February utilization includes zero bookings.
INSERT INTO resource (name, resource_type) VALUES ('Room C (demo)', 'ROOM');

INSERT INTO plan (code, membership_category, allows_physical_booking)
SELECT code, 'PHYSICAL', true FROM raw_plan;

-- The export has no price dates. Assume these terms cover the sample from January 1.
INSERT INTO plan_price (plan_id, effective_from, monthly_fee_ghs, included_room_hours, extra_room_hour_ghs)
SELECT plan.plan_id, DATE '2025-01-01', raw_plan.monthly_fee_ghs,
       raw_plan.included_room_hours, raw_plan.extra_room_hour_ghs
FROM raw_plan JOIN plan USING (code);

-- Prefer the oldest logged old plan, then the booking export.
-- Efua appears only in invoices. Both of her recorded amounts match STUDIO.
WITH first_change AS (
    SELECT DISTINCT ON (member_email) member_email, old_plan
    FROM raw_plan_change
    ORDER BY member_email, changed_on
), booking_plan AS (
    SELECT DISTINCT member_email, current_plan FROM raw_booking
), first_invoice AS (
    SELECT DISTINCT ON (member_email) member_email, amount_ghs
    FROM raw_invoice
    ORDER BY member_email, billing_month, invoice_no
), period_starts AS (
    SELECT member.email AS member_email,
           coalesce(first_change.old_plan, booking_plan.current_plan, raw_plan.code) AS plan_code,
           DATE '2025-01-01' AS effective_from, NULL::text AS changed_by
    FROM member
    LEFT JOIN first_change ON first_change.member_email = member.email
    LEFT JOIN booking_plan ON booking_plan.member_email = member.email
    LEFT JOIN first_invoice ON first_invoice.member_email = member.email
        AND first_change.old_plan IS NULL AND booking_plan.current_plan IS NULL
    LEFT JOIN raw_plan ON raw_plan.monthly_fee_ghs = first_invoice.amount_ghs
    UNION ALL
    SELECT member_email, new_plan, changed_on, changed_by FROM raw_plan_change
), periods AS (
    SELECT *, lead(effective_from) OVER (
        PARTITION BY member_email ORDER BY effective_from
    ) AS effective_until
    FROM period_starts
)
INSERT INTO membership_period (member_id, plan_id, effective_from, effective_until, changed_by)
SELECT member.member_id, (
           SELECT plan_id FROM plan WHERE code = periods.plan_code
       ), periods.effective_from, periods.effective_until, actor.actor_id
FROM periods
JOIN member ON member.email = periods.member_email
LEFT JOIN actor ON actor.name = periods.changed_by;

-- Room A on 2025-02-20 at 11:00 has two bookings. Keep 44 by the rule in MODEL.md.
INSERT INTO booking (booking_id, member_id, resource_id, hour_starting)
SELECT raw.booking_id, member.member_id, resource.resource_id, raw.hour_starting
FROM raw_booking AS raw
JOIN member ON member.email = raw.member_email
JOIN resource ON resource.name = raw.resource_name AND resource.resource_type = raw.resource_type
WHERE raw.booking_id <> 45
ORDER BY raw.booking_id;

SELECT setval(pg_get_serial_sequence('hub.booking', 'booking_id'), max(booking_id)) FROM booking;

-- The first of the billing month supplies the legacy terms date.
-- Preserve the billed amount even when it differs from the inferred monthly fee,
-- as with Bright's January invoice. The export supplies neither issue dates nor lines.
WITH dated_invoice AS (
    SELECT invoice_no, member_email, (billing_month || '-01')::date AS billing_month,
           amount_ghs, status
    FROM raw_invoice
)
INSERT INTO invoice (invoice_no, membership_period_id, plan_price_id,
                     billing_month, legacy_import, amount_ghs, status)
SELECT raw.invoice_no, period.membership_period_id, price.plan_price_id,
       raw.billing_month, true, raw.amount_ghs, raw.status
FROM dated_invoice AS raw
JOIN member ON member.email = raw.member_email
JOIN membership_period AS period ON period.member_id = member.member_id
    AND daterange(period.effective_from, period.effective_until, '[)') @> raw.billing_month
JOIN plan_price AS price ON price.plan_id = period.plan_id
    AND daterange(price.effective_from, price.effective_until, '[)') @> raw.billing_month;

COMMIT;
