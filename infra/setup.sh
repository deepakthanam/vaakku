#!/usr/bin/env bash
# Idempotent: creates every cloud resource Vaakku needs. Passes --project explicitly; never changes gcloud config.
set -uo pipefail
FAILED=0; trap 'FAILED=$((FAILED+1)); echo "FAILED line $LINENO: $BASH_COMMAND" >&2' ERR; set -E
: "${GCP_PROJECT_ID:?}"; P="$GCP_PROJECT_ID"; R="${GCP_REGION:-asia-south1}"
NUM=$(gcloud projects describe "$P" --format='value(projectNumber)')
g() { gcloud --project="$P" --quiet "$@"; }
have() { "$@" >/dev/null 2>&1; }

echo "== service accounts"
for sa in gateway worker agents pusher; do
  have g iam service-accounts describe "vaakku-$sa@$P.iam.gserviceaccount.com" || g iam service-accounts create "vaakku-$sa"
done
bind() { for r in "${@:2}"; do g projects add-iam-policy-binding "$P" --member="serviceAccount:vaakku-$1@$P.iam.gserviceaccount.com" --role="$r" --condition=None >/dev/null && echo "  $1 $r"; done; }
bind gateway roles/aiplatform.user roles/cloudsql.client roles/datastore.user roles/firebasecloudmessaging.admin roles/cloudtrace.agent roles/logging.logWriter
bind worker roles/cloudsql.client roles/datastore.user roles/firebasecloudmessaging.admin roles/cloudtasks.enqueuer roles/cloudtrace.agent roles/logging.logWriter
bind agents roles/aiplatform.user roles/cloudsql.client roles/logging.logWriter
# The gateway signs clip URLs as itself; the worker creates tasks that run as pusher.
g iam service-accounts add-iam-policy-binding "vaakku-gateway@$P.iam.gserviceaccount.com" --member="serviceAccount:vaakku-gateway@$P.iam.gserviceaccount.com" --role=roles/iam.serviceAccountTokenCreator >/dev/null
g iam service-accounts add-iam-policy-binding "vaakku-pusher@$P.iam.gserviceaccount.com" --member="serviceAccount:vaakku-worker@$P.iam.gserviceaccount.com" --role=roles/iam.serviceAccountUser >/dev/null

echo "== secrets"
for s in db-app-password db-ro-password; do
  have g secrets describe "$s" || python -c "import secrets,sys;sys.stdout.write(secrets.token_urlsafe(24))" | g secrets create "$s" --data-file=- --replication-policy=user-managed --locations="$R"
done
grant() { g secrets add-iam-policy-binding "$1" --member="serviceAccount:vaakku-$2@$P.iam.gserviceaccount.com" --role=roles/secretmanager.secretAccessor >/dev/null; }
grant db-app-password gateway; grant db-app-password worker; grant db-ro-password agents

echo "== firestore, storage, pubsub, tasks, bigquery, artifact registry"
have g firestore databases describe --database='(default)' || g firestore databases create --location="$R" --type=firestore-native
B="gs://$P-clips"
have g storage buckets describe "$B" || g storage buckets create "$B" --location="$R" --uniform-bucket-level-access --public-access-prevention
have g storage buckets describe "gs://$P-agents" || g storage buckets create "gs://$P-agents" --location="$R" --uniform-bucket-level-access --public-access-prevention
g storage buckets add-iam-policy-binding "$B" --member="serviceAccount:vaakku-gateway@$P.iam.gserviceaccount.com" --role=roles/storage.objectAdmin >/dev/null
have g pubsub topics describe deal-events || g pubsub topics create deal-events
for s in gateway worker; do g pubsub topics add-iam-policy-binding deal-events --member="serviceAccount:vaakku-$s@$P.iam.gserviceaccount.com" --role=roles/pubsub.publisher >/dev/null; done
have g tasks queues describe reminders --location="$R" || g tasks queues create reminders --location="$R"
have bq --project_id="$P" show "$P:vaakku" || bq --project_id="$P" --location="$R" mk --dataset "$P:vaakku"
have bq --project_id="$P" show "$P:vaakku.events" || bq --project_id="$P" mk --table --time_partitioning_field=publish_time --time_partitioning_type=DAY "$P:vaakku.events" \
  subscription_name:STRING,message_id:STRING,publish_time:TIMESTAMP,data:JSON,attributes:JSON
PS="service-$NUM@gcp-sa-pubsub.iam.gserviceaccount.com"
g beta services identity create --service=pubsub.googleapis.com >/dev/null 2>&1
bq --project_id="$P" query --use_legacy_sql=false --format=none "GRANT \`roles/bigquery.dataEditor\` ON SCHEMA \`$P.vaakku\` TO 'serviceAccount:$PS'" >/dev/null
bq --project_id="$P" query --use_legacy_sql=false --format=none "GRANT \`roles/bigquery.metadataViewer\` ON SCHEMA \`$P.vaakku\` TO 'serviceAccount:$PS'" >/dev/null
have g pubsub subscriptions describe deal-events-bq || g pubsub subscriptions create deal-events-bq --topic=deal-events --bigquery-table="$P:vaakku.events" --write-metadata
have g artifacts repositories describe vaakku --location="$R" || g artifacts repositories create vaakku --location="$R" --repository-format=docker
g artifacts repositories set-cleanup-policies vaakku --location="$R" --policy=infra/ar-cleanup.json >/dev/null 2>&1

echo "== cloud sql (slow the first time)"
have g sql instances describe vaakku-db || g sql instances create vaakku-db --database-version=POSTGRES_17 --edition=enterprise --tier=db-f1-micro --region="$R" --storage-size=10 --storage-type=HDD --no-backup --no-storage-auto-increase
have g sql databases describe vaakku --instance=vaakku-db || g sql databases create vaakku --instance=vaakku-db
for u in app ro; do g sql users create "vaakku_$u" --instance=vaakku-db --password="$(g secrets versions access latest --secret=db-$u-password)" >/dev/null 2>&1 && echo "  user vaakku_$u"; done
trap - ERR
echo "== done, failed commands: $FAILED (a probe for a missing resource is not counted)"; [ "$FAILED" = 0 ]
