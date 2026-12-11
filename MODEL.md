# The Hub Coworking data model

## Conceptual ERD

```mermaid
erDiagram
    COMPANY o|--o{ MEMBER : "is associated with"
    MEMBER ||--|{ MEMBERSHIP_PERIOD : "has over time"
    PLAN ||--o{ MEMBERSHIP_PERIOD : "applies during"
    PLAN ||--|{ PLAN_PRICE : "has over time"
    MEMBER ||--o{ BOOKING : makes
    RESOURCE ||--o{ BOOKING : occupies
    MEMBERSHIP_PERIOD ||--o{ INVOICE : "establishes the member and plan for"
    PLAN_PRICE ||--o{ INVOICE : "establishes pricing terms for"
    INVOICE o|--o{ BOOKING : "can bill"
    MEMBER ||--o{ MEMBER_NOTE : has
    COMPANY ||--o{ COMPANY_NOTE : has
    ACTOR ||--o{ AUDIT_EVENT : performs
```

A member can have many successive membership periods and can return to the same plan. A plan can have successive prices, independently of who holds it. An invoice retains the membership and pricing terms used at issuance. A room or desk can have many bookings over time, with at most one booking per hour.

## Logical ERD

```mermaid
erDiagram
    COMPANY o|..o{ MEMBER : company_id
    MEMBER ||..o{ MEMBERSHIP_PERIOD : member_id
    PLAN ||..o{ MEMBERSHIP_PERIOD : plan_id
    PLAN ||..o{ PLAN_PRICE : plan_id
    ACTOR o|..o{ MEMBERSHIP_PERIOD : changed_by
    MEMBER ||..o{ BOOKING : member_id
    RESOURCE ||..o{ BOOKING : resource_id
    MEMBERSHIP_PERIOD ||..o{ INVOICE : membership_period_id
    PLAN_PRICE ||..o{ INVOICE : plan_price_id
    BOOKING ||--o| INVOICE_BOOKING : booking_id
    INVOICE ||..o{ INVOICE_BOOKING : invoice_no
    MEMBER ||..o{ MEMBER_NOTE : member_id
    COMPANY ||..o{ COMPANY_NOTE : company_id
    ACTOR ||..o{ AUDIT_EVENT : actor_id

    COMPANY {
        bigint company_id PK
        text name
    }
    MEMBER {
        bigint member_id PK
        bigint company_id FK "Nullable"
        text display_name "Nullable"
        text email UK
    }
    RESOURCE {
        bigint resource_id PK
        text name
        text resource_type "ROOM or DESK"
    }
    PLAN {
        bigint plan_id PK
        text code UK
        text membership_category
        boolean allows_physical_booking
    }
    ACTOR {
        bigint actor_id PK
        text name UK
    }
    MEMBERSHIP_PERIOD {
        bigint membership_period_id PK
        bigint member_id FK
        bigint plan_id FK
        date effective_from
        date effective_until "Nullable"
        bigint changed_by FK "Nullable"
    }
    PLAN_PRICE {
        bigint plan_price_id PK
        bigint plan_id FK
        date effective_from
        date effective_until "Nullable"
        numeric monthly_fee_ghs "Precision 12, scale 2"
        integer included_room_hours
        numeric extra_room_hour_ghs "Precision 12, scale 2"
    }
    BOOKING {
        bigint booking_id PK
        bigint member_id FK
        bigint resource_id FK
        timestamp hour_starting "Local time without time zone"
    }
    INVOICE {
        text invoice_no PK
        bigint membership_period_id FK
        bigint plan_price_id FK
        date billing_month
        date issued_on "Nullable for legacy imports"
        boolean legacy_import
        numeric amount_ghs "Precision 12, scale 2"
        text status
    }
    INVOICE_BOOKING {
        bigint booking_id PK, FK
        text invoice_no FK
        numeric charge_ghs "Nullable, precision 12, scale 2"
    }
    MEMBER_NOTE {
        bigint member_note_id PK
        bigint member_id FK
        text note_text
    }
    COMPANY_NOTE {
        bigint company_note_id PK
        bigint company_id FK
        text note_text
    }
    AUDIT_EVENT {
        bigint audit_event_id PK
        bigint actor_id FK
        timestamptz occurred_at
        text record_type
        bigint record_id
        text action
        jsonb before_values "Nullable for inserts"
        jsonb after_values "Nullable for deletes"
    }
```

**Key legend:** PK = primary key, FK = foreign key, UK = unique key. Composite unique keys are `RESOURCE (resource_type, name)` and `BOOKING (resource_id, hour_starting)`. The solid line from `BOOKING` identifies `INVOICE_BOOKING` through its primary key. Dashed lines indicate foreign keys outside the child’s primary key.

