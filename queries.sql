-- 1. Report the share of February weekday opening hours booked for each room, including empty rooms.
WITH opening_slots AS (
    SELECT slot_start
    FROM generate_series(
        TIMESTAMP '2025-02-01 09:00',
        TIMESTAMP '2025-02-28 16:00',
        INTERVAL '1 hour'
    ) AS slots(slot_start)
    WHERE extract(isodow FROM slot_start) BETWEEN 1 AND 5
      AND slot_start::time >= TIME '09:00'
      AND slot_start::time < TIME '17:00'
)
SELECT room.name AS room,
       count(booking.booking_id) AS hours_booked,
       count(*) AS hours_available,
       round(count(booking.booking_id)::numeric / count(*), 4) AS utilization_share
FROM hub.resource AS room
CROSS JOIN opening_slots
-- A booking is joined to its own resource ID, so desk bookings cannot match a room.
LEFT JOIN hub.booking AS booking
    ON booking.resource_id = room.resource_id
    AND booking.hour_starting = opening_slots.slot_start
WHERE room.resource_type = 'ROOM'
GROUP BY room.resource_id, room.name
ORDER BY room.name;

-- 2. Sum non-void January and February invoices per member, including members with zero invoiced amounts.
WITH invoiced_by_member AS (
    SELECT period.member_id,
           sum(invoice.amount_ghs) FILTER (
               WHERE invoice.billing_month = DATE '2025-01-01'
           ) AS january_invoiced_ghs,
           sum(invoice.amount_ghs) FILTER (
               WHERE invoice.billing_month = DATE '2025-02-01'
           ) AS february_invoiced_ghs
    FROM hub.invoice AS invoice
    JOIN hub.membership_period AS period USING (membership_period_id)
    WHERE invoice.billing_month IN (DATE '2025-01-01', DATE '2025-02-01')
      AND invoice.status <> 'VOID'
    GROUP BY period.member_id
)
SELECT member.email,
       member.display_name,
       coalesce(totals.january_invoiced_ghs, 0) AS january_invoiced_ghs,
       coalesce(totals.february_invoiced_ghs, 0) AS february_invoiced_ghs
FROM hub.member AS member
LEFT JOIN invoiced_by_member AS totals USING (member_id)
ORDER BY member.email;

-- 3. Find members whose February room hours fall below their allowance as of February 28.
WITH february_room_bookings AS (
    SELECT booking.member_id, count(*) AS hours_booked
    FROM hub.booking AS booking
    JOIN hub.resource AS resource USING (resource_id)
    WHERE resource.resource_type = 'ROOM'
      AND booking.hour_starting >= TIMESTAMP '2025-02-01'
      AND booking.hour_starting < TIMESTAMP '2025-03-01'
    GROUP BY booking.member_id
)
SELECT member.email,
       member.display_name,
       plan.code AS plan_code,
       coalesce(usage.hours_booked, 0) AS room_hours_booked,
       price.included_room_hours,
       price.included_room_hours - coalesce(usage.hours_booked, 0) AS room_hours_unused
FROM hub.member AS member
JOIN hub.membership_period AS period
    ON period.member_id = member.member_id
    AND daterange(period.effective_from, period.effective_until, '[)') @> DATE '2025-02-28'
JOIN hub.plan AS plan ON plan.plan_id = period.plan_id
JOIN hub.plan_price AS price
    ON price.plan_id = plan.plan_id
    AND daterange(price.effective_from, price.effective_until, '[)') @> DATE '2025-02-28'
LEFT JOIN february_room_bookings AS usage ON usage.member_id = member.member_id
WHERE coalesce(usage.hours_booked, 0) < price.included_room_hours
ORDER BY room_hours_unused DESC, member.email;

-- 4. Explain the GHS 600 drop in Zainab's invoices by showing the February 1 move from RESIDENT to FLEX and their stored fees.
SELECT invoice.invoice_no,
       invoice.billing_month,
       invoice.issued_on,
       coalesce(invoice.issued_on, invoice.billing_month) AS terms_date,
       plan.code AS plan_code,
       period.effective_from AS plan_effective_from,
       actor.name AS plan_changed_by,
       price.monthly_fee_ghs,
       invoice.amount_ghs AS invoiced_ghs
FROM hub.invoice AS invoice
JOIN hub.membership_period AS period USING (membership_period_id)
JOIN hub.member AS member USING (member_id)
JOIN hub.plan AS plan ON plan.plan_id = period.plan_id
JOIN hub.plan_price AS price ON price.plan_price_id = invoice.plan_price_id
LEFT JOIN hub.actor AS actor ON actor.actor_id = period.changed_by
WHERE member.email = 'zainab@sahelfoods.com'
  AND invoice.billing_month IN (DATE '2025-01-01', DATE '2025-02-01')
ORDER BY invoice.billing_month, invoice.invoice_no;

-- 5. Use the effective date interval to find Bright's plan on January 10.
WITH lookup (email, as_of_date) AS (
    VALUES ('bright@voltalabs.com', DATE '2025-01-10')
)
SELECT member.email,
       lookup.as_of_date,
       plan.code AS plan_code,
       period.effective_from,
       period.effective_until
FROM lookup
JOIN hub.member AS member ON member.email = lookup.email
JOIN hub.membership_period AS period
    ON period.member_id = member.member_id
    AND daterange(period.effective_from, period.effective_until, '[)') @> lookup.as_of_date
JOIN hub.plan AS plan ON plan.plan_id = period.plan_id;
