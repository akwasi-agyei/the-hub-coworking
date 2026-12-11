-- Surface invoices whose recorded amount differs from their historical base fee.
-- A difference can reflect legitimate charges, a discount, or inferred legacy terms.
CREATE VIEW hub.invoice_fee_review AS
SELECT invoice.invoice_no,
       invoice.billing_month,
       member.email AS member_email,
       plan.code AS plan_code,
       invoice.status,
       invoice.issued_on,
       coalesce(invoice.issued_on, invoice.billing_month) AS terms_date,
       invoice.issued_on IS NULL AS used_billing_month_fallback,
       price.monthly_fee_ghs AS recorded_base_fee_ghs,
       invoice.amount_ghs AS invoiced_ghs,
       invoice.amount_ghs - price.monthly_fee_ghs AS difference_ghs
FROM hub.invoice AS invoice
JOIN hub.membership_period AS membership USING (membership_period_id)
JOIN hub.member AS member USING (member_id)
JOIN hub.plan_price AS price ON price.plan_price_id = invoice.plan_price_id
JOIN hub.plan AS plan ON plan.plan_id = price.plan_id
WHERE invoice.status <> 'VOID'
  AND invoice.amount_ghs <> price.monthly_fee_ghs;
