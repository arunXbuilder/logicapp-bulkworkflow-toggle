#!/bin/bash
set -e

LOCATION="centralindia"
RG1="rg-mtech-std-01"
RG2="rg-mtech-std-02"
PLAN="asp-mtech-ws1"
STG1="stgarunla01$RANDOM"
STG2="stgarunla02$RANDOM"

az group create --name $RG1 --location $LOCATION
az group create --name $RG2 --location $LOCATION

az storage account create --name $STG1 --resource-group $RG1 --location $LOCATION --sku Standard_LRS
az storage account create --name $STG2 --resource-group $RG2 --location $LOCATION --sku Standard_LRS

az appservice plan create \
  --name $PLAN \
  --resource-group $RG1 \
  --location $LOCATION \
  --sku WS1 \
  --is-linux false

PLAN_ID=$(az appservice plan show --name $PLAN --resource-group $RG1 --query id -o tsv)

RG1_APPS=("la-std-rg1-app1" "la-std-rg1-app2" "la-std-rg1-app3")
RG2_APPS=("la-std-rg2-app4" "la-std-rg2-app5")

for app in "${RG1_APPS[@]}"; do
  az logicapp create --name "$app" --resource-group $RG1 --storage-account $STG1 --plan "$PLAN_ID"
done

for app in "${RG2_APPS[@]}"; do
  az logicapp create --name "$app" --resource-group $RG2 --storage-account $STG2 --plan "$PLAN_ID"
done

mkdir -p la-package/wf-alpha la-package/wf-beta la-package/wf-gamma

cat << 'EOF' > la-package/host.json
{
  "version": "2.0",
  "extensionBundle": {
    "id": "Microsoft.Azure.Functions.ExtensionBundle.Workflows",
    "version": "[1.*, 2.0.0)"
  }
}
EOF

for wf in wf-alpha wf-beta wf-gamma; do
  cat << 'EOF' > "la-package/$wf/workflow.json"
{
  "definition": {
    "$schema": "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#",
    "contentVersion": "1.0.0.0",
    "triggers": {
      "manual": { "type": "Request", "kind": "Http", "inputs": { "schema": {} } }
    },
    "actions": {
      "Response": { "type": "Response", "kind": "Http", "inputs": { "statusCode": 200, "body": { "status": "ok" } } }
    },
    "outputs": {}
  },
  "kind": "Stateful"
}
EOF
done

(cd la-package && zip -r ../workflows.zip .)

for app in "${RG1_APPS[@]}"; do
  az webapp deployment source config-zip --resource-group $RG1 --name "$app" --src workflows.zip
done

for app in "${RG2_APPS[@]}"; do
  az webapp deployment source config-zip --resource-group $RG2 --name "$app" --src workflows.zip
done