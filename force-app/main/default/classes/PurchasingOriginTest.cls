@IsTest
private class PurchasingOriginTest {
    @IsTest
    static void returnsHostname() {
        Assert.isTrue(PurchasingOrigin.getOrgMyDomainHostname().contains('.'));
    }
}
