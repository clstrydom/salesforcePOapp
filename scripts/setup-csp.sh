#!/usr/bin/env bash
# Trusts this org's UI bundle origin (frame-src) so the PO Workspace tab can embed the React app.
# Exact origin on purpose: a *.my.salesforce.app wildcard would trust every org's bundles.
# Usage: scripts/setup-csp.sh <org-alias>
set -euo pipefail
ORG="${1:?usage: setup-csp.sh <org-alias>}"
HOST=$(sf org display -o "$ORG" --json | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(new URL(JSON.parse(s).result.instanceUrl).hostname))")
NAME="${HOST%%.*}"; REST="${HOST#*.}"
ORIGIN="https://${NAME}--c.${REST%.com}.app"
echo "Trusting $ORIGIN"
DIR=$(mktemp -d); mkdir -p "$DIR/cspTrustedSites"
cat > "$DIR/package.xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata">
  <types><members>PurchaseOrdersReactUI</members><name>CspTrustedSite</name></types>
  <version>67.0</version>
</Package>
XML
cat > "$DIR/cspTrustedSites/PurchaseOrdersReactUI.cspTrustedSite" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<CspTrustedSite xmlns="http://soap.sforce.com/2006/04/metadata">
  <canAccessCamera>false</canAccessCamera>
  <canAccessMicrophone>false</canAccessMicrophone>
  <context>All</context>
  <description>Lets the PO Workspace tab embed this org's purchaseOrders React UI bundle.</description>
  <endpointUrl>${ORIGIN}</endpointUrl>
  <isActive>true</isActive>
  <isApplicableToConnectSrc>false</isApplicableToConnectSrc>
  <isApplicableToFontSrc>false</isApplicableToFontSrc>
  <isApplicableToFrameSrc>true</isApplicableToFrameSrc>
  <isApplicableToImgSrc>false</isApplicableToImgSrc>
  <isApplicableToMediaSrc>false</isApplicableToMediaSrc>
  <isApplicableToStyleSrc>false</isApplicableToStyleSrc>
</CspTrustedSite>
XML
sf project deploy start --metadata-dir "$DIR" -o "$ORG" --wait 10
rm -rf "$DIR"
