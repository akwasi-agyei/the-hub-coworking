package coworking;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

final class DatabaseConnection {
    private DatabaseConnection() {}

    static Connection open() throws SQLException {
        String url = System.getenv().getOrDefault("JDBC_URL", "jdbc:postgresql://localhost:5432/the_hub");
        String user = System.getenv().getOrDefault("JDBC_USER", "hub_owner");
        String password = System.getenv("JDBC_PASSWORD");
        if (password == null || password.isEmpty()) {
            throw new IllegalStateException("Set JDBC_PASSWORD to the PostgreSQL password for " + user);
        }
        return DriverManager.getConnection(url, user, password);
    }
}