| Record | Identifier and relationships | Other data and rules |
| --- | --- | --- |
| Company | `company_id` PK | Name. A member can be independent or have one current company. |
| Member | `member_id` PK, optional `company_id` FK | Optional display name, unique normalized email. |
| Resource | `resource_id` PK | Name and type (room or desk), unique as a pair. |
| Plan | `plan_id` PK | Unique code, membership category and physical booking eligibility. |
| Membership period | `membership_period_id` PK, `member_id` and `plan_id` FKs, optional `changed_by` FK to actor | Effective from and optional effective until. At most one period covers a member on any date. |
| Plan price | `plan_price_id` PK, `plan_id` FK | Effective dates, monthly fee, included room hours and extra room-hour rate. At most one price covers a plan on any date. |
| Booking | `booking_id` PK, `member_id` and `resource_id` FKs | Whole local hour, unique per resource. |
| Invoice | `invoice_no` PK, `membership_period_id` and `plan_price_id` FKs | Billing month, optional actual issue date, recorded amount in GHS and status. Membership period supplies the member. At issuance the membership and price must apply to the same plan and effective date. |
| Invoice booking | `booking_id` PK and FK, `invoice_no` FK | Links a known billed booking to its invoice, with the charge applied to that hour when known. |
| Member note | `member_note_id` PK, `member_id` FK | Free-form note text. |
| Company note | `company_note_id` PK, `company_id` FK | Free-form note text. |
| Actor | `actor_id` PK | Stable identity for an application user or import process. |
| Audit event | `audit_event_id` PK, `actor_id` FK | Event time, record type, stable record identifier, action and before/after values. The recorded identifier survives deletion of the source row. |

The logical model permits zero recorded membership periods or prices while a record is being set up. An invoice requires both references. New invoices require an actual issue date. Validate the membership and price against that date when issuing an invoice, and protect referenced historical terms from edits or deletions that would change what an invoice means. Use new price versions for changes. Record booking mutations and price changes with actor and time in the same transaction as the change. Retain audit entries when the source booking is removed. Retain any billed booking and use its audit trail to distinguish later edits from the original history.

## Evidence and ambiguity log

The CSVs contain 46 bookings, 16 invoices, three plans and two plan changes. The January and February invoice totals are GHS 8,200 and GHS 7,600.

| Question the brief or export leaves open | Decision |
| --- | --- |
| Which booking wins when a slot appears twice? | Room A at 11:00 on February 20, 2025 contains booking 44 for Nii Armah and 45 for Zainab Musah. The export leaves the valid booking unknown. Retain 44 in the seed because the lower ID gives a reproducible choice, and document the exclusion of 45. |
| What identifies a member, and what if details are missing? | Match the exports on lowercased, trimmed email and assign a stable member ID. Booking 46 has Linda’s uppercase email and a blank company. Keep the company from her other rows. Create the invoice-only member using `efua@greenghana.org` and leave the unconfirmed name and company empty. |
| What does a company value represent? | Treat a named company as an optional affiliation. Interpret `Freelance` as independent for this sample. The exports cannot establish a company billing account or reconstruct company changes. |
| Which hours count toward utilization? | Use local workspace hours and one record per booked hour. For the February report, count room bookings on weekdays starting at 09:00 through 16:00. Include all rooms in the resource inventory, with zero usage when appropriate. The export only identifies rooms with bookings, so a zero-use room used for verification would be a labelled fixture. |
| Which hours and plan count toward underuse? | Use room bookings because the plan file specifies included room hours. Compare eligible hours in February with the allowance of the plan and price in effect on February 28. Using the reporting date gives each member one allowance for the comparison, including members who changed plans during the month. Include members with zero room bookings and use a strict less-than comparison. |
| How are plan change dates interpreted, and how far back is history known? | Use intervals with an inclusive start and exclusive end. A change takes effect on its logged date. For the sample, infer an opening period at January 1 using the first logged old plan or the available current-plan evidence. Infer the invoice-only member’s plan from the matching sample fees. Earlier membership and price history are unknown. Assume the exported prices apply throughout the sample. |
| What date determines the invoice terms? | Preserve billing month separately from actual issuance. For the legacy export, use the first day of the billing month as a documented fallback when linking historical terms and leave the actual issue date empty. Zainab’s January invoice then uses RESIDENT at GHS 900 and February uses FLEX at GHS 300 after the February 1 change. Bright can have a STUDIO invoice amount in January even though the dated plan log puts him on RESIDENT until January 15. Preserve the GHS 2,000 amount and flag the mismatch with the fallback terms as unresolved. |
| Can the old invoices be tied to individual bookings? | Store the issued amount as a historical fact. Leave booking links absent for the imported invoices because there are no invoice lines or booking references. Record the booking association and actual charge for future invoices where available. |
| Who made historical changes and when? | Preserve the actor and date where the plan change log supplies them. Treat a seed import as an import event. For live booking and price changes, capture the application actor and event timestamp, including old and new values. |
| What happens when a booking is cancelled or a plan is retired? | Permit deletion of an unbilled booking while retaining its audit event and freeing the hour. Preserve bookings referenced by invoices. Restrict deletion of records needed by retained invoices and end historical membership and price periods when they cease to apply. |
| How does a virtual office fit? | Membership attaches to a member and plan independently of any desk or booking. Add virtual-office plans with physical booking eligibility disabled. If the Hub needs to record assigned addresses or mail-handling activity, attach those records to the relevant membership. |
| Where do the notes live? | Keep variable-length text in member and company note rows for now. The known need is to retrieve the notes with the member or company. Keeping the association in PostgreSQL gives referential integrity and lets the same access rules apply. Revisit a document store if structured, independently managed documents become a business need. |
