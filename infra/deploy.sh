#!/usr/bin/env bash
# Build once, deploy gateway and worker. Usage: infra/deploy.sh   (env: GCP_PROJECT_ID, optional MIN_INSTANCES, *_AGENT, HOSTING_URL)
set -euo pipefail
: "${GCP_PROJECT_ID:?}"; P="$GCP_PROJECT_ID"; R="${GCP_REGION:-asia-south1}"
g() { gcloud --project="$P" --quiet "$@"; }
IMG="$R-docker.pkg.dev/$P/vaakku/app:$(git rev-parse --short HEAD)-$(date +%s)"
CTX=$(mktemp -d); trap 'rm -rf "$CTX"' EXIT
tar --exclude=__pycache__ --exclude='*.egg-info' --exclude=tests -cf - services packages agents | tar -xf - -C "$CTX"
cp services/gateway/Dockerfile "$CTX/Dockerfile"
g builds submit "$CTX" --tag="$IMG" --region="$R" --suppress-logs
SQL="$P:$R:vaakku-db"
COMMON="GCP_PROJECT_ID=$P,FIREBASE_PROJECT_ID=$P,GCP_REGION=$R,SQL_INSTANCE=$SQL,CLIPS_BUCKET=$P-clips,HOSTING_URL=${HOSTING_URL:-https://$P.web.app}"
echo "== worker (private)"
g run deploy vaakku-worker --image="$IMG" --region="$R" --service-account="vaakku-worker@$P.iam.gserviceaccount.com" --no-allow-unauthenticated \
  --set-secrets=DB_PASSWORD=db-app-password:latest --memory=512Mi --cpu=1 --max-instances=2 \
  --set-env-vars="$COMMON,APP=vaakku_worker.main:app,PUSHER_SA=vaakku-pusher@$P.iam.gserviceaccount.com"
W=$(g run services describe vaakku-worker --region="$R" --format='value(status.url)')
g run services update vaakku-worker --region="$R" --update-env-vars="WORKER_URL=$W"
g run services add-iam-policy-binding vaakku-worker --region="$R" --member="serviceAccount:vaakku-pusher@$P.iam.gserviceaccount.com" --role=roles/run.invoker >/dev/null
NUM=$(gcloud projects describe "$P" --format='value(projectNumber)')
g iam service-accounts add-iam-policy-binding "vaakku-pusher@$P.iam.gserviceaccount.com" --member="serviceAccount:service-$NUM@gcp-sa-pubsub.iam.gserviceaccount.com" --role=roles/iam.serviceAccountTokenCreator >/dev/null
g pubsub subscriptions describe deal-events-worker >/dev/null 2>&1 || g pubsub subscriptions create deal-events-worker --topic=deal-events \
  --push-endpoint="$W/pubsub" --push-auth-service-account="vaakku-pusher@$P.iam.gserviceaccount.com" --push-auth-token-audience="$W" --ack-deadline=60 \
  --message-filter='attributes.type = "deal.committed" OR attributes.type = "deal.reversed"'
g scheduler jobs describe overdue-sweep --location="$R" >/dev/null 2>&1 || g scheduler jobs create http overdue-sweep --location="$R" --schedule="30 9 * * *" --time-zone=Asia/Kolkata \
  --uri="$W/sweep" --http-method=POST --oidc-service-account-email="vaakku-pusher@$P.iam.gserviceaccount.com" --oidc-token-audience="$W"
echo "== gateway (public URL; authentication in the app)"
g run deploy vaakku-gateway --image="$IMG" --region="$R" --service-account="vaakku-gateway@$P.iam.gserviceaccount.com" --allow-unauthenticated \
  --set-secrets=DB_PASSWORD=db-app-password:latest --memory=1Gi --cpu=1 --no-cpu-throttling --timeout=3600 --session-affinity --concurrency=40 \
  --min-instances="${MIN_INSTANCES:-0}" --max-instances=1 \
  --set-env-vars="$COMMON,VERIFIER_AGENT=${VERIFIER_AGENT:-},APPROVER_AGENT=${APPROVER_AGENT:-},LEDGER_AGENT=${LEDGER_AGENT:-}"
g run services describe vaakku-gateway --region="$R" --format='value(status.url)'
