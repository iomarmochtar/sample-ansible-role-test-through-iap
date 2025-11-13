#!/bin/bash
# A wrapper script to proxyfied request to GCE instance through IAP tunnel
# Ansible will provide/use IP, whereas in gcloud is required to use instance name so the conversion is needed

HOST_IP=$1
PROJECT=$2

INSTANCE=$(gcloud compute instances list --project=$PROJECT --filter="networkInterfaces.networkIP = $HOST_IP" --format="value(name,zone)")
INSTANCE_NAME=$(echo $INSTANCE | awk '{ print $1 }')
INSTANCE_ZONE=$(echo $INSTANCE | awk '{ print $2 }')

gcloud compute start-iap-tunnel $INSTANCE_NAME 22 --zone=$INSTANCE_ZONE --project=$PROJECT --listen-on-stdin --verbosity=warning
