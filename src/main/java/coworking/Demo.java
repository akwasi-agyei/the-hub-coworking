package coworking;

import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.UUID;

public final class Demo {
    private Demo() {}

    public static void main(String[] args) throws SQLException {
        String url = System.getenv().getOrDefault("JDBC_URL", "jdbc:postgresql://localhost:5432/the_hub");
        String user = System.getenv().getOrDefault("JDBC_USER", "hub_owner");
        String password = System.getenv("JDBC_PASSWORD");

        try (var connection = DriverManager.getConnection(url, user, password)) {
            connection.setAutoCommit(false);
            try {
                exerciseCrud(new CompanyDao(connection), new MemberDao(connection));
                connection.commit();
            } catch (SQLException | RuntimeException failure) {
                try {
                    connection.rollback();
                } catch (SQLException rollbackFailure) {
                    failure.addSuppressed(rollbackFailure);
                }
                throw failure;
            }
        }
        System.out.println("Company and member CRUD passed. Demo records have been removed.");
    }

    private static void exerciseCrud(CompanyDao companies, MemberDao members) throws SQLException {
        String companyName = "O'Neil Design";
        long companyId = companies.create(companyName);
        check(companies.findById(companyId).orElseThrow().name().equals(companyName), "Company read");

        String email = "jdbc-demo-" + UUID.randomUUID() + "@example.com";
        String memberName = "Amina O'Neil";
        long memberId = members.create(email, memberName, companyId);
        check(members.findById(memberId).orElseThrow().equals(
                new Member(memberId, email, memberName, companyId)), "Member read");

        Company renamed = new Company(companyId, "O'Neil Design Studio");
        check(companies.update(renamed), "Company update");
        check(companies.findById(companyId).orElseThrow().equals(renamed), "Updated company read");

        Member independent = new Member(memberId, email, "Amina O'Neil Mensah", null);
        check(members.update(independent), "Member update");
        check(members.findById(memberId).orElseThrow().equals(independent), "Updated member read");

        check(members.delete(memberId) && members.findById(memberId).isEmpty(), "Member delete");
        check(companies.delete(companyId) && companies.findById(companyId).isEmpty(), "Company delete");
    }

    private static void check(boolean succeeded, String operation) {
        if (!succeeded) {
            throw new IllegalStateException(operation + " failed");
        }
    }
}
