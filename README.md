# The Hub Coworking: Data and Business Questions

Starter materials for the **Database Fundamentals** applied lab. Read the lab brief
alongside these files; it explains the business and how your work is assessed.
There is no starter code: you design and build the database from the brief.

## What you are given

- `data/bookings.csv`, `data/invoices.csv`, `data/plans.csv`, `data/plan_changes.csv`: today's records.
- `BUSINESS_QUESTIONS.md`: the questions your database and SQL must answer, and the
  rule it must enforce. Your schema and queries are checked against it.

The files are exports from how the business keeps its records today. They are messy
on purpose. Read them before you design anything: they show what goes wrong when the
data lives this way.

## Setting up PostgreSQL

The lab uses **PostgreSQL**. The quickest setup is Docker:

```bash
docker run --name labdb -e POSTGRES_PASSWORD=lab -p 5432:5432 -d postgres:17
```

Then connect with any client (psql, IntelliJ's database tool, DBeaver) to
`localhost:5432`, user `postgres`, password `lab`. Load the CSV files with your
client's import tool or with `\copy` in psql.

## What you hand in

See the lab brief for the full list. In short:

1. **MODEL.md**, committed before you write any schema: your draft ERD and your
   ambiguity log. Your reviewer reads it, and when it was committed, in the live review.
2. Your schema (DDL) and seed-data scripts. Your constraints must make a double-booked room or desk impossible.
3. Your SQL answers to every question in `BUSINESS_QUESTIONS.md`, each with a one-line note.
4. A Java data-access layer over JDBC for two of your entities, with full create, read,
   update and delete and a small runnable demo. Every query must use parameters: never
   build SQL by pasting values into a string.
5. Your design rationale and one improvement beyond the brief.

## Run the JDBC demo

Use JDK 17 or later and Maven. The demo can connect to your existing PostgreSQL
server. Use the host, port, database, and user from your PostgreSQL connection.
If the lab database is fresh, initialize it from the repository root.

```bash
psql -X -h localhost -p 5432 -U hub_owner -d the_hub -v ON_ERROR_STOP=1 -f schema.sql -f seed.sql
```

In IntelliJ, open **Run → Edit Configurations**, select the configuration for
`coworking.Demo`, and set these environment variables. If you connect through
IntelliJ's Database tool, use the same connection details in the Java run configuration.

| Variable | Value |
| --- | --- |
| `JDBC_URL` | Defaults to `jdbc:postgresql://localhost:5432/the_hub` |
| `JDBC_USER` | Defaults to `hub_owner` |
| `JDBC_PASSWORD` | That role's PostgreSQL password |

Run `coworking.Demo` in IntelliJ, or set the same variables in your shell and
run `mvn compile exec:java`. Keep the password in your local configuration.

The demo creates, reads, updates, and deletes a company and a member in one
transaction. It checks that names with apostrophes survive a round trip and that
a member can clear their company affiliation. A failed demo rolls back its changes.

## Invoice review

After loading the schema, install the review view from the repository root.

```bash
psql -X -h localhost -p 5432 -U hub_owner -d the_hub -v ON_ERROR_STOP=1 -f invoice_review.sql
```

Staff can use the view to find non-void invoices whose billed amount differs from
the base fee recorded for their historical plan terms.

```sql
SELECT *
FROM hub.invoice_fee_review
ORDER BY billing_month, invoice_no;
```

In the sample, Bright Asare's January invoice `INV-009` is GHS 2,000 against a
GHS 900 base fee. The view shows the GHS 1,100 difference and flags that the
terms date came from the billing month because the issue date is missing. Staff
can use that information to look for the original issue date or an explanation
such as an extra charge or discount before responding to a dispute.
