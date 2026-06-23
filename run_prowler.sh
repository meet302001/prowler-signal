#!/usr/bin/env bash
set -euo pipefail

STAMP=$(date +%Y-%m-%d_%H%M%S)
OUTDIR=/app/output
mkdir -p "$OUTDIR"

# Generate both HTML (for humans) and JSON-OCSF (for the AI summarizer).
prowler aws \
  --output-formats html json-ocsf \
  --output-directory "$OUTDIR" \
  --output-filename "prowler_${STAMP}"

# Summarize critical findings with OpenAI.
python3 summarize.py "$OUTDIR/prowler_${STAMP}.ocsf.json" "$OUTDIR/summary_${STAMP}.md"

# Upload artifacts to the versioned S3 bucket.
aws s3 cp "$OUTDIR/prowler_${STAMP}.html" "s3://${BUCKET}/reports/${STAMP}/" || true
aws s3 cp "$OUTDIR/summary_${STAMP}.md"   "s3://${BUCKET}/reports/${STAMP}/" || true

echo "Done. Uploaded to s3://${BUCKET}/reports/${STAMP}/"
