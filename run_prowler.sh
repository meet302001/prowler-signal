#!/usr/bin/env bash
set -euo pipefail

STAMP=$(date +%Y-%m-%d_%H%M%S)
OUTDIR=/app/output
mkdir -p "$OUTDIR"

HTML="$OUTDIR/prowler_${STAMP}.html"
OCSF="$OUTDIR/prowler_${STAMP}.ocsf.json"
SUMMARY="$OUTDIR/summary_${STAMP}.md"

# Run the scan as the devops-readonly user (creds scoped to THIS command only).
# Prowler exits non-zero (code 3) when it finds failing checks, which is normal,
# so we must not let `set -e` abort the script here.
AWS_ACCESS_KEY_ID="$DEVOPS_ACCESS_KEY_ID" \
AWS_SECRET_ACCESS_KEY="$DEVOPS_SECRET_ACCESS_KEY" \
prowler aws \
  --region us-east-2 \
  --output-formats html json-ocsf \
  --output-directory "$OUTDIR" \
  --output-filename "prowler_${STAMP}" || echo "Prowler finished with findings (non-zero exit)."

# Upload the HTML report FIRST (instance role) so a summary failure can't block it.
if [ -f "$HTML" ]; then
  aws s3 cp "$HTML" "s3://${BUCKET}/reports/${STAMP}/" --region "$AWS_REGION"
else
  echo "ERROR: expected HTML report not found at $HTML"
fi

# Summarize critical findings (best-effort; never blocks the report upload).
if [ -f "$OCSF" ]; then
  if python3 summarize.py "$OCSF" "$SUMMARY"; then
    aws s3 cp "$SUMMARY" "s3://${BUCKET}/reports/${STAMP}/" --region "$AWS_REGION"
  else
    echo "WARNING: summarize.py failed; report uploaded without AI summary."
  fi
else
  echo "WARNING: OCSF file not found at $OCSF; skipping summary."
fi

echo "Done. Reports at s3://${BUCKET}/reports/${STAMP}/"
