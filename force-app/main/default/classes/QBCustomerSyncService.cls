public class QBCustomerSyncService implements Queueable, Database.AllowsCallouts {

    private Set<Id> accountIds;

    public QBCustomerSyncService(Set<Id> accIds) {
        this.accountIds = accIds;
    }

    public void execute(QueueableContext qc) {

        List<Account> accounts = [ SELECT Id, Name, Customer_Email__c, QuickBooks_Id__c, QuickBooks_Sync_Token__c,
                   ShippingCity, ShippingStreet, ShippingState, ShippingCountry,
                   ShippingPostalCode, Phone, BillingCity, BillingStreet,
                   BillingCountry, BillingPostalCode, BillingState,
                   BillingLatitude, BillingLongitude, QB_Sync__c
            FROM Account
            WHERE Id IN :accountIds
        ];

        QBCallout callout = new QBCallout();

        List<Account> sucessfulUpdates = new List<Account> ();

        for (Account acc : accounts) {
            try{
                // Query existing customer in QB
                QBCustomerJSON existing = callout.getCustomer(acc);

                if (existing != null &&
                    existing.QueryResponse != null &&
                    existing.QueryResponse.Customer != null &&
                    existing.QueryResponse.Customer.size() == 1) {

                    QBCustomerJSON.Customer qbCustomer = existing.QueryResponse.Customer[0];
                    acc.QuickBooks_Id__c = qbCustomer.Id;
                    acc.QuickBooks_Sync_Token__c = qbCustomer.SyncToken;
                }

                // Push/update in QB
                QBCustomerResponseJSON response = callout.createCustomerCall(acc);

                if (response != null && response.Customer != null && String.isNotBlank(response.Customer.id)) {
                    sucessfulUpdates.add(new Account(
                        Id = acc.Id,
                        QuickBooks_Id__c = response.Customer.Id,
                        QuickBooks_Sync_Token__c = response.Customer.SyncToken,
                        QB_Sync__c = false
                    ));
                }
            }
            catch (Exception ex) {
                System.debug(logLevel.Error, 'Customer Sync Failed');
            }
        }

        callout.updateRefreshToken();

        if(!sucessfulUpdates.isEmpty()){
            try{
                CheckRecurssive.isRecurssive=true;
                Database.update(sucessfulUpdates, false);
            }
            finally{
                CheckRecurssive.isRecurssive=false;
            }
        }

    }
}