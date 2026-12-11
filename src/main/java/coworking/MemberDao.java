package coworking;

import java.sql.Connection;
import java.sql.SQLException;
import java.sql.Types;
import java.util.Optional;

/** Uses a caller-owned connection so operations can share a transaction. */
public final class MemberDao {
    private final Connection connection;

    public MemberDao(Connection connection) {
        this.connection = connection;
    }

    public long create(String email, String displayName, Long companyId) throws SQLException {
        String sql = """
                INSERT INTO hub.member (email, display_name, company_id)
                VALUES (lower(btrim(?)), ?, ?)
                RETURNING member_id
                """;
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, email);
            statement.setString(2, displayName);
            statement.setObject(3, companyId, Types.BIGINT);
            try (var rows = statement.executeQuery()) {
                if (!rows.next()) {
                    throw new SQLException("Member insert did not return an ID");
                }
                return rows.getLong("member_id");
            }
        }
    }

    public Optional<Member> findById(long id) throws SQLException {
        String sql = """
                SELECT member_id, email, display_name, company_id
                FROM hub.member
                WHERE member_id = ?
                """;
        try (var statement = connection.prepareStatement(sql)) {
            statement.setLong(1, id);
            try (var rows = statement.executeQuery()) {
                if (rows.next()) {
                    return Optional.of(new Member(
                            rows.getLong("member_id"),
                            rows.getString("email"),
                            rows.getString("display_name"),
                            rows.getObject("company_id", Long.class)));
                }
                return Optional.empty();
            }
        }
    }

    public boolean update(Member member) throws SQLException {
        String sql = """
                UPDATE hub.member
                SET email = lower(btrim(?)), display_name = ?, company_id = ?
                WHERE member_id = ?
                """;
        try (var statement = connection.prepareStatement(sql)) {
            statement.setString(1, member.email());
            statement.setString(2, member.displayName());
            statement.setObject(3, member.companyId(), Types.BIGINT);
            statement.setLong(4, member.id());
            return statement.executeUpdate() == 1;
        }
    }

    public boolean delete(long id) throws SQLException {
        String sql = "DELETE FROM hub.member WHERE member_id = ?";
        try (var statement = connection.prepareStatement(sql)) {
            statement.setLong(1, id);
            return statement.executeUpdate() == 1;
        }
    }
}
