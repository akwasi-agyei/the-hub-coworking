package coworking;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.sql.Connection;
import java.sql.SQLException;
import java.util.Locale;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class DatabaseIntegrationTest {
    private Connection connection;

    @BeforeEach
    void openTransaction() throws SQLException {
        connection = DatabaseConnection.open();
        connection.setAutoCommit(false);
    }

    @AfterEach
    void rollBackTransaction() throws SQLException {
        if (connection != null) {
            try (var openConnection = connection) {
                openConnection.rollback();
            }
        }
    }

    @Test
    void companyCrudRoundTripsApostrophes() throws SQLException {
        var companies = new CompanyDao(connection);
        long id = companies.create("O'Neil Design");
        assertEquals(new Company(id, "O'Neil Design"), companies.findById(id).orElseThrow());

        var renamed = new Company(id, "O'Neil Design Studio");
        assertTrue(companies.update(renamed));
        assertEquals(renamed, companies.findById(id).orElseThrow());

        assertTrue(companies.delete(id));
        assertTrue(companies.findById(id).isEmpty());
    }

    @Test
    void memberCrudNormalizesEmailAndClearsCompany() throws SQLException {
        var companies = new CompanyDao(connection);
        var members = new MemberDao(connection);
        long companyId = companies.create("Integration Test Company");
        String email = "test-" + UUID.randomUUID() + "@example.com";
        long id = members.create(" " + email.toUpperCase(Locale.ROOT) + " ", "Amina O'Neil", companyId);
        assertEquals(new Member(id, email, "Amina O'Neil", companyId), members.findById(id).orElseThrow());

        var independent = new Member(id, email, "Amina O'Neil Mensah", null);
        assertTrue(members.update(independent));
        assertEquals(independent, members.findById(id).orElseThrow());

        assertTrue(members.delete(id));
        assertTrue(members.findById(id).isEmpty());
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROOM", "DESK"})
    void rejectsSecondBookingForSameResourceAndHour(String resourceType) throws SQLException {
        String actorSql = """
                SELECT set_config('hub.actor_id', actor_id::text, true)
                FROM hub.actor WHERE name = ?
                """;
        try (var statement = connection.prepareStatement(actorSql)) {
            statement.setString(1, "CSV import");
            try (var rows = statement.executeQuery()) {
                assertTrue(rows.next(), "Load the seed data before running the tests");
            }
        }

        String duplicateSql = """
                INSERT INTO hub.booking (member_id, resource_id, hour_starting)
                SELECT booking.member_id, booking.resource_id, booking.hour_starting
                FROM hub.booking AS booking
                JOIN hub.resource AS resource USING (resource_id)
                WHERE resource.resource_type = ?
                ORDER BY booking.booking_id
                LIMIT 1
                """;
        try (var statement = connection.prepareStatement(duplicateSql)) {
            statement.setString(1, resourceType);
            var failure = assertThrows(SQLException.class, statement::executeUpdate);
            assertEquals("23505", failure.getSQLState());
        }
    }

    @Test
    void rejectsChangesToIssuedInvoiceTerms() throws SQLException {
        String sql = "UPDATE hub.invoice SET amount_ghs = amount_ghs + 1 WHERE invoice_no = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, "INV-003");
            var failure = assertThrows(SQLException.class, statement::executeUpdate);
            assertEquals("P0001", failure.getSQLState());
            assertTrue(failure.getMessage().contains("Issued invoice terms are immutable"));
        }
    }

    @Test
    void retainsIssuedInvoicesForDisputes() throws SQLException {
        String sql = "DELETE FROM hub.invoice WHERE invoice_no = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, "INV-003");
            var failure = assertThrows(SQLException.class, statement::executeUpdate);
            assertEquals("P0001", failure.getSQLState());
            assertTrue(failure.getMessage().contains("Retain issued invoices"));
        }
    }
}
