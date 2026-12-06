/** Returns the org's My Domain hostname so the LWC host can build the React UI bundle URL. */
public with sharing class PurchasingOrigin {
    @AuraEnabled(cacheable=true)
    public static String getOrgMyDomainHostname() {
        return DomainCreator.getOrgMyDomainHostname();
    }
}
