package coworking;

import java.sql.Connection;
import java.sql.SQLException;
import java.util.Optional;

/** Uses a caller-owned connection so operations can share a transaction. */
public final class CompanyDao {
    private final Connection connection;

    public CompanyDao(Connection connection) {
        this.connection = connection;
    }

    public long create(String name) throws SQLException {
        String sql = "INSERT INTO hub.company (name) VALUES (?) RETURNING company_id";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, name);
            try (var rows = statement.executeQuery()) {
                if (!rows.next()) {
                    throw new SQLException("Company insert did not return an ID");
                }
                return rows.getLong("company_id");
            }
        }
    }

    public Optional<Company> findById(long id) throws SQLException {
        String sql = "SELECT company_id, name FROM hub.company WHERE company_id = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setLong(1, id);
            try (var rows = statement.executeQuery()) {
                if (rows.next()) {
                    return Optional.of(new Company(rows.getLong("company_id"), rows.getString("name")));
                }
                return Optional.empty();
            }
        }
    }

    public boolean update(Company company) throws SQLException {
        String sql = "UPDATE hub.company SET name = ? WHERE company_id = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, company.name());
            statement.setLong(2, company.id());
            return statement.executeUpdate() == 1;
        }
    }

    public boolean delete(long id) throws SQLException {
        String sql = "DELETE FROM hub.company WHERE company_id = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setLong(1, id);
            return statement.executeUpdate() == 1;
        }
    }
}
