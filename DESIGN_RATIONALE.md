# The Hub Coworking design rationale

The bookings export repeats member details, company, notes and the member’s current plan on every booked hour. Booking 46 supplies a differently capitalized email and a blank company for Linda Owusu. A stable member ID, a unique normalized email and a separate company reference let us update her profile in one place. The model also keeps members who appear only in invoices, such as the member identified by `efua@greenghana.org`.

Each booking covers an entire local hour on one room or desk. PostgreSQL checks that the timestamp is aligned to the hour and enforces uniqueness on `(resource_id, hour_starting)`. That unique constraint handles concurrent attempts to claim the same slot. The seed keeps booking 44 and documents the exclusion of 45 because both claim the same hour in Room A and the source gives no evidence of which booking was valid.

## Third normal form

Each row describes one fact at the level of its key. Separating member, resource, membership and fee facts removes the partial dependencies that would arise if all fields were keyed by a resource and hour. The following table shows where each remaining fact depends on its own key.

| Table | Key and dependency |
| --- | --- |
| `company` | Company ID identifies the company name. |
| `member` | Member ID identifies the profile and optional company reference. Email is an alternate key. The company name belongs to the company. |
| `resource` | Resource ID identifies the name and type. The pair of type and name is also unique. |
| `plan` | Plan ID or unique code identifies the category and booking eligibility. Fees and allowances depend on a price version. |
| `membership_period` | The period ID identifies one member’s plan, dates and optional change actor. Rates depend on the applicable price record. |
| `plan_price` | The price version ID identifies the effective dates, monthly fee, included hours and extra-hour rate for one plan. |
| `booking` | The booking ID or the unique resource-hour pair identifies the booking and its member. Member names and resource labels are retrieved by reference. |
| `invoice` | Invoice number identifies the billed amount, status, dates and the two historical records used for its terms. The membership period supplies the member. The billed amount is an invoice fact and may differ from the base fee. |
| `invoice_booking` | Booking ID identifies its invoice and any recorded charge for that hour. An invoice may link to many bookings. |
| `member_note`, `company_note` | Each note ID identifies its text and subject reference. Each subject can have multiple notes. |
| `actor` | Actor ID identifies the actor’s name. Operational records reference the actor by ID. |
| `audit_event` | Event ID identifies the actor, time, action, subject and captured values. The before and after snapshots describe the event and remain available after the source row is deleted. |

## History, billing, and deletion

Membership and price periods use inclusive starts and exclusive ends. Exclusion constraints prevent overlaps within a member’s membership history or a plan’s price history. An invoice stores references to the matching membership and price versions and retains its billed amount. New invoices use their actual issue date. Legacy invoices use the first day of the billing month as the terms date and retain a blank issue date. The January and February invoice exports supply no booking lines.

Booking and price triggers capture inserts, edits and deletions with the actor, time and row values in the same transaction. The application supplies the actor ID for the transaction. The CSV load records its own import actor, and known membership changes retain the manager named in the export.

Foreign keys restrict deletion of resources, members and historical terms still referenced by operational records. An unbilled booking can be deleted to free its slot, and the audit entry remains. A billed booking is retained with its invoice, and invoices can be voided while their issued terms and amounts remain available. A company can be removed when there are no retained company notes, with current member affiliations cleared through `ON DELETE SET NULL`.

## Virtual offices and free-form notes

A membership attaches to a plan without requiring any booking or assigned desk. A virtual-office plan can use the existing category and eligibility fields, with physical booking eligibility disabled. If the Hub starts tracking address assignments or mail-handling activity, those records can reference the membership period without changing the room, desk or invoice model.

Keep the current notes in PostgreSQL as text linked to members or companies. Staff can retrieve them alongside the relevant profile, and foreign keys preserve ownership. A document store would make sense if the Hub began managing structured documents with independent retention or access requirements. The current brief describes short preferences and arrangements, so a separate store would add a second access and backup path for little benefit.

## Improvement beyond the brief

The [invoice fee review view](invoice_review.sql) gives staff a standing list of non-void invoices whose billed amounts differ from their historical plan’s base fee. Each row shows the invoice, member, fee, amount and difference, and indicates whether the terms date came from the billing month. Staff can use it to prioritize invoices for review before a dispute arises and identify which records to check, such as the original issue date, extra charges or a discount. See the [README installation instructions](README.md#invoice-review) to install the view after the schema.

On the sample data, the view returns Bright Asare’s January invoice, `INV-009`. Its GHS 2,000 amount is GHS 1,100 above the GHS 900 RESIDENT base fee associated with the billing-month fallback. Since Bright switched to STUDIO on January 15 and the export supplies no issue date, staff can look up the original invoice before explaining the difference. The view preserves the billed amount and leaves that decision to staff.
