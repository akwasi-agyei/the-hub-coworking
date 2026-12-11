package coworking;

import java.sql.SQLException;
import java.util.UUID;

public final class Demo {
    private Demo() {}

    public static void main(String[] args) throws SQLException {
        try (var connection = DatabaseConnection.open()) {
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
        // This standalone demo reports its result to the terminal or IntelliJ run console.
        System.out.println("Company and member CRUD passed. Demo records have been removed.");
    }

    private static void exerciseCrud(CompanyDao companies, MemberDao members) throws SQLException {
        var company = createCompany(companies);
        var member = createMember(members, company.id());
        verifyCompanyUpdate(companies, company.id());
        verifyMemberUpdate(members, member);
        check(members.delete(member.id()) && members.findById(member.id()).isEmpty(), "Member delete");
        check(companies.delete(company.id()) && companies.findById(company.id()).isEmpty(), "Company delete");
    }

    private static Company createCompany(CompanyDao companies) throws SQLException {
        String name = "O'Neil Design";
        var company = new Company(companies.create(name), name);
        check(companies.findById(company.id()).filter(company::equals).isPresent(), "Company read");
        return company;
    }

    private static Member createMember(MemberDao members, long companyId) throws SQLException {
        String email = "jdbc-demo-" + UUID.randomUUID() + "@example.com";
        String name = "Amina O'Neil";
        var member = new Member(members.create(email, name, companyId), email, name, companyId);
        check(members.findById(member.id()).filter(member::equals).isPresent(), "Member read");
        return member;
    }

    private static void verifyCompanyUpdate(CompanyDao companies, long companyId) throws SQLException {
        Company renamed = new Company(companyId, "O'Neil Design Studio");
        check(companies.update(renamed), "Company update");
        check(companies.findById(companyId).filter(renamed::equals).isPresent(), "Updated company read");
    }

    private static void verifyMemberUpdate(MemberDao members, Member member) throws SQLException {
        Member independent = new Member(member.id(), member.email(), "Amina O'Neil Mensah", null);
        check(members.update(independent), "Member update");
        check(members.findById(member.id()).filter(independent::equals).isPresent(), "Updated member read");
    }

    private static void check(boolean succeeded, String operation) {
        if (!succeeded) {
            throw new IllegalStateException(operation + " failed");
        }
    }
}
