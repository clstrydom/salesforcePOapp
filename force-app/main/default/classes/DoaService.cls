/**
 * Delegation of Authority (DOA) logic.
 * - The DOA table lives in DOA_Tier__mdt (amount band -> required level).
 * - Each user's authority is User.DOA_Level__c (blank/0 = cannot approve).
 * - A user may approve a PO when their level >= the PO's required level.
 */
public with sharing class DoaService {
    public class Tier {
        public Integer level;
        public String label;
        public Decimal minAmount;
        public Decimal maxAmount;
        public Tier(Integer level, String label, Decimal minAmount, Decimal maxAmount) {
            this.level = level;
            this.label = label;
            this.minAmount = minAmount;
            this.maxAmount = maxAmount;
        }
    }

    @TestVisible
    private static List<Tier> tiersOverride;
    @TestVisible
    private static Boolean allowSelfApprovalOverride;
    private static List<Tier> cachedTiers;

    public static List<Tier> getTiers() {
        if (tiersOverride != null) {
            return tiersOverride;
        }
        if (cachedTiers == null) {
            cachedTiers = new List<Tier>();
            for (DOA_Tier__mdt t : [
                SELECT MasterLabel, Level__c, Min_Amount__c, Max_Amount__c
                FROM DOA_Tier__mdt
                ORDER BY Min_Amount__c ASC
            ]) {
                cachedTiers.add(new Tier(
                    t.Level__c == null ? 0 : t.Level__c.intValue(),
                    t.MasterLabel, t.Min_Amount__c, t.Max_Amount__c));
            }
        }
        return cachedTiers;
    }

    /** Returns the tier for an amount, or null if the DOA table is empty. */
    public static Tier tierFor(Decimal amount) {
        Decimal a = amount == null ? 0 : amount;
        Tier best;
        for (Tier t : getTiers()) {
            Decimal mn = t.minAmount == null ? 0 : t.minAmount;
            if (a >= mn && (t.maxAmount == null || a <= t.maxAmount)) {
                return t;
            }
            // Fallback for gaps in the table: the highest band that starts at or below the amount.
            if (mn <= a && (best == null || t.level > best.level)) {
                best = t;
            }
        }
        return best;
    }

    public static Boolean allowSelfApproval() {
        if (allowSelfApprovalOverride != null) {
            return allowSelfApprovalOverride;
        }
        DOA_Setting__mdt s = DOA_Setting__mdt.getInstance('Default');
        return s != null && s.Allow_Self_Approval__c;
    }

    public static Integer levelOf(User u) {
        return (u == null || u.DOA_Level__c == null) ? 0 : u.DOA_Level__c.intValue();
    }

    public static Integer currentUserLevel() {
        List<User> us = [SELECT DOA_Level__c FROM User WHERE Id = :UserInfo.getUserId()];
        return us.isEmpty() ? 0 : levelOf(us[0]);
    }

    /**
     * Picks an approver for each requester/level pair.
     * Order: first active manager up the requester's chain (4 levels) with enough DOA,
     * then the active user with the lowest sufficient DOA level (excluding the requester),
     * then the requester themselves if self-approval is allowed and they have enough DOA.
     * Key of the result is requesterId + ':' + level.
     */
    public static Map<String, Id> findApprovers(Map<Id, Set<Integer>> levelsByRequester) {
        Map<String, Id> result = new Map<String, Id>();
        if (levelsByRequester.isEmpty()) {
            return result;
        }
        Integer minNeeded = null;
        for (Set<Integer> ls : levelsByRequester.values()) {
            for (Integer l : ls) {
                minNeeded = minNeeded == null ? l : Math.min(minNeeded, l);
            }
        }
        Set<Id> requesterIds = levelsByRequester.keySet();
        Map<Id, User> chains = new Map<Id, User>([
            SELECT Id, IsActive, DOA_Level__c,
                Manager.Id, Manager.IsActive, Manager.DOA_Level__c,
                Manager.Manager.Id, Manager.Manager.IsActive, Manager.Manager.DOA_Level__c,
                Manager.Manager.Manager.Id, Manager.Manager.Manager.IsActive, Manager.Manager.Manager.DOA_Level__c,
                Manager.Manager.Manager.Manager.Id, Manager.Manager.Manager.Manager.IsActive,
                Manager.Manager.Manager.Manager.DOA_Level__c
            FROM User WHERE Id IN :requesterIds
        ]);
        List<User> pool = [
            SELECT Id, DOA_Level__c FROM User
            WHERE IsActive = true AND UserType = 'Standard' AND DOA_Level__c >= :minNeeded
            ORDER BY DOA_Level__c ASC, Name ASC
            LIMIT 500
        ];
        Boolean selfOk = allowSelfApproval();

        for (Id reqId : requesterIds) {
            User req = chains.get(reqId);
            for (Integer level : levelsByRequester.get(reqId)) {
                Id approver = null;
                // 1. Manager chain
                SObject cur = req == null ? null : req.getSObject('Manager');
                Integer depth = 0;
                while (cur != null && approver == null) {
                    User m = (User) cur;
                    if (m.IsActive && levelOf(m) >= level && m.Id != reqId) {
                        approver = m.Id;
                    } else if (depth < 3) {
                        cur = m.getSObject('Manager');
                    } else {
                        cur = null;
                    }
                    depth++;
                }
                // 2. Anyone with enough authority
                if (approver == null) {
                    for (User u : pool) {
                        if (levelOf(u) >= level && u.Id != reqId) {
                            approver = u.Id;
                            break;
                        }
                    }
                }
                // 3. Requester, if allowed
                if (approver == null && selfOk && req != null && req.IsActive && levelOf(req) >= level) {
                    approver = reqId;
                }
                result.put(reqId + ':' + level, approver);
            }
        }
        return result;
    }
}
