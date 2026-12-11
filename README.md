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

The lab uses **PostgreSQL**. A PostgreSQL server running in WSL works, and
Docker is another option. This container password is for local development only.

```bash
docker run --name labdb -e POSTGRES_PASSWORD=lab -p 5432:5432 -d postgres:17
```

An existing WSL installation can be prepared from the repository root. Create
the role and database once, then run the setup script against the empty database.

```bash
sudo service postgresql start
sudo -u postgres createuser --pwprompt hub_owner
sudo -u postgres createdb --owner=hub_owner the_hub
sh setup-db.sh
```

The script loads the schema, seed data and invoice review view. It uses
`localhost:5432`, `hub_owner` and `the_hub` by default. Override them with
`PGHOST`, `PGPORT`, `PGUSER` and `PGDATABASE` if needed. For the Docker example,
run `PGUSER=postgres PGDATABASE=postgres sh setup-db.sh` and enter its local password.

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

Use JDK 17 or later, Maven and the initialized database. The JDBC URL and role
below are defaults for the local setup. Set overrides to match another connection.

In IntelliJ, open **Run → Edit Configurations**, select the configuration for
`coworking.Demo`, and set these environment variables. If you connect through
IntelliJ's Database tool, use the same connection details in the Java run configuration.

| Variable | Value |
| --- | --- |
| `JDBC_URL` | Defaults to `jdbc:postgresql://localhost:5432/the_hub` |
| `JDBC_USER` | Defaults to `hub_owner` |
| `JDBC_PASSWORD` | That role's PostgreSQL password |

Run `coworking.Demo` in IntelliJ, or set the same variables in your shell and
run the following command from the repository root. The Exec Maven Plugin in
`pom.xml` launches `coworking.Demo`. Keep the password in your local configuration.

```bash
mvn compile exec:java
```

The demo creates, reads, updates, and deletes a company and a member in one
transaction. It checks that names with apostrophes survive a round trip and that
a member can clear their company affiliation. A failed demo rolls back its changes.

## Run the integration tests

With the seed loaded and the JDBC environment variables set in your shell, run
`mvn test`. JUnit tests exercise both DAOs, rejection of duplicate room and desk
bookings, and protection of issued invoice terms. Each test rolls back its
transaction. GitHub Actions runs the same tests on a fresh PostgreSQL 17 database.

## Invoice review

The setup script installs the view. If you loaded the schema and seed manually
and still need the view, install it from the repository root.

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
